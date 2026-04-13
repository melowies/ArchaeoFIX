from django.contrib.auth.password_validation import validate_password
from django.contrib.auth.tokens import default_token_generator
from django.core.exceptions import ValidationError as DjangoValidationError
from django.core.mail import send_mail
from django.utils.encoding import force_bytes, force_str
from django.utils.http import urlsafe_base64_decode, urlsafe_base64_encode
from rest_framework import serializers
from rest_framework_simplejwt.exceptions import InvalidToken
from rest_framework_simplejwt.serializers import (
    TokenObtainPairSerializer,
    TokenRefreshSerializer,
)

from apps.fieldwork.models import ExcavationSite, Team
from apps.fieldwork.services import get_effective_site_status

from .models import Role, SiteInvitation, SiteMembership, User
from .services import (
    accept_site_invitation,
    create_site_invitation,
    get_active_membership_for_user,
    get_memberships_for_user,
    update_site_membership_role,
)


_UNSET = object()


def _role_label(role_name):
    return {
        Role.Name.FIELD_STAFF: "Field Staff",
        Role.Name.EXPERT_ARCHAEOLOGIST: "Expert Archaeologist",
        Role.Name.SUPERVISOR: "Supervisor",
    }.get(role_name, role_name.replace("_", " ").title() if role_name else "")


class RoleSerializer(serializers.ModelSerializer):
    class Meta:
        model = Role
        fields = (
            "id",
            "name",
            "description",
            "created_at",
            "updated_at",
        )


class SiteMembershipSerializer(serializers.ModelSerializer):
    user_email = serializers.EmailField(source="user.email", read_only=True)
    site_code = serializers.CharField(source="site.site_code", read_only=True)
    site_name = serializers.CharField(source="site.name", read_only=True)
    role_name = serializers.CharField(source="role.name", read_only=True)
    invited_by_email = serializers.EmailField(source="invited_by.email", read_only=True)

    class Meta:
        model = SiteMembership
        fields = (
            "id",
            "user",
            "user_email",
            "site",
            "site_code",
            "site_name",
            "role",
            "role_name",
            "invited_by",
            "invited_by_email",
            "is_active",
            "assigned_at",
            "activated_at",
            "deactivated_at",
            "assignment_label",
            "summary",
            "responsibilities_notes",
            "created_at",
            "updated_at",
        )


class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = (
            "id",
            "full_name",
            "email",
            "is_active",
            "is_superuser",
            "created_at",
            "updated_at",
        )


class AuthUserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = (
            "id",
            "email",
            "full_name",
            "is_superuser",
        )


class ActiveMembershipSiteSerializer(serializers.ModelSerializer):
    status = serializers.SerializerMethodField()
    permit_expires_at = serializers.DateField(source="permit_end_date", allow_null=True)

    class Meta:
        model = ExcavationSite
        fields = (
            "id",
            "site_code",
            "name",
            "status",
            "permit_expires_at",
        )

    def get_status(self, obj):
        return get_effective_site_status(obj)


class ActiveMembershipSerializer(serializers.ModelSerializer):
    role = serializers.CharField(source="role.name", read_only=True)
    role_label = serializers.SerializerMethodField()
    site = ActiveMembershipSiteSerializer(read_only=True)
    is_supervisor = serializers.SerializerMethodField()

    class Meta:
        model = SiteMembership
        fields = (
            "id",
            "role",
            "role_label",
            "site",
            "is_supervisor",
            "is_active",
            "assignment_label",
            "summary",
            "responsibilities_notes",
        )

    def get_is_supervisor(self, obj):
        return obj.role.name == Role.Name.SUPERVISOR

    def get_role_label(self, obj):
        return _role_label(obj.role.name)


class InvitationTeamSerializer(serializers.ModelSerializer):
    class Meta:
        model = Team
        fields = (
            "id",
            "name",
        )


class SiteInvitationSerializer(serializers.ModelSerializer):
    role = serializers.CharField(source="role.name", read_only=True)
    site = ActiveMembershipSiteSerializer(read_only=True)
    team = InvitationTeamSerializer(read_only=True)
    invited_by = serializers.EmailField(source="invited_by.email", read_only=True, allow_null=True)
    accepted_by = serializers.EmailField(
        source="accepted_by.email",
        read_only=True,
        allow_null=True,
    )

    class Meta:
        model = SiteInvitation
        fields = (
            "id",
            "token",
            "email",
            "role",
            "status",
            "site",
            "team",
            "message",
            "invited_by",
            "expires_at",
            "accepted_at",
            "accepted_by",
            "created_at",
            "updated_at",
        )


class SiteInvitationCreateSerializer(serializers.Serializer):
    site_id = serializers.PrimaryKeyRelatedField(
        queryset=ExcavationSite.objects.all(),
        source="site",
    )
    email = serializers.EmailField()
    role = serializers.ChoiceField(choices=(
        Role.Name.FIELD_STAFF,
        Role.Name.EXPERT_ARCHAEOLOGIST,
    ))
    team_id = serializers.PrimaryKeyRelatedField(
        queryset=Team.objects.select_related("site"),
        required=False,
        allow_null=True,
        source="team",
    )
    message = serializers.CharField(required=False, allow_blank=True)

    def validate_email(self, value):
        return value.strip().lower()

    def validate(self, attrs):
        site = attrs["site"]
        team = attrs.get("team")
        if team is not None and team.site_id != site.id:
            raise serializers.ValidationError(
                {"team_id": "Selected team must belong to the selected site."}
            )
        return attrs

    def create(self, validated_data):
        request = self.context["request"]
        return create_site_invitation(
            invited_by=request.user,
            site=validated_data["site"],
            role_name=validated_data["role"],
            email=validated_data["email"],
            team=validated_data.get("team"),
            message=validated_data.get("message", ""),
        )


class SiteMembershipActivationSerializer(serializers.ModelSerializer):
    role = serializers.CharField(source="role.name", read_only=True)
    site = ActiveMembershipSiteSerializer(read_only=True)
    invited_by = serializers.EmailField(source="invited_by.email", read_only=True, allow_null=True)

    class Meta:
        model = SiteMembership
        fields = (
            "id",
            "role",
            "site",
            "invited_by",
            "is_active",
            "activated_at",
        )


class SiteInvitationAcceptSerializer(serializers.Serializer):
    token = serializers.UUIDField()

    def create(self, validated_data):
        request = self.context["request"]
        invitation, membership = accept_site_invitation(
            accepted_by=request.user,
            token=validated_data["token"],
        )
        return {
            "invitation": invitation,
            "membership": membership,
        }


class SiteInvitationAcceptanceResultSerializer(serializers.Serializer):
    invitation = SiteInvitationSerializer(read_only=True)
    membership = SiteMembershipActivationSerializer(read_only=True)


class PermitContextSerializer(serializers.Serializer):
    permit_number = serializers.CharField(allow_blank=True)
    permit_start_date = serializers.DateField(allow_null=True)
    permit_end_date = serializers.DateField(allow_null=True)
    status = serializers.CharField()
    is_permit_expiring_soon = serializers.BooleanField()


class MembershipListSerializer(serializers.ModelSerializer):
    role = serializers.CharField(source="role.name", read_only=True)
    role_label = serializers.SerializerMethodField()
    site = ActiveMembershipSiteSerializer(read_only=True)
    is_supervisor = serializers.SerializerMethodField()

    class Meta:
        model = SiteMembership
        fields = (
            "id",
            "role",
            "role_label",
            "site",
            "is_supervisor",
            "is_active",
            "assignment_label",
            "summary",
            "responsibilities_notes",
            "assigned_at",
            "activated_at",
            "deactivated_at",
        )

    def get_is_supervisor(self, obj):
        return obj.role.name == Role.Name.SUPERVISOR

    def get_role_label(self, obj):
        return _role_label(obj.role.name)


class AuthSessionSerializer(serializers.Serializer):
    def to_representation(self, user):
        active_membership = self.context.get("active_membership", _UNSET)
        if active_membership is _UNSET:
            active_membership = get_active_membership_for_user(user)

        memberships = self.context.get("memberships", _UNSET)
        if memberships is _UNSET:
            memberships = list(get_memberships_for_user(user))

        permit_context = None
        active_site_summary = None
        current_role = None
        if active_membership is not None:
            site = active_membership.site
            current_role = active_membership.role.name
            active_site_summary = ActiveMembershipSiteSerializer(site).data
            permit_context = PermitContextSerializer(
                {
                    "permit_number": site.permit_number,
                    "permit_start_date": site.permit_start_date,
                    "permit_end_date": site.permit_end_date,
                    "status": get_effective_site_status(site),
                    "is_permit_expiring_soon": site.is_permit_expiring_soon,
                }
            ).data

        return {
            "user": AuthUserSerializer(user).data,
            "active_membership": (
                ActiveMembershipSerializer(active_membership).data
                if active_membership is not None
                else None
            ),
            "current_role": current_role,
            "current_role_label": _role_label(current_role),
            "active_site_summary": active_site_summary,
            "permit_context": permit_context,
            "memberships": MembershipListSerializer(memberships, many=True).data,
        }


class SignUpSerializer(serializers.Serializer):
    full_name = serializers.CharField(max_length=150)
    email = serializers.EmailField()
    password = serializers.CharField(min_length=8, write_only=True)
    site_id = serializers.PrimaryKeyRelatedField(
        queryset=ExcavationSite.objects.all(),
        required=False,
        allow_null=True,
        source="site",
    )
    role_id = serializers.PrimaryKeyRelatedField(
        queryset=Role.objects.all(),
        required=False,
        allow_null=True,
        source="role",
    )

    def validate(self, attrs):
        site = attrs.get("site")
        role = attrs.get("role")
        if site or role:
            raise serializers.ValidationError(
                "Site memberships are assigned through supervisor invitations after signup."
            )
        return attrs

    def validate_email(self, value):
        if User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError("A user with this email already exists.")
        return value

    def create(self, validated_data):
        validated_data.pop("site", None)
        validated_data.pop("role", None)
        password = validated_data.pop("password")

        return User.objects.create_user(password=password, **validated_data)


class CustomTokenObtainPairSerializer(TokenObtainPairSerializer):
    @classmethod
    def get_token(cls, user):
        token = super().get_token(user)
        token["email"] = user.email
        token["full_name"] = user.full_name
        token["is_superuser"] = user.is_superuser
        return token

    def validate(self, attrs):
        data = super().validate(attrs)
        active_membership = get_active_membership_for_user(self.user)
        data.update(
            AuthSessionSerializer(
                self.user,
                context={"active_membership": active_membership},
            ).data
        )
        return data


class CustomTokenRefreshSerializer(TokenRefreshSerializer):
    def validate(self, attrs):
        try:
            return super().validate(attrs)
        except User.DoesNotExist as exc:
            raise InvalidToken("Token is invalid or expired.") from exc


class SiteMembershipRoleUpdateSerializer(serializers.Serializer):
    role = serializers.ChoiceField(choices=(
        Role.Name.FIELD_STAFF,
        Role.Name.EXPERT_ARCHAEOLOGIST,
    ))

    def create(self, validated_data):
        request = self.context["request"]
        membership = self.context["membership"]
        return update_site_membership_role(
            updated_by=request.user,
            membership=membership,
            role_name=validated_data["role"],
        )


class ChangePasswordSerializer(serializers.Serializer):
    current_password = serializers.CharField(write_only=True)
    new_password = serializers.CharField(min_length=8, write_only=True)
    confirm_password = serializers.CharField(write_only=True)

    def validate(self, attrs):
        user = self.context["request"].user
        if not user.check_password(attrs["current_password"]):
            raise serializers.ValidationError(
                {"current_password": "Current password is incorrect."}
            )
        if attrs["new_password"] != attrs["confirm_password"]:
            raise serializers.ValidationError(
                {"confirm_password": "Passwords do not match."}
            )
        if attrs["new_password"] == attrs["current_password"]:
            raise serializers.ValidationError(
                {"new_password": "New password must be different from the current password."}
            )
        return attrs

    def save(self, **kwargs):
        user = self.context["request"].user
        user.set_password(self.validated_data["new_password"])
        user.save(update_fields=("password", "updated_at"))
        return user


class CurrentUserProfileUpdateSerializer(serializers.Serializer):
    full_name = serializers.CharField(max_length=150)

    def validate_full_name(self, value):
        trimmed = value.strip()
        if not trimmed:
            raise serializers.ValidationError("Full name cannot be blank.")
        return trimmed

    def save(self, **kwargs):
        user = self.context["request"].user
        user.full_name = self.validated_data["full_name"]
        user.save(update_fields=("full_name", "updated_at"))
        return user


class ForgotPasswordSerializer(serializers.Serializer):
    email = serializers.EmailField()

    def validate_email(self, value):
        return value.strip().lower()

    def save(self, **kwargs):
        request = self.context.get("request")
        user = User.objects.filter(
            email__iexact=self.validated_data["email"],
            is_active=True,
        ).first()
        if user is None:
            return None

        uid = urlsafe_base64_encode(force_bytes(user.pk))
        token = default_token_generator.make_token(user)
        reset_endpoint = (
            request.build_absolute_uri("/api/v1/auth/reset-password/")
            if request is not None
            else "/api/v1/auth/reset-password/"
        )
        message = (
            "A password reset was requested for your ArchaeoFIX account.\n\n"
            f"UID: {uid}\n"
            f"Token: {token}\n"
            f"Reset endpoint: {reset_endpoint}\n\n"
            "Use these values with the reset-password API to set a new password."
        )
        send_mail(
            subject="ArchaeoFIX password reset request",
            message=message,
            from_email=None,
            recipient_list=[user.email],
        )
        return user


class ResetPasswordSerializer(serializers.Serializer):
    uid = serializers.CharField()
    token = serializers.CharField()
    new_password = serializers.CharField(min_length=8, write_only=True)
    confirm_password = serializers.CharField(write_only=True)

    def validate(self, attrs):
        if attrs["new_password"] != attrs["confirm_password"]:
            raise serializers.ValidationError(
                {"confirm_password": "Passwords do not match."}
            )

        try:
            user_id = force_str(urlsafe_base64_decode(attrs["uid"]))
            user = User.objects.get(pk=user_id, is_active=True)
        except (TypeError, ValueError, OverflowError, User.DoesNotExist) as exc:
            raise serializers.ValidationError(
                {"uid": "Password reset link is invalid or expired."}
            ) from exc

        if not default_token_generator.check_token(user, attrs["token"]):
            raise serializers.ValidationError(
                {"token": "Password reset link is invalid or expired."}
            )

        try:
            validate_password(attrs["new_password"], user=user)
        except DjangoValidationError as exc:
            raise serializers.ValidationError({"new_password": list(exc.messages)}) from exc

        attrs["user"] = user
        return attrs

    def save(self, **kwargs):
        user = self.validated_data["user"]
        user.set_password(self.validated_data["new_password"])
        user.save(update_fields=("password", "updated_at"))
        return user

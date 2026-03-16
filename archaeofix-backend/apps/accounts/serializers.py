from rest_framework import serializers
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer

from apps.fieldwork.models import ExcavationSite, Team
from apps.fieldwork.services import get_effective_site_status

from .models import Role, SiteInvitation, SiteMembership, User
from .services import (
    accept_site_invitation,
    create_site_invitation,
    get_active_membership_for_user,
    update_site_membership_role,
)


_UNSET = object()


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
    site = ActiveMembershipSiteSerializer(read_only=True)
    is_supervisor = serializers.SerializerMethodField()

    class Meta:
        model = SiteMembership
        fields = (
            "id",
            "role",
            "site",
            "is_supervisor",
        )

    def get_is_supervisor(self, obj):
        return obj.role.name == Role.Name.SUPERVISOR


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


class AuthSessionSerializer(serializers.Serializer):
    def to_representation(self, user):
        active_membership = self.context.get("active_membership", _UNSET)
        if active_membership is _UNSET:
            active_membership = get_active_membership_for_user(user)

        return {
            "user": AuthUserSerializer(user).data,
            "active_membership": (
                ActiveMembershipSerializer(active_membership).data
                if active_membership is not None
                else None
            ),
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

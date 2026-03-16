from rest_framework import serializers
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer

from apps.fieldwork.models import ExcavationSite

from .models import Role, SiteMembership, User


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
        if (site and not role) or (role and not site):
            raise serializers.ValidationError(
                "site_id and role_id must be provided together or both omitted."
            )
        return attrs

    def validate_email(self, value):
        if User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError("A user with this email already exists.")
        return value

    def create(self, validated_data):
        site = validated_data.pop("site", None)
        role = validated_data.pop("role", None)
        password = validated_data.pop("password")

        user = User.objects.create_user(password=password, **validated_data)

        if site and role:
            SiteMembership.objects.create(user=user, site=site, role=role)

        return user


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
        data["user"] = UserSerializer(self.user).data
        return data

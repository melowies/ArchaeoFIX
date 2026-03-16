from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as DjangoUserAdmin

from .models import Role, SiteInvitation, SiteMembership, User


@admin.register(User)
class UserAdmin(DjangoUserAdmin):
    ordering = ("email",)
    list_display = (
        "id",
        "email",
        "full_name",
        "is_superuser",
        "is_active",
        "created_at",
    )
    list_filter = ("is_superuser", "is_active")
    search_fields = ("email", "full_name")
    readonly_fields = ("id", "last_login", "created_at", "updated_at")
    filter_horizontal = ("groups", "user_permissions")

    fieldsets = (
        (None, {"fields": ("id", "email", "password")}),
        ("Personal info", {"fields": ("full_name",)}),
        (
            "Permissions",
            {
                "fields": (
                    "is_active",
                    "is_superuser",
                    "groups",
                    "user_permissions",
                )
            },
        ),
        ("Important dates", {"fields": ("last_login", "created_at", "updated_at")}),
    )

    add_fieldsets = (
        (
            None,
            {
                "classes": ("wide",),
                "fields": (
                    "email",
                    "full_name",
                    "password1",
                    "password2",
                    "is_superuser",
                    "is_active",
                ),
            },
        ),
    )


@admin.register(Role)
class RoleAdmin(admin.ModelAdmin):
    list_display = ("id", "name", "description", "created_at")
    search_fields = ("name", "description")


@admin.register(SiteMembership)
class SiteMembershipAdmin(admin.ModelAdmin):
    list_display = (
        "id",
        "user",
        "site",
        "role",
        "invited_by",
        "is_active",
        "assigned_at",
        "activated_at",
        "deactivated_at",
    )
    list_filter = ("is_active", "role", "site")
    search_fields = ("user__email", "site__site_code", "site__name", "role__name")


@admin.register(SiteInvitation)
class SiteInvitationAdmin(admin.ModelAdmin):
    list_display = (
        "id",
        "site",
        "email",
        "role",
        "team",
        "status",
        "invited_by",
        "expires_at",
        "accepted_at",
    )
    list_filter = ("status", "role", "site")
    search_fields = ("email", "site__site_code", "site__name", "token")

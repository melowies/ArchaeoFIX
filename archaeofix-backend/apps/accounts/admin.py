from django.contrib import admin, messages
from django.utils import timezone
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
    actions = ("activate_memberships", "deactivate_memberships")
    list_display = (
        "id",
        "user",
        "user_full_name",
        "site",
        "role",
        "invited_by",
        "is_active",
        "assigned_at",
        "activated_at",
        "deactivated_at",
    )
    list_filter = (
        "is_active",
        "role",
        "site",
        ("assigned_at", admin.DateFieldListFilter),
        ("activated_at", admin.DateFieldListFilter),
        ("deactivated_at", admin.DateFieldListFilter),
    )
    search_fields = (
        "user__email",
        "user__full_name",
        "site__site_code",
        "site__name",
        "role__name",
    )
    ordering = ("site__site_code", "user__email")
    list_select_related = ("user", "site", "role", "invited_by")
    autocomplete_fields = ("user", "site", "role", "invited_by")
    fieldsets = (
        (
            "Membership",
            {
                "fields": (
                    "user",
                    "site",
                    "role",
                    "invited_by",
                )
            },
        ),
        (
            "Lifecycle",
            {
                "fields": (
                    "is_active",
                    "assigned_at",
                    "activated_at",
                    "deactivated_at",
                )
            },
        ),
    )

    @admin.display(description="Full Name", ordering="user__full_name")
    def user_full_name(self, obj):
        return obj.user.full_name

    @admin.action(description="Activate selected memberships")
    def activate_memberships(self, request, queryset):
        now = timezone.now()
        updated = 0

        for membership in queryset:
            membership.is_active = True
            membership.activated_at = now
            membership.deactivated_at = None
            membership.save(update_fields=("is_active", "activated_at", "deactivated_at", "updated_at"))
            updated += 1

        self.message_user(
            request,
            f"{updated} membership(s) activated.",
            level=messages.SUCCESS,
        )

    @admin.action(description="Deactivate selected memberships")
    def deactivate_memberships(self, request, queryset):
        now = timezone.now()
        updated = 0

        for membership in queryset:
            membership.is_active = False
            membership.deactivated_at = now
            membership.save(update_fields=("is_active", "deactivated_at", "updated_at"))
            updated += 1

        self.message_user(
            request,
            f"{updated} membership(s) deactivated.",
            level=messages.SUCCESS,
        )


@admin.register(SiteInvitation)
class SiteInvitationAdmin(admin.ModelAdmin):
    readonly_fields = ("token", "created_at", "updated_at")
    list_display = (
        "id",
        "site",
        "email",
        "role",
        "team",
        "status",
        "invited_by",
        "accepted_by",
        "expires_at",
        "accepted_at",
    )
    list_filter = (
        "status",
        "role",
        "site",
        "team",
        ("expires_at", admin.DateFieldListFilter),
        ("accepted_at", admin.DateFieldListFilter),
    )
    search_fields = (
        "email",
        "site__site_code",
        "site__name",
        "token",
        "invited_by__email",
        "accepted_by__email",
    )
    ordering = ("status", "expires_at", "site__site_code", "email")
    list_select_related = ("site", "role", "team", "invited_by", "accepted_by")
    autocomplete_fields = ("site", "role", "team", "invited_by", "accepted_by")
    fieldsets = (
        (
            "Invitation",
            {
                "fields": (
                    "site",
                    "email",
                    "role",
                    "team",
                    "message",
                    "status",
                )
            },
        ),
        (
            "Timing",
            {
                "fields": (
                    "expires_at",
                    "accepted_at",
                )
            },
        ),
        (
            "Audit",
            {
                "fields": (
                    "invited_by",
                    "accepted_by",
                    "token",
                    "created_at",
                    "updated_at",
                )
            },
        ),
    )

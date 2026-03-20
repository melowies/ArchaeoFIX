from django.contrib import admin, messages
from django.core.exceptions import ValidationError
from django.utils import timezone
from django.utils.html import format_html

from apps.accounts.models import SiteMembership

from .models import (
    ExcavationSite,
    FindSpot,
    PermitRenewalRequest,
    Team,
    WorkUnit,
    WorkUnitAssignment,
)
from .services import get_effective_site_status


class SiteMembershipInline(admin.TabularInline):
    model = SiteMembership
    extra = 0
    show_change_link = True
    autocomplete_fields = ("user", "role", "invited_by")
    fields = (
        "user",
        "role",
        "invited_by",
        "is_active",
        "activated_at",
        "deactivated_at",
    )


class TeamInline(admin.TabularInline):
    model = Team
    extra = 0
    show_change_link = True
    fields = ("name", "description", "is_active")


class WorkUnitSiteFilter(admin.SimpleListFilter):
    title = "site"
    parameter_name = "site"

    def lookups(self, request, model_admin):
        sites = ExcavationSite.objects.filter(
            work_units__assignments__isnull=False
        ).distinct()
        return [(str(site.pk), site.site_code) for site in sites]

    def queryset(self, request, queryset):
        if self.value():
            return queryset.filter(work_unit__site_id=self.value())
        return queryset


class WorkUnitTeamFilter(admin.SimpleListFilter):
    title = "team"
    parameter_name = "team"

    def lookups(self, request, model_admin):
        teams = Team.objects.filter(work_units__assignments__isnull=False).distinct()
        return [(str(team.pk), team.name) for team in teams]

    def queryset(self, request, queryset):
        if self.value():
            return queryset.filter(work_unit__team_id=self.value())
        return queryset


@admin.register(ExcavationSite)
class ExcavationSiteAdmin(admin.ModelAdmin):
    actions = (
        "mark_selected_sites_active",
        "mark_selected_sites_rejected",
        "mark_selected_sites_expired",
    )
    list_display = (
        "id",
        "site_code",
        "name",
        "effective_status_display",
        "permit_number",
        "permit_end_date",
        "created_by",
        "approved_by",
        "approved_at",
    )
    list_filter = (
        "status",
        ("permit_end_date", admin.DateFieldListFilter),
        ("created_at", admin.DateFieldListFilter),
        "created_by",
    )
    search_fields = (
        "site_code",
        "name",
        "description",
        "permit_number",
        "created_by__email",
        "created_by__full_name",
    )
    ordering = ("status", "permit_end_date", "site_code")
    list_select_related = ("created_by", "approved_by")
    autocomplete_fields = ("created_by", "approved_by")
    readonly_fields = (
        "effective_status_display",
        "permit_file_link",
        "created_at",
        "updated_at",
    )
    fieldsets = (
        (
            "Site Details",
            {
                "fields": (
                    "site_code",
                    "name",
                    "description",
                    "status",
                    "effective_status_display",
                )
            },
        ),
        (
            "Permit",
            {
                "fields": (
                    "permit_number",
                    "permit_file",
                    "permit_file_link",
                    "permit_start_date",
                    "permit_end_date",
                )
            },
        ),
        (
            "Lifecycle Review",
            {
                "fields": (
                    "created_by",
                    "approved_by",
                    "approved_at",
                    "rejection_reason",
                )
            },
        ),
        (
            "Metadata",
            {
                "classes": ("collapse",),
                "fields": ("created_at", "updated_at"),
            },
        ),
    )
    inlines = (TeamInline, SiteMembershipInline)

    @admin.display(description="Permit File")
    def permit_file_link(self, obj):
        if not obj.permit_file:
            return "-"
        return format_html(
            '<a href="{}" target="_blank" rel="noopener noreferrer">{}</a>',
            obj.permit_file.url,
            obj.permit_file.name,
        )

    @admin.display(ordering="status", description="Effective Status")
    def effective_status_display(self, obj):
        return get_effective_site_status(obj)

    def get_queryset(self, request):
        return super().get_queryset(request).select_related("created_by", "approved_by")

    def save_model(self, request, obj, form, change):
        previous_status = None
        if change:
            previous_status = ExcavationSite.objects.only("status").get(pk=obj.pk).status

        if obj.status == ExcavationSite.Status.ACTIVE:
            if not obj.approved_by_id:
                obj.approved_by = request.user
            if not obj.approved_at:
                obj.approved_at = timezone.now()
            obj.rejection_reason = ""
        elif obj.status == ExcavationSite.Status.REJECTED:
            obj.approved_by = None
            obj.approved_at = None
        elif obj.status == ExcavationSite.Status.PENDING_APPROVAL and previous_status != obj.status:
            obj.approved_by = None
            obj.approved_at = None

        super().save_model(request, obj, form, change)

    @admin.action(description="Mark selected sites as ACTIVE")
    def mark_selected_sites_active(self, request, queryset):
        updated = 0
        skipped = 0

        for site in queryset:
            if site.status == ExcavationSite.Status.ACTIVE:
                skipped += 1
                continue

            if site.permit_end_date and site.permit_end_date < timezone.localdate():
                skipped += 1
                continue

            site.status = ExcavationSite.Status.ACTIVE
            site.approved_by = request.user
            site.approved_at = timezone.now()
            site.rejection_reason = ""
            try:
                site.full_clean()
            except ValidationError:
                skipped += 1
                continue
            site.save()
            updated += 1

        if updated:
            self.message_user(
                request,
                f"{updated} site(s) marked ACTIVE and approved.",
                level=messages.SUCCESS,
            )
        if skipped:
            self.message_user(
                request,
                f"{skipped} site(s) were skipped because they were already ACTIVE or had expired permits.",
                level=messages.WARNING,
            )

    @admin.action(description="Mark selected sites as REJECTED")
    def mark_selected_sites_rejected(self, request, queryset):
        updated = 0

        for site in queryset:
            site.status = ExcavationSite.Status.REJECTED
            site.approved_by = None
            site.approved_at = None
            if not site.rejection_reason:
                site.rejection_reason = "Rejected via Django admin action."
            site.full_clean()
            site.save()
            updated += 1

        self.message_user(
            request,
            f"{updated} site(s) marked REJECTED.",
            level=messages.SUCCESS,
        )

    @admin.action(description="Mark selected sites as EXPIRED")
    def mark_selected_sites_expired(self, request, queryset):
        updated = 0

        for site in queryset:
            site.status = ExcavationSite.Status.EXPIRED
            site.full_clean()
            site.save()
            updated += 1

        self.message_user(
            request,
            f"{updated} site(s) marked EXPIRED.",
            level=messages.SUCCESS,
        )


@admin.register(Team)
class TeamAdmin(admin.ModelAdmin):
    list_display = ("id", "name", "site", "is_active", "created_at")
    list_filter = ("is_active", "site")
    search_fields = ("name", "description", "site__site_code", "site__name")
    ordering = ("site__site_code", "name")
    list_select_related = ("site",)
    autocomplete_fields = ("site",)
    fieldsets = (
        ("Team", {"fields": ("site", "name", "description")}),
        ("Status", {"fields": ("is_active",)}),
    )


@admin.register(WorkUnit)
class WorkUnitAdmin(admin.ModelAdmin):
    list_display = (
        "id",
        "unit_code",
        "site",
        "team",
        "context_code",
        "qr_value",
        "is_active",
    )
    list_filter = ("site", "team", "is_active")
    search_fields = (
        "unit_code",
        "qr_value",
        "sector",
        "trench",
        "layer",
        "context_code",
        "site__site_code",
        "site__name",
        "team__name",
    )
    ordering = ("site__site_code", "team__name", "unit_code")
    list_select_related = ("site", "team")
    autocomplete_fields = ("site", "team")
    fieldsets = (
        ("Links", {"fields": ("site", "team")}),
        (
            "Context",
            {
                "fields": (
                    "unit_code",
                    "sector",
                    "trench",
                    "layer",
                    "context_code",
                    "description",
                )
            },
        ),
        ("QR / Status", {"fields": ("qr_value", "is_active")}),
    )


@admin.register(WorkUnitAssignment)
class WorkUnitAssignmentAdmin(admin.ModelAdmin):
    actions = ("activate_assignments", "deactivate_assignments")
    list_display = (
        "id",
        "user",
        "site_code",
        "team_name",
        "work_unit",
        "assignment_role",
        "is_active",
        "assigned_at",
    )
    list_filter = (
        "assignment_role",
        "is_active",
        WorkUnitSiteFilter,
        WorkUnitTeamFilter,
        ("assigned_at", admin.DateFieldListFilter),
    )
    search_fields = (
        "user__email",
        "user__full_name",
        "work_unit__unit_code",
        "work_unit__context_code",
        "work_unit__site__site_code",
        "work_unit__site__name",
        "work_unit__team__name",
    )
    ordering = ("work_unit__site__site_code", "work_unit__unit_code", "user__email")
    list_select_related = ("user", "work_unit", "work_unit__site", "work_unit__team")
    autocomplete_fields = ("user", "work_unit")
    fieldsets = (
        ("Assignment", {"fields": ("user", "work_unit", "assignment_role")}),
        ("Status", {"fields": ("is_active", "assigned_at")}),
    )

    @admin.display(description="Site")
    def site_code(self, obj):
        return obj.work_unit.site.site_code

    @admin.display(description="Team")
    def team_name(self, obj):
        return obj.work_unit.team.name

    @admin.action(description="Mark selected assignments active")
    def activate_assignments(self, request, queryset):
        updated = 0
        skipped = 0

        for assignment in queryset.select_related("work_unit", "user"):
            assignment.is_active = True
            try:
                assignment.full_clean()
            except ValidationError:
                skipped += 1
                continue
            assignment.save(update_fields=("is_active", "updated_at"))
            updated += 1

        if updated:
            self.message_user(
                request,
                f"{updated} work unit assignment(s) marked active.",
                level=messages.SUCCESS,
            )
        if skipped:
            self.message_user(
                request,
                f"{skipped} assignment(s) were skipped because the user no longer has an active site membership.",
                level=messages.WARNING,
            )

    @admin.action(description="Mark selected assignments inactive")
    def deactivate_assignments(self, request, queryset):
        updated = queryset.update(is_active=False)
        self.message_user(
            request,
            f"{updated} work unit assignment(s) marked inactive.",
            level=messages.SUCCESS,
        )


@admin.register(FindSpot)
class FindSpotAdmin(admin.ModelAdmin):
    list_display = ("id", "site", "work_unit", "input_method", "qr_value", "created_at")
    list_filter = ("site", "input_method")
    search_fields = ("site__site_code", "work_unit__unit_code", "qr_value", "manual_description")
    autocomplete_fields = ("site", "work_unit")


@admin.register(PermitRenewalRequest)
class PermitRenewalRequestAdmin(admin.ModelAdmin):
    list_display = (
        "id",
        "site",
        "requested_by",
        "status",
        "supporting_file_link",
        "created_at",
    )
    list_filter = ("status", "site", ("created_at", admin.DateFieldListFilter))
    search_fields = (
        "site__site_code",
        "site__name",
        "requested_by__email",
        "requested_by__full_name",
        "note",
    )
    ordering = ("-created_at", "site__site_code")
    list_select_related = ("site", "requested_by")
    autocomplete_fields = ("site", "requested_by")
    readonly_fields = ("supporting_file_link", "created_at", "updated_at")
    fieldsets = (
        ("Request", {"fields": ("site", "requested_by", "status")}),
        ("Details", {"fields": ("note", "supporting_file", "supporting_file_link")}),
        (
            "Metadata",
            {
                "classes": ("collapse",),
                "fields": ("created_at", "updated_at"),
            },
        ),
    )

    @admin.display(description="Supporting File")
    def supporting_file_link(self, obj):
        if not obj.supporting_file:
            return "-"
        return format_html(
            '<a href="{}" target="_blank" rel="noopener noreferrer">{}</a>',
            obj.supporting_file.url,
            obj.supporting_file.name,
        )

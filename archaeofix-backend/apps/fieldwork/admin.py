from django.contrib import admin

from .models import ExcavationSite, FindSpot, Team, WorkUnit, WorkUnitAssignment


@admin.register(ExcavationSite)
class ExcavationSiteAdmin(admin.ModelAdmin):
    list_display = (
        "id",
        "site_code",
        "name",
        "status",
        "permit_number",
        "created_by",
        "approved_by",
        "approved_at",
    )
    list_filter = ("status",)
    search_fields = ("site_code", "name", "description", "permit_number")


@admin.register(Team)
class TeamAdmin(admin.ModelAdmin):
    list_display = ("id", "name", "site", "is_active", "created_at")
    list_filter = ("site", "is_active")
    search_fields = ("name", "site__site_code", "site__name")


@admin.register(WorkUnit)
class WorkUnitAdmin(admin.ModelAdmin):
    list_display = ("id", "unit_code", "site", "team", "qr_value", "is_active")
    list_filter = ("site", "team", "is_active")
    search_fields = ("unit_code", "qr_value", "sector", "trench", "layer", "context_code")


@admin.register(WorkUnitAssignment)
class WorkUnitAssignmentAdmin(admin.ModelAdmin):
    list_display = ("id", "work_unit", "user", "assignment_role", "is_active", "assigned_at")
    list_filter = ("assignment_role", "is_active")
    search_fields = ("work_unit__unit_code", "user__email")


@admin.register(FindSpot)
class FindSpotAdmin(admin.ModelAdmin):
    list_display = ("id", "site", "work_unit", "input_method", "qr_value", "created_at")
    list_filter = ("site", "input_method")
    search_fields = ("site__site_code", "work_unit__unit_code", "qr_value", "manual_description")

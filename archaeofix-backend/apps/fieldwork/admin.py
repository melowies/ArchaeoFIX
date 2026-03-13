from django.contrib import admin

from .models import ExcavationSite, FindSpot, QRTag


@admin.register(ExcavationSite)
class ExcavationSiteAdmin(admin.ModelAdmin):
    list_display = ("code", "name", "country", "region", "created_at")
    search_fields = ("code", "name", "country", "region")


@admin.register(FindSpot)
class FindSpotAdmin(admin.ModelAdmin):
    list_display = ("code", "name", "site", "context", "created_at")
    list_filter = ("site",)
    search_fields = ("code", "name", "context", "site__code", "site__name")


@admin.register(QRTag)
class QRTagAdmin(admin.ModelAdmin):
    list_display = ("code", "site", "find_spot", "is_active", "created_at")
    list_filter = ("is_active", "site")
    search_fields = ("code", "site__code", "find_spot__code", "find_spot__name")

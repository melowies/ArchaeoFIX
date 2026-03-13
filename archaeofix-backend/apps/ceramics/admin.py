from django.contrib import admin

from .models import CeramicFragment, FragmentImage


class FragmentImageInline(admin.TabularInline):
    model = FragmentImage
    extra = 0


@admin.register(CeramicFragment)
class CeramicFragmentAdmin(admin.ModelAdmin):
    list_display = (
        "fragment_code",
        "title",
        "find_spot",
        "status",
        "is_diagnostic",
        "recorded_at",
    )
    list_filter = ("status", "is_diagnostic", "find_spot__site")
    search_fields = (
        "fragment_code",
        "title",
        "description",
        "find_spot__code",
        "find_spot__site__code",
    )
    inlines = [FragmentImageInline]


@admin.register(FragmentImage)
class FragmentImageAdmin(admin.ModelAdmin):
    list_display = ("fragment", "is_primary", "uploaded_by", "created_at")
    list_filter = ("is_primary",)
    search_fields = ("fragment__fragment_code", "caption")

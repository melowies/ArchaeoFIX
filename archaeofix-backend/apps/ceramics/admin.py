from django.contrib import admin

from .models import BrokenEdgeCandidate, CeramicFragment, FragmentImage


class FragmentImageInline(admin.TabularInline):
    model = FragmentImage
    extra = 0


@admin.register(CeramicFragment)
class CeramicFragmentAdmin(admin.ModelAdmin):
    list_display = (
        "id",
        "fragment_code",
        "title",
        "site",
        "work_unit",
        "status",
        "created_by",
        "created_at",
    )
    list_filter = ("status", "site")
    search_fields = (
        "fragment_code",
        "title",
        "description",
        "material",
        "color",
        "site__site_code",
    )
    inlines = [FragmentImageInline]


@admin.register(FragmentImage)
class FragmentImageAdmin(admin.ModelAdmin):
    list_display = ("id", "fragment", "image_order", "is_primary", "uploaded_by")
    list_filter = ("is_primary",)
    search_fields = ("fragment__fragment_code", "caption")


@admin.register(BrokenEdgeCandidate)
class BrokenEdgeCandidateAdmin(admin.ModelAdmin):
    list_display = (
        "id",
        "fragment",
        "candidate_code",
        "proposal_family",
        "score",
        "review_status",
        "reviewed_by",
        "generated_at",
    )
    list_filter = ("review_status", "proposal_family")
    search_fields = ("fragment__fragment_code", "candidate_code", "local_id")
    readonly_fields = ("generated_at", "created_at", "updated_at")

from rest_framework import serializers

from .models import CeramicFragment, FragmentImage


class FragmentImageSerializer(serializers.ModelSerializer):
    fragment_code = serializers.CharField(source="fragment.fragment_code", read_only=True)
    uploaded_by_email = serializers.EmailField(source="uploaded_by.email", read_only=True)

    class Meta:
        model = FragmentImage
        fields = (
            "id",
            "fragment",
            "fragment_code",
            "image",
            "caption",
            "is_primary",
            "uploaded_by",
            "uploaded_by_email",
            "created_at",
            "updated_at",
        )
        read_only_fields = ("uploaded_by",)


class CeramicFragmentSerializer(serializers.ModelSerializer):
    images = FragmentImageSerializer(many=True, read_only=True)
    created_by_email = serializers.EmailField(source="created_by.email", read_only=True)
    site_id = serializers.UUIDField(source="find_spot.site_id", read_only=True)
    find_spot_code = serializers.CharField(source="find_spot.code", read_only=True)
    qr_tag_code = serializers.CharField(source="qr_tag.code", read_only=True)
    embedding_status = serializers.CharField(source="embedding.status", read_only=True)
    match_suggestions_count = serializers.SerializerMethodField()

    class Meta:
        model = CeramicFragment
        fields = (
            "id",
            "fragment_code",
            "title",
            "description",
            "find_spot",
            "find_spot_code",
            "site_id",
            "qr_tag",
            "qr_tag_code",
            "created_by",
            "created_by_email",
            "recorded_at",
            "status",
            "material",
            "ware_type",
            "fabric_description",
            "surface_treatment",
            "color",
            "preservation_state",
            "period",
            "height_mm",
            "width_mm",
            "thickness_mm",
            "weight_g",
            "is_diagnostic",
            "notes",
            "embedding_status",
            "match_suggestions_count",
            "images",
            "created_at",
            "updated_at",
        )
        read_only_fields = ("created_by",)

    def validate(self, attrs):
        find_spot = attrs.get("find_spot") or getattr(self.instance, "find_spot", None)
        qr_tag = attrs.get("qr_tag") or getattr(self.instance, "qr_tag", None)

        if qr_tag:
            try:
                assigned_fragment = qr_tag.fragment
            except CeramicFragment.DoesNotExist:
                assigned_fragment = None

            if assigned_fragment and assigned_fragment != self.instance:
                raise serializers.ValidationError(
                    {"qr_tag": "This QR tag is already linked to another fragment."}
                )

            if find_spot and qr_tag.site_id != find_spot.site_id:
                raise serializers.ValidationError(
                    {"qr_tag": "The QR tag site must match the fragment find spot site."}
                )

            if find_spot and qr_tag.find_spot_id and qr_tag.find_spot_id != find_spot.id:
                raise serializers.ValidationError(
                    {
                        "qr_tag": (
                            "The QR tag find spot must match the fragment find spot when set."
                        )
                    }
                )

        return attrs

    def get_match_suggestions_count(self, obj):
        return obj.match_suggestions.count()

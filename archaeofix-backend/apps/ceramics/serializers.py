from rest_framework import serializers

from .models import BrokenEdgeCandidate, CeramicFragment, FragmentActivity, FragmentImage


class FragmentImageSerializer(serializers.ModelSerializer):
    fragment_code = serializers.CharField(source="fragment.fragment_code", read_only=True)
    uploaded_by_email = serializers.EmailField(source="uploaded_by.email", read_only=True)

    class Meta:
        model = FragmentImage
        fields = (
            "id",
            "fragment",
            "fragment_code",
            "file_path",
            "is_primary",
            "caption",
            "image_order",
            "uploaded_by",
            "uploaded_by_email",
            "created_at",
            "updated_at",
        )
        read_only_fields = ("uploaded_by",)


class CeramicFragmentSerializer(serializers.ModelSerializer):
    images = FragmentImageSerializer(many=True, read_only=True)
    site_code = serializers.CharField(source="site.site_code", read_only=True)
    work_unit_code = serializers.CharField(source="work_unit.unit_code", read_only=True)
    find_spot_code = serializers.CharField(source="find_spot.spot_code", read_only=True)
    created_by_email = serializers.EmailField(source="created_by.email", read_only=True)
    current_reviewer_email = serializers.EmailField(
        source="current_reviewer.email", read_only=True
    )

    class Meta:
        model = CeramicFragment
        fields = (
            "id",
            "fragment_code",
            "title",
            "description",
            "material",
            "color",
            "condition_note",
            "fragment_part",
            "field_note",
            "capture_source",
            "status",
            "site",
            "site_code",
            "work_unit",
            "work_unit_code",
            "find_spot",
            "find_spot_code",
            "created_by",
            "created_by_email",
            "current_reviewer",
            "current_reviewer_email",
            "submitted_for_review_at",
            "finalized_at",
            "images",
            "created_at",
            "updated_at",
        )
        read_only_fields = ("created_by",)

    def validate(self, attrs):
        site = attrs.get("site") or getattr(self.instance, "site", None)
        work_unit = attrs.get("work_unit") or getattr(self.instance, "work_unit", None)
        find_spot = attrs.get("find_spot") or getattr(self.instance, "find_spot", None)

        if site and work_unit and work_unit.site_id != site.id:
            raise serializers.ValidationError(
                {"work_unit": "Selected work unit must belong to the selected site."}
            )

        if site and find_spot and find_spot.site_id != site.id:
            raise serializers.ValidationError(
                {"find_spot": "Selected find spot must belong to the selected site."}
            )

        if work_unit and find_spot and find_spot.work_unit_id and find_spot.work_unit_id != work_unit.id:
            raise serializers.ValidationError(
                {
                    "find_spot": (
                        "When selected find spot has a work unit, it must match fragment work unit."
                    )
                }
            )

        return attrs


class FragmentActivitySerializer(serializers.ModelSerializer):
    fragment_code = serializers.CharField(source="fragment.fragment_code", read_only=True)
    actor_email = serializers.EmailField(source="actor.email", read_only=True, allow_null=True)

    class Meta:
        model = FragmentActivity
        fields = (
            "id",
            "fragment",
            "fragment_code",
            "site",
            "actor",
            "actor_email",
            "action",
            "description",
            "metadata",
            "created_at",
            "updated_at",
        )
        read_only_fields = ("actor",)


class BrokenEdgeCandidateSerializer(serializers.ModelSerializer):
    fragment_code = serializers.CharField(source="fragment.fragment_code", read_only=True)
    image_path = serializers.CharField(source="image.file_path", read_only=True, allow_null=True)
    reviewed_by_email = serializers.EmailField(
        source="reviewed_by.email",
        read_only=True,
        allow_null=True,
    )
    review_status_label = serializers.CharField(source="get_review_status_display", read_only=True)
    proposal_family_label = serializers.CharField(
        source="get_proposal_family_display",
        read_only=True,
    )

    class Meta:
        model = BrokenEdgeCandidate
        fields = (
            "id",
            "fragment",
            "fragment_code",
            "image",
            "image_path",
            "candidate_code",
            "local_id",
            "extraction_version",
            "source_mask_path",
            "source_contour_path",
            "start_contour_index",
            "end_contour_index",
            "contour_points",
            "simplified_points",
            "metrics",
            "score_components",
            "score",
            "proposal_family",
            "proposal_family_label",
            "proposal_source",
            "review_status",
            "review_status_label",
            "review_note",
            "reviewed_by",
            "reviewed_by_email",
            "reviewed_at",
            "generated_at",
            "source_payload",
            "created_at",
            "updated_at",
        )
        read_only_fields = ("reviewed_by", "reviewed_at")

    def validate(self, attrs):
        fragment = attrs.get("fragment") or getattr(self.instance, "fragment", None)
        image = attrs.get("image") or getattr(self.instance, "image", None)
        if fragment and image and image.fragment_id != fragment.id:
            raise serializers.ValidationError(
                {"image": "Selected image must belong to the same fragment."}
            )
        return attrs

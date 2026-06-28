from rest_framework import serializers

from apps.ceramics.models import CeramicFragment, FragmentImage
from apps.fieldwork.models import ContextLocus, FindSpot, QrTag, WorkUnit, WorkUnitAssignment


UNIT_NOT_ASSIGNED_MESSAGE = "This unit is not assigned to you."


class LocationResolveSerializer(serializers.Serializer):
    qr_value = serializers.CharField(max_length=255)


def _resolve_active_qr_tag(site, qr_value):
    return (
        QrTag.objects.filter(site=site, qr_value__iexact=qr_value, is_active=True)
        .select_related(
            "work_unit",
            "context_locus",
            "context_locus__work_unit",
            "find_spot",
            "find_spot__work_unit",
            "find_spot__context_locus",
        )
        .first()
    )


def _validate_qr_provenance(site, work_unit, context_locus, find_spot, qr_value):
    qr_tag = _resolve_active_qr_tag(site, qr_value)
    if qr_tag is None:
        raise serializers.ValidationError(
            {"qr_value": "QR tag could not be resolved in the active site."}
        )

    qr_work_unit = (
        qr_tag.work_unit
        or getattr(qr_tag.context_locus, "work_unit", None)
        or getattr(qr_tag.find_spot, "work_unit", None)
    )
    qr_context_locus = qr_tag.context_locus or getattr(qr_tag.find_spot, "context_locus", None)
    qr_find_spot = qr_tag.find_spot

    if qr_tag.target_type == QrTag.TargetType.UNIT:
        if qr_work_unit is None or work_unit.id != qr_work_unit.id:
            raise serializers.ValidationError(
                {"work_unit_id": "Selected work unit must match the scanned unit QR tag."}
            )
        return qr_tag

    if qr_tag.target_type == QrTag.TargetType.CONTEXT_LOCUS:
        if qr_work_unit is None or work_unit.id != qr_work_unit.id:
            raise serializers.ValidationError(
                {"work_unit_id": "Selected work unit must match the scanned context QR tag."}
            )
        if qr_context_locus is None or context_locus.id != qr_context_locus.id:
            raise serializers.ValidationError(
                {
                    "context_locus_id": (
                        "Selected context/locus must match the scanned context QR tag."
                    )
                }
            )
        return qr_tag

    if qr_find_spot is None or find_spot.id != qr_find_spot.id:
        raise serializers.ValidationError(
            {"find_spot_id": "Selected find spot must match the scanned find spot QR tag."}
        )
    return qr_tag


def validate_assigned_work_unit(membership, work_unit, field_name="work_unit_id"):
    if not WorkUnitAssignment.objects.filter(
        work_unit=work_unit,
        user=membership.user,
        assignment_role=WorkUnitAssignment.AssignmentRole.FIELD_STAFF,
        is_active=True,
    ).exists():
        raise serializers.ValidationError({field_name: UNIT_NOT_ASSIGNED_MESSAGE})


class CurrentSiteFragmentCreateSerializer(serializers.Serializer):
    work_unit_id = serializers.PrimaryKeyRelatedField(
        queryset=WorkUnit.objects.select_related("site"),
        source="work_unit",
    )
    context_locus_id = serializers.PrimaryKeyRelatedField(
        queryset=ContextLocus.objects.select_related("site", "work_unit"),
        source="context_locus",
    )
    find_spot_id = serializers.PrimaryKeyRelatedField(
        queryset=FindSpot.objects.select_related("site", "work_unit", "context_locus"),
        source="find_spot",
    )
    qr_value = serializers.CharField(max_length=255, required=False, allow_blank=True)
    capture_source = serializers.ChoiceField(choices=CeramicFragment.CaptureSource.choices)
    label = serializers.CharField(max_length=150)
    fragment_part = serializers.ChoiceField(choices=CeramicFragment.Part.choices)
    field_note = serializers.CharField()
    workflow_action = serializers.ChoiceField(
        choices=(
            ("SAVE_DRAFT", "Save Draft"),
            ("SUBMIT_FOR_REVIEW", "Submit For Review"),
        )
    )
    photo_labels = serializers.ListField(
        child=serializers.CharField(allow_blank=True, max_length=255),
        required=False,
        allow_empty=True,
    )

    def validate(self, attrs):
        membership = self.context["membership"]
        work_unit = attrs["work_unit"]
        context_locus = attrs["context_locus"]
        find_spot = attrs["find_spot"]

        if work_unit.site_id != membership.site_id:
            raise serializers.ValidationError(
                {"work_unit_id": "Selected work unit must belong to the active site."}
            )
        validate_assigned_work_unit(membership, work_unit)

        if context_locus.site_id != membership.site_id:
            raise serializers.ValidationError(
                {
                    "context_locus_id": (
                        "Selected context/locus must belong to the active site."
                    )
                }
            )

        if find_spot.site_id != membership.site_id:
            raise serializers.ValidationError(
                {"find_spot_id": "Selected find spot must belong to the active site."}
            )

        if context_locus.work_unit_id != work_unit.id:
            raise serializers.ValidationError(
                {
                    "context_locus_id": (
                        "Selected context/locus must belong to the selected work unit."
                    )
                }
            )

        if find_spot.work_unit_id and find_spot.work_unit_id != work_unit.id:
            raise serializers.ValidationError(
                {"find_spot_id": "Selected find spot must belong to the selected work unit."}
            )

        if (
            find_spot.context_locus_id
            and find_spot.context_locus_id != context_locus.id
        ):
            raise serializers.ValidationError(
                {
                    "find_spot_id": (
                        "Selected find spot must belong to the selected context/locus."
                    )
                }
            )

        photos = self.context["request"].FILES.getlist("photos")
        if not photos:
            raise serializers.ValidationError({"photos": "At least one photo is required."})

        qr_value = attrs.get("qr_value", "").strip()
        if (
            attrs["capture_source"] == CeramicFragment.CaptureSource.QR
            and not qr_value
        ):
            raise serializers.ValidationError(
                {"qr_value": "QR value is required when capture source is QR."}
            )
        if attrs["capture_source"] == CeramicFragment.CaptureSource.QR:
            _validate_qr_provenance(
                membership.site,
                work_unit,
                context_locus,
                find_spot,
                qr_value,
            )

        return attrs


class FieldFragmentLocationUpdateSerializer(serializers.Serializer):
    work_unit_id = serializers.PrimaryKeyRelatedField(
        queryset=WorkUnit.objects.select_related("site"),
        source="work_unit",
        required=False,
    )
    context_locus_id = serializers.PrimaryKeyRelatedField(
        queryset=ContextLocus.objects.select_related("site", "work_unit"),
        source="context_locus",
        required=False,
    )
    find_spot_id = serializers.PrimaryKeyRelatedField(
        queryset=FindSpot.objects.select_related("site", "work_unit", "context_locus"),
        source="find_spot",
        required=False,
    )
    qr_value = serializers.CharField(max_length=255, required=False, allow_blank=True)
    capture_source = serializers.ChoiceField(
        choices=CeramicFragment.CaptureSource.choices,
        required=False,
    )

    def validate(self, attrs):
        if not attrs:
            raise serializers.ValidationError("At least one field must be provided.")

        fragment = self.context["fragment"]
        membership = self.context["membership"]
        work_unit = attrs.get("work_unit") or fragment.work_unit
        find_spot = attrs.get("find_spot") or fragment.find_spot
        capture_source = attrs.get("capture_source", fragment.capture_source)
        qr_value = attrs.get("qr_value", fragment.captured_qr_value).strip()
        context_locus = attrs.get("context_locus") or getattr(
            find_spot,
            "context_locus",
            None,
        )

        if work_unit is None or find_spot is None or context_locus is None:
            raise serializers.ValidationError(
                "Location updates require work unit, context/locus, and find spot."
            )

        if work_unit.site_id != membership.site_id:
            raise serializers.ValidationError(
                {"work_unit_id": "Selected work unit must belong to the active site."}
            )
        validate_assigned_work_unit(membership, work_unit)

        if context_locus.site_id != membership.site_id:
            raise serializers.ValidationError(
                {
                    "context_locus_id": (
                        "Selected context/locus must belong to the active site."
                    )
                }
            )

        if find_spot.site_id != membership.site_id:
            raise serializers.ValidationError(
                {"find_spot_id": "Selected find spot must belong to the active site."}
            )

        if context_locus.work_unit_id != work_unit.id:
            raise serializers.ValidationError(
                {
                    "context_locus_id": (
                        "Selected context/locus must belong to the selected work unit."
                    )
                }
            )

        if find_spot.work_unit_id and find_spot.work_unit_id != work_unit.id:
            raise serializers.ValidationError(
                {"find_spot_id": "Selected find spot must belong to the selected work unit."}
            )

        if (
            find_spot.context_locus_id
            and find_spot.context_locus_id != context_locus.id
        ):
            raise serializers.ValidationError(
                {
                    "find_spot_id": (
                        "Selected find spot must belong to the selected context/locus."
                    )
                }
            )

        if capture_source == CeramicFragment.CaptureSource.QR and not qr_value:
            raise serializers.ValidationError(
                {"qr_value": "QR value is required when capture source is QR."}
            )
        if capture_source == CeramicFragment.CaptureSource.QR:
            _validate_qr_provenance(
                membership.site,
                work_unit,
                context_locus,
                find_spot,
                qr_value,
            )

        return attrs


class FieldFragmentBasicInfoUpdateSerializer(serializers.Serializer):
    label = serializers.CharField(max_length=150, required=False)
    fragment_part = serializers.ChoiceField(
        choices=CeramicFragment.Part.choices,
        required=False,
    )

    def validate(self, attrs):
        if not attrs:
            raise serializers.ValidationError("At least one field must be provided.")
        return attrs


class FieldFragmentFieldNoteUpdateSerializer(serializers.Serializer):
    field_note = serializers.CharField()


class FieldFragmentPhotoCreateSerializer(serializers.ModelSerializer):
    file_path = serializers.FileField()
    caption = serializers.CharField(required=False, allow_blank=True)

    class Meta:
        model = FragmentImage
        fields = ("file_path", "caption")


class FieldFragmentPhotoReorderSerializer(serializers.Serializer):
    photo_ids = serializers.ListField(
        child=serializers.IntegerField(min_value=1),
        allow_empty=False,
    )

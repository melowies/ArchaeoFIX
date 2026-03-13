from rest_framework import serializers

from .models import ExcavationSite, FindSpot, QRTag


class ExcavationSiteSerializer(serializers.ModelSerializer):
    class Meta:
        model = ExcavationSite
        fields = (
            "id",
            "name",
            "code",
            "description",
            "country",
            "region",
            "location_notes",
            "latitude",
            "longitude",
            "created_at",
            "updated_at",
        )


class FindSpotSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.code", read_only=True)
    site_name = serializers.CharField(source="site.name", read_only=True)

    class Meta:
        model = FindSpot
        fields = (
            "id",
            "site",
            "site_code",
            "site_name",
            "code",
            "name",
            "context",
            "manual_location_description",
            "latitude",
            "longitude",
            "notes",
            "created_at",
            "updated_at",
        )


class QRTagSerializer(serializers.ModelSerializer):
    site_code = serializers.CharField(source="site.code", read_only=True)
    find_spot_code = serializers.CharField(source="find_spot.code", read_only=True)
    fragment_id = serializers.UUIDField(source="fragment.id", read_only=True)

    class Meta:
        model = QRTag
        fields = (
            "id",
            "code",
            "site",
            "site_code",
            "find_spot",
            "find_spot_code",
            "fragment_id",
            "notes",
            "is_active",
            "created_at",
            "updated_at",
        )

    def validate(self, attrs):
        site = attrs.get("site") or getattr(self.instance, "site", None)
        find_spot = attrs.get("find_spot") or getattr(self.instance, "find_spot", None)

        if site and find_spot and find_spot.site_id != site.id:
            raise serializers.ValidationError(
                {"find_spot": "The selected find spot must belong to the selected site."}
            )

        return attrs

from django.conf import settings
from django.utils import timezone


DEFAULT_PERMIT_EXPIRING_SOON_DAYS = 30


def get_effective_site_status(site, on_date=None):
    """Resolve the site lifecycle used by auth and business rules.

    The database still stores the workflow status explicitly, but expired permit
    dates can override ACTIVE-like states into EXPIRED at read time.
    """

    effective_date = on_date or timezone.localdate()

    if site.status == site.Status.REJECTED:
        return site.Status.REJECTED

    if site.status == site.Status.PENDING_APPROVAL:
        return site.Status.PENDING_APPROVAL

    if site.permit_end_date and site.permit_end_date < effective_date:
        return site.Status.EXPIRED

    return site.status


def is_site_effectively_active(site, on_date=None):
    return get_effective_site_status(site, on_date=on_date) == site.Status.ACTIVE


def is_site_permit_expiring_soon(site, threshold_days=None, on_date=None):
    effective_date = on_date or timezone.localdate()
    expiry_threshold_days = threshold_days
    if expiry_threshold_days is None:
        expiry_threshold_days = getattr(
            settings,
            "SITE_PERMIT_EXPIRING_SOON_DAYS",
            DEFAULT_PERMIT_EXPIRING_SOON_DAYS,
        )

    if not site.permit_end_date:
        return False

    if not is_site_effectively_active(site, on_date=effective_date):
        return False

    days_until_expiry = (site.permit_end_date - effective_date).days
    return 0 <= days_until_expiry <= expiry_threshold_days

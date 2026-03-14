from rest_framework.permissions import SAFE_METHODS, BasePermission


class IsAuthenticatedReadOnlyOrReferenceManager(BasePermission):
    """
    Read access for any authenticated user.
    Write access for admin and archaeologist roles.
    """

    message = "Only admin or archaeologist users can modify reference data."

    def has_permission(self, request, view):
        user = request.user
        if not user or not user.is_authenticated:
            return False
        if request.method in SAFE_METHODS:
            return True
        return getattr(user, "can_manage_reference_data", False)


class IsAuthenticatedReadOnlyOrFragmentEditor(BasePermission):
    """
    Read access for any authenticated user.
    Create access for any authenticated user.
    Update access for admin/archaeologist on any object.
    Update access for field_staff only on owned objects.
    Delete access for admin and archaeologist roles only.
    """

    message = "You do not have permission to modify this fragment resource."

    def _is_reference_manager(self, user):
        return bool(
            user
            and user.is_authenticated
            and getattr(user, "can_manage_reference_data", False)
        )

    def _is_fragment_owner(self, user, obj):
        return getattr(obj, "created_by_id", None) == user.id

    def _is_fragment_image_owner(self, user, obj):
        if getattr(obj, "uploaded_by_id", None) == user.id:
            return True

        fragment = getattr(obj, "fragment", None)
        return getattr(fragment, "created_by_id", None) == user.id

    def _is_owner(self, user, obj):
        if hasattr(obj, "fragment_id"):
            return self._is_fragment_image_owner(user, obj)
        return self._is_fragment_owner(user, obj)

    def has_permission(self, request, view):
        user = request.user
        if not user or not user.is_authenticated:
            return False
        if request.method in SAFE_METHODS:
            return True
        if request.method == "DELETE":
            return self._is_reference_manager(user)
        return True

    def has_object_permission(self, request, view, obj):
        user = request.user

        if request.method in SAFE_METHODS:
            return True
        if self._is_reference_manager(user):
            return True
        if request.method == "DELETE":
            return False

        return self._is_owner(user, obj)


class IsAuthenticatedAndReferenceManager(BasePermission):
    message = "Only admin or archaeologist users can perform this action."

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and getattr(user, "can_manage_reference_data", False)
        )

import 'package:flutter/foundation.dart';

class User {
  const User({
    required this.id,
    required this.email,
    required this.fullName,
    required this.isSuperuser,
    required this.isActive,
    this.activeRole,
    this.isSupervisor = false,
    this.activeSiteId,
    this.activeSiteCode,
    this.activeSiteName,
    this.activeSiteStatus,
    this.activeMembership,
    this.siteMemberships = const <UserSiteMembership>[],
    this.membershipsListProvided = false,
    this.membershipsSourceKey,
  });

  final String id;
  final String email;
  final String fullName;
  final bool isSuperuser;
  final bool isActive;
  final String? activeRole;
  final bool isSupervisor;
  final String? activeSiteId;
  final String? activeSiteCode;
  final String? activeSiteName;
  final String? activeSiteStatus;
  final UserSiteMembership? activeMembership;
  final List<UserSiteMembership> siteMemberships;
  final bool membershipsListProvided;
  final String? membershipsSourceKey;

  String get displayName {
    return fullName.trim().isEmpty ? email : fullName.trim();
  }

  String get accountBadge {
    if (isSuperuser) {
      return 'Superuser';
    }
    if (activeRole != null && activeRole!.trim().isNotEmpty) {
      return activeRole!;
    }
    return 'Standard user';
  }

  String get normalizedActiveRole {
    return (activeRole ?? activeMembership?.role ?? '').trim().toLowerCase();
  }

  bool get hasActiveMembership => activeMembership != null;

  bool get isExpertArchaeologist {
    return normalizedActiveRole == 'expert archaeologist';
  }

  bool get isFieldStaff {
    return hasActiveMembership && !isSupervisor && !isExpertArchaeologist;
  }

  static bool _asBool(dynamic value) {
    if (value is bool) {
      return value;
    }
    if (value is String) {
      return value.toLowerCase() == 'true';
    }
    if (value is num) {
      return value != 0;
    }
    return false;
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return const <String, dynamic>{};
  }

  static String _asString(dynamic value) {
    return value == null ? '' : value.toString();
  }

  factory User.fromJson(Map<String, dynamic> json) {
    final wrappedUser = _asMap(json['user']);
    final userJson = wrappedUser.isNotEmpty ? wrappedUser : json;
    final activeMembershipJson = _asMap(json['active_membership']);
    final activeMembership = activeMembershipJson.isNotEmpty
        ? UserSiteMembership.fromActiveMembershipJson(
            activeMembershipJson,
            isCurrentSite: true,
          )
        : null;
    final membershipsResult = UserSiteMembership._resolveMemberships(
      json,
      activeMembership: activeMembership,
    );

    debugPrint(
      '[Auth] /auth/me keys=${json.keys.toList()} active_membership=${activeMembershipJson.isNotEmpty} '
      'membership_key=${membershipsResult.sourceKey ?? 'missing'} '
      'membership_list_provided=${membershipsResult.listProvided} '
      'parsed_memberships=${membershipsResult.memberships.length}',
    );

    return User(
      id: _asString(userJson['id']),
      email: _asString(userJson['email']),
      fullName: _asString(userJson['full_name']),
      isSuperuser: _asBool(userJson['is_superuser']),
      isActive: wrappedUser.isNotEmpty ? true : _asBool(userJson['is_active']),
      activeRole: activeMembership?.role,
      isSupervisor: activeMembership?.isSupervisor ?? false,
      activeSiteId: activeMembership?.siteId,
      activeSiteCode: activeMembership?.siteCode,
      activeSiteName: activeMembership?.siteName,
      activeSiteStatus: activeMembership?.siteStatus,
      activeMembership: activeMembership,
      siteMemberships: membershipsResult.memberships,
      membershipsListProvided: membershipsResult.listProvided,
      membershipsSourceKey: membershipsResult.sourceKey,
    );
  }
}

class UserSiteMembership {
  const UserSiteMembership({
    required this.id,
    required this.role,
    required this.siteId,
    required this.siteCode,
    required this.siteName,
    required this.siteStatus,
    required this.isSupervisor,
    this.membershipIsActive = true,
    this.permitExpiresAt,
    this.isCurrentSite = false,
  });

  final String id;
  final String role;
  final String siteId;
  final String siteCode;
  final String siteName;
  final String siteStatus;
  final bool isSupervisor;
  final bool membershipIsActive;
  final String? permitExpiresAt;
  final bool isCurrentSite;

  UserSiteMembership copyWith({
    String? id,
    String? role,
    String? siteId,
    String? siteCode,
    String? siteName,
    String? siteStatus,
    bool? isSupervisor,
    bool? membershipIsActive,
    String? permitExpiresAt,
    bool? isCurrentSite,
  }) {
    return UserSiteMembership(
      id: id ?? this.id,
      role: role ?? this.role,
      siteId: siteId ?? this.siteId,
      siteCode: siteCode ?? this.siteCode,
      siteName: siteName ?? this.siteName,
      siteStatus: siteStatus ?? this.siteStatus,
      isSupervisor: isSupervisor ?? this.isSupervisor,
      membershipIsActive: membershipIsActive ?? this.membershipIsActive,
      permitExpiresAt: permitExpiresAt ?? this.permitExpiresAt,
      isCurrentSite: isCurrentSite ?? this.isCurrentSite,
    );
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return const <String, dynamic>{};
  }

  static String _asString(dynamic value) {
    return value == null ? '' : value.toString();
  }

  static bool _asBool(dynamic value) {
    if (value is bool) {
      return value;
    }
    if (value is String) {
      return value.toLowerCase() == 'true';
    }
    if (value is num) {
      return value != 0;
    }
    return false;
  }

  static String _normalizeRole(dynamic rawRole, {bool isSupervisor = false}) {
    if (isSupervisor) {
      return 'Supervisor';
    }

    final role = _asString(rawRole).trim();
    if (role.isEmpty) {
      return '';
    }

    final normalized = role.replaceAll('_', ' ').toLowerCase();
    return normalized
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }

  factory UserSiteMembership.fromActiveMembershipJson(
    Map<String, dynamic> json, {
    bool isCurrentSite = false,
  }) {
    final site = _asMap(json['site']);
    final isSupervisor = _asBool(json['is_supervisor']);

    return UserSiteMembership(
      id: _asString(json['id']),
      role: _normalizeRole(json['role'], isSupervisor: isSupervisor),
      siteId: _asString(site['id']),
      siteCode: _asString(site['site_code']),
      siteName: _asString(site['name']),
      siteStatus: _asString(site['status']),
      isSupervisor: isSupervisor,
      membershipIsActive: true,
      permitExpiresAt: _asString(site['permit_expires_at']).trim().isEmpty
          ? null
          : _asString(site['permit_expires_at']),
      isCurrentSite: isCurrentSite,
    );
  }

  factory UserSiteMembership.fromMembershipJson(
    Map<String, dynamic> json, {
    UserSiteMembership? activeMembership,
  }) {
    final site = _asMap(json['site']);
    final fallbackSiteId = _asString(json['site']);
    final siteId = _asString(site['id']).isNotEmpty
        ? _asString(site['id'])
        : fallbackSiteId;
    final siteCode = _asString(site['site_code']).isNotEmpty
        ? _asString(site['site_code'])
        : _asString(json['site_code']);
    final siteName = _asString(site['name']).isNotEmpty
        ? _asString(site['name'])
        : _asString(json['site_name']);
    final siteStatus = _asString(site['status']);
    final roleName = _asString(json['role_name']).isNotEmpty
        ? _asString(json['role_name'])
        : _asString(json['role']);
    final isSupervisor = _normalizeRole(roleName).toLowerCase() == 'supervisor';
    final permitExpiresAt = _asString(site['permit_expires_at']).trim().isEmpty
        ? null
        : _asString(site['permit_expires_at']);

    final membership = UserSiteMembership(
      id: _asString(json['id']),
      role: _normalizeRole(roleName, isSupervisor: isSupervisor),
      siteId: siteId,
      siteCode: siteCode,
      siteName: siteName,
      siteStatus: siteStatus,
      isSupervisor: isSupervisor,
      membershipIsActive: json.containsKey('is_active')
          ? _asBool(json['is_active'])
          : true,
      permitExpiresAt: permitExpiresAt,
      isCurrentSite: false,
    );

    if (activeMembership == null) {
      return membership;
    }

    final matchesActiveMembership =
        membership.id.isNotEmpty && membership.id == activeMembership.id;
    final matchesActiveSite =
        membership.siteId.isNotEmpty &&
        membership.siteId == activeMembership.siteId;

    return membership.copyWith(
      isCurrentSite: matchesActiveMembership || matchesActiveSite,
      role: membership.role.isNotEmpty
          ? membership.role
          : activeMembership.role,
      permitExpiresAt:
          membership.permitExpiresAt ?? activeMembership.permitExpiresAt,
      siteStatus: membership.siteStatus.isNotEmpty
          ? membership.siteStatus
          : activeMembership.siteStatus,
    );
  }

  static _MembershipParseResult _resolveMemberships(
    Map<String, dynamic> json, {
    UserSiteMembership? activeMembership,
  }) {
    for (final key in const [
      'memberships',
      'siteMemberships',
      'site_memberships',
    ]) {
      if (!json.containsKey(key)) {
        continue;
      }

      final rawList = json[key];
      if (rawList is! List) {
        debugPrint(
          '[Auth] Membership payload for key=$key was not a list. Treating as empty.',
        );
        return _MembershipParseResult(
          memberships: <UserSiteMembership>[],
          listProvided: true,
          sourceKey: key,
        );
      }

      final memberships = rawList
          .map((item) => _asMap(item))
          .where((item) => item.isNotEmpty)
          .map(
            (item) => UserSiteMembership.fromMembershipJson(
              item,
              activeMembership: activeMembership,
            ),
          )
          .toList(growable: false);

      return _MembershipParseResult(
        memberships: memberships,
        listProvided: true,
        sourceKey: key,
      );
    }

    return const _MembershipParseResult(
      memberships: <UserSiteMembership>[],
      listProvided: false,
      sourceKey: null,
    );
  }
}

class _MembershipParseResult {
  const _MembershipParseResult({
    required this.memberships,
    required this.listProvided,
    required this.sourceKey,
  });

  final List<UserSiteMembership> memberships;
  final bool listProvided;
  final String? sourceKey;
}

class ExpertQueueQuery {
  const ExpertQueueQuery({
    this.search = '',
    this.status = '',
    this.aiOnly = false,
  });

  final String search;
  final String status;
  final bool aiOnly;

  ExpertQueueQuery copyWith({
    String? search,
    String? status,
    bool? aiOnly,
  }) {
    return ExpertQueueQuery(
      search: search ?? this.search,
      status: status ?? this.status,
      aiOnly: aiOnly ?? this.aiOnly,
    );
  }

  Map<String, dynamic> toQueryParameters() {
    final normalizedStatus = normalizeStatus(status);
    return {
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (normalizedStatus.isNotEmpty) 'status': normalizedStatus,
      if (aiOnly) 'ai_only': true,
    };
  }

  static String normalizeStatus(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      return '';
    }

    final key = normalized
        .replaceAll('-', '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .toLowerCase();
    return switch (key) {
      'pending' || 'pending_review' => 'pending',
      'in_review' || 'under_review' || 'ai_suggested' => 'in_review',
      'matched' ||
      'match' ||
      'accept' ||
      'accepted' ||
      'approved' ||
      'approved_match' ||
      'match_approved' => 'matched',
      'rejected' ||
      'reject' ||
      'rejected_match' ||
      'match_rejected' => 'rejected',
      'needs_attention' ||
      'needs_review' ||
      'needs_more_review' ||
      'more_review_requested' => 'needs_attention',
      _ => key,
    };
  }
}

class ExpertActivityQuery {
  const ExpertActivityQuery({
    this.person = '',
    this.role = 'ALL',
    this.activityType = '',
    this.unitCode = '',
    this.dateFrom,
    this.dateTo,
  });

  final String person;
  final String role;
  final String activityType;
  final String unitCode;
  final DateTime? dateFrom;
  final DateTime? dateTo;

  ExpertActivityQuery copyWith({
    String? person,
    String? role,
    String? activityType,
    String? unitCode,
    DateTime? dateFrom,
    DateTime? dateTo,
    bool clearDateFrom = false,
    bool clearDateTo = false,
  }) {
    return ExpertActivityQuery(
      person: person ?? this.person,
      role: role ?? this.role,
      activityType: activityType ?? this.activityType,
      unitCode: unitCode ?? this.unitCode,
      dateFrom: clearDateFrom ? null : (dateFrom ?? this.dateFrom),
      dateTo: clearDateTo ? null : (dateTo ?? this.dateTo),
    );
  }

  Map<String, dynamic> toQueryParameters() {
    return {
      if (person.trim().isNotEmpty) 'person': person.trim(),
      if (role.trim().isNotEmpty && role.trim().toUpperCase() != 'ALL')
        'role': role.trim(),
      if (activityType.trim().isNotEmpty) 'activity_type': activityType.trim(),
      if (unitCode.trim().isNotEmpty) 'unit_code': unitCode.trim(),
      if (dateFrom != null) 'date_from': ExpertJson.formatDate(dateFrom!),
      if (dateTo != null) 'date_to': ExpertJson.formatDate(dateTo!),
    };
  }
}

class ExpertMatchExplorerQuery {
  const ExpertMatchExplorerQuery({
    this.mode = 'ai',
    this.search = '',
    this.siteId,
    this.unitId,
    this.material = '',
    this.context = '',
    this.dateFrom,
    this.dateTo,
  });

  final String mode;
  final String search;
  final int? siteId;
  final int? unitId;
  final String material;
  final String context;
  final DateTime? dateFrom;
  final DateTime? dateTo;

  ExpertMatchExplorerQuery copyWith({
    String? mode,
    String? search,
    int? siteId,
    int? unitId,
    String? material,
    String? context,
    DateTime? dateFrom,
    DateTime? dateTo,
    bool clearSiteId = false,
    bool clearUnitId = false,
    bool clearDateFrom = false,
    bool clearDateTo = false,
  }) {
    return ExpertMatchExplorerQuery(
      mode: mode ?? this.mode,
      search: search ?? this.search,
      siteId: clearSiteId ? null : (siteId ?? this.siteId),
      unitId: clearUnitId ? null : (unitId ?? this.unitId),
      material: material ?? this.material,
      context: context ?? this.context,
      dateFrom: clearDateFrom ? null : (dateFrom ?? this.dateFrom),
      dateTo: clearDateTo ? null : (dateTo ?? this.dateTo),
    );
  }

  Map<String, dynamic> toQueryParameters() {
    return {
      'mode': mode.trim().isEmpty ? 'ai' : mode.trim(),
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (siteId != null) 'site': siteId,
      if (unitId != null) 'unit': unitId,
      if (material.trim().isNotEmpty) 'material': material.trim(),
      if (context.trim().isNotEmpty) 'context': context.trim(),
      if (dateFrom != null) 'date_from': ExpertJson.formatDate(dateFrom!),
      if (dateTo != null) 'date_to': ExpertJson.formatDate(dateTo!),
    };
  }
}

abstract final class ExpertJson {
  static Map<String, dynamic> asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return const <String, dynamic>{};
  }

  static Map<String, dynamic>? asNullableMap(dynamic value) {
    final map = asMap(value);
    return map.isEmpty ? null : map;
  }

  static List<dynamic> asList(dynamic value) {
    return value is List ? value : const <dynamic>[];
  }

  static String asString(dynamic value) {
    return value == null ? '' : value.toString();
  }

  static String? asNullableString(dynamic value) {
    final normalized = asString(value).trim();
    return normalized.isEmpty ? null : normalized;
  }

  static bool asBool(dynamic value) {
    if (value is bool) {
      return value;
    }
    if (value is num) {
      return value != 0;
    }
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      return normalized == 'true' || normalized == '1';
    }
    return false;
  }

  static int asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(asString(value)) ?? 0;
  }

  static int? asNullableInt(dynamic value) {
    if (value == null) {
      return null;
    }
    return int.tryParse(asString(value));
  }

  static double asDouble(dynamic value) {
    if (value is double) {
      return value;
    }
    if (value is num) {
      return value.toDouble();
    }
    return double.tryParse(asString(value)) ?? 0;
  }

  static double? asNullableDouble(dynamic value) {
    if (value == null) {
      return null;
    }
    if (value is num) {
      return value.toDouble();
    }
    return double.tryParse(asString(value));
  }

  static DateTime? asDateTime(dynamic value) {
    final normalized = asString(value).trim();
    if (normalized.isEmpty) {
      return null;
    }
    return DateTime.tryParse(normalized);
  }

  static String formatDate(DateTime value) {
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

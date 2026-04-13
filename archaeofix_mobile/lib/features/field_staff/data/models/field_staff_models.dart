import 'dart:io';

import '../../../../shared/models/unit_geometry.dart';

class FieldSiteSummary {
  const FieldSiteSummary({
    required this.id,
    required this.siteCode,
    required this.name,
    required this.status,
    required this.statusLabel,
  });

  final int id;
  final String siteCode;
  final String name;
  final String status;
  final String statusLabel;

  factory FieldSiteSummary.fromJson(Map<String, dynamic> json) {
    return FieldSiteSummary(
      id: _asInt(json['id']),
      siteCode: _asString(json['site_code']),
      name: _asString(json['name']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
    );
  }
}

class FieldPermitSummary {
  const FieldPermitSummary({
    required this.permitNumber,
    required this.status,
    required this.statusLabel,
    required this.permitInfo,
    required this.isPermitExpiringSoon,
    this.permitStartDate,
    this.permitEndDate,
  });

  final String permitNumber;
  final String status;
  final String statusLabel;
  final String permitInfo;
  final bool isPermitExpiringSoon;
  final DateTime? permitStartDate;
  final DateTime? permitEndDate;

  factory FieldPermitSummary.fromJson(Map<String, dynamic> json) {
    return FieldPermitSummary(
      permitNumber: _asString(json['permit_number']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      permitInfo: _asString(json['permit_info']),
      isPermitExpiringSoon: _asBool(json['is_permit_expiring_soon']),
      permitStartDate: _asDateTime(json['permit_start_date']),
      permitEndDate: _asDateTime(json['permit_end_date']),
    );
  }
}

class FieldActivityItem {
  const FieldActivityItem({
    required this.id,
    required this.fragmentId,
    required this.fragmentCode,
    required this.action,
    required this.actionLabel,
    required this.description,
    this.createdAt,
  });

  final int id;
  final int fragmentId;
  final String fragmentCode;
  final String action;
  final String actionLabel;
  final String description;
  final DateTime? createdAt;

  factory FieldActivityItem.fromJson(Map<String, dynamic> json) {
    return FieldActivityItem(
      id: _asInt(json['id']),
      fragmentId: _asInt(json['fragment_id']),
      fragmentCode: _asString(json['fragment_code']),
      action: _asString(json['action']),
      actionLabel: _asString(json['action_label']),
      description: _asString(json['description']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class FieldQuickActions {
  const FieldQuickActions({
    required this.canCreateFragment,
    required this.canSwitchSite,
  });

  final bool canCreateFragment;
  final bool canSwitchSite;

  factory FieldQuickActions.fromJson(Map<String, dynamic> json) {
    return FieldQuickActions(
      canCreateFragment: _asBool(json['can_create_fragment']),
      canSwitchSite: _asBool(json['can_switch_site']),
    );
  }
}

class FieldHomeData {
  const FieldHomeData({
    required this.activeSiteSummary,
    required this.currentRole,
    required this.currentRoleLabel,
    required this.permitSummary,
    required this.assignedUnitsCount,
    required this.draftFragmentsCount,
    required this.inReviewFragmentsCount,
    required this.recentFragmentActivity,
    required this.quickActions,
  });

  final FieldSiteSummary activeSiteSummary;
  final String currentRole;
  final String currentRoleLabel;
  final FieldPermitSummary permitSummary;
  final int assignedUnitsCount;
  final int draftFragmentsCount;
  final int inReviewFragmentsCount;
  final List<FieldActivityItem> recentFragmentActivity;
  final FieldQuickActions quickActions;

  factory FieldHomeData.fromJson(Map<String, dynamic> json) {
    return FieldHomeData(
      activeSiteSummary: FieldSiteSummary.fromJson(
        _asMap(json['active_site_summary']),
      ),
      currentRole: _asString(json['current_role']),
      currentRoleLabel: _asString(json['current_role_label']),
      permitSummary: FieldPermitSummary.fromJson(
        _asMap(json['permit_summary']),
      ),
      assignedUnitsCount: _asInt(json['assigned_units_count']),
      draftFragmentsCount: _asInt(json['draft_fragments_count']),
      inReviewFragmentsCount: _asInt(json['in_review_fragments_count']),
      recentFragmentActivity: _asList(json['recent_fragment_activity'])
          .map((item) => FieldActivityItem.fromJson(_asMap(item)))
          .toList(growable: false),
      quickActions: FieldQuickActions.fromJson(_asMap(json['quick_actions'])),
    );
  }
}

class AssignedUnit {
  const AssignedUnit({
    required this.id,
    required this.unitCode,
    required this.title,
    required this.status,
    required this.statusLabel,
    required this.contextCode,
    required this.recentFragmentCount,
    required this.operationalNote,
    required this.geometry,
  });

  final int id;
  final String unitCode;
  final String title;
  final String status;
  final String statusLabel;
  final String contextCode;
  final int recentFragmentCount;
  final String operationalNote;
  final UnitGeometry geometry;

  bool get hasMapGeometry => geometry.hasAnyGeometry;

  factory AssignedUnit.fromJson(Map<String, dynamic> json) {
    return AssignedUnit(
      id: _asInt(json['id']),
      unitCode: _asString(json['unit_code']),
      title: _asString(json['title']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      contextCode: _asString(json['context_code']),
      recentFragmentCount: _asInt(json['recent_fragment_count']),
      operationalNote: _asString(json['operational_note']),
      geometry: UnitGeometry.fromJson(json),
    );
  }
}

class AssignedUnitsData {
  const AssignedUnitsData({required this.site, required this.assignedUnits});

  final FieldSiteSummary site;
  final List<AssignedUnit> assignedUnits;

  factory AssignedUnitsData.fromJson(Map<String, dynamic> json) {
    return AssignedUnitsData(
      site: FieldSiteSummary.fromJson(_asMap(json['site'])),
      assignedUnits: _asList(json['assigned_units'])
          .map((item) => AssignedUnit.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class FieldLocationUnitSummary {
  const FieldLocationUnitSummary({
    required this.id,
    required this.unitCode,
    required this.title,
    required this.geometry,
    this.contextCode = '',
    this.status = '',
    this.statusLabel = '',
  });

  final int id;
  final String unitCode;
  final String title;
  final String contextCode;
  final String status;
  final String statusLabel;
  final UnitGeometry geometry;

  factory FieldLocationUnitSummary.fromJson(Map<String, dynamic> json) {
    return FieldLocationUnitSummary(
      id: _asInt(json['id']),
      unitCode: _asString(json['unit_code']),
      title: _asString(json['title']),
      contextCode: _asString(json['context_code']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      geometry: UnitGeometry.fromJson(json),
    );
  }
}

class FieldLocationContextSummary {
  const FieldLocationContextSummary({
    required this.id,
    required this.code,
    required this.title,
  });

  final int id;
  final String code;
  final String title;

  factory FieldLocationContextSummary.fromJson(Map<String, dynamic> json) {
    return FieldLocationContextSummary(
      id: _asInt(json['id']),
      code: _asString(json['code']),
      title: _asString(json['title']),
    );
  }
}

class FieldLocationFindSpotSummary {
  const FieldLocationFindSpotSummary({
    required this.id,
    required this.spotCode,
    required this.title,
    required this.operationalNote,
    required this.inputMethod,
    required this.inputMethodLabel,
  });

  final int id;
  final String spotCode;
  final String title;
  final String operationalNote;
  final String inputMethod;
  final String inputMethodLabel;

  factory FieldLocationFindSpotSummary.fromJson(Map<String, dynamic> json) {
    return FieldLocationFindSpotSummary(
      id: _asInt(json['id']),
      spotCode: _asString(json['spot_code']),
      title: _asString(json['title']),
      operationalNote: _asString(json['operational_note']),
      inputMethod: _asString(json['input_method']),
      inputMethodLabel: _asString(json['input_method_label']),
    );
  }
}

class FieldResolvedLocation {
  const FieldResolvedLocation({
    required this.captureSource,
    required this.captureSourceLabel,
    required this.pathLabel,
    this.qrValue,
    this.qrTagTargetType,
    this.qrTagTargetTypeLabel = '',
    this.site,
    this.unit,
    this.contextLocus,
    this.findSpot,
  });

  final String captureSource;
  final String captureSourceLabel;
  final String pathLabel;
  final String? qrValue;
  final String? qrTagTargetType;
  final String qrTagTargetTypeLabel;
  final FieldSiteSummary? site;
  final FieldLocationUnitSummary? unit;
  final FieldLocationContextSummary? contextLocus;
  final FieldLocationFindSpotSummary? findSpot;

  bool get isComplete =>
      site != null && unit != null && contextLocus != null && findSpot != null;

  factory FieldResolvedLocation.fromJson(Map<String, dynamic> json) {
    final siteJson = _asMap(json['site']);
    final unitJson = _asMap(json['unit']);
    final contextJson = _asMap(json['context_locus']);
    final findSpotJson = _asMap(json['find_spot']);
    return FieldResolvedLocation(
      captureSource: _asString(json['capture_source']),
      captureSourceLabel: _asString(json['capture_source_label']),
      pathLabel: _asString(json['path_label']),
      qrValue: _nullableString(json['qr_value']),
      qrTagTargetType: _nullableString(json['qr_tag_target_type']),
      qrTagTargetTypeLabel: _asString(json['qr_tag_target_type_label']),
      site: siteJson.isEmpty ? null : FieldSiteSummary.fromJson(siteJson),
      unit: unitJson.isEmpty
          ? null
          : FieldLocationUnitSummary.fromJson(unitJson),
      contextLocus: contextJson.isEmpty
          ? null
          : FieldLocationContextSummary.fromJson(contextJson),
      findSpot: findSpotJson.isEmpty
          ? null
          : FieldLocationFindSpotSummary.fromJson(findSpotJson),
    );
  }
}

class LocationUnitOption extends AssignedUnit {
  const LocationUnitOption({
    required super.id,
    required super.unitCode,
    required super.title,
    required super.status,
    required super.statusLabel,
    required super.contextCode,
    required super.recentFragmentCount,
    required super.operationalNote,
    required super.geometry,
  });

  factory LocationUnitOption.fromJson(Map<String, dynamic> json) {
    return LocationUnitOption(
      id: _asInt(json['id']),
      unitCode: _asString(json['unit_code']),
      title: _asString(json['title']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      contextCode: _asString(json['context_code']),
      recentFragmentCount: _asInt(json['recent_fragment_count']),
      operationalNote: _asString(json['operational_note']),
      geometry: UnitGeometry.fromJson(json),
    );
  }
}

class LocationContextOption extends FieldLocationContextSummary {
  const LocationContextOption({
    required super.id,
    required super.code,
    required super.title,
    required this.unitId,
    required this.description,
  });

  final int unitId;
  final String description;

  factory LocationContextOption.fromJson(Map<String, dynamic> json) {
    return LocationContextOption(
      id: _asInt(json['id']),
      unitId: _asInt(json['unit_id']),
      code: _asString(json['code']),
      title: _asString(json['title']),
      description: _asString(json['description']),
    );
  }
}

class LocationFindSpotOption extends FieldLocationFindSpotSummary {
  const LocationFindSpotOption({
    required super.id,
    required super.spotCode,
    required super.title,
    required super.operationalNote,
    required super.inputMethod,
    required super.inputMethodLabel,
    required this.unitId,
    required this.contextLocusId,
  });

  final int unitId;
  final int contextLocusId;

  factory LocationFindSpotOption.fromJson(Map<String, dynamic> json) {
    return LocationFindSpotOption(
      id: _asInt(json['id']),
      unitId: _asInt(json['unit_id']),
      contextLocusId: _asInt(json['context_locus_id']),
      spotCode: _asString(json['spot_code']),
      title: _asString(json['title']),
      operationalNote: _asString(json['operational_note']),
      inputMethod: _asString(json['input_method']),
      inputMethodLabel: _asString(json['input_method_label']),
    );
  }
}

class LocationOptionsData {
  const LocationOptionsData({
    required this.site,
    required this.units,
    required this.contextsLoci,
    required this.findSpots,
  });

  final FieldSiteSummary site;
  final List<LocationUnitOption> units;
  final List<LocationContextOption> contextsLoci;
  final List<LocationFindSpotOption> findSpots;

  factory LocationOptionsData.fromJson(Map<String, dynamic> json) {
    return LocationOptionsData(
      site: FieldSiteSummary.fromJson(_asMap(json['site'])),
      units: _asList(json['units'])
          .map((item) => LocationUnitOption.fromJson(_asMap(item)))
          .toList(growable: false),
      contextsLoci: _asList(json['contexts_loci'])
          .map((item) => LocationContextOption.fromJson(_asMap(item)))
          .toList(growable: false),
      findSpots: _asList(json['find_spots'])
          .map((item) => LocationFindSpotOption.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class ResolvedQrLocationData {
  const ResolvedQrLocationData({
    required this.resolvedLocation,
    required this.tagLabel,
    required this.tagType,
    required this.tagTypeLabel,
    required this.tagDescription,
  });

  final FieldResolvedLocation resolvedLocation;
  final String tagLabel;
  final String tagType;
  final String tagTypeLabel;
  final String tagDescription;

  factory ResolvedQrLocationData.fromJson(Map<String, dynamic> json) {
    final matchedTag = _asMap(json['matched_tag']);
    return ResolvedQrLocationData(
      resolvedLocation: FieldResolvedLocation.fromJson(
        _asMap(json['resolved_location']),
      ),
      tagLabel: _asString(matchedTag['label']),
      tagType: _asString(matchedTag['target_type']),
      tagTypeLabel: _asString(matchedTag['target_type_label']),
      tagDescription: _asString(matchedTag['description']),
    );
  }
}

class FieldFragmentListItem {
  const FieldFragmentListItem({
    required this.id,
    required this.code,
    required this.label,
    required this.status,
    required this.statusLabel,
    required this.rawStatus,
    required this.captureSource,
    required this.captureSourceLabel,
    this.unitSummary,
    this.contextSummary,
    this.updatedAt,
    this.thumbnailUrl,
  });

  final int id;
  final String code;
  final String label;
  final String status;
  final String statusLabel;
  final String rawStatus;
  final String captureSource;
  final String captureSourceLabel;
  final FieldLocationUnitSummary? unitSummary;
  final FieldLocationContextSummary? contextSummary;
  final DateTime? updatedAt;
  final String? thumbnailUrl;

  bool get isDraft => status == 'DRAFT';

  factory FieldFragmentListItem.fromJson(Map<String, dynamic> json) {
    final unitSummaryJson = _asMap(json['unit_summary']);
    final contextSummaryJson = _asMap(json['context_summary']);
    return FieldFragmentListItem(
      id: _asInt(json['id']),
      code: _asString(json['code']),
      label: _asString(json['label']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      rawStatus: _asString(json['raw_status']),
      captureSource: _asString(json['capture_source']),
      captureSourceLabel: _asString(json['capture_source_label']),
      unitSummary: unitSummaryJson.isEmpty
          ? null
          : FieldLocationUnitSummary.fromJson(unitSummaryJson),
      contextSummary: contextSummaryJson.isEmpty
          ? null
          : FieldLocationContextSummary.fromJson(contextSummaryJson),
      updatedAt: _asDateTime(json['updated_at']),
      thumbnailUrl: _nullableString(json['thumbnail_url']),
    );
  }
}

class FieldFragmentsData {
  const FieldFragmentsData({required this.site, required this.fragments});

  final FieldSiteSummary site;
  final List<FieldFragmentListItem> fragments;

  factory FieldFragmentsData.fromJson(Map<String, dynamic> json) {
    return FieldFragmentsData(
      site: FieldSiteSummary.fromJson(_asMap(json['site'])),
      fragments: _asList(json['fragments'])
          .map((item) => FieldFragmentListItem.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class FieldFragmentSummary {
  const FieldFragmentSummary({
    required this.id,
    required this.code,
    required this.label,
    required this.status,
    required this.statusLabel,
    required this.rawStatus,
    required this.fragmentPart,
    required this.fragmentPartLabel,
    required this.captureSource,
    required this.captureSourceLabel,
  });

  final int id;
  final String code;
  final String label;
  final String status;
  final String statusLabel;
  final String rawStatus;
  final String fragmentPart;
  final String fragmentPartLabel;
  final String captureSource;
  final String captureSourceLabel;

  bool get isDraft => status == 'DRAFT';
  bool get isFinal => status == 'FINAL';

  factory FieldFragmentSummary.fromJson(Map<String, dynamic> json) {
    return FieldFragmentSummary(
      id: _asInt(json['id']),
      code: _asString(json['code']),
      label: _asString(json['label']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      rawStatus: _asString(json['raw_status']),
      fragmentPart: _asString(json['fragment_part']),
      fragmentPartLabel: _asString(json['fragment_part_label']),
      captureSource: _asString(json['capture_source']),
      captureSourceLabel: _asString(json['capture_source_label']),
    );
  }
}

class FieldFragmentPhoto {
  const FieldFragmentPhoto({
    required this.id,
    required this.imageUrl,
    required this.label,
    required this.caption,
    required this.isPrimary,
    required this.imageOrder,
    this.uploadedAt,
  });

  final int id;
  final String imageUrl;
  final String label;
  final String caption;
  final bool isPrimary;
  final int imageOrder;
  final DateTime? uploadedAt;

  factory FieldFragmentPhoto.fromJson(Map<String, dynamic> json) {
    return FieldFragmentPhoto(
      id: _asInt(json['id']),
      imageUrl: _asString(json['image_url']),
      label: _asString(json['label']),
      caption: _asString(json['caption']),
      isPrimary: _asBool(json['is_primary']),
      imageOrder: _asInt(json['image_order']),
      uploadedAt: _asDateTime(json['uploaded_at']),
    );
  }
}

class FieldFragmentUserSummary {
  const FieldFragmentUserSummary({
    required this.id,
    required this.fullName,
    required this.email,
  });

  final int id;
  final String fullName;
  final String email;

  factory FieldFragmentUserSummary.fromJson(Map<String, dynamic> json) {
    return FieldFragmentUserSummary(
      id: _asInt(json['id']),
      fullName: _asString(json['full_name']),
      email: _asString(json['email']),
    );
  }
}

class FieldFragmentMetadata {
  const FieldFragmentMetadata({
    required this.photoCount,
    required this.createdBy,
    this.createdAt,
    this.updatedAt,
    this.submittedForReviewAt,
    this.finalizedAt,
    this.currentReviewer,
  });

  final int photoCount;
  final FieldFragmentUserSummary createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? submittedForReviewAt;
  final DateTime? finalizedAt;
  final FieldFragmentUserSummary? currentReviewer;

  factory FieldFragmentMetadata.fromJson(Map<String, dynamic> json) {
    final reviewerJson = _asMap(json['current_reviewer']);
    return FieldFragmentMetadata(
      photoCount: _asInt(json['photo_count']),
      createdBy: FieldFragmentUserSummary.fromJson(_asMap(json['created_by'])),
      createdAt: _asDateTime(json['created_at']),
      updatedAt: _asDateTime(json['updated_at']),
      submittedForReviewAt: _asDateTime(json['submitted_for_review_at']),
      finalizedAt: _asDateTime(json['finalized_at']),
      currentReviewer: reviewerJson.isEmpty
          ? null
          : FieldFragmentUserSummary.fromJson(reviewerJson),
    );
  }
}

class FieldFragmentAllowedActions {
  const FieldFragmentAllowedActions({
    required this.canContinueEditing,
    required this.canAddPhotos,
    required this.canDeleteDraft,
    required this.canEditLocation,
    required this.canEditBasicInfo,
    required this.canEditFieldNote,
    required this.canSubmitForReview,
    required this.canSaveDraft,
  });

  final bool canContinueEditing;
  final bool canAddPhotos;
  final bool canDeleteDraft;
  final bool canEditLocation;
  final bool canEditBasicInfo;
  final bool canEditFieldNote;
  final bool canSubmitForReview;
  final bool canSaveDraft;

  factory FieldFragmentAllowedActions.fromJson(Map<String, dynamic> json) {
    return FieldFragmentAllowedActions(
      canContinueEditing: _asBool(json['can_continue_editing']),
      canAddPhotos: _asBool(json['can_add_photos']),
      canDeleteDraft: _asBool(json['can_delete_draft']),
      canEditLocation: _asBool(json['can_edit_location']),
      canEditBasicInfo: _asBool(json['can_edit_basic_info']),
      canEditFieldNote: _asBool(json['can_edit_field_note']),
      canSubmitForReview: _asBool(json['can_submit_for_review']),
      canSaveDraft: _asBool(json['can_save_draft']),
    );
  }
}

class FieldFragmentDetailData {
  const FieldFragmentDetailData({
    required this.fragmentSummary,
    required this.locationSummary,
    required this.fieldNote,
    required this.photos,
    required this.metadata,
    required this.allowedActions,
  });

  final FieldFragmentSummary fragmentSummary;
  final FieldResolvedLocation locationSummary;
  final String fieldNote;
  final List<FieldFragmentPhoto> photos;
  final FieldFragmentMetadata metadata;
  final FieldFragmentAllowedActions allowedActions;

  factory FieldFragmentDetailData.fromJson(Map<String, dynamic> json) {
    return FieldFragmentDetailData(
      fragmentSummary: FieldFragmentSummary.fromJson(
        _asMap(json['fragment_summary']),
      ),
      locationSummary: FieldResolvedLocation.fromJson(
        _asMap(json['location_summary']),
      ),
      fieldNote: _asString(json['field_note']),
      photos: _asList(json['photos'])
          .map((item) => FieldFragmentPhoto.fromJson(_asMap(item)))
          .toList(growable: false),
      metadata: FieldFragmentMetadata.fromJson(_asMap(json['metadata'])),
      allowedActions: FieldFragmentAllowedActions.fromJson(
        _asMap(json['allowed_actions']),
      ),
    );
  }
}

class FieldEditMenuSummary {
  const FieldEditMenuSummary({
    required this.fragmentSummary,
    required this.allowedActions,
    required this.locationSummary,
    required this.photoCount,
  });

  final FieldFragmentSummary fragmentSummary;
  final FieldFragmentAllowedActions allowedActions;
  final FieldResolvedLocation locationSummary;
  final int photoCount;

  factory FieldEditMenuSummary.fromJson(Map<String, dynamic> json) {
    return FieldEditMenuSummary(
      fragmentSummary: FieldFragmentSummary.fromJson(
        _asMap(json['fragment_summary']),
      ),
      allowedActions: FieldFragmentAllowedActions.fromJson(
        _asMap(json['allowed_actions']),
      ),
      locationSummary: FieldResolvedLocation.fromJson(
        _asMap(json['location_summary']),
      ),
      photoCount: _asInt(json['photo_count']),
    );
  }
}

class DraftPhoto {
  const DraftPhoto({required this.id, required this.file, this.label = ''});

  final String id;
  final File file;
  final String label;

  DraftPhoto copyWith({String? id, File? file, String? label}) {
    return DraftPhoto(
      id: id ?? this.id,
      file: file ?? this.file,
      label: label ?? this.label,
    );
  }
}

class FieldFragmentDraft {
  const FieldFragmentDraft({
    this.captureSource = 'MANUAL',
    this.qrValue,
    this.qrTagTargetType,
    this.site,
    this.unit,
    this.contextLocus,
    this.findSpot,
    this.label = '',
    this.fragmentPart = '',
    this.fieldNote = '',
    this.photos = const <DraftPhoto>[],
  });

  final String captureSource;
  final String? qrValue;
  final String? qrTagTargetType;
  final FieldSiteSummary? site;
  final FieldLocationUnitSummary? unit;
  final FieldLocationContextSummary? contextLocus;
  final FieldLocationFindSpotSummary? findSpot;
  final String label;
  final String fragmentPart;
  final String fieldNote;
  final List<DraftPhoto> photos;

  bool get hasResolvedLocation =>
      site != null && unit != null && contextLocus != null && findSpot != null;

  FieldFragmentDraft copyWith({
    String? captureSource,
    String? qrValue,
    bool clearQrValue = false,
    String? qrTagTargetType,
    bool clearQrTagTargetType = false,
    FieldSiteSummary? site,
    bool clearSite = false,
    FieldLocationUnitSummary? unit,
    bool clearUnit = false,
    FieldLocationContextSummary? contextLocus,
    bool clearContextLocus = false,
    FieldLocationFindSpotSummary? findSpot,
    bool clearFindSpot = false,
    String? label,
    String? fragmentPart,
    String? fieldNote,
    List<DraftPhoto>? photos,
  }) {
    return FieldFragmentDraft(
      captureSource: captureSource ?? this.captureSource,
      qrValue: clearQrValue ? null : (qrValue ?? this.qrValue),
      qrTagTargetType: clearQrTagTargetType
          ? null
          : (qrTagTargetType ?? this.qrTagTargetType),
      site: clearSite ? null : (site ?? this.site),
      unit: clearUnit ? null : (unit ?? this.unit),
      contextLocus: clearContextLocus
          ? null
          : (contextLocus ?? this.contextLocus),
      findSpot: clearFindSpot ? null : (findSpot ?? this.findSpot),
      label: label ?? this.label,
      fragmentPart: fragmentPart ?? this.fragmentPart,
      fieldNote: fieldNote ?? this.fieldNote,
      photos: photos ?? this.photos,
    );
  }

  FieldResolvedLocation toResolvedLocation() {
    return FieldResolvedLocation(
      captureSource: captureSource,
      captureSourceLabel: captureSource == 'QR' ? 'QR' : 'Manual',
      pathLabel: [
        site?.name ?? '',
        unit?.unitCode ?? '',
        contextLocus?.code ?? '',
        findSpot?.spotCode ?? '',
      ].where((part) => part.trim().isNotEmpty).join(' / '),
      qrValue: qrValue,
      qrTagTargetType: qrTagTargetType,
      qrTagTargetTypeLabel: qrTagTargetType == null
          ? ''
          : qrTagTargetType!
                .replaceAll('_', ' ')
                .toLowerCase()
                .split(' ')
                .map(
                  (word) => word.isEmpty
                      ? word
                      : '${word[0].toUpperCase()}${word.substring(1)}',
                )
                .join(' '),
      site: site,
      unit: unit,
      contextLocus: contextLocus,
      findSpot: findSpot,
    );
  }
}

List<dynamic> _asList(dynamic value) {
  if (value is List) {
    return value;
  }
  return const <dynamic>[];
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }
  return const <String, dynamic>{};
}

String _asString(dynamic value) {
  return value == null ? '' : value.toString();
}

String? _nullableString(dynamic value) {
  final resolved = _asString(value).trim();
  return resolved.isEmpty ? null : resolved;
}

bool _asBool(dynamic value) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    return value.toLowerCase() == 'true';
  }
  return false;
}

int _asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  return 0;
}

DateTime? _asDateTime(dynamic value) {
  final raw = _nullableString(value);
  if (raw == null) {
    return null;
  }
  return DateTime.tryParse(raw);
}

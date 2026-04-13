part of 'field_staff_fragment_flow.dart';

class FragmentDetailPage extends StatefulWidget {
  const FragmentDetailPage({
    super.key,
    required this.fragmentId,
    this.fallbackRoute = AppRoutes.fieldRecords,
  });

  final int fragmentId;
  final String fallbackRoute;

  @override
  State<FragmentDetailPage> createState() => _FragmentDetailPageState();
}

class _FragmentDetailPageState extends State<FragmentDetailPage> {
  FieldFragmentDetailData? _detail;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
    });
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final detail = await context.read<FieldStaffProvider>().fetchFragmentDetail(
      widget.fragmentId,
      forceRefresh: forceRefresh,
    );
    if (!mounted) {
      return;
    }

    setState(() {
      _detail = detail;
      _isLoading = false;
      _error = detail == null
          ? _providerErrorMessage(context, 'Unable to load fragment details.')
          : null;
    });
  }

  Future<void> _openEditMenu() async {
    final detail = _detail;
    if (detail == null) {
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => EditFragmentMenuPage(
          fragmentId: detail.fragmentSummary.id,
          fallbackRoute: widget.fallbackRoute,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    await _load(forceRefresh: true);
  }

  Future<void> _openManagePhotos() async {
    final detail = _detail;
    if (detail == null) {
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ManageFragmentPhotosPage(
          fragmentId: detail.fragmentSummary.id,
          fallbackRoute: widget.fallbackRoute,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    await _load(forceRefresh: true);
  }

  Future<void> _deleteDraft() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Draft'),
          content: const Text('Delete this draft fragment record?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    final deleted = await context.read<FieldStaffProvider>().deleteDraft(
      widget.fragmentId,
    );
    if (!mounted) {
      return;
    }

    if (!deleted) {
      _showSnackBar(
        _providerErrorMessage(context, 'Unable to delete this draft fragment.'),
      );
      return;
    }

    handleFieldStaffClose(context, fallbackRoute: widget.fallbackRoute);
  }

  Future<void> _returnToDraft() async {
    final detail = await context.read<FieldStaffProvider>().saveDraft(
      widget.fragmentId,
    );
    if (!mounted) {
      return;
    }

    if (detail == null) {
      _showSnackBar(
        _providerErrorMessage(
          context,
          'Unable to return this fragment to draft.',
        ),
      );
      return;
    }

    setState(() => _detail = detail);
    _showSnackBar('Fragment returned to draft.');
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FieldStaffProvider>();
    return FieldStaffDetailScaffold(
      title: 'Fragment Detail',
      fallbackRoute: widget.fallbackRoute,
      childrenBuilder: (context, compact) {
        if (_isLoading && _detail == null) {
          return const [
            SupervisorAsyncLoading(label: 'Loading fragment detail...'),
          ];
        }

        if (_error != null && _detail == null) {
          return [
            SupervisorAsyncError(
              message: _error!,
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        if (_detail == null) {
          return [
            SupervisorAsyncError(
              message: 'No fragment detail was returned by the server.',
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        return [
          if (provider.isMutating)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: SupervisorAsyncLoading(
                label: 'Applying fragment update...',
              ),
            ),
          _DetailContent(
            detail: _detail!,
            onRefresh: () => _load(forceRefresh: true),
            onContinueEditing: _detail!.allowedActions.canContinueEditing
                ? _openEditMenu
                : null,
            onReturnToDraft: _detail!.allowedActions.canSaveDraft
                ? _returnToDraft
                : null,
            onAddPhotos: _detail!.allowedActions.canAddPhotos
                ? _openManagePhotos
                : null,
            onDeleteDraft: _detail!.allowedActions.canDeleteDraft
                ? _deleteDraft
                : null,
          ),
        ];
      },
    );
  }
}

class EditFragmentMenuPage extends StatefulWidget {
  const EditFragmentMenuPage({
    super.key,
    required this.fragmentId,
    this.fallbackRoute = AppRoutes.fieldRecords,
  });

  final int fragmentId;
  final String fallbackRoute;

  @override
  State<EditFragmentMenuPage> createState() => _EditFragmentMenuPageState();
}

class _EditFragmentMenuPageState extends State<EditFragmentMenuPage> {
  FieldEditMenuSummary? _summary;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
    });
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final provider = context.read<FieldStaffProvider>();
    if (forceRefresh) {
      await provider.fetchFragmentDetail(widget.fragmentId, forceRefresh: true);
    }

    final summary = await provider.fetchEditMenuSummary(widget.fragmentId);
    if (!mounted) {
      return;
    }

    setState(() {
      _summary = summary;
      _isLoading = false;
      _error = summary == null
          ? _providerErrorMessage(context, 'Unable to load edit options.')
          : null;
    });
  }

  Future<void> _openEditPage(Widget page) async {
    final changed = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute<bool>(builder: (_) => page));
    if (!mounted) {
      return;
    }
    if (changed == true) {
      await _load(forceRefresh: true);
    }
  }

  Future<void> _submitForReview() async {
    final detail = await context.read<FieldStaffProvider>().submitForReview(
      widget.fragmentId,
    );
    if (!mounted) {
      return;
    }

    if (detail == null) {
      _showSnackBar(
        _providerErrorMessage(
          context,
          'Unable to submit this fragment for review yet.',
        ),
      );
      return;
    }

    Navigator.of(context).pop(true);
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FieldStaffProvider>();
    return FieldStaffDetailScaffold(
      title: 'Continue Editing',
      fallbackRoute: widget.fallbackRoute,
      childrenBuilder: (context, compact) {
        if (_isLoading && _summary == null) {
          return const [
            SupervisorAsyncLoading(label: 'Loading edit actions...'),
          ];
        }

        if (_error != null && _summary == null) {
          return [
            SupervisorAsyncError(
              message: _error!,
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        if (_summary == null) {
          return [
            SupervisorAsyncError(
              message: 'No edit menu data was returned by the server.',
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        final summary = _summary!;
        final actions = <Widget>[
          if (summary.allowedActions.canEditLocation)
            FieldStaffActionCard(
              icon: Icons.place_outlined,
              label: 'Edit Location',
              note: summary.locationSummary.pathLabel.isEmpty
                  ? 'Choose or correct unit, context, and find spot.'
                  : summary.locationSummary.pathLabel,
              onTap: () => _openEditPage(
                EditFragmentLocationPage(
                  fragmentId: widget.fragmentId,
                  fallbackRoute: widget.fallbackRoute,
                ),
              ),
            ),
          if (summary.allowedActions.canAddPhotos)
            FieldStaffActionCard(
              icon: Icons.photo_library_outlined,
              label: 'Manage Photos',
              note:
                  '${summary.photoCount} photo${summary.photoCount == 1 ? '' : 's'} currently attached.',
              onTap: () => _openEditPage(
                ManageFragmentPhotosPage(
                  fragmentId: widget.fragmentId,
                  fallbackRoute: widget.fallbackRoute,
                ),
              ),
            ),
          if (summary.allowedActions.canEditBasicInfo)
            FieldStaffActionCard(
              icon: Icons.label_outline_rounded,
              label: 'Edit Basic Info',
              note:
                  '${summary.fragmentSummary.label} | ${summary.fragmentSummary.fragmentPartLabel}',
              onTap: () => _openEditPage(
                EditFragmentBasicInfoPage(
                  fragmentId: widget.fragmentId,
                  fallbackRoute: widget.fallbackRoute,
                ),
              ),
            ),
          if (summary.allowedActions.canEditFieldNote)
            FieldStaffActionCard(
              icon: Icons.sticky_note_2_outlined,
              label: 'Edit Field Note',
              note:
                  'Refine the short observation note before this record moves to review.',
              onTap: () => _openEditPage(
                EditFragmentFieldNotePage(
                  fragmentId: widget.fragmentId,
                  fallbackRoute: widget.fallbackRoute,
                ),
              ),
            ),
        ];

        return [
          SupervisorSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            summary.fragmentSummary.code,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.primary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            summary.fragmentSummary.label,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SupervisorStatusChip(
                      status: summary.fragmentSummary.status,
                      label: summary.fragmentSummary.statusLabel,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FieldStaffInfoPill(
                      icon: Icons.category_outlined,
                      label: summary.fragmentSummary.fragmentPartLabel,
                    ),
                    FieldStaffInfoPill(
                      icon: summary.fragmentSummary.captureSource == 'QR'
                          ? Icons.qr_code_rounded
                          : Icons.edit_location_alt_outlined,
                      label: summary.fragmentSummary.captureSourceLabel,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (actions.isEmpty)
            const SupervisorEmptyState(
              title: 'Editing is unavailable',
              message:
                  'This fragment is no longer in draft status, so field updates are locked.',
              icon: Icons.lock_outline_rounded,
            )
          else ...[
            for (var i = 0; i < actions.length; i++) ...[
              actions[i],
              if (i != actions.length - 1) const SizedBox(height: 10),
            ],
          ],
          if (summary.allowedActions.canSubmitForReview) ...[
            const SizedBox(height: 14),
            SupervisorSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Workflow',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'When the location, photos, basic info, and field note are complete, submit this draft for supervisor review.',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textMuted,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w500,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _PrimaryStoneButton(
                    label: provider.isMutating
                        ? 'Submitting...'
                        : 'Submit for Review',
                    icon: Icons.rate_review_outlined,
                    onPressed: provider.isMutating ? null : _submitForReview,
                  ),
                ],
              ),
            ),
          ],
        ];
      },
    );
  }
}

class EditFragmentLocationPage extends StatefulWidget {
  const EditFragmentLocationPage({
    super.key,
    required this.fragmentId,
    this.fallbackRoute = AppRoutes.fieldRecords,
  });

  final int fragmentId;
  final String fallbackRoute;

  @override
  State<EditFragmentLocationPage> createState() =>
      _EditFragmentLocationPageState();
}

class _EditFragmentLocationPageState extends State<EditFragmentLocationPage> {
  late final TextEditingController _qrController;

  FieldFragmentDraft _draft = const FieldFragmentDraft();
  LocationOptionsData? _options;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _qrController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
    });
  }

  @override
  void dispose() {
    _qrController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final provider = context.read<FieldStaffProvider>();
    final detail = await provider.fetchFragmentDetail(
      widget.fragmentId,
      forceRefresh: forceRefresh,
    );
    final options = await provider.loadLocationOptions(
      forceRefresh: forceRefresh,
    );
    if (!mounted) {
      return;
    }

    if (detail == null || options == null) {
      setState(() {
        _isLoading = false;
        _error = _providerErrorMessage(
          context,
          'Unable to load location editing data.',
        );
      });
      return;
    }

    _qrController.text = detail.locationSummary.qrValue ?? '';
    setState(() {
      _draft = _draftFromDetail(detail).copyWith(site: options.site);
      _options = options;
      _isLoading = false;
    });
  }

  void _setCaptureSource(String captureSource) {
    setState(() {
      _draft = _draft.copyWith(
        captureSource: captureSource,
        clearQrValue: captureSource != 'QR',
        clearQrTagTargetType: captureSource != 'QR',
      );
    });
    if (captureSource != 'QR') {
      _qrController.clear();
    }
  }

  Future<void> _scanQr() async {
    _setCaptureSource('QR');
    final scannedValue = await _openFieldQrScanner(context);
    if (!mounted || scannedValue == null) {
      return;
    }

    final trimmedValue = scannedValue.trim();
    if (trimmedValue.isEmpty) {
      return;
    }

    _qrController.text = trimmedValue;
    setState(() {
      _draft = _draft.copyWith(captureSource: 'QR', qrValue: trimmedValue);
    });
  }

  Future<void> _resolveQr() async {
    final qrValue = _qrController.text.trim();
    if (qrValue.isEmpty) {
      _showSnackBar('Scan or enter a QR value first.');
      return;
    }

    final resolved = await context.read<FieldStaffProvider>().resolveQr(
      qrValue,
    );
    if (!mounted) {
      return;
    }

    if (resolved == null) {
      _showSnackBar(
        _providerErrorMessage(
          context,
          'Unable to resolve this QR code in the active site.',
        ),
      );
      return;
    }

    setState(() {
      _draft = applyQrResolution(draft: _draft, resolved: resolved);
    });
  }

  void _selectUnit(int? unitId) {
    if (_options == null) {
      return;
    }
    setState(() {
      _draft = applyUnitSelection(
        draft: _draft,
        options: _options!,
        unitId: unitId,
      );
    });
  }

  void _selectContext(int? contextId) {
    if (_options == null) {
      return;
    }
    setState(() {
      _draft = applyContextSelection(
        draft: _draft,
        options: _options!,
        contextId: contextId,
      );
    });
  }

  void _selectFindSpot(int? findSpotId) {
    if (_options == null) {
      return;
    }
    setState(() {
      _draft = applyFindSpotSelection(
        draft: _draft,
        options: _options!,
        findSpotId: findSpotId,
      );
    });
  }

  Future<void> _save() async {
    if (!_draft.hasResolvedLocation) {
      _showSnackBar('Choose unit, context, and find spot before saving.');
      return;
    }

    final detail = await context.read<FieldStaffProvider>().updateLocation(
      fragmentId: widget.fragmentId,
      unitId: _draft.unit!.id,
      contextLocusId: _draft.contextLocus!.id,
      findSpotId: _draft.findSpot!.id,
      captureSource: _draft.captureSource,
      qrValue: _draft.qrValue,
    );
    if (!mounted) {
      return;
    }

    if (detail == null) {
      _showSnackBar(
        _providerErrorMessage(context, 'Unable to save the updated location.'),
      );
      return;
    }

    Navigator.of(context).pop(true);
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FieldStaffProvider>();
    return FieldStaffDetailScaffold(
      title: 'Edit Location',
      fallbackRoute: widget.fallbackRoute,
      childrenBuilder: (context, compact) {
        if (_isLoading && _options == null) {
          return const [
            SupervisorAsyncLoading(label: 'Loading location editor...'),
          ];
        }

        if (_error != null && _options == null) {
          return [
            SupervisorAsyncError(
              message: _error!,
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        if (_options == null) {
          return [
            SupervisorAsyncError(
              message: 'No location options were returned by the server.',
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        return [
          _LocationStepCard(
            draft: _draft,
            options: _options!,
            qrController: _qrController,
            onCaptureSourceChanged: _setCaptureSource,
            onScanQr: _scanQr,
            onResolveQr: _resolveQr,
            onUnitSelected: _selectUnit,
            onContextSelected: _selectContext,
            onFindSpotSelected: _selectFindSpot,
          ),
          const SizedBox(height: 18),
          _ActionColumn(
            primaryLabel: provider.isMutating ? 'Saving...' : 'Save Location',
            primaryIcon: Icons.save_outlined,
            onPrimaryPressed: provider.isMutating ? null : _save,
            secondaryLabel: 'Cancel',
            onSecondaryPressed: () => Navigator.of(context).pop(false),
          ),
        ];
      },
    );
  }
}

class ManageFragmentPhotosPage extends StatefulWidget {
  const ManageFragmentPhotosPage({
    super.key,
    required this.fragmentId,
    this.fallbackRoute = AppRoutes.fieldRecords,
  });

  final int fragmentId;
  final String fallbackRoute;

  @override
  State<ManageFragmentPhotosPage> createState() =>
      _ManageFragmentPhotosPageState();
}

class _ManageFragmentPhotosPageState extends State<ManageFragmentPhotosPage> {
  final ImagePicker _imagePicker = ImagePicker();

  FieldFragmentDetailData? _detail;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
    });
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final detail = await context.read<FieldStaffProvider>().fetchFragmentDetail(
      widget.fragmentId,
      forceRefresh: forceRefresh,
    );
    if (!mounted) {
      return;
    }

    setState(() {
      _detail = detail;
      _isLoading = false;
      _error = detail == null
          ? _providerErrorMessage(context, 'Unable to load fragment photos.')
          : null;
    });
  }

  Future<void> _addPhoto(ImageSource source) async {
    final picked = await _imagePicker.pickImage(
      source: source,
      imageQuality: 85,
    );
    if (picked == null || !mounted) {
      return;
    }

    final label = await _showPhotoLabelSheet(context);
    if (!mounted || label == null) {
      return;
    }

    final updated = await context.read<FieldStaffProvider>().addPhoto(
      fragmentId: widget.fragmentId,
      file: File(picked.path),
      caption: label,
    );
    if (!mounted) {
      return;
    }

    if (updated == null) {
      _showSnackBar(
        _providerErrorMessage(context, 'Unable to upload this photo.'),
      );
      return;
    }

    setState(() => _detail = updated);
  }

  Future<void> _deletePhoto(FieldFragmentPhoto photo) async {
    final updated = await context.read<FieldStaffProvider>().deletePhoto(
      fragmentId: widget.fragmentId,
      photoId: photo.id,
    );
    if (!mounted) {
      return;
    }

    if (updated == null) {
      _showSnackBar(
        _providerErrorMessage(context, 'Unable to delete this photo.'),
      );
      return;
    }

    setState(() => _detail = updated);
  }

  Future<void> _movePhoto(int index, int direction) async {
    final detail = _detail;
    if (detail == null) {
      return;
    }

    final target = index + direction;
    if (target < 0 || target >= detail.photos.length) {
      return;
    }

    final reordered = [...detail.photos];
    final photo = reordered.removeAt(index);
    reordered.insert(target, photo);
    final updated = await context.read<FieldStaffProvider>().reorderPhotos(
      fragmentId: widget.fragmentId,
      photoIds: reordered.map((item) => item.id).toList(growable: false),
    );
    if (!mounted) {
      return;
    }

    if (updated == null) {
      _showSnackBar(
        _providerErrorMessage(context, 'Unable to reorder photos right now.'),
      );
      return;
    }

    setState(() => _detail = updated);
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FieldStaffProvider>();
    return FieldStaffDetailScaffold(
      title: 'Manage Photos',
      fallbackRoute: widget.fallbackRoute,
      childrenBuilder: (context, compact) {
        if (_isLoading && _detail == null) {
          return const [
            SupervisorAsyncLoading(label: 'Loading fragment photos...'),
          ];
        }

        if (_error != null && _detail == null) {
          return [
            SupervisorAsyncError(
              message: _error!,
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        if (_detail == null) {
          return [
            SupervisorAsyncError(
              message: 'No photo data was returned by the server.',
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        final detail = _detail!;
        final canEditPhotos = detail.allowedActions.canAddPhotos;

        return [
          SupervisorSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  detail.fragmentSummary.code,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.primary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail.fragmentSummary.label,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FieldStaffInfoPill(
                      icon: Icons.collections_outlined,
                      label:
                          '${detail.photos.length} photo${detail.photos.length == 1 ? '' : 's'}',
                    ),
                    SupervisorStatusChip(
                      status: detail.fragmentSummary.status,
                      label: detail.fragmentSummary.statusLabel,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (canEditPhotos) ...[
            Row(
              children: [
                Expanded(
                  child: _PrimaryStoneButton(
                    label: provider.isMutating ? 'Working...' : 'Take Photo',
                    icon: Icons.photo_camera_outlined,
                    onPressed: provider.isMutating
                        ? null
                        : () => _addPhoto(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SecondaryStoneButton(
                    label: 'Upload Photo',
                    icon: Icons.photo_library_outlined,
                    onPressed: provider.isMutating
                        ? null
                        : () => _addPhoto(ImageSource.gallery),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          if (detail.photos.isEmpty)
            const SupervisorEmptyState(
              title: 'No photos yet',
              message:
                  'Add at least one photo before the fragment record moves into review.',
              icon: Icons.photo_camera_back_outlined,
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: detail.photos.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final photo = detail.photos[index];
                return _FragmentPhotoEditorCard(
                  photo: photo,
                  isFirst: index == 0,
                  isLast: index == detail.photos.length - 1,
                  isEditable: canEditPhotos,
                  isBusy: provider.isMutating,
                  onMoveUp: index == 0 ? null : () => _movePhoto(index, -1),
                  onMoveDown: index == detail.photos.length - 1
                      ? null
                      : () => _movePhoto(index, 1),
                  onDelete: canEditPhotos ? () => _deletePhoto(photo) : null,
                );
              },
            ),
        ];
      },
    );
  }
}

class EditFragmentBasicInfoPage extends StatefulWidget {
  const EditFragmentBasicInfoPage({
    super.key,
    required this.fragmentId,
    this.fallbackRoute = AppRoutes.fieldRecords,
  });

  final int fragmentId;
  final String fallbackRoute;

  @override
  State<EditFragmentBasicInfoPage> createState() =>
      _EditFragmentBasicInfoPageState();
}

class _EditFragmentBasicInfoPageState extends State<EditFragmentBasicInfoPage> {
  late final TextEditingController _labelController;

  FieldFragmentDetailData? _detail;
  String _selectedPart = '';
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
    });
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final detail = await context.read<FieldStaffProvider>().fetchFragmentDetail(
      widget.fragmentId,
      forceRefresh: forceRefresh,
    );
    if (!mounted) {
      return;
    }

    if (detail == null) {
      setState(() {
        _isLoading = false;
        _error = _providerErrorMessage(
          context,
          'Unable to load basic information for this fragment.',
        );
      });
      return;
    }

    _labelController.text = detail.fragmentSummary.label;
    setState(() {
      _detail = detail;
      _selectedPart = detail.fragmentSummary.fragmentPart;
      _isLoading = false;
    });
  }

  Future<void> _save() async {
    if (_labelController.text.trim().isEmpty || _selectedPart.trim().isEmpty) {
      _showSnackBar('Label and fragment part are required.');
      return;
    }

    final detail = await context.read<FieldStaffProvider>().updateBasicInfo(
      fragmentId: widget.fragmentId,
      label: _labelController.text,
      fragmentPart: _selectedPart,
    );
    if (!mounted) {
      return;
    }

    if (detail == null) {
      _showSnackBar(
        _providerErrorMessage(
          context,
          'Unable to save the updated basic information.',
        ),
      );
      return;
    }

    Navigator.of(context).pop(true);
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FieldStaffProvider>();
    return FieldStaffDetailScaffold(
      title: 'Edit Basic Info',
      fallbackRoute: widget.fallbackRoute,
      childrenBuilder: (context, compact) {
        if (_isLoading && _detail == null) {
          return const [
            SupervisorAsyncLoading(label: 'Loading basic info editor...'),
          ];
        }

        if (_error != null && _detail == null) {
          return [
            SupervisorAsyncError(
              message: _error!,
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        return [
          _BasicInfoStepCard(
            labelController: _labelController,
            selectedPart: _selectedPart,
            onPartSelected: (value) {
              setState(() => _selectedPart = value);
            },
          ),
          const SizedBox(height: 18),
          _ActionColumn(
            primaryLabel: provider.isMutating ? 'Saving...' : 'Save Changes',
            primaryIcon: Icons.save_outlined,
            onPrimaryPressed: provider.isMutating ? null : _save,
            secondaryLabel: 'Cancel',
            onSecondaryPressed: () => Navigator.of(context).pop(false),
          ),
        ];
      },
    );
  }
}

class EditFragmentFieldNotePage extends StatefulWidget {
  const EditFragmentFieldNotePage({
    super.key,
    required this.fragmentId,
    this.fallbackRoute = AppRoutes.fieldRecords,
  });

  final int fragmentId;
  final String fallbackRoute;

  @override
  State<EditFragmentFieldNotePage> createState() =>
      _EditFragmentFieldNotePageState();
}

class _EditFragmentFieldNotePageState extends State<EditFragmentFieldNotePage> {
  late final TextEditingController _fieldNoteController;

  FieldFragmentDetailData? _detail;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fieldNoteController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
    });
  }

  @override
  void dispose() {
    _fieldNoteController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final detail = await context.read<FieldStaffProvider>().fetchFragmentDetail(
      widget.fragmentId,
      forceRefresh: forceRefresh,
    );
    if (!mounted) {
      return;
    }

    if (detail == null) {
      setState(() {
        _isLoading = false;
        _error = _providerErrorMessage(
          context,
          'Unable to load the field note for this fragment.',
        );
      });
      return;
    }

    _fieldNoteController.text = detail.fieldNote;
    setState(() {
      _detail = detail;
      _isLoading = false;
    });
  }

  Future<void> _save() async {
    if (_fieldNoteController.text.trim().isEmpty) {
      _showSnackBar('A short field note is required.');
      return;
    }

    final detail = await context.read<FieldStaffProvider>().updateFieldNote(
      fragmentId: widget.fragmentId,
      fieldNote: _fieldNoteController.text,
    );
    if (!mounted) {
      return;
    }

    if (detail == null) {
      _showSnackBar(
        _providerErrorMessage(
          context,
          'Unable to save the updated field note.',
        ),
      );
      return;
    }

    Navigator.of(context).pop(true);
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FieldStaffProvider>();
    return FieldStaffDetailScaffold(
      title: 'Edit Field Note',
      fallbackRoute: widget.fallbackRoute,
      footerBuilder: (context, compact) {
        if (_isLoading && _detail == null) {
          return const SizedBox.shrink();
        }

        if (_error != null && _detail == null) {
          return const SizedBox.shrink();
        }

        return _ActionColumn(
          primaryLabel: provider.isMutating ? 'Saving...' : 'Save Changes',
          primaryIcon: Icons.save_outlined,
          onPrimaryPressed: provider.isMutating ? null : _save,
          secondaryLabel: 'Cancel',
          onSecondaryPressed: () => Navigator.of(context).pop(false),
        );
      },
      childrenBuilder: (context, compact) {
        if (_isLoading && _detail == null) {
          return const [
            SupervisorAsyncLoading(label: 'Loading field note editor...'),
          ];
        }

        if (_error != null && _detail == null) {
          return [
            SupervisorAsyncError(
              message: _error!,
              onRetry: () => _load(forceRefresh: true),
            ),
          ];
        }

        return [_FieldNoteStepCard(fieldNoteController: _fieldNoteController)];
      },
    );
  }
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({
    required this.detail,
    required this.onRefresh,
    required this.onContinueEditing,
    required this.onReturnToDraft,
    required this.onAddPhotos,
    required this.onDeleteDraft,
  });

  final FieldFragmentDetailData detail;
  final VoidCallback onRefresh;
  final VoidCallback? onContinueEditing;
  final VoidCallback? onReturnToDraft;
  final VoidCallback? onAddPhotos;
  final VoidCallback? onDeleteDraft;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: SupervisorTextButton(label: 'Refresh', onPressed: onRefresh),
        ),
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detail.fragmentSummary.code,
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.primary,
                            fontSize: 14.4,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          detail.fragmentSummary.label,
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SupervisorStatusChip(
                    status: detail.fragmentSummary.status,
                    label: detail.fragmentSummary.statusLabel,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FieldStaffInfoPill(
                    icon: Icons.category_outlined,
                    label: detail.fragmentSummary.fragmentPartLabel,
                  ),
                  FieldStaffInfoPill(
                    icon: detail.fragmentSummary.captureSource == 'QR'
                        ? Icons.qr_code_rounded
                        : Icons.edit_location_alt_outlined,
                    label: detail.fragmentSummary.captureSourceLabel,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _LocationSummaryCard(location: detail.locationSummary),
        const SizedBox(height: 12),
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: SupervisorSectionLabel(title: 'Photos'),
                  ),
                  if (onAddPhotos != null)
                    SupervisorTextButton(
                      label: 'Add Photos',
                      onPressed: onAddPhotos!,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (detail.photos.isEmpty)
                Text(
                  'No photos available for this fragment.',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                  ),
                )
              else
                SizedBox(
                  height: 188,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: detail.photos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final photo = detail.photos[index];
                      return _NetworkPhotoCard(photo: photo);
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SupervisorSectionLabel(title: 'Field Note'),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ),
                child: Text(
                  detail.fieldNote.trim().isEmpty
                      ? 'No field note recorded.'
                      : detail.fieldNote.trim(),
                  style: GoogleFonts.poppins(
                    color: detail.fieldNote.trim().isEmpty
                        ? SupervisorPalette.textMuted
                        : SupervisorPalette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.65,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SupervisorSectionLabel(title: 'Metadata'),
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'Created By',
                value: detail.metadata.createdBy.fullName,
              ),
              const SizedBox(height: 10),
              _SummaryRow(
                label: 'Created',
                value: _formatDateTime(detail.metadata.createdAt),
              ),
              const SizedBox(height: 10),
              _SummaryRow(
                label: 'Updated',
                value: _formatDateTime(detail.metadata.updatedAt),
              ),
              if (detail.metadata.submittedForReviewAt != null) ...[
                const SizedBox(height: 10),
                _SummaryRow(
                  label: 'Submitted',
                  value: _formatDateTime(detail.metadata.submittedForReviewAt),
                ),
              ],
              if (detail.metadata.finalizedAt != null) ...[
                const SizedBox(height: 10),
                _SummaryRow(
                  label: 'Finalized',
                  value: _formatDateTime(detail.metadata.finalizedAt),
                ),
              ],
              if (detail.metadata.currentReviewer != null) ...[
                const SizedBox(height: 10),
                _SummaryRow(
                  label: 'Reviewer',
                  value: detail.metadata.currentReviewer!.fullName,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SupervisorSectionLabel(title: 'Actions'),
              const SizedBox(height: 10),
              if (onContinueEditing != null)
                _SecondaryStoneButton(
                  label: 'Continue Editing',
                  icon: Icons.edit_outlined,
                  onPressed: onContinueEditing!,
                ),
              if (onContinueEditing != null && onReturnToDraft != null)
                const SizedBox(height: 10),
              if (onReturnToDraft != null)
                _SecondaryStoneButton(
                  label: 'Return to Draft',
                  icon: Icons.undo_rounded,
                  onPressed: onReturnToDraft!,
                ),
              if ((onContinueEditing != null || onReturnToDraft != null) &&
                  onAddPhotos != null)
                const SizedBox(height: 10),
              if (onAddPhotos != null)
                _SecondaryStoneButton(
                  label: 'Add Photos',
                  icon: Icons.photo_camera_back_outlined,
                  onPressed: onAddPhotos!,
                ),
              if (onAddPhotos != null && onDeleteDraft != null)
                const SizedBox(height: 10),
              if (onDeleteDraft != null)
                _DestructiveStoneButton(
                  label: 'Delete Draft',
                  icon: Icons.delete_outline_rounded,
                  onPressed: onDeleteDraft!,
                ),
              if (onContinueEditing == null &&
                  onReturnToDraft == null &&
                  onAddPhotos == null &&
                  onDeleteDraft == null)
                Text(
                  'This record is read-only in its current workflow status.',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    height: 1.45,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

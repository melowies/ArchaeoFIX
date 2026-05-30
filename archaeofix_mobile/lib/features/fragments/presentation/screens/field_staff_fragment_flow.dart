import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/utils/media_url_resolver.dart';
import '../../../../shared/widgets/unit_map.dart';
import '../../../field_staff/data/models/field_staff_models.dart';
import '../../../field_staff/providers/field_staff_provider.dart';
import '../../../home/presentation/widgets/field_staff_ui.dart';
import '../../../home/presentation/widgets/supervisor_ui.dart';
import '../../../qr/presentation/screens/qr_scan_screen.dart';
import 'field_staff_location_logic.dart';

part 'field_staff_fragment_detail.dart';
part 'field_staff_fragment_shared.dart';

const _photoLabels = <String>['', 'Fragment', 'Context'];
const _fragmentPartOptions = <String>[
  'RIM',
  'BODY',
  'BASE',
  'HANDLE',
  'SPOUT',
  'OTHER',
];

enum NewFragmentFlowStep { location, photos, basicInfo, fieldNote, review }

extension NewFragmentFlowStepX on NewFragmentFlowStep {
  int get number => index + 1;

  String get title => switch (this) {
    NewFragmentFlowStep.location => 'Location',
    NewFragmentFlowStep.photos => 'Photos',
    NewFragmentFlowStep.basicInfo => 'Basic Info',
    NewFragmentFlowStep.fieldNote => 'Field Note',
    NewFragmentFlowStep.review => 'Review & Save',
  };

  String get subtitle => switch (this) {
    NewFragmentFlowStep.location =>
      'Resolve the excavation path by QR or manual entry.',
    NewFragmentFlowStep.photos =>
      'Add at least one field photo before continuing.',
    NewFragmentFlowStep.basicInfo =>
      'Keep it short: label and fragment part only.',
    NewFragmentFlowStep.fieldNote =>
      'Record visible observations and find context.',
    NewFragmentFlowStep.review =>
      'Check the summary, then save draft or submit for review.',
  };
}

class NewFragmentFlowPage extends StatefulWidget {
  const NewFragmentFlowPage({
    super.key,
    this.initialCaptureSource = 'MANUAL',
    this.initialStep = NewFragmentFlowStep.location,
    this.initialUnitCode,
  });

  final String initialCaptureSource;
  final NewFragmentFlowStep initialStep;
  final String? initialUnitCode;

  @override
  State<NewFragmentFlowPage> createState() => _NewFragmentFlowPageState();
}

class _NewFragmentFlowPageState extends State<NewFragmentFlowPage> {
  late final TextEditingController _qrController;
  late final TextEditingController _labelController;
  late final TextEditingController _fieldNoteController;
  final ImagePicker _imagePicker = ImagePicker();

  FieldFragmentDraft _draft = const FieldFragmentDraft();
  NewFragmentFlowStep _currentStep = NewFragmentFlowStep.location;
  LocationOptionsData? _locationOptions;
  bool _isLoadingLocationOptions = true;
  String? _locationError;
  bool _didTryInitialQrScan = false;

  @override
  void initState() {
    super.initState();
    _qrController = TextEditingController();
    _labelController = TextEditingController();
    _fieldNoteController = TextEditingController();
    _draft = FieldFragmentDraft(captureSource: widget.initialCaptureSource);
    _currentStep = widget.initialStep;
    _labelController.addListener(_syncLabel);
    _fieldNoteController.addListener(_syncFieldNote);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadLocationOptions();
      if (widget.initialCaptureSource == 'QR') {
        unawaited(_scanQr(openedFromQrRoute: true));
      }
    });
  }

  @override
  void dispose() {
    _labelController.removeListener(_syncLabel);
    _fieldNoteController.removeListener(_syncFieldNote);
    _qrController.dispose();
    _labelController.dispose();
    _fieldNoteController.dispose();
    super.dispose();
  }

  Future<void> _loadLocationOptions({bool forceRefresh = false}) async {
    setState(() {
      _isLoadingLocationOptions = true;
      _locationError = null;
    });

    final options = await context
        .read<FieldStaffProvider>()
        .loadLocationOptions(forceRefresh: forceRefresh);
    if (!mounted) {
      return;
    }

    setState(() {
      _locationOptions = options;
      _isLoadingLocationOptions = false;
      _locationError = options == null
          ? _providerErrorMessage(
              context,
              'Unable to load location options for this site.',
            )
          : null;
      if (options != null) {
        _draft = _draft.copyWith(
          site: options.site,
          unit: _draft.unit ?? _initialUnitSummary(options),
        );
      }
    });
  }

  FieldLocationUnitSummary? _initialUnitSummary(LocationOptionsData options) {
    final initialUnitCode = widget.initialUnitCode?.trim();
    if (initialUnitCode == null || initialUnitCode.isEmpty) {
      return null;
    }

    for (final unit in options.units) {
      if (unit.unitCode.trim().toUpperCase() == initialUnitCode.toUpperCase()) {
        return FieldLocationUnitSummary(
          id: unit.id,
          unitCode: unit.unitCode,
          title: unit.title,
          status: unit.status,
          statusLabel: unit.statusLabel,
          geometry: unit.geometry,
        );
      }
    }

    return null;
  }

  void _syncLabel() {
    if (_labelController.text == _draft.label) {
      return;
    }
    setState(() => _draft = _draft.copyWith(label: _labelController.text));
  }

  void _syncFieldNote() {
    if (_fieldNoteController.text == _draft.fieldNote) {
      return;
    }
    setState(
      () => _draft = _draft.copyWith(fieldNote: _fieldNoteController.text),
    );
  }

  bool get _canContinueCurrentStep => switch (_currentStep) {
    NewFragmentFlowStep.location => _draft.hasResolvedLocation,
    NewFragmentFlowStep.photos => _draft.photos.isNotEmpty,
    NewFragmentFlowStep.basicInfo =>
      _draft.label.trim().isNotEmpty && _draft.fragmentPart.trim().isNotEmpty,
    NewFragmentFlowStep.fieldNote => _draft.fieldNote.trim().isNotEmpty,
    NewFragmentFlowStep.review => true,
  };

  void _nextStep() {
    if (!_canContinueCurrentStep ||
        _currentStep == NewFragmentFlowStep.review) {
      return;
    }
    setState(() {
      _currentStep = NewFragmentFlowStep.values[_currentStep.index + 1];
    });
  }

  void _previousStep() {
    if (_currentStep == NewFragmentFlowStep.location) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      _currentStep = NewFragmentFlowStep.values[_currentStep.index - 1];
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

  Future<void> _scanQr({bool openedFromQrRoute = false}) async {
    if (openedFromQrRoute && _didTryInitialQrScan) {
      return;
    }
    _didTryInitialQrScan = true;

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
    if (_locationOptions == null) {
      return;
    }
    setState(() {
      _draft = applyUnitSelection(
        draft: _draft,
        options: _locationOptions!,
        unitId: unitId,
      );
    });
  }

  void _selectContext(int? contextId) {
    if (_locationOptions == null) {
      return;
    }
    setState(() {
      _draft = applyContextSelection(
        draft: _draft,
        options: _locationOptions!,
        contextId: contextId,
      );
    });
  }

  void _selectFindSpot(int? findSpotId) {
    if (_locationOptions == null) {
      return;
    }
    setState(() {
      _draft = applyFindSpotSelection(
        draft: _draft,
        options: _locationOptions!,
        findSpotId: findSpotId,
      );
    });
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final result = await _imagePicker.pickImage(
      source: source,
      imageQuality: 85,
    );
    if (result == null || !mounted) {
      return;
    }

    final label = await _showPhotoLabelSheet(context);
    if (!mounted || label == null) {
      return;
    }

    final photo = DraftPhoto(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      file: File(result.path),
      label: label,
    );
    setState(() {
      _draft = _draft.copyWith(photos: [..._draft.photos, photo]);
    });
  }

  void _removeDraftPhoto(int index) {
    setState(() {
      _draft = _draft.copyWith(
        photos: [
          for (var i = 0; i < _draft.photos.length; i++)
            if (i != index) _draft.photos[i],
        ],
      );
    });
  }

  void _moveDraftPhoto(int index, int direction) {
    final target = index + direction;
    if (target < 0 || target >= _draft.photos.length) {
      return;
    }
    final updated = [..._draft.photos];
    final photo = updated.removeAt(index);
    updated.insert(target, photo);
    setState(() => _draft = _draft.copyWith(photos: updated));
  }

  Future<void> _save(String workflowAction) async {
    if (!_draft.hasResolvedLocation) {
      _showSnackBar('Resolve the fragment location first.');
      return;
    }
    if (_draft.photos.isEmpty) {
      _showSnackBar('Add at least one photo before saving.');
      return;
    }
    if (_draft.label.trim().isEmpty || _draft.fragmentPart.trim().isEmpty) {
      _showSnackBar('Complete the basic fragment info before saving.');
      return;
    }
    if (_draft.fieldNote.trim().isEmpty) {
      _showSnackBar('Field note is required before saving.');
      return;
    }

    final detail = await context.read<FieldStaffProvider>().createFragment(
      draft: _draft,
      workflowAction: workflowAction,
    );
    if (!mounted) {
      return;
    }

    if (detail == null) {
      _showSnackBar(
        _providerErrorMessage(
          context,
          'Unable to save this fragment record right now.',
        ),
      );
      return;
    }

    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (_) => FragmentDetailPage(
          fragmentId: detail.fragmentSummary.id,
          fallbackRoute: AppRoutes.fieldRecords,
        ),
      ),
    );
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
      title: 'New Fragment',
      fallbackRoute: AppRoutes.fieldRecords,
      footerBuilder: (context, compact) {
        if (_currentStep != NewFragmentFlowStep.review) {
          return _FlowActions(
            canContinue: _canContinueCurrentStep,
            onBack: _previousStep,
            onContinue: _nextStep,
            isFirstStep: _currentStep == NewFragmentFlowStep.location,
          );
        }

        return _ReviewActions(
          isSaving: provider.isMutating,
          onBack: _previousStep,
          onSaveDraft: () => _save('SAVE_DRAFT'),
          onSubmitForReview: () => _save('SUBMIT_FOR_REVIEW'),
        );
      },
      childrenBuilder: (context, compact) {
        return [
          _ProgressCard(step: _currentStep),
          const SizedBox(height: 18),
          if (_isLoadingLocationOptions)
            const SupervisorAsyncLoading(label: 'Loading location options...')
          else if (_locationError != null && _locationOptions == null)
            SupervisorAsyncError(
              message: _locationError!,
              onRetry: () => _loadLocationOptions(forceRefresh: true),
            )
          else
            _buildCurrentStep(),
        ];
      },
    );
  }

  Widget _buildCurrentStep() {
    switch (_currentStep) {
      case NewFragmentFlowStep.location:
        return _LocationStepCard(
          draft: _draft,
          options: _locationOptions!,
          qrController: _qrController,
          onCaptureSourceChanged: _setCaptureSource,
          onScanQr: _scanQr,
          onResolveQr: _resolveQr,
          onUnitSelected: _selectUnit,
          onContextSelected: _selectContext,
          onFindSpotSelected: _selectFindSpot,
        );
      case NewFragmentFlowStep.photos:
        return _PhotosStepCard(
          photos: _draft.photos,
          onAddCamera: () => _pickPhoto(ImageSource.camera),
          onAddGallery: () => _pickPhoto(ImageSource.gallery),
          onDelete: _removeDraftPhoto,
          onMove: _moveDraftPhoto,
        );
      case NewFragmentFlowStep.basicInfo:
        return _BasicInfoStepCard(
          labelController: _labelController,
          selectedPart: _draft.fragmentPart,
          onPartSelected: (value) {
            setState(() => _draft = _draft.copyWith(fragmentPart: value));
          },
        );
      case NewFragmentFlowStep.fieldNote:
        return _FieldNoteStepCard(fieldNoteController: _fieldNoteController);
      case NewFragmentFlowStep.review:
        return _ReviewStepCard(draft: _draft);
    }
  }
}

Future<String?> _openFieldQrScanner(BuildContext context) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      builder: (_) => const QrScanScreen(
        title: 'Scan QR',
        description:
            'Allow camera access if prompted, then scan the excavation QR tag to fill the value automatically.',
        autoCloseOnDetect: true,
      ),
    ),
  );
}

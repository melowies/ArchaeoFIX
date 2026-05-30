part of 'field_staff_fragment_flow.dart';

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.step});

  final NewFragmentFlowStep step;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${step.number} of ${NewFragmentFlowStep.values.length}',
            style: GoogleFonts.poppins(
              color: SupervisorPalette.primary,
              fontSize: 12.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            step.title,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 21,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            step.subtitle,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12.4,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (
                var index = 0;
                index < NewFragmentFlowStep.values.length;
                index++
              ) ...[
                if (index > 0)
                  Expanded(
                    child: Container(
                      height: 2,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: index <= step.index
                            ? SupervisorPalette.primary.withValues(alpha: 0.34)
                            : Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                _StepIndicatorChip(
                  step: NewFragmentFlowStep.values[index],
                  isActive: NewFragmentFlowStep.values[index] == step,
                  isComplete:
                      NewFragmentFlowStep.values[index].index < step.index,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in NewFragmentFlowStep.values)
                Expanded(
                  child: Text(
                    _stepLabel(item),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: item == step
                          ? SupervisorPalette.primaryDark
                          : item.index < step.index
                          ? SupervisorPalette.success
                          : SupervisorPalette.textMuted,
                      fontSize: 10.6,
                      fontWeight: item == step
                          ? FontWeight.w700
                          : FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LocationStepCard extends StatelessWidget {
  const _LocationStepCard({
    required this.draft,
    required this.options,
    required this.qrController,
    required this.onCaptureSourceChanged,
    required this.onScanQr,
    required this.onResolveQr,
    required this.onUnitSelected,
    required this.onContextSelected,
    required this.onFindSpotSelected,
  });

  final FieldFragmentDraft draft;
  final LocationOptionsData options;
  final TextEditingController qrController;
  final ValueChanged<String> onCaptureSourceChanged;
  final Future<void> Function() onScanQr;
  final Future<void> Function() onResolveQr;
  final ValueChanged<int?> onUnitSelected;
  final ValueChanged<int?> onContextSelected;
  final ValueChanged<int?> onFindSpotSelected;

  @override
  Widget build(BuildContext context) {
    final contexts = draft.unit == null
        ? const <LocationContextOption>[]
        : options.contextsLoci
              .where((item) => item.unitId == draft.unit!.id)
              .toList(growable: false);
    final findSpots = draft.unit == null
        ? const <LocationFindSpotOption>[]
        : options.findSpots
              .where(
                (item) =>
                    item.unitId == draft.unit!.id &&
                    (draft.contextLocus == null ||
                        item.contextLocusId == draft.contextLocus!.id),
              )
              .toList(growable: false);
    final unitLabels = options.units
        .map((unit) => '${unit.unitCode} | ${unit.title}')
        .toList(growable: false);
    final contextLabels = contexts
        .map((item) => '${item.code} | ${item.title}')
        .toList(growable: false);
    final findSpotLabels = findSpots
        .map((item) => '${item.spotCode} | ${item.title}')
        .toList(growable: false);
    final mappedUnits = options.units
        .where((unit) => unit.hasMapGeometry)
        .map(
          (unit) => UnitMapItem(
            id: '${unit.id}',
            code: unit.unitCode,
            title: unit.title,
            geometry: unit.geometry,
            contextCode: unit.contextCode,
            statusLabel: unit.statusLabel,
            note: unit.operationalNote,
          ),
        )
        .toList(growable: false);

    return Column(
      children: [
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SupervisorSectionLabel(title: 'Capture Method'),
              const SizedBox(height: 8),
              Text(
                'QR tags can resolve a unit, a context, or a specific find spot. Complete any remaining location steps explicitly below.',
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _ChoiceChipButton(
                      label: 'Scan QR',
                      icon: Icons.qr_code_scanner_rounded,
                      selected: draft.captureSource == 'QR',
                      onTap: () => unawaited(onScanQr()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ChoiceChipButton(
                      label: 'Enter Manually',
                      icon: Icons.edit_location_alt_outlined,
                      selected: draft.captureSource != 'QR',
                      onTap: () => onCaptureSourceChanged('MANUAL'),
                    ),
                  ),
                ],
              ),
              if (draft.captureSource == 'QR') ...[
                const SizedBox(height: 14),
                _StoneTextField(
                  controller: qrController,
                  label: 'QR Value',
                  hintText: 'Scan or type the QR code value',
                  prefixIcon: Icons.qr_code_rounded,
                ),
                const SizedBox(height: 12),
                _PrimaryStoneButton(
                  label: 'Resolve QR',
                  icon: Icons.center_focus_strong_rounded,
                  onPressed: onResolveQr,
                ),
                const SizedBox(height: 8),
                Text(
                  'Unit and context QR tags leave the remaining downstream selections for you to choose manually.',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.6,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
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
              const SupervisorSectionLabel(title: 'Excavation Path'),
              const SizedBox(height: 8),
              _StaticInfoTile(
                icon: Icons.public_outlined,
                title: options.site.name,
                subtitle: 'Active site | ${options.site.siteCode}',
              ),
              const SizedBox(height: 12),
              Text(
                'Mapped units can also be selected directly from the site map.',
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: 12.1,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              UnitMapBrowser(
                units: mappedUnits,
                selectedUnitId: draft.unit == null ? null : '${draft.unit!.id}',
                onUnitSelected: (unit) => onUnitSelected(int.tryParse(unit.id)),
                height: 220,
                emptyMessage:
                    'Assigned units without map geometry can still be selected from the dropdown below.',
              ),
              const SizedBox(height: 12),
              _StoneDropdownField<int>(
                label: 'Unit',
                value: draft.unit?.id,
                hintText: 'Select a unit',
                selectedLabels: unitLabels,
                items: [
                  for (var index = 0; index < options.units.length; index++)
                    DropdownMenuItem<int>(
                      value: options.units[index].id,
                      child: _DropdownItemLabel(text: unitLabels[index]),
                    ),
                ],
                onChanged: onUnitSelected,
              ),
              const SizedBox(height: 12),
              _StoneDropdownField<int>(
                label: 'Context / Locus',
                value: draft.contextLocus?.id,
                hintText: draft.unit == null
                    ? 'Choose a unit first'
                    : 'Select a context or locus',
                selectedLabels: contextLabels,
                items: [
                  for (var index = 0; index < contexts.length; index++)
                    DropdownMenuItem<int>(
                      value: contexts[index].id,
                      child: _DropdownItemLabel(text: contextLabels[index]),
                    ),
                ],
                onChanged: draft.unit == null ? null : onContextSelected,
              ),
              const SizedBox(height: 12),
              _StoneDropdownField<int>(
                label: 'Find Spot',
                value: draft.findSpot?.id,
                hintText: draft.contextLocus == null
                    ? 'Choose a context first'
                    : 'Select a find spot',
                selectedLabels: findSpotLabels,
                items: [
                  for (var index = 0; index < findSpots.length; index++)
                    DropdownMenuItem<int>(
                      value: findSpots[index].id,
                      child: _DropdownItemLabel(text: findSpotLabels[index]),
                    ),
                ],
                onChanged: draft.contextLocus == null
                    ? null
                    : onFindSpotSelected,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _LocationSummaryCard(location: draft.toResolvedLocation()),
      ],
    );
  }
}

class _PhotosStepCard extends StatelessWidget {
  const _PhotosStepCard({
    required this.photos,
    required this.onAddCamera,
    required this.onAddGallery,
    required this.onDelete,
    required this.onMove,
  });

  final List<DraftPhoto> photos;
  final VoidCallback onAddCamera;
  final VoidCallback onAddGallery;
  final ValueChanged<int> onDelete;
  final void Function(int index, int direction) onMove;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SupervisorSectionLabel(title: 'Capture Photos'),
              const SizedBox(height: 8),
              Text(
                'At least one photo is required. Use simple labels only when they help clarify whether the image shows the fragment or the surrounding context.',
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _PrimaryStoneButton(
                      label: 'Take Photo',
                      icon: Icons.photo_camera_outlined,
                      onPressed: onAddCamera,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SecondaryStoneButton(
                      label: 'Upload Photo',
                      icon: Icons.photo_library_outlined,
                      onPressed: onAddGallery,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (photos.isEmpty)
          const SupervisorEmptyState(
            title: 'No photos added yet',
            message:
                'Add at least one field photo before continuing to the next step.',
            icon: Icons.photo_camera_back_outlined,
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: photos.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final photo = photos[index];
              return _DraftPhotoCard(
                photo: photo,
                isFirst: index == 0,
                isLast: index == photos.length - 1,
                onMoveUp: index == 0 ? null : () => onMove(index, -1),
                onMoveDown: index == photos.length - 1
                    ? null
                    : () => onMove(index, 1),
                onDelete: () => onDelete(index),
              );
            },
          ),
      ],
    );
  }
}

class _BasicInfoStepCard extends StatelessWidget {
  const _BasicInfoStepCard({
    required this.labelController,
    required this.selectedPart,
    required this.onPartSelected,
  });

  final TextEditingController labelController;
  final String selectedPart;
  final ValueChanged<String> onPartSelected;

  @override
  Widget build(BuildContext context) {
    final partLabels = _fragmentPartOptions
        .map(_fragmentPartLabel)
        .toList(growable: false);
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SupervisorSectionLabel(title: 'Basic Info'),
          const SizedBox(height: 8),
          _StoneTextField(
            controller: labelController,
            label: 'Short Label',
            hintText: 'Example: Red slipped rim sherd',
            prefixIcon: Icons.label_outline_rounded,
          ),
          const SizedBox(height: 12),
          _StoneDropdownField<String>(
            label: 'Fragment Part',
            value: selectedPart.isEmpty ? null : selectedPart,
            hintText: 'Choose the visible part',
            selectedLabels: partLabels,
            items: [
              for (var index = 0; index < _fragmentPartOptions.length; index++)
                DropdownMenuItem<String>(
                  value: _fragmentPartOptions[index],
                  child: _DropdownItemLabel(text: partLabels[index]),
                ),
            ],
            onChanged: (value) {
              if (value != null) {
                onPartSelected(value);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _FieldNoteStepCard extends StatelessWidget {
  const _FieldNoteStepCard({required this.fieldNoteController});

  final TextEditingController fieldNoteController;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SupervisorSectionLabel(title: 'Field Note'),
          const SizedBox(height: 8),
          Text(
            'Visible observations and immediate find context.',
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12.2,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          _FieldLabel(label: 'Field Note'),
          const SizedBox(height: 8),
          TextField(
            controller: fieldNoteController,
            maxLines: 6,
            minLines: 6,
            textAlignVertical: TextAlignVertical.top,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 13.2,
              fontWeight: FontWeight.w600,
              height: 1.5,
            ),
            decoration: _stoneInputDecoration(
              hintText:
                  'Describe visible observations, material clues, and the immediate find context.',
            ).copyWith(contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 16)),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.visibility_outlined,
                size: 16,
                color: SupervisorPalette.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Keep this focused on field observations rather than expert ceramic analysis.',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.6,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReviewStepCard extends StatelessWidget {
  const _ReviewStepCard({required this.draft});

  final FieldFragmentDraft draft;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SupervisorSectionLabel(title: 'Review'),
              const SizedBox(height: 8),
              Text(
                'This summary will be saved to the backend. The record code will be generated after the first successful save.',
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              _SummaryRow(
                label: 'Capture Source',
                value: draft.captureSource == 'QR' ? 'QR' : 'Manual',
              ),
              const SizedBox(height: 10),
              _SummaryRow(
                label: 'Location',
                value: draft.toResolvedLocation().pathLabel,
              ),
              const SizedBox(height: 10),
              _SummaryRow(label: 'Photos', value: '${draft.photos.length}'),
              const SizedBox(height: 10),
              _SummaryRow(label: 'Short Label', value: draft.label.trim()),
              const SizedBox(height: 10),
              _SummaryRow(
                label: 'Fragment Part',
                value: _fragmentPartLabel(draft.fragmentPart),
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
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.52),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: SupervisorPalette.border.withValues(alpha: 0.95),
                  ),
                ),
                child: Text(
                  draft.fieldNote.trim().isEmpty
                      ? 'No field note added yet.'
                      : draft.fieldNote.trim(),
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w600,
                    height: 1.55,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LocationSummaryCard extends StatelessWidget {
  const _LocationSummaryCard({required this.location});

  final FieldResolvedLocation location;

  @override
  Widget build(BuildContext context) {
    final isResolved = location.isComplete;
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SupervisorSectionLabel(title: 'Resolved Location'),
          const SizedBox(height: 8),
          if (!isResolved)
            Text(
              'Resolve the full path before moving on to the next step.',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            )
          else ...[
            Text(
              location.pathLabel,
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textPrimary,
                fontSize: 15.2,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (location.site != null)
                  FieldStaffInfoPill(
                    icon: Icons.public_outlined,
                    label: location.site!.siteCode,
                  ),
                if (location.unit != null)
                  FieldStaffInfoPill(
                    icon: Icons.grid_view_rounded,
                    label: location.unit!.unitCode,
                  ),
                if (location.contextLocus != null)
                  FieldStaffInfoPill(
                    icon: Icons.layers_outlined,
                    label: location.contextLocus!.code,
                  ),
                if (location.findSpot != null)
                  FieldStaffInfoPill(
                    icon: Icons.place_outlined,
                    label: location.findSpot!.spotCode,
                  ),
              ],
            ),
            if (location.findSpot != null &&
                location.findSpot!.operationalNote.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                location.findSpot!.operationalNote,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _FlowActions extends StatelessWidget {
  const _FlowActions({
    required this.canContinue,
    required this.onBack,
    required this.onContinue,
    required this.isFirstStep,
  });

  final bool canContinue;
  final VoidCallback onBack;
  final VoidCallback onContinue;
  final bool isFirstStep;

  @override
  Widget build(BuildContext context) {
    return _ActionColumn(
      primaryLabel: 'Continue',
      primaryIcon: Icons.arrow_forward_rounded,
      onPrimaryPressed: canContinue ? onContinue : null,
      secondaryLabel: isFirstStep ? 'Cancel' : 'Back',
      onSecondaryPressed: onBack,
    );
  }
}

class _ReviewActions extends StatelessWidget {
  const _ReviewActions({
    required this.isSaving,
    required this.onBack,
    required this.onSaveDraft,
    required this.onSubmitForReview,
  });

  final bool isSaving;
  final VoidCallback onBack;
  final VoidCallback onSaveDraft;
  final VoidCallback onSubmitForReview;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _PrimaryStoneButton(
          label: isSaving ? 'Submitting...' : 'Submit for Review',
          icon: Icons.rate_review_outlined,
          onPressed: isSaving ? null : onSubmitForReview,
        ),
        const SizedBox(height: 10),
        _SecondaryStoneButton(
          label: 'Save Draft',
          icon: Icons.save_outlined,
          onPressed: isSaving ? null : onSaveDraft,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.center,
          child: SupervisorTextButton(
            label: 'Back',
            onPressed: isSaving ? () {} : onBack,
          ),
        ),
      ],
    );
  }
}

class _ActionColumn extends StatelessWidget {
  const _ActionColumn({
    required this.primaryLabel,
    required this.primaryIcon,
    required this.onPrimaryPressed,
    required this.secondaryLabel,
    required this.onSecondaryPressed,
  });

  final String primaryLabel;
  final IconData primaryIcon;
  final VoidCallback? onPrimaryPressed;
  final String secondaryLabel;
  final VoidCallback onSecondaryPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _PrimaryStoneButton(
          label: primaryLabel,
          icon: primaryIcon,
          onPressed: onPrimaryPressed,
        ),
        const SizedBox(height: 10),
        _SecondaryStoneButton(
          label: secondaryLabel,
          icon: Icons.arrow_back_rounded,
          onPressed: onSecondaryPressed,
        ),
      ],
    );
  }
}

class _StepIndicatorChip extends StatelessWidget {
  const _StepIndicatorChip({
    required this.step,
    required this.isActive,
    required this.isComplete,
  });

  final NewFragmentFlowStep step;
  final bool isActive;
  final bool isComplete;

  @override
  Widget build(BuildContext context) {
    final foregroundColor = isActive
        ? Colors.white
        : isComplete
        ? SupervisorPalette.success
        : SupervisorPalette.textMuted;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      height: 36,
      width: 36,
      decoration: BoxDecoration(
        gradient: isActive
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFD98358),
                  SupervisorPalette.primary,
                  SupervisorPalette.primaryDark,
                ],
              )
            : null,
        color: isActive
            ? null
            : isComplete
            ? SupervisorPalette.successSurface
            : Colors.white.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive
              ? SupervisorPalette.primaryDark.withValues(alpha: 0.14)
              : isComplete
              ? SupervisorPalette.success.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.9),
        ),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: SupervisorPalette.shadow.withValues(alpha: 0.16),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      alignment: Alignment.center,
      child: isComplete
          ? Icon(Icons.check_rounded, size: 18, color: foregroundColor)
          : Text(
              '${step.number}',
              style: GoogleFonts.poppins(
                color: foregroundColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
    );
  }
}

class _DropdownItemLabel extends StatelessWidget {
  const _DropdownItemLabel({required this.text, this.maxLines = 2});

  final String text;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textPrimary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
    );
  }
}

class _ChoiceChipButton extends StatelessWidget {
  const _ChoiceChipButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? SupervisorPalette.primary.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.48),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? SupervisorPalette.primary.withValues(alpha: 0.34)
                  : Colors.white.withValues(alpha: 0.9),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected
                    ? SupervisorPalette.primaryDark
                    : SupervisorPalette.textMuted,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: selected
                        ? SupervisorPalette.primaryDark
                        : SupervisorPalette.textPrimary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrimaryStoneButton extends StatelessWidget {
  const _PrimaryStoneButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _StoneButtonFrame(
      label: label,
      icon: icon,
      onPressed: onPressed,
      foregroundColor: Colors.white,
      iconBackgroundColor: Colors.white.withValues(alpha: 0.14),
      trailingBackgroundColor: Colors.white.withValues(alpha: 0.14),
      shadowColor: SupervisorPalette.shadow,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFD98358),
            SupervisorPalette.primary,
            SupervisorPalette.primaryDark,
          ],
        ),
      ),
    );
  }
}

class _SecondaryStoneButton extends StatelessWidget {
  const _SecondaryStoneButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _StoneButtonFrame(
      label: label,
      icon: icon,
      onPressed: onPressed,
      foregroundColor: SupervisorPalette.textPrimary,
      iconBackgroundColor: SupervisorPalette.border.withValues(alpha: 0.96),
      trailingBackgroundColor: Colors.white.withValues(alpha: 0.82),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.46),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: SupervisorPalette.border.withValues(alpha: 0.96),
        ),
      ),
    );
  }
}

class _DestructiveStoneButton extends StatelessWidget {
  const _DestructiveStoneButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _StoneButtonFrame(
      label: label,
      icon: icon,
      onPressed: onPressed,
      foregroundColor: SupervisorPalette.primaryDark,
      iconBackgroundColor: SupervisorPalette.primaryDark.withValues(
        alpha: 0.08,
      ),
      trailingBackgroundColor: Colors.white.withValues(alpha: 0.72),
      decoration: BoxDecoration(
        color: const Color(0xFFF9E8E3),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: SupervisorPalette.primary.withValues(alpha: 0.24),
        ),
      ),
    );
  }
}

class _StoneButtonFrame extends StatelessWidget {
  const _StoneButtonFrame({
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.foregroundColor,
    required this.iconBackgroundColor,
    required this.trailingBackgroundColor,
    required this.decoration,
    this.shadowColor,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color foregroundColor;
  final Color iconBackgroundColor;
  final Color trailingBackgroundColor;
  final BoxDecoration decoration;
  final Color? shadowColor;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: DecoratedBox(
        decoration: BoxDecoration(
          boxShadow: shadowColor == null
              ? null
              : [
                  BoxShadow(
                    color: shadowColor!.withValues(alpha: 0.16),
                    blurRadius: 20,
                    offset: const Offset(0, 12),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compactWidth = constraints.maxWidth < 170;

                return Ink(
                  height: compactWidth ? 68 : 56,
                  decoration: decoration,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compactWidth ? 10 : 12,
                      vertical: compactWidth ? 8 : 0,
                    ),
                    child: compactWidth
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  _StoneButtonBadge(
                                    icon: icon,
                                    foregroundColor: foregroundColor,
                                    backgroundColor: iconBackgroundColor,
                                    size: 28,
                                    iconSize: 16,
                                    radius: 10,
                                  ),
                                  const Spacer(),
                                  _StoneButtonBadge(
                                    icon: Icons.chevron_right_rounded,
                                    foregroundColor: foregroundColor,
                                    backgroundColor: trailingBackgroundColor,
                                    size: 28,
                                    iconSize: 16,
                                    radius: 10,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  color: foregroundColor,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              _StoneButtonBadge(
                                icon: icon,
                                foregroundColor: foregroundColor,
                                backgroundColor: iconBackgroundColor,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    color: foregroundColor,
                                    fontSize: 14.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              _StoneButtonBadge(
                                icon: Icons.chevron_right_rounded,
                                foregroundColor: foregroundColor,
                                backgroundColor: trailingBackgroundColor,
                              ),
                            ],
                          ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _StoneButtonBadge extends StatelessWidget {
  const _StoneButtonBadge({
    required this.icon,
    required this.foregroundColor,
    required this.backgroundColor,
    this.size = 32,
    this.iconSize = 18,
    this.radius = 12,
  });

  final IconData icon;
  final Color foregroundColor;
  final Color backgroundColor;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: size,
      width: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: foregroundColor),
    );
  }
}

class _StoneTextField extends StatelessWidget {
  const _StoneTextField({
    required this.controller,
    required this.label,
    required this.hintText,
    this.prefixIcon,
  });

  final TextEditingController controller;
  final String label;
  final String hintText;
  final IconData? prefixIcon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label: label),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          decoration: _stoneInputDecoration(
            hintText: hintText,
            prefixIcon: prefixIcon,
          ),
        ),
      ],
    );
  }
}

class _StoneDropdownField<T> extends StatelessWidget {
  const _StoneDropdownField({
    required this.label,
    required this.value,
    required this.hintText,
    required this.items,
    required this.onChanged,
    this.selectedLabels = const [],
  });

  final String label;
  final T? value;
  final String hintText;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final List<String> selectedLabels;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label: label),
        const SizedBox(height: 8),
        DropdownButtonFormField<T>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          isExpanded: true,
          itemHeight: null,
          menuMaxHeight: 320,
          selectedItemBuilder: (context) {
            return [
              for (var index = 0; index < items.length; index++)
                Align(
                  alignment: Alignment.centerLeft,
                  child: _DropdownItemLabel(
                    text: index < selectedLabels.length
                        ? selectedLabels[index]
                        : '',
                    maxLines: 1,
                  ),
                ),
            ];
          },
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: SupervisorPalette.textMuted,
          ),
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          decoration: _stoneInputDecoration(hintText: hintText),
          hint: Text(
            hintText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12.4,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textPrimary,
        fontSize: 12.4,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _StaticInfoTile extends StatelessWidget {
  const _StaticInfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.46),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Row(
        children: [
          Container(
            height: 36,
            width: 36,
            decoration: BoxDecoration(
              color: SupervisorPalette.border.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: SupervisorPalette.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value.trim().isEmpty ? 'Not available' : value,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 12.8,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _DraftPhotoCard extends StatelessWidget {
  const _DraftPhotoCard({
    required this.photo,
    required this.isFirst,
    required this.isLast,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
  });

  final DraftPhoto photo;
  final bool isFirst;
  final bool isLast;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: _DraftPhotoPreview(file: photo.file),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  _photoLabelValue(photo.label),
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isFirst)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: SupervisorPalette.successSurface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Primary',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.success,
                      fontSize: 11.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniActionButton(
                  label: 'Up',
                  icon: Icons.arrow_upward_rounded,
                  enabled: !isFirst,
                  onTap: onMoveUp,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniActionButton(
                  label: 'Down',
                  icon: Icons.arrow_downward_rounded,
                  enabled: !isLast,
                  onTap: onMoveDown,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniActionButton(
                  label: 'Delete',
                  icon: Icons.delete_outline_rounded,
                  enabled: true,
                  isDestructive: true,
                  onTap: onDelete,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DraftPhotoPreview extends StatefulWidget {
  const _DraftPhotoPreview({required this.file});

  final File file;

  @override
  State<_DraftPhotoPreview> createState() => _DraftPhotoPreviewState();
}

class _DraftPhotoPreviewState extends State<_DraftPhotoPreview> {
  late Future<Uint8List> _bytesFuture;

  @override
  void initState() {
    super.initState();
    _bytesFuture = _readPhotoBytes();
  }

  @override
  void didUpdateWidget(covariant _DraftPhotoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.path != widget.file.path) {
      _bytesFuture = _readPhotoBytes();
    }
  }

  Future<Uint8List> _readPhotoBytes() async {
    final exists = await widget.file.exists();
    if (!exists) {
      throw FileSystemException(
        'Selected photo is no longer available.',
        widget.file.path,
      );
    }
    final length = await widget.file.length();
    if (length == 0) {
      throw FileSystemException('Selected photo is empty.', widget.file.path);
    }
    return widget.file.readAsBytes();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _bytesFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint(
            'Draft photo preview failed for ${widget.file.path}: '
            '${snapshot.error}',
          );
          return const _PhotoPreviewFallback(icon: Icons.broken_image_outlined);
        }

        final bytes = snapshot.data;
        if (bytes == null) {
          return const _PhotoPreviewFallback(
            icon: Icons.photo_camera_back_outlined,
            showProgress: true,
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
            final cacheWidth = (constraints.maxWidth * devicePixelRatio)
                .round()
                .clamp(1, 1600);
            final cacheHeight = (constraints.maxHeight * devicePixelRatio)
                .round()
                .clamp(1, 1200);

            return Image.memory(
              bytes,
              key: ValueKey(widget.file.path),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: cacheWidth,
              cacheHeight: cacheHeight,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded || frame != null) {
                  return child;
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    const _PhotoPreviewFallback(
                      icon: Icons.photo_camera_back_outlined,
                      showProgress: true,
                    ),
                    child,
                  ],
                );
              },
              errorBuilder: (context, error, stackTrace) {
                debugPrint(
                  'Draft photo decode failed for ${widget.file.path}: $error',
                );
                return const _PhotoPreviewFallback(
                  icon: Icons.broken_image_outlined,
                );
              },
            );
          },
        );
      },
    );
  }
}

class _PhotoPreviewFallback extends StatelessWidget {
  const _PhotoPreviewFallback({
    required this.icon,
    this.showProgress = false,
  });

  final IconData icon;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: SupervisorPalette.border.withValues(alpha: 0.45),
      alignment: Alignment.center,
      child: showProgress
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            )
          : Icon(icon, color: SupervisorPalette.textMuted, size: 34),
    );
  }
}

class _FragmentPhotoEditorCard extends StatelessWidget {
  const _FragmentPhotoEditorCard({
    required this.photo,
    required this.isFirst,
    required this.isLast,
    required this.isEditable,
    required this.isBusy,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
  });

  final FieldFragmentPhoto photo;
  final bool isFirst;
  final bool isLast;
  final bool isEditable;
  final bool isBusy;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final imageUrl = resolveMediaUrl(photo.imageUrl);
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: SupervisorPalette.border.withValues(alpha: 0.8),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.broken_image_outlined,
                    color: SupervisorPalette.textMuted,
                    size: 32,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  _photoLabelValue(photo.label),
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (photo.isPrimary)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: SupervisorPalette.successSurface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Primary',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.success,
                      fontSize: 11.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Uploaded ${_formatDateTime(photo.uploadedAt, fallback: 'Just now')}',
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 11.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (isEditable) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MiniActionButton(
                    label: 'Up',
                    icon: Icons.arrow_upward_rounded,
                    enabled: !isBusy && !isFirst,
                    onTap: onMoveUp,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniActionButton(
                    label: 'Down',
                    icon: Icons.arrow_downward_rounded,
                    enabled: !isBusy && !isLast,
                    onTap: onMoveDown,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniActionButton(
                    label: 'Delete',
                    icon: Icons.delete_outline_rounded,
                    enabled: !isBusy,
                    isDestructive: true,
                    onTap: onDelete,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniActionButton extends StatelessWidget {
  const _MiniActionButton({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
    this.isDestructive = false,
  });

  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback? onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final foreground = isDestructive
        ? SupervisorPalette.primaryDark
        : SupervisorPalette.textPrimary;
    final background = isDestructive
        ? const Color(0xFFF9E8E3)
        : Colors.white.withValues(alpha: 0.48);
    return Opacity(
      opacity: enabled ? 1 : 0.44,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDestructive
                    ? SupervisorPalette.primary.withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.88),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: foreground),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    color: foreground,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NetworkPhotoCard extends StatelessWidget {
  const _NetworkPhotoCard({required this.photo});

  final FieldFragmentPhoto photo;

  @override
  Widget build(BuildContext context) {
    final imageUrl = resolveMediaUrl(photo.imageUrl);
    return SizedBox(
      width: 176,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.network(
                imageUrl,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: SupervisorPalette.border.withValues(alpha: 0.8),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.broken_image_outlined,
                    color: SupervisorPalette.textMuted,
                    size: 28,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _photoLabelValue(photo.label),
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 12.4,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration _stoneInputDecoration({
  required String hintText,
  String? helperText,
  IconData? prefixIcon,
}) {
  return InputDecoration(
    prefixIcon: prefixIcon == null
        ? null
        : Icon(prefixIcon, size: 18, color: SupervisorPalette.primary),
    hintText: hintText,
    helperText: helperText,
    helperMaxLines: 3,
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.54),
    hintStyle: GoogleFonts.poppins(
      color: SupervisorPalette.textMuted,
      fontSize: 12.4,
      fontWeight: FontWeight.w500,
    ),
    helperStyle: GoogleFonts.poppins(
      color: SupervisorPalette.textMuted,
      fontSize: 11.2,
      fontWeight: FontWeight.w500,
      height: 1.35,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(
        color: SupervisorPalette.border.withValues(alpha: 0.95),
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(
        color: SupervisorPalette.border.withValues(alpha: 0.95),
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(
        color: SupervisorPalette.primary.withValues(alpha: 0.32),
        width: 1.2,
      ),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(
        color: SupervisorPalette.border.withValues(alpha: 0.7),
      ),
    ),
  );
}

Future<String?> _showPhotoLabelSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SupervisorSurfaceCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Photo Label',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                for (final label in _photoLabels)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      _photoLabelValue(label),
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () => Navigator.of(context).pop(label),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

FieldFragmentDraft _draftFromDetail(FieldFragmentDetailData detail) {
  return FieldFragmentDraft(
    captureSource: detail.locationSummary.captureSource,
    qrValue: detail.locationSummary.qrValue,
    qrTagTargetType: detail.locationSummary.qrTagTargetType,
    site: detail.locationSummary.site,
    unit: detail.locationSummary.unit,
    contextLocus: detail.locationSummary.contextLocus,
    findSpot: detail.locationSummary.findSpot,
    label: detail.fragmentSummary.label,
    fragmentPart: detail.fragmentSummary.fragmentPart,
    fieldNote: detail.fieldNote,
  );
}

String _providerErrorMessage(BuildContext context, String fallback) {
  return context.read<FieldStaffProvider>().errorMessage ?? fallback;
}

String _stepLabel(NewFragmentFlowStep step) {
  switch (step) {
    case NewFragmentFlowStep.location:
      return 'Location';
    case NewFragmentFlowStep.photos:
      return 'Photos';
    case NewFragmentFlowStep.basicInfo:
      return 'Basic';
    case NewFragmentFlowStep.fieldNote:
      return 'Field Note';
    case NewFragmentFlowStep.review:
      return 'Review';
  }
}

String _fragmentPartLabel(String value) {
  switch (value.trim().toUpperCase()) {
    case 'RIM':
      return 'Rim';
    case 'BODY':
      return 'Body';
    case 'BASE':
      return 'Base';
    case 'HANDLE':
      return 'Handle';
    case 'SPOUT':
      return 'Spout';
    case 'OTHER':
      return 'Other';
    default:
      return value.trim().isEmpty ? 'Not set' : value;
  }
}

String _photoLabelValue(String value) {
  return value.trim().isEmpty ? 'No label' : value.trim();
}

String _formatDateTime(DateTime? value, {String fallback = 'Not available'}) {
  if (value == null) {
    return fallback;
  }
  return DateFormat('dd MMM yyyy | HH:mm').format(value.toLocal());
}

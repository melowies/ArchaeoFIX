import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class MemberProfilePage extends StatefulWidget {
  const MemberProfilePage({super.key, required this.membershipId});

  final int membershipId;

  @override
  State<MemberProfilePage> createState() => _MemberProfilePageState();
}

class _MemberProfilePageState extends State<MemberProfilePage> {
  late Future<TeamMemberDetailData> _future;
  final _assignmentController = TextEditingController();
  final _summaryController = TextEditingController();
  final _notesController = TextEditingController();

  String? _selectedRole;
  bool _isEditing = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _assignmentController.dispose();
    _summaryController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<TeamMemberDetailData> _load() async {
    final detail = await context
        .read<SupervisorRepository>()
        .fetchTeamMemberDetail(widget.membershipId);
    _applyMemberDraft(detail.membership);
    return detail;
  }

  void _applyMemberDraft(TeamMemberSummary member) {
    _assignmentController.text = member.assignmentLabel;
    _summaryController.text = member.summary;
    _notesController.text = member.responsibilitiesNotes;
    _selectedRole = member.role;
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _future = future);
    await future;
  }

  Future<void> _save(TeamMemberDetailData detail) async {
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    final member = detail.membership;

    try {
      final updated = await context
          .read<SupervisorRepository>()
          .updateTeamMember(
            widget.membershipId,
            role: detail.permissions.canManageTeam && member.canEditRole
                ? _selectedRole
                : null,
            assignmentLabel: _assignmentController.text.trim(),
            summary: _summaryController.text.trim(),
            responsibilitiesNotes: _notesController.text.trim(),
          );

      if (!mounted) {
        return;
      }

      _applyMemberDraft(updated.membership);
      setState(() {
        _future = Future<TeamMemberDetailData>.value(updated);
        _isEditing = false;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Membership details updated.')),
        );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  bool _canEdit(TeamMemberDetailData detail) {
    return detail.permissions.canManageTeam;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SupervisorPalette.background,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            const Positioned.fill(child: SupervisorBackdrop()),
            FutureBuilder<TeamMemberDetailData>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: SupervisorAsyncLoading(
                      label: 'Loading member profile...',
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message: snapshot.error.toString(),
                      onRetry: _refresh,
                    ),
                  );
                }

                final detail = snapshot.data;
                if (detail == null) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message: 'No member details were returned by the server.',
                      onRetry: _refresh,
                    ),
                  );
                }

                final member = detail.membership;
                final canEdit = _canEdit(detail);

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 390;
                    final horizontalPadding = constraints.maxWidth < 360
                        ? 18.0
                        : constraints.maxWidth < 430
                        ? 22.0
                        : 28.0;

                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        compact ? 14 : 18,
                        horizontalPadding,
                        30 + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SupervisorHeaderBar(
                                title: 'Member Profile',
                                onBackPressed: () =>
                                    Navigator.of(context).pop(),
                              ),
                              SizedBox(height: compact ? 16 : 18),
                              SupervisorSurfaceCard(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      height: 62,
                                      width: 62,
                                      decoration: BoxDecoration(
                                        color: SupervisorPalette.border
                                            .withValues(alpha: 0.96),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        member.user.initials,
                                        style: GoogleFonts.poppins(
                                          color: SupervisorPalette.primary,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            member.user.fullName,
                                            style: GoogleFonts.poppins(
                                              color:
                                                  SupervisorPalette.textPrimary,
                                              fontSize: 19,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            member.user.email,
                                            style: GoogleFonts.poppins(
                                              color:
                                                  SupervisorPalette.textMuted,
                                              fontSize: 12.4,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              SupervisorStatusChip(
                                                status: member.status,
                                                label: member.statusLabel,
                                              ),
                                              _RoleBadge(
                                                label: member.roleLabel,
                                              ),
                                            ],
                                          ),
                                        ],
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
                                    Text(
                                      'Membership Details',
                                      style: GoogleFonts.poppins(
                                        color: SupervisorPalette.textPrimary,
                                        fontSize: 15.2,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    if (_isEditing &&
                                        canEdit &&
                                        member.canEditRole)
                                      _RoleField(
                                        value: _selectedRole ?? member.role,
                                        onChanged: (value) {
                                          setState(() => _selectedRole = value);
                                        },
                                      )
                                    else
                                      _InfoTile(
                                        icon: Icons.badge_outlined,
                                        label: 'Role',
                                        value: member.roleLabel,
                                      ),
                                    const SizedBox(height: 12),
                                    _EditableTile(
                                      icon: Icons.place_outlined,
                                      label: 'Assigned Unit / Assignment',
                                      controller: _assignmentController,
                                      readOnly: !_isEditing,
                                      maxLines: 2,
                                    ),
                                    const SizedBox(height: 12),
                                    _EditableTile(
                                      icon: Icons.short_text_rounded,
                                      label: 'Short Description',
                                      controller: _summaryController,
                                      readOnly: !_isEditing,
                                      maxLines: 3,
                                    ),
                                    const SizedBox(height: 12),
                                    _EditableTile(
                                      icon: Icons.description_outlined,
                                      label: 'Responsibilities / Notes',
                                      controller: _notesController,
                                      readOnly: !_isEditing,
                                      maxLines: 5,
                                    ),
                                  ],
                                ),
                              ),
                              if (member.assignedUnits.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                SupervisorSurfaceCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Assigned Units',
                                        style: GoogleFonts.poppins(
                                          color: SupervisorPalette.textPrimary,
                                          fontSize: 15.2,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      ...member.assignedUnits.map(
                                        (unit) => Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 10,
                                          ),
                                          child: Row(
                                            children: [
                                              _RoleBadge(label: unit.unitCode),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  unit.title,
                                                  style: GoogleFonts.poppins(
                                                    color: SupervisorPalette
                                                        .textPrimary,
                                                    fontSize: 12.4,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              SupervisorStatusChip(
                                                status: unit.status,
                                                label: unit.statusLabel,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              if (_isEditing) ...[
                                SupervisorPrimaryButton(
                                  label: _isSaving
                                      ? 'Saving Changes...'
                                      : 'Save Changes',
                                  icon: Icons.save_outlined,
                                  onPressed: _isSaving
                                      ? null
                                      : () => _save(detail),
                                ),
                                const SizedBox(height: 10),
                                Center(
                                  child: SupervisorTextButton(
                                    label: 'Cancel',
                                    onPressed: () {
                                      _applyMemberDraft(member);
                                      setState(() => _isEditing = false);
                                    },
                                  ),
                                ),
                              ] else ...[
                                SupervisorPrimaryButton(
                                  label: canEdit
                                      ? 'Edit Membership Details'
                                      : 'Site Not Editable',
                                  icon: Icons.edit_note_rounded,
                                  onPressed: canEdit
                                      ? () {
                                          _applyMemberDraft(member);
                                          setState(() => _isEditing = true);
                                        }
                                      : null,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InputBadge(icon: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textMuted,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textPrimary,
                  fontSize: 13.4,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditableTile extends StatelessWidget {
  const _EditableTile({
    required this.icon,
    required this.label,
    required this.controller,
    required this.readOnly,
    required this.maxLines,
  });

  final IconData icon;
  final String label;
  final TextEditingController controller;
  final bool readOnly;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    if (readOnly) {
      return _InfoTile(icon: icon, label: label, value: controller.text);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 11.8,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          minLines: maxLines == 1 ? 1 : null,
          maxLines: maxLines,
          cursorColor: SupervisorPalette.primary,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.8,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF5EEE5),
            prefixIcon: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
              child: _InputBadge(icon: icon),
            ),
            prefixIconConstraints: const BoxConstraints.tightFor(
              width: 58,
              height: 52,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.74),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(
                color: SupervisorPalette.primary,
                width: 1.3,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoleField extends StatelessWidget {
  const _RoleField({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const items = <DropdownMenuItem<String>>[
      DropdownMenuItem(value: 'FIELD_STAFF', child: Text('Field Staff')),
      DropdownMenuItem(
        value: 'EXPERT_ARCHAEOLOGIST',
        child: Text('Expert Archaeologist'),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Role',
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 11.8,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: value,
          items: items,
          onChanged: (selected) {
            if (selected != null) {
              onChanged(selected);
            }
          },
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF5EEE5),
            prefixIcon: const Padding(
              padding: EdgeInsets.fromLTRB(10, 8, 8, 8),
              child: _InputBadge(icon: Icons.badge_outlined),
            ),
            prefixIconConstraints: BoxConstraints.tightFor(
              width: 58,
              height: 52,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.74),
              ),
            ),
          ),
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 13.8,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _InputBadge extends StatelessWidget {
  const _InputBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: SupervisorPalette.border.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 18, color: SupervisorPalette.primary),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: SupervisorPalette.border.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          color: SupervisorPalette.primary,
          fontSize: 11.8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

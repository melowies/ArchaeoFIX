import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/providers/auth_provider.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../widgets/supervisor_ui.dart';

class SwitchSitePage extends StatefulWidget {
  const SwitchSitePage({super.key});

  @override
  State<SwitchSitePage> createState() => _SwitchSitePageState();
}

class _SwitchSitePageState extends State<SwitchSitePage> {
  late Future<SupervisorMembershipDirectory> _future;
  int? _selectedMembershipId;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<SupervisorMembershipDirectory> _load() async {
    final data = await context.read<SupervisorRepository>().fetchMemberships();
    _selectedMembershipId ??= data.activeMembershipId;
    return data;
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _future = future);
    await future;
  }

  Future<void> _continue() async {
    final membershipId = _selectedMembershipId;
    if (membershipId == null) {
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final session = await context.read<SupervisorRepository>().switchSite(
        membershipId,
      );
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
      context.read<AuthProvider>().updateCurrentUser(session);
      final targetRoute = session.isSupervisor
          ? AppRoutes.supervisorDashboard
          : AppRoutes.home;
      context.go(targetRoute);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SupervisorPalette.background,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: SupervisorPrimaryButton(
          label: _isSubmitting
              ? 'Switching Site...'
              : 'Continue with Selected Site',
          icon: Icons.travel_explore_rounded,
          onPressed: _isSubmitting ? null : _continue,
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(child: SupervisorBackdrop()),
            FutureBuilder<SupervisorMembershipDirectory>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: SupervisorAsyncLoading(
                      label: 'Loading site memberships...',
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

                final data = snapshot.data;
                if (data == null) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: SupervisorAsyncError(
                      message:
                          'No site memberships were returned by the server.',
                      onRetry: _refresh,
                    ),
                  );
                }

                return RefreshIndicator(
                  color: SupervisorPalette.primary,
                  onRefresh: _refresh,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = constraints.maxWidth < 390;
                      final horizontalPadding = constraints.maxWidth < 360
                          ? 18.0
                          : constraints.maxWidth < 430
                          ? 22.0
                          : 28.0;

                      return ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          compact ? 14 : 18,
                          horizontalPadding,
                          110,
                        ),
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 560),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SupervisorHeaderBar(
                                    title: 'Switch Site',
                                    onBackPressed: () => context.pop(),
                                  ),
                                  SizedBox(height: compact ? 16 : 18),
                                  Text(
                                    'Choose the excavation workspace you want to continue with.',
                                    style: GoogleFonts.poppins(
                                      color: SupervisorPalette.textMuted,
                                      fontSize: compact ? 12.5 : 13,
                                      fontWeight: FontWeight.w500,
                                      height: 1.45,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Signed in as: ${data.userEmail}',
                                    style: GoogleFonts.poppins(
                                      color: SupervisorPalette.textMuted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  if (data.memberships.isEmpty)
                                    const SupervisorEmptyState(
                                      title: 'No site memberships available',
                                      message:
                                          'Available excavation workspaces will appear here once access is assigned.',
                                      icon: Icons.travel_explore_outlined,
                                    )
                                  else
                                    ListView.separated(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      itemCount: data.memberships.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 12),
                                      itemBuilder: (context, index) {
                                        final membership =
                                            data.memberships[index];
                                        return _MembershipCard(
                                          membership: membership,
                                          isSelected:
                                              membership.id ==
                                              _selectedMembershipId,
                                          onTap: membership.isActive
                                              ? () {
                                                  setState(() {
                                                    _selectedMembershipId =
                                                        membership.id;
                                                  });
                                                }
                                              : null,
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MembershipCard extends StatelessWidget {
  const _MembershipCard({
    required this.membership,
    required this.isSelected,
    this.onTap,
  });

  final SupervisorMembership membership;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: isSelected
                    ? SupervisorPalette.primary.withValues(alpha: 0.92)
                    : Colors.transparent,
                width: isSelected ? 1.4 : 0,
              ),
            ),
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
                            membership.site.name,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: 16.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Site Code: ${membership.site.siteCode}',
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textMuted,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (membership.isCurrentSite)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: SupervisorPalette.border.withValues(
                            alpha: 0.92,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Current site',
                          style: GoogleFonts.poppins(
                            color: SupervisorPalette.textMuted,
                            fontSize: 10.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _RoleBadge(label: membership.roleLabel),
                    SupervisorStatusChip(
                      status: membership.site.status,
                      label: membership.site.statusLabel,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  membership.permitInfo,
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textPrimary,
                    fontSize: 12.3,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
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

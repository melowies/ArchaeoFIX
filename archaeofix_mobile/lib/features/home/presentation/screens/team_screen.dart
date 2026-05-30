import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../data/models/supervisor_models.dart';
import '../../data/repositories/supervisor_repository.dart';
import '../../providers/supervisor_refresh_notifier.dart';
import '../widgets/supervisor_ui.dart';
import 'member_profile_screen.dart';

class TeamPage extends StatefulWidget {
  const TeamPage({super.key});

  @override
  State<TeamPage> createState() => _TeamPageState();
}

class _TeamPageState extends State<TeamPage> {
  late Future<_TeamPageData> _future;
  _TeamTab _selectedTab = _TeamTab.members;
  SupervisorRefreshNotifier? _refreshNotifier;
  int _unitsRevision = 0;
  int _siteContextRevision = 0;

  static const _navItems = <SupervisorBottomNavItemData>[
    SupervisorBottomNavItemData(label: 'Home', icon: Icons.home_rounded),
    SupervisorBottomNavItemData(label: 'Team', icon: Icons.groups_rounded),
    SupervisorBottomNavItemData(label: 'Units', icon: Icons.grid_view_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notifier = context.read<SupervisorRefreshNotifier>();
    if (identical(_refreshNotifier, notifier)) {
      return;
    }

    _refreshNotifier?.removeListener(_handleRefreshRevisionChanged);
    _refreshNotifier = notifier;
    _unitsRevision = notifier.unitsRevision;
    _siteContextRevision = notifier.siteContextRevision;
    notifier.addListener(_handleRefreshRevisionChanged);
  }

  Future<_TeamPageData> _load() async {
    final repository = context.read<SupervisorRepository>();
    final results = await Future.wait<dynamic>([
      repository.fetchTeam(),
      repository.fetchInvitations(),
    ]);

    return _TeamPageData(
      team: results[0] as TeamDirectoryData,
      invitations: results[1] as InvitationDirectoryData,
    );
  }

  Future<void> _refresh() async {
    try {
      final data = await _load();
      if (!mounted) {
        return;
      }
      setState(() => _future = Future<_TeamPageData>.value(data));
    } catch (_) {
      _showRefreshError('Could not reload team data right now.');
    }
  }

  void _handleRefreshRevisionChanged() {
    final notifier = _refreshNotifier;
    if (!mounted ||
        notifier == null ||
        (notifier.unitsRevision == _unitsRevision &&
            notifier.siteContextRevision == _siteContextRevision)) {
      return;
    }

    _unitsRevision = notifier.unitsRevision;
    _siteContextRevision = notifier.siteContextRevision;
    unawaited(_refresh());
  }

  void _showRefreshError(String message) {
    if (!mounted) {
      return;
    }

    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openMemberProfile(TeamMemberSummary member) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => MemberProfilePage(membershipId: member.id),
      ),
    );

    if (changed == true && mounted) {
      await _refresh();
    }
  }

  Future<void> _openInviteMember() async {
    final created = await context.push<bool>(AppRoutes.inviteMember);
    if (created == true && mounted) {
      await _refresh();
      setState(() => _selectedTab = _TeamTab.invitations);
    }
  }

  void _handleBottomNavSelection(int index) {
    switch (index) {
      case 0:
        context.go(AppRoutes.supervisorDashboard);
        return;
      case 1:
        return;
      case 2:
        context.go(AppRoutes.units);
        return;
    }
  }

  @override
  void dispose() {
    _refreshNotifier?.removeListener(_handleRefreshRevisionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SupervisorPalette.background,
      extendBody: true,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: SupervisorBottomNav(
          items: _navItems,
          activeIndex: 1,
          onSelected: _handleBottomNavSelection,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: SupervisorBackdrop()),
            FutureBuilder<_TeamPageData>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: SupervisorAsyncLoading(
                      label: 'Loading team memberships...',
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
                      message: 'No team data was returned by the server.',
                      onRetry: _refresh,
                    ),
                  );
                }

                final canInvite =
                    data.team.permissions.canInviteMembers &&
                    data.invitations.permissions.canInviteMembers;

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

                      return SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          compact ? 14 : 18,
                          horizontalPadding,
                          compact ? 110 : 118,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SupervisorHeaderBar(title: 'Team'),
                                SizedBox(height: compact ? 14 : 16),
                                Text(
                                  'Manage active site memberships and invitation activity.',
                                  style: GoogleFonts.poppins(
                                    color: SupervisorPalette.textMuted,
                                    fontSize: compact ? 12.3 : 12.8,
                                    fontWeight: FontWeight.w500,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Center(child: _SummaryCard(data: data)),
                                SizedBox(height: compact ? 14 : 16),
                                _SegmentedTabs(
                                  selectedTab: _selectedTab,
                                  onChanged: (tab) {
                                    setState(() => _selectedTab = tab);
                                  },
                                ),
                                const SizedBox(height: 12),
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: _selectedTab == _TeamTab.members
                                      ? _MembersList(
                                          key: const ValueKey('members'),
                                          members: data.team.members,
                                          onSelected: _openMemberProfile,
                                        )
                                      : _InvitationsList(
                                          key: const ValueKey('invitations'),
                                          invitations:
                                              data.invitations.invitations,
                                        ),
                                ),
                                const SizedBox(height: 14),
                                if (!canInvite)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Text(
                                      'Invitations are available only while the active site is in Active status.',
                                      style: GoogleFonts.poppins(
                                        color: SupervisorPalette.textMuted,
                                        fontSize: 11.8,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                SupervisorPrimaryButton(
                                  label: 'Invite Member',
                                  icon: Icons.person_add_alt_1_rounded,
                                  onPressed: canInvite
                                      ? _openInviteMember
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        ),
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

enum _TeamTab { members, invitations }

class _TeamPageData {
  const _TeamPageData({required this.team, required this.invitations});

  final TeamDirectoryData team;
  final InvitationDirectoryData invitations;
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data});

  final _TeamPageData data;

  @override
  Widget build(BuildContext context) {
    return SupervisorSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.team.site.name,
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SupervisorStatusChip(
                status: data.team.site.status,
                label: data.team.site.statusLabel,
              ),
              _MiniStat(
                label: 'Members',
                value: '${data.team.summary.totalMembers}',
              ),
              _MiniStat(
                label: 'Pending Invites',
                value: '${data.invitations.summary.pending}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
      ),
      child: Text(
        '$label: $value',
        style: GoogleFonts.poppins(
          color: SupervisorPalette.textPrimary,
          fontSize: 11.8,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({required this.selectedTab, required this.onChanged});

  final _TeamTab selectedTab;
  final ValueChanged<_TeamTab> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.36),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabButton(
              label: 'Members',
              selected: selectedTab == _TeamTab.members,
              onTap: () => onChanged(_TeamTab.members),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _TabButton(
              label: 'Invitations',
              selected: selectedTab == _TeamTab.invitations,
              onTap: () => onChanged(_TeamTab.invitations),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? SupervisorPalette.primary.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.poppins(
              color: selected
                  ? SupervisorPalette.textPrimary
                  : SupervisorPalette.textMuted,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _MembersList extends StatelessWidget {
  const _MembersList({
    super.key,
    required this.members,
    required this.onSelected,
  });

  final List<TeamMemberSummary> members;
  final ValueChanged<TeamMemberSummary> onSelected;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return const SupervisorEmptyState(
        title: 'No team members yet',
        message: 'Active site memberships will appear here once they exist.',
        icon: Icons.groups_outlined,
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: members.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final member = members[index];
        return SupervisorSurfaceCard(
          padding: EdgeInsets.zero,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => onSelected(member),
              borderRadius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _InitialBadge(label: member.user.initials),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.user.fullName,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textPrimary,
                              fontSize: 14.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            member.roleLabel,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            member.assignmentLabel,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.primary,
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            member.summary,
                            style: GoogleFonts.poppins(
                              color: SupervisorPalette.textMuted,
                              fontSize: 11.8,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        SupervisorStatusChip(
                          status: member.status,
                          label: member.statusLabel,
                        ),
                        const SizedBox(height: 18),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: SupervisorPalette.textMuted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _InvitationsList extends StatelessWidget {
  const _InvitationsList({super.key, required this.invitations});

  final List<SiteInvitationSummary> invitations;

  @override
  Widget build(BuildContext context) {
    if (invitations.isEmpty) {
      return const SupervisorEmptyState(
        title: 'No invitations',
        message: 'Pending and historical invitation activity will appear here.',
        icon: Icons.mark_email_unread_outlined,
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: invitations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final invitation = invitations[index];
        return SupervisorSurfaceCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 42,
                width: 42,
                decoration: BoxDecoration(
                  color: SupervisorPalette.border.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.mark_email_unread_outlined,
                  size: 20,
                  color: SupervisorPalette.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      invitation.email,
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.textPrimary,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      invitation.roleLabel,
                      style: GoogleFonts.poppins(
                        color: SupervisorPalette.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (invitation.createdAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Created ${formatSupervisorDate(invitation.createdAt)}',
                        style: GoogleFonts.poppins(
                          color: SupervisorPalette.textMuted,
                          fontSize: 11.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SupervisorStatusChip(
                status: invitation.status,
                label: invitation.statusLabel,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InitialBadge extends StatelessWidget {
  const _InitialBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      width: 42,
      decoration: BoxDecoration(
        color: SupervisorPalette.border.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: GoogleFonts.poppins(
          color: SupervisorPalette.primary,
          fontSize: 13.2,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

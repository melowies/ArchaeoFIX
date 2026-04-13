import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../data/models/expert_review_models.dart';
import '../../providers/expert_review_provider.dart';
import '../widgets/expert_review_ui.dart';
import '../../../home/presentation/widgets/field_staff_ui.dart';
import '../../../home/presentation/widgets/supervisor_ui.dart';

class ExpertReviewDashboardPage extends StatefulWidget {
  const ExpertReviewDashboardPage({super.key});
  @override
  State<ExpertReviewDashboardPage> createState() => _DashboardState();
}

class _DashboardState extends State<ExpertReviewDashboardPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<ExpertReviewProvider>().loadDashboard(
        forceRefresh: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ExpertReviewProvider>();
    final data = p.dashboardData;
    return ExpertReviewRootPageScaffold(
      activeTab: ExpertReviewRootTab.dashboard,
      scrollable: true,
      headerBuilder: (context, compact) => const ExpertReviewBrandHeader(
        settingsRoute: AppRoutes.expertSettings,
      ),
      bodyBuilder: (context, compact) {
        if (p.isDashboardLoading && data == null) {
          return const SupervisorAsyncLoading(
            label: 'Loading expert dashboard...',
          );
        }
        if (data == null) {
          return SupervisorAsyncError(
            message:
                p.errorMessage ?? 'The expert dashboard could not be loaded.',
            onRetry: () => p.loadDashboard(forceRefresh: true),
          );
        }
        final overview = _m(data['overview']);
        final lead = _mm(data['lead_case']);
        final activity = _l(data['recent_activity']);
        final pendingReviewCount = _i(overview['pending_review_count']);
        final aiSuggestedMatchesCount = _i(
          overview['ai_suggested_matches_count'],
        );
        final approvedCount = _i(overview['approved_count']);
        final rejectedCount = _i(overview['rejected_count']);
        final visibleActivity = activity.take(3).toList(growable: false);

        return LayoutBuilder(
          builder: (context, constraints) {
            final spacing = compact ? 10.0 : 12.0;
            final cardWidth = (constraints.maxWidth - spacing) / 2;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DashboardOverviewHero(
                  pendingReviewCount: pendingReviewCount,
                  aiSuggestedMatchesCount: aiSuggestedMatchesCount,
                  approvedCount: approvedCount,
                  rejectedCount: rejectedCount,
                  compact: compact,
                ),
                SizedBox(height: compact ? 18 : 20),
                const _DashboardSectionHeader(
                  eyebrow: 'Dashboard snapshot',
                  title: 'Review queue at a glance',
                  subtitle:
                      'See what is waiting for expert attention and which decisions have already been confirmed.',
                ),
                SizedBox(height: compact ? 10 : 12),
                Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    _metric(
                      width: cardWidth,
                      label: 'Awaiting review',
                      value: '$pendingReviewCount',
                      icon: Icons.fact_check_rounded,
                      accent: SupervisorPalette.primary,
                      supportingText: 'Needs specialist attention',
                    ),
                    _metric(
                      width: cardWidth,
                      label: 'AI Suggestions',
                      value: '$aiSuggestedMatchesCount',
                      icon: Icons.auto_awesome_rounded,
                      accent: ExpertReviewPalette.sage,
                      supportingText: 'Backend-ranked leads attached',
                    ),
                    _metric(
                      width: cardWidth,
                      label: 'Accepted',
                      value: '$approvedCount',
                      icon: Icons.check_circle_rounded,
                      accent: ExpertReviewPalette.sage,
                      supportingText: 'Confirmed fragment matches',
                    ),
                    _metric(
                      width: cardWidth,
                      label: 'Rejected',
                      value: '$rejectedCount',
                      icon: Icons.cancel_rounded,
                      accent: SupervisorPalette.primaryDark,
                      supportingText: 'Ruled-out candidate links',
                    ),
                  ],
                ),
                if (lead != null) ...[
                  SizedBox(height: compact ? 18 : 20),
                  const _DashboardSectionHeader(
                    eyebrow: 'Lead case',
                    title: 'Next fragment to review',
                    subtitle:
                        'Start with the highest-priority case and open the full review flow from here.',
                  ),
                  SizedBox(height: compact ? 10 : 12),
                  _dashboardLeadCaseCard(lead, () {
                    context.push(
                      _route(AppRoutes.expertFragmentDetail, {
                        'fragment': '${_i(lead['id'])}',
                      }),
                    );
                  }),
                ],
                SizedBox(height: compact ? 18 : 20),
                const _DashboardSectionHeader(
                  eyebrow: 'Recent activity',
                  title: 'Latest team updates',
                  subtitle:
                      'Recent field submissions and expert review actions from this excavation site.',
                ),
                SizedBox(height: compact ? 10 : 12),
                activity.isEmpty
                    ? const _DashboardActivityEmptyCard()
                    : _DashboardActivityCard(items: visibleActivity),
                SizedBox(height: compact ? 8 : 10),
              ],
            );
          },
        );
      },
    );
  }
}

class ExpertReviewQueuePage extends StatefulWidget {
  const ExpertReviewQueuePage({super.key});
  @override
  State<ExpertReviewQueuePage> createState() => _QueueState();
}

class _QueueState extends State<ExpertReviewQueuePage> {
  final _search = TextEditingController();
  String _status = '';
  String _priority = '';
  bool _aiOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(true));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(bool force) {
    return context.read<ExpertReviewProvider>().loadQueue(
      forceRefresh: force,
      query: ExpertQueueQuery(
        search: _search.text,
        status: _status,
        priority: _priority,
        aiOnly: _aiOnly,
      ),
    );
  }

  void _resetFilters() {
    setState(() {
      _search.clear();
      _status = '';
      _priority = '';
      _aiOnly = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ExpertReviewProvider>();
    final data = p.queueData;
    final records = data == null ? const <dynamic>[] : _l(data['records']);
    return ExpertReviewRootPageScaffold(
      activeTab: ExpertReviewRootTab.queue,
      headerBuilder: (context, compact) => const FieldStaffPageHeader(
        title: 'Review Queue',
        settingsRoute: AppRoutes.expertSettings,
      ),
      bodyBuilder: (context, compact) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SupervisorSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Queue Filters',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                _textField(
                  _search,
                  'Search fragments, sites, units, or contexts',
                  () => _load(true),
                ),
                const SizedBox(height: 10),
                _responsivePair(
                  compact: compact,
                  first: _dropdown('Status', _status, const {
                    '': 'All',
                    'pending': 'Pending',
                    'in_review': 'In Review',
                    'matched': 'Matched',
                    'needs_attention': 'Needs Attention',
                  }, (v) => setState(() => _status = v ?? '')),
                  second: _dropdown('Priority', _priority, const {
                    '': 'All',
                    'high': 'High',
                    'medium': 'Medium',
                    'low': 'Low',
                  }, (v) => setState(() => _priority = v ?? '')),
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  value: _aiOnly,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Only AI-backed records',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textPrimary,
                      fontSize: 13.2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Keep the queue focused on fragments that already have backend AI candidates.',
                    style: GoogleFonts.poppins(
                      color: SupervisorPalette.textMuted,
                      fontSize: 11.2,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                  onChanged: (v) => setState(() => _aiOnly = v),
                ),
                const SizedBox(height: 12),
                _responsiveActions(
                  compact: compact,
                  primary: SupervisorPrimaryButton(
                    label: p.isQueueLoading ? 'Applying...' : 'Apply Filters',
                    icon: Icons.tune_rounded,
                    onPressed: p.isQueueLoading ? null : () => _load(true),
                  ),
                  secondary: OutlinedButton(
                    onPressed: () {
                      _resetFilters();
                      _load(true);
                    },
                    child: const Text('Clear'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (p.isQueueLoading && data == null)
            const SupervisorAsyncLoading(label: 'Loading review queue...')
          else if (data == null)
            SupervisorAsyncError(
              message:
                  p.errorMessage ??
                  'The expert review queue could not be loaded.',
              onRetry: () => _load(true),
            )
          else if (records.isEmpty)
            const SupervisorEmptyState(
              title: 'No matching records',
              message: 'Try clearing a filter or broadening the search.',
              icon: Icons.search_off_rounded,
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${records.length} ${records.length == 1 ? 'case' : 'cases'} loaded from the backend',
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < records.length; i++) ...[
                  _recordCard(_m(records[i]), 'Review Case', () {
                    final record = _m(records[i]);
                    context.push(
                      _route(AppRoutes.expertFragmentDetail, {
                        'fragment': '${_i(record['id'])}',
                      }),
                    );
                  }),
                  if (i != records.length - 1) const SizedBox(height: 12),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class ExpertReviewActivityPage extends StatefulWidget {
  const ExpertReviewActivityPage({super.key});
  @override
  State<ExpertReviewActivityPage> createState() => _ActivityState();
}

class _ActivityState extends State<ExpertReviewActivityPage> {
  final _person = TextEditingController();
  final _unit = TextEditingController();
  String _role = 'ALL';
  String _action = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(true));
  }

  @override
  void dispose() {
    _person.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _load(bool force) {
    return context.read<ExpertReviewProvider>().loadActivity(
      forceRefresh: force,
      query: ExpertActivityQuery(
        person: _person.text,
        role: _role,
        activityType: _action,
        unitCode: _unit.text,
      ),
    );
  }

  void _resetFilters() {
    setState(() {
      _person.clear();
      _unit.clear();
      _role = 'ALL';
      _action = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ExpertReviewProvider>();
    final data = p.activityData;
    final filters = data == null
        ? const <String, dynamic>{}
        : _m(data['filters']);
    final items = data == null ? const <dynamic>[] : _l(data['items']);
    return ExpertReviewRootPageScaffold(
      activeTab: ExpertReviewRootTab.activity,
      headerBuilder: (context, compact) => const FieldStaffPageHeader(
        title: 'Field Activity',
        settingsRoute: AppRoutes.expertSettings,
      ),
      bodyBuilder: (context, compact) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SupervisorSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Activity Filters',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                _responsivePair(
                  compact: compact,
                  first: _textField(
                    _person,
                    'Filter by person name',
                    () => _load(true),
                  ),
                  second: _textField(
                    _unit,
                    'Filter by unit code',
                    () => _load(true),
                  ),
                ),
                const SizedBox(height: 10),
                _responsivePair(
                  compact: compact,
                  first: _dropdown('Role', _role, {
                    'ALL': 'All',
                    for (final role in _l(filters['roles']))
                      _s(role): _pretty(_s(role)),
                  }, (v) => setState(() => _role = v ?? 'ALL')),
                  second: _dropdown('Action', _action, {
                    '': 'All',
                    for (final action in _l(filters['activity_types']))
                      _s(action): _pretty(_s(action)),
                  }, (v) => setState(() => _action = v ?? '')),
                ),
                const SizedBox(height: 10),
                _responsiveActions(
                  compact: compact,
                  primary: SupervisorPrimaryButton(
                    label: p.isActivityLoading
                        ? 'Applying...'
                        : 'Apply Filters',
                    icon: Icons.filter_alt_outlined,
                    onPressed: p.isActivityLoading ? null : () => _load(true),
                  ),
                  secondary: OutlinedButton(
                    onPressed: () {
                      _resetFilters();
                      _load(true);
                    },
                    child: const Text('Clear'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (p.isActivityLoading && data == null)
            const SupervisorAsyncLoading(label: 'Loading activity feed...')
          else if (data == null)
            SupervisorAsyncError(
              message:
                  p.errorMessage ?? 'The activity feed could not be loaded.',
              onRetry: () => _load(true),
            )
          else if (items.isEmpty)
            const SupervisorEmptyState(
              title: 'No matching activity',
              message: 'Adjust the filters to bring more entries into view.',
              icon: Icons.history_toggle_off_rounded,
            )
          else
            SupervisorSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    _activityTile(_m(items[i])),
                    if (i != items.length - 1) const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ExpertFragmentDetailPage extends StatelessWidget {
  const ExpertFragmentDetailPage({super.key, required this.fragmentId});
  final String fragmentId;
  @override
  Widget build(BuildContext context) => _DetailLoader(
    title: 'Case Review',
    fragmentId: fragmentId,
    load: (p, id) => p.loadCaseReview(id, forceRefresh: true),
    select: (p, id) => p.caseReviewFragmentId == id ? p.caseReviewData : null,
    builder: (context, data) {
      final fragment = _m(data['fragment']);
      final summary = _m(data['case_summary']);
      final overview = _m(data['overview']);
      final contextData = _m(data['context']);
      final notes = _m(data['notes_and_reasoning']);
      return [
        _detailCard(
          fragment,
          summary['queue_state'],
          summary['review_priority'],
          _s(summary['status_line']),
        ),
        const SizedBox(height: 12),
        _caseSummaryCard(
          fragment: fragment,
          summary: summary,
          overview: overview,
        ),
        const SizedBox(height: 12),
        _contextCard(fragment: fragment, contextData: contextData),
        const SizedBox(height: 12),
        _notesAndReasoningCard(notes: notes, overview: overview),
      ];
    },
    footer: (context, _) => SupervisorPrimaryButton(
      label: 'Open Match Explorer',
      icon: Icons.travel_explore_rounded,
      onPressed: () => context.push(
        _route(AppRoutes.expertSuggestedMatches, {'fragment': fragmentId}),
      ),
    ),
  );
}

class ExpertSuggestedMatchesPage extends StatelessWidget {
  const ExpertSuggestedMatchesPage({
    super.key,
    required this.fragmentId,
    this.initialMode,
  });
  final String fragmentId;
  final String? initialMode;
  @override
  Widget build(BuildContext context) => _MatchExplorerScreen(
    fragmentId: fragmentId,
    initialMode: initialMode == 'manual' ? 'manual' : 'ai',
  );
}

class ExpertComparisonPage extends StatelessWidget {
  const ExpertComparisonPage({
    super.key,
    required this.fragmentId,
    this.matchId,
    this.candidateId,
    this.candidateSource,
  });
  final String fragmentId;
  final String? matchId;
  final String? candidateId;
  final String? candidateSource;
  @override
  Widget build(BuildContext context) => _ComparisonScreen(
    fragmentId: fragmentId,
    matchId: matchId,
    candidateId: candidateId,
    candidateSource: candidateSource,
  );
}

class ExpertDecisionPanelPage extends StatelessWidget {
  const ExpertDecisionPanelPage({
    super.key,
    required this.fragmentId,
    this.matchId,
    this.candidateId,
    this.candidateSource,
    this.initialMode,
  });
  final String fragmentId;
  final String? matchId;
  final String? candidateId;
  final String? candidateSource;
  final String? initialMode;
  @override
  Widget build(BuildContext context) => _DecisionScreen(
    fragmentId: fragmentId,
    matchId: matchId,
    candidateId: candidateId,
    candidateSource: candidateSource,
    initialMode: initialMode,
  );
}

class _MatchExplorerScreen extends StatefulWidget {
  const _MatchExplorerScreen({
    required this.fragmentId,
    required this.initialMode,
  });
  final String fragmentId;
  final String initialMode;
  @override
  State<_MatchExplorerScreen> createState() => _MatchExplorerState();
}

class _MatchExplorerState extends State<_MatchExplorerScreen> {
  final _search = TextEditingController();
  late String _mode = widget.initialMode;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(true));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(bool force) {
    final id = int.tryParse(widget.fragmentId);
    if (id == null) return Future.value();
    return context.read<ExpertReviewProvider>().loadMatchExplorer(
      id,
      forceRefresh: force,
      query: ExpertMatchExplorerQuery(mode: _mode, search: _search.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = int.tryParse(widget.fragmentId);
    final p = context.watch<ExpertReviewProvider>();
    final data = p.matchExplorerFragmentId == id ? p.matchExplorerData : null;
    return ExpertReviewDetailScaffold(
      title: 'Match Explorer',
      fallbackRoute: AppRoutes.expertQueue,
      childrenBuilder: (context, compact) {
        if (id == null) {
          return const [
            SupervisorEmptyState(
              title: 'Explorer unavailable',
              message: 'The selected fragment id is invalid.',
              icon: Icons.travel_explore_rounded,
            ),
          ];
        }
        if (p.isMatchExplorerLoading && data == null) {
          return const [
            SupervisorAsyncLoading(label: 'Loading match explorer...'),
          ];
        }
        if (data == null) {
          return [
            SupervisorAsyncError(
              message:
                  p.errorMessage ?? 'The match explorer could not be loaded.',
              onRetry: () => _load(true),
            ),
          ];
        }
        final fragment = _m(data['fragment']);
        final items = _mode == 'manual'
            ? _l(data['manual_results'])
            : _l(data['ai_suggestions']);
        return [
          _detailCard(
            fragment,
            '',
            '',
            'Review AI leads or surface a broader archive candidate.',
          ),
          const SizedBox(height: 12),
          SupervisorSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Explorer Controls',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text(
                        'AI Suggestions',
                        overflow: TextOverflow.ellipsis,
                      ),
                      selected: _mode == 'ai',
                      onSelected: (_) {
                        setState(() => _mode = 'ai');
                        _load(true);
                      },
                    ),
                    ChoiceChip(
                      label: const Text(
                        'Manual Search',
                        overflow: TextOverflow.ellipsis,
                      ),
                      selected: _mode == 'manual',
                      onSelected: (_) {
                        setState(() => _mode = 'manual');
                        _load(true);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  _matchExplorerHelperText(_mode),
                  style: GoogleFonts.poppins(
                    color: SupervisorPalette.textMuted,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
                if (_mode == 'manual') ...[
                  const SizedBox(height: 12),
                  _textField(
                    _search,
                    'Search archive fragments by code, title, context, or material',
                    () => _load(true),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          const SupervisorSectionLabel(title: 'Candidates'),
          const SizedBox(height: 10),
          if (_mode == 'manual')
            Text(
              _search.text.trim().isEmpty
                  ? 'Archive results update when you enter a search or switch filters.'
                  : 'Showing archive results for "${_search.text.trim()}".',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 11.4,
                fontWeight: FontWeight.w500,
              ),
            )
          else
            Text(
              'Showing backend-ranked AI suggestions already attached to this fragment.',
              style: GoogleFonts.poppins(
                color: SupervisorPalette.textMuted,
                fontSize: 11.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            _matchExplorerEmptyState(_mode, _search.text)
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  _candidateCard(_m(items[i]), () {
                    final c = _m(items[i]);
                    context.push(
                      _route(AppRoutes.expertComparison, {
                        'fragment': widget.fragmentId,
                        if (_i(c['candidate_id']) > 0)
                          'match': '${_i(c['candidate_id'])}'
                        else
                          'candidate': '${_i(c['candidate_fragment_id'])}',
                        if (_i(c['candidate_id']) <= 0)
                          'source': _s(c['source']),
                      }),
                    );
                  }),
                  if (i != items.length - 1) const SizedBox(height: 12),
                ],
              ],
            ),
        ];
      },
    );
  }
}

class _ComparisonScreen extends StatelessWidget {
  const _ComparisonScreen({
    required this.fragmentId,
    this.matchId,
    this.candidateId,
    this.candidateSource,
  });
  final String fragmentId;
  final String? matchId;
  final String? candidateId;
  final String? candidateSource;
  @override
  Widget build(BuildContext context) => _ComparisonLoader(
    title: 'Focused Comparison',
    fragmentId: fragmentId,
    matchId: matchId,
    candidateId: candidateId,
    builder: (context, data) {
      final fragment = _m(data['fragment']);
      final candidate = _m(data['candidate']);
      final comparison = _m(data['comparison']);
      final matrix = _l(comparison['attribute_matrix']);
      return [
        _detailCard(fragment, '', '', _s(comparison['summary'])),
        const SizedBox(height: 12),
        _candidateCard(candidate, null),
        const SizedBox(height: 12),
        _simpleCard('Comparison Caution', _s(comparison['caution'])),
        const SizedBox(height: 12),
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Attribute Matrix'),
              const SizedBox(height: 8),
              for (final item in matrix)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${_s(_m(item)['label'])}: ${_s(_m(item)['current_value'])} vs ${_s(_m(item)['candidate_value'])} (${_s(_m(item)['alignment'])})',
                  ),
                ),
            ],
          ),
        ),
      ];
    },
    footer: (context) => SupervisorPrimaryButton(
      label: 'Continue to Decision',
      icon: Icons.arrow_forward_rounded,
      onPressed: () => context.push(
        _route(AppRoutes.expertDecisionPanel, {
          'fragment': fragmentId,
          'match': matchId,
          'candidate': candidateId,
          'source': candidateSource,
        }),
      ),
    ),
  );
}

class _DecisionScreen extends StatefulWidget {
  const _DecisionScreen({
    required this.fragmentId,
    this.matchId,
    this.candidateId,
    this.candidateSource,
    this.initialMode,
  });
  final String fragmentId;
  final String? matchId;
  final String? candidateId;
  final String? candidateSource;
  final String? initialMode;
  @override
  State<_DecisionScreen> createState() => _DecisionState();
}

class _DecisionState extends State<_DecisionScreen> {
  final _note = TextEditingController();
  late String _decision = switch (widget.initialMode?.toLowerCase()) {
    'accept' => 'ACCEPT',
    'reject' => 'REJECT',
    _ => 'NEEDS_MORE_REVIEW',
  };
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submitDecision() async {
    final id = int.tryParse(widget.fragmentId);
    if (id == null) return;
    final provider = context.read<ExpertReviewProvider>();
    final result = await provider.submitDecision(
      id,
      candidateId: int.tryParse(widget.matchId ?? ''),
      candidateFragmentId: int.tryParse(widget.candidateId ?? ''),
      decision: _decision,
      note: _note.text,
    );
    if (!mounted || result == null) return;
    final preview = _s(_m(result['decision'])['result_preview']);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(preview.isEmpty ? 'Expert decision recorded.' : preview),
      ),
    );
    context.go(AppRoutes.expertQueue);
  }

  @override
  Widget build(BuildContext context) => _ComparisonLoader(
    title: 'Decision Workspace',
    fragmentId: widget.fragmentId,
    matchId: widget.matchId,
    candidateId: widget.candidateId,
    builder: (context, data) {
      final fragment = _m(data['fragment']);
      final candidate = _m(data['candidate']);
      final p = context.watch<ExpertReviewProvider>();
      return [
        _detailCard(
          fragment,
          '',
          '',
          'Record the final expert action and archaeological reasoning.',
        ),
        const SizedBox(height: 12),
        _candidateCard(candidate, null),
        const SizedBox(height: 12),
        SupervisorSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Accept'),
                    selected: _decision == 'ACCEPT',
                    onSelected: (_) => setState(() => _decision = 'ACCEPT'),
                  ),
                  ChoiceChip(
                    label: const Text('Reject'),
                    selected: _decision == 'REJECT',
                    onSelected: (_) => setState(() => _decision = 'REJECT'),
                  ),
                  ChoiceChip(
                    label: const Text('Needs More Review'),
                    selected: _decision == 'NEEDS_MORE_REVIEW',
                    onSelected: (_) =>
                        setState(() => _decision = 'NEEDS_MORE_REVIEW'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Expert note',
                  filled: true,
                ),
              ),
              if (p.errorMessage != null && p.errorMessage!.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    p.errorMessage!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              const SizedBox(height: 12),
              SupervisorPrimaryButton(
                label: p.isDecisionSubmitting
                    ? 'Saving Decision...'
                    : 'Record Decision',
                icon: Icons.task_alt_rounded,
                onPressed: p.isDecisionSubmitting ? null : _submitDecision,
              ),
            ],
          ),
        ),
      ];
    },
  );
}

class _DetailLoader extends StatelessWidget {
  const _DetailLoader({
    required this.title,
    required this.fragmentId,
    required this.load,
    required this.select,
    required this.builder,
    this.footer,
  });
  final String title;
  final String fragmentId;
  final Future<void> Function(ExpertReviewProvider, int) load;
  final Map<String, dynamic>? Function(ExpertReviewProvider, int) select;
  final List<Widget> Function(BuildContext, Map<String, dynamic>) builder;
  final Widget Function(BuildContext, Map<String, dynamic>)? footer;
  @override
  Widget build(BuildContext context) {
    final id = int.tryParse(fragmentId);
    final p = context.watch<ExpertReviewProvider>();
    final data = id == null ? null : select(p, id);
    if (id != null &&
        data == null &&
        !p.isCaseReviewLoading &&
        !p.isComparisonLoading) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => load(context.read<ExpertReviewProvider>(), id),
      );
    }
    return ExpertReviewDetailScaffold(
      title: title,
      fallbackRoute: AppRoutes.expertQueue,
      footerBuilder: footer == null || data == null
          ? null
          : (buildContext, compact) => footer!(buildContext, data),
      childrenBuilder: (buildContext, compact) {
        if (id == null) {
          return const [
            SupervisorEmptyState(
              title: 'Unavailable',
              message: 'The selected fragment id is invalid.',
              icon: Icons.search_off_rounded,
            ),
          ];
        }
        if ((p.isCaseReviewLoading || p.isComparisonLoading) && data == null) {
          return const [SupervisorAsyncLoading(label: 'Loading...')];
        }
        if (data == null) {
          return [
            SupervisorAsyncError(
              message: p.errorMessage ?? 'This screen could not be loaded.',
              onRetry: () => load(p, id),
            ),
          ];
        }
        return builder(context, data);
      },
    );
  }
}

class _ComparisonLoader extends StatelessWidget {
  const _ComparisonLoader({
    required this.title,
    required this.fragmentId,
    this.matchId,
    this.candidateId,
    required this.builder,
    this.footer,
  });
  final String title;
  final String fragmentId;
  final String? matchId;
  final String? candidateId;
  final List<Widget> Function(BuildContext, Map<String, dynamic>) builder;
  final Widget Function(BuildContext)? footer;
  @override
  Widget build(BuildContext context) {
    final id = int.tryParse(fragmentId);
    final p = context.watch<ExpertReviewProvider>();
    final data =
        p.comparisonKey ==
            _key(
              id,
              int.tryParse(matchId ?? ''),
              int.tryParse(candidateId ?? ''),
            )
        ? p.comparisonData
        : null;
    if (id != null && data == null && !p.isComparisonLoading) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<ExpertReviewProvider>().loadComparison(
          id,
          candidateId: int.tryParse(matchId ?? ''),
          candidateFragmentId: int.tryParse(candidateId ?? ''),
          forceRefresh: true,
        ),
      );
    }
    return ExpertReviewDetailScaffold(
      title: title,
      fallbackRoute: AppRoutes.expertQueue,
      footerBuilder: footer == null || data == null
          ? null
          : (buildContext, compact) => footer!(buildContext),
      childrenBuilder: (buildContext, compact) {
        if (id == null) {
          return const [
            SupervisorEmptyState(
              title: 'Unavailable',
              message: 'The selected fragment id is invalid.',
              icon: Icons.search_off_rounded,
            ),
          ];
        }
        if (p.isComparisonLoading && data == null) {
          return const [SupervisorAsyncLoading(label: 'Loading...')];
        }
        if (data == null) {
          return [
            SupervisorAsyncError(
              message: p.errorMessage ?? 'This screen could not be loaded.',
              onRetry: () =>
                  context.read<ExpertReviewProvider>().loadComparison(
                    id,
                    candidateId: int.tryParse(matchId ?? ''),
                    candidateFragmentId: int.tryParse(candidateId ?? ''),
                    forceRefresh: true,
                  ),
            ),
          ];
        }
        return builder(context, data);
      },
    );
  }
}

Widget _simpleCard(String title, String value) => SupervisorSurfaceCard(
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Text(
        _displayText(value),
        style: GoogleFonts.poppins(
          color: SupervisorPalette.textMuted,
          fontSize: 12.2,
          fontWeight: FontWeight.w500,
          height: 1.45,
        ),
      ),
    ],
  ),
);

class _DashboardOverviewHero extends StatelessWidget {
  const _DashboardOverviewHero({
    required this.pendingReviewCount,
    required this.aiSuggestedMatchesCount,
    required this.approvedCount,
    required this.rejectedCount,
    required this.compact,
  });

  final int pendingReviewCount;
  final int aiSuggestedMatchesCount;
  final int approvedCount;
  final int rejectedCount;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final headline = pendingReviewCount > 0
        ? '$pendingReviewCount '
              '${pendingReviewCount == 1 ? 'fragment needs' : 'fragments need'}'
              ' expert review'
        : approvedCount > 0
        ? 'Review queue is steady and decisions are landing'
        : 'Expert review desk is ready for the next case';
    final subtitle = aiSuggestedMatchesCount > 0
        ? '$aiSuggestedMatchesCount '
              '${aiSuggestedMatchesCount == 1 ? 'record already includes' : 'records already include'}'
              ' backend-ranked leads to speed up triage.'
        : 'New field submissions and AI-ranked leads will surface here as soon as they arrive.';

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFD87F56),
            SupervisorPalette.primary,
            SupervisorPalette.primaryDark,
          ],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: SupervisorPalette.primary.withValues(alpha: 0.22),
            blurRadius: 26,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned(
              right: -28,
              top: -36,
              child: Container(
                width: compact ? 146 : 176,
                height: compact ? 146 : 176,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.28),
                      Colors.white.withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: -24,
              bottom: -34,
              child: Container(
                width: compact ? 120 : 142,
                height: compact ? 120 : 142,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      ExpertReviewPalette.sageSurface.withValues(alpha: 0.28),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 18 : 22,
                compact ? 18 : 22,
                compact ? 18 : 22,
                compact ? 18 : 20,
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
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.18),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.workspace_premium_outlined,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Expert review desk',
                                    style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: compact ? 12 : 14),
                            Text(
                              headline,
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: compact ? 22 : 25,
                                fontWeight: FontWeight.w700,
                                height: 1.12,
                              ),
                            ),
                            SizedBox(height: compact ? 8 : 10),
                            Text(
                              subtitle,
                              style: GoogleFonts.poppins(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: compact ? 11.4 : 12.4,
                                fontWeight: FontWeight.w500,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: compact ? 12 : 16),
                      Container(
                        width: compact ? 94 : 104,
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 10 : 12,
                          vertical: compact ? 14 : 16,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$pendingReviewCount',
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: compact ? 30 : 34,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Awaiting review',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 10.4,
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 16 : 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _DashboardHeroPill(
                        icon: Icons.auto_awesome_rounded,
                        value: '$aiSuggestedMatchesCount',
                        label: 'AI suggestions',
                        accent: ExpertReviewPalette.sage,
                      ),
                      _DashboardHeroPill(
                        icon: Icons.check_circle_outline_rounded,
                        value: '$approvedCount',
                        label: 'Accepted',
                        accent: ExpertReviewPalette.sage,
                      ),
                      _DashboardHeroPill(
                        icon: Icons.cancel_outlined,
                        value: '$rejectedCount',
                        label: 'Rejected',
                        accent: ExpertReviewPalette.claySurface,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardHeroPill extends StatelessWidget {
  const _DashboardHeroPill({
    required this.icon,
    required this.value,
    required this.label,
    required this.accent,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 24,
            width: 24,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 13, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 13.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: Colors.white.withValues(alpha: 0.86),
              fontSize: 10.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardSectionHeader extends StatelessWidget {
  const _DashboardSectionHeader({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });

  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SupervisorSectionLabel(title: eyebrow),
        const SizedBox(height: 6),
        Text(
          title,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            height: 1.12,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.inkMuted,
            fontSize: 11.6,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

Widget _dashboardLeadCaseCard(Map<String, dynamic> record, VoidCallback onTap) {
  final aiSuggestions = _i(record['ai_suggestion_count']);
  final expertLeads = _i(record['expert_candidate_count']);
  final topSimilarity = _d(record['top_similarity_percent']);

  return Container(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFCF8), Color(0xFFF6EEE6), Color(0xFFFDF8F2)],
      ),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: ExpertReviewPalette.line),
      boxShadow: [
        BoxShadow(
          color: SupervisorPalette.shadow.withValues(alpha: 0.05),
          blurRadius: 12,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.56),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.pending_actions_rounded,
                  size: 14,
                  color: SupervisorPalette.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Lead case',
                  style: GoogleFonts.poppins(
                    color: ExpertReviewPalette.ink,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _fragmentCode(record),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.inkMuted,
              fontSize: 11.0,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _fragmentTitle(record),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.ink,
              fontSize: 19,
              fontWeight: FontWeight.w700,
              height: 1.16,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              if (_hasMeaningfulText(record['queue_state']))
                ExpertStatusChip(
                  status: _s(record['queue_state']),
                  compact: true,
                ),
              if (_hasMeaningfulText(record['review_priority']))
                ExpertPriorityChip(
                  priority: _s(record['review_priority']),
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.58),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ExpertReviewPalette.line),
            ),
            child: Column(
              children: [
                _dashboardLeadInfoPanel(
                  icon: Icons.place_outlined,
                  label: 'Location',
                  value: _fragmentLocation(record),
                  maxLines: 2,
                ),
                const SizedBox(height: 10),
                Container(
                  height: 1,
                  color: ExpertReviewPalette.line.withValues(alpha: 0.9),
                ),
                const SizedBox(height: 10),
                _dashboardLeadInfoPanel(
                  icon: Icons.rule_folder_outlined,
                  label: 'Review state',
                  value: _displayText(
                    record['status_line'],
                    fallback:
                        'Review state will appear after the next backend sync.',
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          if (aiSuggestions > 0 ||
              expertLeads > 0 ||
              topSimilarity != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (aiSuggestions > 0)
                  _dashboardLeadMetric(
                    label: 'AI suggestions',
                    value: '$aiSuggestions',
                  ),
                if (expertLeads > 0)
                  _dashboardLeadMetric(
                    label: 'Expert leads',
                    value: '$expertLeads',
                  ),
                if (topSimilarity != null)
                  _dashboardLeadMetric(
                    label: 'Top similarity',
                    value: _formatPercent(topSimilarity),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          _DashboardActionButton(label: 'Open Case Review', onPressed: onTap),
        ],
      ),
    ),
  );
}

class _DashboardActivityCard extends StatelessWidget {
  const _DashboardActivityCard({required this.items});

  final List<dynamic> items;

  @override
  Widget build(BuildContext context) {
    return _dashboardPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 34,
                width: 34,
                decoration: BoxDecoration(
                  color: ExpertReviewPalette.surfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.local_activity_outlined,
                  size: 18,
                  color: SupervisorPalette.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recent activity',
                      style: GoogleFonts.poppins(
                        color: ExpertReviewPalette.ink,
                        fontSize: 15.0,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Latest fragment submissions and review actions.',
                      style: GoogleFonts.poppins(
                        color: ExpertReviewPalette.inkMuted,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: ExpertReviewPalette.line),
                ),
                child: Text(
                  '${items.length}',
                  style: GoogleFonts.poppins(
                    color: ExpertReviewPalette.ink,
                    fontSize: 12.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (var index = 0; index < items.length; index++)
            Padding(
              padding: EdgeInsets.only(
                bottom: index == items.length - 1 ? 0 : 8,
              ),
              child: _dashboardActivityRow(_m(items[index])),
            ),
        ],
      ),
    );
  }
}

class _DashboardActivityEmptyCard extends StatelessWidget {
  const _DashboardActivityEmptyCard();

  @override
  Widget build(BuildContext context) {
    return _dashboardPanel(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 44,
              width: 44,
              decoration: BoxDecoration(
                color: ExpertReviewPalette.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.local_activity_outlined,
                color: ExpertReviewPalette.inkMuted,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No activity yet',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Recent field and expert work will appear here once the site starts recording activity.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.inkMuted,
                fontSize: 11.4,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _dashboardActivityRow(Map<String, dynamic> item) {
  return ExpertActivityTile(
    personName: _displayText(item['person_name'], fallback: 'System'),
    roleLabel: _firstMeaningful([
      item['role_label'],
      _pretty(_s(item['role'])),
    ], fallback: 'System'),
    relatedCode: _normalizedText(item['related_code']),
    summary: _normalizedText(item['description']),
    timestamp: _fmt(_dt(item['timestamp'])),
    action: _s(item['action']),
    actionLabel: _normalizedText(item['action_label']),
    compact: true,
  );
}

Widget _activityTile(Map<String, dynamic> item) => ExpertActivityTile(
  personName: _displayText(item['person_name'], fallback: 'System'),
  roleLabel: _firstMeaningful([
    item['role_label'],
    _pretty(_s(item['role'])),
  ], fallback: 'System'),
  relatedCode: _normalizedText(item['related_code']),
  summary: _normalizedText(item['description']),
  timestamp: _fmt(_dt(item['timestamp'])),
  action: _s(item['action']),
  actionLabel: _normalizedText(item['action_label']),
);

Widget _dashboardPanel({
  required Widget child,
  EdgeInsets padding = const EdgeInsets.all(12),
}) => Container(
  width: double.infinity,
  decoration: BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withValues(alpha: 0.94),
        ExpertReviewPalette.surface.withValues(alpha: 0.88),
        const Color(0xFFF7EEE4).withValues(alpha: 0.92),
      ],
    ),
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: ExpertReviewPalette.line),
    boxShadow: [
      BoxShadow(
        color: SupervisorPalette.shadow.withValues(alpha: 0.08),
        blurRadius: 20,
        offset: const Offset(0, 10),
      ),
    ],
  ),
  child: ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Stack(
      children: [
        Positioned(
          right: -26,
          top: -30,
          child: Container(
            width: 124,
            height: 124,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  SupervisorPalette.primary.withValues(alpha: 0.10),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    ),
  ),
);

Widget _dashboardLeadInfoPanel({
  required IconData icon,
  required String label,
  required String value,
  int maxLines = 1,
}) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Container(
      height: 30,
      width: 30,
      decoration: BoxDecoration(
        color: ExpertReviewPalette.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 15, color: SupervisorPalette.primary),
    ),
    const SizedBox(width: 8),
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.inkMuted,
              fontSize: 10.0,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.ink,
              fontSize: 12.4,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ],
      ),
    ),
  ],
);

Widget _dashboardLeadMetric({required String label, required String value}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ExpertReviewPalette.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ExpertReviewPalette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.ink,
              fontSize: 13.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.inkMuted,
              fontSize: 10.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

class _DashboardActionButton extends StatelessWidget {
  const _DashboardActionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return Opacity(
      opacity: enabled ? 1 : 0.64,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(18),
          child: Ink(
            height: 50,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFD67D55),
                  SupervisorPalette.primary,
                  SupervisorPalette.primaryDark,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: SupervisorPalette.primary.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Container(
                    height: 30,
                    width: 30,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.rate_review_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    height: 30,
                    width: 30,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _textField(TextEditingController c, String hint, VoidCallback submit) =>
    TextField(
      controller: c,
      maxLines: 1,
      onSubmitted: (_) => submit(),
      textInputAction: TextInputAction.search,
      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        filled: true,
        fillColor: const Color(0xFFF5EEE5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide.none,
        ),
      ),
    );
Widget _dropdown(
  String label,
  String value,
  Map<String, String> options,
  ValueChanged<String?> onChanged,
) {
  final entries = options.entries.toList(growable: false);
  return DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    menuMaxHeight: 320,
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: const Color(0xFFF5EEE5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: BorderSide.none,
      ),
    ),
    items: entries
        .map(
          (entry) => DropdownMenuItem<String>(
            value: entry.key,
            child: Text(
              entry.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        )
        .toList(growable: false),
    selectedItemBuilder: (context) => [
      for (final entry in entries)
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            entry.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: onChanged,
  );
}

Widget _metric({
  required double width,
  required String label,
  required String value,
  required IconData icon,
  required Color accent,
  String? supportingText,
}) => SizedBox(
  width: width,
  child: ExpertSummaryCard(
    label: label,
    value: value,
    icon: icon,
    accent: accent,
    supportingText: supportingText,
    dense: true,
  ),
);

Widget _recordCard(
  Map<String, dynamic> r,
  String cta,
  VoidCallback onTap,
) => SupervisorSurfaceCard(
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _recordHeading(r),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (_hasMeaningfulText(r['queue_state']))
            ExpertStatusChip(status: _s(r['queue_state'])),
          if (_hasMeaningfulText(r['review_priority']))
            ExpertPriorityChip(priority: _s(r['review_priority'])),
        ],
      ),
      const SizedBox(height: 10),
      _labeledBodyText(
        'Location',
        _fragmentLocation(r),
        fallback: 'Context pending assignment',
      ),
      const SizedBox(height: 8),
      _labeledBodyText(
        'Current status',
        _displayText(
          r['status_line'],
          fallback: 'Review state will appear after the next backend sync.',
        ),
      ),
      if (_i(r['ai_suggestion_count']) > 0 ||
          _i(r['expert_candidate_count']) > 0 ||
          _d(r['top_similarity_percent']) != null) ...[
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_i(r['ai_suggestion_count']) > 0)
              _metaPill('AI suggestions', '${_i(r['ai_suggestion_count'])}'),
            if (_i(r['expert_candidate_count']) > 0)
              _metaPill('Expert leads', '${_i(r['expert_candidate_count'])}'),
            if (_d(r['top_similarity_percent']) != null)
              _metaPill(
                'Top similarity',
                _formatPercent(r['top_similarity_percent']),
              ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      SupervisorPrimaryButton(
        label: cta,
        icon: Icons.arrow_forward_rounded,
        onPressed: onTap,
      ),
    ],
  ),
);

Widget _candidateCard(Map<String, dynamic> c, VoidCallback? onTap) {
  final fragment = _m(c['fragment']);
  final rationale = _firstMeaningful([
    c['rationale'],
    _m(fragment)['description'],
    _m(fragment)['field_note'],
  ], fallback: 'No comparison rationale has been provided yet.');

  return SupervisorSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _recordHeading(fragment),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metaPill('Confidence', _formatPercent(c['confidence_percent'])),
            _metaPill(
              'Source',
              _displayText(c['source_label'], fallback: 'Archive result'),
            ),
            if (_hasMeaningfulText(c['suggestion_status_label']))
              _metaPill(
                'Suggestion',
                _displayText(c['suggestion_status_label']),
              ),
          ],
        ),
        const SizedBox(height: 10),
        _labeledBodyText(
          'Location',
          _fragmentLocation(fragment),
          fallback: 'Context pending assignment',
        ),
        const SizedBox(height: 8),
        _labeledBodyText('Why this candidate fits', rationale, maxLines: 4),
        if (onTap != null) ...[
          const SizedBox(height: 12),
          SupervisorPrimaryButton(
            label: 'Open Comparison',
            icon: Icons.compare_arrows_rounded,
            onPressed: onTap,
          ),
        ],
      ],
    ),
  );
}

Widget _detailCard(
  Map<String, dynamic> fragment,
  dynamic status,
  dynamic priority,
  String note,
) => SupervisorSurfaceCard(
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _recordHeading(fragment),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (_hasMeaningfulText(status)) ExpertStatusChip(status: _s(status)),
          if (_hasMeaningfulText(priority))
            ExpertPriorityChip(priority: _s(priority)),
        ],
      ),
      const SizedBox(height: 10),
      _labeledBodyText(
        'Location path',
        _fragmentLocation(fragment),
        fallback: 'Context pending assignment',
      ),
      const SizedBox(height: 8),
      _labeledBodyText(
        'Workflow note',
        _displayText(note, fallback: 'No workflow note is available yet.'),
      ),
    ],
  ),
);

Widget _caseSummaryCard({
  required Map<String, dynamic> fragment,
  required Map<String, dynamic> summary,
  required Map<String, dynamic> overview,
}) {
  final objectSummary = _firstMeaningful([
    overview['object_summary'],
    fragment['description'],
    fragment['field_note'],
  ], fallback: 'No object summary has been recorded yet.');
  final conditionNote = _normalizedText(overview['condition_note']);

  return SupervisorSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Object Summary',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          objectSummary,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 12.2,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metaPill(
              'AI suggestions',
              '${_i(summary['ai_suggestion_count'])}',
            ),
            if (_d(summary['top_similarity_percent']) != null)
              _metaPill(
                'Top similarity',
                _formatPercent(summary['top_similarity_percent']),
              ),
          ],
        ),
        if (conditionNote.isNotEmpty) ...[
          const SizedBox(height: 10),
          _labeledBodyText('Condition note', conditionNote, maxLines: 3),
        ],
      ],
    ),
  );
}

Widget _contextCard({
  required Map<String, dynamic> fragment,
  required Map<String, dynamic> contextData,
}) {
  final site = _m(contextData['site']);
  final unit = _m(contextData['unit']);
  final context = _m(contextData['context']);
  final findSpot = _m(contextData['find_spot']);

  return SupervisorSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Context', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_hasMeaningfulText(unit['unit_code']))
              _metaPill('Unit', _displayText(unit['unit_code'])),
            if (_hasMeaningfulText(context['code']))
              _metaPill('Context', _displayText(context['code'])),
            if (_hasMeaningfulText(findSpot['spot_code']))
              _metaPill('Find spot', _displayText(findSpot['spot_code'])),
          ],
        ),
        const SizedBox(height: 10),
        _labeledBodyText(
          'Site',
          _firstMeaningful([
            site['name'],
            site['site_code'],
          ], fallback: 'Site not available'),
        ),
        const SizedBox(height: 8),
        _labeledBodyText(
          'Location path',
          _fragmentLocation(fragment),
          fallback: 'Context pending assignment',
        ),
        if (_hasMeaningfulText(context['title']) ||
            _hasMeaningfulText(context['description'])) ...[
          const SizedBox(height: 8),
          _labeledBodyText(
            'Context note',
            _firstMeaningful([
              context['title'],
              context['description'],
            ], fallback: 'No context note has been added yet.'),
            maxLines: 4,
          ),
        ],
        if (_hasMeaningfulText(findSpot['title']) ||
            _hasMeaningfulText(findSpot['operational_note'])) ...[
          const SizedBox(height: 8),
          _labeledBodyText(
            'Find spot',
            _firstMeaningful([
              findSpot['title'],
              findSpot['operational_note'],
            ], fallback: 'No find spot note has been added yet.'),
            maxLines: 4,
          ),
        ],
      ],
    ),
  );
}

Widget _notesAndReasoningCard({
  required Map<String, dynamic> notes,
  required Map<String, dynamic> overview,
}) {
  final sections = <({String title, String value})>[
    if (_hasMeaningfulText(overview['field_note']))
      (title: 'Field note', value: _displayText(overview['field_note'])),
    if (_hasMeaningfulText(notes['latest_review_note']))
      (
        title: 'Latest expert note',
        value: _displayText(notes['latest_review_note']),
      ),
    if (_hasMeaningfulText(notes['ai_context']))
      (title: 'AI context', value: _displayText(notes['ai_context'])),
  ];

  return SupervisorSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Notes & Reasoning',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (sections.isEmpty)
          Text(
            'No field or expert notes are available for this case yet.',
            style: GoogleFonts.poppins(
              color: SupervisorPalette.textMuted,
              fontSize: 12.2,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          )
        else
          for (var i = 0; i < sections.length; i++) ...[
            _labeledBodyText(sections[i].title, sections[i].value, maxLines: 5),
            if (i != sections.length - 1) const SizedBox(height: 10),
          ],
      ],
    ),
  );
}

Widget _responsivePair({
  required bool compact,
  required Widget first,
  required Widget second,
}) => compact
    ? Column(children: [first, const SizedBox(height: 10), second])
    : Row(
        children: [
          Expanded(child: first),
          const SizedBox(width: 10),
          Expanded(child: second),
        ],
      );

Widget _responsiveActions({
  required bool compact,
  required Widget primary,
  required Widget secondary,
}) => compact
    ? Column(
        children: [
          SizedBox(width: double.infinity, child: primary),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: secondary),
        ],
      )
    : Row(
        children: [
          Expanded(child: primary),
          const SizedBox(width: 10),
          Expanded(child: secondary),
        ],
      );

Widget _recordHeading(Map<String, dynamic> record) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      _fragmentCode(record),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textMuted,
        fontSize: 11.2,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    ),
    const SizedBox(height: 4),
    Text(
      _fragmentTitle(record),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textPrimary,
        fontSize: 15.2,
        fontWeight: FontWeight.w700,
        height: 1.24,
      ),
    ),
  ],
);

Widget _labeledBodyText(
  String label,
  String value, {
  int maxLines = 3,
  String fallback = 'Not available',
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      label.toUpperCase(),
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textMuted,
        fontSize: 10.6,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
      ),
    ),
    const SizedBox(height: 4),
    Text(
      _displayText(value, fallback: fallback),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textMuted,
        fontSize: 12.1,
        fontWeight: FontWeight.w500,
        height: 1.42,
      ),
    ),
  ],
);

Widget _metaPill(String label, String value) => ConstrainedBox(
  constraints: const BoxConstraints(maxWidth: 220),
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: 0.88)),
    ),
    child: Text(
      '$label: $value',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.poppins(
        color: SupervisorPalette.textPrimary,
        fontSize: 10.8,
        fontWeight: FontWeight.w600,
        height: 1.15,
      ),
    ),
  ),
);

Widget _matchExplorerEmptyState(String mode, String search) {
  final title = switch (mode) {
    'manual' =>
      search.trim().isEmpty
          ? 'Start a manual search'
          : 'No archive candidates found',
    _ => 'No AI candidates yet',
  };
  final message = switch (mode) {
    'manual' =>
      search.trim().isEmpty
          ? 'Search by fragment code, title, material, unit, or context to surface archive candidates.'
          : 'Try a broader search term or switch to AI Suggestions to review backend-ranked leads.',
    _ =>
      'This fragment does not have backend AI suggestions yet. Switch to Manual Search to keep the review moving.',
  };

  return SupervisorSurfaceCard(
    child: Column(
      children: [
        Container(
          height: 52,
          width: 52,
          decoration: BoxDecoration(
            color: SupervisorPalette.border,
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: Icon(
            mode == 'manual'
                ? Icons.search_off_rounded
                : Icons.auto_awesome_mosaic_outlined,
            color: SupervisorPalette.textMuted,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: SupervisorPalette.textMuted,
            fontSize: 12.2,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
        ),
      ],
    ),
  );
}

String _matchExplorerHelperText(String mode) => switch (mode) {
  'manual' =>
    'Manual Search scans the archive so you can widen the review beyond the AI shortlist.',
  _ =>
    'AI Suggestions show the backend-ranked candidates already linked to this fragment.',
};

Map<String, dynamic> _m(dynamic v) => ExpertJson.asMap(v);
Map<String, dynamic>? _mm(dynamic v) => ExpertJson.asNullableMap(v);
List<dynamic> _l(dynamic v) => ExpertJson.asList(v);
String _s(dynamic v) => ExpertJson.asString(v);
int _i(dynamic v) => ExpertJson.asInt(v);
double? _d(dynamic v) => ExpertJson.asNullableDouble(v);
DateTime? _dt(dynamic v) => ExpertJson.asDateTime(v);
String _fmt(DateTime? v) => v == null
    ? 'Time unavailable'
    : DateFormat('dd MMM yyyy, HH:mm').format(v.toLocal());
String _pretty(String value) {
  final normalized = _normalizedText(value);
  if (normalized.isEmpty) {
    return 'System';
  }

  return normalized
      .replaceAll('_', ' ')
      .toLowerCase()
      .split(' ')
      .where((p) => p.isNotEmpty)
      .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
      .join(' ');
}

String _normalizedText(dynamic value) {
  final normalized = _s(value).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (normalized.isEmpty) {
    return '';
  }

  switch (normalized.toLowerCase()) {
    case 'null':
    case 'none':
    case 'n/a':
    case 'na':
    case '-':
      return '';
    default:
      return normalized;
  }
}

bool _hasMeaningfulText(dynamic value) => _normalizedText(value).isNotEmpty;

String _displayText(dynamic value, {String fallback = 'Not available'}) {
  final normalized = _normalizedText(value);
  return normalized.isEmpty ? fallback : normalized;
}

String _firstMeaningful(
  List<dynamic> values, {
  String fallback = 'Not available',
}) {
  for (final value in values) {
    final normalized = _normalizedText(value);
    if (normalized.isNotEmpty) {
      return normalized;
    }
  }
  return fallback;
}

String _fragmentCode(Map<String, dynamic> fragment) =>
    _displayText(fragment['code'], fallback: 'Code pending');

String _fragmentTitle(
  Map<String, dynamic> fragment, {
  String fallback = 'Untitled fragment',
}) {
  final code = _normalizedText(fragment['code']);
  for (final value in [
    fragment['title'],
    fragment['description'],
    fragment['field_note'],
  ]) {
    final normalized = _normalizedText(value);
    if (normalized.isNotEmpty && normalized != code) {
      return normalized;
    }
  }
  return code.isNotEmpty ? code : fallback;
}

String _fragmentLocation(Map<String, dynamic> fragment) {
  final site = _m(fragment['site']);
  final unit = _m(fragment['unit']);
  final context = _m(fragment['context']);
  final findSpot = _m(fragment['find_spot']);
  final parts = [
    _normalizedText(site['site_code']),
    _normalizedText(unit['unit_code']),
    _normalizedText(context['code']),
    _normalizedText(findSpot['spot_code']),
  ].where((value) => value.isNotEmpty).toList(growable: false);

  return parts.isEmpty ? 'Context pending assignment' : parts.join(' / ');
}

String _formatPercent(dynamic value) {
  final percent = _d(value);
  if (percent == null) {
    return 'Not available';
  }
  return '${percent.toStringAsFixed(1)}%';
}

String _route(String path, Map<String, String?> query) {
  final filtered = <String, String>{};
  query.forEach((k, v) {
    if (v != null && v.trim().isNotEmpty) filtered[k] = v;
  });
  return filtered.isEmpty
      ? path
      : Uri(path: path, queryParameters: filtered).toString();
}

String _key(int? fragmentId, int? candidateId, int? candidateFragmentId) =>
    '${fragmentId ?? ''}|${candidateId ?? ''}|${candidateFragmentId ?? ''}';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/utils/media_url_resolver.dart';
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
                        'Start with the strongest queued case and open the full review flow from here.',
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
  bool _aiOnly = false;
  bool _postFrameLoadQueued = false;

  @override
  void initState() {
    super.initState();
    _schedulePostFrameLoad(true);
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
        aiOnly: _aiOnly,
      ),
    );
  }

  void _schedulePostFrameLoad(bool force) {
    if (_postFrameLoadQueued) {
      return;
    }
    _postFrameLoadQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _postFrameLoadQueued = false;
      if (!mounted) {
        return;
      }
      _load(force);
    });
  }

  void _resetFilters() {
    setState(() {
      _search.clear();
      _status = '';
      _aiOnly = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ExpertReviewProvider>();
    final data = p.queueData;
    final shouldReloadInvalidatedQueue =
        data == null && !p.isQueueLoading && p.errorMessage == null;
    if (shouldReloadInvalidatedQueue) {
      _schedulePostFrameLoad(true);
    }
    final records = data == null
        ? const <Map<String, dynamic>>[]
        : _l(data['records'])
              .map(_m)
              .where((record) => record.isNotEmpty)
              .toList(growable: false);
    final hasActiveFilters =
        _search.text.trim().isNotEmpty || _status.trim().isNotEmpty || _aiOnly;
    final emptyTitle = switch (_status) {
      'matched' => 'No matched records',
      'rejected' => 'No rejected records',
      'needs_attention' => 'No cases needing more review',
      _ => hasActiveFilters ? 'No matching records' : 'Review queue is clear',
    };
    final emptyMessage = switch (_status) {
      'matched' =>
        'Accepted fragment pairs will appear here after a decision is recorded.',
      'rejected' =>
        'Rejected candidate decisions will appear here after expert review.',
      'needs_attention' =>
        'Cases marked Needs More Review will stay visible here.',
      _ =>
        hasActiveFilters
            ? 'Try clearing a filter or broadening the search.'
            : 'Pending and in-review fragments will appear here when they need expert attention.',
    };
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
                _dropdown('Status', _status, const {
                  '': 'All',
                  'pending': 'Pending',
                  'in_review': 'In Review',
                  'matched': 'Matched',
                  'rejected': 'Rejected',
                  'needs_attention': 'Needs More Review',
                }, (v) => setState(() => _status = v ?? '')),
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
                  primary: _FilterPrimaryActionButton(
                    label: p.isQueueLoading ? 'Applying...' : 'Apply Filters',
                    icon: Icons.tune_rounded,
                    onPressed: p.isQueueLoading ? null : () => _load(true),
                  ),
                  secondary: _FilterSecondaryActionButton(
                    label: 'Clear Filters',
                    icon: Icons.restart_alt_rounded,
                    onPressed: () {
                      _resetFilters();
                      _load(true);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if ((p.isQueueLoading || shouldReloadInvalidatedQueue) &&
              data == null)
            const SupervisorAsyncLoading(label: 'Loading review queue...')
          else if (data == null)
            SupervisorAsyncError(
              message:
                  p.errorMessage ??
                  'The expert review queue could not be loaded.',
              onRetry: () => _load(true),
            )
          else if (records.isEmpty)
            SupervisorEmptyState(
              title: emptyTitle,
              message: emptyMessage,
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
                  _recordCard(records[i], _recordCtaLabel(records[i]), () {
                    final record = records[i];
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
  DateTime? _dateFrom;
  DateTime? _dateTo;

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
        dateFrom: _dateFrom,
        dateTo: _dateTo,
      ),
    );
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: isStart
          ? (_dateFrom ?? _dateTo ?? now)
          : (_dateTo ?? _dateFrom ?? now),
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (selected == null || !mounted) {
      return;
    }

    setState(() {
      if (isStart) {
        _dateFrom = selected;
        if (_dateTo != null && _dateTo!.isBefore(selected)) {
          _dateTo = selected;
        }
      } else {
        _dateTo = selected;
        if (_dateFrom != null && _dateFrom!.isAfter(selected)) {
          _dateFrom = selected;
        }
      }
    });
  }

  void _resetFilters() {
    setState(() {
      _person.clear();
      _unit.clear();
      _role = 'ALL';
      _action = '';
      _dateFrom = null;
      _dateTo = null;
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
                _responsivePair(
                  compact: compact,
                  first: _dateFilterButton(
                    label: 'From',
                    value: _dateFrom,
                    icon: Icons.event_available_outlined,
                    onTap: () => _pickDate(isStart: true),
                  ),
                  second: _dateFilterButton(
                    label: 'To',
                    value: _dateTo,
                    icon: Icons.event_outlined,
                    onTap: () => _pickDate(isStart: false),
                  ),
                ),
                const SizedBox(height: 10),
                _responsiveActions(
                  compact: compact,
                  primary: _FilterPrimaryActionButton(
                    label: p.isActivityLoading
                        ? 'Applying...'
                        : 'Apply Filters',
                    icon: Icons.filter_alt_outlined,
                    onPressed: p.isActivityLoading ? null : () => _load(true),
                  ),
                  secondary: _FilterSecondaryActionButton(
                    label: 'Clear Filters',
                    icon: Icons.restart_alt_rounded,
                    onPressed: () {
                      _resetFilters();
                      _load(true);
                    },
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
      final brokenEdges = _m(data['broken_edges']);
      final contextData = _m(data['context']);
      final notes = _m(data['notes_and_reasoning']);
      final decisionStatus = _caseDecisionStatus(data, summary);
      final isDecisionAware = decisionStatus != 'pending';
      return [
        _caseOverviewCard(
          fragment: fragment,
          status: summary['queue_state'],
          note: _s(summary['status_line']),
        ),
        const SizedBox(height: 12),
        if (isDecisionAware)
          _decisionAwareCaseSummaryCard(
            data: data,
            fragment: fragment,
            summary: summary,
            overview: overview,
          )
        else
          _caseSummaryCard(
            fragment: fragment,
            summary: summary,
            overview: overview,
          ),
        if (!isDecisionAware || decisionStatus == 'needs_more_review') ...[
          const SizedBox(height: 12),
          _brokenEdgeReviewCard(
            context: context,
            fragmentId: int.tryParse(fragmentId),
            brokenEdges: brokenEdges,
            compact: MediaQuery.sizeOf(context).width < 390,
          ),
        ],
        const SizedBox(height: 12),
        _contextCard(fragment: fragment, contextData: contextData),
        const SizedBox(height: 12),
        _notesAndReasoningCard(notes: notes, overview: overview),
      ];
    },
    footer: (context, data) => _caseReviewFooterForDecision(
      context: context,
      data: data,
      fragmentId: fragmentId,
      compact: MediaQuery.sizeOf(context).width < 390,
      fallback: () => _caseReviewMatchExplorerCta(
        compact: MediaQuery.sizeOf(context).width < 390,
        onPressed: () => context.push(
          _route(AppRoutes.expertSuggestedMatches, {'fragment': fragmentId}),
        ),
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
  final _contextFilter = TextEditingController();
  late String _mode = widget.initialMode;
  int? _unitId;
  String _material = '';
  DateTime? _dateFrom;
  DateTime? _dateTo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(true));
  }

  @override
  void dispose() {
    _search.dispose();
    _contextFilter.dispose();
    super.dispose();
  }

  Future<void> _load(bool force) {
    final id = int.tryParse(widget.fragmentId);
    if (id == null) return Future.value();
    final query = _mode == 'manual'
        ? ExpertMatchExplorerQuery(
            mode: _mode,
            search: _search.text,
            unitId: _unitId,
            material: _material,
            context: _contextFilter.text,
            dateFrom: _dateFrom,
            dateTo: _dateTo,
          )
        : ExpertMatchExplorerQuery(mode: _mode);
    return context.read<ExpertReviewProvider>().loadMatchExplorer(
      id,
      forceRefresh: force,
      query: query,
    );
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: isStart
          ? (_dateFrom ?? _dateTo ?? now)
          : (_dateTo ?? _dateFrom ?? now),
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (selected == null || !mounted) {
      return;
    }

    setState(() {
      if (isStart) {
        _dateFrom = selected;
        if (_dateTo != null && _dateTo!.isBefore(selected)) {
          _dateTo = selected;
        }
      } else {
        _dateTo = selected;
        if (_dateFrom != null && _dateFrom!.isAfter(selected)) {
          _dateFrom = selected;
        }
      }
    });
  }

  void _clearManualFilters() {
    setState(() {
      _search.clear();
      _contextFilter.clear();
      _unitId = null;
      _material = '';
      _dateFrom = null;
      _dateTo = null;
    });
    _load(true);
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
        final availableFilters = _m(data['available_filters']);
        final items = _mode == 'manual'
            ? _l(data['manual_results'])
            : _l(data['ai_suggestions']);
        return [
          _matchExplorerSelectedFragmentCard(
            fragment: fragment,
            note: 'Review AI leads or surface a broader archive candidate.',
          ),
          const SizedBox(height: 14),
          _matchExplorerControlsCard(
            compact: compact,
            mode: _mode,
            searchController: _search,
            contextController: _contextFilter,
            availableFilters: availableFilters,
            selectedUnitId: _unitId,
            selectedMaterial: _material,
            dateFrom: _dateFrom,
            dateTo: _dateTo,
            onModeChanged: (nextMode) {
              if (_mode == nextMode) {
                return;
              }
              setState(() => _mode = nextMode);
              _load(true);
            },
            onUnitChanged: (value) => setState(() => _unitId = value),
            onMaterialChanged: (value) {
              setState(() => _material = value ?? '');
            },
            onPickDate: _pickDate,
            onSearch: () => _load(true),
            onClearFilters: _clearManualFilters,
          ),
          const SizedBox(height: 14),
          _matchExplorerCandidatesHeader(
            mode: _mode,
            search: _search.text,
            count: items.length,
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            _matchExplorerEmptyState(_mode, _search.text)
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (_mode == 'manual')
                    _manualCandidateCard(_m(items[i]), () {
                      final c = _m(items[i]);
                      final candidateFragmentId = _i(
                        c['candidate_fragment_id'],
                      );
                      if (candidateFragmentId <= 0) {
                        return;
                      }
                      context.push(
                        _route(AppRoutes.expertComparison, {
                          'fragment': widget.fragmentId,
                          'candidate': '$candidateFragmentId',
                          'source': 'manual',
                        }),
                      );
                    })
                  else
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
        _comparisonSelectedFragmentCard(
          fragment: fragment,
          summary: _s(comparison['summary']),
        ),
        const SizedBox(height: 14),
        _comparisonCandidateCard(candidate: candidate, comparison: comparison),
        const SizedBox(height: 14),
        _comparisonCautionCard(_s(comparison['caution'])),
        const SizedBox(height: 14),
        _comparisonAttributeMatrixCard(matrix),
      ];
    },
    footer: (context) => _comparisonDecisionCta(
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
      final comparison = _m(data['comparison']);
      final p = context.watch<ExpertReviewProvider>();
      return [
        _comparisonSelectedFragmentCard(
          fragment: fragment,
          summary: _s(comparison['summary']),
        ),
        const SizedBox(height: 14),
        _comparisonCandidateCard(candidate: candidate, comparison: comparison),
        const SizedBox(height: 14),
        _decisionPanelCard(
          decision: _decision,
          noteController: _note,
          errorMessage: p.errorMessage,
          onDecisionChanged: (decision) => setState(() => _decision = decision),
        ),
      ];
    },
    footer: (context) {
      final p = context.watch<ExpertReviewProvider>();
      return _decisionRecordFooter(
        decision: _decision,
        isSubmitting: p.isDecisionSubmitting,
        onPressed: p.isDecisionSubmitting ? null : _submitDecision,
      );
    },
  );
}

Widget _decisionPanelCard({
  required String decision,
  required TextEditingController noteController,
  required ValueChanged<String> onDecisionChanged,
  String? errorMessage,
}) {
  final accent = _decisionAccent(decision);

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseSectionHeader(
          icon: Icons.fact_check_rounded,
          title: 'Final decision',
          subtitle: 'Expert action and note',
          accent: accent,
          trailing: _decisionStatePill(decision),
        ),
        const SizedBox(height: 16),
        _decisionActionGroup(
          decision: decision,
          onDecisionChanged: onDecisionChanged,
        ),
        const SizedBox(height: 16),
        _decisionNoteField(noteController),
        if (errorMessage != null && errorMessage.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          _decisionErrorMessage(errorMessage.trim()),
        ],
      ],
    ),
  );
}

Widget _decisionActionGroup({
  required String decision,
  required ValueChanged<String> onDecisionChanged,
}) {
  final options = [
    (
      value: 'ACCEPT',
      label: 'Accept',
      icon: Icons.check_circle_outline_rounded,
      accent: SupervisorPalette.success,
    ),
    (
      value: 'REJECT',
      label: 'Reject',
      icon: Icons.block_rounded,
      accent: ExpertReviewPalette.brick,
    ),
    (
      value: 'NEEDS_MORE_REVIEW',
      label: 'Needs More Review',
      icon: Icons.rate_review_outlined,
      accent: SupervisorPalette.warning,
    ),
  ];

  return LayoutBuilder(
    builder: (context, constraints) {
      final stacked = constraints.maxWidth < 430;
      final children = [
        for (final option in options)
          _decisionActionOption(
            label: option.label,
            icon: option.icon,
            accent: option.accent,
            selected: decision == option.value,
            stacked: stacked,
            onTap: () => onDecisionChanged(option.value),
          ),
      ];

      if (stacked) {
        return Column(
          children: [
            for (var index = 0; index < children.length; index++) ...[
              children[index],
              if (index != children.length - 1) const SizedBox(height: 9),
            ],
          ],
        );
      }

      return Row(
        children: [
          for (var index = 0; index < children.length; index++) ...[
            Expanded(child: children[index]),
            if (index != children.length - 1) const SizedBox(width: 8),
          ],
        ],
      );
    },
  );
}

Widget _decisionActionOption({
  required String label,
  required IconData icon,
  required Color accent,
  required bool selected,
  required bool stacked,
  required VoidCallback onTap,
}) {
  final foreground = selected ? Colors.white : ExpertReviewPalette.ink;
  final mutedForeground = selected
      ? Colors.white.withValues(alpha: 0.82)
      : ExpertReviewPalette.inkMuted;

  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: selected ? null : onTap,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        height: stacked ? 56 : 72,
        decoration: BoxDecoration(
          color: selected ? null : Colors.white.withValues(alpha: 0.58),
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    accent.withValues(alpha: 0.94),
                    accent,
                    SupervisorPalette.primaryDark.withValues(alpha: 0.92),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? Colors.white.withValues(alpha: 0.26)
                : ExpertReviewPalette.line.withValues(alpha: 0.82),
            width: selected ? 1.2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: stacked ? 12 : 9),
          child: Row(
            mainAxisAlignment: stacked
                ? MainAxisAlignment.start
                : MainAxisAlignment.center,
            children: [
              Container(
                height: stacked ? 32 : 30,
                width: stacked ? 32 : 30,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.16)
                      : accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.18)
                        : accent.withValues(alpha: 0.12),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: stacked ? 17 : 16,
                  color: selected ? Colors.white : accent,
                ),
              ),
              SizedBox(width: stacked ? 10 : 7),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: stacked ? Alignment.centerLeft : Alignment.center,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: GoogleFonts.poppins(
                      color: foreground,
                      fontSize: stacked ? 13.4 : 12.4,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
              if (stacked || selected) ...[
                SizedBox(width: stacked ? 10 : 6),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: stacked ? 18 : 16,
                  color: selected ? Colors.white : mutedForeground,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _decisionNoteField(TextEditingController controller) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          _caseIconBadge(
            Icons.edit_note_rounded,
            ExpertReviewPalette.slate,
            size: 32,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Expert note',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.ink,
                fontSize: 13.2,
                fontWeight: FontWeight.w800,
                height: 1.2,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      TextField(
        controller: controller,
        minLines: 4,
        maxLines: 6,
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.newline,
        style: GoogleFonts.poppins(
          color: ExpertReviewPalette.ink,
          fontSize: 12.8,
          fontWeight: FontWeight.w500,
          height: 1.48,
          letterSpacing: 0,
        ),
        decoration: InputDecoration(
          hintText: 'Add reasoning, caveats, or follow-up context',
          hintStyle: GoogleFonts.poppins(
            color: ExpertReviewPalette.inkMuted.withValues(alpha: 0.72),
            fontSize: 12.4,
            fontWeight: FontWeight.w500,
            height: 1.42,
            letterSpacing: 0,
          ),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.58),
          contentPadding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide(
              color: ExpertReviewPalette.line.withValues(alpha: 0.82),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide(
              color: ExpertReviewPalette.line.withValues(alpha: 0.82),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide(
              color: SupervisorPalette.primary.withValues(alpha: 0.72),
              width: 1.4,
            ),
          ),
        ),
      ),
    ],
  );
}

Widget _decisionErrorMessage(String message) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    decoration: BoxDecoration(
      color: ExpertReviewPalette.brick.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: ExpertReviewPalette.brick.withValues(alpha: 0.16),
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.error_outline_rounded,
          size: 17,
          color: ExpertReviewPalette.brick,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            message,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.brick,
              fontSize: 11.8,
              fontWeight: FontWeight.w600,
              height: 1.42,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _decisionStatePill(String decision) {
  final accent = _decisionAccent(decision);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.11),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: accent.withValues(alpha: 0.16)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(_decisionIcon(decision), size: 12, color: accent),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            _decisionShortLabel(decision),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: accent,
              fontSize: 10.4,
              fontWeight: FontWeight.w800,
              height: 1.1,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _decisionRecordFooter({
  required String decision,
  required bool isSubmitting,
  required VoidCallback? onPressed,
}) {
  final accent = _decisionAccent(decision);

  return LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 360;
      final showSubtitle = constraints.maxWidth >= 310;
      final enabled = onPressed != null;

      return Opacity(
        opacity: enabled || isSubmitting ? 1 : 0.62,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: SupervisorPalette.shadow.withValues(alpha: 0.18),
                blurRadius: 22,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(26),
              child: Ink(
                height: showSubtitle ? (compact ? 64 : 68) : 58,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFD98358),
                      SupervisorPalette.primary,
                      SupervisorPalette.primaryDark,
                    ],
                  ),
                  border: Border.all(color: Colors.white24),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 16),
                  child: Row(
                    children: [
                      Container(
                        height: compact ? 34 : 38,
                        width: compact ? 34 : 38,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: isSubmitting
                            ? const SizedBox(
                                height: 17,
                                width: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Icon(
                                _decisionIcon(decision),
                                size: compact ? 18 : 19,
                                color: Colors.white,
                              ),
                      ),
                      SizedBox(width: compact ? 11 : 13),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSubmitting
                                  ? 'Saving Decision...'
                                  : 'Record Decision',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: compact ? 14.4 : 15.6,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                                letterSpacing: 0,
                              ),
                            ),
                            if (showSubtitle) ...[
                              const SizedBox(height: 3),
                              Text(
                                _decisionLabel(decision),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  color: Colors.white.withValues(alpha: 0.80),
                                  fontSize: compact ? 10.8 : 11.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      SizedBox(width: compact ? 10 : 12),
                      Container(
                        height: compact ? 32 : 34,
                        width: compact ? 32 : 34,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

String _decisionLabel(String decision) {
  return switch (decision) {
    'ACCEPT' => 'Accept',
    'REJECT' => 'Reject',
    _ => 'Needs More Review',
  };
}

String _decisionShortLabel(String decision) {
  return switch (decision) {
    'ACCEPT' => 'Accept',
    'REJECT' => 'Reject',
    _ => 'Needs review',
  };
}

IconData _decisionIcon(String decision) {
  return switch (decision) {
    'ACCEPT' => Icons.check_circle_outline_rounded,
    'REJECT' => Icons.block_rounded,
    _ => Icons.rate_review_outlined,
  };
}

Color _decisionAccent(String decision) {
  return switch (decision) {
    'ACCEPT' => SupervisorPalette.success,
    'REJECT' => ExpertReviewPalette.brick,
    _ => SupervisorPalette.warning,
  };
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

Widget _comparisonSelectedFragmentCard({
  required Map<String, dynamic> fragment,
  required String summary,
}) {
  final imageUrl = _fragmentImageUrl(fragment);

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseSectionHeader(
          icon: Icons.center_focus_strong_rounded,
          title: 'Selected fragment',
          subtitle: _fragmentCode(fragment),
          accent: SupervisorPalette.primary,
          trailing: _comparisonRoleBadge(
            label: 'Baseline',
            accent: SupervisorPalette.primary,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _fragmentTitle(fragment),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 17.4,
            fontWeight: FontWeight.w800,
            height: 1.22,
            letterSpacing: 0,
          ),
        ),
        if (imageUrl.isNotEmpty) ...[
          const SizedBox(height: 14),
          _comparisonEvidenceImage(url: imageUrl, icon: Icons.photo_outlined),
        ],
        const SizedBox(height: 14),
        _comparisonTextPanel(
          icon: Icons.place_outlined,
          label: 'Location',
          value: _fragmentLocation(fragment),
          fallback: 'Context pending assignment',
          accent: SupervisorPalette.primary,
          maxLines: 4,
        ),
        const SizedBox(height: 10),
        _comparisonReadableBlock(
          label: 'Comparison summary',
          value: _displayText(
            summary,
            fallback: 'No comparison summary has been generated yet.',
          ),
          accent: SupervisorPalette.primary,
          maxLines: 7,
        ),
      ],
    ),
  );
}

Widget _comparisonCandidateCard({
  required Map<String, dynamic> candidate,
  required Map<String, dynamic> comparison,
}) {
  final fragment = _m(candidate['fragment']);
  final manualCandidate = _isManualCandidate(candidate);
  final previewUrl = manualCandidate
      ? ''
      : _normalizedText(candidate['reconstruction_preview_url']);
  final fragmentImageUrl = _fragmentImageUrl(fragment);
  final imageUrl = previewUrl.isNotEmpty ? previewUrl : fragmentImageUrl;
  final imageIcon = previewUrl.isNotEmpty
      ? Icons.auto_awesome_mosaic_outlined
      : Icons.photo_outlined;
  final evidence = _m(comparison['evidence']);
  final rationale = _firstMeaningful([
    evidence['summary'],
    candidate['rationale'],
    fragment['description'],
    fragment['field_note'],
  ], fallback: 'No comparison rationale has been provided yet.');

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseSectionHeader(
          icon: Icons.extension_rounded,
          title: manualCandidate ? 'Compared fragment' : 'Compared candidate',
          subtitle: _fragmentCode(fragment),
          accent: ExpertReviewPalette.sage,
          trailing: manualCandidate
              ? null
              : _comparisonRoleBadge(
                  label: _displayText(
                    candidate['source_label'],
                    fallback: 'Archive result',
                  ),
                  accent: ExpertReviewPalette.sage,
                ),
        ),
        const SizedBox(height: 14),
        Text(
          _fragmentTitle(fragment),
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            height: 1.24,
            letterSpacing: 0,
          ),
        ),
        if (imageUrl.isNotEmpty) ...[
          const SizedBox(height: 14),
          _comparisonEvidenceImage(url: imageUrl, icon: imageIcon),
        ],
        if (!manualCandidate) ...[
          const SizedBox(height: 14),
          _comparisonMetricPanel([
            _comparisonMetricChip(
              label: 'Confidence',
              value: _formatPercent(candidate['confidence_percent']),
              icon: Icons.verified_outlined,
              accent: SupervisorPalette.warning,
            ),
            if (_d(candidate['merge_score_percent']) != null)
              _comparisonMetricChip(
                label: 'Merge',
                value: _formatPercent(candidate['merge_score_percent']),
                icon: Icons.call_merge_rounded,
                accent: ExpertReviewPalette.brick,
              ),
            if (_d(candidate['reconstruction_score_percent']) != null)
              _comparisonMetricChip(
                label: 'Reconstruction',
                value: _formatPercent(
                  candidate['reconstruction_score_percent'],
                ),
                icon: Icons.auto_awesome_mosaic_outlined,
                accent: SupervisorPalette.primary,
              ),
            _comparisonMetricChip(
              label: 'Source',
              value: _displayText(
                candidate['source_label'],
                fallback: 'Archive result',
              ),
              icon: Icons.archive_outlined,
              accent: ExpertReviewPalette.slate,
            ),
            if (_hasMeaningfulText(candidate['pipeline_status_label']))
              _comparisonMetricChip(
                label: 'Pipeline',
                value: _displayText(candidate['pipeline_status_label']),
                icon: Icons.account_tree_outlined,
                accent: SupervisorPalette.primary,
              ),
            if (_hasMeaningfulText(candidate['suggestion_status_label']))
              _comparisonMetricChip(
                label: 'Suggestion',
                value: _displayText(candidate['suggestion_status_label']),
                icon: Icons.fact_check_outlined,
                accent: ExpertReviewPalette.sage,
              ),
          ]),
        ],
        const SizedBox(height: 14),
        _comparisonTextPanel(
          icon: Icons.place_outlined,
          label: 'Location',
          value: _fragmentLocation(fragment),
          fallback: 'Context pending assignment',
          accent: ExpertReviewPalette.sage,
          maxLines: 4,
        ),
        if (manualCandidate) ...[
          const SizedBox(height: 10),
          _comparisonTextPanel(
            icon: Icons.category_outlined,
            label: 'Material profile',
            value: _fragmentMaterialSummary(fragment),
            fallback: 'Material details pending',
            accent: ExpertReviewPalette.sage,
            maxLines: 4,
          ),
          if (_fragmentFindSpotLabel(fragment).isNotEmpty) ...[
            const SizedBox(height: 10),
            _comparisonTextPanel(
              icon: Icons.place_outlined,
              label: 'Find spot',
              value: _fragmentFindSpotLabel(fragment),
              accent: ExpertReviewPalette.sage,
              maxLines: 4,
            ),
          ],
        ] else ...[
          const SizedBox(height: 10),
          _comparisonTextPanel(
            icon: Icons.psychology_alt_outlined,
            label: 'Why this candidate fits',
            value: rationale,
            accent: ExpertReviewPalette.sage,
            maxLines: 9,
          ),
        ],
      ],
    ),
  );
}

Widget _comparisonMetricPanel(List<Widget> chips) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.46),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.80),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _caseIconBadge(
              Icons.analytics_outlined,
              ExpertReviewPalette.sage,
              size: 30,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'Candidate metrics',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 12.4,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),
        _comparisonMetricGrid(chips),
      ],
    ),
  );
}

Widget _comparisonMetricGrid(List<Widget> chips) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 340 ? 2 : 1;
      final spacing = columns == 2 ? 10.0 : 0.0;
      final itemWidth = columns == 2
          ? (constraints.maxWidth - spacing) / 2
          : constraints.maxWidth;

      return Wrap(
        spacing: spacing,
        runSpacing: 10,
        children: [
          for (final chip in chips) SizedBox(width: itemWidth, child: chip),
        ],
      );
    },
  );
}

Widget _comparisonMetricChip({
  required String label,
  required String value,
  required IconData icon,
  required Color accent,
}) {
  return Container(
    constraints: const BoxConstraints(minHeight: 58),
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.70),
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: accent.withValues(alpha: 0.12)),
      boxShadow: [
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.58),
          blurRadius: 10,
          spreadRadius: -7,
          offset: const Offset(-3, -3),
        ),
      ],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          height: 30,
          width: 30,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.11),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.12)),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 15, color: accent),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w800,
                  height: 1.18,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _comparisonTextPanel({
  required IconData icon,
  required String label,
  required String value,
  required Color accent,
  String fallback = 'Not available',
  int maxLines = 4,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.56),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.76),
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 32,
          width: 32,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.12)),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 15, color: accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 11.4,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _displayText(value, fallback: fallback),
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 12.6,
                  fontWeight: FontWeight.w500,
                  height: 1.56,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _comparisonReadableBlock({
  required String label,
  required String value,
  required Color accent,
  int maxLines = 5,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.075),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: accent.withValues(alpha: 0.12)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 11.2,
            fontWeight: FontWeight.w800,
            height: 1.2,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.inkMuted,
            fontSize: 12.7,
            fontWeight: FontWeight.w500,
            height: 1.58,
            letterSpacing: 0,
          ),
        ),
      ],
    ),
  );
}

Widget _comparisonCautionCard(String value) {
  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(14),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: SupervisorPalette.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: SupervisorPalette.warning.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 34,
            width: 34,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.58),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: SupervisorPalette.warning.withValues(alpha: 0.18),
              ),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.report_problem_outlined,
              size: 18,
              color: SupervisorPalette.warning,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Comparison Caution',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: ExpertReviewPalette.ink,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _displayText(
                    value,
                    fallback:
                        'Review the evidence manually before final acceptance.',
                  ),
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: ExpertReviewPalette.inkMuted,
                    fontSize: 12.3,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _comparisonAttributeMatrixCard(List<dynamic> matrix) {
  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseSectionHeader(
          icon: Icons.table_chart_outlined,
          title: 'Attribute Matrix',
          subtitle: 'Selected fragment and candidate values',
          accent: ExpertReviewPalette.slate,
        ),
        const SizedBox(height: 14),
        if (matrix.isEmpty)
          _caseEmptyState(
            icon: Icons.table_rows_outlined,
            title: 'No attributes available',
            message: 'Attribute comparisons will appear after backend sync.',
            accent: ExpertReviewPalette.slate,
          )
        else
          Column(
            children: [
              for (var i = 0; i < matrix.length; i++) ...[
                _comparisonMatrixRow(_m(matrix[i])),
                if (i != matrix.length - 1) const SizedBox(height: 9),
              ],
            ],
          ),
      ],
    ),
  );
}

Widget _comparisonMatrixRow(Map<String, dynamic> item) {
  final state = _normalizedText(item['alignment']);
  final visual = _comparisonAlignmentVisual(state);
  final currentValue = _displayText(item['current_value'], fallback: 'Missing');
  final candidateValue = _displayText(
    item['candidate_value'],
    fallback: 'Missing',
  );

  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.54),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: visual.foreground.withValues(alpha: 0.16)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final stackValues = constraints.maxWidth < 360;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    _displayText(item['label'], fallback: 'Attribute'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: ExpertReviewPalette.ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      height: 1.24,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _comparisonAlignmentPill(visual),
              ],
            ),
            const SizedBox(height: 10),
            if (stackValues) ...[
              _comparisonValueCell(
                label: 'Selected',
                value: currentValue,
                accent: SupervisorPalette.primary,
              ),
              const SizedBox(height: 8),
              _comparisonValueCell(
                label: 'Candidate',
                value: candidateValue,
                accent: ExpertReviewPalette.sage,
              ),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _comparisonValueCell(
                      label: 'Selected',
                      value: currentValue,
                      accent: SupervisorPalette.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _comparisonValueCell(
                      label: 'Candidate',
                      value: candidateValue,
                      accent: ExpertReviewPalette.sage,
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    ),
  );
}

Widget _comparisonValueCell({
  required String label,
  required String value,
  required Color accent,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
    decoration: BoxDecoration(
      color: ExpertReviewPalette.surface.withValues(alpha: 0.70),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.74),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: accent,
            fontSize: 9.8,
            fontWeight: FontWeight.w800,
            height: 1.12,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 12.2,
            fontWeight: FontWeight.w600,
            height: 1.35,
            letterSpacing: 0,
          ),
        ),
      ],
    ),
  );
}

Widget _comparisonAlignmentPill(ExpertVisual visual) {
  return Container(
    constraints: const BoxConstraints(minHeight: 30),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: visual.background.withValues(alpha: 0.82),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: visual.foreground.withValues(alpha: 0.18)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(visual.icon, size: 13, color: visual.foreground),
        const SizedBox(width: 5),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 112),
          child: Text(
            visual.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: visual.foreground,
              fontSize: 10.6,
              fontWeight: FontWeight.w800,
              height: 1.1,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );
}

ExpertVisual _comparisonAlignmentVisual(String state) {
  switch (state.trim().toUpperCase()) {
    case 'ALIGNED':
      return const ExpertVisual(
        label: 'Aligned',
        foreground: ExpertReviewPalette.sage,
        background: ExpertReviewPalette.sageSurface,
        icon: Icons.check_circle_outline_rounded,
      );
    case 'MISMATCH':
      return const ExpertVisual(
        label: 'Mismatch',
        foreground: ExpertReviewPalette.brick,
        background: ExpertReviewPalette.claySurface,
        icon: Icons.error_outline_rounded,
      );
    case 'CHECK_MANUALLY':
      return const ExpertVisual(
        label: 'Manual check',
        foreground: SupervisorPalette.warning,
        background: SupervisorPalette.warningSurface,
        icon: Icons.manage_search_rounded,
      );
    default:
      return const ExpertVisual(
        label: 'Review',
        foreground: ExpertReviewPalette.slate,
        background: ExpertReviewPalette.surfaceMuted,
        icon: Icons.info_outline_rounded,
      );
  }
}

Widget _comparisonRoleBadge({required String label, required Color accent}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: accent.withValues(alpha: 0.14)),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: GoogleFonts.poppins(
        color: accent,
        fontSize: 10.6,
        fontWeight: FontWeight.w800,
        height: 1.1,
        letterSpacing: 0,
      ),
    ),
  );
}

Widget _comparisonEvidenceImage({required String url, required IconData icon}) {
  return Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.54),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.72),
      ),
      boxShadow: [
        BoxShadow(
          color: SupervisorPalette.shadow.withValues(alpha: 0.06),
          blurRadius: 14,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: _networkEvidenceImage(url: url, icon: icon, topPadding: 0),
  );
}

Widget _comparisonDecisionCta({required VoidCallback onPressed}) {
  return SizedBox(
    width: double.infinity,
    child: Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: ExpertReviewPalette.surface.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white.withValues(alpha: 0.84)),
        boxShadow: [
          BoxShadow(
            color: SupervisorPalette.shadow.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: SupervisorPrimaryButton(
        label: 'Continue to Decision',
        icon: Icons.fact_check_rounded,
        onPressed: onPressed,
      ),
    ),
  );
}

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
  final edgeCandidates = _i(record['broken_edge_candidate_count']);
  final topConfidence = _d(record['top_confidence_percent']);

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
              edgeCandidates > 0 ||
              topConfidence != null) ...[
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
                if (edgeCandidates > 0)
                  _dashboardLeadMetric(
                    label: 'Edge candidates',
                    value: '$edgeCandidates',
                  ),
                if (topConfidence != null)
                  _dashboardLeadMetric(
                    label: 'Top confidence',
                    value: _formatPercent(topConfidence),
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

Widget _recordCard(Map<String, dynamic> r, String cta, VoidCallback onTap) {
  final chips = _reviewQueueStatusChips(r);
  final metrics = _reviewQueueMetricPills(r);

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ReviewQueueHeader(record: r),
        const SizedBox(height: 12),
        _reviewQueueFragmentImage(r),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 7, runSpacing: 7, children: chips),
        ],
        const SizedBox(height: 12),
        _reviewQueueInfoRows(r),
        if (metrics.isNotEmpty) ...[
          const SizedBox(height: 12),
          _reviewQueueMetricGrid(metrics),
        ],
        const SizedBox(height: 14),
        _ReviewQueueActionButton(label: cta, onPressed: onTap),
      ],
    ),
  );
}

List<Widget> _reviewQueueStatusChips(Map<String, dynamic> record) => [
  if (_hasMeaningfulText(record['queue_state']))
    ExpertStatusChip(status: _s(record['queue_state']), compact: true),
];

List<Widget> _reviewQueueMetricPills(Map<String, dynamic> record) => [
  if (_i(record['ai_suggestion_count']) > 0)
    _ReviewQueueMetricPill(
      label: 'AI suggestions',
      value: '${_i(record['ai_suggestion_count'])}',
      icon: Icons.auto_awesome_rounded,
      accent: SupervisorPalette.primary,
    ),
  if (_i(record['expert_candidate_count']) > 0)
    _ReviewQueueMetricPill(
      label: 'Expert leads',
      value: '${_i(record['expert_candidate_count'])}',
      icon: Icons.person_search_rounded,
      accent: ExpertReviewPalette.sage,
    ),
  if (_i(record['broken_edge_candidate_count']) > 0)
    _ReviewQueueMetricPill(
      label: 'Edge candidates',
      value: '${_i(record['broken_edge_candidate_count'])}',
      icon: Icons.extension_rounded,
      accent: ExpertReviewPalette.slate,
    ),
  if (_d(record['top_merge_percent']) != null)
    _ReviewQueueMetricPill(
      label: 'Top merge',
      value: _formatPercent(record['top_merge_percent']),
      icon: Icons.call_merge_rounded,
      accent: ExpertReviewPalette.sage,
    ),
  if (_d(record['top_confidence_percent']) != null)
    _ReviewQueueMetricPill(
      label: 'Top confidence',
      value: _formatPercent(record['top_confidence_percent']),
      icon: Icons.verified_outlined,
      accent: SupervisorPalette.warning,
    ),
];

Widget _reviewQueueMetricGrid(List<Widget> metrics) {
  return LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 7.0;
      final width = constraints.maxWidth;
      final int columnCount;
      if (width >= 252 && metrics.length <= 3) {
        columnCount = metrics.length;
      } else if (width >= 196) {
        columnCount = 2;
      } else {
        columnCount = 1;
      }
      final itemWidth = (width - (spacing * (columnCount - 1))) / columnCount;

      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final metric in metrics)
            SizedBox(width: itemWidth, child: metric),
        ],
      );
    },
  );
}

class _ReviewQueueHeader extends StatelessWidget {
  const _ReviewQueueHeader({required this.record});

  final Map<String, dynamic> record;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _fragmentCode(record),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.inkMuted.withValues(alpha: 0.82),
            fontSize: 10.4,
            fontWeight: FontWeight.w600,
            height: 1.2,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          _fragmentTitle(record),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 16.6,
            fontWeight: FontWeight.w700,
            height: 1.24,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}

Widget _reviewQueueFragmentImage(Map<String, dynamic> fragment) {
  final url = _fragmentImageUrl(fragment);

  return DecoratedBox(
    decoration: BoxDecoration(
      color: ExpertReviewPalette.surface.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: 0.92)),
      boxShadow: [
        BoxShadow(
          color: SupervisorPalette.shadow.withValues(alpha: 0.08),
          blurRadius: 14,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: url.isEmpty
              ? const _ReviewQueueImagePlaceholder()
              : Image.network(
                  url,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) {
                      return child;
                    }
                    return Container(
                      color: ExpertReviewPalette.surfaceMuted,
                      alignment: Alignment.center,
                      child: const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) =>
                      const _ReviewQueueImagePlaceholder(),
                ),
        ),
      ),
    ),
  );
}

class _ReviewQueueImagePlaceholder extends StatelessWidget {
  const _ReviewQueueImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: ExpertReviewPalette.surfaceMuted,
      alignment: Alignment.center,
      child: const Icon(
        Icons.photo_outlined,
        color: SupervisorPalette.textMuted,
        size: 28,
      ),
    );
  }
}

Widget _reviewQueueInfoRows(Map<String, dynamic> record) => Column(
  children: [
    _ReviewQueueInfoRow(
      icon: Icons.place_outlined,
      label: 'Location',
      value: _fragmentLocation(record),
      fallback: 'Context pending assignment',
    ),
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Divider(
        height: 1,
        thickness: 1,
        color: ExpertReviewPalette.line.withValues(alpha: 0.7),
      ),
    ),
    _ReviewQueueInfoRow(
      icon: Icons.rule_folder_outlined,
      label: 'Current status',
      value: _displayText(
        record['status_line'],
        fallback: 'Review state will appear after the next backend sync.',
      ),
      maxLines: 2,
    ),
  ],
);

class _ReviewQueueInfoRow extends StatelessWidget {
  const _ReviewQueueInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.fallback = 'Not available',
    this.maxLines = 2,
  });

  final IconData icon;
  final String label;
  final String value;
  final String fallback;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 30,
          width: 30,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.54),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: ExpertReviewPalette.line.withValues(alpha: 0.72),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 15, color: ExpertReviewPalette.inkMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 10.4,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _displayText(value, fallback: fallback),
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  height: 1.34,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReviewQueueMetricPill extends StatelessWidget {
  const _ReviewQueueMetricPill({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.46),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ExpertReviewPalette.line.withValues(alpha: 0.78),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 13, color: accent),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: ExpertReviewPalette.inkMuted,
                    fontSize: 8.6,
                    fontWeight: FontWeight.w600,
                    height: 1.08,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: ExpertReviewPalette.ink,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w700,
                    height: 1.08,
                    letterSpacing: 0,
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

class _ReviewQueueActionButton extends StatelessWidget {
  const _ReviewQueueActionButton({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          height: 50,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFD88359),
                SupervisorPalette.primary,
                SupervisorPalette.primaryDark,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: SupervisorPalette.primary.withValues(alpha: 0.14),
                blurRadius: 16,
                offset: const Offset(0, 9),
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
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.fact_check_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  height: 30,
                  width: 30,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 17,
                    color: Colors.white,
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

Widget _candidateCard(Map<String, dynamic> c, VoidCallback? onTap) {
  final fragment = _m(c['fragment']);
  final previewUrl = _normalizedText(c['reconstruction_preview_url']);
  final fragmentImageUrl = _fragmentImageUrl(fragment);
  final imageUrl = previewUrl.isNotEmpty ? previewUrl : fragmentImageUrl;
  final imageIcon = previewUrl.isNotEmpty
      ? Icons.auto_awesome_mosaic_outlined
      : Icons.photo_outlined;
  final rationale = _firstMeaningful([
    c['rationale'],
    _m(fragment)['description'],
    _m(fragment)['field_note'],
  ], fallback: 'No comparison rationale has been provided yet.');

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _candidateCardHeader(fragment),
        if (imageUrl.isNotEmpty) ...[
          const SizedBox(height: 12),
          _candidateHeroImage(url: imageUrl, icon: imageIcon),
        ],
        const SizedBox(height: 14),
        _candidateMetricGrid([
          _candidateMetricChip(
            'Confidence',
            _formatPercent(c['confidence_percent']),
          ),
          if (_d(c['merge_score_percent']) != null)
            _candidateMetricChip(
              'Merge',
              _formatPercent(c['merge_score_percent']),
            ),
          if (_d(c['reconstruction_score_percent']) != null)
            _candidateMetricChip(
              'Reconstruction',
              _formatPercent(c['reconstruction_score_percent']),
            ),
          _candidateMetricChip(
            'Source',
            _displayText(c['source_label'], fallback: 'Archive result'),
          ),
          if (_hasMeaningfulText(c['pipeline_status_label']))
            _candidateMetricChip(
              'Pipeline',
              _displayText(c['pipeline_status_label']),
            ),
          if (_hasMeaningfulText(c['suggestion_status_label']))
            _candidateMetricChip(
              'Suggestion',
              _displayText(c['suggestion_status_label']),
            ),
        ]),
        const SizedBox(height: 12),
        _candidateInfoBlock(
          icon: Icons.place_outlined,
          label: 'Location',
          value: _fragmentLocation(fragment),
          fallback: 'Context pending assignment',
          maxLines: 2,
        ),
        const SizedBox(height: 8),
        _candidateInfoBlock(
          icon: Icons.psychology_alt_outlined,
          label: 'Why this candidate fits',
          value: rationale,
          maxLines: 4,
        ),
        if (onTap != null) ...[
          const SizedBox(height: 12),
          _candidateComparisonButton(onPressed: onTap),
        ],
      ],
    ),
  );
}

Widget _manualCandidateCard(Map<String, dynamic> c, VoidCallback? onTap) {
  final fragment = _m(c['fragment']);
  final imageUrl = _fragmentImageUrl(fragment);
  final materialSummary = _fragmentMaterialSummary(fragment);
  final findSpot = _fragmentFindSpotLabel(fragment);
  final status = _fragmentStatusLabel(fragment);

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseSectionHeader(
          icon: Icons.inventory_2_outlined,
          title: 'Archive fragment',
          subtitle: _fragmentCode(fragment),
          accent: ExpertReviewPalette.sage,
          trailing: status.isEmpty
              ? null
              : _comparisonRoleBadge(
                  label: status,
                  accent: ExpertReviewPalette.slate,
                ),
        ),
        const SizedBox(height: 12),
        Text(
          _fragmentTitle(fragment),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 16.2,
            fontWeight: FontWeight.w800,
            height: 1.22,
            letterSpacing: 0,
          ),
        ),
        if (imageUrl.isNotEmpty) ...[
          const SizedBox(height: 12),
          _candidateHeroImage(url: imageUrl, icon: Icons.photo_outlined),
        ],
        const SizedBox(height: 14),
        _caseInfoGrid([
          _caseInfoRow(
            icon: Icons.account_balance_outlined,
            label: 'Site',
            value: _fragmentSiteLabel(fragment),
            fallback: 'Site pending',
          ),
          _caseInfoRow(
            icon: Icons.grid_view_rounded,
            label: 'Unit',
            value: _fragmentUnitLabel(fragment),
            fallback: 'Unit pending',
          ),
          _caseInfoRow(
            icon: Icons.layers_outlined,
            label: 'Context / locus',
            value: _fragmentContextLabel(fragment),
            fallback: 'Context pending',
          ),
          if (findSpot.isNotEmpty)
            _caseInfoRow(
              icon: Icons.place_outlined,
              label: 'Find spot',
              value: findSpot,
              maxLines: 2,
            ),
          if (materialSummary.isNotEmpty)
            _caseInfoRow(
              icon: Icons.category_outlined,
              label: 'Material profile',
              value: materialSummary,
              maxLines: 2,
            ),
        ]),
        if (onTap != null) ...[
          const SizedBox(height: 14),
          _candidateComparisonButton(
            label: 'Compare Fragment',
            onPressed: onTap,
          ),
        ],
      ],
    ),
  );
}

Widget _matchExplorerSelectedFragmentCard({
  required Map<String, dynamic> fragment,
  required String note,
}) {
  final imageUrl = _fragmentImageUrl(fragment);

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseSectionHeader(
          icon: Icons.travel_explore_rounded,
          title: 'Selected fragment',
          subtitle: _fragmentCode(fragment),
          accent: SupervisorPalette.primary,
        ),
        const SizedBox(height: 12),
        Text(
          _fragmentTitle(fragment),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 17.2,
            fontWeight: FontWeight.w800,
            height: 1.22,
            letterSpacing: 0,
          ),
        ),
        if (imageUrl.isNotEmpty) ...[
          const SizedBox(height: 14),
          _networkEvidenceImage(
            url: imageUrl,
            icon: Icons.photo_outlined,
            topPadding: 0,
          ),
        ],
        const SizedBox(height: 14),
        _caseInfoGrid([
          _caseInfoRow(
            icon: Icons.place_outlined,
            label: 'Location',
            value: _fragmentLocation(fragment),
            fallback: 'Context pending assignment',
            maxLines: 2,
          ),
          _caseInfoRow(
            icon: Icons.route_outlined,
            label: 'Review focus',
            value: note,
            maxLines: 3,
          ),
        ]),
      ],
    ),
  );
}

Widget _matchExplorerControlsCard({
  required bool compact,
  required String mode,
  required TextEditingController searchController,
  required TextEditingController contextController,
  required Map<String, dynamic> availableFilters,
  required int? selectedUnitId,
  required String selectedMaterial,
  required ValueChanged<String> onModeChanged,
  required ValueChanged<int?> onUnitChanged,
  required ValueChanged<String?> onMaterialChanged,
  required void Function({required bool isStart}) onPickDate,
  required VoidCallback onSearch,
  required VoidCallback onClearFilters,
  required DateTime? dateFrom,
  required DateTime? dateTo,
}) {
  final manual = mode == 'manual';
  final accent = manual ? ExpertReviewPalette.sage : SupervisorPalette.primary;
  final unitOptions = _matchExplorerUnitOptions(
    availableFilters,
    selectedUnitId,
  );
  final materialOptions = _matchExplorerMaterialOptions(
    availableFilters,
    selectedMaterial,
  );

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseSectionHeader(
          icon: Icons.tune_rounded,
          title: 'Explorer Controls',
          subtitle: manual ? 'Manual archive search' : 'AI-ranked shortlist',
          accent: accent,
        ),
        const SizedBox(height: 14),
        _matchExplorerModeToggle(mode: mode, onModeChanged: onModeChanged),
        const SizedBox(height: 12),
        _matchExplorerModeNote(mode),
        if (manual) ...[
          const SizedBox(height: 12),
          _matchExplorerSearchField(
            controller: searchController,
            onSearch: onSearch,
          ),
          const SizedBox(height: 10),
          _responsivePair(
            compact: compact,
            first: _matchExplorerDropdown(
              label: 'Unit',
              value: selectedUnitId?.toString() ?? '',
              options: unitOptions,
              onChanged: (value) => onUnitChanged(
                value == null || value.isEmpty ? null : int.tryParse(value),
              ),
            ),
            second: _matchExplorerDropdown(
              label: 'Material',
              value: selectedMaterial,
              options: materialOptions,
              onChanged: onMaterialChanged,
            ),
          ),
          const SizedBox(height: 10),
          _responsivePair(
            compact: compact,
            first: _matchExplorerContextField(
              controller: contextController,
              onSearch: onSearch,
            ),
            second: _dateFilterButton(
              label: 'From',
              value: dateFrom,
              icon: Icons.event_available_outlined,
              onTap: () => onPickDate(isStart: true),
            ),
          ),
          const SizedBox(height: 10),
          _responsivePair(
            compact: compact,
            first: _dateFilterButton(
              label: 'To',
              value: dateTo,
              icon: Icons.event_outlined,
              onTap: () => onPickDate(isStart: false),
            ),
            second: _FilterSecondaryActionButton(
              label: 'Clear Manual Filters',
              icon: Icons.restart_alt_rounded,
              onPressed: onClearFilters,
            ),
          ),
          const SizedBox(height: 10),
          _FilterPrimaryActionButton(
            label: 'Apply Manual Filters',
            icon: Icons.filter_alt_outlined,
            onPressed: onSearch,
          ),
        ],
      ],
    ),
  );
}

Widget _matchExplorerModeToggle({
  required String mode,
  required ValueChanged<String> onModeChanged,
}) {
  return Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.50),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.8),
      ),
    ),
    child: Row(
      children: [
        _matchExplorerModeOption(
          label: 'AI Suggestions',
          icon: Icons.auto_awesome_rounded,
          selected: mode != 'manual',
          onTap: () => onModeChanged('ai'),
        ),
        const SizedBox(width: 4),
        _matchExplorerModeOption(
          label: 'Manual Search',
          icon: Icons.manage_search_rounded,
          selected: mode == 'manual',
          onTap: () => onModeChanged('manual'),
        ),
      ],
    ),
  );
}

Widget _matchExplorerModeOption({
  required String label,
  required IconData icon,
  required bool selected,
  required VoidCallback onTap,
}) {
  final foreground = selected ? Colors.white : ExpertReviewPalette.inkMuted;

  return Expanded(
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: selected ? null : onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: selected
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFD88359),
                      SupervisorPalette.primary,
                      SupervisorPalette.primaryDark,
                    ],
                  )
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: GoogleFonts.poppins(
                      color: foreground,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      letterSpacing: 0,
                    ),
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

Widget _matchExplorerModeNote(String mode) {
  final manual = mode == 'manual';
  final accent = manual ? ExpertReviewPalette.sage : SupervisorPalette.primary;

  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: accent.withValues(alpha: 0.12)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          manual ? Icons.search_rounded : Icons.auto_awesome_rounded,
          size: 16,
          color: accent,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            _matchExplorerHelperText(mode),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.inkMuted,
              fontSize: 11.8,
              fontWeight: FontWeight.w600,
              height: 1.42,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _matchExplorerSearchField({
  required TextEditingController controller,
  required VoidCallback onSearch,
}) {
  return TextField(
    controller: controller,
    maxLines: 1,
    onSubmitted: (_) => onSearch(),
    textInputAction: TextInputAction.search,
    style: GoogleFonts.poppins(
      color: ExpertReviewPalette.ink,
      fontSize: 12.6,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    ),
    decoration: InputDecoration(
      hintText: 'Code, title, context, unit, material, color, or part',
      hintStyle: GoogleFonts.poppins(
        color: ExpertReviewPalette.inkMuted.withValues(alpha: 0.72),
        fontSize: 12.2,
        fontWeight: FontWeight.w500,
      ),
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: IconButton(
        onPressed: onSearch,
        icon: const Icon(Icons.arrow_forward_rounded),
        color: SupervisorPalette.primary,
      ),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.56),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: ExpertReviewPalette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: ExpertReviewPalette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(
          color: SupervisorPalette.primary.withValues(alpha: 0.72),
          width: 1.4,
        ),
      ),
    ),
  );
}

Map<String, String> _matchExplorerUnitOptions(
  Map<String, dynamic> availableFilters,
  int? selectedUnitId,
) {
  final options = <String, String>{'': 'All units'};
  for (final item in _l(availableFilters['units'])) {
    final unit = _m(item);
    final id = _i(unit['id']);
    if (id <= 0) {
      continue;
    }
    final label = _s(unit['unit_code']).trim();
    options['$id'] = label.isEmpty ? 'Unit $id' : label;
  }
  if (selectedUnitId != null && !options.containsKey('$selectedUnitId')) {
    options['$selectedUnitId'] = 'Selected unit';
  }
  return options;
}

Map<String, String> _matchExplorerMaterialOptions(
  Map<String, dynamic> availableFilters,
  String selectedMaterial,
) {
  final options = <String, String>{'': 'All materials'};
  for (final item in _l(availableFilters['materials'])) {
    final material = _s(item).trim();
    if (material.isNotEmpty) {
      options[material] = material;
    }
  }
  if (selectedMaterial.trim().isNotEmpty &&
      !options.containsKey(selectedMaterial)) {
    options[selectedMaterial] = selectedMaterial;
  }
  return options;
}

Widget _matchExplorerDropdown({
  required String label,
  required String value,
  required Map<String, String> options,
  required ValueChanged<String?> onChanged,
}) {
  final entries = options.entries.toList(growable: false);
  final selectedValue = options.containsKey(value) ? value : '';
  return DropdownButtonFormField<String>(
    initialValue: selectedValue,
    isExpanded: true,
    menuMaxHeight: 320,
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.56),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: ExpertReviewPalette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: ExpertReviewPalette.line),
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

Widget _matchExplorerContextField({
  required TextEditingController controller,
  required VoidCallback onSearch,
}) {
  return TextField(
    controller: controller,
    maxLines: 1,
    onSubmitted: (_) => onSearch(),
    textInputAction: TextInputAction.search,
    style: GoogleFonts.poppins(
      color: ExpertReviewPalette.ink,
      fontSize: 12.6,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    ),
    decoration: InputDecoration(
      hintText: 'Context code',
      prefixIcon: const Icon(Icons.place_outlined),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.56),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: ExpertReviewPalette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: ExpertReviewPalette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(
          color: SupervisorPalette.primary.withValues(alpha: 0.72),
          width: 1.4,
        ),
      ),
    ),
  );
}

Widget _dateFilterButton({
  required String label,
  required DateTime? value,
  required IconData icon,
  required VoidCallback onTap,
}) {
  final dateLabel = value == null
      ? 'Any date'
      : DateFormat('dd MMM yyyy').format(value.toLocal());
  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.56),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: ExpertReviewPalette.line),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 18, color: SupervisorPalette.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: ExpertReviewPalette.inkMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: ExpertReviewPalette.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _matchExplorerCandidatesHeader({
  required String mode,
  required String search,
  required int count,
}) {
  final manual = mode == 'manual';
  final accent = manual ? ExpertReviewPalette.sage : SupervisorPalette.primary;

  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.42),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.86),
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _caseIconBadge(
          manual ? Icons.manage_search_rounded : Icons.auto_awesome_rounded,
          accent,
          size: 34,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                manual ? 'Site fragments' : 'Candidates',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 15.2,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _matchExplorerCandidateSummary(
                  mode: mode,
                  search: search,
                  count: count,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Container(
          constraints: const BoxConstraints(minWidth: 52),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.14)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$count',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: accent,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                manual
                    ? (count == 1 ? 'fragment' : 'fragments')
                    : (count == 1 ? 'match' : 'matches'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 9.6,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

String _matchExplorerCandidateSummary({
  required String mode,
  required String search,
  required int count,
}) {
  if (mode == 'manual') {
    final query = search.trim();
    if (query.isEmpty) {
      return count == 0
          ? 'No other fragments in this site'
          : 'Browsing same-site fragments across all units';
    }
    return 'Same-site fragment results for "$query"';
  }

  return count == 0
      ? 'AI-ranked shortlist'
      : 'AI-ranked shortlist for this fragment';
}

Widget _candidateCardHeader(Map<String, dynamic> fragment) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _caseIconBadge(
        Icons.extension_rounded,
        ExpertReviewPalette.sage,
        size: 38,
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _fragmentCode(fragment),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.inkMuted,
                fontSize: 11.2,
                fontWeight: FontWeight.w700,
                height: 1.15,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _fragmentTitle(fragment),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.ink,
                fontSize: 15.8,
                fontWeight: FontWeight.w800,
                height: 1.22,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

Widget _candidateHeroImage({required String url, required IconData icon}) {
  return Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.50),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.7),
      ),
    ),
    child: _networkEvidenceImage(url: url, icon: icon, topPadding: 0),
  );
}

Widget _candidateMetricGrid(List<Widget> chips) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 240 ? 2 : 1;
      final itemWidth = columns == 2
          ? (constraints.maxWidth - 8) / 2
          : constraints.maxWidth;

      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final chip in chips) SizedBox(width: itemWidth, child: chip),
        ],
      );
    },
  );
}

Widget _candidateMetricChip(
  String label,
  String value, {
  IconData? icon,
  Color? accent,
}) {
  final effectiveAccent = accent ?? _metaPillAccent(label);
  final effectiveIcon = icon ?? _metaPillIcon(label);

  return Container(
    constraints: const BoxConstraints(minHeight: 48),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.58),
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: effectiveAccent.withValues(alpha: 0.13)),
    ),
    child: Row(
      children: [
        Container(
          height: 26,
          width: 26,
          decoration: BoxDecoration(
            color: effectiveAccent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(effectiveIcon, size: 14, color: effectiveAccent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 9.8,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 11.4,
                  fontWeight: FontWeight.w800,
                  height: 1.12,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _candidateInfoBlock({
  required IconData icon,
  required String label,
  required String value,
  String fallback = 'Not available',
  int maxLines = 3,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.44),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.74),
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 28,
          width: 28,
          decoration: BoxDecoration(
            color: SupervisorPalette.primary.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 15, color: SupervisorPalette.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  height: 1.18,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _displayText(value, fallback: fallback),
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _candidateComparisonButton({
  required VoidCallback onPressed,
  String label = 'Open Comparison',
}) {
  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        height: 50,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFD88359),
              SupervisorPalette.primary,
              SupervisorPalette.primaryDark,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: SupervisorPalette.primary.withValues(alpha: 0.15),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Container(
                height: 30,
                width: 30,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.compare_arrows_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                height: 30,
                width: 30,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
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
  );
}

Widget _caseOverviewCard({
  required Map<String, dynamic> fragment,
  required dynamic status,
  required String note,
}) {
  final statusText = _normalizedText(status);
  final imageUrl = _fragmentImageUrl(fragment);

  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(18),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 390;
        final badges = <Widget>[
          if (statusText.isNotEmpty)
            _caseVisualBadge(expertStatusVisual(statusText), compact: compact),
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _caseIconBadge(
                  Icons.inventory_2_outlined,
                  SupervisorPalette.primary,
                  size: compact ? 38 : 42,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _fragmentCode(fragment),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          color: ExpertReviewPalette.inkMuted,
                          fontSize: compact ? 11.4 : 12,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _fragmentTitle(fragment),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          color: ExpertReviewPalette.ink,
                          fontSize: compact ? 17 : 18.4,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (badges.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: badges),
            ],
            if (imageUrl.isNotEmpty) ...[
              const SizedBox(height: 16),
              _networkEvidenceImage(
                url: imageUrl,
                icon: Icons.photo_outlined,
                topPadding: 0,
              ),
            ],
            const SizedBox(height: 16),
            _caseInfoGrid([
              _caseInfoRow(
                icon: Icons.place_outlined,
                label: 'Location',
                value: _fragmentLocation(fragment),
                fallback: 'Context pending assignment',
                maxLines: 2,
              ),
              _caseInfoRow(
                icon: Icons.rule_folder_outlined,
                label: 'Workflow note',
                value: _displayText(
                  note,
                  fallback: 'No workflow note is available yet.',
                ),
                maxLines: compact ? 3 : 4,
              ),
            ]),
          ],
        );
      },
    ),
  );
}

Widget _caseReviewSectionCard({
  required IconData icon,
  required String title,
  required Widget child,
  String? subtitle,
  Color accent = SupervisorPalette.primary,
  Widget? trailing,
}) {
  return SupervisorSurfaceCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseSectionHeader(
          icon: icon,
          title: title,
          subtitle: subtitle,
          accent: accent,
          trailing: trailing,
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

Widget _caseSectionHeader({
  required IconData icon,
  required String title,
  String? subtitle,
  Color accent = SupervisorPalette.primary,
  Widget? trailing,
}) {
  final subtitleText = _normalizedText(subtitle);

  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _caseIconBadge(icon, accent),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.ink,
                fontSize: 15.2,
                fontWeight: FontWeight.w800,
                height: 1.2,
                letterSpacing: 0,
              ),
            ),
            if (subtitleText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitleText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 11.4,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                  letterSpacing: 0,
                ),
              ),
            ],
          ],
        ),
      ),
      if (trailing != null) ...[
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 118),
          child: trailing,
        ),
      ],
    ],
  );
}

Widget _caseIconBadge(IconData icon, Color accent, {double size = 40}) {
  return Container(
    height: size,
    width: size,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: accent.withValues(alpha: 0.12)),
    ),
    alignment: Alignment.center,
    child: Icon(icon, size: size * 0.48, color: accent),
  );
}

Widget _caseVisualBadge(ExpertVisual visual, {bool compact = false}) {
  return Container(
    constraints: BoxConstraints(minHeight: compact ? 30 : 34),
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 10 : 12,
      vertical: compact ? 6 : 7,
    ),
    decoration: BoxDecoration(
      color: visual.background.withValues(alpha: 0.86),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: visual.foreground.withValues(alpha: 0.18)),
      boxShadow: [
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.48),
          blurRadius: 10,
          offset: const Offset(-2, -2),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: compact ? 18 : 20,
          width: compact ? 18 : 20,
          decoration: BoxDecoration(
            color: visual.foreground.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(
            visual.icon,
            size: compact ? 11 : 12,
            color: visual.foreground,
          ),
        ),
        SizedBox(width: compact ? 5 : 6),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compact ? 124 : 154),
          child: Text(
            visual.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: visual.foreground,
              fontSize: compact ? 10.6 : 11.5,
              fontWeight: FontWeight.w700,
              height: 1.15,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _caseInfoGrid(List<Widget> children) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 430 && children.length > 1;
      final itemWidth = columns
          ? (constraints.maxWidth - 12) / 2
          : constraints.maxWidth;

      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children)
            SizedBox(width: itemWidth, child: child),
        ],
      );
    },
  );
}

Widget _caseInfoRow({
  required IconData icon,
  required String label,
  required String value,
  String fallback = 'Not available',
  int maxLines = 3,
}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        height: 30,
        width: 30,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.48),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: ExpertReviewPalette.line),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 15, color: SupervisorPalette.primary),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.inkMuted,
                fontSize: 10.8,
                fontWeight: FontWeight.w700,
                height: 1.15,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _displayText(value, fallback: fallback),
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.ink,
                fontSize: 12.3,
                fontWeight: FontWeight.w500,
                height: 1.42,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

Widget _caseReadableBlock({
  required String value,
  String? label,
  int maxLines = 6,
  Color accent = SupervisorPalette.primary,
}) {
  final labelText = _normalizedText(label);

  return Container(
    padding: const EdgeInsets.only(left: 12),
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(color: accent.withValues(alpha: 0.38), width: 3),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (labelText.isNotEmpty) ...[
          Text(
            labelText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.ink,
              fontSize: 11.2,
              fontWeight: FontWeight.w700,
              height: 1.2,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 5),
        ],
        Text(
          value,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.inkMuted,
            fontSize: 12.6,
            fontWeight: FontWeight.w500,
            height: 1.55,
            letterSpacing: 0,
          ),
        ),
      ],
    ),
  );
}

Widget _caseCountBadge(String value) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.54),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: ExpertReviewPalette.line),
    ),
    child: Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: GoogleFonts.poppins(
        color: ExpertReviewPalette.ink,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        height: 1.1,
        letterSpacing: 0,
      ),
    ),
  );
}

Widget _caseEmptyState({
  required IconData icon,
  required String title,
  required String message,
  Color accent = ExpertReviewPalette.sage,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: ExpertReviewPalette.line.withValues(alpha: 0.78),
        ),
        bottom: BorderSide(
          color: ExpertReviewPalette.line.withValues(alpha: 0.78),
        ),
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseIconBadge(icon, accent, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.inkMuted,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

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
  final suggestionCount = _i(summary['ai_suggestion_count']);

  return _caseReviewSectionCard(
    icon: Icons.summarize_outlined,
    title: 'Object Summary',
    subtitle: suggestionCount == 0
        ? 'No AI suggestions attached yet'
        : '$suggestionCount AI ${suggestionCount == 1 ? 'suggestion' : 'suggestions'} attached',
    accent: ExpertReviewPalette.sage,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseReadableBlock(
          value: objectSummary,
          maxLines: 7,
          accent: ExpertReviewPalette.sage,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metaPill(
              'AI suggestions',
              '$suggestionCount',
              icon: Icons.auto_awesome_rounded,
              accent: SupervisorPalette.primary,
            ),
            if (_d(summary['top_merge_percent']) != null)
              _metaPill(
                'Top merge',
                _formatPercent(summary['top_merge_percent']),
                icon: Icons.call_merge_rounded,
                accent: ExpertReviewPalette.brick,
              ),
            if (_d(summary['top_confidence_percent']) != null)
              _metaPill(
                'Top confidence',
                _formatPercent(summary['top_confidence_percent']),
                icon: Icons.verified_outlined,
                accent: SupervisorPalette.warning,
              ),
          ],
        ),
        if (conditionNote.isNotEmpty) ...[
          const SizedBox(height: 14),
          _caseReadableBlock(
            label: 'Condition note',
            value: conditionNote,
            maxLines: 4,
            accent: SupervisorPalette.warning,
          ),
        ],
      ],
    ),
  );
}

Widget _decisionAwareCaseSummaryCard({
  required Map<String, dynamic> data,
  required Map<String, dynamic> fragment,
  required Map<String, dynamic> summary,
  required Map<String, dynamic> overview,
}) {
  final status = _caseDecisionStatus(data, summary);
  final result = _caseReviewResult(data, summary);
  final candidate = _caseDecisionCandidate(data, summary, status);
  final decisionLabel = _caseDecisionStatusLabel(data, summary, status);
  final accent = _caseDecisionAccent(status);
  final note = _caseDecisionNote(data, summary, result);
  final explanation = _caseDecisionExplanation(
    data: data,
    result: result,
    candidate: candidate,
    overview: overview,
    status: status,
  );
  final decisionDate = _dt(
    _firstMeaningfulRaw([
      data['decision_date'],
      summary['decision_date'],
      result['decision_date'],
      _m(result['decision'])['reviewed_at'],
    ]),
  );
  final decidedBy = _caseDecidedByName(data, summary, result);
  final action = _caseExpertAction(data, summary, result, status);
  final history = _l(data['decision_history']).map(_m).toList();

  return _caseReviewSectionCard(
    icon: _caseDecisionIcon(status),
    title: decisionLabel,
    subtitle: _caseDecisionSubtitle(
      decidedBy: decidedBy,
      decisionDate: decisionDate,
    ),
    accent: accent,
    trailing: _decisionSummaryBadge(status),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _caseDecisionBanner(
          status: status,
          message: _caseDecisionMessage(data, result, status),
        ),
        const SizedBox(height: 14),
        if (status == 'accepted')
          _decisionMatchedPair(
            fragment: fragment,
            candidate: candidate,
            accent: accent,
          )
        else if (candidate.isNotEmpty)
          _decisionCandidateSnapshot(
            status: status,
            candidate: candidate,
            accent: accent,
          )
        else
          _caseEmptyState(
            icon: Icons.extension_off_rounded,
            title: 'Candidate details unavailable',
            message:
                'The decision is recorded, but the candidate fragment data is not attached to this response.',
            accent: accent,
          ),
        const SizedBox(height: 14),
        _caseReadableBlock(
          label: _caseDecisionExplanationLabel(status),
          value: explanation,
          maxLines: 8,
          accent: accent,
        ),
        if (_decisionScorePills(candidate).isNotEmpty) ...[
          const SizedBox(height: 14),
          _decisionScorePanel(
            title: status == 'rejected'
                ? 'Historical AI scores'
                : 'Decision scores',
            candidate: candidate,
            accent: accent,
          ),
        ],
        const SizedBox(height: 14),
        _caseInfoGrid([
          _caseInfoRow(
            icon: Icons.fact_check_outlined,
            label: 'Expert action',
            value: action,
          ),
          _caseInfoRow(
            icon: Icons.event_available_outlined,
            label: 'Decision date',
            value: decisionDate == null ? '' : _fmt(decisionDate),
            fallback: 'Decision date unavailable',
          ),
          _caseInfoRow(
            icon: Icons.person_outline_rounded,
            label: 'Decided by',
            value: decidedBy,
            fallback: 'Expert unavailable',
          ),
          _caseInfoRow(
            icon: Icons.notes_outlined,
            label: 'Expert note',
            value: note,
            fallback: 'No expert note was recorded.',
            maxLines: 4,
          ),
        ]),
        if (history.isNotEmpty) ...[
          const SizedBox(height: 14),
          _decisionHistoryList(history.take(4).toList()),
        ],
      ],
    ),
  );
}

Widget _caseDecisionBanner({required String status, required String message}) {
  final accent = _caseDecisionAccent(status);
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: accent.withValues(alpha: 0.14)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(_caseDecisionIcon(status), size: 17, color: accent),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _displayText(message, fallback: _fallbackDecisionMessage(status)),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: ExpertReviewPalette.ink,
              fontSize: 12.2,
              fontWeight: FontWeight.w600,
              height: 1.42,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _decisionMatchedPair({
  required Map<String, dynamic> fragment,
  required Map<String, dynamic> candidate,
  required Color accent,
}) {
  final candidateFragment = _m(candidate['fragment']);
  return LayoutBuilder(
    builder: (context, constraints) {
      final stacked = constraints.maxWidth < 470;
      final sourceCard = _decisionFragmentMiniCard(
        label: 'Review fragment',
        fragment: fragment,
        accent: SupervisorPalette.primary,
      );
      final candidateCard = _decisionFragmentMiniCard(
        label: 'Accepted candidate',
        fragment: candidateFragment,
        accent: accent,
      );

      if (stacked) {
        return Column(
          children: [
            sourceCard,
            const SizedBox(height: 10),
            _decisionPairConnector(accent, vertical: true),
            const SizedBox(height: 10),
            candidateCard,
          ],
        );
      }

      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: sourceCard),
          const SizedBox(width: 10),
          _decisionPairConnector(accent),
          const SizedBox(width: 10),
          Expanded(child: candidateCard),
        ],
      );
    },
  );
}

Widget _decisionPairConnector(Color accent, {bool vertical = false}) {
  return Container(
    height: vertical ? 34 : 42,
    width: vertical ? 34 : 42,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: accent.withValues(alpha: 0.14)),
    ),
    alignment: Alignment.center,
    child: Icon(
      vertical ? Icons.keyboard_arrow_down_rounded : Icons.link_rounded,
      size: 18,
      color: accent,
    ),
  );
}

Widget _decisionCandidateSnapshot({
  required String status,
  required Map<String, dynamic> candidate,
  required Color accent,
}) {
  final fragment = _m(candidate['fragment']);
  return _decisionFragmentMiniCard(
    label: status == 'rejected'
        ? 'Rejected candidate'
        : 'Candidate under review',
    fragment: fragment,
    accent: accent,
  );
}

Widget _decisionFragmentMiniCard({
  required String label,
  required Map<String, dynamic> fragment,
  required Color accent,
}) {
  final imageUrl = _fragmentImageUrl(fragment);
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.58),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.8),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _caseIconBadge(Icons.inventory_2_outlined, accent, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: ExpertReviewPalette.inkMuted,
                      fontSize: 10.4,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _fragmentCode(fragment),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: accent,
                      fontSize: 11.4,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Text(
          _fragmentTitle(fragment),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 14.2,
            fontWeight: FontWeight.w800,
            height: 1.25,
            letterSpacing: 0,
          ),
        ),
        if (imageUrl.isNotEmpty) ...[
          const SizedBox(height: 10),
          _candidateHeroImage(url: imageUrl, icon: Icons.photo_outlined),
        ],
      ],
    ),
  );
}

Widget _decisionScorePanel({
  required String title,
  required Map<String, dynamic> candidate,
  required Color accent,
}) {
  final pills = _decisionScorePills(candidate);
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.46),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.8),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _caseIconBadge(Icons.analytics_outlined, accent, size: 30),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: ExpertReviewPalette.ink,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: pills),
      ],
    ),
  );
}

List<Widget> _decisionScorePills(Map<String, dynamic> candidate) {
  if (candidate.isEmpty) {
    return const [];
  }
  return [
    if (_d(candidate['confidence_percent']) != null)
      _metaPill(
        'Confidence',
        _formatPercent(candidate['confidence_percent']),
        icon: Icons.verified_outlined,
        accent: SupervisorPalette.warning,
      ),
    if (_d(candidate['merge_score_percent']) != null)
      _metaPill(
        'Merge',
        _formatPercent(candidate['merge_score_percent']),
        icon: Icons.call_merge_rounded,
        accent: ExpertReviewPalette.brick,
      ),
    if (_d(candidate['reconstruction_score_percent']) != null)
      _metaPill(
        'Reconstruction',
        _formatPercent(candidate['reconstruction_score_percent']),
        icon: Icons.auto_awesome_mosaic_outlined,
        accent: SupervisorPalette.primary,
      ),
  ];
}

Widget _decisionHistoryList(List<Map<String, dynamic>> history) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.40),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.76),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Decision history',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: ExpertReviewPalette.ink,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            height: 1.15,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 9),
        for (var i = 0; i < history.length; i++) ...[
          _decisionHistoryItem(history[i]),
          if (i != history.length - 1) const SizedBox(height: 8),
        ],
      ],
    ),
  );
}

Widget _decisionHistoryItem(Map<String, dynamic> item) {
  final status = _normalizeDecisionStatus(item['decision_status']);
  final accent = _caseDecisionAccent(status);
  final candidate = _m(item['candidate_fragment']);
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _caseIconBadge(_caseDecisionIcon(status), accent, size: 28),
      const SizedBox(width: 9),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_displayText(item['decision_status_label'], fallback: _caseDecisionStatusText(status))} - ${_displayText(candidate['code'], fallback: 'Candidate')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.ink,
                fontSize: 11.4,
                fontWeight: FontWeight.w800,
                height: 1.2,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _fmt(_dt(item['reviewed_at'])),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: ExpertReviewPalette.inkMuted,
                fontSize: 10.8,
                fontWeight: FontWeight.w500,
                height: 1.2,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

Widget _brokenEdgeReviewCard({
  required BuildContext context,
  required int? fragmentId,
  required Map<String, dynamic> brokenEdges,
  required bool compact,
}) {
  final summary = _m(brokenEdges['summary']);
  final candidates = _l(brokenEdges['candidates']);
  final count = _i(summary['candidate_count']);

  return _caseReviewSectionCard(
    icon: Icons.polyline_rounded,
    title: 'Broken Edge Candidates',
    subtitle: count == 0
        ? 'No extracted boundary candidates are attached yet.'
        : '$count extracted boundary ${count == 1 ? 'segment' : 'segments'} ready for label review.',
    accent: ExpertReviewPalette.sage,
    trailing: _caseCountBadge('$count'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metaPill(
              'Review state',
              _displayText(summary['state_label'], fallback: 'Awaiting review'),
              icon: Icons.fact_check_outlined,
              accent: SupervisorPalette.primary,
            ),
            _metaPill(
              'Candidates',
              '$count',
              icon: Icons.polyline_rounded,
              accent: ExpertReviewPalette.sage,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (candidates.isEmpty)
          _caseEmptyState(
            icon: Icons.timeline_outlined,
            title: 'Boundary evidence not attached',
            message:
                'Extracted edge candidates will appear here once the fragment has boundary data.',
            accent: ExpertReviewPalette.sage,
          )
        else
          for (var i = 0; i < candidates.length; i++) ...[
            _brokenEdgeCandidateTile(
              context: context,
              fragmentId: fragmentId,
              candidate: _m(candidates[i]),
              compact: compact,
            ),
            if (i != candidates.length - 1) const SizedBox(height: 12),
          ],
      ],
    ),
  );
}

Widget _brokenEdgeCandidateTile({
  required BuildContext context,
  required int? fragmentId,
  required Map<String, dynamic> candidate,
  required bool compact,
}) {
  final provider = context.watch<ExpertReviewProvider>();
  final status = _s(candidate['review_status']);
  final disabled = fragmentId == null || provider.isBrokenEdgeReviewSubmitting;
  final score = _d(candidate['score_percent']);
  final localId = _firstMeaningful([
    candidate['local_id'],
    candidate['candidate_code'],
  ], fallback: 'Candidate');

  return Container(
    padding: EdgeInsets.all(compact ? 12 : 14),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.74),
          ExpertReviewPalette.surface.withValues(alpha: 0.58),
        ],
      ),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.9),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                localId,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: SupervisorPalette.textPrimary,
                  fontSize: compact ? 13 : 13.6,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  letterSpacing: 0,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _brokenEdgeStatusPill(status),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (score != null)
              _metaPill(
                'Score',
                _formatPercent(score),
                icon: Icons.speed_rounded,
                accent: SupervisorPalette.warning,
              ),
            _metaPill(
              'Type',
              _displayText(candidate['proposal_family_label']),
              icon: Icons.category_outlined,
              accent: ExpertReviewPalette.sage,
            ),
            _metaPill(
              'Contour',
              '${_i(candidate['start_contour_index'])}-${_i(candidate['end_contour_index'])}',
              icon: Icons.gesture_rounded,
              accent: ExpertReviewPalette.slate,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _brokenEdgeActionButton(
              label: 'Approve',
              icon: Icons.check_circle_outline_rounded,
              active: status == 'APPROVED',
              disabled: disabled,
              onPressed: () => _submitBrokenEdgeReview(
                context,
                fragmentId,
                candidate,
                'APPROVED',
              ),
            ),
            _brokenEdgeActionButton(
              label: 'Reject',
              icon: Icons.cancel_outlined,
              active: status == 'REJECTED',
              disabled: disabled,
              onPressed: () => _submitBrokenEdgeReview(
                context,
                fragmentId,
                candidate,
                'REJECTED',
              ),
            ),
            _brokenEdgeActionButton(
              label: 'Uncertain',
              icon: Icons.help_outline_rounded,
              active: status == 'UNCERTAIN',
              disabled: disabled,
              onPressed: () => _submitBrokenEdgeReview(
                context,
                fragmentId,
                candidate,
                'UNCERTAIN',
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _brokenEdgeStatusPill(String status) {
  final normalized = status.trim().toUpperCase();
  final visual = switch (normalized) {
    'APPROVED' => const ExpertVisual(
      label: 'Approved',
      foreground: ExpertReviewPalette.sage,
      background: ExpertReviewPalette.sageSurface,
      icon: Icons.check_circle_outline_rounded,
    ),
    'REJECTED' => const ExpertVisual(
      label: 'Rejected',
      foreground: SupervisorPalette.primaryDark,
      background: ExpertReviewPalette.claySurface,
      icon: Icons.cancel_outlined,
    ),
    'UNCERTAIN' => const ExpertVisual(
      label: 'Uncertain',
      foreground: SupervisorPalette.warning,
      background: SupervisorPalette.warningSurface,
      icon: Icons.help_outline_rounded,
    ),
    _ => const ExpertVisual(
      label: 'Auto',
      foreground: ExpertReviewPalette.slate,
      background: SupervisorPalette.mutedSurface,
      icon: Icons.auto_awesome_rounded,
    ),
  };

  return _caseVisualBadge(visual, compact: true);
}

Widget _brokenEdgeActionButton({
  required String label,
  required IconData icon,
  required bool active,
  required bool disabled,
  required VoidCallback onPressed,
}) {
  return OutlinedButton.icon(
    onPressed: disabled ? null : onPressed,
    icon: Icon(icon, size: 15),
    label: Text(label, overflow: TextOverflow.ellipsis),
    style: OutlinedButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      foregroundColor: active
          ? SupervisorPalette.primary
          : SupervisorPalette.textMuted,
      backgroundColor: active
          ? SupervisorPalette.primary.withValues(alpha: 0.10)
          : Colors.white.withValues(alpha: 0.36),
      side: BorderSide(
        color: active
            ? SupervisorPalette.primary.withValues(alpha: 0.62)
            : ExpertReviewPalette.line,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: GoogleFonts.poppins(
        fontSize: 11.4,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
    ),
  );
}

Future<void> _submitBrokenEdgeReview(
  BuildContext context,
  int? fragmentId,
  Map<String, dynamic> candidate,
  String status,
) async {
  if (fragmentId == null) {
    return;
  }
  final candidateId = _i(candidate['id']);
  if (candidateId <= 0) {
    return;
  }
  final result = await context
      .read<ExpertReviewProvider>()
      .updateBrokenEdgeReview(fragmentId, candidateId, reviewStatus: status);
  if (!context.mounted || result == null) {
    return;
  }
  final updated = _m(result['candidate']);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        'Broken edge ${_displayText(updated['local_id'], fallback: 'candidate')} marked ${_displayText(updated['review_status_label']).toLowerCase()}.',
      ),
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
  final siteLabel = _firstMeaningful([
    site['name'],
    site['site_code'],
  ], fallback: 'Site not available');
  final locationPath = _fragmentLocation(fragment);
  final locationChips = <Widget>[
    if (_hasMeaningfulText(unit['unit_code']))
      _metaPill(
        'Unit',
        _displayText(unit['unit_code']),
        icon: Icons.grid_view_rounded,
        accent: SupervisorPalette.primary,
      ),
    if (_hasMeaningfulText(context['code']))
      _metaPill(
        'Context',
        _displayText(context['code']),
        icon: Icons.layers_outlined,
        accent: ExpertReviewPalette.sage,
      ),
    if (_hasMeaningfulText(findSpot['spot_code']))
      _metaPill(
        'Find spot',
        _displayText(findSpot['spot_code']),
        icon: Icons.place_outlined,
        accent: SupervisorPalette.warning,
      ),
  ];

  return _caseReviewSectionCard(
    icon: Icons.account_tree_outlined,
    title: 'Context',
    subtitle: siteLabel,
    accent: SupervisorPalette.warning,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (locationChips.isNotEmpty) ...[
          Wrap(spacing: 8, runSpacing: 8, children: locationChips),
          const SizedBox(height: 14),
        ],
        _caseInfoGrid([
          _caseInfoRow(
            icon: Icons.public_rounded,
            label: 'Site',
            value: siteLabel,
            maxLines: 2,
          ),
          _caseInfoRow(
            icon: Icons.route_outlined,
            label: 'Location path',
            value: locationPath,
            fallback: 'Context pending assignment',
            maxLines: 2,
          ),
        ]),
        if (_hasMeaningfulText(context['title']) ||
            _hasMeaningfulText(context['description'])) ...[
          const SizedBox(height: 14),
          _caseReadableBlock(
            label: 'Context note',
            value: _firstMeaningful([
              context['title'],
              context['description'],
            ], fallback: 'No context note has been added yet.'),
            maxLines: 4,
            accent: ExpertReviewPalette.sage,
          ),
        ],
        if (_hasMeaningfulText(findSpot['title']) ||
            _hasMeaningfulText(findSpot['operational_note'])) ...[
          const SizedBox(height: 14),
          _caseReadableBlock(
            label: 'Find spot',
            value: _firstMeaningful([
              findSpot['title'],
              findSpot['operational_note'],
            ], fallback: 'No find spot note has been added yet.'),
            maxLines: 4,
            accent: SupervisorPalette.warning,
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

  return _caseReviewSectionCard(
    icon: Icons.notes_rounded,
    title: 'Notes & Reasoning',
    subtitle: sections.isEmpty
        ? 'No notes attached'
        : '${sections.length} ${sections.length == 1 ? 'note' : 'notes'} attached',
    accent: ExpertReviewPalette.brick,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sections.isEmpty)
          _caseEmptyState(
            icon: Icons.sticky_note_2_outlined,
            title: 'No reasoning notes yet',
            message: 'Field, expert, and AI context notes will collect here.',
            accent: ExpertReviewPalette.brick,
          )
        else
          for (var i = 0; i < sections.length; i++) ...[
            _caseReadableBlock(
              label: sections[i].title,
              value: sections[i].value,
              maxLines: 8,
              accent: i.isEven
                  ? ExpertReviewPalette.brick
                  : ExpertReviewPalette.sage,
            ),
            if (i != sections.length - 1) const SizedBox(height: 14),
          ],
      ],
    ),
  );
}

Widget _caseReviewMatchExplorerCta({
  required bool compact,
  required VoidCallback onPressed,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final tight = compact || constraints.maxWidth < 350;
      final showSubtitle = constraints.maxWidth >= 300;

      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: SupervisorPalette.shadow.withValues(alpha: 0.18),
              blurRadius: 22,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(26),
            child: Ink(
              height: showSubtitle ? (tight ? 66 : 70) : 58,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFD98358),
                    SupervisorPalette.primary,
                    SupervisorPalette.primaryDark,
                  ],
                ),
                border: Border.all(color: Colors.white24),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: tight ? 14 : 16),
                child: Row(
                  children: [
                    Container(
                      height: tight ? 34 : 38,
                      width: tight ? 34 : 38,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.travel_explore_rounded,
                        size: 19,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(width: tight ? 11 : 13),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Open Match Explorer',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: tight ? 14.2 : 15.4,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                              letterSpacing: 0,
                            ),
                          ),
                          if (showSubtitle) ...[
                            const SizedBox(height: 3),
                            Text(
                              'AI leads and archive results',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: tight ? 10.8 : 11.4,
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(width: tight ? 10 : 12),
                    Container(
                      height: tight ? 32 : 34,
                      width: tight ? 32 : 34,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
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
    },
  );
}

Widget _caseReviewFooterForDecision({
  required BuildContext context,
  required Map<String, dynamic> data,
  required String fragmentId,
  required bool compact,
  required Widget Function() fallback,
}) {
  final summary = _m(data['case_summary']);
  final status = _caseDecisionStatus(data, summary);
  if (status == 'pending') {
    return fallback();
  }

  final result = _caseReviewResult(data, summary);
  final candidate = _caseDecisionCandidate(data, summary, status);
  final comparisonRoute = _decisionComparisonRoute(fragmentId, candidate);
  final explorerRoute = _route(AppRoutes.expertSuggestedMatches, {
    'fragment': fragmentId,
  });
  final decisionRoute = _decisionPanelRoute(fragmentId, candidate);

  final actions = switch (status) {
    'accepted' => [
      _DecisionFooterAction(
        label: 'View Reconstruction / Comparison',
        icon: Icons.auto_awesome_mosaic_outlined,
        accent: SupervisorPalette.primary,
        route: comparisonRoute,
      ),
    ],
    'rejected' => [
      _DecisionFooterAction(
        label: 'Open Match Explorer',
        icon: Icons.travel_explore_rounded,
        accent: ExpertReviewPalette.brick,
        route: explorerRoute,
      ),
    ],
    _ => [
      _DecisionFooterAction(
        label: 'Continue Review',
        icon: Icons.manage_search_rounded,
        accent: SupervisorPalette.warning,
        route: comparisonRoute.isEmpty ? explorerRoute : comparisonRoute,
      ),
      _DecisionFooterAction(
        label: 'Open Match Explorer',
        icon: Icons.travel_explore_rounded,
        accent: SupervisorPalette.primary,
        route: explorerRoute,
      ),
      _DecisionFooterAction(
        label: 'Update Decision',
        icon: Icons.fact_check_rounded,
        accent: ExpertReviewPalette.sage,
        route: decisionRoute,
      ),
    ],
  };

  return _decisionActionFooter(
    actions: actions.where((action) => action.route.isNotEmpty).toList(),
    compact: compact,
    status: status,
    note: _displayText(
      result['expert_action'],
      fallback: _caseDecisionStatusText(status),
    ),
    onRoute: context.push,
  );
}

Widget _decisionActionFooter({
  required List<_DecisionFooterAction> actions,
  required bool compact,
  required String status,
  required String note,
  required ValueChanged<String> onRoute,
}) {
  if (actions.isEmpty) {
    return const SizedBox.shrink();
  }
  final accent = _caseDecisionAccent(status);
  return Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.86),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: ExpertReviewPalette.line.withValues(alpha: 0.74),
      ),
      boxShadow: [
        BoxShadow(
          color: SupervisorPalette.shadow.withValues(alpha: 0.14),
          blurRadius: 20,
          offset: const Offset(0, 12),
        ),
      ],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            children: [
              _caseIconBadge(_caseDecisionIcon(status), accent, size: 30),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: ExpertReviewPalette.ink,
                    fontSize: 11.6,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                compact || constraints.maxWidth < 500 || actions.length > 2;
            if (stacked) {
              return Column(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    _decisionFooterButton(
                      action: actions[i],
                      onPressed: () => onRoute(actions[i].route),
                    ),
                    if (i != actions.length - 1) const SizedBox(height: 8),
                  ],
                ],
              );
            }

            return Row(
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  Expanded(
                    child: _decisionFooterButton(
                      action: actions[i],
                      onPressed: () => onRoute(actions[i].route),
                    ),
                  ),
                  if (i != actions.length - 1) const SizedBox(width: 8),
                ],
              ],
            );
          },
        ),
      ],
    ),
  );
}

Widget _decisionFooterButton({
  required _DecisionFooterAction action,
  required VoidCallback onPressed,
}) {
  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        height: 48,
        decoration: BoxDecoration(
          color: action.accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: action.accent.withValues(alpha: 0.16)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(action.icon, size: 17, color: action.accent),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: ExpertReviewPalette.ink,
                    fontSize: 12.6,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DecisionFooterAction {
  const _DecisionFooterAction({
    required this.label,
    required this.icon,
    required this.accent,
    required this.route,
  });

  final String label;
  final IconData icon;
  final Color accent;
  final String route;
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
}) => LayoutBuilder(
  builder: (context, constraints) {
    final stacked = compact || constraints.maxWidth < 400;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: double.infinity, child: primary),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: secondary),
        ],
      );
    }

    return Row(
      children: [
        Expanded(flex: 3, child: primary),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: secondary),
      ],
    );
  },
);

class _FilterPrimaryActionButton extends StatelessWidget {
  const _FilterPrimaryActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _FilterActionButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      filled: true,
    );
  }
}

class _FilterSecondaryActionButton extends StatelessWidget {
  const _FilterSecondaryActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return _FilterActionButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      filled: false,
    );
  }
}

class _FilterActionButton extends StatelessWidget {
  const _FilterActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.filled,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final tight = constraints.maxWidth < 190;
        final height = tight ? 50.0 : 52.0;
        final horizontalPadding = tight ? 12.0 : 16.0;
        final iconBox = tight ? 28.0 : 30.0;
        final iconSize = tight ? 15.0 : 16.0;
        final labelSize = tight ? 13.0 : 13.8;
        final gap = tight ? 8.0 : 10.0;
        final radius = BorderRadius.circular(22);

        final foregroundColor = filled
            ? Colors.white
            : SupervisorPalette.textPrimary;
        final iconBackgroundColor = filled
            ? Colors.white.withValues(alpha: 0.15)
            : SupervisorPalette.primary.withValues(alpha: 0.10);
        final iconColor = filled ? Colors.white : SupervisorPalette.primary;

        return Opacity(
          opacity: enabled ? 1 : 0.62,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: filled
                  ? [
                      BoxShadow(
                        color: SupervisorPalette.primary.withValues(
                          alpha: 0.18,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 10),
                      ),
                    ]
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                borderRadius: radius,
                child: Ink(
                  height: height,
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: filled
                        ? null
                        : ExpertReviewPalette.surface.withValues(alpha: 0.78),
                    gradient: filled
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
                    border: Border.all(
                      color: filled
                          ? Colors.white.withValues(alpha: 0.22)
                          : Colors.white.withValues(alpha: 0.88),
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          height: iconBox,
                          width: iconBox,
                          decoration: BoxDecoration(
                            color: iconBackgroundColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Icon(icon, size: iconSize, color: iconColor),
                        ),
                        SizedBox(width: gap),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              maxLines: 1,
                              softWrap: false,
                              style: GoogleFonts.poppins(
                                color: foregroundColor,
                                fontSize: labelSize,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

Widget _metaPill(String label, String value, {IconData? icon, Color? accent}) {
  final effectiveAccent = accent ?? _metaPillAccent(label);
  final effectiveIcon = icon ?? _metaPillIcon(label);

  return ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 236),
    child: Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: effectiveAccent.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 20,
            width: 20,
            decoration: BoxDecoration(
              color: effectiveAccent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(effectiveIcon, size: 12, color: effectiveAccent),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: GoogleFonts.poppins(
                      color: ExpertReviewPalette.inkMuted,
                      fontSize: 10.6,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      letterSpacing: 0,
                    ),
                  ),
                  TextSpan(
                    text: value,
                    style: GoogleFonts.poppins(
                      color: ExpertReviewPalette.ink,
                      fontSize: 10.9,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );
}

IconData _metaPillIcon(String label) {
  final normalized = label.toLowerCase();
  if (normalized.contains('confidence')) return Icons.verified_outlined;
  if (normalized.contains('merge')) return Icons.call_merge_rounded;
  if (normalized.contains('suggestion')) return Icons.auto_awesome_rounded;
  if (normalized.contains('candidate')) return Icons.polyline_rounded;
  if (normalized.contains('score')) return Icons.speed_rounded;
  if (normalized.contains('context')) return Icons.layers_outlined;
  if (normalized.contains('unit')) return Icons.grid_view_rounded;
  if (normalized.contains('spot')) return Icons.place_outlined;
  if (normalized.contains('source')) return Icons.archive_outlined;
  if (normalized.contains('pipeline')) return Icons.account_tree_outlined;
  if (normalized.contains('state')) return Icons.fact_check_outlined;
  if (normalized.contains('type')) return Icons.category_outlined;
  return Icons.info_outline_rounded;
}

Color _metaPillAccent(String label) {
  final normalized = label.toLowerCase();
  if (normalized.contains('confidence')) return SupervisorPalette.warning;
  if (normalized.contains('merge')) return ExpertReviewPalette.brick;
  if (normalized.contains('suggestion')) return SupervisorPalette.primary;
  if (normalized.contains('candidate')) return ExpertReviewPalette.sage;
  if (normalized.contains('score')) return SupervisorPalette.warning;
  if (normalized.contains('context')) return ExpertReviewPalette.sage;
  if (normalized.contains('unit')) return SupervisorPalette.primary;
  if (normalized.contains('spot')) return SupervisorPalette.warning;
  return ExpertReviewPalette.slate;
}

Widget _networkEvidenceImage({
  required String url,
  required IconData icon,
  required double topPadding,
}) {
  final resolvedUrl = resolveMediaUrl(url);
  return Padding(
    padding: EdgeInsets.only(top: topPadding),
    child: Builder(
      builder: (context) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      _showZoomableEvidenceImage(context, resolvedUrl, icon),
                  child: Image.network(
                    resolvedUrl,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) {
                        return child;
                      }
                      return Container(
                        color: ExpertReviewPalette.surfaceMuted,
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: ExpertReviewPalette.surfaceMuted,
                      alignment: Alignment.center,
                      child: Icon(icon, color: SupervisorPalette.textMuted),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: GestureDetector(
                    onTap: () =>
                        _showZoomableEvidenceImage(context, resolvedUrl, icon),
                    child: Tooltip(
                      message: 'Zoom',
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.48),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.26),
                          ),
                        ),
                        child: const SizedBox(
                          height: 32,
                          width: 32,
                          child: Icon(
                            Icons.zoom_in_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<void> _showZoomableEvidenceImage(
  BuildContext context,
  String imageUrl,
  IconData fallbackIcon,
) {
  return showDialog<void>(
    context: context,
    useSafeArea: false,
    builder: (dialogContext) {
      return Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 6,
                  boundaryMargin: const EdgeInsets.all(96),
                  child: Center(
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) {
                          return child;
                        }
                        return const SizedBox(
                          height: 34,
                          width: 34,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.4,
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) =>
                          Icon(fallbackIcon, color: Colors.white70, size: 44),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: Tooltip(
                  message: 'Close',
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    child: IconButton(
                      icon: const Icon(Icons.close_rounded),
                      color: Colors.white,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Widget _matchExplorerEmptyState(String mode, String search) {
  final title = switch (mode) {
    'manual' =>
      search.trim().isEmpty
          ? 'No site fragments found'
          : 'No site fragments found',
    _ => 'No AI candidates yet',
  };
  final message = switch (mode) {
    'manual' =>
      search.trim().isEmpty
          ? 'No other non-draft fragments are available in this site yet.'
          : 'Try a broader search term across code, title, context, unit, material, color, or fragment part.',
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
    'Manual Search browses normal fragment records from this site across all units.',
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

bool _isManualCandidate(Map<String, dynamic> candidate) {
  final source = _normalizedText(candidate['source']).toUpperCase();
  return source == 'MANUAL_RESULT' || _i(candidate['candidate_id']) <= 0;
}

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

dynamic _firstMeaningfulRaw(List<dynamic> values) {
  for (final value in values) {
    if (_hasMeaningfulText(value)) {
      return value;
    }
  }
  return null;
}

String _normalizeDecisionStatus(dynamic value) {
  final key = _normalizedText(
    value,
  ).replaceAll('-', '_').replaceAll(RegExp(r'\s+'), '_').toLowerCase();
  return switch (key) {
    'accepted' ||
    'accept' ||
    'approved' ||
    'approved_match' ||
    'match_approved' ||
    'matched' => 'accepted',
    'rejected' ||
    'reject' ||
    'match_rejected' ||
    'rejected_match' => 'rejected',
    'needs_attention' ||
    'needs_review' ||
    'needs_more_review' ||
    'more_review_requested' => 'needs_more_review',
    _ => 'pending',
  };
}

String _caseDecisionStatus(
  Map<String, dynamic> data,
  Map<String, dynamic> summary,
) {
  final direct = _normalizeDecisionStatus(
    _firstMeaningfulRaw([
      data['decision_status'],
      summary['decision_status'],
      _m(data['review_result'])['decision_status'],
      _m(summary['review_result'])['decision_status'],
    ]),
  );
  if (direct != 'pending') {
    return direct;
  }

  final latest = _m(summary['latest_review']);
  final decision = _normalizedText(latest['decision']).toUpperCase();
  return switch (decision) {
    'APPROVED' => 'accepted',
    'REJECTED' => 'rejected',
    'NEEDS_REVIEW' => 'needs_more_review',
    _ => direct,
  };
}

Map<String, dynamic> _caseReviewResult(
  Map<String, dynamic> data,
  Map<String, dynamic> summary,
) {
  final rootResult = _m(data['review_result']);
  if (rootResult.isNotEmpty) {
    return rootResult;
  }
  return _m(summary['review_result']);
}

Map<String, dynamic> _caseDecisionCandidate(
  Map<String, dynamic> data,
  Map<String, dynamic> summary,
  String status,
) {
  final direct = switch (status) {
    'accepted' => _m(data['accepted_candidate']),
    'rejected' => _m(data['rejected_candidate']),
    _ => const <String, dynamic>{},
  };
  if (direct.isNotEmpty) {
    return direct;
  }

  final resultCandidate = _m(_caseReviewResult(data, summary)['candidate']);
  if (resultCandidate.isNotEmpty) {
    return resultCandidate;
  }
  return const <String, dynamic>{};
}

String _caseDecisionStatusLabel(
  Map<String, dynamic> data,
  Map<String, dynamic> summary,
  String status,
) {
  return _firstMeaningful([
    data['decision_status_label'],
    summary['decision_status_label'],
    _caseReviewResult(data, summary)['decision_status_label'],
    _caseDecisionStatusText(status),
  ], fallback: _caseDecisionStatusText(status));
}

String _caseDecisionStatusText(String status) {
  return switch (status) {
    'accepted' => 'Accepted Match',
    'rejected' => 'Rejected Match',
    'needs_more_review' => 'Needs More Review',
    _ => 'Pending Review',
  };
}

Color _caseDecisionAccent(String status) {
  return switch (status) {
    'accepted' => SupervisorPalette.success,
    'rejected' => ExpertReviewPalette.brick,
    'needs_more_review' => SupervisorPalette.warning,
    _ => SupervisorPalette.primary,
  };
}

IconData _caseDecisionIcon(String status) {
  return switch (status) {
    'accepted' => Icons.check_circle_outline_rounded,
    'rejected' => Icons.block_rounded,
    'needs_more_review' => Icons.rate_review_outlined,
    _ => Icons.schedule_rounded,
  };
}

String _caseDecisionSubtitle({
  required String decidedBy,
  required DateTime? decisionDate,
}) {
  if (decidedBy.isNotEmpty && decisionDate != null) {
    return '$decidedBy - ${_fmt(decisionDate)}';
  }
  if (decidedBy.isNotEmpty) {
    return decidedBy;
  }
  if (decisionDate != null) {
    return _fmt(decisionDate);
  }
  return 'Decision details';
}

String _caseDecisionMessage(
  Map<String, dynamic> data,
  Map<String, dynamic> result,
  String status,
) {
  return _firstMeaningful([
    result['message'],
    data['message'],
    _fallbackDecisionMessage(status),
  ], fallback: _fallbackDecisionMessage(status));
}

String _fallbackDecisionMessage(String status) {
  return switch (status) {
    'accepted' => 'This fragment was accepted as a match.',
    'rejected' =>
      'AI suggested this candidate, but the expert rejected the match.',
    'needs_more_review' =>
      'This case needs more expert review before a final decision.',
    _ => 'This case is still waiting for an expert decision.',
  };
}

String _caseDecisionNote(
  Map<String, dynamic> data,
  Map<String, dynamic> summary,
  Map<String, dynamic> result,
) {
  return _firstMeaningful([
    data['decision_note'],
    summary['decision_note'],
    result['decision_note'],
    _m(result['decision'])['note'],
    _m(summary['latest_review'])['note'],
  ], fallback: '');
}

String _caseDecisionExplanation({
  required Map<String, dynamic> data,
  required Map<String, dynamic> result,
  required Map<String, dynamic> candidate,
  required Map<String, dynamic> overview,
  required String status,
}) {
  return _firstMeaningful([
    result['explanation'],
    _caseDecisionNote(data, const {}, result),
    candidate['rationale'],
    overview['object_summary'],
    _fallbackDecisionMessage(status),
  ], fallback: _fallbackDecisionMessage(status));
}

String _caseDecisionExplanationLabel(String status) {
  return switch (status) {
    'accepted' => 'Accepted match / merge explanation',
    'rejected' => 'Rejection reason',
    'needs_more_review' => 'What needs to be checked',
    _ => 'Decision explanation',
  };
}

String _caseDecidedByName(
  Map<String, dynamic> data,
  Map<String, dynamic> summary,
  Map<String, dynamic> result,
) {
  return _firstMeaningful([
    _m(data['decided_by'])['full_name'],
    _m(summary['decided_by'])['full_name'],
    _m(result['decided_by'])['full_name'],
    _m(_m(result['decision'])['expert_user'])['full_name'],
  ], fallback: '');
}

String _caseExpertAction(
  Map<String, dynamic> data,
  Map<String, dynamic> summary,
  Map<String, dynamic> result,
  String status,
) {
  return _firstMeaningful([
    data['expert_action'],
    summary['expert_action'],
    result['expert_action'],
    _caseDecisionStatusText(status),
  ], fallback: _caseDecisionStatusText(status));
}

Widget _decisionSummaryBadge(String status) {
  final accent = _caseDecisionAccent(status);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: accent.withValues(alpha: 0.16)),
    ),
    child: Row(
      children: [
        Icon(_caseDecisionIcon(status), size: 12, color: accent),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            _caseDecisionBadgeText(status),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: accent,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              height: 1.1,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    ),
  );
}

String _caseDecisionBadgeText(String status) {
  return switch (status) {
    'accepted' => 'Accepted',
    'rejected' => 'Rejected',
    'needs_more_review' => 'More Review',
    _ => 'Pending',
  };
}

String _decisionComparisonRoute(
  String fragmentId,
  Map<String, dynamic> candidate,
) {
  final candidateId = _i(candidate['candidate_id']);
  final candidateFragmentId = _i(candidate['candidate_fragment_id']);
  if (candidateId <= 0 && candidateFragmentId <= 0) {
    return '';
  }
  return _route(AppRoutes.expertComparison, {
    'fragment': fragmentId,
    if (candidateId > 0) 'match': '$candidateId',
    if (candidateId <= 0 && candidateFragmentId > 0)
      'candidate': '$candidateFragmentId',
    if (candidateId <= 0 && candidateFragmentId > 0) 'source': 'manual',
  });
}

String _decisionPanelRoute(String fragmentId, Map<String, dynamic> candidate) {
  final candidateId = _i(candidate['candidate_id']);
  final candidateFragmentId = _i(candidate['candidate_fragment_id']);
  if (candidateId <= 0 && candidateFragmentId <= 0) {
    return '';
  }
  return _route(AppRoutes.expertDecisionPanel, {
    'fragment': fragmentId,
    if (candidateId > 0) 'match': '$candidateId',
    if (candidateId <= 0 && candidateFragmentId > 0)
      'candidate': '$candidateFragmentId',
    if (candidateId <= 0 && candidateFragmentId > 0) 'source': 'manual',
  });
}

String _recordCtaLabel(Map<String, dynamic> record) {
  final status = _normalizeDecisionStatus(
    _firstMeaningfulRaw([
      record['decision_status'],
      _m(record['latest_review'])['decision'],
      record['queue_state'],
    ]),
  );
  return switch (status) {
    'accepted' || 'rejected' => 'View Decision',
    'needs_more_review' => 'Continue Review',
    _ => 'Review Case',
  };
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

String _fragmentSiteLabel(Map<String, dynamic> fragment) {
  final site = _m(fragment['site']);
  final code = _normalizedText(site['site_code']);
  final name = _normalizedText(site['name']);
  if (code.isNotEmpty && name.isNotEmpty && code != name) {
    return '$code - $name';
  }
  return _firstMeaningful([code, name], fallback: '');
}

String _fragmentUnitLabel(Map<String, dynamic> fragment) {
  final unit = _m(fragment['unit']);
  final code = _normalizedText(unit['unit_code']);
  final title = _normalizedText(unit['title']);
  if (code.isNotEmpty && title.isNotEmpty && code != title) {
    return '$code - $title';
  }
  return _firstMeaningful([code, title], fallback: '');
}

String _fragmentContextLabel(Map<String, dynamic> fragment) {
  final context = _m(fragment['context']);
  final unit = _m(fragment['unit']);
  final code = _firstMeaningful([
    context['code'],
    unit['context_code'],
  ], fallback: '');
  final title = _normalizedText(context['title']);
  if (code.isNotEmpty && title.isNotEmpty && code != title) {
    return '$code - $title';
  }
  return _firstMeaningful([code, title, context['description']], fallback: '');
}

String _fragmentFindSpotLabel(Map<String, dynamic> fragment) {
  final findSpot = _m(fragment['find_spot']);
  final code = _normalizedText(findSpot['spot_code']);
  final title = _normalizedText(findSpot['title']);
  if (code.isNotEmpty && title.isNotEmpty && code != title) {
    return '$code - $title';
  }
  return _firstMeaningful([
    code,
    title,
    findSpot['operational_note'],
  ], fallback: '');
}

String _fragmentMaterialSummary(Map<String, dynamic> fragment) {
  final values = [
    fragment['material'],
    fragment['color'],
    fragment['fragment_part_label'],
    fragment['fragment_part'],
  ].map(_normalizedText).where((value) => value.isNotEmpty).toList();
  final uniqueValues = <String>[];
  for (final value in values) {
    if (!uniqueValues.any(
      (existing) => existing.toLowerCase() == value.toLowerCase(),
    )) {
      uniqueValues.add(value);
    }
  }
  return uniqueValues.join(' / ');
}

String _fragmentStatusLabel(Map<String, dynamic> fragment) => _firstMeaningful([
  fragment['status_label'],
  fragment['status'],
], fallback: '');

String _fragmentImageUrl(Map<String, dynamic> fragment) {
  final thumbnail = _normalizedText(fragment['thumbnail_url']);
  if (thumbnail.isNotEmpty) {
    return resolveMediaUrl(thumbnail);
  }
  for (final image in _l(fragment['images'])) {
    final imageMap = _m(image);
    final url = _normalizedText(imageMap['url']);
    if (url.isNotEmpty) {
      return resolveMediaUrl(url);
    }
  }
  return '';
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

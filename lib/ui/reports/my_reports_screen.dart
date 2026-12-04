import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/incident.dart';
import '../../models/transparency_entry.dart';
import '../../models/user_profile.dart';
import '../../services/level_policy.dart';
import '../../services/my_reports_repository.dart';
import '../../services/transparency_repository.dart';
import '../../theme/app_theme.dart';
import '../common/feedback.dart';
import '../common/google_logo.dart';
import '../common/notification_badge.dart';
import '../common/pagination.dart';
import '../common/pull_to_refresh.dart';
import '../common/status_style.dart';
import '../common/sub_tab_bar.dart';
import '../map/incident_evidence.dart';
import '../map/risk_style.dart';
import 'transparency_section.dart';

enum ReportFilter { all, active, inProgress, resolved }

extension on ReportFilter {
  String get label => switch (this) {
        ReportFilter.all => 'All',
        ReportFilter.active => 'Active',
        ReportFilter.inProgress => 'In progress',
        ReportFilter.resolved => 'Resolved',
      };

  bool matches(Incident incident) => switch (this) {
        ReportFilter.all => true,
        ReportFilter.active => incident.status == Incident.statusActive,
        ReportFilter.inProgress => incident.status == Incident.statusInProgress,
        ReportFilter.resolved => incident.status == Incident.statusResolved,
      };
}

/// Tab 2: the user's level, Civic Trust Points, and their own reports. With a
/// [transparency] log it splits into two sub-tabs, My reports and Transparency, each
/// with a count badge for updates.
class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({
    super.key,
    required this.profile,
    required this.reports,
    this.onSignIn,
    this.onPickBadge,
    this.onRefresh,
    this.onOpenIncident,
    this.updatedIds = const {},
    this.transparency,
    this.onTransparencyNewCount,
  });

  final UserProfile profile;
  final MyReportsRepository reports;

  /// The public report transparency log, shown in its own sub-tab. Null shows My reports only.
  final TransparencyRepository? transparency;

  /// Reports how many transparency entries arrived that the user has not opened yet,
  /// so the bottom My Reports tab can count them too.
  final ValueChanged<int>? onTransparencyNewCount;

  /// Opens the Google upgrade. Shown to guests only.
  final VoidCallback? onSignIn;

  /// Saves a focus badge. Offered to Neighborhood Sentinels without one.
  final ValueChanged<String>? onPickBadge;

  /// Reloads the profile (level, points) on pull-to-refresh.
  final Future<void> Function()? onRefresh;

  /// Opens the incident detail sheet when a history card is tapped.
  final ValueChanged<Incident>? onOpenIncident;

  /// Report IDs whose status, crew, or note changed since the user last checked My Reports.
  final Set<String> updatedIds;

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> with SingleTickerProviderStateMixin {
  late Stream<List<Incident>> _mine;
  ReportFilter _filter = ReportFilter.all;
  String _query = '';
  final TextEditingController _searchController = TextEditingController();
  int _page = 0;
  Map<String, String>? _seenSignatures;
  final Set<String> _localUpdatedIds = {};

  /// Sub-tabs (My reports, Transparency). Null when there is no transparency log.
  TabController? _tabs;
  bool _logTabOpen = false;

  /// The transparency log. One live subscription feeds the sub-tab badge and the
  /// list; [_log] replays the newest list to the list whenever its tab is opened.
  StreamSubscription<List<TransparencyEntry>>? _logSub;
  final StreamController<List<TransparencyEntry>> _logBus = StreamController.broadcast();
  List<TransparencyEntry>? _logLatest;
  Object? _logError;
  late final Stream<List<TransparencyEntry>> _log = Stream.multi((listener) {
    final error = _logError;
    final latest = _logLatest;
    if (error != null) {
      listener.addError(error);
    } else if (latest != null) {
      listener.add(latest);
    }
    final sub = _logBus.stream.listen(listener.add, onError: listener.addError);
    listener.onCancel = sub.cancel;
  });
  Future<({int resolved, int quarantined})>? _logCounts;

  /// Entries the user has seen (opened the Transparency tab since they arrived).
  Set<String>? _logSeenKeys;

  /// What was seen before the Transparency tab was last opened, so its list can mark
  /// the rest New.
  Set<String>? _logBaseline;
  int _logNewCount = 0;

  @override
  void initState() {
    super.initState();
    _mine = widget.reports.watchMine(widget.profile.uid);
    if (widget.transparency != null) {
      _tabs = TabController(length: 2, vsync: this)..addListener(_onTabChanged);
    }
    _subscribeLog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabs?.dispose();
    _logSub?.cancel();
    _logBus.close();
    super.dispose();
  }

  void _onTabChanged() {
    final open = _tabs!.index == 1;
    if (open && !_logTabOpen) _markLogSeen();
    _logTabOpen = open;
  }

  /// Opening the Transparency tab marks every entry so far as seen.
  void _markLogSeen() {
    _logBaseline = _logSeenKeys;
    final latest = _logLatest;
    if (latest != null) _logSeenKeys = {for (final e in latest) TabBadgeTracker.transparencyKey(e)};
    _setLogNewCount(0);
  }

  void _setLogNewCount(int count) {
    if (count != _logNewCount && mounted) setState(() => _logNewCount = count);
    widget.onTransparencyNewCount?.call(count);
  }

  bool _matchesQuery(Incident incident) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return incident.reference.toLowerCase().contains(q) ||
        incident.category.toLowerCase().contains(q) ||
        incident.riskLevel.toLowerCase().contains(q) ||
        incident.aiSummary.toLowerCase().contains(q) ||
        (incident.resolutionNote?.toLowerCase().contains(q) ?? false);
  }

  void _subscribeLog() {
    final repo = widget.transparency;
    if (repo == null) return;
    // A failed count only hides the numbers; the list still loads.
    _logCounts = repo.counts().catchError((Object _) => (resolved: 0, quarantined: 0));
    _logSub?.cancel();
    _logSub = repo.watchRecent().listen(
      (entries) {
        _logLatest = entries;
        _logError = null;
        final keys = {for (final e in entries) TabBadgeTracker.transparencyKey(e)};
        // The first list counts as seen; later arrivals are new until the tab is opened.
        final seen = _logSeenKeys ??= keys;
        if (_logTabOpen) _logSeenKeys = {...seen, ...keys};
        _logBus.add(entries);
        if (!mounted) return;
        // Refresh the totals on every change, so the chip counts stay current.
        final counts = repo.counts().catchError((Object _) => (resolved: 0, quarantined: 0));
        setState(() {
          _logCounts = counts;
        });
        _setLogNewCount(keys.where((k) => !_logSeenKeys!.contains(k)).length);
      },
      onError: (Object error) {
        _logError = error;
        _logBus.addError(error);
      },
    );
  }

  @override
  void didUpdateWidget(MyReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The uid changes when a Google account that already had a profile is linked or signed out.
    if (oldWidget.profile.uid != widget.profile.uid) {
      _mine = widget.reports.watchMine(widget.profile.uid);
      _subscribeLog();
      _page = 0;
      _seenSignatures = null;
      _localUpdatedIds.clear();
    }
  }

  /// Re-subscribes the lists (revives them after an error) and reloads the profile.
  Future<void> _reload() async {
    setState(() {
      _mine = widget.reports.watchMine(widget.profile.uid);
      _subscribeLog();
    });
    await widget.onRefresh?.call();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Incident>>(
      stream: _mine,
      builder: (context, snapshot) {
        final all = snapshot.data ?? const <Incident>[];
        if (snapshot.hasData) {
          if (_seenSignatures == null) {
            _seenSignatures = TabBadgeTracker.snapshotReportSignatures(all);
          } else {
            for (final inc in all) {
              final prev = _seenSignatures![inc.id];
              final sig = TabBadgeTracker.reportSignature(inc);
              if (prev != null && prev != sig) {
                _localUpdatedIds.add(inc.id);
              }
              _seenSignatures!.putIfAbsent(inc.id, () => sig);
            }
          }
        }
        final updatedIds = {...widget.updatedIds, ..._localUpdatedIds};
        final shown = [
          for (final incident in all)
            if (_filter.matches(incident) && _matchesQuery(incident)) incident,
        ];
        final page = paginate(shown, page: _page);
        final hasTabs = _tabs != null;
        final myReports = PullToRefresh(
          onRefresh: _reload,
          child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.profile.tier == UserProfile.tierCommuterObserver) ...[
              _GuestCard(onSignIn: widget.onSignIn),
              const SizedBox(height: 12),
            ],
            _ProfileCard(profile: widget.profile),
            if (widget.profile.tier >= UserProfile.tierSentinel &&
                widget.profile.focusBadge == null &&
                widget.onPickBadge != null) ...[
              const SizedBox(height: 12),
              _BadgePicker(onPick: widget.onPickBadge!),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                const Text('My reports', style: _heading),
                // With sub-tabs, the count sits on the My reports tab instead.
                if (updatedIds.isNotEmpty && !hasTabs) ...[
                  const SizedBox(width: 8),
                  CountBadge(
                    key: const ValueKey('my-reports-header-badge'),
                    count: updatedIds.length,
                    semanticLabel: '${updatedIds.length} updated reports',
                  ),
                ],
              ],
            ),
            if (all.isNotEmpty) ...[
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('my-reports-search'),
                controller: _searchController,
                onChanged: (value) => setState(() {
                  _query = value;
                  _page = 0;
                }),
                decoration: InputDecoration(
                  hintText: 'Filter by HZD reference, category, or summary',
                  prefixIcon: Icon(Icons.search, color: context.palette.ink),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear my reports search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _query = '';
                              _page = 0;
                            });
                          },
                          icon: Icon(Icons.close, color: context.palette.ink, size: 20),
                        )
                      : null,
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final filter in ReportFilter.values)
                  ChoiceChip(
                    label: Text('${filter.label} (${all.where(filter.matches).length})'),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() {
                      _filter = filter;
                      _page = 0;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (snapshot.hasError)
              const FeedbackMessage.error('Could not load your reports. Pull down to try again.')
            else if (!snapshot.hasData)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else if (shown.isEmpty)
              Text(
                all.isEmpty ? 'You have not filed a report yet.' : 'No reports in this filter.',
                style: Theme.of(context).textTheme.bodyMedium,
              )
            else ...[
              for (final incident in page.items) ...[
                _HistoryCard(
                  incident: incident,
                  isUpdated: updatedIds.contains(incident.id),
                  onTap: widget.onOpenIncident == null
                      ? null
                      : () {
                          if (_localUpdatedIds.remove(incident.id)) {
                            _seenSignatures?[incident.id] = TabBadgeTracker.reportSignature(incident);
                            setState(() {});
                          }
                          widget.onOpenIncident!(incident);
                        },
                ),
                const SizedBox(height: 8),
              ],
              PaginationBar(page: page, onPageChanged: (next) => setState(() => _page = next)),
            ],
          ],
          ),
        );
        final tabs = _tabs;
        if (tabs == null) return myReports;
        return Column(
          children: [
            SubTabBar(
              controller: tabs,
              tabs: [
                (label: 'My reports', count: updatedIds.length, urgent: false),
                (label: 'Transparency', count: _logNewCount, urgent: false),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: tabs,
                children: [
                  myReports,
                  PullToRefresh(
                    onRefresh: _reload,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        TransparencySection(
                          key: const ValueKey('transparency'),
                          entries: _log,
                          counts: _logCounts!,
                          seenKeys: _logBaseline ?? _logSeenKeys,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static const _heading = TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 22);
}

class _GuestCard extends StatelessWidget {
  const _GuestCard({this.onSignIn});

  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.palette.sage,
        borderRadius: AppTheme.radiusLg,
        border: Border.all(color: context.palette.ink.withValues(alpha: 0.22)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Guest profile', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'Sign in with Google to become a Civic Scout: vote on hazards near you and file up to 10 reports a day. '
            'Your reports and points stay with you.',
          ),
          if (onSignIn != null) ...[
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: onSignIn,
              style: ElevatedButton.styleFrom(shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd)),
              icon: const GoogleLogo(size: 20),
              label: const Text('Sign in with Google'),
            ),
          ],
        ],
      ),
    );
  }
}

class _BadgePicker extends StatelessWidget {
  const _BadgePicker({required this.onPick});

  final ValueChanged<String> onPick;

  static const _descriptions = {
    'Roadway Watch': 'Potholes, sinkholes, and road obstructions',
    'Grid Guardian': 'Downed lines, exposed wiring, and streetlights',
    'Hydro Monitor': 'Flooding, clogged drains, and water main breaks',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.palette.sage,
        borderRadius: AppTheme.radiusLg,
        border: Border.all(color: context.palette.ink.withValues(alpha: 0.22)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Choose your focus badge', style: Theme.of(context).textTheme.titleMedium)),
              const CountBadge(key: ValueKey('focus-badge-reminder'), count: 1, semanticLabel: '1 action required'),
            ],
          ),
          const SizedBox(height: 8),
          for (final badge in LevelPolicy.focusBadges)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton(
                onPressed: () => onPick(badge),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.palette.ink,
                  side: BorderSide(color: context.palette.ink.withValues(alpha: 0.45), width: 1.2),
                  shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.all(12),
                ),
                child: Text('$badge: ${_descriptions[badge]}'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final progress = LevelPolicy.progress(profile);
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: context.palette.paper,
        borderRadius: AppTheme.radiusLg,
        border: Border.all(color: context.palette.ink.withValues(alpha: 0.3), width: 1.2),
      ),
      padding: const EdgeInsets.all(16),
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
                    Text('Level ${profile.tier}', style: textTheme.labelLarge),
                    Text(
                      profile.tierTitle,
                      style: TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 24, color: context.palette.ink),
                    ),
                    if (profile.focusBadge != null) Text(profile.focusBadge!, style: textTheme.bodySmall),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${profile.ctp}',
                    style: TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 32, color: context.palette.ink),
                  ),
                  Text('Trust points', style: textTheme.bodySmall),
                ],
              ),
            ],
          ),
          if (progress.target != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 8,
                child: LinearProgressIndicator(
                  value: progress.fraction,
                  backgroundColor: context.palette.sage,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text('${profile.ctp} / ${progress.target} to ${progress.nextTitle}', style: textTheme.bodySmall),
            if (progress.hint != null) Text(progress.hint!, style: textTheme.bodySmall),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              _Stat(label: 'Reports', value: '${profile.reportsTotal}'),
              _Stat(label: 'Resolved', value: '${profile.reportsResolved}'),
              _Stat(label: 'Accuracy', value: '${(profile.accuracy * 100).round()}%'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.incident, this.onTap, this.isUpdated = false});

  final Incident incident;
  final VoidCallback? onTap;
  final bool isUpdated;

  @override
  Widget build(BuildContext context) {
    final status = statusStyle(context, incident);
    final statusColor = statusTextColor(context, incident);
    final textTheme = Theme.of(context).textTheme;
    final created = incident.createdAt;
    final body = Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: riskColor(incident.riskLevel), width: 5)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (isUpdated)
                const FlatBadge.tinted(label: 'Updated', color: AppColors.riskLow),
              FlatBadge.tinted(label: status.label, color: statusColor),
              FlatBadge.tinted(
                label: '${incident.riskLevel} risk',
                color: riskColor(incident.riskLevel),
              ),
              if (incident.isVerified)
                const FlatBadge.tinted(label: 'Verified', color: AppColors.riskLow),
              if (!incident.aiProcessed)
                FlatBadge.tinted(label: 'Pending AI review', color: context.palette.ink),
            ],
          ),
          const SizedBox(height: 6),
          Text('${incident.category} · ${incident.reference}', style: textTheme.titleSmall),
          if (created != null) Text(formatPhilippineTime(created), style: textTheme.bodySmall),
          Text(incident.aiSummary, style: textTheme.bodyMedium),
          if (incident.assignedCrew != null && incident.assignedCrew!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Crew: ${incident.assignedCrew}', style: textTheme.bodySmall),
          ],
          if (incident.resolutionNote != null) ...[
            const SizedBox(height: 6),
            Text('City note: ${incident.resolutionNote}', style: textTheme.bodyMedium),
          ],
        ],
      ),
    );
    return Material(
      color: context.palette.paper,
      shape: RoundedRectangleBorder(
        borderRadius: AppTheme.radiusMd,
        side: BorderSide(color: context.palette.ink.withValues(alpha: 0.22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? body : InkWell(onTap: onTap, child: body),
    );
  }
}

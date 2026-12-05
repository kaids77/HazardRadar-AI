import 'package:flutter/material.dart';

import '../../models/user_profile.dart';
import '../../services/level_policy.dart';
import '../../theme/app_theme.dart';

/// The trust points bar, shown to every user at every level. It fills with a short
/// animation when points change, and a tap opens where the points came from and what
/// the next level needs.
class TrustPointsBar extends StatelessWidget {
  const TrustPointsBar({super.key, required this.profile, this.interactive = true});

  final UserProfile profile;

  /// False inside the details sheet itself, so a tap there does not open it again.
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final progress = LevelPolicy.progress(profile);
    final target = progress.target;
    final textTheme = Theme.of(context).textTheme;
    final primary = Theme.of(context).colorScheme.primary;
    final caption = target == null
        ? (profile.isStaff ? 'City staff level. Set by an admin.' : 'Highest citizen level reached.')
        : '${profile.ctp} / $target to ${progress.nextTitle} · ${target - profile.ctp > 0 ? '${target - profile.ctp} to go' : 'ready'}';
    return Semantics(
      button: true,
      label: 'Trust points: ${profile.ctp}. $caption.${interactive ? ' Tap for details.' : ''}',
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('trust-points-bar'),
        borderRadius: AppTheme.radiusMd,
        onTap: interactive ? () => showTrustPointsSheet(context, profile) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 10,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress.fraction),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      backgroundColor: context.palette.sage,
                      color: primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: Text(caption, style: textTheme.bodySmall)),
                  if (interactive) ...[
                    Text('Details', style: textTheme.labelSmall?.copyWith(color: context.palette.ink)),
                    Icon(Icons.chevron_right, size: 16, color: context.palette.ink),
                  ],
                ],
              ),
              if (progress.hint != null) Text(progress.hint!, style: textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the points came from. "Other" covers anything the two counted sources do not
/// explain (for example an admin adjustment), so the lines always add up to the total.
({int fromReports, int fromResolved, int other}) trustPointsBreakdown(UserProfile profile) {
  final fromReports = profile.reportsTotal * LevelPolicy.ctpPerReport;
  final fromResolved = profile.reportsResolved * LevelPolicy.ctpPerResolved;
  return (fromReports: fromReports, fromResolved: fromResolved, other: profile.ctp - fromReports - fromResolved);
}

Future<void> showTrustPointsSheet(BuildContext context, UserProfile profile) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _TrustPointsSheet(profile: profile),
  );
}

class _TrustPointsSheet extends StatelessWidget {
  const _TrustPointsSheet({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final parts = trustPointsBreakdown(profile);
    final levels = [
      (1, 'Commuter Observer', 'Where everyone starts.'),
      (2, 'Civic Scout', '${LevelPolicy.scoutCtp} points, or sign in with Google.'),
      (3, 'Neighborhood Sentinel', '${LevelPolicy.sentinelCtp} points and at least 85% of your reports resolved.'),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Trust points', style: TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 26, color: context.palette.ink)),
            const SizedBox(height: 12),
            TrustPointsBar(profile: profile, interactive: false),
            const SizedBox(height: 16),
            Text('Where your points come from', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            _Line(
              label: 'Reports filed: ${profile.reportsTotal} × ${LevelPolicy.ctpPerReport}',
              points: parts.fromReports,
            ),
            _Line(
              label: 'Reports resolved: ${profile.reportsResolved} × ${LevelPolicy.ctpPerResolved}',
              points: parts.fromResolved,
            ),
            if (parts.other != 0) _Line(label: 'Other adjustments', points: parts.other),
            Divider(color: context.palette.ink.withValues(alpha: 0.2)),
            _Line(label: 'Total', points: profile.ctp, bold: true),
            const SizedBox(height: 16),
            Text('Levels', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final (tier, title, needs) in levels)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      profile.tier >= tier ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 20,
                      color: profile.tier >= tier ? Theme.of(context).colorScheme.primary : context.palette.ink,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Level $tier · $title', style: textTheme.titleSmall),
                          Text(needs, style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (profile.isStaff)
              Text('Levels 4 and 5 are city staff roles, set by an admin.', style: textTheme.bodySmall),
            const SizedBox(height: 8),
            Text(
              'Earn ${LevelPolicy.ctpPerReport} points for each report, and ${LevelPolicy.ctpPerResolved} more '
              'when the city resolves it.',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.points, this.bold = false});

  final String label;
  final int points;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold ? Theme.of(context).textTheme.titleSmall : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(points > 0 && !bold ? '+$points' : '$points', style: style),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../models/incident.dart';
import '../../models/transparency_entry.dart';
import '../../models/user_profile.dart';
import '../../theme/app_theme.dart';

/// Tracks seen snapshots per tab so bottom navigation destinations and staff sub-tabs
/// can show a notification badge count whenever new reports, status updates, or account
/// reminders arrive.
class TabBadgeTracker {
  /// Signature of a report's state for the reporter's "My Reports" tab:
  /// changes whenever status, resolution note, assigned crew, or AI processing changes.
  static String reportSignature(Incident incident) =>
      '${incident.status}|${incident.resolutionNote ?? ''}|${incident.assignedCrew ?? ''}|${incident.aiProcessed}';

  /// Counts how many reports in [current] have changed status/details or are newly added
  /// compared to [seenSignatures]. Returns 0 before the baseline snapshot is recorded
  /// unless [includeUnpickedBadgeReminder] is true (e.g. a Level 3+ Sentinel who has not
  /// yet chosen a focus badge).
  static int myReportsBadgeCount(
    List<Incident> current, {
    required Map<String, String>? seenSignatures,
    required UserProfile profile,
  }) {
    final badgeReminder =
        (profile.tier >= UserProfile.tierSentinel && profile.focusBadge == null) ? 1 : 0;
    if (seenSignatures == null) return badgeReminder;
    var updates = 0;
    for (final incident in current) {
      final previous = seenSignatures[incident.id];
      if (previous != null && previous != reportSignature(incident)) {
        updates++;
      }
    }
    return updates + badgeReminder;
  }

  /// Records the current signatures of [incidents] as seen.
  static Map<String, String> snapshotReportSignatures(Iterable<Incident> incidents) => {
        for (final incident in incidents) incident.id: reportSignature(incident),
      };

  /// Counts unseen public incidents on the Radar tab compared to [seenIds].
  /// Returns 0 on the initial snapshot ([seenIds] == null).
  static int radarNewCount(List<Incident> current, {required Set<String>? seenIds}) {
    if (seenIds == null) return 0;
    var added = 0;
    for (final incident in current) {
      if (!seenIds.contains(incident.id)) added++;
    }
    return added;
  }

  /// Counts unseen transparency log entries compared to [seenKeys].
  /// Returns 0 on the initial snapshot ([seenKeys] == null).
  static int transparencyNewCount(
    List<TransparencyEntry> current, {
    required Set<String>? seenKeys,
  }) {
    if (seenKeys == null) return 0;
    var added = 0;
    for (final entry in current) {
      if (!seenKeys.contains(transparencyKey(entry))) added++;
    }
    return added;
  }

  static String transparencyKey(TransparencyEntry entry) => '${entry.incidentId}|${entry.kind}';

  /// Actionable reminder count for the Settings tab:
  /// - +1 when a signed-in account has not set a display name yet
  /// - +1 when the account has an active moderator warning, suspension, or ban
  static int settingsReminderCount(UserProfile profile, {required bool hasAccount}) {
    var count = 0;
    if (hasAccount && (profile.displayName == null || profile.displayName!.trim().isEmpty)) {
      count++;
    }
    if (profile.accountStatus != UserProfile.accountActive) {
      count++;
    }
    return count;
  }

  /// Actionable count for the Dispatch Queue sub-tab: open non-quarantined tickets.
  static int dispatchQueueCount(Iterable<Incident> incidents) {
    var count = 0;
    for (final incident in incidents) {
      if (!incident.isQuarantined &&
          (incident.status == Incident.statusActive || incident.status == Incident.statusInProgress)) {
        count++;
      }
    }
    return count;
  }

  /// High-risk active tickets in the Dispatch Queue.
  static int dispatchUrgentHighCount(Iterable<Incident> incidents) {
    var count = 0;
    for (final incident in incidents) {
      if (!incident.isQuarantined &&
          incident.status == Incident.statusActive &&
          incident.riskLevel == 'High') {
        count++;
      }
    }
    return count;
  }

  /// Actionable count for the Admin Users sub-tab: accounts that are WARNED, SUSPENDED, or BANNED.
  static int flaggedUsersCount(Iterable<UserProfile> users) {
    var count = 0;
    for (final user in users) {
      if (user.accountStatus != UserProfile.accountActive) count++;
    }
    return count;
  }
}

/// Formats a notification count for compact pill display (`1`..`99`, or `99+`).
String formatBadgeCount(int count) => count > 99 ? '99+' : '$count';

/// Flat poster notification count pill used on bottom navigation icons, TabBar tabs,
/// and section headers. Hidden when [count] <= 0.
class CountBadge extends StatelessWidget {
  const CountBadge({
    super.key,
    required this.count,
    this.urgent = false,
    this.semanticLabel,
  });

  final int count;

  /// When true, uses [AppColors.riskHigh] with dark text; otherwise uses the primary
  /// theme color.
  final bool urgent;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final bg = urgent ? AppColors.riskHigh : scheme.primary;
    final fg = urgent ? AppColors.onError : scheme.onPrimary;
    final pill = Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: context.palette.paper, width: 1.4),
      ),
      child: Text(
        formatBadgeCount(count),
        style: TextStyle(
          color: fg,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
    );
    if (semanticLabel == null) return pill;
    return Semantics(label: semanticLabel, child: pill);
  }
}

/// Wraps a [NavigationDestination] icon with a top-right [CountBadge] when [count] > 0.
class BadgedNavIcon extends StatelessWidget {
  const BadgedNavIcon({
    super.key,
    required this.icon,
    required this.count,
    this.urgent = false,
    this.semanticLabel,
  });

  final Widget icon;
  final int count;
  final bool urgent;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return icon;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          right: -10,
          top: -6,
          child: CountBadge(
            count: count,
            urgent: urgent,
            semanticLabel: semanticLabel,
          ),
        ),
      ],
    );
  }
}

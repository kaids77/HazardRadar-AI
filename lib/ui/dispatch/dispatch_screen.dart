import 'package:flutter/material.dart';

import '../../models/user_profile.dart';
import '../../services/avatar_repository.dart';
import '../../services/dispatch_repository.dart';
import '../../services/user_admin_repository.dart';
import '../common/sub_tab_bar.dart';
import 'dispatch_queue_screen.dart';

/// The staff tab. Dispatchers (Level 4) see the queue and [staffTabs]; admins also
/// see [adminTabs] (users, analytics).
class DispatchScreen extends StatelessWidget {
  const DispatchScreen({
    super.key,
    required this.profile,
    required this.dispatch,
    this.users,
    this.avatars,
    this.staffTabs = const [],
    this.adminTabs = const [],
    this.queueCount = 0,
    this.queueUrgent = false,
    this.tabCounts = const {},
    this.urgentTabs = const {},
  });

  final UserProfile profile;
  final DispatchRepository dispatch;

  /// Profiles for the "Reported by" line on tickets. Null shows the reporter's level only.
  final UserAdminRepository? users;
  final AvatarRepository? avatars;

  /// Extra (label, page) pairs shown to every staff member.
  final List<(String, Widget)> staffTabs;

  /// Extra (label, page) pairs shown only to admins.
  final List<(String, Widget)> adminTabs;

  /// Open ticket count for the Queue sub-tab.
  final int queueCount;

  /// True when the Queue has at least one active High-risk ticket.
  final bool queueUrgent;

  /// Badge counts by sub-tab label (e.g. `'Quarantine'`, `'Users'`, `'Analytics'`).
  final Map<String, int> tabCounts;

  /// Sub-tab labels whose badge should use urgent high-risk styling.
  final Set<String> urgentTabs;

  @override
  Widget build(BuildContext context) {
    final tabs = <(String, Widget)>[
      ('Queue', DispatchQueueScreen(profile: profile, dispatch: dispatch, users: users, avatars: avatars)),
      ...staffTabs,
      if (profile.isAdmin) ...adminTabs,
    ];
    if (tabs.length == 1) return tabs.single.$2;
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        children: [
          SubTabBar(
            tabs: [
              for (final (label, _) in tabs)
                (
                  label: label,
                  count: label == 'Queue' ? queueCount : (tabCounts[label] ?? 0),
                  urgent: label == 'Queue' ? queueUrgent : urgentTabs.contains(label),
                ),
            ],
          ),
          Expanded(child: TabBarView(children: [for (final (_, page) in tabs) page])),
        ],
      ),
    );
  }
}

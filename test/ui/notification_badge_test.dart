import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hazardradarai/models/incident.dart';
import 'package:hazardradarai/models/transparency_entry.dart';
import 'package:hazardradarai/models/user_profile.dart';
import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/common/notification_badge.dart';

Incident _inc(String id, {String status = 'ACTIVE', String risk = 'Medium', String? note, String? crew, bool ai = true, String visibility = 'PUBLIC'}) =>
    Incident(
      id: id,
      category: 'Pothole',
      riskLevel: risk,
      aiSummary: 'Summary',
      latitude: 10.3,
      longitude: 123.9,
      netVotes: 0,
      status: status,
      resolutionNote: note,
      assignedCrew: crew,
      aiProcessed: ai,
      visibility: visibility,
    );

void main() {
  group('TabBadgeTracker', () {
    test('radarNewCount returns 0 on initial load and counts unseen incidents afterwards', () {
      final list = [_inc('a'), _inc('b')];
      expect(TabBadgeTracker.radarNewCount(list, seenIds: null), 0);
      expect(TabBadgeTracker.radarNewCount(list, seenIds: {'a'}), 1);
      expect(TabBadgeTracker.radarNewCount(list, seenIds: {'a', 'b'}), 0);
    });

    test('myReportsBadgeCount detects status changes and Sentinel focus badge reminder', () {
      const scout = UserProfile(uid: 'u', role: 'CITIZEN', tier: 2, accountStatus: 'ACTIVE');
      const sentinelNoBadge = UserProfile(uid: 'u', role: 'VERIFIER', tier: 3, accountStatus: 'ACTIVE');
      final initial = [_inc('r1', status: 'ACTIVE'), _inc('r2', status: 'ACTIVE')];
      final seen = TabBadgeTracker.snapshotReportSignatures(initial);

      expect(TabBadgeTracker.myReportsBadgeCount(initial, seenSignatures: null, profile: scout), 0);
      expect(TabBadgeTracker.myReportsBadgeCount(initial, seenSignatures: null, profile: sentinelNoBadge), 1);

      final updated = [_inc('r1', status: 'IN_PROGRESS', crew: 'Crew A'), _inc('r2', status: 'RESOLVED', note: 'Fixed')];
      expect(TabBadgeTracker.myReportsBadgeCount(updated, seenSignatures: seen, profile: scout), 2);
      expect(TabBadgeTracker.myReportsBadgeCount(updated, seenSignatures: seen, profile: sentinelNoBadge), 3);
    });

    test('settingsReminderCount counts missing display name and non-active account status', () {
      const guest = UserProfile(uid: 'g', role: 'CITIZEN', tier: 1, accountStatus: 'ACTIVE');
      const unnamedScout = UserProfile(uid: 'u', role: 'CITIZEN', tier: 2, accountStatus: 'ACTIVE');
      const warnedNamed = UserProfile(uid: 'u', role: 'CITIZEN', tier: 2, accountStatus: 'WARNED', displayName: 'Ana');
      const warnedUnnamed = UserProfile(uid: 'u', role: 'CITIZEN', tier: 2, accountStatus: 'WARNED');

      expect(TabBadgeTracker.settingsReminderCount(guest, hasAccount: false), 0);
      expect(TabBadgeTracker.settingsReminderCount(unnamedScout, hasAccount: true), 1);
      expect(TabBadgeTracker.settingsReminderCount(warnedNamed, hasAccount: true), 1);
      expect(TabBadgeTracker.settingsReminderCount(warnedUnnamed, hasAccount: true), 2);
    });

    test('dispatchQueueCount, dispatchUrgentHighCount, and flaggedUsersCount tally actionable staff items', () {
      final tickets = [
        _inc('1', status: 'ACTIVE', risk: 'High'),
        _inc('2', status: 'IN_PROGRESS', risk: 'Medium'),
        _inc('3', status: 'ACTIVE', risk: 'High', visibility: 'QUARANTINED'),
      ];
      expect(TabBadgeTracker.dispatchQueueCount(tickets), 2);
      expect(TabBadgeTracker.dispatchUrgentHighCount(tickets), 1);

      const users = [
        UserProfile(uid: '1', role: 'CITIZEN', tier: 2, accountStatus: 'ACTIVE'),
        UserProfile(uid: '2', role: 'CITIZEN', tier: 2, accountStatus: 'WARNED'),
        UserProfile(uid: '3', role: 'CITIZEN', tier: 2, accountStatus: 'SUSPENDED'),
      ];
      expect(TabBadgeTracker.flaggedUsersCount(users), 2);
    });

    test('transparencyNewCount counts unseen log entries after baseline', () {
      const e1 = TransparencyEntry(incidentId: 'a', category: 'Pothole', riskLevel: 'Low', kind: 'RESOLVED');
      const e2 = TransparencyEntry(incidentId: 'b', category: 'Pothole', riskLevel: 'High', kind: 'QUARANTINED');
      expect(TabBadgeTracker.transparencyNewCount([e1], seenKeys: null), 0);
      expect(
        TabBadgeTracker.transparencyNewCount([e1, e2], seenKeys: {TabBadgeTracker.transparencyKey(e1)}),
        1,
      );
    });
  });

  testWidgets('CountBadge and BadgedNavIcon hide when count is 0 and cap at 99+', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              CountBadge(count: 0),
              CountBadge(count: 4),
              BadgedNavIcon(icon: Icon(Icons.radar), count: 120, urgent: true),
            ],
          ),
        ),
      ),
    );
    expect(find.text('0'), findsNothing);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hazardradarai/models/incident.dart';
import 'package:hazardradarai/models/transparency_entry.dart';
import 'package:hazardradarai/models/user_profile.dart';
import 'package:hazardradarai/services/my_reports_repository.dart';
import 'package:hazardradarai/services/transparency_repository.dart';
import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/reports/my_reports_screen.dart';

class _Mine implements MyReportsRepository {
  @override
  Stream<List<Incident>> watchMine(String uid, {int limit = 50}) => Stream.value(const []);
}

class _Log implements TransparencyRepository {
  final controller = StreamController<List<TransparencyEntry>>.broadcast();

  @override
  Stream<List<TransparencyEntry>> watchRecent({int limit = 30}) => controller.stream;

  @override
  Future<({int resolved, int quarantined})> counts() async => (resolved: 2, quarantined: 0);
}

const _old = TransparencyEntry(incidentId: 'old1', category: 'Pothole', riskLevel: 'Low', kind: 'RESOLVED');
const _fresh = TransparencyEntry(incidentId: 'new1', category: 'Flooding', riskLevel: 'High', kind: 'RESOLVED');
const _profile = UserProfile(uid: 'u', role: 'CITIZEN', tier: 2, accountStatus: 'ACTIVE');

void main() {
  testWidgets('My Reports splits into two tabs; new transparency entries badge the tab until it is opened',
      (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final log = _Log();
    addTearDown(log.controller.close);
    final reported = <int>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MyReportsScreen(
            profile: _profile,
            reports: _Mine(),
            transparency: log,
            onTransparencyNewCount: reported.add,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('My reports'), findsWidgets);
    expect(find.text('Transparency'), findsOneWidget);

    // The first list is the baseline: no badge.
    log.controller.add(const [_old]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('subtab-badge-Transparency')), findsNothing);

    // A new entry arrives while the user is on My reports.
    log.controller.add(const [_fresh, _old]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('subtab-badge-Transparency')), findsOneWidget);
    expect(reported.last, 1);

    // Opening the tab clears the badge and marks the new entry in the list.
    await tester.tap(find.text('Transparency'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('subtab-badge-Transparency')), findsNothing);
    expect(reported.last, 0);
    expect(find.text('Report transparency'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
  });
}

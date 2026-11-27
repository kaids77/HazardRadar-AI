import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hazardradarai/models/transparency_entry.dart';
import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/reports/transparency_section.dart';

final _entries = [
  TransparencyEntry(
    incidentId: 'abc123zz',
    category: 'Pothole',
    riskLevel: 'Medium',
    kind: TransparencyEntry.kindResolved,
    crew: 'DPWH Patch Crew 4',
    resolutionNote: 'Patched by City Engineering Team B',
    reporterName: 'Bob Santos',
    at: DateTime.utc(2026, 11, 20, 1),
  ),
  const TransparencyEntry(
    incidentId: 'def456zz',
    category: 'Other',
    riskLevel: 'Low',
    kind: TransparencyEntry.kindQuarantined,
    reason: TransparencyEntry.reasonCommunityVotes,
  ),
  const TransparencyEntry(
    incidentId: 'ghi789zz',
    category: 'Electrical',
    riskLevel: 'High',
    kind: TransparencyEntry.kindPurged,
  ),
];

Future<void> _pump(WidgetTester tester, List<TransparencyEntry> entries) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: TransparencySection(
            entries: Stream.value(entries),
            counts: Future.value((resolved: 12, quarantined: 3)),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows resolved reports with the crew and note, and quarantined reports with the reason',
      (tester) async {
    await _pump(tester, _entries);

    expect(find.text('Report transparency'), findsOneWidget);
    expect(find.text('Resolved (12)'), findsOneWidget);
    expect(find.text('Quarantined (3)'), findsOneWidget);
    expect(find.text('Crew: DPWH Patch Crew 4'), findsOneWidget);
    expect(find.text('City note: Patched by City Engineering Team B'), findsOneWidget);
    expect(find.text('Community votes: marked fixed or fake'), findsOneWidget);
    expect(find.text('Removed as spam'), findsOneWidget);
    expect(find.text('Pothole · HZD-ABC123'), findsOneWidget);
    // Only the resolved entry, whose reporter opted in, shows a name.
    expect(find.text('Reported by Bob Santos'), findsOneWidget);
    expect(find.textContaining('Reported by'), findsOneWidget);
  });

  testWidgets('the chips filter resolved and moderated entries', (tester) async {
    await _pump(tester, _entries);

    await tester.tap(find.text('Resolved (12)'));
    await tester.pumpAndSettle();
    expect(find.text('Crew: DPWH Patch Crew 4'), findsOneWidget);
    expect(find.text('Community votes: marked fixed or fake'), findsNothing);

    await tester.tap(find.text('Quarantined (3)'));
    await tester.pumpAndSettle();
    expect(find.text('Crew: DPWH Patch Crew 4'), findsNothing);
    expect(find.text('Removed as spam'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('transparency-search')), 'Bob Santos');
    await tester.pumpAndSettle();
    expect(find.text('Pothole · HZD-ABC123'), findsOneWidget);
    expect(find.text('Removed as spam'), findsNothing);

    await tester.tap(find.byTooltip('Clear transparency search'));
    await tester.pumpAndSettle();
    expect(find.text('Removed as spam'), findsOneWidget);
  });

  testWidgets('an empty log says so', (tester) async {
    await _pump(tester, const []);
    expect(find.text('No resolved or quarantined reports yet.'), findsOneWidget);
  });

  testWidgets('paginates transparency entries 5 per page', (tester) async {
    final many = [
      for (var i = 1; i <= 6; i++)
        TransparencyEntry(
          incidentId: 'log00$i',
          category: 'Pothole',
          riskLevel: 'Medium',
          kind: TransparencyEntry.kindResolved,
          reporterName: 'Charlie M',
        ),
    ];
    await _pump(tester, many);

    expect(find.text('Page 1 of 2 (1–5 of 6)'), findsOneWidget);
    expect(find.text('Pothole · HZD-LOG001'), findsOneWidget);
    expect(find.text('Pothole · HZD-LOG006'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('Page 2 of 2 (6–6 of 6)'), findsOneWidget);
    expect(find.text('Pothole · HZD-LOG001'), findsNothing);
    expect(find.text('Pothole · HZD-LOG006'), findsOneWidget);
    expect(find.text('Reported by Charlie M'), findsOneWidget);
  });

  testWidgets('highlights newly arrived transparency entries with a New badge and count', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = StreamController<List<TransparencyEntry>>();
    addTearDown(controller.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TransparencySection(
              entries: controller.stream,
              counts: Future.value((resolved: 1, quarantined: 0)),
            ),
          ),
        ),
      ),
    );

    controller.add([_entries.first]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transparency-new-badge')), findsNothing);

    controller.add([_entries.first, _entries[1]]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transparency-new-badge')), findsOneWidget);
    expect(find.text('1 new transparency update'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
  });
}

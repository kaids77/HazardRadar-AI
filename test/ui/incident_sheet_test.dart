import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:hazardradarai/models/incident.dart';
import 'package:hazardradarai/models/user_profile.dart';
import 'package:hazardradarai/services/incident_repository.dart';
import 'package:hazardradarai/services/location_service.dart';
import 'package:hazardradarai/services/session_service.dart';
import 'package:hazardradarai/services/vote_policy.dart';
import 'package:hazardradarai/services/vote_repository.dart';
import 'package:hazardradarai/ui/account/account_sheet.dart';
import 'package:hazardradarai/ui/common/feedback.dart';
import 'package:hazardradarai/ui/map/incident_sheet.dart';

import '../services/session_service_test.dart';

const _incident = Incident(
  id: 'inc-1',
  category: 'Electrical',
  riskLevel: 'High',
  aiSummary: 'Sparking wire near the walkway.',
  recommendedAction: 'Keep clear.',
  latitude: 10.3236,
  longitude: 123.9322,
  netVotes: 3,
  reporterUid: 'reporter',
  note: 'Wire is sparking on the pole.',
  reporterTier: 2,
);

/// Same report with no votes yet, for the verified and quarantined outcome tests.
const _unverified = Incident(
  id: 'inc-2',
  category: 'Pothole',
  riskLevel: 'Medium',
  aiSummary: 'Deep pothole in the right lane.',
  latitude: 10.3236,
  longitude: 123.9322,
  netVotes: 0,
  reporterUid: 'reporter',
);

// 1x1 transparent PNG for testing full-screen photo preview.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _Incidents implements IncidentRepository {
  _Incidents([this.photo]);

  final Uint8List? photo;

  @override
  Stream<List<Incident>> watchActivePublic({int limit = 150}) => const Stream.empty();

  @override
  Future<Uint8List?> loadPhoto(String incidentId) async => photo;
}

class _Votes implements VoteRepository {
  final cast_ = <int>[];
  bool alreadyVoted = false;

  /// The report's net votes before this user's vote, as the server would see it.
  int startingNet = 0;

  @override
  Future<int> cast({required String incidentId, required String uid, required int value}) async {
    if (alreadyVoted) throw const AlreadyVotedException();
    cast_.add(value);
    return startingNet + value;
  }

  final flagged = <String>[];

  @override
  Future<void> flag({required String incidentId, required String uid}) async => flagged.add(incidentId);
}

class _Location implements LocationProvider {
  _Location(this.position);

  final LatLng? position;

  @override
  Future<LatLng> currentOrFallback() async => position ?? GeolocatorLocationService.fallbackCenter;

  @override
  Future<LatLng?> current() async => position;

  @override
  Future<LocationFix?> currentFix() async => position == null ? null : LocationFix(position!);

  @override
  Stream<LocationFix> watchFix() => const Stream.empty();
}

UserProfile _profile(int tier, {String uid = 'me'}) =>
    UserProfile(uid: uid, role: 'CITIZEN', tier: tier, accountStatus: 'ACTIVE');

Future<_Votes> _open(
  WidgetTester tester, {
  required int tier,
  LatLng? position = const LatLng(10.3236, 123.9322),
  String uid = 'me',
  bool alreadyVoted = false,
  int startingNet = 0,
  Future<UserProfile?> Function()? onUpgrade,
  Incident incident = _incident,
  bool autoLoadPhoto = true,
  String role = 'CITIZEN',
  Uint8List? photo,
}) async {
  // The full sheet is tall; a tall test screen keeps every control built and tappable.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final votes = _Votes()
    ..alreadyVoted = alreadyVoted
    ..startingNet = startingNet;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: IncidentSheet(
          incident: incident,
          profile: UserProfile(uid: uid, role: role, tier: tier, accountStatus: 'ACTIVE'),
          incidents: _Incidents(photo),
          votes: votes,
          location: _Location(position),
          onUpgrade: onUpgrade,
          autoLoadPhoto: autoLoadPhoto,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return votes;
}

void main() {
  testWidgets('shows evidence details, the tally, and an unavailable photo notice', (tester) async {
    await _open(tester, tier: 2);

    expect(find.text('Visual evidence unavailable'), findsOneWidget);
    expect(find.text('"Wire is sparking on the pole."'), findsOneWidget);
    expect(find.text('Reported by a Civic Scout'), findsOneWidget);
    expect(find.textContaining('+3 points · Verified by the community'), findsOneWidget);
    expect(find.textContaining('HZD-INC-1 · Active'), findsOneWidget);
  });

  testWidgets('with data saver the photo waits for a tap', (tester) async {
    await _open(tester, tier: 2, autoLoadPhoto: false);
    expect(find.text('Load photo'), findsOneWidget);
    await tester.tap(find.text('Load photo'));
    await tester.pumpAndSettle();
    expect(find.text('Visual evidence unavailable'), findsOneWidget);
  });

  testWidgets('tapping the evidence photo opens the full-screen viewer and copy reference copies the ID',
      (tester) async {
    await _open(tester, tier: 2, photo: _png);

    await tester.tap(find.byTooltip('Copy reference'));
    await tester.pumpAndSettle();
    expect(find.text('Copied HZD-INC-1.'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('View full-screen photo'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Close photo'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('a Sentinel flags someone else\'s report after confirming', (tester) async {
    final votes = await _open(tester, tier: 3, role: 'VERIFIER');

    await tester.tap(find.text('Flag as spam or duplicate (Sentinel)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flag'));
    await tester.pumpAndSettle();

    expect(votes.flagged, ['inc-1']);
    expect(find.text('Report flagged. It is hidden from the map.'), findsOneWidget);
  });

  testWidgets('scouts cannot flag', (tester) async {
    await _open(tester, tier: 2);
    expect(find.text('Flag as spam or duplicate (Sentinel)'), findsNothing);
  });

  testWidgets('a quarantined report shows the disputed warning and disables voting', (tester) async {
    final votes = await _open(
      tester,
      tier: 2,
      incident: const Incident(
        id: 'q1',
        category: 'Other',
        riskLevel: 'Low',
        aiSummary: 'Shoe photo.',
        latitude: 10.3236,
        longitude: 123.9322,
        netVotes: -3,
        reporterUid: 'reporter',
        visibility: 'QUARANTINED',
      ),
    );

    expect(find.text('Community disputed report'), findsOneWidget);
    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();
    expect(votes.cast_, isEmpty);
  });

  testWidgets('a guest who upgrades has the vote cast exactly once with the new weight', (tester) async {
    var prompts = 0;
    final votes = await _open(
      tester,
      tier: 1,
      onUpgrade: () async {
        prompts++;
        return _profile(2, uid: 'linked');
      },
    );

    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();

    expect(prompts, 1);
    expect(votes.cast_, [1]);
    expect(find.text('Vote recorded.'), findsOneWidget);
  });

  testWidgets('a guest who stays a guest casts nothing', (tester) async {
    final votes = await _open(tester, tier: 1, onUpgrade: () async => null);

    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();

    expect(votes.cast_, isEmpty);
    expect(find.text('Vote recorded.'), findsNothing);
  });

  testWidgets('the guest prompt shows the reason and can be dismissed', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSheet(
            profile: _profile(1),
            session: SessionService(auth: FakeAuthService('me'), profiles: FakeProfileRepository()),
            reason: UpgradeReason.vote,
          ),
        ),
      ),
    );
    expect(find.textContaining('Voting needs a linked Google account'), findsOneWidget);
    expect(find.text('Continue as guest'), findsOneWidget);
  });

  testWidgets('an upgraded user still cannot vote on their own report', (tester) async {
    final votes = await _open(tester, tier: 1, onUpgrade: () async => _profile(2, uid: 'reporter'));

    await tester.tap(find.text('Fixed or fake'));
    await tester.pumpAndSettle();

    expect(votes.cast_, isEmpty);
    expect(find.text('You cannot vote on your own report.'), findsOneWidget);
  });

  testWidgets('shows the summary, verified badge, and distance', (tester) async {
    await _open(tester, tier: 2);

    expect(find.text('Electrical'), findsOneWidget);
    expect(find.text('Sparking wire near the walkway.'), findsOneWidget);
    expect(find.text('Verified hazard'), findsOneWidget);
    expect(find.text('0 m away'), findsOneWidget);
  });

  testWidgets('the report date sits under the title, not in the details line', (tester) async {
    await _open(
      tester,
      tier: 2,
      incident: Incident(
        id: 'inc-3',
        category: 'Electrical',
        riskLevel: 'High',
        aiSummary: 'Exposed live wires.',
        latitude: 10.3236,
        longitude: 123.9322,
        netVotes: 0,
        reporterUid: 'reporter',
        // 10:36 in Philippine time (UTC+8).
        createdAt: DateTime.utc(2026, 11, 23, 2, 36),
        photoBytes: 109 * 1024,
      ),
    );

    expect(find.text('0 m away'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('incident-reported-at'))).data,
      ' · Reported 23 Nov 2026 10:36 PHT',
    );
    expect(find.text('10.32360, 123.93220 · 109 KB photo'), findsOneWidget);
  });

  testWidgets('a tier 2 user votes with weight 1', (tester) async {
    final votes = await _open(tester, tier: 2);

    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();

    expect(votes.cast_, [1]);
    expect(find.text('Vote recorded.'), findsOneWidget);
  });

  testWidgets('the vote that reaches +3 shows the verified outcome in green', (tester) async {
    await _open(tester, tier: 2, incident: _unverified, startingNet: 2);
    expect(find.text('Verified hazard'), findsNothing);

    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();

    expect(find.text(VoteOutcomes.message(VoteOutcome.verified)), findsOneWidget);
    expect(tester.widget<FeedbackMessage>(find.byType(FeedbackMessage)).tone, FeedbackTone.success);
    expect(find.text('Verified hazard'), findsOneWidget);
    expect(find.textContaining('+3 points · Verified by the community'), findsOneWidget);
  });

  testWidgets('the vote that reaches -3 explains the quarantine and locks the sheet', (tester) async {
    await _open(tester, tier: 2, incident: _unverified, startingNet: -2);

    await tester.tap(find.text('Fixed or fake'));
    await tester.pumpAndSettle();

    expect(find.text(VoteOutcomes.message(VoteOutcome.quarantined)), findsOneWidget);
    expect(tester.widget<FeedbackMessage>(find.byType(FeedbackMessage)).tone, FeedbackTone.success);
    expect(find.text('Verified hazard'), findsNothing);
    expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Still here')).onPressed, isNull);
  });

  test('vote outcomes follow the +3 and -3 thresholds', () {
    expect(VoteOutcomes.of(3), VoteOutcome.verified);
    expect(VoteOutcomes.of(2), VoteOutcome.recorded);
    expect(VoteOutcomes.of(-2), VoteOutcome.recorded);
    expect(VoteOutcomes.of(-3), VoteOutcome.quarantined);
  });

  testWidgets('a tier 3 user casts a double negative vote', (tester) async {
    final votes = await _open(tester, tier: 3);

    await tester.tap(find.text('Fixed or fake'));
    await tester.pumpAndSettle();

    expect(votes.cast_, [-2]);
  });

  testWidgets('guests are told to sign in and nothing is sent', (tester) async {
    final votes = await _open(tester, tier: 1);

    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in with Google to vote on hazards.'), findsOneWidget);
    expect(votes.cast_, isEmpty);
  });

  testWidgets('voting is blocked beyond 200 m', (tester) async {
    final votes = await _open(tester, tier: 2, position: const LatLng(10.3336, 123.9322));

    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();

    expect(find.text('Voting opens within 200 m of the hazard.'), findsOneWidget);
    expect(votes.cast_, isEmpty);
  });

  testWidgets('shows a notice when the user already voted', (tester) async {
    await _open(tester, tier: 2, alreadyVoted: true);

    await tester.tap(find.text('Still here'));
    await tester.pumpAndSettle();

    expect(find.text('You already voted on this report.'), findsOneWidget);
  });
}

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:hazardradarai/geo/philippine_day.dart';
import 'package:hazardradarai/models/incident.dart';
import 'package:hazardradarai/models/report.dart';
import 'package:hazardradarai/models/user_profile.dart';
import 'package:hazardradarai/services/app_settings.dart';
import 'package:hazardradarai/services/auth_service.dart';
import 'package:hazardradarai/services/dispatch_repository.dart';
import 'package:hazardradarai/services/incident_repository.dart';
import 'package:hazardradarai/services/location_service.dart';
import 'package:hazardradarai/services/moderation_repository.dart';
import 'package:hazardradarai/services/my_reports_repository.dart';
import 'package:hazardradarai/services/photo_service.dart';
import 'package:hazardradarai/services/profile_repository.dart';
import 'package:hazardradarai/services/report_repository.dart';
import 'package:hazardradarai/services/report_service.dart';
import 'package:hazardradarai/services/session_service.dart';
import 'package:hazardradarai/services/triage_service.dart';
import 'package:hazardradarai/services/user_admin_repository.dart';
import 'package:hazardradarai/services/vote_repository.dart';
import 'package:hazardradarai/ui/home/home_screen.dart';
import 'package:hazardradarai/ui/home/home_services.dart';

class _OkAuth implements AuthService {
  @override
  Future<String> ensureSignedIn() async => 'uid-abc';
}

class _FailingAuth implements AuthService {
  @override
  Future<String> ensureSignedIn() async => throw StateError('offline');
}

class _ProfileRepo implements ProfileRepository {
  _ProfileRepo([this.profile]);

  final UserProfile Function(String uid)? profile;

  @override
  Future<UserProfile> getOrCreateProfile(String uid) async =>
      profile?.call(uid) ??
      UserProfile(
        uid: uid,
        role: 'CITIZEN',
        tier: 1,
        accountStatus: 'ACTIVE',
      );

  @override
  Future<UserProfile> upgradeToCivicScout(String uid) async => UserProfile(
        uid: uid,
        role: 'CITIZEN',
        tier: 2,
        accountStatus: 'ACTIVE',
      );

  @override
  Future<UserProfile> applyEarnedLevel(String uid) => getOrCreateProfile(uid);

  @override
  Future<void> setFocusBadge(String uid, String badge) async {}

  @override
  Future<void> setDisplayName(String uid, String name) async {}

  @override
  Future<void> setCreditName(String uid, bool value) async {}

  @override
  Future<void> acceptLegal(String uid) async {}

  @override
  Stream<UserProfile> watchProfile(String uid) => const Stream.empty();
}

class _NoIncidents implements IncidentRepository {
  @override
  Stream<List<Incident>> watchActivePublic({int limit = 150}) =>
      Stream.value(const <Incident>[]);

  @override
  Future<Uint8List?> loadPhoto(String incidentId) async => null;
}

class _NoVotes implements VoteRepository {
  @override
  Future<int> cast({required String incidentId, required String uid, required int value}) async => value;

  @override
  Future<void> flag({required String incidentId, required String uid}) async {}
}

class _FixedLocation implements LocationProvider {
  @override
  Future<LatLng> currentOrFallback() async => GeolocatorLocationService.fallbackCenter;

  @override
  Future<LatLng?> current() async => GeolocatorLocationService.fallbackCenter;

  @override
  Future<LocationFix?> currentFix() async => const LocationFix(GeolocatorLocationService.fallbackCenter);

  @override
  Stream<LocationFix> watchFix() => const Stream.empty();
}

class _NoPhotos implements PhotoCapture {
  @override
  Future<CompressedPhoto?> takePhoto() async => null;
}

class _NoRepo implements ReportRepository {
  @override
  Future<String> create(NewReport report) async => 'id';
}

class _MyReports implements MyReportsRepository {
  @override
  Stream<List<Incident>> watchMine(String uid, {int limit = 50}) => Stream.value(const <Incident>[]);
}

class _StreamIncidents implements IncidentRepository {
  final controller = StreamController<List<Incident>>.broadcast();

  @override
  Stream<List<Incident>> watchActivePublic({int limit = 150}) => controller.stream;

  @override
  Future<Uint8List?> loadPhoto(String incidentId) async => null;
}

class _StreamMyReports implements MyReportsRepository {
  final controller = StreamController<List<Incident>>.broadcast();

  @override
  Stream<List<Incident>> watchMine(String uid, {int limit = 50}) => controller.stream;
}

class _FakeDispatch implements DispatchRepository {
  _FakeDispatch(this.queue);

  final List<Incident> queue;

  @override
  Stream<List<Incident>> watchQueue({int limit = 300}) => Stream.value(queue);

  @override
  Future<({int resolved, int quarantined})> closedCounts() async => (resolved: 0, quarantined: 0);

  @override
  Future<void> startWork(Incident incident, {String? crew}) async {}

  @override
  Future<void> resolve(Incident incident, {required String note, required String staffUid}) async {}

  @override
  Future<void> setCrew(Incident incident, String crew) async {}

  @override
  Future<void> overrideTriage(Incident incident, {required String category, required String riskLevel}) async {}
}

class _FakeModeration implements ModerationRepository {
  _FakeModeration(this.quarantined);

  final List<Incident> quarantined;

  @override
  Stream<List<Incident>> watchQuarantined({int limit = 100}) => Stream.value(quarantined);

  @override
  Future<void> restore(Incident incident) async {}

  @override
  Future<int> purge(Incident incident) async => 0;

  @override
  Future<StorageEstimate> storage() async =>
      StorageEstimate.compute(photoBytesSum: 0, withBytes: 0, total: 0);
}

class _FakeUserAdmin implements UserAdminRepository {
  _FakeUserAdmin(this.users);

  final List<UserProfile> users;

  @override
  Stream<List<UserProfile>> watchUsers({int limit = 200}) => Stream.value(users);

  @override
  Future<void> setRole(String uid, RoleOption option) async {}

  @override
  Future<void> setStatus(String uid, String status, {DateTime? until}) async {}

  @override
  Future<void> setRateLimitOverride(String uid, bool value) async {}

  @override
  Future<int> quarantinedReports(String uid) async => 0;
}

Widget _app(
  SessionService session, {
  IncidentRepository? incidents,
  MyReportsRepository? myReports,
  DispatchRepository? dispatch,
  ModerationRepository? moderation,
  UserAdminRepository? userAdmin,
}) =>
    MaterialApp(
      home: HomeScreen(
        services: HomeServices(
          session: session,
          incidents: incidents ?? _NoIncidents(),
          location: _FixedLocation(),
          reports: ReportService(
            auth: _OkAuth(),
            triage: const KeywordTriageService(),
            repository: _NoRepo(),
          ),
          photos: _NoPhotos(),
          votes: _NoVotes(),
          myReports: myReports ?? _MyReports(),
          settings: AppSettings(MemorySettingsStore()),
          dispatch: dispatch,
          moderation: moderation,
          userAdmin: userAdmin,
        ),
      ),
    );

void main() {
  testWidgets('shows a loading indicator, then the account avatar in the app bar', (tester) async {
    final session = SessionService(auth: _OkAuth(), profiles: _ProfileRepo());
    await tester.pumpWidget(_app(session));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump();
    await tester.pump();

    expect(find.bySemanticsLabel('Account: Guest'), findsOneWidget);
    expect(find.text('Report hazard'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('shows a retry action when sign-in fails', (tester) async {
    final session = SessionService(auth: _FailingAuth(), profiles: _ProfileRepo());
    await tester.pumpWidget(_app(session));
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('Could not connect'), findsOneWidget);
  });

  testWidgets('a guest at the daily limit is offered Google sign-in instead of the camera', (tester) async {
    final session = SessionService(
      auth: _OkAuth(),
      profiles: _ProfileRepo(
        (uid) => UserProfile(
          uid: uid,
          role: 'CITIZEN',
          tier: 1,
          accountStatus: 'ACTIVE',
          reportDay: philippineDay(DateTime.now()),
          reportCount: 3,
        ),
      ),
    );
    await tester.pumpWidget(_app(session));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Report hazard'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.textContaining('Guests can file 3 reports a day'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Send report'), findsNothing);
  });

  testWidgets('a warned account sees the moderator warning and can close it with the X button', (tester) async {
    final session = SessionService(
      auth: _OkAuth(),
      profiles: _ProfileRepo((uid) => UserProfile(uid: uid, role: 'CITIZEN', tier: 2, accountStatus: 'WARNED')),
    );
    await tester.pumpWidget(_app(session));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('warning from a moderator'), findsOneWidget);
    // Warned account also shows a reminder badge on Settings and the AppBar avatar.
    expect(find.descendant(of: find.byKey(const ValueKey('nav-badge-settings')), matching: find.text('1')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('appbar-account-badge')), matching: find.text('1')), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss warning'));
    await tester.pump();
    expect(find.textContaining('warning from a moderator'), findsNothing);
  });

  testWidgets('Radar tab shows unread notification count when new hazards arrive while on another tab and clears on return',
      (tester) async {
    final incidents = _StreamIncidents();
    final session = SessionService(auth: _OkAuth(), profiles: _ProfileRepo());
    await tester.pumpWidget(_app(session, incidents: incidents));
    await tester.pump();
    await tester.pump();

    const first = Incident(
      id: 'h1',
      category: 'Pothole',
      riskLevel: 'Low',
      aiSummary: 's',
      latitude: 10.3236,
      longitude: 123.9322,
      netVotes: 0,
    );
    incidents.controller.add(const [first]);
    await tester.pump();

    // Switch to My Reports tab.
    await tester.tap(find.text('My Reports'));
    await tester.pump();

    // Two new hazards arrive while the user is on My Reports.
    const second = Incident(
      id: 'h2',
      category: 'Electrical',
      riskLevel: 'High',
      aiSummary: 's',
      latitude: 10.3236,
      longitude: 123.9322,
      netVotes: 0,
    );
    const third = Incident(
      id: 'h3',
      category: 'Flooding',
      riskLevel: 'Medium',
      aiSummary: 's',
      latitude: 10.3236,
      longitude: 123.9322,
      netVotes: 0,
    );
    incidents.controller.add(const [first, second, third]);
    await tester.pump();

    expect(find.descendant(of: find.byKey(const ValueKey('nav-badge-radar')), matching: find.text('2')), findsOneWidget);

    // Returning to Radar clears the unread count badge.
    await tester.tap(find.text('Radar'));
    await tester.pump();
    expect(find.descendant(of: find.byKey(const ValueKey('nav-badge-radar')), matching: find.text('2')), findsNothing);
  });

  testWidgets('My Reports tab shows notification count when a report changes status or a Sentinel needs a focus badge',
      (tester) async {
    final mine = _StreamMyReports();
    final session = SessionService(
      auth: _OkAuth(),
      profiles: _ProfileRepo((uid) => UserProfile(uid: uid, role: 'VERIFIER', tier: 3, accountStatus: 'ACTIVE', ctp: 260)),
    );
    await tester.pumpWidget(_app(session, myReports: mine));
    await tester.pump();
    await tester.pump();

    // Sentinel without a focus badge starts with a reminder count of 1.
    expect(find.descendant(of: find.byKey(const ValueKey('nav-badge-my-reports')), matching: find.text('1')), findsOneWidget);

    const active = Incident(
      id: 'm1',
      category: 'Pothole',
      riskLevel: 'Medium',
      aiSummary: 's',
      latitude: 10.3236,
      longitude: 123.9322,
      netVotes: 0,
      status: 'ACTIVE',
    );
    mine.controller.add(const [active]);
    await tester.pump();
    expect(find.descendant(of: find.byKey(const ValueKey('nav-badge-my-reports')), matching: find.text('1')), findsOneWidget);

    // City resolves the report -> badge count increments to 2 (1 status change + 1 focus badge reminder).
    const resolved = Incident(
      id: 'm1',
      category: 'Pothole',
      riskLevel: 'Medium',
      aiSummary: 's',
      latitude: 10.3236,
      longitude: 123.9322,
      netVotes: 0,
      status: 'RESOLVED',
      resolutionNote: 'Patched',
    );
    mine.controller.add(const [resolved]);
    await tester.pump();
    expect(find.descendant(of: find.byKey(const ValueKey('nav-badge-my-reports')), matching: find.text('2')), findsOneWidget);
  });

  testWidgets('Dispatch tab shows total actionable count (queue + quarantine + flagged users) for an admin',
      (tester) async {
    final session = SessionService(
      auth: _OkAuth(),
      profiles: _ProfileRepo((uid) => UserProfile(uid: uid, role: 'ADMIN', tier: 5, accountStatus: 'ACTIVE')),
    );
    const openTicket = Incident(
      id: 't1',
      category: 'Electrical',
      riskLevel: 'High',
      aiSummary: 's',
      latitude: 10.3,
      longitude: 123.9,
      netVotes: 0,
      status: 'ACTIVE',
    );
    const quarantinedTicket = Incident(
      id: 'q1',
      category: 'Other',
      riskLevel: 'Low',
      aiSummary: 's',
      latitude: 10.3,
      longitude: 123.9,
      netVotes: -3,
      visibility: 'QUARANTINED',
    );
    const warnedUser = UserProfile(uid: 'u2', role: 'CITIZEN', tier: 2, accountStatus: 'WARNED');

    await tester.pumpWidget(
      _app(
        session,
        dispatch: _FakeDispatch(const [openTicket]),
        moderation: _FakeModeration(const [quarantinedTicket]),
        userAdmin: _FakeUserAdmin(const [warnedUser]),
      ),
    );
    await tester.pump();
    await tester.pump();

    // 1 open queue ticket + 1 quarantined report + 1 warned user = 3 actionable items on Dispatch tab.
    expect(find.descendant(of: find.byKey(const ValueKey('nav-badge-dispatch')), matching: find.text('3')), findsOneWidget);
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'package:hazardradarai/models/chat.dart';
import 'package:hazardradarai/models/incident.dart';
import 'package:hazardradarai/services/chat_service.dart';
import 'package:hazardradarai/services/detour_service.dart';
import 'package:hazardradarai/services/proxy_client.dart';
import 'package:hazardradarai/ui/chat/chat_controller.dart';

const _from = LatLng(10.3236, 123.9322);
const _to = LatLng(10.33, 123.9322);

Incident _h(String id, String risk) => Incident(
      id: id,
      category: 'Electrical',
      riskLevel: risk,
      aiSummary: 's',
      latitude: 10.3268,
      longitude: 123.9322,
      netVotes: 0,
    );

final _good = {
  'path': [
    [10.3236, 123.9322],
    [10.3268, 123.935],
    [10.33, 123.9322],
  ],
  'distanceMeters': 1330,
  'durationSeconds': 1064,
  'clearanceMeters': 140,
  'alternatives': 2,
};

ProxyDetourService _service(Future<http.Response> Function(http.Request) handler) => ProxyDetourService(
      ProxyClient(baseUrl: Uri.parse('http://127.0.0.1:3000/'), idToken: () async => 't', client: MockClient(handler)),
    );

void main() {
  test('parses a route and writes a plain summary', () {
    final route = DetourRoute.tryFromJson(_good)!;
    expect(route.path, hasLength(3));
    expect(route.summary, '1.3 km · 18 min walk · stays 140 m from High and Medium hazards');
    expect(
      DetourRoute.tryFromJson({..._good, 'clearanceMeters': null})!.summary,
      endsWith('no High or Medium hazards nearby'),
    );
  });

  test('rejects malformed paths and points outside the Philippines', () {
    expect(DetourRoute.tryFromJson({..._good, 'path': [[10.3, 123.9]]}), isNull);
    expect(DetourRoute.tryFromJson({..._good, 'path': [[1.35, 103.8], [10.3, 123.9]]}), isNull);
    expect(DetourRoute.tryFromJson({..._good, 'path': 'nope'}), isNull);
  });

  test('a risky shortest route comes back for the red line; a safe route stays green', () {
    final route = DetourRoute.tryFromJson({
      ..._good,
      'direct': {..._good, 'distanceMeters': 900, 'clearanceMeters': 8},
    })!;
    expect(route.isSafe, isTrue);
    expect(route.riskyDirect?.distanceMeters, 900);

    // A broken extra route is dropped.
    expect(DetourRoute.tryFromJson({..._good, 'direct': {'path': 'x'}})!.direct, isNull);

    // Chosen route is safer than direct (10 m vs 3 m) → riskyDirect is returned for red line.
    final stuck = DetourRoute.tryFromJson({
      ..._good,
      'clearanceMeters': 10,
      'direct': {..._good, 'clearanceMeters': 3},
    })!;
    expect(stuck.isSafe, isFalse);
    expect(stuck.isSaferThanDirect, isTrue);
    expect(stuck.riskyDirect?.clearanceMeters, 3);
  });

  test('sends only High and Medium hazards and maps failures to a message', () async {
    late Map<String, dynamic> sent;
    final service = _service((request) async {
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      expect(request.url.path, '/detour');
      return http.Response(jsonEncode(_good), 200);
    });

    final route = await service.route(from: _from, to: _to, hazards: [_h('a', 'High'), _h('b', 'Low')]);

    expect(route.distanceMeters, 1330);
    expect(sent['from'], {'lat': _from.latitude, 'lon': _from.longitude});
    expect((sent['hazards'] as List), hasLength(1));

    final down = _service((_) async => http.Response('{}', 502));
    expect(down.route(from: _from, to: _to, hazards: const []), throwsA(isA<DetourUnavailable>()));
  });

  test('Safe detour mode adds a local "pick a destination" action to each reply', () async {
    final chat = ChatController(_Echo())..setMode(ChatMode.detour);
    await chat.send('Safest way to the market?', incidents: const [], around: _from);
    expect(chat.messages.last.actions, contains(const PlanDetour()));
  });

  test('clearanceFrom and isBlockedBy flag only nearby active High/Medium hazards', () {
    const route = DetourRoute(
      path: [LatLng(10.3236, 123.9322), LatLng(10.3300, 123.9322)],
      distanceMeters: 710,
      durationSeconds: 540,
    );

    // No hazards -> safe.
    expect(route.clearanceFrom(const []), isNull);
    expect(route.isBlockedBy(const []), isFalse);

    // Far High hazard (~300 m east) -> safe, no reroute needed.
    const farHazard = Incident(
      id: 'far',
      category: 'Electrical',
      riskLevel: 'High',
      aiSummary: 's',
      latitude: 10.3268,
      longitude: 123.9350,
      netVotes: 0,
    );
    expect(route.clearanceFrom([farHazard]), greaterThan(200));
    expect(route.isBlockedBy([farHazard]), isFalse);

    // Low-risk, resolved, or quarantined hazard right on path -> ignored.
    const lowOnPath = Incident(
      id: 'low',
      category: 'Pothole',
      riskLevel: 'Low',
      aiSummary: 's',
      latitude: 10.3268,
      longitude: 123.9322,
      netVotes: 0,
    );
    const resolvedOnPath = Incident(
      id: 'res',
      category: 'Electrical',
      riskLevel: 'High',
      aiSummary: 's',
      latitude: 10.3268,
      longitude: 123.9322,
      netVotes: 0,
      status: Incident.statusResolved,
    );
    const quarantinedOnPath = Incident(
      id: 'quar',
      category: 'Electrical',
      riskLevel: 'High',
      aiSummary: 's',
      latitude: 10.3268,
      longitude: 123.9322,
      netVotes: -3,
      visibility: Incident.visibilityQuarantined,
    );
    expect(route.isBlockedBy([lowOnPath, resolvedOnPath, quarantinedOnPath]), isFalse);

    // Active High hazard directly on the segment -> blocked (< 30 m).
    expect(route.clearanceFrom([_h('hit', 'High')]), lessThan(1));
    expect(route.isBlockedBy([_h('hit', 'High')]), isTrue);
  });

  test('OsrmDetourService keeps direct route when clear and detours only when blocked', () async {
    var requests = 0;
    final clearClient = MockClient((request) async {
      requests++;
      return http.Response(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'distance': 710.0,
              'duration': 540.0,
              'geometry': {
                'type': 'LineString',
                'coordinates': [
                  [_from.longitude, _from.latitude],
                  [_to.longitude, _to.latitude],
                ],
              },
            },
          ],
        }),
        200,
      );
    });
    final clearService = OsrmDetourService(client: clearClient, baseUrls: const ['https://example.test']);
    final clearRoute = await clearService.route(from: _from, to: _to, hazards: const []);
    expect(requests, 1);
    expect(clearRoute.direct, isNull);
    expect(clearRoute.isSafe, isTrue);

    // Now block the direct path with a High hazard; waypoint query returns a safer detour.
    var blockedRequests = 0;
    final detourClient = MockClient((request) async {
      blockedRequests++;
      final isVia = request.url.path.split(';').length > 2;
      final coords = isVia
          ? [
              [_from.longitude, _from.latitude],
              [_from.longitude + 0.002, 10.3268],
              [_to.longitude, _to.latitude],
            ]
          : [
              [_from.longitude, _from.latitude],
              [_to.longitude, _to.latitude],
            ];
      return http.Response(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'distance': isVia ? 920.0 : 710.0,
              'duration': isVia ? 690.0 : 540.0,
              'geometry': {'type': 'LineString', 'coordinates': coords},
            },
          ],
        }),
        200,
      );
    });
    final detourService = OsrmDetourService(client: detourClient, baseUrls: const ['https://example.test']);
    final detoured = await detourService.route(from: _from, to: _to, hazards: [_h('hit', 'High')]);
    expect(blockedRequests, greaterThan(1));
    expect(detoured.isSafe, isTrue);
    expect(detoured.riskyDirect, isNotNull);
  });

  test('FallbackDetourService falls back to OSRM when proxy is unreachable', () async {
    final brokenProxy = _service((_) async => http.Response('{}', 502));
    final fallbackClient = MockClient((_) async => http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 710.0,
                'duration': 540.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [_from.longitude, _from.latitude],
                    [_to.longitude, _to.latitude],
                  ],
                },
              },
            ],
          }),
          200,
        ));
    final service = FallbackDetourService(
      primary: brokenProxy,
      fallback: OsrmDetourService(client: fallbackClient, baseUrls: const ['https://example.test']),
    );

    final route = await service.route(from: _from, to: _to, hazards: const []);
    expect(route.distanceMeters, 710);
    expect(route.isSafe, isTrue);
  });

  test('ProxyClient refreshes ID token once and retries after a 401 response', () async {
    var attempts = 0;
    final client = ProxyClient(
      baseUrl: Uri.parse('http://127.0.0.1:3000/'),
      idToken: () async => 'stale-token',
      refreshIdToken: () async => 'fresh-token',
      client: MockClient((request) async {
        attempts++;
        if (request.headers['authorization'] == 'Bearer stale-token') {
          return http.Response('{"error":"unauthorized"}', 401);
        }
        return http.Response('{"ok":true}', 200);
      }),
    );

    final result = await client.postJson('detour', const {});
    expect(attempts, 2);
    expect(result, {'ok': true});
  });
}

class _Echo implements ChatService {
  @override
  Future<ChatReply> ask(
    String message, {
    required List<Incident> incidents,
    required LatLng around,
    List<ChatTurn> history = const [],
    ChatMode? mode,
    ReportStatusSummary? status,
    String? aroundName,
  }) async =>
      const ChatReply(reply: 'Avoid the wire on Lopez Jaena.', actions: []);
}

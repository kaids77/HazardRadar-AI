import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../geo/philippines.dart';
import '../models/incident.dart';
import 'chat_service.dart';
import 'proxy_client.dart';

/// A walking route that keeps away from High and Medium hazards.
class DetourRoute {
  const DetourRoute({
    required this.path,
    required this.distanceMeters,
    required this.durationSeconds,
    this.clearanceMeters,
    this.direct,
  });

  final List<LatLng> path;
  final int distanceMeters;
  final int durationSeconds;

  /// Closest the route comes to a High or Medium hazard, or null when none were nearby.
  final int? clearanceMeters;

  /// The shortest route, when it is a different route from this one. The map draws it
  /// red when it passes a hazard, next to this route in green.
  final DetourRoute? direct;

  static const int maxPoints = 5000;

  /// Must match SAFE_METERS in proxy/src/detour.js.
  static const int unsafeBelowMeters = 30;

  /// True when the route keeps at least [unsafeBelowMeters] from every High or Medium hazard.
  bool get isSafe => clearanceMeters == null || clearanceMeters! >= unsafeBelowMeters;

  /// Smallest distance in meters from [path] to any active High or Medium hazard,
  /// or null when [path] is empty or no relevant hazards are present.
  double? clearanceFrom(Iterable<Incident> hazards) {
    if (path.isEmpty) return null;
    double? best;
    for (final h in hazards) {
      if (h.isQuarantined || h.status == Incident.statusResolved) continue;
      if (h.riskLevel != 'High' && h.riskLevel != 'Medium') continue;
      final d = distanceToPathMeters(path, LatLng(h.latitude, h.longitude));
      if (best == null || d < best) best = d;
    }
    return best;
  }

  /// True only when an active High or Medium hazard lies within [unsafeBelowMeters]
  /// of this route. Safe routes return false so no unnecessary reroute is triggered.
  bool isBlockedBy(Iterable<Incident> hazards) {
    final clearance = clearanceFrom(hazards);
    return clearance != null && clearance < unsafeBelowMeters;
  }

  /// Distance in meters from [point] to the nearest point on the polyline [path],
  /// matching `distanceToPathMeters` in `proxy/src/detour.js`.
  static double distanceToPathMeters(List<LatLng> path, LatLng point) {
    if (path.isEmpty) return double.infinity;
    if (path.length == 1) {
      return const Distance().as(LengthUnit.Meter, path.first, point);
    }
    var best = double.infinity;
    for (var i = 1; i < path.length; i++) {
      final d = _distanceToSegmentMeters(point, path[i - 1], path[i]);
      if (d < best) best = d;
    }
    return best;
  }

  static double _distanceToSegmentMeters(LatLng p, LatLng a, LatLng b) {
    const mPerDegLat = 111320.0;
    final mPerDegLon = mPerDegLat * math.cos(p.latitude * math.pi / 180.0);
    final ax = (a.longitude - p.longitude) * mPerDegLon;
    final ay = (a.latitude - p.latitude) * mPerDegLat;
    final bx = (b.longitude - p.longitude) * mPerDegLon;
    final by = (b.latitude - p.latitude) * mPerDegLat;
    final dx = bx - ax;
    final dy = by - ay;
    final lenSq = dx * dx + dy * dy;
    final t = lenSq == 0 ? 0.0 : (-(ax * dx + ay * dy) / lenSq).clamp(0.0, 1.0);
    final rx = ax + t * dx;
    final ry = ay + t * dy;
    return math.sqrt(rx * rx + ry * ry);
  }

  /// True when this route is a meaningfully safer alternative to the direct route,
  /// even if it still passes within [unsafeBelowMeters] of a hazard.
  bool get isSaferThanDirect {
    final d = direct;
    if (d == null) return false;
    final mine = clearanceMeters;
    final theirs = d.clearanceMeters;
    if (mine == null) return true; // no hazards near this route
    if (theirs == null) return false; // no hazards near direct either
    return mine > theirs; // this route keeps farther from hazards
  }

  /// The shortest route, only when it passes closer to a hazard than this route.
  /// The map draws it red next to this route in green.
  DetourRoute? get riskyDirect {
    final d = direct;
    if (d == null) return null;
    if (!d.isSafe && (isSafe || isSaferThanDirect)) return d;
    return null;
  }

  /// Parses the proxy `/detour` response. Returns null for anything malformed or outside the Philippines.
  static DetourRoute? tryFromJson(Object? json) => _parse(json, withDirect: true);

  static DetourRoute? _parse(Object? json, {required bool withDirect}) {
    if (json is! Map) return null;
    final raw = json['path'];
    final distance = json['distanceMeters'];
    final duration = json['durationSeconds'];
    final clearance = json['clearanceMeters'];
    if (raw is! List || raw.length < 2 || raw.length > maxPoints || distance is! num || duration is! num) return null;
    final path = <LatLng>[];
    for (final p in raw) {
      if (p is! List || p.length != 2 || p[0] is! num || p[1] is! num) return null;
      final point = LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble());
      if (!philippinesBounds.contains(point)) return null;
      path.add(point);
    }
    return DetourRoute(
      path: path,
      distanceMeters: distance.round(),
      durationSeconds: duration.round(),
      clearanceMeters: clearance is num ? clearance.round() : null,
      // A malformed extra route is dropped; the safe route still shows.
      direct: withDirect ? _parse(json['direct'], withDirect: false) : null,
    );
  }

  /// "1.3 km · 18 min walk · stays 140 m from High and Medium hazards". When the route
  /// still passes close to a hazard (no way around it was found), it says so plainly.
  /// When a safer alternative was found, it notes that the green route avoids the hazard.
  String get summary {
    final km = distanceMeters >= 1000 ? '${(distanceMeters / 1000).toStringAsFixed(1)} km' : '$distanceMeters m';
    final minutes = (durationSeconds / 60).ceil();
    final clearance = clearanceMeters;
    final hasAlternative = riskyDirect != null;
    final String away;
    if (clearance == null) {
      away = 'no High or Medium hazards nearby';
    } else if (clearance < unsafeBelowMeters) {
      if (hasAlternative) {
        final directDist = direct?.clearanceMeters;
        final directText = directDist != null ? 'within $directDist m of' : 'near';
        away = 'Warning: direct route passes $directText a High or Medium hazard. '
            'Green route keeps $clearance m away.';
      } else {
        away = 'Warning: passes within $clearance m of a High or Medium hazard. No safer route found.';
      }
    } else {
      if (hasAlternative) {
        away = 'stays $clearance m from High and Medium hazards (direct route passes closer)';
      } else {
        away = 'stays $clearance m from High and Medium hazards';
      }
    }
    return '$km · $minutes min walk · $away';
  }
}

class DetourUnavailable implements Exception {
  const DetourUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class DetourService {
  /// Throws [DetourUnavailable] with a user-facing message on failure.
  Future<DetourRoute> route({required LatLng from, required LatLng to, required List<Incident> hazards});
}

class ProxyDetourService implements DetourService {
  const ProxyDetourService(this._proxy);

  /// Must match MAX_HAZARDS in proxy/src/detour.js.
  static const int maxHazards = 50;

  /// The proxy may ask the router up to five times (direct, then four rounds of
  /// detours around a hazard), each with an 8 s limit, so the default 8 s is too short.
  static const Duration timeout = Duration(seconds: 45);

  final ProxyClient _proxy;

  @override
  Future<DetourRoute> route({required LatLng from, required LatLng to, required List<Incident> hazards}) async {
    final relevant = [for (final h in hazards) if (h.riskLevel == 'High' || h.riskLevel == 'Medium') h];
    // Nearest to the middle of the trip, so hazards near the destination are not crowded out.
    final middle = LatLng((from.latitude + to.latitude) / 2, (from.longitude + to.longitude) / 2);
    final nearest = nearestIncidents(relevant, middle, limit: maxHazards);
    final Object? json;
    try {
      json = await _proxy.postJson('detour', {
        'from': {'lat': from.latitude, 'lon': from.longitude},
        'to': {'lat': to.latitude, 'lon': to.longitude},
        'hazards': [
          for (final h in nearest) {'lat': h.latitude, 'lon': h.longitude, 'riskLevel': h.riskLevel},
        ],
      }, timeout: timeout);
    } on ProxyException catch (error) {
      throw DetourUnavailable(switch (error.reason) {
        'status 400' => 'Pick a destination within 10 km.',
        'status 429' => 'Too many route requests. Wait a minute and try again.',
        'timeout' => 'The route took too long to plan. Try a closer destination.',
        _ => 'The route service is not reachable. Avoid the red pins and stay on main roads.',
      });
    }
    final route = DetourRoute.tryFromJson(json);
    if (route == null) throw const DetourUnavailable('No walking route was found.');
    return route;
  }
}

/// Tries [primary] (the local proxy) first and falls back to [fallback] (direct
/// public OSRM routing) whenever the proxy is unreachable or errors out.
class FallbackDetourService implements DetourService {
  const FallbackDetourService({this.primary, required this.fallback});

  final DetourService? primary;
  final DetourService fallback;

  @override
  Future<DetourRoute> route({required LatLng from, required LatLng to, required List<Incident> hazards}) async {
    final p = primary;
    if (p != null) {
      try {
        return await p.route(from: from, to: to, hazards: hazards);
      } on DetourUnavailable catch (error) {
        if (error.message == 'Pick a destination within 10 km.') rethrow;
      } on Object {
        // Fall through to direct OSRM routing.
      }
    }
    return fallback.route(from: from, to: to, hazards: hazards);
  }
}

/// Direct keyless OpenStreetMap OSRM foot routing client. Sends only coordinates
/// over HTTPS (no tokens, user IDs, or hazard notes). Keeps the direct route when
/// clear (>= 30 m from High/Medium hazards) and computes detours only when blocked.
class OsrmDetourService implements DetourService {
  OsrmDetourService({
    http.Client? client,
    List<String>? baseUrls,
    this.requestTimeout = const Duration(seconds: 10),
  })  : _client = client ?? http.Client(),
        _baseUrls = baseUrls ?? defaultBaseUrls;

  static const List<String> defaultBaseUrls = [
    'https://routing.openstreetmap.de/routed-foot',
    'https://router.project-osrm.org',
  ];

  static const double maxTripMeters = 10000;
  static const int maxHazards = 50;

  final http.Client _client;
  final List<String> _baseUrls;
  final Duration requestTimeout;

  @override
  Future<DetourRoute> route({required LatLng from, required LatLng to, required List<Incident> hazards}) async {
    if (!philippinesBounds.contains(from) || !philippinesBounds.contains(to)) {
      throw const DetourUnavailable('Pick a destination inside the Philippines.');
    }
    if (const Distance().as(LengthUnit.Meter, from, to) > maxTripMeters) {
      throw const DetourUnavailable('Pick a destination within 10 km.');
    }

    final relevant = [
      for (final h in hazards)
        if (!h.isQuarantined &&
            h.status != Incident.statusResolved &&
            (h.riskLevel == 'High' || h.riskLevel == 'Medium'))
          h,
    ];
    final middle = LatLng((from.latitude + to.latitude) / 2, (from.longitude + to.longitude) / 2);
    final nearest = nearestIncidents(relevant, middle, limit: maxHazards);

    final pool = <DetourRoute>[...await _fetchRoutes([from, to], alternatives: true)];
    if (pool.isEmpty) throw const DetourUnavailable('No walking route was found.');

    final shortestDirect = pool.reduce((a, b) => b.distanceMeters < a.distanceMeters ? b : a);
    final directClearance = shortestDirect.clearanceFrom(nearest);

    DetourRoute choose() {
      final shortest = pool.map((r) => r.distanceMeters).reduce(math.min);
      final limit = math.max(shortest * 4, shortest + 3000);
      final eligible = [for (final r in pool) if (r.distanceMeters <= limit) r];
      return _pickSafest(eligible, nearest);
    }

    var best = choose();
    const offsets = [80.0, 150.0];
    for (final offsetDist in offsets) {
      final bestClearance = best.clearanceFrom(nearest);
      if (bestClearance == null || bestClearance >= DetourRoute.unsafeBelowMeters) break;

      final blocking = <(Incident, double)>[];
      for (final h in nearest) {
        final hp = LatLng(h.latitude, h.longitude);
        if (const Distance().as(LengthUnit.Meter, hp, from) <= 10 ||
            const Distance().as(LengthUnit.Meter, hp, to) <= 10) {
          continue;
        }
        final d = DetourRoute.distanceToPathMeters(best.path, hp);
        if (d < DetourRoute.unsafeBelowMeters) blocking.add((h, d));
      }
      if (blocking.isEmpty) break;
      blocking.sort((a, b) => a.$2.compareTo(b.$2));
      final target = LatLng(blocking.first.$1.latitude, blocking.first.$1.longitude);

      final bearings = const [0.0, 90.0, 180.0, 270.0];
      final futures = [
        for (final bearing in bearings)
          _fetchRoutes([from, _offsetPoint(target, offsetDist, bearing), to], alternatives: false)
              .catchError((Object _) => const <DetourRoute>[]),
      ];
      final results = await Future.wait(futures);
      for (final routes in results) {
        pool.addAll(routes);
      }
      best = choose();
    }

    final bestClearance = best.clearanceFrom(nearest);
    final sameAsDirect = identical(best, shortestDirect);
    return DetourRoute(
      path: best.path,
      distanceMeters: best.distanceMeters,
      durationSeconds: best.durationSeconds,
      clearanceMeters: bestClearance?.round(),
      direct: sameAsDirect
          ? null
          : DetourRoute(
              path: shortestDirect.path,
              distanceMeters: shortestDirect.distanceMeters,
              durationSeconds: shortestDirect.durationSeconds,
              clearanceMeters: directClearance?.round(),
            ),
    );
  }

  Future<List<DetourRoute>> _fetchRoutes(List<LatLng> stops, {required bool alternatives}) async {
    final coords = stops.map((p) => '${p.longitude},${p.latitude}').join(';');
    final alt = alternatives ? '3' : 'false';
    var timedOut = false;

    for (final base in _baseUrls) {
      final uri = Uri.parse('$base/route/v1/foot/$coords?alternatives=$alt&geometries=geojson&overview=full');
      try {
        final response = await _client
            .get(uri, headers: kIsWeb ? null : const {'User-Agent': 'HazardRadarAI/1.0'})
            .timeout(requestTimeout);
        if (response.statusCode != 200) continue;
        final body = jsonDecode(utf8.decode(response.bodyBytes));
        if (body is! Map || body['code'] != 'Ok' || body['routes'] is! List) continue;
        final parsed = _parseOsrmRoutes(body['routes'] as List);
        if (parsed.isNotEmpty) return parsed;
      } on TimeoutException {
        timedOut = true;
      } on Object {
        continue;
      }
    }
    if (timedOut) {
      throw const DetourUnavailable('The route took too long to plan. Try a closer destination.');
    }
    throw const DetourUnavailable('The route service is not reachable. Avoid the red pins and stay on main roads.');
  }

  static List<DetourRoute> _parseOsrmRoutes(List<Object?> rawRoutes) {
    final out = <DetourRoute>[];
    for (final item in rawRoutes) {
      if (item is! Map) continue;
      final geom = item['geometry'];
      final coords = geom is Map ? geom['coordinates'] : null;
      final distance = item['distance'];
      final duration = item['duration'];
      if (coords is! List || coords.length < 2 || coords.length > DetourRoute.maxPoints) continue;
      if (distance is! num || duration is! num) continue;

      final path = <LatLng>[];
      var valid = true;
      for (final c in coords) {
        if (c is! List || c.length < 2 || c[0] is! num || c[1] is! num) {
          valid = false;
          break;
        }
        final pt = LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
        if (!philippinesBounds.contains(pt)) {
          valid = false;
          break;
        }
        path.add(pt);
      }
      if (!valid) continue;
      out.add(
        DetourRoute(
          path: path,
          distanceMeters: distance.round(),
          durationSeconds: duration.round(),
        ),
      );
    }
    return out;
  }

  static DetourRoute _pickSafest(List<DetourRoute> routes, List<Incident> hazards) {
    DetourRoute shortest(DetourRoute a, DetourRoute b) => b.distanceMeters < a.distanceMeters ? b : a;
    if (hazards.isEmpty) return routes.reduce(shortest);
    final scored = [for (final r in routes) (r, r.clearanceFrom(hazards) ?? double.infinity)];
    final clear = [for (final s in scored) if (s.$2 >= DetourRoute.unsafeBelowMeters) s.$1];
    if (clear.isNotEmpty) return clear.reduce(shortest);
    final top = scored.map((s) => s.$2).reduce(math.max);
    return [for (final s in scored) if (s.$2 >= top - 10) s.$1].reduce(shortest);
  }

  static LatLng _offsetPoint(LatLng p, double meters, double bearingDegrees) {
    final rad = bearingDegrees * math.pi / 180.0;
    return LatLng(
      p.latitude + (meters * math.cos(rad)) / 111320.0,
      p.longitude + (meters * math.sin(rad)) / (111320.0 * math.cos(p.latitude * math.pi / 180.0)),
    );
  }
}

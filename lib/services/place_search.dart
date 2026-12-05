import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../geo/philippines.dart';

/// A named place found on the map.
class FoundPlace {
  const FoundPlace({required this.name, required this.point});

  /// Short display name, for example "Cebu City".
  final String name;
  final LatLng point;
}

/// Finds a city, barangay, street, or landmark by name, inside the Philippines.
abstract interface class PlaceSearch {
  /// Null when nothing matches or the search service cannot be reached.
  Future<FoundPlace?> find(String query);
}

/// OpenStreetMap's Nominatim search. Only the place name the user asked about is sent;
/// no location, account, or report data.
class NominatimPlaceSearch implements PlaceSearch {
  NominatimPlaceSearch({http.Client? client, this.requestTimeout = const Duration(seconds: 8)})
      : _client = client ?? http.Client();

  static const int maxQueryLength = 80;

  final http.Client _client;
  final Duration requestTimeout;
  final Map<String, FoundPlace?> _cache = {};

  @override
  Future<FoundPlace?> find(String query) async {
    final q = query.trim();
    if (q.isEmpty) return null;
    final clipped = q.length > maxQueryLength ? q.substring(0, maxQueryLength) : q;
    final key = clipped.toLowerCase();
    if (_cache.containsKey(key)) return _cache[key];

    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': clipped,
      'format': 'jsonv2',
      'limit': '1',
      'countrycodes': 'ph',
    });
    try {
      final response = await _client
          .get(uri, headers: {
            // Nominatim asks apps to identify themselves. Browsers set their own User-Agent.
            if (!kIsWeb) 'User-Agent': 'HazardRadarAI/1.0 (street hazard map)',
            'Accept-Language': 'en',
          })
          .timeout(requestTimeout);
      if (response.statusCode != 200) return null;
      final place = parseNominatim(jsonDecode(response.body), fallbackName: clipped);
      _cache[key] = place;
      return place;
    } on Object {
      return null;
    }
  }
}

/// The first Nominatim result inside the Philippines, or null.
FoundPlace? parseNominatim(Object? json, {required String fallbackName}) {
  if (json is! List || json.isEmpty) return null;
  final first = json.first;
  if (first is! Map) return null;
  final lat = double.tryParse('${first['lat']}');
  final lon = double.tryParse('${first['lon']}');
  if (lat == null || lon == null) return null;
  final point = LatLng(lat, lon);
  if (!philippinesBounds.contains(point)) return null;
  final name = first['name'];
  return FoundPlace(name: name is String && name.trim().isNotEmpty ? name.trim() : fallbackName, point: point);
}

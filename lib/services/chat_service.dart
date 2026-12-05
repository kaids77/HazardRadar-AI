import 'package:latlong2/latlong.dart';

import '../models/chat.dart';
import '../models/incident.dart';
import '../ui/map/incident_evidence.dart' show formatPhilippineTime;
import 'proxy_client.dart';

/// The assistant could not answer. The message is safe to show.
class ChatUnavailable implements Exception {
  const ChatUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class ChatService {
  /// Asks about the hazards around [around]. [history] is the recent conversation
  /// (at most [ProxyChatService.maxHistoryTurns]), sent as context. [status] carries the
  /// city-wide counts per report status and the newest resolved or moderated reports.
  /// [aroundName] names [around] when it is a place the user asked about rather than
  /// where they are, for example "Cebu City". Throws [ChatUnavailable] on failure.
  Future<ChatReply> ask(
    String message, {
    required List<Incident> incidents,
    required LatLng around,
    List<ChatTurn> history = const [],
    ChatMode? mode,
    ReportStatusSummary? status,
    String? aroundName,
  });
}

class ProxyChatService implements ChatService {
  const ProxyChatService(this._proxy);

  /// Must match `MAX_MESSAGE_LENGTH`, `MAX_INCIDENTS`, and `MAX_HISTORY_TURNS` in proxy/src/chat.js.
  static const int maxMessageLength = 500;
  static const int maxIncidents = 20;
  static const int maxHistoryTurns = 6;

  /// How many of the newest reports are always sent, even when they are farther away
  /// than the nearest ones, so Radar AI can answer "what was reported last?".
  static const int newestAlwaysSent = 5;

  /// How many of the newest verified reports are always sent, for "what was verified last?".
  static const int newestVerifiedAlwaysSent = 2;

  final ProxyClient _proxy;

  @override
  Future<ChatReply> ask(
    String message, {
    required List<Incident> incidents,
    required LatLng around,
    List<ChatTurn> history = const [],
    ChatMode? mode,
    ReportStatusSummary? status,
    String? aroundName,
  }) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty) throw const ChatUnavailable('Type a question first.');
    if (trimmed.length > maxMessageLength) {
      throw const ChatUnavailable('Keep your question under 500 characters.');
    }

    final nearest = chatIncidents(incidents, around,
        limit: maxIncidents, newest: newestAlwaysSent, newestVerified: newestVerifiedAlwaysSent, mentionedIn: trimmed);
    final from = aroundName == null || aroundName.trim().isEmpty ? 'user' : aroundName.trim();
    const distance = Distance();
    String summaryWithDistance(Incident incident) {
      final meters = distance.as(LengthUnit.Meter, around, LatLng(incident.latitude, incident.longitude)).round();
      final away = meters < 1000 ? '${meters}m from $from' : '${(meters / 1000).toStringAsFixed(1)}km from $from';
      return '[$away] ${incident.aiSummary}';
    }

    final recent = history.length > maxHistoryTurns ? history.sublist(history.length - maxHistoryTurns) : history;
    final Object? json;
    try {
      json = await _proxy.postJson('chat', {
        'message': trimmed,
        // Only the fields the proxy accepts. Reporter ids and notes never leave the device.
        'incidents': [
          for (final incident in nearest)
            {
              'id': incident.id,
              'reference': incident.reference,
              'category': incident.category,
              'riskLevel': incident.riskLevel,
              'status': incident.status,
              'verified': incident.isVerified,
              'netVotes': incident.netVotes,
              'aiSummary': summaryWithDistance(incident),
              if (incident.createdAt != null) 'reportedAt': formatPhilippineTime(incident.createdAt!, withYear: true),
            },
        ],
        'history': [
          for (final turn in recent)
            if (turn.text.trim().isNotEmpty)
              ChatTurn(
                fromUser: turn.fromUser,
                text: turn.text.length > maxMessageLength ? turn.text.substring(0, maxMessageLength) : turn.text,
              ).toJson(),
        ],
        'mode': ?mode?.wire,
        'status': ?status?.toJson(),
      });
    } on ProxyException {
      throw const ChatUnavailable('Radar AI is not reachable right now. Try again in a moment.');
    }

    final reply = ChatReply.tryFromJson(json, {for (final incident in nearest) incident.id});
    if (reply == null) throw const ChatUnavailable('Radar AI gave an empty answer. Try asking again.');
    return reply;
  }
}

/// The [limit] incidents closest to [around], nearest first.
List<Incident> nearestIncidents(List<Incident> incidents, LatLng around, {required int limit}) {
  const distance = Distance();
  final byDistance = [
    for (final incident in incidents)
      (incident, distance.as(LengthUnit.Meter, around, LatLng(incident.latitude, incident.longitude))),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final entry in byDistance.take(limit)) entry.$1];
}

/// What the chat sends: the [limit] incidents closest to [around], except that some
/// are always included (they replace the farthest of the nearest): any incident whose
/// HZD reference appears in [mentionedIn], then the [newest] most recently reported,
/// then the [newestVerified] most recently reported verified ones. Sorted nearest first.
List<Incident> chatIncidents(
  List<Incident> incidents,
  LatLng around, {
  required int limit,
  required int newest,
  int newestVerified = 0,
  String mentionedIn = '',
}) {
  final asked = {
    for (final m in RegExp(r'HZD-?([A-Z0-9]{6})', caseSensitive: false).allMatches(mentionedIn))
      'HZD-${m.group(1)!.toUpperCase()}',
  };
  final mentioned = [for (final i in incidents) if (asked.contains(i.reference)) i];
  final byTime = [for (final i in incidents) if (i.createdAt != null) i]
    ..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
  final mustKeep = <Incident>[];
  final verified = byTime.where((i) => i.isVerified).take(newestVerified);
  for (final i in [...mentioned, ...byTime.take(newest), ...verified]) {
    if (mustKeep.length < limit && !mustKeep.any((k) => k.id == i.id)) mustKeep.add(i);
  }
  final keepIds = {for (final i in mustKeep) i.id};
  final rest = nearestIncidents([for (final i in incidents) if (!keepIds.contains(i.id)) i], around,
      limit: limit - mustKeep.length);
  return nearestIncidents([...mustKeep, ...rest], around, limit: limit);
}

import 'package:latlong2/latlong.dart';

import '../ui/map/incident_evidence.dart' show formatPhilippineTime;
import 'incident.dart';
import 'transparency_entry.dart';

/// Something the assistant offers to do. Only these two types exist; anything
/// else the model returns is dropped.
sealed class ChatAction {
  const ChatAction();
}

class ShowOnMap extends ChatAction {
  const ShowOnMap(this.incidentId);

  final String incidentId;

  @override
  bool operator ==(Object other) => other is ShowOnMap && other.incidentId == incidentId;

  @override
  int get hashCode => incidentId.hashCode;
}

class OpenReport extends ChatAction {
  const OpenReport();

  @override
  bool operator ==(Object other) => other is OpenReport;

  @override
  int get hashCode => 0;
}

/// Opens Send Feedback, for comments about the app itself.
class OpenFeedback extends ChatAction {
  const OpenFeedback();

  @override
  bool operator ==(Object other) => other is OpenFeedback;

  @override
  int get hashCode => 2;
}

/// Asked for by the model when the user names a city, barangay, street, or landmark.
/// The app looks the name up itself and asks again about that spot; it is never shown.
class FindPlace extends ChatAction {
  const FindPlace(this.place);

  /// Must match MAX_PLACE_LENGTH in proxy/src/chat.js.
  static const int maxLength = 80;

  final String place;

  @override
  bool operator ==(Object other) => other is FindPlace && other.place == place;

  @override
  int get hashCode => Object.hash('place', place);
}

/// Added by the app (never by the model) after a place lookup: moves the map there.
class ShowPlace extends ChatAction {
  const ShowPlace(this.name, this.point);

  final String name;
  final LatLng point;

  @override
  bool operator ==(Object other) => other is ShowPlace && other.name == name && other.point == point;

  @override
  int get hashCode => Object.hash(name, point);
}

/// Added by the app (never by the model) in Safe detour mode: pick a destination on the map.
class PlanDetour extends ChatAction {
  const PlanDetour();

  @override
  bool operator ==(Object other) => other is PlanDetour;

  @override
  int get hashCode => 1;
}

class ChatReply {
  const ChatReply({required this.reply, required this.actions});

  static const int maxReplyLength = 1000;

  final String reply;
  final List<ChatAction> actions;

  /// Parses the proxy `/chat` response. Returns null when there is no reply text.
  /// Map actions are kept only for incidents in [knownIncidentIds], the list the
  /// app sent, so a reply cannot point the map at an incident the user never saw.
  static ChatReply? tryFromJson(Object? json, Set<String> knownIncidentIds) {
    if (json is! Map) return null;
    final raw = json['reply'];
    if (raw is! String || raw.trim().isEmpty) return null;
    final reply = raw.trim();

    final actions = <ChatAction>[];
    final rawActions = json['actions'];
    if (rawActions is List) {
      for (final action in rawActions) {
        if (action is! Map) continue;
        final parsed = switch (action['type']) {
          'openReport' => const OpenReport(),
          'openFeedback' => const OpenFeedback(),
          'findPlace' when action['place'] is String && (action['place'] as String).trim().isNotEmpty =>
            FindPlace(_clip((action['place'] as String).trim(), FindPlace.maxLength)),
          'showOnMap' when knownIncidentIds.contains(action['incidentId']) =>
            ShowOnMap(action['incidentId'] as String),
          _ => null,
        };
        if (parsed != null && !actions.contains(parsed)) actions.add(parsed);
      }
    }

    return ChatReply(
      reply: reply.length > maxReplyLength ? reply.substring(0, maxReplyLength) : reply,
      actions: List.unmodifiable(actions),
    );
  }
}

String _clip(String text, int max) => text.length > max ? text.substring(0, max) : text;

/// One line in the conversation. Interview questions carry [choices] to tap.
class ChatMessage {
  const ChatMessage.user(this.text)
      : fromUser = true,
        actions = const [],
        choices = const [],
        isUpdate = false;

  const ChatMessage.assistant(this.text, {this.actions = const [], this.choices = const [], this.isUpdate = false})
      : fromUser = false;

  final String text;
  final bool fromUser;

  /// A live update posted by the app (a new report or a status change), not an AI answer.
  final bool isUpdate;
  final List<ChatAction> actions;
  final List<String> choices;
}

/// A chat mode. [wire] must match MODE_HINTS in proxy/src/chat.js.
enum ChatMode {
  analysis('analysis', 'Risk analysis'),
  recommendations('recommendations', 'Recommendations'),
  commuter('commuter', 'Ask commuter'),
  detour('detour', 'Safe detour');

  const ChatMode(this.wire, this.label);

  final String wire;
  final String label;
}

/// One earlier turn sent to the proxy as context.
class ChatTurn {
  const ChatTurn({required this.fromUser, required this.text});

  final bool fromUser;
  final String text;

  Map<String, String> toJson() => {'role': fromUser ? 'user' : 'assistant', 'content': text};
}

/// City-wide report statuses sent with each Radar AI question, so it can answer
/// "how many are in progress?" or "what was resolved?". Active and in-progress counts
/// come from the map; resolved and quarantined come from the public transparency log.
class ReportStatusSummary {
  const ReportStatusSummary({
    required this.active,
    required this.inProgress,
    this.resolved,
    this.quarantined,
    this.recent = const [],
    this.latestResolved,
    this.latestQuarantined,
    this.latestVerified,
  });

  /// Builds the summary from live data: the newest resolved and quarantined entries are
  /// picked from [log] (newest first), and the newest verified report from [incidents].
  factory ReportStatusSummary.fromLive({
    required List<Incident> incidents,
    required List<TransparencyEntry> log,
    int? resolved,
    int? quarantined,
  }) {
    Incident? verified;
    for (final i in incidents) {
      if (!i.isVerified || i.createdAt == null) continue;
      if (verified == null || i.createdAt!.isAfter(verified.createdAt!)) verified = i;
    }
    return ReportStatusSummary(
      active: incidents.where((i) => i.status == Incident.statusActive).length,
      inProgress: incidents.where((i) => i.status == Incident.statusInProgress).length,
      resolved: resolved,
      quarantined: quarantined,
      recent: log.take(maxRecent).toList(),
      latestResolved: log.where((e) => e.isResolved).firstOrNull,
      latestQuarantined: log.where((e) => e.kind == TransparencyEntry.kindQuarantined).firstOrNull,
      latestVerified: verified,
    );
  }

  /// Must match MAX_STATUS_ENTRIES in proxy/src/chat.js.
  static const int maxRecent = 10;

  final int active;
  final int inProgress;

  /// Null when the transparency log could not be read.
  final int? resolved;
  final int? quarantined;
  final List<TransparencyEntry> recent;

  /// The newest report the city fixed (resolved), from the whole loaded log.
  final TransparencyEntry? latestResolved;

  /// The newest report hidden as fixed or fake by votes, or flagged by a Sentinel.
  final TransparencyEntry? latestQuarantined;

  /// The newest report on the map that commuters verified (3 or more net votes).
  final Incident? latestVerified;

  static Map<String, Object> _entry(TransparencyEntry e) => {
        'reference': e.reference,
        'category': e.category,
        'kind': e.kind,
        'reason': e.reason,
        'crew': e.crew,
        if (e.at != null) 'at': formatPhilippineTime(e.at!, withYear: true),
      };

  /// Only safe fields. Reporter ids and notes never leave the phone.
  Map<String, Object> toJson() => {
        'counts': {
          'active': active,
          'inProgress': inProgress,
          'resolved': ?resolved,
          'quarantined': ?quarantined,
        },
        'recent': [for (final e in recent.take(maxRecent)) _entry(e)],
        'latest': {
          if (latestResolved != null) 'resolved': _entry(latestResolved!),
          if (latestQuarantined != null) 'quarantined': _entry(latestQuarantined!),
          if (latestVerified != null)
            'verified': {
              'reference': latestVerified!.reference,
              'category': latestVerified!.category,
              'riskLevel': latestVerified!.riskLevel,
              'netVotes': latestVerified!.netVotes,
              if (latestVerified!.createdAt != null)
                'reportedAt': formatPhilippineTime(latestVerified!.createdAt!, withYear: true),
            },
        },
      };
}

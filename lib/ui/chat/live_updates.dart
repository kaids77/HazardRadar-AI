import '../../models/incident.dart';
import '../../models/transparency_entry.dart';
import '../map/incident_evidence.dart' show formatPhilippineTime;

/// One live update for Radar AI's chat. [incidentId] is set when the report is still on
/// the map, so the chat can offer "Show on map".
class LiveUpdate {
  const LiveUpdate(this.text, {this.incidentId});

  final String text;
  final String? incidentId;
}

/// What changed on the live map between two snapshots: new reports, reports a crew
/// started on, and reports that commuters just verified. [before] is null on the first
/// snapshot, which never produces updates.
List<LiveUpdate> incidentUpdates(Map<String, Incident>? before, List<Incident> after) {
  if (before == null) return const [];
  final updates = <LiveUpdate>[];
  for (final incident in after) {
    final name = '${incident.reference} (${incident.category}, ${incident.riskLevel} risk)';
    final old = before[incident.id];
    if (old == null) {
      final at = incident.createdAt == null ? '' : ', reported ${formatPhilippineTime(incident.createdAt!, withYear: true)}';
      updates.add(LiveUpdate('New report: $name$at.', incidentId: incident.id));
      continue;
    }
    if (old.status != Incident.statusInProgress && incident.status == Incident.statusInProgress) {
      final crew = incident.assignedCrew?.trim();
      final by = crew == null || crew.isEmpty ? 'A city crew' : crew;
      updates.add(LiveUpdate('$name: $by is now working on it.', incidentId: incident.id));
    }
    if (!old.isVerified && incident.isVerified) {
      updates.add(LiveUpdate('$name is now verified by commuters (${incident.netVotes} net votes).',
          incidentId: incident.id));
    }
  }
  return updates;
}

/// A stable key for a transparency entry, to tell new entries from ones already seen.
String logKey(TransparencyEntry e) => '${e.incidentId}|${e.kind}|${e.at?.millisecondsSinceEpoch ?? 0}';

/// Transparency entries not in [seen]: reports the city fixed, and reports hidden as
/// fixed or fake, restored, or removed. [seen] is null on the first snapshot, which
/// never produces updates.
List<LiveUpdate> logUpdates(Set<String>? seen, List<TransparencyEntry> entries) {
  if (seen == null) return const [];
  return [
    // Oldest first, so the chat reads in the order things happened.
    for (final e in entries.reversed)
      if (!seen.contains(logKey(e))) LiveUpdate(_describe(e)),
  ];
}

String _describe(TransparencyEntry e) {
  final name = '${e.reference} (${e.category})';
  final crew = e.crew.trim();
  return switch (e.kind) {
    TransparencyEntry.kindResolved => '$name was fixed and resolved by the city${crew.isEmpty ? '' : ' ($crew)'}.',
    TransparencyEntry.kindQuarantined => e.reason == TransparencyEntry.reasonSentinelFlag
        ? '$name was hidden from the map: a Sentinel flagged it as spam or a duplicate.'
        : '$name was hidden from the map: commuters voted it fixed or fake.',
    TransparencyEntry.kindRestored => '$name was restored to the map by a moderator.',
    TransparencyEntry.kindPurged => '$name was removed as spam.',
    _ => '$name changed status.',
  };
}

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:hazardradarai/models/chat.dart';
import 'package:hazardradarai/models/incident.dart';
import 'package:hazardradarai/models/transparency_entry.dart';
import 'package:hazardradarai/services/chat_service.dart';
import 'package:hazardradarai/services/place_search.dart';
import 'package:hazardradarai/ui/chat/chat_controller.dart';
import 'package:hazardradarai/ui/chat/live_updates.dart';

const _here = LatLng(10.3236, 123.9322);
const _cebu = LatLng(10.2931, 123.9020);

Incident _incident(String id, {int votes = 0, String status = Incident.statusActive, DateTime? at, String? crew}) =>
    Incident(
      id: id,
      category: 'Pothole',
      riskLevel: 'High',
      aiSummary: 'Deep pothole.',
      latitude: 10.32,
      longitude: 123.93,
      netVotes: votes,
      status: status,
      createdAt: at,
      assignedCrew: crew,
    );

TransparencyEntry _entry(String id, String kind, DateTime at, {String reason = '', String crew = ''}) =>
    TransparencyEntry(incidentId: id, category: 'Flooding', riskLevel: 'High', kind: kind, reason: reason, crew: crew, at: at);

/// Answers "findPlace" the first time and a plain answer after, recording each call.
class _PlaceAware implements ChatService {
  final calls = <({LatLng around, String? aroundName})>[];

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
    calls.add((around: around, aroundName: aroundName));
    if (aroundName == null) {
      return const ChatReply(reply: 'Checking Cebu City for you.', actions: [FindPlace('Cebu City')]);
    }
    // Even if the model asks again, the app never chains a second lookup.
    return const ChatReply(reply: 'Two hazards in Cebu City.', actions: [FindPlace('Cebu City')]);
  }
}

void main() {
  group('live updates', () {
    final t = DateTime.utc(2026, 12, 5, 2);

    test('the first snapshot posts nothing', () {
      expect(incidentUpdates(null, [_incident('a')]), isEmpty);
      expect(logUpdates(null, [_entry('a', TransparencyEntry.kindResolved, t)]), isEmpty);
    });

    test('new, in-progress, and newly verified reports are announced', () {
      final before = {'a': _incident('a'), 'b': _incident('b', votes: 2)};
      final after = [
        _incident('a', status: Incident.statusInProgress, crew: 'DPWH Patch Crew'),
        _incident('b', votes: 3),
        _incident('c', at: t),
      ];
      final texts = incidentUpdates(before, after).map((u) => u.text).toList();
      expect(texts[0], contains('DPWH Patch Crew is now working on it'));
      expect(texts[1], contains('now verified by commuters (3 net votes)'));
      expect(texts[2], startsWith('New report: ${Incident.referenceFor('c')} (Pothole, High risk)'));
      expect(texts[2], contains('2026'));
      expect(incidentUpdates(before, after).last.incidentId, 'c');
    });

    test('new resolved and quarantined log entries are announced, oldest first', () {
      final old = _entry('x', TransparencyEntry.kindResolved, t);
      final fixed = _entry('y', TransparencyEntry.kindResolved, t.add(const Duration(hours: 1)), crew: 'City Engineering');
      final fake = _entry('z', TransparencyEntry.kindQuarantined, t.add(const Duration(hours: 2)),
          reason: TransparencyEntry.reasonCommunityVotes);
      final texts = logUpdates({logKey(old)}, [fake, fixed, old]).map((u) => u.text).toList();
      expect(texts, hasLength(2));
      expect(texts[0], contains('fixed and resolved by the city (City Engineering)'));
      expect(texts[1], contains('commuters voted it fixed or fake'));
    });
  });

  test('the status summary names the newest verified, resolved, and quarantined reports', () {
    final t = DateTime.utc(2026, 12, 5, 2);
    final summary = ReportStatusSummary.fromLive(
      incidents: [
        _incident('old', votes: 5, at: t),
        _incident('new', votes: 3, at: t.add(const Duration(hours: 1))),
        _incident('unverified', at: t.add(const Duration(hours: 2))),
      ],
      log: [
        _entry('q', TransparencyEntry.kindQuarantined, t.add(const Duration(hours: 3))),
        _entry('r', TransparencyEntry.kindResolved, t.add(const Duration(hours: 2))),
        _entry('r0', TransparencyEntry.kindResolved, t),
      ],
    );
    final latest = summary.toJson()['latest']! as Map;
    expect((latest['verified'] as Map)['reference'], Incident.referenceFor('new'));
    expect((latest['resolved'] as Map)['reference'], Incident.referenceFor('r'));
    expect((latest['quarantined'] as Map)['reference'], Incident.referenceFor('q'));
    expect(summary.active, 3);
  });

  test('live updates are kept to the newest few', () {
    final chat = ChatController(_PlaceAware());
    for (var i = 0; i < ChatController.maxUpdates + 3; i++) {
      chat.notify('Update $i');
    }
    final updates = chat.messages.where((m) => m.isUpdate).toList();
    expect(updates, hasLength(ChatController.maxUpdates));
    expect(updates.last.text, 'Update ${ChatController.maxUpdates + 2}');
  });

  group('asking about a place', () {
    test('finds the place, moves the map, and asks again about the hazards there', () async {
      final service = _PlaceAware();
      FoundPlace? moved;
      final chat = ChatController(
        service,
        findPlace: (name) async => FoundPlace(name: name, point: _cebu),
        onPlaceFound: (place) => moved = place,
      );
      await chat.send('Any hazards in Cebu City?', incidents: const [], around: _here);

      expect(service.calls, hasLength(2));
      expect(service.calls.last.around, _cebu);
      expect(service.calls.last.aroundName, 'Cebu City');
      expect(moved?.point, _cebu);
      expect(chat.messages.last.text, 'Two hazards in Cebu City.');
      expect(chat.messages.last.actions, [const ShowPlace('Cebu City', _cebu)]);
    });

    test('says so when the place cannot be found', () async {
      final service = _PlaceAware();
      final chat = ChatController(service, findPlace: (_) async => null);
      await chat.send('Any hazards in Atlantis?', incidents: const [], around: _here);
      expect(service.calls, hasLength(1));
      expect(chat.messages.last.text, contains('could not find "Cebu City"'));
      expect(chat.messages.last.actions, isEmpty);
    });
  });

  group('ChatReply findPlace', () {
    test('keeps a clipped place name and drops an empty one', () {
      final reply = ChatReply.tryFromJson({
        'reply': 'Checking.',
        'actions': [
          {'type': 'findPlace', 'place': ' ${'x' * 100} '},
          {'type': 'findPlace', 'place': '  '},
        ],
      }, const {});
      expect(reply!.actions, [FindPlace('x' * FindPlace.maxLength)]);
    });
  });

  group('parseNominatim', () {
    test('takes the first result inside the Philippines', () {
      final place = parseNominatim([
        {'lat': '10.2931', 'lon': '123.9020', 'name': 'Cebu City'},
      ], fallbackName: 'cebu');
      expect(place?.name, 'Cebu City');
      expect(place?.point, _cebu);
    });

    test('rejects empty results and points outside the Philippines', () {
      expect(parseNominatim([], fallbackName: 'x'), isNull);
      expect(parseNominatim([{'lat': '35.68', 'lon': '139.76', 'name': 'Tokyo'}], fallbackName: 'x'), isNull);
    });
  });
}

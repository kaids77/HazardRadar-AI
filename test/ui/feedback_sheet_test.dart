import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hazardradarai/ui/common/google_logo.dart';
import 'package:hazardradarai/ui/settings/settings_info_sheets.dart';

void main() {
  group('buildFeedbackMailto', () {
    test('addresses the team and keeps spaces as %20', () {
      final uri = buildFeedbackMailto(topics: const ['I love it!'], note: '  Great map  ', appInfo: 'v1 · Light');
      expect(uri.scheme, 'mailto');
      expect(uri.path, feedbackEmail);
      expect(uri.toString(), isNot(contains('+')));
      final body = Uri.decodeComponent(uri.query.split('body=').last);
      expect(body, contains('- I love it!'));
      expect(body, contains('Great map'));
      expect(body, endsWith('(v1 · Light)'));
      expect(Uri.decodeComponent(uri.query.split('&').first), 'subject=HazardRadar AI feedback');
    });

    test('the Gmail link for the browser carries the same draft', () {
      final uri = buildFeedbackGmailUrl(topics: const ['I love it!'], note: 'Hi', appInfo: 'v1');
      expect(uri.host, 'mail.google.com');
      expect(uri.queryParameters['to'], feedbackEmail);
      expect(uri.queryParameters['su'], 'HazardRadar AI feedback');
      expect(uri.queryParameters['body'], buildFeedbackBody(topics: const ['I love it!'], note: 'Hi', appInfo: 'v1'));
    });

    test('a note alone skips the topics heading', () {
      final uri = buildFeedbackMailto(topics: const [], note: 'Hi', appInfo: 'v1');
      expect(Uri.decodeComponent(uri.query), isNot(contains('How I feel')));
    });
  });

  testWidgets('Submit stays disabled until a topic is ticked or a note is typed', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(onPressed: () => showFeedbackSheet(context), child: const Text('open')),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    ButtonStyleButton submit() => tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('feedback-submit')));
    expect(find.text('Send Feedback'), findsOneWidget);
    expect(submit().onPressed, isNull);

    await tester.tap(find.text(feedbackTopics.last));
    await tester.pump();
    expect(submit().onPressed, isNotNull);

    await tester.tap(find.text(feedbackTopics.last));
    await tester.pump();
    expect(submit().onPressed, isNull);

    await tester.enterText(find.byKey(const ValueKey('feedback-note')), 'The route was off');
    await tester.pump();
    expect(submit().onPressed, isNotNull);
  });

  testWidgets('Privacy Policy no longer shows an effective date', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(onPressed: () => showPrivacyPolicySheet(context), child: const Text('open')),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.textContaining('Effective'), findsNothing);
  });

  testWidgets('GoogleLogo renders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: GoogleLogo(size: 24))));
    expect(find.byType(GoogleLogo), findsOneWidget);
  });
}

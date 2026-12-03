import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hazardradarai/services/app_settings.dart';
import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/account/legal_consent_dialog.dart';

void main() {
  testWidgets('askLegalConsent requires all three policies to be checked and cannot be dismissed early',
      (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                result = await askLegalConsent(context);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Before you continue'), findsOneWidget);
    expect(find.text('I accept the Privacy Policy'), findsOneWidget);
    expect(find.text('I accept the Terms of Use'), findsOneWidget);
    expect(find.text('I accept the Community Guidelines'), findsOneWidget);

    // Tapping outside does not dismiss the dialog.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Before you continue'), findsOneWidget);

    // Button stays disabled until all three checkboxes are ticked.
    ElevatedButton acceptButton() => tester.widget<ElevatedButton>(find.byKey(const ValueKey('consent-accept-button')));
    expect(acceptButton().onPressed, isNull);

    // Reading a policy opens its bottom sheet and returns to the dialog.
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('consent-terms')), matching: find.text('Read')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Community safety tool'), findsOneWidget);
    Navigator.of(tester.element(find.textContaining('Community safety tool'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('I accept the Privacy Policy'));
    await tester.pump();
    expect(acceptButton().onPressed, isNull);

    await tester.tap(find.text('I accept the Terms of Use'));
    await tester.pump();
    expect(acceptButton().onPressed, isNull);

    await tester.tap(find.text('I accept the Community Guidelines'));
    await tester.pump();
    expect(acceptButton().onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('consent-accept-button')));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(find.text('Before you continue'), findsNothing);
  });

  test('AppSettings persists legal consent per signed-in uid', () async {
    final store = MemorySettingsStore();
    final settings = AppSettings(store);
    await settings.load();

    expect(settings.hasAcceptedLegal('uid-1'), isFalse);
    expect(settings.hasAcceptedLegal('uid-2'), isFalse);

    await settings.acceptLegal('uid-1');
    expect(settings.hasAcceptedLegal('uid-1'), isTrue);
    expect(settings.hasAcceptedLegal('uid-2'), isFalse);

    final reloaded = AppSettings(store);
    await reloaded.load();
    expect(reloaded.hasAcceptedLegal('uid-1'), isTrue);
    expect(reloaded.hasAcceptedLegal('uid-2'), isFalse);
  });
}

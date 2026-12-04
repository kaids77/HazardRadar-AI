import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hazardradarai/models/user_profile.dart';
import 'package:hazardradarai/services/app_settings.dart';
import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/settings/settings_screen.dart';

const _scout = UserProfile(uid: 'u', role: 'CITIZEN', tier: 2, accountStatus: 'ACTIVE', displayName: 'Charlie M');

Future<AppSettings> _pump(
  WidgetTester tester, {
  ThemeData? theme,
  ValueChanged<bool>? onCreditName,
  Future<void> Function()? onSignOut,
  bool hasAccount = true,
}) async {
  final settings = AppSettings(MemorySettingsStore());
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(
        body: SettingsScreen(
          profile: _scout,
          settings: settings,
          name: 'Charlie M',
          hasAccount: hasAccount,
          onAccount: () {},
          onEditName: () {},
          onChangePhoto: () {},
          onCreditName: onCreditName,
          staffSection: const Text('Staff section'),
          onSignOut: onSignOut,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}

/// Scrolls the staff row into view and taps it, which opens the staff sheet.
Future<void> _openStaff(WidgetTester tester) async {
  final row = find.text('City staff sign-in');
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the reporter credit switch is off by default and hidden without a callback', (tester) async {
    await _pump(tester);
    expect(find.text('Show my name on my resolved reports'), findsNothing);

    final changes = <bool>[];
    await _pump(tester, onCreditName: changes.add);
    await tester.scrollUntilVisible(find.text('Show my name on my resolved reports'), 200);
    expect(find.text('Show my name on my resolved reports'), findsOneWidget);
    final tile = tester.widget<SwitchListTile>(
      find.ancestor(
        of: find.text('Show my name on my resolved reports'),
        matching: find.byType(SwitchListTile),
      ),
    );
    expect(tile.value, isFalse);
    await tester.tap(find.text('Show my name on my resolved reports'));
    await tester.pumpAndSettle();
    expect(changes, [true]);
  });

  testWidgets('every section shows: account, general, privacy, about, and staff', (tester) async {
    await _pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('Daily report limit'), findsOneWidget);
    expect(find.textContaining('0 of 10 filed today · 10 remaining'), findsOneWidget);
    expect(find.text('Edit name'), findsOneWidget);
    expect(find.text('Change photo'), findsOneWidget);
    expect(find.text('GENERAL'), findsOneWidget);
    expect(find.text('Theme'), findsOneWidget);
    expect(find.byIcon(Icons.contrast), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Data saver'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('PRIVACY'), 200);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.text('Community Guidelines'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('ABOUT'), 200);
    expect(find.text('Feedback'), findsOneWidget);
    expect(find.text('About Us'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('City staff sign-in'), 200);
    expect(find.text('STAFF'), findsOneWidget);
    await _openStaff(tester);
    expect(find.text('Staff section'), findsOneWidget);
  });

  testWidgets('toggling the Theme switch saves dark and light mode', (tester) async {
    final settings = await _pump(tester);
    expect(settings.themeMode, ThemeMode.light);
    expect(find.text('Light mode'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-theme-toggle')));
    await tester.pumpAndSettle();
    expect(settings.themeMode, ThemeMode.dark);
    expect(find.text('Dark mode'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-theme-toggle')));
    await tester.pumpAndSettle();
    expect(settings.themeMode, ThemeMode.light);
  });

  testWidgets('privacy, terms, and about rows open their detail sheets', (tester) async {
    await _pump(tester);

    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Terms of Service'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terms of Service'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Community safety tool'), findsOneWidget);
    Navigator.of(tester.element(find.textContaining('Community safety tool'))).pop();
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('About Us'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About Us'));
    await tester.pumpAndSettle();
    expect(find.text('HazardRadar AI'), findsOneWidget);
    expect(find.textContaining('OpenStreetMap contributors'), findsOneWidget);
  });

  testWidgets('button labels are drawn in a visible color in light and dark mode', (tester) async {
    for (final (theme, expected) in [(AppTheme.light(), AppColors.ink), (AppTheme.dark(), AppColors.cream)]) {
      await _pump(tester, theme: theme);
      for (final label in ['Edit name', 'Change photo', 'Level details', 'Theme']) {
        final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
        final color = paragraph.text.style?.color;
        expect(color, isNotNull, reason: label);
        expect(color!.a, greaterThan(0.9), reason: '$label alpha');
        expect(color, expected, reason: label);
      }
    }
  });

  testWidgets('the dark theme builds the same screen without errors', (tester) async {
    await _pump(tester, theme: AppTheme.dark());
    expect(tester.takeException(), isNull);
    expect(find.text('GENERAL'), findsOneWidget);
  });

  testWidgets('shows account reminder badge when a signed-in user is warned or has no display name', (tester) async {
    const unnamedWarned = UserProfile(uid: 'u', role: 'CITIZEN', tier: 2, accountStatus: 'WARNED');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SettingsScreen(
            profile: unnamedWarned,
            settings: AppSettings(MemorySettingsStore()),
            hasAccount: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-account-badge')), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('the staff form opens in a sheet from the staff row', (tester) async {
    await _pump(tester);
    await tester.scrollUntilVisible(find.text('City staff sign-in'), 200);
    expect(find.text('Staff section'), findsNothing);

    await _openStaff(tester);
    expect(find.text('Staff section'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);

    Navigator.of(tester.element(find.text('Staff section'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Staff section'), findsNothing);
  });

  testWidgets('Sign out sits at the bottom of Settings for accounts only', (tester) async {
    var signedOut = false;
    await _pump(tester, onSignOut: () async => signedOut = true);
    final button = find.byKey(const ValueKey('settings-sign-out'));
    await tester.scrollUntilVisible(button, 200);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
    expect(signedOut, isTrue);

    await _pump(tester, onSignOut: () async {}, hasAccount: false);
    expect(find.byKey(const ValueKey('settings-sign-out'), skipOffstage: false), findsNothing);
  });
}

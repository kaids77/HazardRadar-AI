import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hazardradarai/models/user_profile.dart';
import 'package:hazardradarai/services/staff_auth.dart';
import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/common/feedback.dart';
import 'package:hazardradarai/ui/settings/staff_sign_in.dart';

const _scout = UserProfile(
  uid: 'google-uid-1',
  role: 'CITIZEN',
  tier: 2,
  accountStatus: 'ACTIVE',
  displayName: 'Charlie M',
);
const _admin = UserProfile(uid: 'google-uid-1', role: 'ADMIN', tier: 5, accountStatus: 'ACTIVE');

Widget _app(Future<UserProfile?> Function() onCheck) => MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: StaffSignInSection(
            profile: _scout,
            isEmailSession: false,
            googleEmail: 'staff@example.com',
            onCheckAccess: onCheck,
            onSignIn: (_, _) async => _scout,
          ),
        ),
      ),
    );

void main() {
  testWidgets('a Google account sees its name and email, never the uid, instead of the password form',
      (tester) async {
    await tester.pumpWidget(_app(() async => _scout));

    expect(find.text('Charlie M'), findsOneWidget);
    expect(find.text('staff@example.com'), findsOneWidget);
    expect(find.textContaining('google-uid-1'), findsNothing);
    expect(find.text('Sign in as staff'), findsNothing);

    await tester.tap(find.text('Check staff access'));
    await tester.pump();
    expect(find.textContaining('Ask an admin to give Charlie M'), findsOneWidget);
    // A missing role is a red-orange error block, not plain text.
    expect(tester.widget<FeedbackMessage>(find.byType(FeedbackMessage)).tone, FeedbackTone.error);
  });

  testWidgets('the staff section has no Sign out button; Settings has it instead', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: StaffSignInSection(
              profile: _scout,
              isEmailSession: false,
              googleEmail: 'staff@example.com',
              onCheckAccess: () async => _scout,
              onSignIn: (_, _) async => _scout,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Sign out'), findsNothing);
  });

  testWidgets('checking access after an admin set the role reports that staff access is on', (tester) async {
    await tester.pumpWidget(_app(() async => _admin));

    await tester.tap(find.text('Check staff access'));
    await tester.pump();
    expect(find.text('Staff access is on. Open the Dispatch tab.'), findsOneWidget);
    // Success is the green block, and the user can close it with the X button.
    expect(tester.widget<FeedbackMessage>(find.byType(FeedbackMessage)).tone, FeedbackTone.success);
    await tester.tap(find.byTooltip('Dismiss message'));
    await tester.pump();
    expect(find.byType(FeedbackMessage), findsNothing);
  });

  testWidgets('a guest sees only the staff email form, with no Google button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: StaffSignInSection(
              profile: const UserProfile(uid: 'g', role: 'CITIZEN', tier: 1, accountStatus: 'ACTIVE'),
              isEmailSession: false,
              onSignIn: (_, _) async => throw const StaffSignInFailed('Wrong email or password.'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Sign in with Google'), findsNothing);
    expect(find.byTooltip('Show password'), findsOneWidget);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(find.byTooltip('Hide password'), findsOneWidget);

    await tester.tap(find.text('Sign in as staff'));
    await tester.pump();
    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(tester.widget<FeedbackMessage>(find.byType(FeedbackMessage)).tone, FeedbackTone.error);
  });

  testWidgets('a staff sign-in from the Settings sheet closes the sheet', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => SingleChildScrollView(
                  child: StaffSignInSection(
                    profile: _scout,
                    isEmailSession: false,
                    onSignIn: (_, _) async => _admin,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in as staff'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Staff email'), 'crew@example.com');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'secret123');
    await tester.tap(find.text('Sign in as staff'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in as staff'), findsNothing);
  });
}

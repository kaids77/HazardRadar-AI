import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/common/status_style.dart';

void main() {
  Widget wrap(Widget child, {ThemeData? theme}) => MaterialApp(
        theme: theme ?? AppTheme.light(),
        home: Scaffold(body: Center(child: child)),
      );

  testWidgets('FlatBadge.tinted renders borderless soft chromatic fill in light mode', (tester) async {
    await tester.pumpWidget(
      wrap(const FlatBadge.tinted(label: 'High risk', color: AppColors.riskHigh)),
    );

    final container = tester.widget<Container>(find.descendant(
      of: find.byType(FlatBadge),
      matching: find.byType(Container),
    ));
    final decoration = container.decoration! as BoxDecoration;
    final text = tester.widget<Text>(find.text('High risk'));

    expect(decoration.border, isNull);
    expect(decoration.color, AppColors.riskHigh.withValues(alpha: 0.12));
    expect(text.style?.color, AppColors.riskHigh);
  });

  testWidgets('FlatBadge.tinted uses softer opacity for neutral ink in light mode', (tester) async {
    await tester.pumpWidget(
      wrap(const FlatBadge.tinted(label: 'Quarantined', color: AppColors.ink)),
    );

    final container = tester.widget<Container>(find.descendant(
      of: find.byType(FlatBadge),
      matching: find.byType(Container),
    ));
    final decoration = container.decoration! as BoxDecoration;
    final text = tester.widget<Text>(find.text('Quarantined'));

    expect(decoration.border, isNull);
    expect(decoration.color, AppColors.ink.withValues(alpha: 0.085));
    expect(text.style?.color, AppColors.ink);
  });

  testWidgets('FlatBadge.tinted lifts chromatic accents and stays borderless in dark mode', (tester) async {
    await tester.pumpWidget(
      wrap(
        const FlatBadge.tinted(label: 'In progress', color: AppColors.inProgress),
        theme: AppTheme.dark(),
      ),
    );

    final container = tester.widget<Container>(find.descendant(
      of: find.byType(FlatBadge),
      matching: find.byType(Container),
    ));
    final decoration = container.decoration! as BoxDecoration;
    final text = tester.widget<Text>(find.text('In progress'));

    expect(decoration.border, isNull);
    expect(text.style?.color, isNotNull);
    expect(text.style!.color!.computeLuminance(), greaterThan(AppColors.inProgress.computeLuminance()));
    expect(decoration.color?.a, closeTo(0.18, 0.01));
  });

  testWidgets('FlatBadge default constructor renders without a border', (tester) async {
    await tester.pumpWidget(
      wrap(const FlatBadge(label: 'Active', background: AppColors.sage, foreground: AppColors.ink)),
    );

    final container = tester.widget<Container>(find.descendant(
      of: find.byType(FlatBadge),
      matching: find.byType(Container),
    ));
    final decoration = container.decoration! as BoxDecoration;

    expect(decoration.border, isNull);
    expect(decoration.color, AppColors.sage);
  });
}

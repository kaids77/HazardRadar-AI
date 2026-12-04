import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/common/status_style.dart';

void main() {
  Widget wrap(Widget child, {ThemeData? theme}) => MaterialApp(
        theme: theme ?? AppTheme.light(),
        home: Scaffold(body: Center(child: child)),
      );

  testWidgets('FlatBadge.tinted renders a solid fill with readable text in light mode', (tester) async {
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
    expect(decoration.color, AppColors.riskHigh);
    expect(text.style?.color, AppColors.onError);
  });

  testWidgets('FlatBadge.tinted fills neutral ink solid with off-white text', (tester) async {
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
    expect(decoration.color, AppColors.ink);
    expect(text.style?.color, AppColors.cream);
  });

  testWidgets('FlatBadge.tinted stays solid and borderless in dark mode', (tester) async {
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
    expect(decoration.color, AppColors.inProgress);
    expect(text.style?.color, AppColors.cream);
  });

  test('medium risk amber gets black text, low risk green gets off-white', () {
    expect(FlatBadge.readableOn(AppColors.riskMedium), AppColors.onError);
    expect(FlatBadge.readableOn(AppColors.riskLow), AppColors.cream);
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

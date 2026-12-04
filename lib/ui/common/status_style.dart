import 'package:flutter/material.dart';

import '../../models/incident.dart';
import '../../theme/app_theme.dart';

/// Label and flat colors for a report's status badge.
({String label, Color background, Color foreground}) statusStyle(BuildContext context, Incident incident) {
  if (incident.isQuarantined) {
    return (label: 'Disputed', background: context.palette.ink, foreground: context.palette.paper);
  }
  return switch (incident.status) {
    Incident.statusInProgress => (
        label: 'In progress',
        background: AppColors.inProgress,
        foreground: AppColors.onInProgress,
      ),
    Incident.statusResolved => (label: 'Resolved by city', background: context.palette.sage, foreground: context.palette.ink),
    _ => (label: 'Active', background: AppColors.riskHigh, foreground: AppColors.onError),
  };
}

/// Accent color for a status badge ([FlatBadge.tinted]).
Color statusTextColor(BuildContext context, Incident incident) {
  if (incident.isQuarantined) return context.palette.ink;
  return switch (incident.status) {
    Incident.statusInProgress => AppColors.inProgress,
    Incident.statusResolved => AppColors.riskLow,
    _ => AppColors.riskHigh,
  };
}

/// A borderless rounded pill badge with a solid color fill and high-contrast text.
class FlatBadge extends StatelessWidget {
  const FlatBadge({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
  }) : _autoText = false;

  /// Badge filled with [color] at full strength (no opacity). The text is off-white or
  /// black, whichever reads better on that color.
  const FlatBadge.tinted({
    super.key,
    required this.label,
    required Color color,
  })  : background = color,
        foreground = color,
        _autoText = true;

  final String label;
  final Color background;
  final Color foreground;
  final bool _autoText;

  /// Off-white or black, whichever has the higher contrast on [fill].
  static Color readableOn(Color fill) {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
    }

    return contrast(fill, AppColors.cream) >= contrast(fill, AppColors.onError) ? AppColors.cream : AppColors.onError;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: _autoText ? readableOn(background) : foreground,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.15,
              height: 1.2,
            ),
      ),
    );
  }
}

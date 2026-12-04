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

/// A borderless rounded pill badge with a soft tinted background and matching accent text.
class FlatBadge extends StatelessWidget {
  const FlatBadge({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
  })  : _tinted = false,
        _accent = foreground;

  /// Soft, borderless badge tinted from [color] with balanced opacity for light
  /// and dark themes.
  const FlatBadge.tinted({
    super.key,
    required this.label,
    required Color color,
  })  : background = Colors.transparent,
        foreground = color,
        _tinted = true,
        _accent = color;

  final String label;
  final Color background;
  final Color foreground;
  final bool _tinted;
  final Color _accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isNeutral = _accent == context.palette.ink;

    final Color fillColor;
    final Color textColor;
    if (_tinted) {
      if (isDark) {
        final lifted = isNeutral ? _accent : _liftForDark(_accent);
        fillColor = lifted.withValues(alpha: isNeutral ? 0.13 : 0.18);
        textColor = lifted;
      } else {
        fillColor = _accent.withValues(alpha: isNeutral ? 0.085 : 0.12);
        textColor = _accent;
      }
    } else {
      fillColor = background;
      textColor = foreground;
    }

    return Container(
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.15,
              height: 1.2,
            ),
      ),
    );
  }

  /// Gently lifts dark accent hues toward cream in dark mode so tinted badges
  /// stay crisp and readable on dark surfaces.
  static Color _liftForDark(Color color) {
    final luminance = color.computeLuminance();
    final factor = luminance < 0.10 ? 0.42 : (luminance < 0.18 ? 0.30 : 0.22);
    return Color.lerp(color, AppColors.cream, factor) ?? color;
  }
}

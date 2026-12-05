import 'package:flutter/material.dart';

import '../../models/incident.dart';
import '../../theme/app_theme.dart';
import 'map_filter.dart';

/// Rounded search field: filters pins by HZD reference or category, on the device.
class MapSearchField extends StatefulWidget {
  const MapSearchField({super.key, required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<MapSearchField> createState() => _MapSearchFieldState();
}

class _MapSearchFieldState extends State<MapSearchField> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onChanged('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _controller.text.isNotEmpty;
    return Material(
      color: context.palette.paper,
      borderRadius: AppTheme.radiusMd,
      clipBehavior: Clip.antiAlias,
      child: TextField(
        controller: _controller,
        onChanged: (value) {
          setState(() {});
          widget.onChanged(value);
        },
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search: high risk, pothole, HZD id',
          prefixIcon: Icon(Icons.search, color: context.palette.ink),
          suffixIcon: hasText
              ? IconButton(
                  tooltip: 'Clear search',
                  onPressed: _clear,
                  icon: Icon(Icons.close, color: context.palette.ink, size: 20),
                )
              : null,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: AppTheme.radiusMd,
            borderSide: BorderSide(color: context.palette.ink.withValues(alpha: 0.45), width: 1.2),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: AppTheme.radiusMd,
            borderSide: BorderSide(color: context.palette.ink.withValues(alpha: 0.45), width: 1.2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: AppTheme.radiusMd,
            borderSide: BorderSide(color: context.palette.ink, width: 1.6),
          ),
        ),
      ),
    );
  }
}

/// One compact dropdown for the map filters, with live counts. It shows only the
/// chosen filter ("All 8"), so the filters take one small button on a phone screen.
class MapFilterMenu extends StatelessWidget {
  const MapFilterMenu({super.key, required this.incidents, required this.selected, required this.onSelected});

  final List<Incident> incidents;
  final MapFilter selected;
  final ValueChanged<MapFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final counts = countMapFilters(incidents);
    // The same teal fill and light text as a selected chip, from the chip theme.
    final chipTheme = Theme.of(context).chipTheme;
    final fill = chipTheme.selectedColor ?? Theme.of(context).colorScheme.primary;
    final ink = chipTheme.secondaryLabelStyle?.color ?? Theme.of(context).colorScheme.onPrimary;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: ink, fontWeight: FontWeight.w600);
    return PopupMenuButton<MapFilter>(
      tooltip: 'Filter reports',
      initialValue: selected,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
      itemBuilder: (context) => [
        for (final chip in MapFilter.chips)
          PopupMenuItem(
            value: chip,
            child: Row(
              children: [
                Expanded(child: Text('${chip.label} ${counts[chip.key] ?? 0}')),
                if (chip == selected) Icon(Icons.check, size: 18, color: context.palette.ink),
              ],
            ),
          ),
      ],
      child: Container(
        decoration: BoxDecoration(color: fill, borderRadius: AppTheme.radiusMd),
        padding: const EdgeInsets.only(left: 10, right: 4, top: 6, bottom: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.filter_list, size: 16, color: ink),
            const SizedBox(width: 4),
            Text('${selected.label} ${counts[selected.key] ?? 0}', style: style),
            Icon(Icons.arrow_drop_down, size: 20, color: ink),
          ],
        ),
      ),
    );
  }
}

/// Small flat legend for the pin colors.
class MapLegend extends StatelessWidget {
  const MapLegend({super.key});

  static const _entries = [
    ('Low', AppColors.riskLow),
    ('Medium', AppColors.riskMedium),
    ('High', AppColors.riskHigh),
    ('In progress', AppColors.inProgress),
  ];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall;
    return Container(
      decoration: BoxDecoration(
        color: context.palette.paper,
        borderRadius: AppTheme.radiusMd,
        border: Border.all(color: context.palette.ink.withValues(alpha: 0.28), width: 1.2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (label, color) in _entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(label, style: style),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A rounded map action button, sage with an ink icon and subtle border.
class MapSquareButton extends StatelessWidget {
  const MapSquareButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // On (for example while picking a safe-route destination) uses the teal accent of
    // the other main buttons, not black.
    final scheme = Theme.of(context).colorScheme;
    final bg = active ? scheme.primary : palette.sage;
    final fg = active ? scheme.onPrimary : palette.ink;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.radiusMd,
          side: BorderSide(color: active ? scheme.primary : palette.ink.withValues(alpha: 0.3), width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: loading ? null : onPressed,
          borderRadius: AppTheme.radiusMd,
          child: SizedBox(
            width: 48,
            height: 48,
            child: loading
                ? Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
                    ),
                  )
                : Icon(icon, color: fg),
          ),
        ),
      ),
    );
  }
}

/// A rounded label block, for the GPS chip and notices.
class MapLabel extends StatelessWidget {
  const MapLabel({super.key, required this.text, this.color, this.textColor});

  final String text;

  /// Null means the palette's panel color.
  final Color? color;

  /// Null means the palette's text color.
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? context.palette.sage,
        borderRadius: AppTheme.radiusSm,
        border: Border.all(color: (textColor ?? context.palette.ink).withValues(alpha: 0.25)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: textColor ?? context.palette.ink)),
    );
  }
}

/// Rounded red-orange alert for a High-risk hazard. Used for a new report after the map
/// loaded, and for a High hazard within 100 m of the commuter.
class NewHighRiskBanner extends StatelessWidget {
  const NewHighRiskBanner({
    super.key,
    required this.incident,
    required this.onOpen,
    required this.onDismiss,
    this.onDetour,
    this.title = 'New high-risk report',
    this.detail,
    this.dismissTooltip = 'Dismiss',
  });

  final Incident incident;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;
  final VoidCallback? onDetour;
  final String title;

  /// Defaults to "category · reference. Tap to open."
  final String? detail;
  final String dismissTooltip;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.riskHigh,
      borderRadius: AppTheme.radiusMd,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        borderRadius: AppTheme.radiusMd,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.labelLarge?.copyWith(color: AppColors.onError)),
                    Text(
                      detail ?? '${incident.category} · ${incident.reference}. Tap to open.',
                      style: textTheme.bodySmall?.copyWith(color: AppColors.onError),
                    ),
                  ],
                ),
              ),
              if (onDetour != null)
                TextButton(
                  onPressed: onDetour,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.onError,
                    backgroundColor: AppColors.onError.withValues(alpha: 0.12),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusSm),
                  ),
                  child: const Text('Safe route'),
                ),
              IconButton(
                tooltip: dismissTooltip,
                onPressed: onDismiss,
                icon: const Icon(Icons.close, color: AppColors.onError),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

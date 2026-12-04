import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'notification_badge.dart';

/// One sub-tab: its label, and a count badge when [count] is above 0.
typedef SubTab = ({String label, int count, bool urgent});

/// The sage pill tab bar used under Dispatch and My Reports, with a count badge on
/// any tab that has updates. Uses [controller], or the nearest [DefaultTabController].
class SubTabBar extends StatelessWidget {
  const SubTabBar({super.key, required this.tabs, this.controller});

  final List<SubTab> tabs;
  final TabController? controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ColoredBox(
      color: palette.paper,
      child: TabBar(
        controller: controller,
        isScrollable: false,
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        labelColor: palette.ink,
        unselectedLabelColor: palette.ink,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        indicator: BoxDecoration(
          color: palette.sage,
          borderRadius: AppTheme.radiusSm,
          border: Border.all(color: palette.ink.withValues(alpha: 0.25)),
        ),
        indicatorPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: palette.ink.withValues(alpha: 0.18),
        tabs: [
          for (final tab in tabs) Tab(child: _SubTabLabel(label: tab.label, count: tab.count, urgent: tab.urgent)),
        ],
      ),
    );
  }
}

class _SubTabLabel extends StatelessWidget {
  const _SubTabLabel({required this.label, required this.count, required this.urgent});

  final String label;
  final int count;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis);
    if (count <= 0) return text;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2), child: text),
        Positioned(
          right: -12,
          top: -8,
          child: CountBadge(
            key: ValueKey('subtab-badge-$label'),
            count: count,
            urgent: urgent,
            semanticLabel: '$count items in $label',
          ),
        ),
      ],
    );
  }
}

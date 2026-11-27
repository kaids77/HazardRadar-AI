import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/user_profile.dart';
import '../../services/app_settings.dart';
import '../../services/report_limit_policy.dart';
import '../../theme/app_theme.dart';
import '../common/notification_badge.dart';
import '../common/pull_to_refresh.dart';
import '../common/status_style.dart';
import '../common/user_avatar.dart';
import '../map/incident_evidence.dart';

/// The Settings tab: account (name, photo, level), appearance, data, and staff.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.profile,
    required this.settings,
    this.name,
    this.photo,
    this.hasAccount = false,
    this.onAccount,
    this.onEditName,
    this.onChangePhoto,
    this.onCreditName,
    this.staffSection,
    this.onRefresh,
  });

  final UserProfile profile;
  final AppSettings settings;

  /// The name shown for the account. Null falls back to the level title.
  final String? name;
  final Uint8List? photo;

  /// True for Google and staff email accounts. Guests see the Google sign-in instead.
  final bool hasAccount;

  /// Opens the account sheet (Google sign-in for guests, level details otherwise).
  final VoidCallback? onAccount;

  /// Null hides the "Edit name" button.
  final VoidCallback? onEditName;

  /// Null hides the "Change photo" button.
  final VoidCallback? onChangePhoto;

  /// Turns the public "Reported by" credit on or off. Null hides the switch (guests).
  final ValueChanged<bool>? onCreditName;

  /// Extra section for staff sign-in or tools.
  final Widget? staffSection;

  /// Reloads the profile (level, role) on pull-to-refresh.
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final shownName = name ?? profile.tierTitle;
    final reminderCount = TabBadgeTracker.settingsReminderCount(profile, hasAccount: hasAccount);
    final outline = OutlinedButton.styleFrom(
      foregroundColor: palette.ink,
      side: BorderSide(color: palette.ink.withValues(alpha: 0.45), width: 1.2),
      shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
    );
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => PullToRefresh(
        onRefresh: onRefresh ?? () async {},
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                const Text('Account', style: _heading),
                if (reminderCount > 0) ...[
                  const SizedBox(width: 8),
                  CountBadge(
                    key: const ValueKey('settings-account-badge'),
                    count: reminderCount,
                    urgent: profile.accountStatus != UserProfile.accountActive,
                    semanticLabel: '$reminderCount account reminders',
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                UserAvatar(name: hasAccount ? shownName : null, photo: photo, size: 64),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(shownName, style: textTheme.titleLarge, maxLines: 1, softWrap: false),
                      ),
                      Text('${profile.tierTitle} · Level ${profile.tier}', style: textTheme.bodySmall),
                      const SizedBox(height: 6),
                      _AccountStatusBadge(profile: profile),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _DailyReportAllowanceCard(profile: profile),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onEditName != null)
                  OutlinedButton(onPressed: onEditName, style: outline, child: const Text('Edit name')),
                if (onChangePhoto != null)
                  OutlinedButton(onPressed: onChangePhoto, style: outline, child: const Text('Change photo')),
                if (onAccount != null)
                  hasAccount
                      ? TextButton(
                          onPressed: onAccount,
                          style: TextButton.styleFrom(
                            shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
                          ),
                          child: const Text('Level details'),
                        )
                      : ElevatedButton(
                          onPressed: onAccount,
                          style: ElevatedButton.styleFrom(
                            shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
                          ),
                          child: const Text('Sign in with Google'),
                        ),
              ],
            ),
            if (onCreditName != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show my name on my resolved reports'),
                subtitle: Text(
                  'Your name appears in Report transparency only on reports the city resolved. '
                  'Turning it off hides your name.',
                  style: textTheme.bodySmall,
                ),
                value: profile.creditName,
                onChanged: onCreditName,
              ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            const Text('Appearance', style: _heading),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (mode, label) in const [(ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')])
                  ChoiceChip(
                    label: Text(label),
                    selected: settings.themeMode == mode,
                    onSelected: (_) => settings.setThemeMode(mode),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            const Text('Data', style: _heading),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Data saver'),
              subtitle: Text('Report photos load only when you tap them.', style: textTheme.bodySmall),
              value: settings.dataSaver,
              onChanged: settings.setDataSaver,
            ),
            if (staffSection != null) ...[
              const Divider(),
              const SizedBox(height: 16),
              staffSection!,
            ],
          ],
        ),
      ),
    );
  }

  static const _heading = TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 22);
}

class _AccountStatusBadge extends StatelessWidget {
  const _AccountStatusBadge({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = profile.accountStatus;
    final until = profile.suspendedUntil;
    final color = switch (status) {
      UserProfile.accountBanned || UserProfile.accountSuspended => AppColors.riskHigh,
      UserProfile.accountWarned => AppColors.riskMedium,
      _ => AppColors.riskLow,
    };
    final detail = switch (status) {
      UserProfile.accountWarned => 'A moderator issued a warning on this account.',
      UserProfile.accountSuspended =>
        until == null
            ? 'Reporting and voting are paused while this account is suspended.'
            : 'Suspended until ${formatPhilippineTime(until)}.',
      UserProfile.accountBanned => 'Reporting and voting are disabled on this account.',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FlatBadge.outlined(label: status, color: color),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(detail, style: textTheme.bodySmall),
        ],
      ],
    );
  }
}

class _DailyReportAllowanceCard extends StatelessWidget {
  const _DailyReportAllowanceCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final allowance = ReportLimitPolicy.check(profile, DateTime.now());
    final limit = allowance.limit;
    final used = allowance.usedToday;
    final remaining = allowance.remaining;
    final String summary;
    if (!allowance.allowed && (allowance.block == ReportBlock.banned || allowance.block == ReportBlock.suspended)) {
      summary = 'Reporting paused while account is ${profile.accountStatus.toLowerCase()}';
    } else if (limit == null) {
      summary = 'Unlimited daily reports · $used filed today';
    } else {
      summary = '$used of $limit filed today · $remaining remaining (resets at midnight PHT)';
    }
    return Container(
      decoration: BoxDecoration(
        color: palette.sage,
        borderRadius: AppTheme.radiusMd,
        border: Border.all(color: palette.ink.withValues(alpha: 0.22)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Daily report limit', style: textTheme.labelLarge),
          const SizedBox(height: 2),
          Text(summary, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}

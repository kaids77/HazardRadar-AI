import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/user_profile.dart';
import '../../services/app_settings.dart';
import '../../services/report_limit_policy.dart';
import '../../theme/app_theme.dart';
import '../common/google_logo.dart';
import '../common/notification_badge.dart';
import '../common/pull_to_refresh.dart';
import '../common/status_style.dart';
import '../common/user_avatar.dart';
import '../map/incident_evidence.dart';
import 'settings_info_sheets.dart';

/// The Settings tab: grouped cards for account, general preferences, privacy & terms,
/// about, and optional staff tools.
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
    this.onSignOut,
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

  /// Signs a Google or staff email account out (back to a guest). Shown at the very
  /// bottom of Settings, only for accounts. Null hides it.
  final Future<void> Function()? onSignOut;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final shownName = name ?? profile.tierTitle;
    final reminderCount = TabBadgeTracker.settingsReminderCount(profile, hasAccount: hasAccount);
    final outline = OutlinedButton.styleFrom(
      foregroundColor: palette.ink,
      side: BorderSide(color: palette.ink.withValues(alpha: 0.35), width: 1.1),
      shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
    );

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final isDark = settings.themeMode == ThemeMode.dark;
        return PullToRefresh(
          onRefresh: onRefresh ?? () async {},
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              _SettingsCard(
                title: 'ACCOUNT',
                trailingHeader: reminderCount > 0
                    ? CountBadge(
                        key: const ValueKey('settings-account-badge'),
                        count: reminderCount,
                        urgent: profile.accountStatus != UserProfile.accountActive,
                        semanticLabel: '$reminderCount account reminders',
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        UserAvatar(name: hasAccount ? shownName : null, photo: photo, size: 60),
                        const SizedBox(width: 14),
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
                    if (onEditName != null || onChangePhoto != null || onAccount != null) ...[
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
                                : ElevatedButton.icon(
                                    onPressed: onAccount,
                                    style: ElevatedButton.styleFrom(
                                      shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
                                    ),
                                    icon: const GoogleLogo(size: 20),
                                    label: const Text('Sign in with Google'),
                                  ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SettingsCard(
                title: 'GENERAL',
                child: Column(
                  children: [
                    _SettingsToggleRow(
                      key: const ValueKey('settings-theme-toggle'),
                      icon: Icons.contrast,
                      title: 'Theme',
                      subtitle: isDark ? 'Dark mode' : 'Light mode',
                      value: isDark,
                      onChanged: (dark) => settings.setThemeMode(dark ? ThemeMode.dark : ThemeMode.light),
                    ),
                    _SettingsToggleRow(
                      icon: Icons.data_saver_on_outlined,
                      title: 'Data saver',
                      subtitle: 'Report photos load only when you tap them.',
                      value: settings.dataSaver,
                      onChanged: settings.setDataSaver,
                    ),
                    if (onCreditName != null)
                      _SettingsToggleRow(
                        icon: Icons.badge_outlined,
                        title: 'Show my name on my resolved reports',
                        subtitle: 'Your name appears in Report transparency only on resolved reports.',
                        value: profile.creditName,
                        onChanged: onCreditName!,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SettingsCard(
                title: 'PRIVACY',
                child: Column(
                  children: [
                    _SettingsNavRow(
                      icon: Icons.shield_outlined,
                      title: 'Privacy Policy',
                      onTap: () => showPrivacyPolicySheet(context),
                    ),
                    _SettingsNavRow(
                      icon: Icons.description_outlined,
                      title: 'Terms of Service',
                      onTap: () => showTermsOfServiceSheet(context),
                    ),
                    _SettingsNavRow(
                      icon: Icons.verified_user_outlined,
                      title: 'Community Guidelines',
                      onTap: () => showCommunityGuidelinesSheet(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SettingsCard(
                title: 'ABOUT',
                child: Column(
                  children: [
                    _SettingsNavRow(
                      icon: Icons.chat_bubble_outline,
                      title: 'Feedback',
                      onTap: () => showFeedbackSheet(context),
                    ),
                    _SettingsNavRow(
                      icon: Icons.info_outline,
                      title: 'About Us',
                      onTap: () => showAboutUsSheet(context),
                    ),
                  ],
                ),
              ),
              if (staffSection != null) ...[
                const SizedBox(height: 14),
                _SettingsCard(
                  title: 'STAFF',
                  child: _SettingsSheetRow(
                    key: const ValueKey('settings-staff-row'),
                    icon: Icons.badge_outlined,
                    title: 'City staff sign-in',
                    subtitle: 'For city crews and admins only',
                    child: staffSection!,
                  ),
                ),
              ],
              if (hasAccount && onSignOut != null) ...[
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  key: const ValueKey('settings-sign-out'),
                  onPressed: onSignOut,
                  icon: const Icon(Icons.logout, size: 20),
                  label: const Text('Sign out'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error, width: 1.4),
                    shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Your points and reports stay on your account. After signing out you browse as a guest.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.title, required this.child, this.trailingHeader});

  final String title;
  final Widget child;
  final Widget? trailingHeader;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? palette.sage : Colors.white;
    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.ink.withValues(alpha: isDark ? 0.14 : 0.09)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: palette.ink.withValues(alpha: 0.72),
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                    ),
              ),
              if (trailingHeader != null) ...[
                const SizedBox(width: 8),
                trailingHeader!,
              ],
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _SettingsToggleRow extends StatelessWidget {
  const _SettingsToggleRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      secondary: Icon(icon, color: palette.ink, size: 22),
      title: Text(title, style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: textTheme.bodySmall?.copyWith(color: palette.ink.withValues(alpha: 0.7))),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// A settings row that opens [child] in a bottom sheet, like Feedback and About Us,
/// so guests see one quiet row instead of the staff form.
///
/// The sheet shows the newest [child]: when the screen rebuilds (for example after a
/// staff sign-in changes the profile), the open sheet updates too.
class _SettingsSheetRow extends StatefulWidget {
  const _SettingsSheetRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  State<_SettingsSheetRow> createState() => _SettingsSheetRowState();
}

class _SettingsSheetRowState extends State<_SettingsSheetRow> {
  // Not disposed on purpose: an open sheet may still listen after this row leaves the
  // tree (a sign-in can rebuild the whole screen). It holds no resources.
  late final ValueNotifier<Widget> _content = ValueNotifier(widget.child);

  @override
  void didUpdateWidget(covariant _SettingsSheetRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _content.value = widget.child;
  }

  Future<void> _open() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          final palette = sheetContext.palette;
          return SafeArea(
            child: Padding(
              // Keep the fields above the keyboard.
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.ink.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ValueListenableBuilder<Widget>(
                      valueListenable: _content,
                      builder: (_, child, _) => child,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2),
      shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusSm),
      leading: Icon(widget.icon, color: palette.ink, size: 22),
      title: Text(widget.title, style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
      subtitle: Text(
        widget.subtitle,
        style: textTheme.bodySmall?.copyWith(color: palette.ink.withValues(alpha: 0.7)),
      ),
      trailing: Icon(Icons.chevron_right, color: palette.ink.withValues(alpha: 0.55), size: 20),
      onTap: _open,
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  const _SettingsNavRow({required this.icon, required this.title, required this.onTap});

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2),
      shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusSm),
      leading: Icon(icon, color: palette.ink, size: 22),
      title: Text(title, style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
      trailing: Icon(Icons.chevron_right, color: palette.ink.withValues(alpha: 0.55), size: 20),
      onTap: onTap,
    );
  }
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
        FlatBadge.tinted(label: status, color: color),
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
      width: double.infinity,
      decoration: BoxDecoration(
        color: palette.ink.withValues(alpha: 0.06),
        borderRadius: AppTheme.radiusMd,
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

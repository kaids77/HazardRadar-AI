import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../theme/app_theme.dart';
import '../common/app_logo.dart';
import '../common/feedback.dart';

/// Displays the HazardRadar AI Privacy Policy in a scrollable bottom sheet.
Future<void> showPrivacyPolicySheet(BuildContext context) => _showDocSheet(
      context,
      icon: Icons.shield_outlined,
      title: 'Privacy Policy',
      updated: 'Effective November 2026',
      sections: const [
        _DocSection(
          heading: 'Location data',
          body: 'HazardRadar AI uses your GPS location to center the live hazard map, check nearby high-risk '
              'alerts, pin new hazard reports, and plan safe walking detours. Your live location is never '
              'published as a public track.',
        ),
        _DocSection(
          heading: 'Hazard reports & photos',
          body: 'When you file a hazard report, its coordinates, category, summary, and compressed photo evidence '
              'are stored so commuters and city dispatchers can verify and resolve the hazard.',
        ),
        _DocSection(
          heading: 'Account & reporter credit',
          body: 'You can browse and report as an anonymous guest, or sign in with Google to earn trust levels. '
              'Your display name appears on resolved reports in Report transparency only if you turn on '
              '"Show my name on resolved reports." Raw account IDs are never shown publicly.',
        ),
        _DocSection(
          heading: 'Radar AI & routing privacy',
          body: 'Questions to Radar AI include only nearby hazard categories, risk levels, and summaries—never '
              'private reporter notes or personal contact details. Walking routes use OpenStreetMap/OSRM '
              'through an authenticated proxy.',
        ),
      ],
    );

/// Displays the HazardRadar AI Terms of Service (Use of Terms) in a scrollable bottom sheet.
Future<void> showTermsOfServiceSheet(BuildContext context) => _showDocSheet(
      context,
      icon: Icons.description_outlined,
      title: 'Terms of Service',
      updated: 'Effective November 2026',
      sections: const [
        _DocSection(
          heading: '1. Community safety tool',
          body: 'HazardRadar AI is a community-powered street hazard reporting and walking detour assistant. '
              'It is not a replacement for emergency services. For life-threatening emergencies, fires, '
              'or downed live power lines, contact local emergency responders immediately.',
        ),
        _DocSection(
          heading: '2. Responsible reporting',
          body: 'By submitting a report, you agree to share accurate, good-faith observations of real street '
              'hazards (such as potholes, flooding, electrical hazards, obstructions, or broken lighting) '
              'and avoid uploading personal, private, or misleading photos.',
        ),
        _DocSection(
          heading: '3. Verification & moderation',
          body: 'Community votes and city moderators review reports to keep the map trustworthy. Repeated '
              'false, spam, or abusive reports may be quarantined or removed, and may result in an account '
              'warning, temporary suspension, or permanent ban.',
        ),
        _DocSection(
          heading: '4. Route & map disclaimer',
          body: 'Safe walking routes and hazard risk classifications are advisory. Always stay alert to real-time '
              'road, traffic, and weather conditions while commuting.',
        ),
      ],
    );

/// Displays community trust levels and voting rules in a scrollable bottom sheet.
Future<void> showCommunityGuidelinesSheet(BuildContext context) => _showDocSheet(
      context,
      icon: Icons.verified_user_outlined,
      title: 'Community Guidelines',
      updated: 'How trust & verification work',
      sections: const [
        _DocSection(
          heading: 'Trust levels',
          body: 'Guests start as Level 1 Commuter Observers (3 reports/day). Signing in with Google promotes you '
              'to Level 2 Civic Scout (10 reports/day), and helpful verified reports unlock Level 3 Neighborhood '
              'Sentinel with custom focus badges.',
        ),
        _DocSection(
          heading: 'Community voting',
          body: 'Confirming a real hazard adds trust; reports reaching +3 net votes are marked Verified. '
              'Reports downvoted to -3 net votes are moved to Quarantine for moderator review.',
        ),
        _DocSection(
          heading: 'Respectful evidence',
          body: 'Focus photos on the hazard itself and avoid capturing faces, license plates, or private property '
              'interiors whenever possible.',
        ),
      ],
    );

/// Displays the About Us sheet with logo, mission, version, and attributions.
Future<void> showAboutUsSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final textTheme = Theme.of(context).textTheme;
        final palette = context.palette;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          minChildSize: 0.4,
          maxChildSize: 0.88,
          builder: (context, controller) => SafeArea(
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              children: [
                _SheetHandle(color: palette.ink),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const AppLogo(iconSize: 44, showWordmark: false),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'HazardRadar AI',
                            style: TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 24, color: palette.ink),
                          ),
                          Text('Version 1.0.0 · Civic Safety Radar', style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'HazardRadar AI helps commuters and city crews spot, verify, and navigate around everyday '
                  'street hazards—from potholes and flooding to electrical dangers and dark walkways.',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                const _DocSection(
                  heading: 'Our mission',
                  body: 'Turn quick commuter observations into transparent, actionable safety alerts and '
                      'hazard-aware walking routes while giving local responders a clear live dispatch queue.',
                ),
                const _DocSection(
                  heading: 'Map & routing credits',
                  body: 'Map data © OpenStreetMap contributors. Walking routes are computed with OSRM '
                      'and filtered around active High and Medium hazard reports.',
                ),
              ],
            ),
          ),
        );
      },
    );

/// Displays a clean Feedback sheet with a one-tap copy of diagnostic info for bug reports.
Future<void> showFeedbackSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final textTheme = Theme.of(context).textTheme;
        final palette = context.palette;
        final themeLabel = Theme.of(context).brightness == Brightness.dark ? 'Dark' : 'Light';
        final info = 'HazardRadar AI v1.0.0 · Theme: $themeLabel';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SheetHandle(color: palette.ink),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.chat_bubble_outline, color: palette.ink),
                    const SizedBox(width: 10),
                    Text(
                      'Send Feedback',
                      style: TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 22, color: palette.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Spotted a bug, map issue, or have a suggestion to make commuting safer? '
                  'Share your note with the HazardRadar AI team and include your app version below.',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: palette.ink.withValues(alpha: 0.06),
                    borderRadius: AppTheme.radiusSm,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Text(info, style: textTheme.bodySmall?.copyWith(fontFamily: 'monospace')),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Close'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      label: const Text('Copy app info'),
                      onPressed: () {
                        unawaited(Clipboard.setData(ClipboardData(text: info)).catchError((Object _) {}));
                        Navigator.of(context).pop();
                        showSuccess(context, 'App info copied for feedback.');
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

Future<void> _showDocSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String updated,
  required List<_DocSection> sections,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final textTheme = Theme.of(context).textTheme;
        final palette = context.palette;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.68,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (context, controller) => SafeArea(
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              children: [
                _SheetHandle(color: palette.ink),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(icon, color: palette.ink),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 22, color: palette.ink),
                          ),
                          Text(updated, style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final section in sections) section,
              ],
            ),
          ),
        );
      },
    );

class _SheetHandle extends StatelessWidget {
  const _SheetHandle({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _DocSection extends StatelessWidget {
  const _DocSection({required this.heading, required this.body});

  final String heading;
  final String body;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(body, style: textTheme.bodyMedium),
        ],
      ),
    );
  }
}

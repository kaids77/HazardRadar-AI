import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';

import '../../theme/app_theme.dart';
import '../common/app_logo.dart';
import '../common/feedback.dart';

/// Displays the HazardRadar AI Privacy Policy in a scrollable bottom sheet.
Future<void> showPrivacyPolicySheet(BuildContext context) => _showDocSheet(
      context,
      icon: Icons.shield_outlined,
      title: 'Privacy Policy',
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
              'through an authenticated proxy. When you ask about a named place, only that place name is '
              'sent to OpenStreetMap Nominatim to find it on the map.',
        ),
      ],
    );

/// Displays the HazardRadar AI Terms of Service (Use of Terms) in a scrollable bottom sheet.
Future<void> showTermsOfServiceSheet(BuildContext context) => _showDocSheet(
      context,
      icon: Icons.description_outlined,
      title: 'Terms of Service',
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
          body: 'Each vote adds points: 1 from a Level 2 Civic Scout, 2 from a Level 3 Sentinel or city staff. '
              'Reports reaching +3 points are marked Verified. Reports voted down to -3 points are moved to '
              'Quarantine for moderator review.',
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

/// Where Send Feedback delivers notes. The app never sends mail itself: Submit opens the
/// user's own email app with a filled-in draft addressed here.
const feedbackEmail = 'charliemangyao@gmail.com';

/// The choices shown in Send Feedback, in display order.
const feedbackTopics = [
  'I found a bug or a crash.',
  'A hazard, map, or route looks wrong.',
  "I can't figure out how to do something.",
  'I have an idea to make commuting safer.',
  'I love it!',
];

const _feedbackSubject = 'HazardRadar AI feedback';

String _enc(String s) => Uri.encodeComponent(s);

/// Builds the mailto: link for a feedback draft (used on phones, where it opens Gmail or
/// another mail app). Spaces are encoded as %20 (not +), so the draft reads as written.
Uri buildFeedbackMailto({required List<String> topics, required String note, required String appInfo}) =>
    Uri.parse('mailto:$feedbackEmail?subject=${_enc(_feedbackSubject)}'
        '&body=${_enc(buildFeedbackBody(topics: topics, note: note, appInfo: appInfo))}');

/// Builds a Gmail compose link for the same draft. Used in the browser, where a mailto:
/// link silently does nothing on computers that have no default email app.
Uri buildFeedbackGmailUrl({required List<String> topics, required String note, required String appInfo}) =>
    Uri.parse('https://mail.google.com/mail/?view=cm&fs=1&to=${_enc(feedbackEmail)}'
        '&su=${_enc(_feedbackSubject)}'
        '&body=${_enc(buildFeedbackBody(topics: topics, note: note, appInfo: appInfo))}');

/// The plain-text body of a feedback draft: ticked topics, the note, then the app info.
String buildFeedbackBody({required List<String> topics, required String note, required String appInfo}) {
  final body = StringBuffer();
  if (topics.isNotEmpty) {
    body.writeln('How I feel about HazardRadar AI:');
    for (final topic in topics) {
      body.writeln('- $topic');
    }
    body.writeln();
  }
  if (note.trim().isNotEmpty) {
    body
      ..writeln(note.trim())
      ..writeln();
  }
  body.write('($appInfo)');
  return body.toString();
}

/// Displays the Send Feedback form: topic checkboxes and a note, sent through the user's
/// email app to [feedbackEmail].
Future<void> showFeedbackSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const _FeedbackForm(),
    );

class _FeedbackForm extends StatefulWidget {
  const _FeedbackForm();

  @override
  State<_FeedbackForm> createState() => _FeedbackFormState();
}

class _FeedbackFormState extends State<_FeedbackForm> {
  final _selected = <String>{};
  final _note = TextEditingController();
  bool _opening = false;

  /// Set when no email app or browser tab could be opened. Shown inside the sheet,
  /// because a snackbar would appear behind it.
  String? _failedBody;

  bool get _canSubmit => !_opening && (_selected.isNotEmpty || _note.text.trim().isNotEmpty);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final themeLabel = Theme.of(context).brightness == Brightness.dark ? 'Dark' : 'Light';
    final topics = [for (final t in feedbackTopics) if (_selected.contains(t)) t];
    final appInfo = 'HazardRadar AI v1.0.0 · Theme: $themeLabel';
    // Browser: open Gmail in a new tab. Phone: mailto: opens the user's mail app.
    final uri = kIsWeb
        ? buildFeedbackGmailUrl(topics: topics, note: _note.text, appInfo: appInfo)
        : buildFeedbackMailto(topics: topics, note: _note.text, appInfo: appInfo);
    setState(() {
      _opening = true;
      _failedBody = null;
    });
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');
    } catch (_) {
      opened = false;
    }
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).pop();
      showSuccess(context, 'Your email draft is open. Press Send there to share your feedback.');
    } else {
      setState(() {
        _opening = false;
        _failedBody = buildFeedbackBody(topics: topics, note: _note.text, appInfo: appInfo);
      });
    }
  }

  void _copy(String text, String what) {
    unawaited(Clipboard.setData(ClipboardData(text: text)).catchError((Object _) {}));
    showSuccess(context, '$what copied.');
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    return SafeArea(
      child: Padding(
        // Lift the form above the keyboard while the note field is focused.
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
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
                  Expanded(
                    child: Text(
                      'Send Feedback',
                      style: TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 22, color: palette.ink),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                "We'd love to hear from you. How are you feeling about HazardRadar AI?",
                style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              for (final topic in feedbackTopics)
                CheckboxListTile(
                  key: ValueKey('feedback-topic-$topic'),
                  value: _selected.contains(topic),
                  onChanged: (on) => setState(() => on == true ? _selected.add(topic) : _selected.remove(topic)),
                  title: Text(topic, style: textTheme.bodyMedium),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                ),
              const SizedBox(height: 12),
              Text(
                "Anything else you'd like to share?",
                style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('feedback-note'),
                controller: _note,
                minLines: 3,
                maxLines: 6,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: 'I have feedback on…'),
              ),
              Text(
                kIsWeb
                    ? 'Submit opens Gmail in a new tab with this note addressed to the HazardRadar AI team. '
                        'Nothing is sent until you press Send there.'
                    : 'Submit opens your email app with this note addressed to the HazardRadar AI team. '
                        'Nothing is sent until you press Send there.',
                style: textTheme.bodySmall,
              ),
              if (_failedBody != null) ...[
                const SizedBox(height: 12),
                Container(
                  key: const ValueKey('feedback-failed'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.12),
                    borderRadius: AppTheme.radiusSm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Couldn't open an email app. Copy the message and send it to $feedbackEmail "
                        'from any email account.',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.alternate_email, size: 16),
                            label: const Text('Copy email'),
                            onPressed: () => _copy(feedbackEmail, 'Email address'),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.copy_outlined, size: 16),
                            label: const Text('Copy message'),
                            onPressed: () => _copy(_failedBody!, 'Message'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton(
                    onPressed: () => showPrivacyPolicySheet(context),
                    child: const Text('Privacy Policy'),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    key: const ValueKey('feedback-submit'),
                    icon: const Icon(Icons.mail_outline, size: 18),
                    label: const Text('Submit'),
                    onPressed: _canSubmit ? _submit : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showDocSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  String? updated,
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
                          if (updated != null) Text(updated, style: textTheme.bodySmall),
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

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../settings/settings_info_sheets.dart';

/// Mandatory post-sign-in consent gate requiring the user to accept the
/// Privacy Policy, Terms of Use, and Community Guidelines before continuing.
///
/// Non-dismissible: tapping outside or pressing Back does nothing until all
/// three agreements are checked and accepted.
Future<bool> askLegalConsent(BuildContext context) async {
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(canPop: false, child: _LegalConsentDialog()),
  );
  return accepted ?? false;
}

class _LegalConsentDialog extends StatefulWidget {
  const _LegalConsentDialog();

  @override
  State<_LegalConsentDialog> createState() => _LegalConsentDialogState();
}

class _LegalConsentDialogState extends State<_LegalConsentDialog> {
  bool _privacyAccepted = false;
  bool _termsAccepted = false;
  bool _guidelinesAccepted = false;

  bool get _allAccepted => _privacyAccepted && _termsAccepted && _guidelinesAccepted;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
      contentPadding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
      actionsPadding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
      title: Row(
        children: [
          Icon(Icons.verified_user_outlined, color: palette.ink),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Before you continue',
              style: TextStyle(fontFamily: 'DMSerifDisplay', fontSize: 22, color: palette.ink),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Please review and accept our Privacy Policy, Terms of Use, and Community Guidelines before proceeding.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            _PolicyCheckRow(
              key: const ValueKey('consent-privacy'),
              label: 'Privacy Policy',
              checked: _privacyAccepted,
              onChanged: (v) => setState(() => _privacyAccepted = v),
              onRead: () => showPrivacyPolicySheet(context),
            ),
            const SizedBox(height: 8),
            _PolicyCheckRow(
              key: const ValueKey('consent-terms'),
              label: 'Terms of Use',
              checked: _termsAccepted,
              onChanged: (v) => setState(() => _termsAccepted = v),
              onRead: () => showTermsOfServiceSheet(context),
            ),
            const SizedBox(height: 8),
            _PolicyCheckRow(
              key: const ValueKey('consent-guidelines'),
              label: 'Community Guidelines',
              checked: _guidelinesAccepted,
              onChanged: (v) => setState(() => _guidelinesAccepted = v),
              onRead: () => showCommunityGuidelinesSheet(context),
            ),
          ],
        ),
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            key: const ValueKey('consent-accept-button'),
            onPressed: _allAccepted ? () => Navigator.of(context).pop(true) : null,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
            ),
            child: const Text('Accept & Continue'),
          ),
        ),
      ],
    );
  }
}

class _PolicyCheckRow extends StatelessWidget {
  const _PolicyCheckRow({
    super.key,
    required this.label,
    required this.checked,
    required this.onChanged,
    required this.onRead,
  });

  final String label;
  final bool checked;
  final ValueChanged<bool> onChanged;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: palette.ink.withValues(alpha: 0.05),
        borderRadius: AppTheme.radiusSm,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        children: [
          Checkbox(
            value: checked,
            onChanged: (v) => onChanged(v ?? false),
            visualDensity: VisualDensity.compact,
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(!checked),
              child: Text(
                'I accept the $label',
                style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
          ),
          TextButton(
            onPressed: onRead,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Read'),
          ),
        ],
      ),
    );
  }
}

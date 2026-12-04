import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/incident.dart';
import '../../models/user_profile.dart';
import '../../theme/app_theme.dart';

/// Warning shown to owners and staff who open a quarantined report.
class DisputedWarning extends StatelessWidget {
  const DisputedWarning({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: context.palette.ink,
        borderRadius: AppTheme.radiusMd,
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Community disputed report', style: textTheme.titleSmall?.copyWith(color: context.palette.paper)),
          const SizedBox(height: 4),
          Text(
            'Commuters voted this report down to -3 or lower, or a Sentinel flagged it. '
            'It is hidden from the public map until a moderator reviews it.',
            style: textTheme.bodySmall?.copyWith(color: context.palette.paper),
          ),
        ],
      ),
    );
  }
}

/// The report photo, a Load photo button (data saver), or an unavailable notice.
class EvidencePhoto extends StatelessWidget {
  const EvidencePhoto({super.key, required this.photo, required this.onLoad, required this.incident});

  /// Null until the photo is requested.
  final Future<Uint8List?>? photo;
  final VoidCallback onLoad;
  final Incident incident;

  static const double _height = 220;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    if (photo == null) {
      return _panel(context, 
        OutlinedButton(
          onPressed: onLoad,
          style: OutlinedButton.styleFrom(
            foregroundColor: context.palette.ink,
            side: BorderSide(color: context.palette.ink.withValues(alpha: 0.45), width: 1.2),
            shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
          ),
          child: const Text('Load photo'),
        ),
      );
    }
    return FutureBuilder<Uint8List?>(
      future: photo,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) {
          return _panel(context, 
            snapshot.connectionState == ConnectionState.done
                ? const Text('Visual evidence unavailable')
                : const CircularProgressIndicator(),
          );
        }
        return Semantics(
          button: true,
          label: 'View full-screen photo',
          child: InkWell(
            onTap: () => _openFullScreen(context, bytes),
            borderRadius: AppTheme.radiusMd,
            child: ClipRRect(
              borderRadius: AppTheme.radiusMd,
              child: SizedBox(
                height: _height,
                width: double.infinity,
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _panel(context, const Text('Visual evidence unavailable')),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _openFullScreen(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: context.palette.paper,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: IconButton(
                  tooltip: 'Close photo',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: Icon(Icons.close, color: context.palette.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, Widget child) => Container(
        height: _height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: context.palette.sage,
          borderRadius: AppTheme.radiusMd,
          border: Border.all(color: context.palette.ink.withValues(alpha: 0.2)),
        ),
        alignment: Alignment.center,
        child: child,
      );
}

/// Coordinates, time, photo size, the reporter's note and trust level, and the recommended action.
class EvidenceDetails extends StatelessWidget {
  const EvidenceDetails({super.key, required this.incident});

  final Incident incident;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mono = textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    final created = incident.createdAt;
    final bytes = incident.photoBytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${incident.latitude.toStringAsFixed(5)}, ${incident.longitude.toStringAsFixed(5)}'
          '${created == null ? '' : ' · ${formatPhilippineTime(created)}'}'
          '${bytes == null ? '' : ' · ${(bytes / 1024).toStringAsFixed(0)} KB photo'}',
          style: mono,
        ),
        const SizedBox(height: 4),
        Text('Reported by a ${_tierTitle(incident.reporterTier)}', style: textTheme.bodySmall),
        if (incident.note.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Reporter note', style: textTheme.labelMedium),
          Text('"${incident.note}"', style: textTheme.bodyMedium),
        ],
        if (incident.recommendedAction.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: Theme.of(context).colorScheme.primary, width: 3))),
            child: Text('Recommended action: ${incident.recommendedAction}', style: textTheme.bodyMedium),
          ),
        ],
        if (incident.assignedCrew != null) ...[
          const SizedBox(height: 8),
          Text('Assigned: ${incident.assignedCrew}', style: textTheme.bodySmall),
        ],
      ],
    );
  }

  static String _tierTitle(int tier) =>
      UserProfile(uid: '', role: '', tier: tier, accountStatus: '').tierTitle;
}

/// Net vote points against the +3 verification threshold. Level 2 votes count 1 point,
/// Level 3 and up (Sentinels and staff) count 2, as in `voteValues()` in firestore.rules.
class VoteTally extends StatelessWidget {
  const VoteTally({super.key, required this.netVotes});

  final int netVotes;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final verified = netVotes >= Incident.verifiedThreshold;
    final label = verified
        ? 'Verified by the community'
        : '${Incident.verifiedThreshold - netVotes} more points to verify';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Community votes', style: textTheme.labelLarge),
            const Spacer(),
            Text(
              '${netVotes > 0 ? '+' : ''}$netVotes points · $label',
              style: verified
                  ? textTheme.bodySmall?.copyWith(color: AppColors.riskLow, fontWeight: FontWeight.w700)
                  : textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Level 2 votes count 1 point. Level 3 Sentinels and city staff count 2.',
          style: textTheme.bodySmall?.copyWith(color: context.palette.ink.withValues(alpha: 0.7)),
        ),
      ],
    );
  }
}

/// 24-hour Philippine time (UTC+8), for example "18 Nov 09:23 PHT".
/// [withYear] adds the year, for Radar AI, which otherwise guesses one.
String formatPhilippineTime(DateTime time, {bool withYear = false}) {
  final ph = time.toUtc().add(const Duration(hours: 8));
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${ph.day} ${months[ph.month - 1]}${withYear ? ' ${ph.year}' : ''} ${two(ph.hour)}:${two(ph.minute)} PHT';
}

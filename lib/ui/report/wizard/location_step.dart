import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../theme/app_theme.dart';
import '../../map/map_tiles.dart';
import 'report_draft.dart';
import 'wizard_widgets.dart';

/// Step 1: confirm the hazard location. The pin sits under a fixed crosshair;
/// panning the map moves it, up to 100 m from the GPS fix.
class LocationStep extends StatefulWidget {
  const LocationStep({super.key, required this.draft});

  final ReportDraft draft;

  @override
  State<LocationStep> createState() => _LocationStepState();
}

class _LocationStepState extends State<LocationStep> {
  final MapController _map = MapController();
  late final TileProvider _tiles = cachedTileProvider();
  bool _dragging = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _onMapEvent(MapEvent event) {
    if (event is MapEventMoveStart && !_dragging) {
      setState(() => _dragging = true);
      return;
    }
    // Snap the map back onto the clamped pin when a drag ends beyond 100 m.
    if (event is! MapEventMoveEnd && event is! MapEventFlingAnimationEnd) return;
    if (_dragging) setState(() => _dragging = false);
    final pin = widget.draft.pin;
    if (pin == null) return;
    if (const Distance().as(LengthUnit.Meter, event.camera.center, pin) > 0.5) {
      _map.move(pin, event.camera.zoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final fix = draft.fix;
    final pin = draft.pin;
    final textTheme = Theme.of(context).textTheme;
    if (fix == null || pin == null) {
      return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Finding your location...')));
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Confirm the hazard location', style: textTheme.titleMedium),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: AppTheme.radiusLg,
          child: SizedBox(
            height: 260,
            child: RepaintBoundary(
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                      initialCenter: pin,
                      initialZoom: 18,
                      minZoom: 15,
                      maxZoom: 19,
                      interactionOptions: radarInteractionOptions,
                      onPositionChanged: (camera, hasGesture) {
                        if (hasGesture) draft.movePin(camera.center);
                      },
                      onMapEvent: _onMapEvent,
                    ),
                    children: [
                      buildRadarTileLayer(tileProvider: _tiles),
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: fix.position,
                            radius: ReportDraft.maxPinShiftMeters,
                            useRadiusInMeter: true,
                            color: context.palette.ink.withValues(alpha: 0.04),
                            borderColor: context.palette.ink.withValues(alpha: 0.35),
                            borderStrokeWidth: 1.4,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: fix.position,
                            width: 12,
                            height: 12,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: context.palette.ink,
                                shape: BoxShape.circle,
                                border: Border.all(color: context.palette.paper, width: 2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IgnorePointer(child: Center(child: _LocationPin(lifting: _dragging))),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: draft,
          builder: (context, _) {
            final currentPin = draft.pin ?? pin;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                InfoChip(
                  label: 'GPS accuracy',
                  value: fix.accuracyMeters == null ? 'unknown' : '±${fix.accuracyMeters!.round()} m',
                ),
                InfoChip(label: 'Geohash', value: draft.geohash ?? '-'),
                InfoChip(
                  label: 'Position',
                  value: '${currentPin.latitude.toStringAsFixed(5)}, ${currentPin.longitude.toStringAsFixed(5)}',
                ),
                InfoChip(label: 'Moved', value: '${draft.pinShiftMeters.round()} m'),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Text(
          'Drag the map to move the pin, up to 100 m, if the hazard is across the street or just ahead.',
          style: textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Precision drop-pin centered on the exact pinned coordinate: a small target dot
/// marks the street point while a teardrop hazard pin points right at it and lifts
/// smoothly while the user drags the map.
class _LocationPin extends StatelessWidget {
  const _LocationPin({required this.lifting});

  final bool lifting;

  @override
  Widget build(BuildContext context) {
    final paper = context.palette.paper;
    final ink = context.palette.ink;
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Ground shadow ellipse directly at the exact pinned point.
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            width: lifting ? 12 : 16,
            height: lifting ? 5 : 6,
            decoration: BoxDecoration(
              color: ink.withValues(alpha: lifting ? 0.22 : 0.34),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          // Exact center target dot so the user can see the precise spot on the street.
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: AppColors.riskHigh,
              shape: BoxShape.circle,
              border: Border.all(color: paper, width: 1.5),
            ),
          ),
          // Teardrop location pin whose tip meets the exact target dot (lifts while dragging).
          AnimatedPositioned(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            bottom: lifting ? 26 : 19,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.location_on, size: 42, color: paper),
                const Icon(Icons.location_on, size: 36, color: AppColors.riskHigh),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

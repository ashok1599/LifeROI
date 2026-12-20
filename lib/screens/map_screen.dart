import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import '../providers/life_roi_provider.dart';
import '../services/location_tracking_service.dart';

/// Optional OpenStreetMap visual timeline map (zero Google Maps API billing).
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  LifeBucket? _selectedBucket;
  StayPoint? _selectedStay;
  LatLng? _currentLatLng;
  bool _replayMode = false;
  bool _isPlaying = false;
  int _replayIndex = 0;
  Timer? _replayTimer;

  @override
  void initState() {
    super.initState();
    _loadCurrentLocation();
  }

  Future<void> _loadCurrentLocation() async {
    try {
      final hasPerm =
          await LocationTrackingService.instance.hasLocationPermission();
      if (!hasPerm) return;
      final cached = await Geolocator.getLastKnownPosition();
      if (cached != null && mounted) {
        final pos = LatLng(cached.latitude, cached.longitude);
        setState(() => _currentLatLng = pos);
        _mapController.move(pos, 14.0);
      }
      final fresh = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
      if (mounted) {
        final pos = LatLng(fresh.latitude, fresh.longitude);
        setState(() => _currentLatLng = pos);
        if (_selectedStay == null) {
          _mapController.move(pos, 14.0);
        }
      }
    } catch (_) {
      // Map still renders cleanly even if GPS is unavailable.
    }
  }

  @override
  void dispose() {
    _replayTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  void _togglePlay(List<StayPoint> chronoStays) {
    if (chronoStays.isEmpty) return;
    if (_isPlaying) {
      _replayTimer?.cancel();
      setState(() => _isPlaying = false);
      return;
    }
    setState(() {
      _replayMode = true;
      _isPlaying = true;
      if (_replayIndex >= chronoStays.length - 1) {
        _replayIndex = 0;
      }
    });
    _focusReplayStay(chronoStays[_replayIndex]);
    _replayTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      if (!mounted) return;
      if (_replayIndex >= chronoStays.length - 1) {
        _replayTimer?.cancel();
        setState(() => _isPlaying = false);
        return;
      }
      setState(() => _replayIndex++);
      _focusReplayStay(chronoStays[_replayIndex]);
    });
  }

  void _focusReplayStay(StayPoint stay) {
    setState(() => _selectedStay = stay);
    _mapController.move(LatLng(stay.latitude, stay.longitude), 14.5);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LifeRoiProvider>(
      builder: (context, provider, _) {
        final allStays = provider.stays;
        final stays = _selectedBucket == null
            ? allStays
            : allStays.where((s) => s.bucket == _selectedBucket).toList();

        final LatLng center;
        if (_selectedStay != null) {
          center = LatLng(_selectedStay!.latitude, _selectedStay!.longitude);
        } else if (stays.isNotEmpty) {
          center = LatLng(stays.first.latitude, stays.first.longitude);
        } else if (_currentLatLng != null) {
          center = _currentLatLng!;
        } else {
          center = const LatLng(12.9716, 77.5946);
        }

        final points =
            stays.map((s) => LatLng(s.latitude, s.longitude)).toList();
        final chronoStays = stays.reversed.toList();
        final clampedReplayIdx = chronoStays.isEmpty
            ? 0
            : _replayIndex.clamp(0, chronoStays.length - 1);
        final replayPoints = _replayMode && chronoStays.isNotEmpty
            ? chronoStays
                .sublist(0, clampedReplayIdx + 1)
                .map((s) => LatLng(s.latitude, s.longitude))
                .toList()
            : const <LatLng>[];

        return Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 13.0,
                onTap: (_, __) {
                  if (_selectedStay != null) {
                    setState(() => _selectedStay = null);
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.liferoi.app',
                ),
                if (points.length > 1)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: points,
                        strokeWidth: _replayMode ? 2.0 : 3.0,
                        color: _replayMode ? Colors.white24 : Colors.white54,
                      ),
                      if (replayPoints.length > 1)
                        Polyline(
                          points: replayPoints,
                          strokeWidth: 4.5,
                          color: const Color(0xFF22F3A8),
                        ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (_currentLatLng != null)
                      Marker(
                        point: _currentLatLng!,
                        width: 24,
                        height: 24,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF22F3A8),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    const Color(0xFF22F3A8).withOpacity(0.6),
                                blurRadius: 10,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ...stays.map((stay) {
                      final isSelected = _selectedStay?.id == stay.id;
                      return Marker(
                        point: LatLng(stay.latitude, stay.longitude),
                        width: isSelected ? 46 : 38,
                        height: isSelected ? 46 : 38,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _selectedStay = stay);
                            _mapController.move(
                              LatLng(stay.latitude, stay.longitude),
                              14.5,
                            );
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            decoration: BoxDecoration(
                              color: stay.bucket.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected ? Colors.amber : Colors.white,
                                width: isSelected ? 3 : 2,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black45,
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: Icon(
                              stay.bucket.icon,
                              color: Colors.white,
                              size: isSelected ? 22 : 18,
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
            if (allStays.isEmpty)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF121622).withOpacity(0.92),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF22F3A8).withOpacity(0.35),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.my_location_rounded,
                        size: 16,
                        color: Color(0xFF22F3A8),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Live map ready · First stay logs after 10m at a spot',
                          style: TextStyle(fontSize: 12, color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('All (${allStays.length})'),
                        selected: _selectedBucket == null,
                        onSelected: (_) => setState(() {
                          _selectedBucket = null;
                          _selectedStay = null;
                        }),
                      ),
                    ),
                    ...LifeBucket.coreBuckets.map((bucket) {
                      final isSelected = _selectedBucket == bucket;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: Icon(
                            bucket.icon,
                            size: 16,
                            color: bucket.color,
                          ),
                          label: Text(bucket.shortLabel),
                          selected: isSelected,
                          onSelected: (_) => setState(() {
                            _selectedBucket = isSelected ? null : bucket;
                            _selectedStay = null;
                          }),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 16,
              bottom: _selectedStay != null ? 156 : 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton.small(
                    heroTag: 'map_ping_gps',
                    tooltip: 'Ping GPS now',
                    onPressed: () async {
                      final ok = await provider.pingGpsNow();
                      await _loadCurrentLocation();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Live GPS updated'
                                  : 'Enable location permission to ping GPS',
                            ),
                          ),
                        );
                      }
                    },
                    child: const Icon(Icons.gps_fixed_rounded),
                  ),
                  const SizedBox(height: 8),
                  FloatingActionButton.small(
                    heroTag: 'map_recenter',
                    tooltip: 'Recenter on latest stop',
                    onPressed: () {
                      _mapController.move(center, 13.5);
                    },
                    child: const Icon(Icons.my_location_rounded),
                  ),
                ],
              ),
            ),
            if (_selectedStay != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: _StayDetailOverlay(
                  stay: _selectedStay!,
                  onClose: () => setState(() => _selectedStay = null),
                ),
              ),
            if (chronoStays.length > 1)
              Positioned(
                bottom: _selectedStay != null ? 118 : 16,
                left: 12,
                right: 12,
                child: _replayMode
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF121622).withOpacity(0.95),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: const Color(0xFF22F3A8).withOpacity(0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                _isPlaying
                                    ? Icons.pause_circle_filled_rounded
                                    : Icons.play_circle_filled_rounded,
                                color: const Color(0xFF22F3A8),
                                size: 30,
                              ),
                              onPressed: () => _togglePlay(chronoStays),
                              tooltip: _isPlaying ? 'Pause' : 'Play',
                            ),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Time Travel · ${DateFormat('MMM d, h:mm a').format(chronoStays[clampedReplayIdx].startTime)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white70,
                                    ),
                                  ),
                                  Slider(
                                    value: clampedReplayIdx.toDouble(),
                                    min: 0,
                                    max: (chronoStays.length - 1).toDouble(),
                                    divisions: chronoStays.length - 1,
                                    activeColor: const Color(0xFF22F3A8),
                                    onChanged: (v) {
                                      _replayTimer?.cancel();
                                      final idx = v.round();
                                      setState(() {
                                        _isPlaying = false;
                                        _replayIndex = idx;
                                      });
                                      _focusReplayStay(chronoStays[idx]);
                                    },
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _replayTimer?.cancel();
                                setState(() {
                                  _replayMode = false;
                                  _isPlaying = false;
                                });
                              },
                            ),
                          ],
                        ),
                      )
                    : Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonalIcon(
                          onPressed: () {
                            setState(() {
                              _replayMode = true;
                              _replayIndex = 0;
                            });
                            _focusReplayStay(chronoStays.first);
                          },
                          icon: const Icon(Icons.history_toggle_off_rounded,
                              size: 18),
                          label: const Text('Time Travel'),
                        ),
                      ),
              ),
          ],
        );
      },
    );
  }
}

class _StayDetailOverlay extends StatelessWidget {
  final StayPoint stay;
  final VoidCallback onClose;

  const _StayDetailOverlay({required this.stay, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('EEE, MMM d · h:mm a');
    return Card(
      color: const Color(0xFF161B26),
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: stay.bucket.color.withOpacity(0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: stay.bucket.color.withOpacity(0.18),
              child: Icon(stay.bucket.icon, color: stay.bucket.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    stay.effectiveLabel,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${stay.bucket.label} · ${stay.durationMinutes} mins',
                    style: TextStyle(fontSize: 12, color: stay.bucket.color),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateFmt.format(stay.startTime),
                    style: const TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                  if (stay.mood != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${stay.mood!.emoji} ${stay.mood!.label}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: onClose,
              tooltip: 'Close',
            ),
          ],
        ),
      ),
    );
  }
}

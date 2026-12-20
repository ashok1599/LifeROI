import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../models/life_bucket.dart';
import '../models/planned_event.dart';
import '../models/stay_point.dart';
import '../providers/life_roi_provider.dart';
import '../services/geocoding_service.dart';
import '../services/location_tracking_service.dart';

/// Optional OpenStreetMap visual timeline map (zero Google Maps API billing).
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _searchCtrl = TextEditingController();
  LifeBucket? _selectedBucket;
  StayPoint? _selectedStay;
  LatLng? _currentLatLng;
  PlaceSearchResult? _searchedPlace;
  List<PlaceSearchResult> _searchResults = const [];
  bool _searching = false;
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
    _searchCtrl.dispose();
    _replayTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    if (query.trim().length < 2) {
      setState(() {
        _searchResults = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    final results = await GeocodingService.instance.searchPlaces(query);
    if (mounted) {
      setState(() {
        _searchResults = results;
        _searching = false;
      });
    }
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
                  if (_selectedStay != null || _searchResults.isNotEmpty) {
                    setState(() {
                      _selectedStay = null;
                      _searchResults = const [];
                    });
                  }
                },
                onLongPress: (_, latLng) {
                  final place = PlaceSearchResult(
                    displayName:
                        'Pinned Spot (${latLng.latitude.toStringAsFixed(3)}, ${latLng.longitude.toStringAsFixed(3)})',
                    shortName: 'Pinned Spot',
                    latitude: latLng.latitude,
                    longitude: latLng.longitude,
                  );
                  setState(() {
                    _searchedPlace = place;
                    _searchResults = const [];
                  });
                  _showPlanEventDialog(context, provider, place);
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
                    if (_searchedPlace != null)
                      Marker(
                        point: LatLng(
                          _searchedPlace!.latitude,
                          _searchedPlace!.longitude,
                        ),
                        width: 44,
                        height: 44,
                        child: GestureDetector(
                          onTap: () => _showPlanEventDialog(
                            context,
                            provider,
                            _searchedPlace!,
                          ),
                          child: const Icon(
                            Icons.location_on_rounded,
                            color: Color(0xFF22F3A8),
                            size: 38,
                          ),
                        ),
                      ),
                    ...provider.plannedEvents.map((ev) {
                      final color = ev.status == PlannedEventStatus.completed
                          ? const Color(0xFF22F3A8)
                          : (ev.status == PlannedEventStatus.missed
                              ? Colors.redAccent
                              : const Color(0xFFFBBF24));
                      return Marker(
                        point: LatLng(ev.latitude, ev.longitude),
                        width: 36,
                        height: 36,
                        child: GestureDetector(
                          onTap: () => _showPlansSheet(context, provider),
                          child: CircleAvatar(
                            backgroundColor: color,
                            child: const Icon(
                              Icons.flag_rounded,
                              color: Colors.black,
                              size: 18,
                            ),
                          ),
                        ),
                      );
                    }),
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
            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: _runSearch,
                          decoration: InputDecoration(
                            hintText: 'Search place or long-press map to plan...',
                            hintStyle: const TextStyle(
                              fontSize: 12,
                              color: Colors.white54,
                            ),
                            prefixIcon: const Icon(Icons.search_rounded, size: 18),
                            suffixIcon: _searching
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : (_searchCtrl.text.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.close_rounded,
                                            size: 18),
                                        onPressed: () {
                                          _searchCtrl.clear();
                                          setState(() {
                                            _searchResults = const [];
                                            _searchedPlace = null;
                                          });
                                        },
                                      )
                                    : null),
                            filled: true,
                            fillColor:
                                const Color(0xFF121622).withOpacity(0.95),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: () => _showPlansSheet(context, provider),
                        icon: const Icon(Icons.flag_rounded, size: 16),
                        label: Text(
                          provider.achievementStats.resolvedCount > 0
                              ? '${provider.achievementStats.percent}%'
                              : 'Plans (${provider.upcomingEvents.length})',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  if (_searchResults.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF121622).withOpacity(0.97),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: _searchResults.map((res) {
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.place_outlined, size: 18),
                            title: Text(
                              res.shortName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              res.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                            onTap: () {
                              setState(() {
                                _searchedPlace = res;
                                _searchResults = const [];
                              });
                              _mapController.move(
                                LatLng(res.latitude, res.longitude),
                                15.0,
                              );
                            },
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            ),
            if (_searchedPlace != null && _searchResults.isEmpty)
              Positioned(
                top: 112,
                left: 12,
                right: 12,
                child: Card(
                  color: const Color(0xFF121622).withOpacity(0.95),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          color: Color(0xFF22F3A8),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _searchedPlace!.shortName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () => _showPlanEventDialog(
                            context,
                            provider,
                            _searchedPlace!,
                          ),
                          child: const Text('Plan Event'),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () =>
                              setState(() => _searchedPlace = null),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (allStays.isEmpty)
              Positioned(
                top: 64,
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
              top: 64,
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
              child: FloatingActionButton.small(
                heroTag: 'map_recenter',
                tooltip: 'Update GPS & Recenter',
                onPressed: () async {
                  final ok = await provider.pingGpsNow();
                  await _loadCurrentLocation();
                  if (_currentLatLng != null) {
                    _mapController.move(_currentLatLng!, 14.0);
                  } else {
                    _mapController.move(center, 13.5);
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Live GPS updated & recentered'
                              : 'Recentered on latest stop',
                        ),
                      ),
                    );
                  }
                },
                child: const Icon(Icons.my_location_rounded),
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
                        alignment: Alignment.centerLeft,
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
                    stay.placeLabel,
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

Future<void> _showPlanEventDialog(
  BuildContext context,
  LifeRoiProvider provider,
  PlaceSearchResult place,
) async {
  final titleCtrl = TextEditingController();
  var bucket = LifeBucket.thirdPlaceSocial;
  var scheduledAt = DateTime.now().add(const Duration(hours: 2));
  var durationMins = 60;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Text('Plan at ${place.shortName}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Event title (e.g. Gym Session, Coffee)',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<LifeBucket>(
                value: bucket,
                decoration: const InputDecoration(labelText: 'Category'),
                items: LifeBucket.coreBuckets
                    .map(
                      (b) => DropdownMenuItem(
                        value: b,
                        child: Text(b.shortLabel),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => bucket = v);
                },
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_rounded),
                title: Text(DateFormat('EEE, MMM d · h:mm a').format(scheduledAt)),
                trailing: const Text('Change'),
                onTap: () async {
                  final date = await showDatePicker(
                    context: ctx,
                    initialDate: scheduledAt,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 90)),
                  );
                  if (date == null || !ctx.mounted) return;
                  final time = await showTimePicker(
                    context: ctx,
                    initialTime: TimeOfDay.fromDateTime(scheduledAt),
                  );
                  if (time == null) return;
                  setDialogState(() {
                    scheduledAt = DateTime(
                      date.year,
                      date.month,
                      date.day,
                      time.hour,
                      time.minute,
                    );
                  });
                },
              ),
              DropdownButtonFormField<int>(
                value: durationMins,
                decoration: const InputDecoration(labelText: 'Duration'),
                items: const [30, 60, 90, 120]
                    .map(
                      (m) => DropdownMenuItem(value: m, child: Text('$m mins')),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => durationMins = v);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await provider.addPlannedEvent(
                title: titleCtrl.text.trim().isEmpty
                    ? place.shortName
                    : titleCtrl.text.trim(),
                placeName: place.shortName,
                latitude: place.latitude,
                longitude: place.longitude,
                bucket: bucket,
                scheduledAt: scheduledAt,
                durationMinutes: durationMins,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Planned "${place.shortName}"!'),
                  ),
                );
              }
            },
            child: const Text('Save Plan'),
          ),
        ],
      ),
    ),
  );
}

void _showPlansSheet(BuildContext context, LifeRoiProvider provider) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF0E131D),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Consumer<LifeRoiProvider>(
      builder: (ctx, p, _) {
        final stats = p.achievementStats;
        final events = p.plannedEvents;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Planned Events & Achievement Ratio',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF22F3A8).withOpacity(0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          stats.resolvedCount == 0
                              ? 'No completed/missed events yet'
                              : '${stats.percent}% Achievement Ratio',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF22F3A8),
                          ),
                        ),
                        Text(
                          '${stats.completedCount}/${stats.resolvedCount} achieved · ${stats.upcomingCount} upcoming',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: stats.ratio,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(8),
                      backgroundColor: Colors.white12,
                      color: const Color(0xFF22F3A8),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (events.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Search a place on the map or long-press any spot to plan an upcoming event.',
                    style: TextStyle(fontSize: 13, color: Colors.white60),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: events.length,
                    itemBuilder: (_, i) {
                      final ev = events[i];
                      final fmt = DateFormat('EEE, MMM d · h:mm a');
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          ev.status == PlannedEventStatus.completed
                              ? Icons.check_circle_rounded
                              : (ev.status == PlannedEventStatus.missed
                                  ? Icons.cancel_rounded
                                  : Icons.flag_rounded),
                          color: ev.status == PlannedEventStatus.completed
                              ? const Color(0xFF22F3A8)
                              : (ev.status == PlannedEventStatus.missed
                                  ? Colors.redAccent
                                  : const Color(0xFFFBBF24)),
                        ),
                        title: Text(
                          ev.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          '${ev.placeName} · ${fmt.format(ev.scheduledAt)}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (ev.status == PlannedEventStatus.planned)
                              IconButton(
                                icon: const Icon(
                                  Icons.check_rounded,
                                  color: Color(0xFF22F3A8),
                                  size: 20,
                                ),
                                tooltip: 'Mark Achieved',
                                onPressed: () => p.setPlannedEventStatus(
                                  ev.id,
                                  PlannedEventStatus.completed,
                                ),
                              ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: Colors.white54,
                              ),
                              onPressed: () => p.deletePlannedEvent(ev.id),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

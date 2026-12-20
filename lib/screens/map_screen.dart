import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import '../providers/life_roi_provider.dart';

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

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LifeRoiProvider>(
      builder: (context, provider, _) {
        final allStays = provider.stays;
        if (allStays.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.map_outlined,
                    size: 52,
                    color: Colors.white38,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Places Map',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your visited stops and transit paths will appear here once stay points are logged.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonal(
                    onPressed: provider.loadDemoData,
                    child: const Text('Load 7-Day Demo Data'),
                  ),
                ],
              ),
            ),
          );
        }

        final stays = _selectedBucket == null
            ? allStays
            : allStays.where((s) => s.bucket == _selectedBucket).toList();
        final focusStay = _selectedStay ??
            (stays.isNotEmpty ? stays.first : allStays.first);
        final center = LatLng(focusStay.latitude, focusStay.longitude);
        final points =
            stays.map((s) => LatLng(s.latitude, s.longitude)).toList();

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
                        strokeWidth: 3.0,
                        color: Colors.white54,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: stays.map((stay) {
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
                  }).toList(),
                ),
              ],
            ),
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
              child: FloatingActionButton.small(
                heroTag: 'map_recenter',
                tooltip: 'Recenter on latest stop',
                onPressed: () {
                  _mapController.move(center, 13.5);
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

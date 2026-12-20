import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../models/known_place.dart';
import '../models/life_bucket.dart';
import '../providers/life_roi_provider.dart';
import '../services/location_tracking_service.dart';

class SavedPlacesScreen extends StatelessWidget {
  const SavedPlacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved Places'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_current_place',
        backgroundColor: const Color(0xFF22F3A8),
        foregroundColor: const Color(0xFF080A0F),
        onPressed: () => _addCurrentLocation(context),
        icon: const Icon(Icons.my_location_rounded),
        label: const Text(
          'Add This Spot',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Consumer<LifeRoiProvider>(
        builder: (context, provider, _) {
          final places = provider.knownPlaces;
          if (places.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No saved places yet. Tag a spot from your Timeline and future visits will auto-tag.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white60),
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: places.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final place = places[i];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: place.bucket.color.withOpacity(0.18),
                    child: Icon(place.bucket.icon, color: place.bucket.color),
                  ),
                  title: Text(
                    place.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${place.bucket.label} · ${place.visitCount} ${place.visitCount == 1 ? 'visit' : 'visits'}',
                    style: const TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        tooltip: 'Edit place',
                        onPressed: () =>
                            _showEditDialog(context, provider, place),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: Colors.redAccent,
                        ),
                        tooltip: 'Delete place',
                        onPressed: () => provider.deleteKnownPlace(place.id),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _showEditDialog(
    BuildContext context,
    LifeRoiProvider provider,
    KnownPlace place,
  ) {
    final controller = TextEditingController(text: place.name);
    var selected = place.bucket;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: const Text('Edit Saved Place'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: 'Place Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: LifeBucket.coreBuckets.map((bucket) {
                      return ChoiceChip(
                        avatar: Icon(bucket.icon, size: 16),
                        label: Text(bucket.shortLabel),
                        selected: selected == bucket,
                        onSelected: (_) => setState(() => selected = bucket),
                      );
                    }).toList(),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final name = controller.text.trim();
                    if (name.isEmpty) return;
                    await provider.updateKnownPlace(
                      KnownPlace(
                        id: place.id,
                        name: name,
                        bucket: selected,
                        latitude: place.latitude,
                        longitude: place.longitude,
                        radiusMeters: place.radiusMeters,
                        address: place.address,
                        visitCount: place.visitCount,
                        createdAt: place.createdAt,
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _addCurrentLocation(BuildContext context) async {
    final provider = context.read<LifeRoiProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final hasPerm =
        await LocationTrackingService.instance.requestLocationPermissions();
    if (!hasPerm) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Location permission is needed to add this spot')),
      );
      return;
    }

    Position? pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      );
    } catch (_) {
      pos = null;
    }
    if (pos == null || !context.mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not read GPS location right now')),
      );
      return;
    }

    final controller = TextEditingController(text: 'Home');
    var selected = LifeBucket.home;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: const Text('Save Current Spot'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Place Name (e.g. Home, Office, Gym)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: LifeBucket.coreBuckets.map((bucket) {
                      return ChoiceChip(
                        avatar: Icon(bucket.icon, size: 16),
                        label: Text(bucket.shortLabel),
                        selected: selected == bucket,
                        onSelected: (_) => setState(() => selected = bucket),
                      );
                    }).toList(),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final name = controller.text.trim();
                    if (name.isEmpty) return;
                    await provider.updateKnownPlace(
                      KnownPlace(
                        id: const Uuid().v4(),
                        name: name,
                        bucket: selected,
                        latitude: pos!.latitude,
                        longitude: pos.longitude,
                        visitCount: 1,
                        createdAt: DateTime.now(),
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    messenger.showSnackBar(
                      SnackBar(content: Text('Saved "$name" (${selected.label})')),
                    );
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

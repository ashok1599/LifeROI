import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/life_bucket.dart';

class VibePreset {
  final String id;
  final String emoji;
  final String label;
  final LifeBucket bucket;

  const VibePreset({
    required this.id,
    required this.emoji,
    required this.label,
    required this.bucket,
  });
}

class VibeCheckEntry {
  final String id;
  final String emoji;
  final String label;
  final LifeBucket bucket;
  final DateTime timestamp;
  final DateTime expiresAt;
  final String? note;
  final String? photoPath;

  VibeCheckEntry({
    required this.id,
    required this.emoji,
    required this.label,
    required this.bucket,
    required this.timestamp,
    DateTime? expiresAt,
    this.note,
    this.photoPath,
  }) : expiresAt = expiresAt ?? timestamp.add(const Duration(hours: 24));

  bool isExpired([DateTime? now]) => (now ?? DateTime.now()).isAfter(expiresAt);

  String remainingLabel([DateTime? now]) {
    final diff = expiresAt.difference(now ?? DateTime.now());
    if (diff.isNegative) return 'Expired';
    if (diff.inHours >= 1) return '${diff.inHours}h left';
    final mins = diff.inMinutes.clamp(1, 59);
    return '${mins}m left';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'emoji': emoji,
        'label': label,
        'bucket': bucket.name,
        'ts': timestamp.toIso8601String(),
        'exp': expiresAt.toIso8601String(),
        if (note != null && note!.isNotEmpty) 'note': note,
        if (photoPath != null && photoPath!.isNotEmpty) 'photo': photoPath,
      };

  factory VibeCheckEntry.fromJson(Map<String, dynamic> json) {
    final bucketName = (json['bucket'] as String?) ?? LifeBucket.home.name;
    final bucket = LifeBucket.values.firstWhere(
      (b) => b.name == bucketName,
      orElse: () => LifeBucket.home,
    );
    final ts =
        DateTime.tryParse((json['ts'] as String?) ?? '') ?? DateTime.now();
    final exp = DateTime.tryParse((json['exp'] as String?) ?? '') ??
        ts.add(const Duration(hours: 24));
    return VibeCheckEntry(
      id: (json['id'] as String?) ?? '',
      emoji: (json['emoji'] as String?) ?? '✨',
      label: (json['label'] as String?) ?? 'Check-In',
      bucket: bucket,
      timestamp: ts,
      expiresAt: exp,
      note: json['note'] as String?,
      photoPath: json['photo'] as String?,
    );
  }
}

/// BeReal-style 1-Tap Vibe Check persistence for the modern journal ring.
class VibeCheckService {
  VibeCheckService._();
  static final VibeCheckService instance = VibeCheckService._();

  static const String _storageKey = 'vibe_checks_v1';

  static const List<VibePreset> presets = [
    VibePreset(
      id: 'deep_focus',
      emoji: '🔥',
      label: 'Deep Focus',
      bucket: LifeBucket.workClient,
    ),
    VibePreset(
      id: 'reading',
      emoji: '📖',
      label: 'Reading',
      bucket: LifeBucket.home,
    ),
    VibePreset(
      id: 'movement',
      emoji: '🏃',
      label: 'Movement',
      bucket: LifeBucket.fitness,
    ),
    VibePreset(
      id: 'unplugged',
      emoji: '🧘',
      label: 'Unplugged',
      bucket: LifeBucket.home,
    ),
    VibePreset(
      id: 'social',
      emoji: '💬',
      label: 'Social',
      bucket: LifeBucket.thirdPlaceSocial,
    ),
    VibePreset(
      id: 'doomscrolling',
      emoji: '📱',
      label: 'Doomscrolling',
      bucket: LifeBucket.home,
    ),
  ];

  Future<List<VibeCheckEntry>> loadEntries({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final ref = now ?? DateTime.now();
      final list = jsonDecode(raw) as List<dynamic>;
      final parsed = list
          .whereType<Map<String, dynamic>>()
          .map(VibeCheckEntry.fromJson)
          .toList();

      final active = <VibeCheckEntry>[];
      var purged = false;
      for (final entry in parsed) {
        if (entry.isExpired(ref)) {
          purged = true;
          if (entry.photoPath != null && entry.photoPath!.isNotEmpty) {
            try {
              final f = File(entry.photoPath!);
              if (f.existsSync()) f.deleteSync();
            } catch (_) {}
          }
        } else {
          active.add(entry);
        }
      }

      if (purged) {
        await prefs.setString(
          _storageKey,
          jsonEncode(active.map((e) => e.toJson()).toList()),
        );
      }

      active.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return active;
    } catch (_) {
      return const [];
    }
  }

  Future<List<VibeCheckEntry>> loadTodayEntries({DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final all = await loadEntries(now: ref);
    return all
        .where(
          (e) =>
              e.timestamp.year == ref.year &&
              e.timestamp.month == ref.month &&
              e.timestamp.day == ref.day,
        )
        .toList();
  }

  Future<VibeCheckEntry> logVibe({
    required VibePreset preset,
    String? note,
    String? photoPath,
    Duration ttl = const Duration(hours: 24),
    DateTime? now,
  }) async {
    final ts = now ?? DateTime.now();
    final entry = VibeCheckEntry(
      id: 'vibe_${ts.millisecondsSinceEpoch}',
      emoji: preset.emoji,
      label: preset.label,
      bucket: preset.bucket,
      timestamp: ts,
      expiresAt: ts.add(ttl),
      note: note?.trim().isEmpty == true ? null : note?.trim(),
      photoPath: photoPath?.trim().isEmpty == true ? null : photoPath?.trim(),
    );
    final current = await loadEntries(now: ts);
    final updated = [entry, ...current].take(60).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(updated.map((e) => e.toJson()).toList()),
    );
    return entry;
  }
}

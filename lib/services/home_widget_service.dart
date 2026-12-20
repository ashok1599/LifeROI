import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/life_bucket.dart';
import '../models/weekly_digest.dart';
import 'gamification_service.dart';

/// Syncs summary stats to SharedPreferences and refreshes the Android
/// Home-Screen Widget when available.
class HomeWidgetService {
  HomeWidgetService._();
  static final HomeWidgetService instance = HomeWidgetService._();

  static const MethodChannel _channel = MethodChannel('com.liferoi.app/widget');

  Future<void> updateWidget({
    required GamificationProfile gamification,
    required int weeklyReclaimedMinutes,
    WeeklyDigest? digest,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('widget_level', gamification.level);
    await prefs.setInt('widget_streak', gamification.streakDays);
    await prefs.setInt('widget_reclaimed_mins', weeklyReclaimedMinutes);

    var topBucketLabel = '';
    if (digest != null && digest.totalTrackedStayDuration > Duration.zero) {
      final topBucket = LifeBucket.coreBuckets.reduce((a, b) {
        final da = digest.bucketDurations[a] ?? Duration.zero;
        final db = digest.bucketDurations[b] ?? Duration.zero;
        return da >= db ? a : b;
      });
      topBucketLabel = topBucket.shortLabel;
    }
    await prefs.setString('widget_top_bucket', topBucketLabel);

    try {
      await _channel.invokeMethod('refresh');
    } on MissingPluginException {
      // No-op on non-Android platforms or in widget tests.
    } catch (_) {
      // Ignore platform errors if widget is not pinned.
    }
  }
}

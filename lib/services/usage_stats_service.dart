import 'package:flutter/services.dart';

class SocialUsageSummary {
  final bool hasPermission;
  final int? socialMinutesLast24h;

  const SocialUsageSummary({
    required this.hasPermission,
    this.socialMinutesLast24h,
  });

  String get formattedHours {
    final mins = socialMinutesLast24h ?? 0;
    return (mins / 60.0).toStringAsFixed(1);
  }
}

/// Reads local Android UsageStatsManager for common social/video apps.
/// Never sends app usage data to any external server.
class UsageStatsService {
  UsageStatsService._();
  static final UsageStatsService instance = UsageStatsService._();

  static const MethodChannel _channel = MethodChannel('com.liferoi.app/usage');

  Future<bool> hasPermission() async {
    try {
      final res = await _channel.invokeMethod<bool>('hasPermission');
      return res ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openUsageSettings() async {
    try {
      await _channel.invokeMethod<bool>('openSettings');
    } catch (_) {
      // Ignore on unsupported platforms.
    }
  }

  Future<SocialUsageSummary> getSocialUsageSummary() async {
    final permitted = await hasPermission();
    if (!permitted) {
      return const SocialUsageSummary(hasPermission: false);
    }
    try {
      final mins = await _channel.invokeMethod<int>('getSocialMinutesToday');
      return SocialUsageSummary(
        hasPermission: true,
        socialMinutesLast24h: mins ?? 0,
      );
    } catch (_) {
      return const SocialUsageSummary(hasPermission: true, socialMinutesLast24h: 0);
    }
  }
}

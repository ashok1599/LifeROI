import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import 'api_gateway_client.dart';

class IfThenRule {
  final bool enabled;
  final LifeBucket bucket;
  final int minMinutes;
  final int afterHour; // 0 = anytime, 18 = after 6 PM, 20 = after 8 PM, etc.
  final String suggestion;

  const IfThenRule({
    required this.enabled,
    required this.bucket,
    required this.minMinutes,
    required this.afterHour,
    required this.suggestion,
  });

  static const defaultRule = IfThenRule(
    enabled: false,
    bucket: LifeBucket.home,
    minMinutes: 90,
    afterHour: 20,
    suggestion: '15-Min Walk or Reading',
  );

  bool matches(StayPoint stay, DateTime now) {
    if (!enabled) return false;
    if (stay.bucket != bucket) return false;
    if (stay.durationMinutes < minMinutes) return false;
    if (afterHour > 0 && now.hour < afterHour) return false;
    if (stay.activities.isNotEmpty) return false;
    return true;
  }

  String get summary {
    final timePart = afterHour > 0
        ? ' after ${afterHour > 12 ? '${afterHour - 12} PM' : '$afterHour AM'}'
        : '';
    return 'If at ${bucket.shortLabel} > ${minMinutes}m$timePart → $suggestion';
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'bucket': bucket.name,
        'minMinutes': minMinutes,
        'afterHour': afterHour,
        'suggestion': suggestion,
      };

  factory IfThenRule.fromJson(Map<String, dynamic> json) {
    final bucketName = json['bucket'] as String?;
    return IfThenRule(
      enabled: json['enabled'] as bool? ?? false,
      bucket: LifeBucket.values.firstWhere(
        (b) => b.name == bucketName,
        orElse: () => LifeBucket.home,
      ),
      minMinutes: (json['minMinutes'] as num?)?.toInt() ?? 90,
      afterHour: (json['afterHour'] as num?)?.toInt() ?? 20,
      suggestion: (json['suggestion'] as String?) ?? '15-Min Walk or Reading',
    );
  }
}

/// Persists and evaluates the user's personal "If-Then" anti-scroll rule.
class IfThenRuleService {
  IfThenRuleService._();
  static final IfThenRuleService instance = IfThenRuleService._();

  static const String _prefsKey = 'custom_if_then_rule_v1';

  Future<IfThenRule> loadRule() async {
    final prefs = await SharedPreferences.getInstance();
    final remote = await ApiGatewayClient.instance.fetchIfThenRule();
    if (remote != null) {
      await prefs.setString(_prefsKey, jsonEncode(remote));
      return IfThenRule.fromJson(remote);
    }
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return IfThenRule.defaultRule;
    try {
      return IfThenRule.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return IfThenRule.defaultRule;
    }
  }

  Future<void> saveRule(IfThenRule rule) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = rule.toJson();
    await prefs.setString(_prefsKey, jsonEncode(payload));
    await ApiGatewayClient.instance.saveIfThenRule(payload);
  }
}

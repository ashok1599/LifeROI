import 'dart:convert';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';
import '../models/weekly_digest.dart';
import 'api_gateway_client.dart';
import 'place_activity_service.dart';

/// "Ask My Week" — sends ONLY a coordinate-stripped JSON summary of labeled
/// stay points and transit legs to Gemini. Raw GPS coordinates never leave the device.
class GeminiInsightsService {
  GeminiInsightsService._();
  static final GeminiInsightsService instance = GeminiInsightsService._();

  static const String _apiKeyPref = 'gemini_api_key';

  Future<String?> getApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getString(_apiKeyPref);
    if (key == null || key.trim().isEmpty) return null;
    return key.trim();
  }

  Future<void> setApiKey(String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiKeyPref, apiKey.trim());
  }

  /// Builds the privacy-preserving payload with zero coordinates.
  static Map<String, dynamic> buildCoordinateStrippedPayload({
    required List<StayPoint> stays,
    required List<TransitLeg> legs,
  }) {
    return {
      'stays': stays.map((s) => s.toCoordinateStrippedJson()).toList(),
      'transit_legs': legs.map((l) => l.toCoordinateStrippedJson()).toList(),
    };
  }

  Future<String> askMyWeek({
    required String question,
    required List<StayPoint> stays,
    required List<TransitLeg> legs,
  }) async {
    final apiKey = await getApiKey();

    // Try AI Insights microservice via API Gateway first; fall back to on-device SDK if offline.
    final remoteAnswer = await ApiGatewayClient.instance.askInsights(
      question: question,
      stays: stays,
      legs: legs,
      geminiApiKey: apiKey,
    );
    if (remoteAnswer != null && remoteAnswer.isNotEmpty) {
      return remoteAnswer;
    }

    if (apiKey == null) {
      return answerLocally(question: question, stays: stays, legs: legs);
    }

    final payload = buildCoordinateStrippedPayload(stays: stays, legs: legs);
    final jsonSummary = const JsonEncoder.withIndent('  ').convert(payload);

    final model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: apiKey,
      systemInstruction: Content.system(
        'You are LifeROI, a concise, insightful personal time auditor. '
        'Answer the user\'s question strictly based on the coordinate-stripped '
        'stay points and transit legs JSON provided. Highlight patterns in time '
        'allocation, commuting cost, and energy/mood where relevant. '
        'Keep answers clear, specific, and grounded in the numbers.',
      ),
    );

    final prompt = '''
Here is my coordinate-stripped LifeROI activity log:
```json
$jsonSummary
```

Question: $question
''';

    try {
      final response = await model.generateContent([Content.text(prompt)]);
      return response.text?.trim() ??
          answerLocally(question: question, stays: stays, legs: legs);
    } catch (_) {
      return answerLocally(question: question, stays: stays, legs: legs);
    }
  }

  /// Offline, zero-API-key Q&A engine computed strictly on-device.
  static String answerLocally({
    required String question,
    required List<StayPoint> stays,
    required List<TransitLeg> legs,
  }) {
    if (stays.isEmpty) {
      return 'No stays logged yet. Load 7-Day Demo Data in Settings or let Auto-Pilot record your first stops.';
    }

    final q = question.toLowerCase();
    final now = DateTime.now();
    final weekStart = now.subtract(const Duration(days: 7));
    final weekStays =
        stays.where((s) => !s.startTime.isBefore(weekStart)).toList();
    final targetStays = weekStays.isNotEmpty ? weekStays : stays;
    final weekLegs =
        legs.where((l) => !l.startTime.isBefore(weekStart)).toList();
    final targetLegs = weekLegs.isNotEmpty ? weekLegs : legs;

    final digest = WeeklyDigest.compute(
      weekStart: weekStart,
      weekEnd: now,
      stays: targetStays,
      legs: targetLegs,
    );

    String fmtHrs(Duration d) => '${(d.inMinutes / 60.0).toStringAsFixed(1)}h';

    if (q.contains('last time') || q.contains('when did')) {
      final sorted = List<StayPoint>.from(stays)
        ..sort((a, b) => b.startTime.compareTo(a.startTime));
      for (final stay in sorted) {
        final labelLower = stay.placeLabel.toLowerCase();
        final words = labelLower.split(RegExp(r'\s+')).where((w) => w.length > 3);
        if (words.any((w) => q.contains(w))) {
          final fmt = DateFormat('EEE, MMM d · h:mm a');
          return 'Last visit to ${stay.placeLabel}: ${fmt.format(stay.startTime)} (${stay.durationMinutes} mins).';
        }
      }
    }

    if (q.contains('scroll') || q.contains('losing time')) {
      final doomStays = targetStays
          .where((s) =>
              s.activities.contains(PlaceActivityService.doomscrollingLabel))
          .toList();
      final doomMins =
          doomStays.fold<int>(0, (sum, s) => sum + s.durationMinutes);
      if (doomMins > 0) {
        return 'You tagged ${(doomMins / 60.0).toStringAsFixed(1)}h as Doomscrolling across ${doomStays.length} stay(s). '
            'You also spent ${fmtHrs(digest.totalTransitDuration)} in transit (${digest.totalTransitKm.toStringAsFixed(1)} km). '
            'Try tapping ⚡ Reset in the top bar for a 5–15m off-screen swap!';
      }
      return 'No stays are tagged as Doomscrolling yet. '
          'Your biggest time blocks are ${LifeBucket.coreBuckets.map((b) => '${b.shortLabel}: ${fmtHrs(digest.bucketDurations[b] ?? Duration.zero)}').join(' · ')}.';
    }

    if (q.contains('energ') || q.contains('drain') || q.contains('mood')) {
      final topEn = digest.topEnergizingPlaces.isNotEmpty
          ? digest.topEnergizingPlaces.map((p) => p.placeLabel).join(', ')
          : 'none tagged yet';
      final topDr = digest.topDrainingPlaces.isNotEmpty
          ? digest.topDrainingPlaces.map((p) => p.placeLabel).join(', ')
          : 'none tagged yet';
      return 'Top energizing spots: $topEn.\nTop draining spots: $topDr.\n'
          'Mood check-ins: ⚡${digest.energizedCount} Energized · 😐${digest.neutralCount} Neutral · 🪫${digest.drainedCount} Drained.';
    }

    if (q.contains('commut') ||
        q.contains('transit') ||
        q.contains('gym') ||
        q.contains('fitness')) {
      final fit = digest.bucketDurations[LifeBucket.fitness] ?? Duration.zero;
      final work =
          digest.bucketDurations[LifeBucket.workClient] ?? Duration.zero;
      return 'Transit: ${fmtHrs(digest.totalTransitDuration)} (${digest.totalTransitKm.toStringAsFixed(1)} km)\n'
          'Fitness: ${fmtHrs(fit)}\n'
          'Work / Client: ${fmtHrs(work)}';
    }

    final lines = LifeBucket.coreBuckets.map((b) {
      final dur = digest.bucketDurations[b] ?? Duration.zero;
      final pct = digest.percentageFor(b).toStringAsFixed(0);
      return '• ${b.label}: ${fmtHrs(dur)} ($pct%)';
    }).join('\n');

    return 'On-Device Summary (no API key needed):\n$lines\n'
        '• Transit: ${fmtHrs(digest.totalTransitDuration)} (${digest.totalTransitKm.toStringAsFixed(1)} km)';
  }
}

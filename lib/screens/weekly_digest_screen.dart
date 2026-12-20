import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/life_bucket.dart';
import '../models/weekly_digest.dart';
import '../providers/life_roi_provider.dart';
import '../services/activity_suggestions_service.dart';
import '../services/duo_service.dart';
import '../services/gamification_service.dart';
import '../services/usage_stats_service.dart';
import '../widgets/life_wrapped_sheet.dart';
import 'swap_timer_screen.dart';

class WeeklyDigestScreen extends StatefulWidget {
  const WeeklyDigestScreen({super.key});

  @override
  State<WeeklyDigestScreen> createState() => _WeeklyDigestScreenState();
}

class _WeeklyDigestScreenState extends State<WeeklyDigestScreen> {
  final GlobalKey _mirrorCardKey = GlobalKey();
  int _rangeDays = 7;

  Future<void> _shareMirrorCard(
    LifeRoiProvider provider,
    WeeklyDigest digest,
  ) async {
    HapticFeedback.lightImpact();
    final text = digest.toShareableText(
      level: provider.gamification.level,
      levelTitle: provider.gamification.levelTitle,
      streakDays: provider.gamification.streakDays,
      reclaimedMinutes: provider.reclaimStats.totalMinutes,
    );
    try {
      final boundary = _mirrorCardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 2.5);
        final byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final dir = await getTemporaryDirectory();
          final file = File('${dir.path}/liferoi_wrapped.png');
          await file.writeAsBytes(byteData.buffer.asUint8List());
          await Share.shareXFiles([XFile(file.path)], text: text);
          return;
        }
      }
    } catch (_) {
      // Fall back to text share if image capture is unavailable.
    }
    await Share.share(text);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LifeRoiProvider>(
      builder: (context, provider, _) {
        final now = DateTime.now();
        final digest = _rangeDays == 30
            ? WeeklyDigest.compute(
                weekStart: now.subtract(const Duration(days: 30)),
                weekEnd: now,
                stays: provider.stays,
                legs: provider.legs,
              )
            : provider.weeklyDigest;
        if (digest == null || digest.totalTrackedStayDuration == Duration.zero) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.insights_rounded, size: 52, color: Colors.white38),
                  const SizedBox(height: 12),
                  const Text(
                    'Weekly Life ROI Mirror',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Once you have stay points logged this week, your time split, transit cost, and energy mirror will appear here.',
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

        final fmt = DateFormat('MMM d');
        final transitHrs =
            (digest.totalTransitDuration.inMinutes / 60.0).toStringAsFixed(1);
        final totalStayHrs =
            (digest.totalTrackedStayDuration.inMinutes / 60.0).toStringAsFixed(1);
        final topBucket = LifeBucket.coreBuckets.reduce((a, b) {
          final da = digest.bucketDurations[a] ?? Duration.zero;
          final db = digest.bucketDurations[b] ?? Duration.zero;
          return da >= db ? a : b;
        });

        return RefreshIndicator(
          onRefresh: provider.loadLast30Days,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              _GamificationCard(profile: provider.gamification),
              const SizedBox(height: 12),
              InkWell(
                onTap: () => showLifeWrappedModal(
                  context,
                  digest: digest,
                  gamification: provider.gamification,
                  reclaimStats: provider.reclaimStats,
                ),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1F1638), Color(0xFF0E2924)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFF22F3A8).withOpacity(0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Text('✨', style: TextStyle(fontSize: 22)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Weekly Life Wrapped',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              '4 swipeable cards · ${provider.reclaimStats.formattedHours}h saved · ${provider.gamification.newPlacesThisMonth} new spots',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.play_circle_fill_rounded,
                        color: Color(0xFF22F3A8),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              RepaintBoundary(
                key: _mirrorCardKey,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF14222D), Color(0xFF121622)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0xFF22F3A8).withOpacity(0.22),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _rangeDays == 30
                                      ? '30-Day Life ROI Mirror'
                                      : 'Weekly Life ROI Mirror',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '${fmt.format(digest.weekStart)} – ${fmt.format(digest.weekEnd)} · ${totalStayHrs}h tracked',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Colors.white60,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [7, 30].map((days) {
                                    final sel = _rangeDays == days;
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () =>
                                          setState(() => _rangeDays = days),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: sel
                                              ? const Color(0xFF22F3A8)
                                              : Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        child: Text(
                                          '${days}D',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: sel
                                                ? const Color(0xFF080A0F)
                                                : Colors.white70,
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton.filledTonal(
                                onPressed: () =>
                                    _shareMirrorCard(provider, digest),
                                icon: const Icon(Icons.ios_share_rounded),
                                tooltip: 'Share Wrapped Card',
                              ),
                            ],
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: topBucket.color.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: topBucket.color.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(topBucket.icon, size: 16, color: topBucket.color),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Most time spent in ${topBucket.label} (${digest.percentageFor(topBucket).toStringAsFixed(0)}%)',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  _StackedBucketBar(digest: digest),
                  const SizedBox(height: 16),
                  ...LifeBucket.coreBuckets.map((bucket) {
                    final dur = digest.bucketDurations[bucket] ?? Duration.zero;
                    final hrs = (dur.inMinutes / 60.0).toStringAsFixed(1);
                    final pct = digest.percentageFor(bucket).toStringAsFixed(0);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: bucket.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(bucket.label)),
                          Text(
                            '${hrs}h',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 38,
                            child: Text(
                              '$pct%',
                              textAlign: TextAlign.right,
                              style: const TextStyle(color: Colors.white54),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 28, color: Colors.white12),
                  Row(
                    children: [
                      Expanded(
                        child: _StatBox(
                          label: 'Transit Lost',
                          value: '${transitHrs}h',
                          sub: '${digest.totalTransitKm.toStringAsFixed(1)} km',
                          icon: Icons.directions_car_rounded,
                          color: Colors.amber,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatBox(
                          label: 'Mood Check-Ins',
                          value:
                              '⚡${digest.energizedCount}  😐${digest.neutralCount}  🪫${digest.drainedCount}',
                          sub: 'Energy balance',
                          icon: Icons.bolt_rounded,
                          color: const Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ),
            const SizedBox(height: 16),
            _EnergySection(
              title: '⚡ Top Energizing Places',
              places: digest.topEnergizingPlaces,
              emptyText: 'Tag non-home stays as Energized to see patterns.',
              accent: const Color(0xFF10B981),
            ),
            const SizedBox(height: 12),
            _EnergySection(
              title: '🪫 Top Draining Places',
              places: digest.topDrainingPlaces,
              emptyText: 'No draining places logged this week.',
              accent: const Color(0xFFEF4444),
            ),
            const SizedBox(height: 16),
            _ReclaimTimeSection(
              insight: ActivitySuggestionsService.instance.buildInsight(
                digest,
                stays: provider.stays,
              ),
              reclaimedHours: provider.reclaimStats.formattedHours,
              reclaimCount: provider.reclaimStats.swapCount,
              socialUsage: provider.socialUsage,
              onEnableUsageAccess: () async {
                await UsageStatsService.instance.openUsageSettings();
              },
              onLogSwap: (s) async {
                HapticFeedback.mediumImpact();
                await provider.logReclaimedSwap(s);
                if (context.mounted) {
                  final gainedXp = 25 + s.durationMinutes;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Logged "${s.title}" (+${s.durationMinutes}m reclaimed · +$gainedXp XP)',
                      ),
                    ),
                  );
                }
              },
              onExploreAll: () => _showExploreSheet(context, provider),
            ),
            const SizedBox(height: 16),
            _AccountabilityDuoCard(
              myConnectCode: provider.myConnectCode,
              myDisplayName: provider.myDisplayName,
              myProfile: provider.gamification,
              myReclaimedMinutes: provider.reclaimStats.totalMinutes,
              myReclaimedHours: provider.reclaimStats.formattedHours,
              myLatestVibeLabel: provider.todayVibes.isNotEmpty
                  ? '${provider.todayVibes.first.emoji} ${provider.todayVibes.first.label}'
                  : null,
              incomingNudge: provider.incomingNudge,
              pendingFollowers: provider.pendingFollowers,
              myDigest: digest,
              myStays: provider.stays,
              partner: provider.duoPartner,
              circle: provider.closeCircle,
              onShareMyCode: () => _shareDuoCode(context, provider, digest),
              onJoinPartner: () => _showJoinDuoDialog(context, provider),
              onRemovePartner: provider.clearDuo,
              onRemoveCircleFriend: provider.removeFromCircle,
              onFollowBack: (code) async {
                final res = await provider.followBack(code);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.ok
                          ? 'Followed back!'
                          : (res.error ?? 'Could not follow back'),
                    ),
                  ),
                );
              },
              onRefreshCircle: () async {
                await provider.refreshCircle();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Close Circle synced!')),
                  );
                }
              },
              onNudgeFriend: (friend) async {
                final ok = await provider.nudgeCircleFriend(friend);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Sent a gentle nudge to ${friend.name} 👋'
                          : 'Nudge recorded locally (link via ROI-XXXXXX for live nudges).',
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            _CloseGroupsPanel(provider: provider),
          ],
        ),
        );
      },
    );
  }

  void _shareDuoCode(
    BuildContext context,
    LifeRoiProvider provider,
    WeeklyDigest digest,
  ) {
    final nameCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Share Your Duo Code'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Your First Name / Nickname',
            hintText: 'e.g. Alex',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final code = DuoService.instance.createInviteCode(
                myName: nameCtrl.text,
                profile: provider.gamification,
                weeklyReclaimedMinutes: provider.reclaimStats.totalMinutes,
                digest: digest,
                stays: provider.stays,
              );
              Navigator.pop(ctx);
              await Share.share(
                'Join my TimeLine Close Circle! Paste this code in Mirror → Close Circle:\n$code',
              );
            },
            child: const Text('Share Code'),
          ),
        ],
      ),
    );
  }

  void _showJoinDuoDialog(BuildContext context, LifeRoiProvider provider) {
    final codeCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Connect with a Friend'),
        content: TextField(
          controller: codeCtrl,
          autofocus: true,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Friend\'s Code (ROI-XXXXXX or LIFEROI-...)',
            hintText: 'ROI-XXXXXX',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final res = await provider.joinDuoWithResult(codeCtrl.text);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    res.ok
                        ? 'Accountability Duo linked!'
                        : (res.error ?? 'Could not link Duo code'),
                  ),
                  duration: const Duration(seconds: 5),
                ),
              );
            },
            child: const Text('Join'),
          ),
        ],
      ),
    );
  }

  void _showExploreSheet(BuildContext context, LifeRoiProvider provider) {
    int maxMinutes = 60;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            final items = ActivitySuggestionsService.instance
                .suggestionsForMaxMinutes(maxMinutes);
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              maxChildSize: 0.9,
              minChildSize: 0.45,
              builder: (_, controller) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Replace Scroll Time',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Pick an off-screen activity that fits the time you have right now.',
                        style: TextStyle(fontSize: 13, color: Colors.white60),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        children: [15, 30, 45, 60].map((mins) {
                          return ChoiceChip(
                            label: Text(mins == 60 ? 'Up to 60m' : '≤ ${mins}m'),
                            selected: maxMinutes == mins,
                            onSelected: (_) =>
                                setState(() => maxMinutes = mins),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.separated(
                          controller: controller,
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final item = items[i];
                            return _SuggestionTile(
                              suggestion: item,
                              onStartTimer: () {
                                Navigator.pop(ctx);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        SwapTimerScreen(suggestion: item),
                                  ),
                                );
                              },
                              onLog: () async {
                                await provider.logReclaimedSwap(item);
                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Logged "${item.title}" (+${item.durationMinutes}m reclaimed · +${25 + item.durationMinutes} XP)',
                                      ),
                                    ),
                                  );
                                }
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _GamificationCard extends StatelessWidget {
  final GamificationProfile profile;

  const _GamificationCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1F1838), Color(0xFF121622)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF8B5CF6).withOpacity(0.38),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: Colors.amber.withOpacity(0.16),
                child: Text(
                  '${profile.level}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.amber,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Level ${profile.level} · ${profile.levelTitle}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '${profile.xp} / ${profile.nextLevelXp} XP · ${profile.unlockedCount}/${profile.badges.length} badges · ✨ ${profile.newPlacesThisMonth} new spots',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      size: 15,
                      color: Colors.amber,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${profile.streakDays}d streak',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.amber,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: profile.levelProgress,
              minHeight: 7,
              backgroundColor: Colors.white10,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
            ),
          ),
          const SizedBox(height: 12),
          if (profile.quests.isNotEmpty) ...[
            const Text(
              'Weekly Quests',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: Colors.white60,
              ),
            ),
            const SizedBox(height: 6),
            ...profile.quests.map((q) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      q.completed
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 15,
                      color: q.completed
                          ? const Color(0xFF22F3A8)
                          : Colors.white38,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q.title,
                        style: TextStyle(
                          fontSize: 12,
                          color: q.completed ? Colors.white : Colors.white70,
                        ),
                      ),
                    ),
                    Text(
                      '${q.current}/${q.target}${q.unit}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
          ],
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: profile.badges.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final badge = profile.badges[i];
                return Tooltip(
                  message: badge.description,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: badge.unlocked
                          ? badge.color.withOpacity(0.15)
                          : Colors.white.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: badge.unlocked
                            ? badge.color.withOpacity(0.45)
                            : Colors.white12,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          badge.icon,
                          size: 15,
                          color: badge.unlocked ? badge.color : Colors.white30,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          badge.title,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color:
                                badge.unlocked ? Colors.white : Colors.white38,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountabilityDuoCard extends StatelessWidget {
  final String myConnectCode;
  final String myDisplayName;
  final GamificationProfile myProfile;
  final int myReclaimedMinutes;
  final String myReclaimedHours;
  final String? myLatestVibeLabel;
  final ({String from, DateTime at})? incomingNudge;
  final List<({String code, String name})> pendingFollowers;
  final WeeklyDigest myDigest;
  final List<dynamic> myStays;
  final DuoPartner? partner;
  final List<DuoPartner> circle;
  final VoidCallback onShareMyCode;
  final VoidCallback onJoinPartner;
  final VoidCallback onRemovePartner;
  final VoidCallback onRefreshCircle;
  final Future<void> Function(String code) onFollowBack;
  final Future<void> Function(DuoPartner friend) onRemoveCircleFriend;
  final Future<void> Function(DuoPartner friend) onNudgeFriend;

  const _AccountabilityDuoCard({
    required this.myConnectCode,
    required this.myDisplayName,
    required this.myProfile,
    required this.myReclaimedMinutes,
    required this.myReclaimedHours,
    this.myLatestVibeLabel,
    this.incomingNudge,
    this.pendingFollowers = const [],
    required this.myDigest,
    required this.myStays,
    required this.partner,
    required this.circle,
    required this.onShareMyCode,
    required this.onJoinPartner,
    required this.onRemovePartner,
    required this.onRefreshCircle,
    required this.onFollowBack,
    required this.onRemoveCircleFriend,
    required this.onNudgeFriend,
  });

  @override
  Widget build(BuildContext context) {
    final leaderboard = <({
      bool isMe,
      String name,
      int level,
      int streak,
      int reclaimedMinutes,
      String reclaimedHours,
      DuoPartner? friend,
    })>[
      (
        isMe: true,
        name: '$myDisplayName (You)',
        level: myProfile.level,
        streak: myProfile.streakDays,
        reclaimedMinutes: myReclaimedMinutes,
        reclaimedHours: myReclaimedHours,
        friend: null,
      ),
      for (final f in circle)
        (
          isMe: false,
          name: f.name,
          level: f.level,
          streak: f.streakDays,
          reclaimedMinutes: f.reclaimedMinutes,
          reclaimedHours: f.formattedReclaimedHours,
          friend: f,
        ),
    ]..sort((a, b) {
        final minCmp = b.reclaimedMinutes.compareTo(a.reclaimedMinutes);
        if (minCmp != 0) return minCmp;
        return b.streak.compareTo(a.streak);
      });

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A1830), Color(0xFF121622)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF8B5CF6).withOpacity(0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.group_rounded, color: Color(0xFFA78BFA)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Close Circle (${circle.length}/${DuoService.maxCircleSize})',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: 'Sync Squad Vibes',
                onPressed: onRefreshCircle,
              ),
              if (partner != null && circle.isEmpty)
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: 'Leave Duo',
                  onPressed: onRemovePartner,
                ),
            ],
          ),
          if (incomingNudge != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF10B981).withOpacity(0.35),
                ),
              ),
              child: Row(
                children: [
                  const Text('👋', style: TextStyle(fontSize: 15)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${incomingNudge!.from} nudged you!',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF6EE7B7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (pendingFollowers.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final f in pendingFollowers)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B5CF6).withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF8B5CF6).withOpacity(0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${f.name} (${f.code}) added you',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () => onFollowBack(f.code),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Follow Back',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 4),
          const Text(
            'Weekly Reclaimed Hours & Streak leaderboard with up to 5 friends — zero locations.',
            style: TextStyle(fontSize: 12, color: Colors.white60),
          ),
          if (myConnectCode.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  const Text(
                    'Your Code:',
                    style: TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      myConnectCode,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: Color(0xFF22F3A8),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    tooltip: 'Copy my code',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: myConnectCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Copied $myConnectCode')),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
          if (circle.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Weekly Squad Leaderboard',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 8),
            ...List.generate(leaderboard.length, (i) {
              final row = leaderboard[i];
              final topMinutes = leaderboard.first.reclaimedMinutes
                  .clamp(1, 100000);
              final rankBadge = i == 0
                  ? '🥇'
                  : i == 1
                      ? '🥈'
                      : i == 2
                          ? '🥉'
                          : '#${i + 1}';
              final vibeText = row.isMe
                  ? myLatestVibeLabel
                  : (row.friend?.hasRecentVibe == true
                      ? '${row.friend!.latestVibeEmoji ?? '✨'} ${row.friend!.latestVibeLabel}${row.friend!.latestVibeNote != null ? ' — "${row.friend!.latestVibeNote}"' : ''}'
                      : null);

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: row.isMe
                      ? const Color(0xFF22F3A8).withOpacity(0.08)
                      : Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: row.isMe
                        ? const Color(0xFF22F3A8).withOpacity(0.32)
                        : Colors.white12,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          rankBadge,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                'Lv ${row.level} · 🔥 ${row.streak}d · ${row.reclaimedHours}h saved',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white60,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!row.isMe && row.friend != null) ...[
                          TextButton(
                            onPressed: () => onNudgeFriend(row.friend!),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              '👋 Nudge',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 16),
                            tooltip: 'Remove from Circle',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => onRemoveCircleFriend(row.friend!),
                          ),
                        ],
                      ],
                    ),
                    if (vibeText != null) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          vibeText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (row.reclaimedMinutes / topMinutes)
                            .clamp(0.04, 1.0),
                        minHeight: 4,
                        backgroundColor: Colors.white10,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          row.isMe
                              ? const Color(0xFF22F3A8)
                              : const Color(0xFFA78BFA),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          if (partner != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _DuoMemberTile(
                    label: 'You',
                    level: myProfile.level,
                    streak: myProfile.streakDays,
                    reclaimedHours: myReclaimedHours,
                    accent: const Color(0xFF22F3A8),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _DuoMemberTile(
                    label: partner!.name,
                    level: partner!.level,
                    streak: partner!.streakDays,
                    reclaimedHours: partner!.formattedReclaimedHours,
                    accent: const Color(0xFFA78BFA),
                  ),
                ),
              ],
            ),
            if (partner!.bucketMinutes.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'Time Split Comparison (7D)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 8),
              ...LifeBucket.coreBuckets.map((b) {
                final myHrs =
                    (myDigest.bucketDurations[b] ?? Duration.zero).inMinutes /
                        60.0;
                final friendHrs = partner!.hoursForBucket(b);
                if (myHrs == 0 && friendHrs == 0) {
                  return const SizedBox.shrink();
                }
                final maxHrs = (myHrs > friendHrs ? myHrs : friendHrs).clamp(
                  1.0,
                  168.0,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(b.icon, size: 13, color: b.color),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              b.shortLabel,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                          Text(
                            'You ${myHrs.toStringAsFixed(1)}h · ${partner!.name} ${friendHrs.toStringAsFixed(1)}h',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (myHrs / maxHrs).clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: Colors.white10,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF22F3A8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (friendHrs / maxHrs).clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: Colors.white10,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFFA78BFA),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
            if (partner!.topActivities.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${partner!.name}\'s Top Activities: ${partner!.topActivities.join(' · ')}',
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ],
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onShareMyCode,
                  icon: const Icon(Icons.ios_share_rounded, size: 16),
                  label: const Text('Share My Code'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: onJoinPartner,
                  icon: const Icon(Icons.qr_code_rounded, size: 16),
                  label: Text(
                    circle.isEmpty ? 'Join Friend' : 'Add Friend',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DuoMemberTile extends StatelessWidget {
  final String label;
  final int level;
  final int streak;
  final String reclaimedHours;
  final Color accent;

  const _DuoMemberTile({
    required this.label,
    required this.level,
    required this.streak,
    required this.reclaimedHours,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: accent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Lv $level · 🔥 ${streak}d',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Text(
            '${reclaimedHours}h reclaimed',
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
        ],
      ),
    );
  }
}

class _ReclaimTimeSection extends StatelessWidget {
  final ReclaimInsight insight;
  final String reclaimedHours;
  final int reclaimCount;
  final SocialUsageSummary socialUsage;
  final VoidCallback onEnableUsageAccess;
  final ValueChanged<ActivitySuggestion> onLogSwap;
  final VoidCallback onExploreAll;

  const _ReclaimTimeSection({
    required this.insight,
    required this.reclaimedHours,
    required this.reclaimCount,
    required this.socialUsage,
    required this.onEnableUsageAccess,
    required this.onLogSwap,
    required this.onExploreAll,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF161B26),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF10B981).withOpacity(0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.swap_horiz_rounded,
                color: Color(0xFF10B981),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Reclaim Scroll Time',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              if (reclaimCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${reclaimedHours}h reclaimed',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ),
              TextButton(
                onPressed: onExploreAll,
                child: const Text('Explore All'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            insight.headline,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            insight.detail,
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.phone_android_rounded,
                  size: 16,
                  color: socialUsage.hasPermission
                      ? Colors.amberAccent
                      : Colors.white54,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    socialUsage.hasPermission
                        ? '${socialUsage.formattedHours}h on social/video apps (last 24h)'
                        : 'Auto-detect social/video app time on Android',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
                if (!socialUsage.hasPermission)
                  TextButton(
                    onPressed: onEnableUsageAccess,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Enable', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ...insight.recommended.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SuggestionTile(
                suggestion: s,
                onStartTimer: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SwapTimerScreen(suggestion: s),
                  ),
                ),
                onLog: () => onLogSwap(s),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  final ActivitySuggestion suggestion;
  final VoidCallback onLog;
  final VoidCallback? onStartTimer;

  const _SuggestionTile({
    required this.suggestion,
    required this.onLog,
    this.onStartTimer,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2534),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: suggestion.targetBucket.color.withOpacity(0.18),
            child: Icon(
              suggestion.icon,
              size: 18,
              color: suggestion.targetBucket.color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  suggestion.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${suggestion.durationMinutes}m · ${suggestion.energyTag}',
                  style: TextStyle(
                    fontSize: 11,
                    color: suggestion.targetBucket.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  suggestion.description,
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (onStartTimer != null) ...[
                FilledButton(
                  onPressed: onStartTimer,
                  style: FilledButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Start', style: TextStyle(fontSize: 11)),
                ),
                const SizedBox(height: 4),
              ],
              FilledButton.tonal(
                onPressed: onLog,
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('I did this', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StackedBucketBar extends StatelessWidget {
  final WeeklyDigest digest;

  const _StackedBucketBar({required this.digest});

  @override
  Widget build(BuildContext context) {
    final totalMins = digest.totalTrackedStayDuration.inMinutes;
    if (totalMins == 0) return const SizedBox.shrink();

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 14,
        child: Row(
          children: LifeBucket.coreBuckets.map((bucket) {
            final mins = (digest.bucketDurations[bucket] ?? Duration.zero)
                .inMinutes;
            if (mins <= 0) return const SizedBox.shrink();
            return Expanded(
              flex: mins,
              child: Container(color: bucket.color),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;

  const _StatBox({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          Text(
            sub,
            style: const TextStyle(fontSize: 11, color: Colors.white54),
          ),
        ],
      ),
    );
  }
}

class _EnergySection extends StatelessWidget {
  final String title;
  final List<PlaceEnergySummary> places;
  final String emptyText;
  final Color accent;

  const _EnergySection({
    required this.title,
    required this.places,
    required this.emptyText,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF161B26),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            const SizedBox(height: 10),
            if (places.isEmpty)
              Text(
                emptyText,
                style: const TextStyle(color: Colors.white54, fontSize: 13),
              )
            else
              ...places.map((p) {
                final hrs =
                    (p.totalDuration.inMinutes / 60.0).toStringAsFixed(1);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(p.bucket.icon, size: 16, color: accent),
                      const SizedBox(width: 8),
                      Expanded(child: Text(p.placeLabel)),
                      Text(
                        '${p.visitCount}x • ${hrs}h',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _CloseGroupsPanel extends StatelessWidget {
  final LifeRoiProvider provider;

  const _CloseGroupsPanel({required this.provider});

  @override
  Widget build(BuildContext context) {
    final groups = provider.closeGroups;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.workspaces_rounded,
                    color: Color(0xFF22F3A8), size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Close Groups',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _showJoinPublicGroupDialog(context),
                  icon: const Icon(Icons.public_rounded, size: 16),
                  label: const Text('Join Public'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _showCreateGroupDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('New'),
                ),
              ],
            ),
            if (groups.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Create custom groups (Family, Gym, Work) or join a Public Group (admin approval required).',
                  style: TextStyle(fontSize: 12, color: Colors.white60),
                ),
              )
            else ...[
              const SizedBox(height: 10),
              for (final g in groups) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(g.emoji, style: const TextStyle(fontSize: 18)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  g.isPublic
                                      ? 'Public · ${g.code} · ${g.memberCodes.length} members'
                                      : 'Private · ${g.memberCodes.length} members',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white60,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (g.isPublic)
                            IconButton(
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              tooltip: 'Copy Group Code',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: g.code));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Copied ${g.code}'),
                                  ),
                                );
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18, color: Colors.white54),
                            tooltip: 'Delete Group',
                            onPressed: () => provider.deleteCloseGroup(g.id),
                          ),
                        ],
                      ),
                      if (provider.closeCircle.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: provider.closeCircle.map((friend) {
                            final fCode = friend.code?.toUpperCase() ?? '';
                            final inGroup = fCode.isNotEmpty &&
                                g.memberCodes.contains(fCode);
                            return FilterChip(
                              label: Text(
                                friend.name,
                                style: const TextStyle(fontSize: 11),
                              ),
                              selected: inGroup,
                              visualDensity: VisualDensity.compact,
                              onSelected: fCode.isEmpty
                                  ? null
                                  : (_) => provider.toggleMemberInGroup(
                                        groupId: g.id,
                                        memberCode: fCode,
                                      ),
                            );
                          }).toList(),
                        ),
                      ],
                      if (g.isAdmin(provider.myConnectCode) &&
                          g.pendingRequests.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'Pending Admin Approval',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFFBBF24),
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final req in g.pendingRequests)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${req.name} (${req.code})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    provider.resolveGroupJoinRequest(
                                  group: g,
                                  requesterCode: req.code,
                                  approve: false,
                                ),
                                child: const Text('Decline',
                                    style: TextStyle(
                                        fontSize: 11, color: Colors.white54)),
                              ),
                              FilledButton.tonal(
                                onPressed: () =>
                                    provider.resolveGroupJoinRequest(
                                  group: g,
                                  requesterCode: req.code,
                                  approve: true,
                                ),
                                child: const Text('Approve',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            ],
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showCreateGroupDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final emojiCtrl = TextEditingController(text: '👥');
    var isPublic = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Close Group'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Group Name (e.g. Family, Gym Crew)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emojiCtrl,
                decoration: const InputDecoration(labelText: 'Emoji'),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Public Group', style: TextStyle(fontSize: 14)),
                subtitle: const Text(
                  'Others can request to join; you approve as admin',
                  style: TextStyle(fontSize: 11),
                ),
                value: isPublic,
                onChanged: (v) => setDialogState(() => isPublic = v),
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
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(ctx);
                await provider.createCloseGroup(
                  name: name,
                  emoji: emojiCtrl.text.trim(),
                  isPublic: isPublic,
                );
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showJoinPublicGroupDialog(BuildContext context) async {
    final codeCtrl = TextEditingController();
    await provider.refreshPublicGroups();
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join Public Group'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: codeCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Group Code (e.g. GRP-AB12CD)',
              ),
            ),
            if (provider.publicGroups.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Discover Public Groups',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              for (final pg in provider.publicGroups.take(4))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Text(pg.emoji, style: const TextStyle(fontSize: 18)),
                  title: Text(pg.name, style: const TextStyle(fontSize: 13)),
                  subtitle: Text(pg.code, style: const TextStyle(fontSize: 11)),
                  onTap: () => codeCtrl.text = pg.code,
                ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final code = codeCtrl.text.trim();
              Navigator.pop(ctx);
              final res = await provider.requestJoinPublicGroup(code);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(res.message)),
                );
              }
            },
            child: const Text('Request Join'),
          ),
        ],
      ),
    );
  }
}

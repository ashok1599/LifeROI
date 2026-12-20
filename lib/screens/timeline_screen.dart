import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/life_bucket.dart';
import '../models/mood_rating.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';
import '../providers/life_roi_provider.dart';
import '../services/activity_suggestions_service.dart';
import '../services/app_update_service.dart';
import '../services/duo_service.dart';
import '../services/mystery_place_service.dart';
import '../services/place_activity_service.dart';
import '../widgets/journal_stories_bar.dart';
import '../widgets/vibe_check_sheet.dart';
import 'swap_timer_screen.dart';

enum _TimelineAudience { all, me, others }

class TimelineScreen extends StatefulWidget {
  const TimelineScreen({super.key});

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  LifeBucket? _selectedBucket;
  _TimelineAudience _audience = _TimelineAudience.all;

  @override
  Widget build(BuildContext context) {
    return Consumer<LifeRoiProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        final stays = provider.stays;
        final legs = provider.legs;
        final untagged = provider.untaggedStays;
        final filteredStays = _selectedBucket == null
            ? stays
            : stays.where((s) => s.bucket == _selectedBucket).toList();

        final now = DateTime.now();
        final todayStays = stays
            .where(
              (s) =>
                  s.startTime.year == now.year &&
                  s.startTime.month == now.month &&
                  s.startTime.day == now.day,
            )
            .toList();

        return RefreshIndicator(
          onRefresh: provider.loadLast30Days,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              JournalStoriesBar(
                myName: provider.myDisplayName,
                myProfile: provider.gamification,
                myReclaimedHours: provider.reclaimStats.formattedHours,
                todayStays: todayStays,
                todayVibes: provider.todayVibes,
                circle: provider.closeCircle,
                onReactToFriend: (friend, emoji) async {
                  final ok = await provider.nudgeCircleFriend(friend, emoji: emoji);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Sent $emoji to ${friend.name}'
                              : 'Reacted $emoji',
                        ),
                      ),
                    );
                  }
                },
                onTapVibeCheck: () => showVibeCheckSheet(
                  context,
                  onSubmit: (preset, note, photoPath) async {
                    await provider.logVibeCheck(
                      preset,
                      note: note,
                      photoPath: photoPath,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Stamped ${preset.emoji} ${preset.label} into today\'s journal',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(height: 10),
              if (provider.pendingUpdate != null) ...[
                _UpdateAvailableBanner(
                  release: provider.pendingUpdate!,
                  onDismiss: provider.dismissPendingUpdate,
                ),
                const SizedBox(height: 10),
              ],
              _LiveMovementBar(
                transitLabel: provider.liveTransitLabel,
                onPingGps: () async {
                  final ok = await provider.pingGpsNow();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'GPS refreshed from live satellites'
                              : 'Enable location permission to ping GPS',
                        ),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
              _AudienceFilterBar(
                selected: _audience,
                friendCount: provider.closeCircle.length,
                onChanged: (a) => setState(() => _audience = a),
              ),
              if (_audience != _TimelineAudience.me &&
                  provider.closeGroups.isNotEmpty) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All Groups'),
                        selected: provider.activeGroupId == null,
                        onSelected: (_) => provider.setActiveGroupId(null),
                      ),
                      const SizedBox(width: 8),
                      for (final grp in provider.closeGroups) ...[
                        ChoiceChip(
                          label: Text('${grp.emoji} ${grp.name}'),
                          selected: provider.activeGroupId == grp.id,
                          onSelected: (_) => provider.setActiveGroupId(
                            provider.activeGroupId == grp.id ? null : grp.id,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (_audience != _TimelineAudience.me) ...[
                if (provider.filteredCircle.isNotEmpty) ...[
                  for (final friend in provider.filteredCircle)
                    _FriendPulseCard(
                      friend: friend,
                      onNudge: () async {
                        final ok = await provider.nudgeCircleFriend(
                          friend,
                          emoji: '👋',
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Sent a quick nudge to ${friend.name}'
                                    : 'Could not reach ${friend.name} right now',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  const SizedBox(height: 8),
                ] else if (_audience == _TimelineAudience.others) ...[
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Icon(Icons.group_add_rounded,
                              color: Color(0xFF60A5FA)),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'No friends connected yet. Exchange a code in Mirror → Close Circle to see their vibes and progress here.',
                              style: TextStyle(
                                  fontSize: 13, color: Colors.white70),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
              if (_audience != _TimelineAudience.others) ...[
                if (provider.mysteryClusters.isNotEmpty) ...[
                _MysteryClusterCard(
                  cluster: provider.mysteryClusters.first,
                  onClaim: (bucket) async {
                    final cluster = provider.mysteryClusters.first;
                    await provider.claimMysteryCluster(
                      cluster: cluster,
                      placeName: cluster.suggestedName,
                      bucket: bucket,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Saved "${cluster.suggestedName}" (${cluster.visitCount} visits)',
                          ),
                        ),
                      );
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (untagged.isNotEmpty) ...[
                _UntaggedSpotCard(
                  stay: untagged.first,
                  remainingCount: untagged.length,
                  onTag: () => _showTagSheet(context, provider, untagged.first),
                ),
                const SizedBox(height: 16),
              ],
              if (stays.isNotEmpty) ...[
                _BucketFilterBar(
                  selectedBucket: _selectedBucket,
                  untaggedCount: untagged.length,
                  onSelected: (bucket) =>
                      setState(() => _selectedBucket = bucket),
                ),
                const SizedBox(height: 12),
              ],
              if (stays.isEmpty)
                _EmptyTimeline(onLoadDemo: provider.loadDemoData)
              else if (filteredStays.isEmpty)
                _EmptyFilterState(
                  bucket: _selectedBucket!,
                  onClear: () => setState(() => _selectedBucket = null),
                )
              else
                ..._buildChronologicalItems(
                  context,
                  provider,
                  filteredStays,
                  legs,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildChronologicalItems(
    BuildContext context,
    LifeRoiProvider provider,
    List<StayPoint> stays,
    List<TransitLeg> legs,
  ) {
    final items = <Widget>[];
    final timeFmt = DateFormat('h:mm a');
    final dateFmt = DateFormat('EEE, MMM d');
    final now = DateTime.now();
    final todayKey = dateFmt.format(now);
    final yesterdayKey = dateFmt.format(now.subtract(const Duration(days: 1)));

    // Preserve day order (stays are already sorted newest-first).
    final dayOrder = <String>[];
    final staysByDay = <String, List<StayPoint>>{};
    for (final stay in stays) {
      final dayStr = dateFmt.format(stay.startTime);
      if (!staysByDay.containsKey(dayStr)) {
        dayOrder.add(dayStr);
        staysByDay[dayStr] = [];
      }
      staysByDay[dayStr]!.add(stay);
    }

    for (final dayStr in dayOrder) {
      final dayStays = staysByDay[dayStr]!;
      final totalDur = dayStays.fold<Duration>(
        Duration.zero,
        (sum, s) => sum + s.duration,
      );
      final displayDay = dayStr == todayKey
          ? 'TODAY'
          : dayStr == yesterdayKey
              ? 'YESTERDAY'
              : dayStr.toUpperCase();

      // Club stays at the same place within this day to remove clutter.
      final groupOrder = <String>[];
      final grouped = <String, List<StayPoint>>{};
      for (final stay in dayStays) {
        final placeKey =
            '${(stay.knownPlaceId ?? stay.placeLabel).toLowerCase()}_${stay.bucket.name}';
        if (!grouped.containsKey(placeKey)) {
          groupOrder.add(placeKey);
          grouped[placeKey] = [];
        }
        grouped[placeKey]!.add(stay);
      }

      items.add(
        _DayHeader(
          displayDay: displayDay,
          placeCount: groupOrder.length,
          totalDuration: totalDur,
          dayStays: dayStays,
        ),
      );

      for (final key in groupOrder) {
        final sessions = grouped[key]!;
        items.add(
          _ClubbedStayCard(
            sessions: sessions,
            timeFmt: timeFmt,
            initiallyExpanded: displayDay == 'TODAY',
            availableActivities:
                provider.activitiesForBucket(sessions.first.bucket),
            onTapTag: (s) => _showTagSheet(context, provider, s),
            onSelectMood: (s, mood) => _showMoodNoteDialog(
              context,
              provider,
              s,
              mood,
            ),
            onToggleActivity: (s, activity) {
              HapticFeedback.selectionClick();
              provider.toggleStayActivity(
                stay: s,
                activity: activity,
              );
            },
            onAddCustomActivity: (s) =>
                _showAddActivityDialog(context, provider, s),
            onRenameStay: (s) => _showRenameStayDialog(context, provider, s),
            onDeleteStay: (s) => _confirmDeleteStay(context, provider, s),
          ),
        );
      }

      final dayStayIds = dayStays.map((s) => s.id).toSet();
      final dayLegs =
          legs.where((l) => dayStayIds.contains(l.toStayId)).toList();
      if (dayLegs.isNotEmpty) {
        final totalTransit = dayLegs.fold<Duration>(
          Duration.zero,
          (sum, l) => sum + l.duration,
        );
        final totalKm = dayLegs.fold<double>(
          0.0,
          (sum, l) => sum + l.distanceKm,
        );
        items.add(
          Padding(
            padding: const EdgeInsets.only(left: 10, bottom: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.directions_car_rounded,
                  size: 14,
                  color: Colors.white38,
                ),
                const SizedBox(width: 6),
                Text(
                  '${dayLegs.length} ${dayLegs.length == 1 ? 'trip' : 'trips'} · ${_formatDuration(totalTransit)} · ${totalKm.toStringAsFixed(1)} km',
                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ],
            ),
          ),
        );
      }
    }
    return items;
  }

  void _showTagSheet(
    BuildContext context,
    LifeRoiProvider provider,
    StayPoint stay,
  ) {
    final controller = TextEditingController(text: stay.placeLabel);
    LifeBucket selected = stay.bucket == LifeBucket.untagged
        ? LifeBucket.thirdPlaceSocial
        : stay.bucket;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tag This Spot',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Future visits here will auto-tag automatically.',
                    style: Theme.of(ctx)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: Colors.white60),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: 'Place Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: LifeBucket.coreBuckets.map((bucket) {
                      final isSelected = bucket == selected;
                      return ChoiceChip(
                        avatar: Icon(bucket.icon, size: 16),
                        label: Text(bucket.label),
                        selected: isSelected,
                        onSelected: (_) => setState(() => selected = bucket),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        final name = controller.text.trim();
                        if (name.isEmpty) return;
                        provider.tagStayPoint(
                          stay: stay,
                          placeName: name,
                          bucket: selected,
                        );
                        Navigator.pop(ctx);
                      },
                      child: const Text('Save Spot'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAddActivityDialog(
    BuildContext context,
    LifeRoiProvider provider,
    StayPoint stay,
  ) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add ${stay.bucket.shortLabel} Activity'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. Guitar Practice, Reading, Call Family',
          ),
          onSubmitted: (val) async {
            if (val.trim().isEmpty) return;
            await provider.addCustomStayActivity(
              stay: stay,
              customActivity: val,
            );
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final val = controller.text.trim();
              if (val.isEmpty) return;
              await provider.addCustomStayActivity(
                stay: stay,
                customActivity: val,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showMoodNoteDialog(
    BuildContext context,
    LifeRoiProvider provider,
    StayPoint stay,
    MoodRating mood,
  ) {
    final noteCtrl = TextEditingController(text: stay.moodNote ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${mood.emoji} ${mood.label}'),
        content: TextField(
          controller: noteCtrl,
          decoration: const InputDecoration(
            hintText: 'Optional 1-line note (why?)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              provider.setStayMood(stayId: stay.id, mood: mood);
              Navigator.pop(ctx);
            },
            child: const Text('Skip Note'),
          ),
          FilledButton(
            onPressed: () {
              provider.setStayMood(
                stayId: stay.id,
                mood: mood,
                note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
              );
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _AudienceFilterBar extends StatelessWidget {
  final _TimelineAudience selected;
  final int friendCount;
  final ValueChanged<_TimelineAudience> onChanged;

  const _AudienceFilterBar({
    required this.selected,
    required this.friendCount,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        ChoiceChip(
          label: const Text('All'),
          selected: selected == _TimelineAudience.all,
          onSelected: (_) => onChanged(_TimelineAudience.all),
        ),
        ChoiceChip(
          label: const Text('Me'),
          selected: selected == _TimelineAudience.me,
          onSelected: (_) => onChanged(_TimelineAudience.me),
        ),
        ChoiceChip(
          label: Text(friendCount > 0 ? 'Others ($friendCount)' : 'Others'),
          selected: selected == _TimelineAudience.others,
          onSelected: (_) => onChanged(_TimelineAudience.others),
        ),
      ],
    );
  }
}

class _FriendPulseCard extends StatelessWidget {
  final DuoPartner friend;
  final VoidCallback onNudge;

  const _FriendPulseCard({
    required this.friend,
    required this.onNudge,
  });

  @override
  Widget build(BuildContext context) {
    final hasVibe = friend.hasRecentVibe;
    final badge = hasVibe && (friend.latestVibeEmoji?.isNotEmpty ?? false)
        ? friend.latestVibeEmoji!
        : (friend.name.isNotEmpty ? friend.name.trim()[0].toUpperCase() : 'F');

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: const Color(0xFF8B5CF6).withOpacity(0.18),
                  child: Text(badge, style: const TextStyle(fontSize: 18)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        friend.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Lv ${friend.level} ${friend.levelTitle} · 🔥 ${friend.streakDays}d · ${friend.formattedReclaimedHours}h saved',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onNudge,
                  tooltip: 'Send Nudge',
                  icon: const Icon(
                    Icons.waving_hand_rounded,
                    color: Color(0xFF22F3A8),
                    size: 20,
                  ),
                ),
              ],
            ),
            if (friend.hasLiveStatus) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF22F3A8).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '⚡ ${friend.liveStatus}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF22F3A8),
                  ),
                ),
              ),
            ],
            if (hasVibe) ...[
              const SizedBox(height: 8),
              Text(
                '${friend.latestVibeEmoji ?? '✨'} ${friend.latestVibeLabel}${(friend.latestVibeNote != null && friend.latestVibeNote!.isNotEmpty) ? ' — "${friend.latestVibeNote}"' : ''}',
                style: const TextStyle(fontSize: 13, color: Colors.white70),
              ),
            ],
            if (friend.topActivities.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Top: ${friend.topActivities.take(3).join(' · ')}',
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MysteryClusterCard extends StatelessWidget {
  final MysteryCluster cluster;
  final ValueChanged<LifeBucket> onClaim;

  const _MysteryClusterCard({
    required this.cluster,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final hrs = (cluster.totalMinutes / 60.0).toStringAsFixed(1);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A172B), Color(0xFF121622)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFA78BFA).withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded,
                  color: Color(0xFFA78BFA), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Frequent Spot · ${cluster.visitCount} visits (${hrs}h)',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Color(0xFFA78BFA),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Save "${cluster.suggestedName}" as:',
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: LifeBucket.coreBuckets.map((bucket) {
              return ActionChip(
                avatar: Icon(bucket.icon, size: 15, color: bucket.color),
                label: Text(bucket.shortLabel),
                onPressed: () => onClaim(bucket),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _UntaggedSpotCard extends StatelessWidget {
  final StayPoint stay;
  final int remainingCount;
  final VoidCallback onTag;

  const _UntaggedSpotCard({
    required this.stay,
    required this.remainingCount,
    required this.onTag,
  });

  @override
  Widget build(BuildContext context) {
    final title = remainingCount > 1
        ? 'New Spot Detected ($remainingCount remaining)'
        : 'New Spot Detected';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF231F16), Color(0xFF121622)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.amber.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.add_location_alt_rounded, color: Colors.amber),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  '${stay.placeLabel} • ${stay.durationMinutes} mins',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          ),
          FilledButton(onPressed: onTag, child: const Text('Tag')),
        ],
      ),
    );
  }
}

class _BucketFilterBar extends StatelessWidget {
  final LifeBucket? selectedBucket;
  final int untaggedCount;
  final ValueChanged<LifeBucket?> onSelected;

  const _BucketFilterBar({
    required this.selectedBucket,
    required this.untaggedCount,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All'),
              selected: selectedBucket == null,
              onSelected: (_) => onSelected(null),
            ),
          ),
          if (untaggedCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: const Icon(Icons.help_outline_rounded, size: 16),
                label: Text('Untagged ($untaggedCount)'),
                selected: selectedBucket == LifeBucket.untagged,
                onSelected: (_) => onSelected(
                  selectedBucket == LifeBucket.untagged
                      ? null
                      : LifeBucket.untagged,
                ),
              ),
            ),
          ...LifeBucket.coreBuckets.map((bucket) {
            final isSelected = selectedBucket == bucket;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Icon(bucket.icon, size: 16, color: bucket.color),
                label: Text(bucket.shortLabel),
                selected: isSelected,
                onSelected: (_) => onSelected(isSelected ? null : bucket),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _EmptyFilterState extends StatelessWidget {
  final LifeBucket bucket;
  final VoidCallback onClear;

  const _EmptyFilterState({required this.bucket, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF161B26),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(bucket.icon, size: 36, color: bucket.color),
          const SizedBox(height: 10),
          Text(
            'No stops in ${bucket.label}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onClear,
            child: const Text('Show All Stops'),
          ),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  final String displayDay;
  final int placeCount;
  final Duration totalDuration;
  final List<StayPoint> dayStays;

  const _DayHeader({
    required this.displayDay,
    required this.placeCount,
    required this.totalDuration,
    required this.dayStays,
  });

  @override
  Widget build(BuildContext context) {
    final totalMins = totalDuration.inMinutes;
    final byBucket = <LifeBucket, int>{};
    for (final s in dayStays) {
      byBucket[s.bucket] = (byBucket[s.bucket] ?? 0) + s.durationMinutes;
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                displayDay,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
              ),
              Text(
                '$placeCount ${placeCount == 1 ? 'place' : 'places'} · ${_formatDuration(totalDuration)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white60,
                ),
              ),
            ],
          ),
          if (totalMins > 0) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 4,
                child: Row(
                  children: byBucket.entries
                      .where((e) => e.value > 0)
                      .map(
                        (e) => Expanded(
                          flex: e.value,
                          child: Container(color: e.key.color),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ClubbedStayCard extends StatefulWidget {
  final List<StayPoint> sessions;
  final DateFormat timeFmt;
  final bool initiallyExpanded;
  final List<String> availableActivities;
  final ValueChanged<StayPoint> onTapTag;
  final void Function(StayPoint stay, MoodRating mood) onSelectMood;
  final void Function(StayPoint stay, String activity) onToggleActivity;
  final ValueChanged<StayPoint> onAddCustomActivity;
  final ValueChanged<StayPoint>? onRenameStay;
  final ValueChanged<StayPoint>? onDeleteStay;

  const _ClubbedStayCard({
    required this.sessions,
    required this.timeFmt,
    this.initiallyExpanded = true,
    required this.availableActivities,
    required this.onTapTag,
    required this.onSelectMood,
    required this.onToggleActivity,
    required this.onAddCustomActivity,
    this.onRenameStay,
    this.onDeleteStay,
  });

  @override
  State<_ClubbedStayCard> createState() => _ClubbedStayCardState();
}

class _ClubbedStayCardState extends State<_ClubbedStayCard> {
  int _selectedIndex = 0;
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final sessions = widget.sessions;
    final idx = _selectedIndex.clamp(0, sessions.length - 1);
    final activeStay = sessions[idx];
    final bucket = activeStay.bucket;
    final isLive = sessions.any((s) => s.isOngoing);
    final totalDuration = sessions.fold<Duration>(
      Duration.zero,
      (sum, s) => sum + s.duration,
    );
    final selectedActivities = activeStay.activities;
    final hasDoomscrolling =
        selectedActivities.contains(PlaceActivityService.doomscrollingLabel);
    final cardXp = sessions.fold<int>(0, (sum, s) {
      var xp = 0;
      if (s.activities.isNotEmpty) xp += 10;
      if (s.mood != null) xp += 15;
      return sum + xp;
    });

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            bucket.color.withOpacity(0.14),
            const Color(0xFF121622),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: bucket.color.withOpacity(0.30),
        ),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _expanded = !_expanded);
                },
                borderRadius: BorderRadius.circular(14),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: bucket.color.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(bucket.icon, color: bucket.color, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activeStay.placeLabel,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              InkWell(
                                onTap: () => widget.onTapTag(activeStay),
                                borderRadius: BorderRadius.circular(8),
                                child: Text(
                                  '${bucket.shortLabel} ▾',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: bucket.color,
                                  ),
                                ),
                              ),
                              if (sessions.length > 1)
                                Text(
                                  '· ${sessions.length} windows',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.white60,
                                  ),
                                ),
                              if (cardXp > 0)
                                Text(
                                  '· +$cardXp XP',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.amber,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (isLive) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF22F3A8).withOpacity(0.16),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color:
                                    const Color(0xFF22F3A8).withOpacity(0.5),
                              ),
                            ),
                            child: const Text(
                              '● LIVE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                color: Color(0xFF22F3A8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: bucket.color.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _formatDuration(totalDuration),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: bucket.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 4),
                    if (widget.onRenameStay != null ||
                        widget.onDeleteStay != null)
                      PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          color: Colors.white54,
                        ),
                        onSelected: (action) {
                          if (action == 'rename') {
                            widget.onRenameStay?.call(activeStay);
                          } else if (action == 'delete') {
                            widget.onDeleteStay?.call(activeStay);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'rename',
                            child: Text('Rename Spot'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete Stay'),
                          ),
                        ],
                      )
                    else
                      Icon(
                        _expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: Colors.white54,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (sessions.length > 1)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(sessions.length, (i) {
                    final s = sessions[i];
                    final isSel = i == idx;
                    final label =
                        '${widget.timeFmt.format(s.startTime)} – ${widget.timeFmt.format(s.endTime)}';
                    return ChoiceChip(
                      label: Text('$label (${_formatDuration(s.duration)})'),
                      selected: isSel,
                      selectedColor: bucket.color.withOpacity(0.24),
                      labelStyle: TextStyle(
                        fontSize: 11,
                        fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                      ),
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedIndex = i);
                      },
                    );
                  }),
                )
              else
                Text(
                  '${widget.timeFmt.format(activeStay.startTime)} – ${widget.timeFmt.format(activeStay.endTime)}',
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              if (!_expanded &&
                  (selectedActivities.isNotEmpty || activeStay.mood != null)) ...[
                const SizedBox(height: 6),
                Text(
                  [
                    if (selectedActivities.isNotEmpty)
                      selectedActivities.join(' · '),
                    if (activeStay.mood != null)
                      '${activeStay.mood!.emoji} ${activeStay.mood!.label}',
                  ].join('  •  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
              if (_expanded && activeStay.bucket != LifeBucket.untagged) ...[
                const SizedBox(height: 10),
                Text(
                  selectedActivities.isEmpty
                      ? 'What did you do here? (optional)'
                      : 'Activities (${selectedActivities.length} selected)',
                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    ...widget.availableActivities.map((act) {
                      final selected = selectedActivities.contains(act);
                      final isDoom =
                          act == PlaceActivityService.doomscrollingLabel;
                      return FilterChip(
                        label: Text(act),
                        selected: selected,
                        selectedColor: isDoom
                            ? Colors.amber.withOpacity(0.22)
                            : bucket.color.withOpacity(0.22),
                        labelStyle: TextStyle(
                          fontSize: 11,
                          color: selected && isDoom ? Colors.amberAccent : null,
                        ),
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            widget.onToggleActivity(activeStay, act),
                      );
                    }),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 14),
                      label: const Text('Add', style: TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => widget.onAddCustomActivity(activeStay),
                    ),
                  ],
                ),
                if (hasDoomscrolling) ...[
                  const SizedBox(height: 8),
                  ActionChip(
                    avatar: const Icon(
                      Icons.swap_horiz_rounded,
                      size: 16,
                      color: Color(0xFF22F3A8),
                    ),
                    label: const Text(
                      'Explore alternatives to Doomscrolling',
                      style: TextStyle(fontSize: 11, color: Color(0xFF22F3A8)),
                    ),
                    backgroundColor: const Color(0xFF22F3A8).withOpacity(0.12),
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showQuickSwapSheet(context, activeStay),
                  ),
                ],
              ],
              if (_expanded && activeStay.bucket != LifeBucket.home) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: MoodRating.values.map((m) {
                    final selected = activeStay.mood == m;
                    return ChoiceChip(
                      label: Text('${m.emoji} ${m.label}'),
                      selected: selected,
                      labelStyle: const TextStyle(fontSize: 11),
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        widget.onSelectMood(activeStay, m);
                      },
                    );
                  }).toList(),
                ),
              ],
              if (activeStay.moodNote != null &&
                  activeStay.moodNote!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '"${activeStay.moodNote!}"',
                  style: const TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: Colors.white70,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showQuickSwapSheet(BuildContext context, StayPoint stay) {
    final ideas =
        ActivitySuggestionsService.instance.suggestionsForMaxMinutes(45);
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Instead of scrolling (${_formatDuration(stay.duration)} at ${stay.effectiveLabel})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Try reclaiming 15–45 mins with one of these off-screen activities:',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              const SizedBox(height: 12),
              ...ideas.take(4).map(
                    (idea) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor:
                            idea.targetBucket.color.withOpacity(0.18),
                        child: Icon(
                          idea.icon,
                          color: idea.targetBucket.color,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        '${idea.title} (${idea.durationMinutes}m)',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        idea.description,
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SwapTimerScreen(suggestion: idea),
                            ),
                          );
                        },
                        child: const Text('Start'),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

String _formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h == 0) return '${m}m';
  return '${h}h ${m}m';
}

  Future<void> _showRenameStayDialog(
    BuildContext context,
    LifeRoiProvider provider,
    StayPoint stay,
  ) async {
    final ctrl = TextEditingController(text: stay.placeLabel);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Spot'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Place Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (updated != null && updated.trim().isNotEmpty) {
      await provider.renameStay(stay, updated);
    }
  }

  Future<void> _confirmDeleteStay(
    BuildContext context,
    LifeRoiProvider provider,
    StayPoint stay,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Stay?'),
        content: Text('Remove "${stay.placeLabel}" from your Timeline?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await provider.deleteStay(stay.id);
    }
  }

class _EmptyTimeline extends StatelessWidget {
  final VoidCallback onLoadDemo;

  const _EmptyTimeline({required this.onLoadDemo});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        children: [
          const Icon(Icons.explore_outlined, size: 56, color: Colors.white38),
          const SizedBox(height: 16),
          const Text(
            'No Stay Points Logged Yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text(
            'Start Passive Audit to automatically detect stops (>10 mins) and transit legs, or load a 7-day sample week.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white60),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onLoadDemo,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Load 7-Day Demo Data'),
          ),
        ],
      ),
    );
  }
}

class _LiveMovementBar extends StatelessWidget {
  final String? transitLabel;
  final VoidCallback onPingGps;

  const _LiveMovementBar({
    required this.transitLabel,
    required this.onPingGps,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (transitLabel != null)
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF22F3A8).withOpacity(0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFF22F3A8).withOpacity(0.45),
                ),
              ),
              child: Text(
                transitLabel!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF22F3A8),
                ),
              ),
            ),
          )
        else
          const Expanded(
            child: Text(
              'GPS Auto-Pilot active',
              style: TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: onPingGps,
          icon: const Icon(Icons.gps_fixed_rounded, size: 14),
          label: const Text('Ping GPS', style: TextStyle(fontSize: 11)),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    );
  }
}

class _UpdateAvailableBanner extends StatelessWidget {
  final AppReleaseInfo release;
  final VoidCallback onDismiss;

  const _UpdateAvailableBanner({
    required this.release,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF8B5CF6).withOpacity(0.16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.45)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.system_update_rounded,
            size: 18,
            color: Color(0xFFC4B5FD),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'TimeLine v${release.version} ready (${release.formattedSizeMb} MB)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          TextButton(
            onPressed: () async {
              final res =
                  await AppUpdateService.instance.downloadAndInstall(release);
              if (context.mounted && !res.ok && res.error != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(res.error!)),
                );
              }
            },
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Update', style: TextStyle(fontSize: 12)),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 16),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

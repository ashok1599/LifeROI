import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/stay_point.dart';
import '../services/duo_service.dart';
import '../services/gamification_service.dart';
import '../services/vibe_check_service.dart';

class JournalStoriesBar extends StatelessWidget {
  final String myName;
  final GamificationProfile myProfile;
  final String myReclaimedHours;
  final List<StayPoint> todayStays;
  final List<VibeCheckEntry> todayVibes;
  final List<DuoPartner> circle;
  final VoidCallback onTapVibeCheck;
  final Future<void> Function(DuoPartner friend, String emoji)? onReactToFriend;

  const JournalStoriesBar({
    super.key,
    required this.myName,
    required this.myProfile,
    required this.myReclaimedHours,
    required this.todayStays,
    required this.todayVibes,
    required this.circle,
    required this.onTapVibeCheck,
    this.onReactToFriend,
  });

  @override
  Widget build(BuildContext context) {
    final dateLabel = DateFormat('EEE, MMM d').format(DateTime.now()).toUpperCase();
    final myLatestVibe = todayVibes.isNotEmpty ? todayVibes.first : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF101624), Color(0xFF0B1018)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withOpacity(0.09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'DAILY JOURNAL · $dateLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: Colors.white54,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: onTapVibeCheck,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF10B981).withOpacity(0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.add_reaction_outlined,
                        size: 13,
                        color: Color(0xFF6EE7B7),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        myLatestVibe != null ? 'Update Story' : 'Post Story',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF6EE7B7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (myLatestVibe == null) ...[
            const SizedBox(height: 6),
            const Text(
              'Share a quick vibe, 1-line note, or photo — auto-expires in 24h.',
              style: TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _StoryRingItem(
                  label: 'Your Day',
                  badgeText: myLatestVibe?.emoji ?? '✍️',
                  subLabel: myLatestVibe != null
                      ? '${myLatestVibe.label} · ${myLatestVibe.remainingLabel()}'
                      : 'Tap to post',
                  gradientColors: const [
                    Color(0xFF10B981),
                    Color(0xFF8B5CF6),
                    Color(0xFFF59E0B),
                  ],
                  onTap: () => _openMyJournalStory(context),
                ),
                for (final friend in circle)
                  _StoryRingItem(
                    label: friend.name,
                    badgeText: friend.hasRecentVibe &&
                            (friend.latestVibeEmoji?.isNotEmpty ?? false)
                        ? friend.latestVibeEmoji!
                        : (friend.name.isNotEmpty
                            ? friend.name.trim()[0].toUpperCase()
                            : 'F'),
                    subLabel: friend.hasRecentVibe
                        ? friend.latestVibeLabel!
                        : '🔥 ${friend.streakDays}d',
                    gradientColors: friend.hasRecentVibe
                        ? const [Color(0xFF10B981), Color(0xFFEC4899)]
                        : const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                    onTap: () => _openFriendStory(context, friend),
                  ),
                if (circle.isEmpty)
                  _StoryRingItem(
                    label: 'Vibe Stamp',
                    badgeText: '+',
                    subLabel: '1-tap log',
                    gradientColors: const [
                      Color(0xFF334155),
                      Color(0xFF475569),
                    ],
                    isDashed: true,
                    onTap: onTapVibeCheck,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openMyJournalStory(BuildContext context) {
    final topActs = todayStays
        .expand((s) => s.activities.isNotEmpty ? s.activities : [s.effectiveLabel])
        .toSet()
        .take(4)
        .toList();

    final pages = [
      _JournalPageData(
        eyebrow: 'PAGE 01 · TODAY\'S PULSE',
        title: todayVibes.isNotEmpty
            ? '${todayVibes.first.emoji} ${todayVibes.first.label}'
            : 'Writing today\'s story',
        quote: todayVibes.isNotEmpty ? todayVibes.first.note : null,
        photoPath: todayVibes.isNotEmpty ? todayVibes.first.photoPath : null,
        body: todayVibes.isNotEmpty
            ? 'Stamped at ${DateFormat('h:mm a').format(todayVibes.first.timestamp)} · ${todayVibes.first.remainingLabel()} · ${todayStays.length} places logged today.'
            : 'You\'ve logged ${todayStays.length} places today and reclaimed ${myReclaimedHours}h this week.',
        metricLabel: 'STREAK & LEVEL',
        metricValue: '🔥 ${myProfile.streakDays}d · Lv ${myProfile.level}',
        accentColor: const Color(0xFF10B981),
      ),
      _JournalPageData(
        eyebrow: 'PAGE 02 · TIME & SPOTS',
        title: topActs.isEmpty
            ? 'Quiet day so far'
            : topActs.take(2).join(' · '),
        body: todayStays.isEmpty
            ? 'Tap "Vibe Check" to stamp what you\'re doing right now, or let Auto-Pilot capture your next spot.'
            : '${todayStays.length} stays captured today across ${todayStays.map((s) => s.bucket.shortLabel).toSet().join(', ')}.',
        metricLabel: 'RECLAIMED THIS WEEK',
        metricValue: '${myReclaimedHours}h off-screen',
        accentColor: const Color(0xFF8B5CF6),
      ),
      _JournalPageData(
        eyebrow: 'PAGE 03 · VIBE STAMPS',
        title: todayVibes.isEmpty
            ? 'No Vibe Checks yet today'
            : '${todayVibes.length} check-in${todayVibes.length == 1 ? '' : 's'} stamped',
        body: todayVibes.isEmpty
            ? 'Tap "Add Vibe" below to stamp your current focus or mood in 2 seconds.'
            : todayVibes
                .take(4)
                .map(
                  (v) =>
                      '${DateFormat('h:mm a').format(v.timestamp)}  ${v.emoji} ${v.label}${v.note != null ? ' — "${v.note}"' : ''}',
                )
                .join('\n'),
        metricLabel: 'JOURNAL MODE',
        metricValue: 'Synced to Close Circle',
        accentColor: const Color(0xFFF59E0B),
      ),
    ];

    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => _JournalStoryModal(
        authorName: myName,
        subtitle: 'Personal Journal',
        pages: pages,
        onAddVibe: () {
          Navigator.pop(ctx);
          onTapVibeCheck();
        },
      ),
    );
  }

  void _openFriendStory(BuildContext context, DuoPartner friend) {
    final topBucketEntries = friend.bucketMinutes.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final splitBars = topBucketEntries
        .take(3)
        .map((e) => (
              label: e.key,
              hours: e.value / 60.0,
            ))
        .toList();

    final pages = [
      _JournalPageData(
        eyebrow: 'TODAY\'S POST · ${friend.name.toUpperCase()}',
        title: friend.hasRecentVibe
            ? '${friend.latestVibeEmoji ?? '✨'} ${friend.latestVibeLabel}'
            : 'Lv ${friend.level} ${friend.levelTitle}',
        quote: friend.hasRecentVibe ? friend.latestVibeNote : null,
        body: friend.hasRecentVibe
            ? 'Posted ${friend.latestVibeAt != null ? DateFormat('MMM d, h:mm a').format(friend.latestVibeAt!) : 'recently'} · ${friend.formattedReclaimedHours}h reclaimed this week.'
            : '${friend.name} has reclaimed ${friend.formattedReclaimedHours}h this week on a ${friend.streakDays}-day streak.',
        metricLabel: 'STREAK & LEVEL',
        metricValue: '🔥 ${friend.streakDays}d · Lv ${friend.level}',
        accentColor: const Color(0xFF10B981),
      ),
      _JournalPageData(
        eyebrow: 'WEEKLY RHYTHM',
        title: friend.topActivities.isEmpty
            ? '${friend.formattedReclaimedHours}h Reclaimed'
            : friend.topActivities.take(2).join(' · '),
        body: splitBars.isEmpty
            ? '${friend.name} hasn\'t synced a 7-day time split yet.'
            : 'Top time buckets over the last 7 days:',
        bars: splitBars,
        metricLabel: 'RECLAIMED',
        metricValue: '${friend.formattedReclaimedHours}h off-screen',
        accentColor: const Color(0xFF8B5CF6),
      ),
      _JournalPageData(
        eyebrow: 'CLOSE CIRCLE · PRIVACY',
        title: 'Zero GPS shared',
        body: friend.topActivities.isNotEmpty
            ? 'Top activities: ${friend.topActivities.join(' · ')}\n\nOnly Streak, Reclaimed Hours, and Vibe Checks are shared.'
            : 'Only ${friend.name}\'s Streak, Reclaimed Hours, and Vibe Checks are shared.',
        metricLabel: 'LAST SYNCED',
        metricValue: DateFormat('MMM d, h:mm a').format(friend.updatedAt),
        accentColor: const Color(0xFFEC4899),
      ),
    ];

    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => _JournalStoryModal(
        authorName: friend.name,
        subtitle: 'Close Circle',
        pages: pages,
        onReact: onReactToFriend == null
            ? null
            : (emoji) => onReactToFriend!(friend, emoji),
      ),
    );
  }
}

class _StoryRingItem extends StatelessWidget {
  final String label;
  final String badgeText;
  final String subLabel;
  final List<Color> gradientColors;
  final bool isDashed;
  final VoidCallback onTap;

  const _StoryRingItem({
    required this.label,
    required this.badgeText,
    required this.subLabel,
    required this.gradientColors,
    this.isDashed = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 72,
          child: Column(
            children: [
              Container(
                width: 54,
                height: 54,
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: isDashed
                      ? null
                      : LinearGradient(
                          colors: gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  border: isDashed
                      ? Border.all(color: Colors.white24, width: 1.5)
                      : null,
                ),
                child: Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF131926),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: Colors.white54),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JournalPageData {
  final String eyebrow;
  final String title;
  final String? quote;
  final String? photoPath;
  final String body;
  final List<({String label, double hours})> bars;
  final String metricLabel;
  final String metricValue;
  final Color accentColor;

  const _JournalPageData({
    required this.eyebrow,
    required this.title,
    this.quote,
    this.photoPath,
    required this.body,
    this.bars = const [],
    required this.metricLabel,
    required this.metricValue,
    required this.accentColor,
  });
}

class _JournalStoryModal extends StatefulWidget {
  final String authorName;
  final String subtitle;
  final List<_JournalPageData> pages;
  final VoidCallback? onAddVibe;
  final Future<void> Function(String emoji)? onReact;

  const _JournalStoryModal({
    required this.authorName,
    required this.subtitle,
    required this.pages,
    this.onAddVibe,
    this.onReact,
  });

  @override
  State<_JournalStoryModal> createState() => _JournalStoryModalState();
}

class _JournalStoryModalState extends State<_JournalStoryModal> {
  final PageController _pageController = PageController();
  int _index = 0;
  String? _reaction;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int target) {
    if (target < 0) return;
    if (target >= widget.pages.length) {
      Navigator.pop(context);
      return;
    }
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final todayStr = DateFormat('EEEE, MMM d').format(DateTime.now());

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 580),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF171C30), Color(0xFF0B0F17)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withOpacity(0.15)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Story progress segments
              Row(
                children: List.generate(widget.pages.length, (i) {
                  return Expanded(
                    child: Container(
                      height: 3.5,
                      margin: EdgeInsets.only(
                        right: i == widget.pages.length - 1 ? 0 : 6,
                      ),
                      decoration: BoxDecoration(
                        color: i <= _index
                            ? widget.pages[_index].accentColor
                            : Colors.white24,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: const Color(0xFF8B5CF6).withOpacity(0.3),
                    child: Text(
                      widget.authorName.isNotEmpty
                          ? widget.authorName[0].toUpperCase()
                          : 'J',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.authorName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '${widget.subtitle} · $todayStr',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) {
                      if (details.localPosition.dx < constraints.maxWidth * 0.35) {
                        _goTo(_index - 1);
                      } else {
                        _goTo(_index + 1);
                      }
                    },
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: widget.pages.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (_, i) {
                        final page = widget.pages[i];
                        final maxBar = page.bars.isEmpty
                            ? 1.0
                            : page.bars
                                .map((b) => b.hours)
                                .reduce((a, b) => a > b ? a : b)
                                .clamp(1.0, 168.0);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              page.eyebrow,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                color: page.accentColor,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              page.title,
                              style: const TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w900,
                                height: 1.15,
                              ),
                            ),
                            if (page.photoPath != null &&
                                File(page.photoPath!).existsSync()) ...[
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.file(
                                  File(page.photoPath!),
                                  height: 160,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ],
                            if (page.quote != null && page.quote!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: page.accentColor.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border(
                                    left: BorderSide(
                                      color: page.accentColor,
                                      width: 3,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  '"${page.quote}"',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontStyle: FontStyle.italic,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.09),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    page.body,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      height: 1.45,
                                      color: Colors.white70,
                                    ),
                                  ),
                                  if (page.bars.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    for (final bar in page.bars)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 7),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(
                                                  bar.label.toUpperCase(),
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.white60,
                                                  ),
                                                ),
                                                Text(
                                                  '${bar.hours.toStringAsFixed(1)}h',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              child: LinearProgressIndicator(
                                                value: (bar.hours / maxBar)
                                                    .clamp(0.0, 1.0),
                                                minHeight: 5,
                                                backgroundColor: Colors.white10,
                                                valueColor:
                                                    AlwaysStoppedAnimation<Color>(
                                                  page.accentColor,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: page.accentColor.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${page.metricLabel}: ',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white60,
                                    ),
                                  ),
                                  Text(
                                    page.metricValue,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: page.accentColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final emoji in ['🔥', '👏', '💪', '✨'])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () async {
                          HapticFeedback.selectionClick();
                          setState(() => _reaction = emoji);
                          if (widget.onReact != null) {
                            await widget.onReact!(emoji);
                          }
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _reaction == emoji
                                ? const Color(0xFF10B981).withOpacity(0.25)
                                : Colors.white.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _reaction == emoji
                                  ? const Color(0xFF10B981)
                                  : Colors.white12,
                            ),
                          ),
                          child: Text(emoji, style: const TextStyle(fontSize: 15)),
                        ),
                      ),
                    ),
                  const Spacer(),
                  if (widget.onAddVibe != null)
                    TextButton.icon(
                      onPressed: widget.onAddVibe,
                      icon: const Icon(Icons.edit_note_rounded, size: 17),
                      label: const Text('Add Vibe', style: TextStyle(fontSize: 12)),
                    )
                  else ...[
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      tooltip: 'Previous',
                      onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      tooltip: 'Next',
                      onPressed: () => _goTo(_index + 1),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

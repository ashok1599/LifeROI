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

  const JournalStoriesBar({
    super.key,
    required this.myName,
    required this.myProfile,
    required this.myReclaimedHours,
    required this.todayStays,
    required this.todayVibes,
    required this.circle,
    required this.onTapVibeCheck,
  });

  @override
  Widget build(BuildContext context) {
    final dateLabel = DateFormat('EEE, MMM d').format(DateTime.now()).toUpperCase();
    final myLatestVibe = todayVibes.isNotEmpty ? todayVibes.first : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0E131D),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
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
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_reaction_outlined,
                        size: 13,
                        color: Color(0xFF6EE7B7),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Vibe Check',
                        style: TextStyle(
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
                      ? myLatestVibe.label
                      : '${myReclaimedHours}h saved',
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
                    badgeText: friend.name.isNotEmpty
                        ? friend.name.trim()[0].toUpperCase()
                        : 'F',
                    subLabel: '🔥 ${friend.streakDays}d',
                    gradientColors: const [
                      Color(0xFF8B5CF6),
                      Color(0xFFEC4899),
                    ],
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
        body: todayVibes.isNotEmpty && todayVibes.first.note != null
            ? '"${todayVibes.first.note}"'
            : 'You\'ve logged ${todayStays.length} places today and reclaimed ${myReclaimedHours}h this week.',
        metricLabel: 'STREAK & LEVEL',
        metricValue: '🔥 ${myProfile.streakDays}d · Lv ${myProfile.level}',
      ),
      _JournalPageData(
        eyebrow: 'PAGE 02 · TIME & SPOTS',
        title: topActs.isEmpty
            ? 'Quiet day so far'
            : topActs.take(2).join(' · '),
        body: todayStays.isEmpty
            ? 'Drop a 1-Tap Vibe Check or let Auto-Pilot capture your next spot.'
            : '${todayStays.length} stays captured today across ${todayStays.map((s) => s.bucket.shortLabel).toSet().join(', ')}.',
        metricLabel: 'RECLAIMED THIS WEEK',
        metricValue: '${myReclaimedHours}h off-screen',
      ),
      _JournalPageData(
        eyebrow: 'PAGE 03 · VIBE STAMPS',
        title: todayVibes.isEmpty
            ? 'No Vibe Checks yet today'
            : '${todayVibes.length} check-in${todayVibes.length == 1 ? '' : 's'} stamped',
        body: todayVibes.isEmpty
            ? 'Tap "Vibe Check" below to stamp what you\'re doing right now in 2 seconds.'
            : todayVibes
                .take(3)
                .map(
                  (v) =>
                      '${DateFormat('h:mm a').format(v.timestamp)}  ${v.emoji} ${v.label}${v.note != null ? ' — "${v.note}"' : ''}',
                )
                .join('\n'),
        metricLabel: 'JOURNAL MODE',
        metricValue: 'Private · On-device',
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
    final splitText = topBucketEntries.isEmpty
        ? 'Syncing time split…'
        : topBucketEntries
            .take(3)
            .map((e) => '${e.key.toUpperCase()}: ${(e.value / 60).toStringAsFixed(1)}h')
            .join(' · ');

    final pages = [
      _JournalPageData(
        eyebrow: 'CLOSE CIRCLE · ${friend.name.toUpperCase()}',
        title: 'Lv ${friend.level} ${friend.levelTitle}',
        body:
            '${friend.name} has reclaimed ${friend.formattedReclaimedHours}h this week and is on a ${friend.streakDays}-day streak.',
        metricLabel: 'STREAK',
        metricValue: '🔥 ${friend.streakDays} days',
      ),
      _JournalPageData(
        eyebrow: 'WEEKLY RHYTHM',
        title: friend.topActivities.isEmpty
            ? 'Balanced week'
            : friend.topActivities.take(2).join(' · '),
        body: splitText,
        metricLabel: 'RECLAIMED',
        metricValue: '${friend.formattedReclaimedHours}h saved',
      ),
      _JournalPageData(
        eyebrow: 'PRIVACY-FIRST SHARE',
        title: 'Zero GPS shared',
        body:
            'You only see ${friend.name}\'s streak, reclaimed hours, and general activity split.',
        metricLabel: 'UPDATED',
        metricValue: DateFormat('MMM d, h:mm a').format(friend.updatedAt),
      ),
    ];

    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => _JournalStoryModal(
        authorName: friend.name,
        subtitle: 'Close Circle',
        pages: pages,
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
  final String body;
  final String metricLabel;
  final String metricValue;

  const _JournalPageData({
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.metricLabel,
    required this.metricValue,
  });
}

class _JournalStoryModal extends StatefulWidget {
  final String authorName;
  final String subtitle;
  final List<_JournalPageData> pages;
  final VoidCallback? onAddVibe;

  const _JournalStoryModal({
    required this.authorName,
    required this.subtitle,
    required this.pages,
    this.onAddVibe,
  });

  @override
  State<_JournalStoryModal> createState() => _JournalStoryModalState();
}

class _JournalStoryModalState extends State<_JournalStoryModal> {
  int _index = 0;
  String? _reaction;

  void _next() {
    if (_index < widget.pages.length - 1) {
      setState(() => _index++);
    } else {
      Navigator.pop(context);
    }
  }

  void _prev() {
    if (_index > 0) setState(() => _index--);
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.pages[_index];
    final todayStr = DateFormat('EEEE, MMM d').format(DateTime.now());

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF15192B), Color(0xFF0C1018)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withOpacity(0.14)),
        ),
        child: GestureDetector(
          onTapUp: (details) {
            final width = context.size?.width ?? 360;
            if (details.localPosition.dx < width * 0.35) {
              _prev();
            } else {
              _next();
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Story progress segments
                Row(
                  children: List.generate(widget.pages.length, (i) {
                    return Expanded(
                      child: Container(
                        height: 3,
                        margin: EdgeInsets.only(
                          right: i == widget.pages.length - 1 ? 0 : 6,
                        ),
                        decoration: BoxDecoration(
                          color: i <= _index
                              ? const Color(0xFF10B981)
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
                const Spacer(),
                Text(
                  page.eyebrow,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: Color(0xFF6EE7B7),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  page.title,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withOpacity(0.09)),
                  ),
                  child: Text(
                    page.body,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: Colors.white70,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withOpacity(0.14),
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
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFC4B5FD),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    for (final emoji in ['🔥', '👏', '💪', '✨'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _reaction = emoji);
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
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
                            child: Text(emoji, style: const TextStyle(fontSize: 16)),
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (widget.onAddVibe != null)
                      TextButton.icon(
                        onPressed: widget.onAddVibe,
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: const Text('Add Vibe'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

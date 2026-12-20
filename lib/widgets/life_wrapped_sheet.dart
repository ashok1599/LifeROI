import 'package:flutter/material.dart';
import '../models/weekly_digest.dart';
import '../services/gamification_service.dart';
import '../services/reclaim_log_service.dart';

/// Opens a 4-card swipeable "Life Wrapped" story reel for Mirror.
Future<void> showLifeWrappedModal(
  BuildContext context, {
  required WeeklyDigest digest,
  required GamificationProfile gamification,
  required ReclaimStats reclaimStats,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (_) => _LifeWrappedModal(
      digest: digest,
      gamification: gamification,
      reclaimStats: reclaimStats,
    ),
  );
}

class _LifeWrappedModal extends StatefulWidget {
  final WeeklyDigest digest;
  final GamificationProfile gamification;
  final ReclaimStats reclaimStats;

  const _LifeWrappedModal({
    required this.digest,
    required this.gamification,
    required this.reclaimStats,
  });

  @override
  State<_LifeWrappedModal> createState() => _LifeWrappedModalState();
}

class _LifeWrappedModalState extends State<_LifeWrappedModal> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topEnergizer = widget.digest.topEnergizingPlaces.isNotEmpty
        ? widget.digest.topEnergizingPlaces.first.placeLabel
        : null;
    final topDrain = widget.digest.topDrainingPlaces.isNotEmpty
        ? widget.digest.topDrainingPlaces.first.placeLabel
        : null;
    final trackedHrs =
        (widget.digest.totalTrackedStayDuration.inMinutes / 60.0)
            .toStringAsFixed(1);

    final slides = [
      _WrappedSlide(
        gradient: const [Color(0xFF064E3B), Color(0xFF0B131E)],
        accent: const Color(0xFF10B981),
        eyebrow: '01 · HOURS RECLAIMED',
        headline: '${widget.reclaimStats.formattedHours}h saved',
        subtext:
            'You completed ${widget.reclaimStats.swapCount} off-screen swaps this week and reached Level ${widget.gamification.level} (${widget.gamification.levelTitle}).',
        badge:
            '🔥 ${widget.gamification.streakDays}-day streak · ${widget.gamification.xp} XP',
      ),
      _WrappedSlide(
        gradient: const [Color(0xFF312E81), Color(0xFF0D101B)],
        accent: const Color(0xFFA78BFA),
        eyebrow: '02 · TOP ENERGIZER',
        headline: topEnergizer ?? 'Keep rating stays',
        subtext: topEnergizer != null
            ? 'This spot or activity gave you the biggest energy boost over the last 7 days.'
            : 'Tap ⚡ Energized after a stay on Timeline to reveal what fuels you most.',
        badge: '${trackedHrs}h tracked this week',
      ),
      _WrappedSlide(
        gradient: const [Color(0xFF78350F), Color(0xFF11131A)],
        accent: const Color(0xFFFBBF24),
        eyebrow: '03 · NEW PLACES DISCOVERED',
        headline: '${widget.gamification.newPlacesThisMonth} new spots',
        subtext:
            'Breaking out of your usual 2–3 routines earned you +${widget.gamification.newPlacesThisMonth * 30} Novelty XP this month.',
        badge: 'Novelty Score · +30 XP per new spot',
      ),
      _WrappedSlide(
        gradient: const [Color(0xFF7F1D1D), Color(0xFF111218)],
        accent: const Color(0xFFF87171),
        eyebrow: '04 · BIGGEST DRAIN',
        headline: topDrain ?? 'No major drain logged',
        subtext: topDrain != null
            ? 'Notice when this pattern hits and swap just 15 minutes tomorrow for a walk or reading break.'
            : 'Nice balance — you kept doomscrolling and draining stays low this week.',
        badge: 'Swipe back anytime · Tap Done to exit',
      ),
    ];

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 540),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withOpacity(0.15)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) {
                final s = slides[i];
                return Container(
                  padding: const EdgeInsets.fromLTRB(22, 56, 22, 72),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: s.gradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        s.eyebrow,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: s.accent,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.headline,
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        s.subtext,
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: s.accent.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: s.accent.withOpacity(0.4)),
                        ),
                        child: Text(
                          s.badge,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: s.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            // Progress bars + close button
            Positioned(
              top: 16,
              left: 18,
              right: 12,
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: List.generate(slides.length, (i) {
                        return Expanded(
                          child: Container(
                            height: 3.5,
                            margin: EdgeInsets.only(
                              right: i == slides.length - 1 ? 0 : 6,
                            ),
                            decoration: BoxDecoration(
                              color: i <= _page ? Colors.white : Colors.white24,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            // Bottom swipe hint + Next button
            Positioned(
              left: 22,
              right: 18,
              bottom: 16,
              child: Row(
                children: [
                  Text(
                    'Swipe · ${_page + 1} of ${slides.length}',
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      if (_page < slides.length - 1) {
                        _controller.nextPage(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                        );
                      } else {
                        Navigator.pop(context);
                      }
                    },
                    child: Text(_page < slides.length - 1 ? 'Next' : 'Done'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WrappedSlide {
  final List<Color> gradient;
  final Color accent;
  final String eyebrow;
  final String headline;
  final String subtext;
  final String badge;

  const _WrappedSlide({
    required this.gradient,
    required this.accent,
    required this.eyebrow,
    required this.headline,
    required this.subtext,
    required this.badge,
  });
}

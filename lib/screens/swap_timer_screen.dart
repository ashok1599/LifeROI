import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/life_roi_provider.dart';
import '../services/activity_suggestions_service.dart';

/// Minimalist "Phone-Down Mode" countdown for completing an off-screen swap.
class SwapTimerScreen extends StatefulWidget {
  final ActivitySuggestion suggestion;

  const SwapTimerScreen({super.key, required this.suggestion});

  @override
  State<SwapTimerScreen> createState() => _SwapTimerScreenState();
}

class _SwapTimerScreenState extends State<SwapTimerScreen> {
  late int _selectedMinutes;
  late int _remainingSeconds;
  late int _totalSeconds;
  late DateTime _targetEndTime;
  late final AppLifecycleListener _lifecycleListener;
  Timer? _timer;
  bool _paused = false;
  bool _completed = false;

  static const _presets = [5, 15, 30, 45];

  @override
  void initState() {
    super.initState();
    _selectedMinutes = widget.suggestion.durationMinutes;
    _totalSeconds = _selectedMinutes * 60;
    _remainingSeconds = _totalSeconds;
    _targetEndTime = DateTime.now().add(Duration(seconds: _totalSeconds));
    _lifecycleListener = AppLifecycleListener(onResume: _syncFromClock);
    _startTicker();
  }

  void _syncFromClock() {
    if (_paused || _completed || !mounted) return;
    final left = _targetEndTime.difference(DateTime.now()).inSeconds;
    if (left <= 0) {
      _completeSwap();
    } else {
      setState(() => _remainingSeconds = left);
    }
  }

  void _setDurationMinutes(int minutes) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedMinutes = minutes;
      _totalSeconds = minutes * 60;
      _remainingSeconds = _totalSeconds;
      _targetEndTime = DateTime.now().add(Duration(seconds: _totalSeconds));
      _paused = false;
    });
  }

  void _extendFiveMinutes() {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedMinutes += 5;
      _totalSeconds += 300;
      _remainingSeconds += 300;
      _targetEndTime = _targetEndTime.add(const Duration(seconds: 300));
    });
  }

  void _togglePause() {
    setState(() {
      _paused = !_paused;
      if (!_paused) {
        _targetEndTime =
            DateTime.now().add(Duration(seconds: _remainingSeconds));
      }
    });
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _syncFromClock();
    });
  }

  Future<void> _completeSwap() async {
    if (_completed) return;
    _completed = true;
    _timer?.cancel();
    HapticFeedback.mediumImpact();

    final loggedSuggestion = ActivitySuggestion(
      title: widget.suggestion.title,
      description: widget.suggestion.description,
      durationMinutes: _selectedMinutes,
      targetBucket: widget.suggestion.targetBucket,
      energyTag: widget.suggestion.energyTag,
      icon: widget.suggestion.icon,
    );

    final provider = context.read<LifeRoiProvider>();
    await provider.logReclaimedSwap(loggedSuggestion);
    if (!mounted) return;

    final xp = 25 + _selectedMinutes;
    Navigator.pop(context, true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Completed "${loggedSuggestion.title}"! +${_selectedMinutes}m reclaimed · +$xp XP',
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycleListener.dispose();
    super.dispose();
  }

  String _formatClock(int totalSec) {
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.suggestion;
    final progress = _totalSeconds == 0
        ? 1.0
        : 1.0 - (_remainingSeconds / _totalSeconds);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone-Down Mode'),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: s.targetBucket.color.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${s.energyTag.toUpperCase()} · ${s.targetBucket.shortLabel.toUpperCase()}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: s.targetBucket.color,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      s.title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.description,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60, fontSize: 14),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: _presets.map((mins) {
                        return ChoiceChip(
                          label: Text('${mins}m'),
                          selected: _selectedMinutes == mins,
                          onSelected: (_) => _setDurationMinutes(mins),
                        );
                      }).toList(),
                    ),
                    const Spacer(),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: 200,
                      height: 200,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 200,
                            height: 200,
                            child: CircularProgressIndicator(
                              value: progress,
                              strokeWidth: 10,
                              backgroundColor: Colors.white10,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                s.targetBucket.color,
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _formatClock(_remainingSeconds),
                                style: const TextStyle(
                                  fontSize: 42,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.0,
                                ),
                              ),
                              Text(
                                _paused ? 'Paused' : 'Put your phone down',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white54,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Spacer(),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: _extendFiveMinutes,
                          child: const Text('+5m'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _togglePause,
                            icon: Icon(
                              _paused
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                            ),
                            label: Text(_paused ? 'Resume' : 'Pause'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _completeSwap,
                            icon: const Icon(Icons.check_rounded),
                            label: const Text('Complete'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

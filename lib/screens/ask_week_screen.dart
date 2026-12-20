import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/life_roi_provider.dart';
import '../services/gemini_insights_service.dart';

class _QaEntry {
  final String question;
  final String answer;

  const _QaEntry({required this.question, required this.answer});
}

class AskWeekScreen extends StatefulWidget {
  const AskWeekScreen({super.key});

  @override
  State<AskWeekScreen> createState() => _AskWeekScreenState();
}

class _AskWeekScreenState extends State<AskWeekScreen> {
  final _controller = TextEditingController();
  final List<_QaEntry> _history = [];
  bool _loading = false;
  String? _error;

  static const _suggestions = [
    'Where am I losing time, and what activities could replace doomscrolling?',
    'How many hours did I spend commuting vs. at the gym this week?',
    'Which places energized me the most vs. drained me?',
    'When was the last time I went to Third Wave Roasters?',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _ask(String question) async {
    final q = question.trim();
    if (q.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final provider = context.read<LifeRoiProvider>();
      final resp = await GeminiInsightsService.instance.askMyWeek(
        question: q,
        stays: provider.stays,
        legs: provider.legs,
      );
      if (mounted) {
        setState(() {
          _history.insert(0, _QaEntry(question: q, answer: resp));
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LifeRoiProvider>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF10241F), Color(0xFF121622)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFF22F3A8).withOpacity(0.32),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.verified_user_rounded, color: Color(0xFF22F3A8)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Privacy Guarantee: Only a coordinate-stripped JSON summary (labels, buckets, durations, mood) is sent to Gemini.',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ),
            ],
          ),
        ),
        if (provider.stays.isEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'No stays logged yet. Load demo data to try Ask My Week right away.',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.tonal(
                  onPressed: provider.loadDemoData,
                  child: const Text('Load Demo'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          minLines: 1,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Ask about your week or last 30 days...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_controller.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Clear',
                    onPressed: _loading
                        ? null
                        : () {
                            _controller.clear();
                            setState(() {});
                          },
                  ),
                IconButton(
                  icon: const Icon(Icons.send_rounded),
                  tooltip: 'Ask',
                  onPressed: _loading ? null : () => _ask(_controller.text),
                ),
              ],
            ),
          ),
          onSubmitted: _loading ? null : _ask,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _suggestions.map((s) {
            return ActionChip(
              label: Text(s, style: const TextStyle(fontSize: 12)),
              onPressed: _loading
                  ? null
                  : () {
                      _controller.text = s;
                      _ask(s);
                    },
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
        if (_error != null)
          Card(
            color: Colors.red.withOpacity(0.15),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ),
          ),
        if (_history.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Answers (${_history.length})',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white60,
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _history.clear()),
                icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                label: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ..._history.map(
            (entry) => Card(
              color: const Color(0xFF121622),
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: const Color(0xFF8B5CF6).withOpacity(0.28),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.question,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: Color(0xFF22F3A8),
                      ),
                    ),
                    const Divider(height: 18, color: Colors.white12),
                    SelectableText(
                      entry.answer,
                      style: const TextStyle(height: 1.5, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

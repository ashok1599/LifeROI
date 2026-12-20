import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/vibe_check_service.dart';

/// Opens a guided Daily Journal post sheet (vibe + optional note + optional photo, auto-expires in 24h).
Future<void> showVibeCheckSheet(
  BuildContext context, {
  required Future<void> Function(
    VibePreset preset,
    String? note,
    String? photoPath,
  ) onSubmit,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF0E131D),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _VibeCheckSheet(onSubmit: onSubmit),
  );
}

class _VibeCheckSheet extends StatefulWidget {
  final Future<void> Function(
    VibePreset preset,
    String? note,
    String? photoPath,
  ) onSubmit;

  const _VibeCheckSheet({required this.onSubmit});

  @override
  State<_VibeCheckSheet> createState() => _VibeCheckSheetState();
}

class _VibeCheckSheetState extends State<_VibeCheckSheet> {
  static const MethodChannel _cameraChannel =
      MethodChannel('com.liferoi.app/camera');

  static const List<({String label, String starter})> _prompts = [
    (label: '🎯 Focus', starter: 'Working on: '),
    (label: '🏆 Small win', starter: 'Today’s win: '),
    (label: '☕ Moment', starter: 'Right now I’m '),
    (label: '🌿 Recharge', starter: 'Unplugging to '),
  ];

  final TextEditingController _noteCtrl = TextEditingController();
  VibePreset _selected = VibeCheckService.presets.first;
  String? _photoPath;
  bool _capturingPhoto = false;
  bool _saving = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _capturePhoto() async {
    if (_capturingPhoto || _saving) return;
    setState(() => _capturingPhoto = true);
    try {
      final path = await _cameraChannel.invokeMethod<String>('capturePhoto');
      if (path != null && path.isNotEmpty && mounted) {
        setState(() => _photoPath = path);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Camera unavailable on this device')),
        );
      }
    } finally {
      if (mounted) setState(() => _capturingPhoto = false);
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    HapticFeedback.lightImpact();
    await widget.onSubmit(_selected, _noteCtrl.text, _photoPath);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Post to Today’s Journal',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    '24h AUTO-EXPIRY',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: Color(0xFF6EE7B7),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Pick a vibe, optionally add a quick note or photo. Disappears automatically after 24 hours.',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _prompts.map((p) {
                return ActionChip(
                  label: Text(p.label, style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    _noteCtrl.text = p.starter;
                    _noteCtrl.selection = TextSelection.fromPosition(
                      TextPosition(offset: _noteCtrl.text.length),
                    );
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLength: 80,
              decoration: InputDecoration(
                hintText: 'Add a 1-line note (optional)...',
                hintStyle: const TextStyle(fontSize: 12, color: Colors.white38),
                counterText: '',
                filled: true,
                fillColor: Colors.white.withOpacity(0.05),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _capturingPhoto ? null : _capturePhoto,
                  icon: Icon(
                    _photoPath != null
                        ? Icons.cameraswitch_rounded
                        : Icons.photo_camera_outlined,
                    size: 18,
                  ),
                  label: Text(
                    _capturingPhoto
                        ? 'Opening Camera...'
                        : (_photoPath != null ? 'Retake Photo' : 'Click a Photo'),
                  ),
                ),
                if (_photoPath != null) ...[
                  const SizedBox(width: 10),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.file(
                          File(_photoPath!),
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: -6,
                        right: -6,
                        child: GestureDetector(
                          onTap: () => setState(() => _photoPath = null),
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: Colors.black87,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: VibeCheckService.presets.map((preset) {
                final isSelected = _selected.id == preset.id;
                return InkWell(
                  onTap: _saving ? null : () => setState(() => _selected = preset),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF22F3A8).withOpacity(0.16)
                          : Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF22F3A8)
                            : Colors.white.withOpacity(0.12),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(preset.emoji, style: const TextStyle(fontSize: 15)),
                        const SizedBox(width: 6),
                        Text(
                          preset.label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: const Icon(Icons.send_rounded, size: 18),
                label: Text(_saving ? 'Posting...' : 'Post Story (24h)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

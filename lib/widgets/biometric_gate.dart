import 'package:flutter/material.dart';
import '../services/biometric_privacy_service.dart';

/// Wraps sensitive screens (Map, Mirror, Ask My Week) when the user enables
/// Biometric Privacy Lock in Settings.
class BiometricGate extends StatefulWidget {
  final Widget child;
  final String title;

  const BiometricGate({
    super.key,
    required this.child,
    this.title = 'Protected View',
  });

  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate> {
  bool _checking = true;
  bool _unlocked = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final enabled = await BiometricPrivacyService.instance.isLockEnabled();
    if (!enabled || BiometricPrivacyService.instance.isUnlockedThisSession) {
      if (mounted) {
        setState(() {
          _unlocked = true;
          _checking = false;
        });
      }
      return;
    }
    final ok = await BiometricPrivacyService.instance.unlockIfNeeded(
      reason: 'Unlock ${widget.title}',
    );
    if (mounted) {
      setState(() {
        _unlocked = ok;
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_unlocked) {
      return widget.child;
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              size: 48,
              color: Color(0xFF22F3A8),
            ),
            const SizedBox(height: 16),
            Text(
              '${widget.title} is locked',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Authenticate with biometrics or your device PIN to view your private timeline insights.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () {
                setState(() => _checking = true);
                _check();
              },
              icon: const Icon(Icons.fingerprint_rounded),
              label: const Text('Unlock'),
            ),
          ],
        ),
      ),
    );
  }
}

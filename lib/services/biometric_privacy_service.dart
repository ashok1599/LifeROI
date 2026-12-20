import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Optional biometric / device-PIN lock for sensitive views (Map, Mirror, Ask My Week).
class BiometricPrivacyService {
  BiometricPrivacyService._();
  static final BiometricPrivacyService instance = BiometricPrivacyService._();

  static const String _lockPref = 'privacy_lock_sensitive_views';
  final LocalAuthentication _auth = LocalAuthentication();
  bool _unlockedThisSession = false;

  bool get isUnlockedThisSession => _unlockedThisSession;

  void resetSessionUnlock() {
    _unlockedThisSession = false;
  }

  Future<bool> isLockEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_lockPref) ?? false;
  }

  Future<void> setLockEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lockPref, enabled);
    if (!enabled) {
      _unlockedThisSession = true;
    } else {
      _unlockedThisSession = false;
    }
  }

  Future<bool> isDeviceSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> unlockIfNeeded({
    String reason = 'Unlock your personal LifeROI insights',
  }) async {
    if (!await isLockEnabled()) return true;
    if (_unlockedThisSession) return true;
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) {
        _unlockedThisSession = true;
        return true;
      }
      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
      if (ok) _unlockedThisSession = true;
      return ok;
    } catch (_) {
      return false;
    }
  }
}

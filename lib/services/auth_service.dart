import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firestore_sync_service.dart';

/// Manages Firebase Google Sign-In, guest/offline mode, and OS biometric lock.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const String _biometricPref = 'biometric_lock_enabled';
  static const String _guestModePref = 'offline_guest_mode';

  final LocalAuthentication _localAuth = LocalAuthentication();
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  User? get currentUser {
    if (!FirestoreSyncService.instance.isInitialized) return null;
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  bool get isSignedInWithGoogle {
    final user = currentUser;
    if (user == null) return false;
    return !user.isAnonymous;
  }

  Future<bool> isGuestMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_guestModePref) ?? false;
  }

  Future<void> setGuestMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_guestModePref, enabled);
  }

  Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_biometricPref) ?? false;
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_biometricPref, enabled);
  }

  Future<bool> isBiometricAvailable() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics({
    String reason = 'Unlock TimeLine with your fingerprint or face',
  }) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<({User? user, String? error})> signInWithGoogle() async {
    try {
      final ready = await FirestoreSyncService.instance.initialize();
      if (!ready) {
        return (
          user: null,
          error: FirestoreSyncService.instance.lastError ??
              'Firebase is not initialized.',
        );
      }

      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        return (user: null, error: 'Google Sign-In cancelled');
      }

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCred =
          await FirebaseAuth.instance.signInWithCredential(credential);
      await setGuestMode(false);
      return (user: userCred.user, error: null);
    } catch (e) {
      return (user: null, error: e.toString());
    }
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    try {
      if (FirestoreSyncService.instance.isInitialized) {
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {}
    await setGuestMode(false);
  }
}

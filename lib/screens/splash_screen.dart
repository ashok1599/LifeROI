import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/life_roi_provider.dart';
import '../services/auth_service.dart';
import '../services/location_tracking_service.dart';
import 'login_screen.dart';

class SplashScreen extends StatefulWidget {
  final WidgetBuilder homeBuilder;

  const SplashScreen({super.key, required this.homeBuilder});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  bool _needsBiometricUnlock = false;
  bool _needsPermissionIntro = false;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();
    _bootstrap();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;

    final user = AuthService.instance.currentUser;
    final guest = await AuthService.instance.isGuestMode();
    final hasSession = user != null || guest;

    if (!hasSession) {
      _goToLogin();
      return;
    }

    final bioEnabled = await AuthService.instance.isBiometricEnabled();
    if (bioEnabled) {
      if (mounted) {
        setState(() {
          _needsBiometricUnlock = true;
          _checking = false;
        });
      }
      await _promptBiometric();
      return;
    }

    _goHomeOrShowPermissions();
  }

  Future<void> _goHomeOrShowPermissions() async {
    final prefs = await SharedPreferences.getInstance();
    final seenIntro = prefs.getBool('permission_intro_seen_v1') ?? false;
    final hasLoc = await LocationTrackingService.instance.hasLocationPermission();
    if (!seenIntro && !hasLoc) {
      if (mounted) {
        setState(() {
          _needsPermissionIntro = true;
          _needsBiometricUnlock = false;
          _checking = false;
        });
      }
      return;
    }
    _goHome();
  }

  Future<void> _acceptPermissionsAndEnter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('permission_intro_seen_v1', true);
    await LocationTrackingService.instance.enableAutoPilot();
    _goHome();
  }

  Future<void> _skipPermissionsAndEnter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('permission_intro_seen_v1', true);
    _goHome();
  }

  Future<void> _promptBiometric() async {
    final ok = await AuthService.instance.authenticateWithBiometrics();
    if (!mounted) return;
    if (ok) {
      await _goHomeOrShowPermissions();
    }
  }

  void _goHome() {
    if (!mounted) return;
    context.read<LifeRoiProvider>().loadLast30Days();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: widget.homeBuilder),
    );
  }

  void _goToLogin() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => LoginScreen(homeBuilder: widget.homeBuilder),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080A0F),
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: _fade,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF22F3A8).withOpacity(0.25),
                          blurRadius: 24,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset(
                        'assets/images/liferoi_logo.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'TimeLine',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Passive personal time & energy auditor',
                    style: TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                  const SizedBox(height: 36),
                  if (_checking)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Color(0xFF22F3A8),
                      ),
                    )
                  else if (_needsBiometricUnlock) ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF22F3A8),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                      ),
                      onPressed: _promptBiometric,
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: const Text(
                        'Unlock with Biometrics',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () async {
                        await AuthService.instance.signOut();
                        _goToLogin();
                      },
                      child: const Text(
                        'Switch Account',
                        style: TextStyle(color: Colors.white54),
                      ),
                    ),
                  ] else if (_needsPermissionIntro) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF121824),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF22F3A8).withOpacity(0.28),
                        ),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Why TimeLine Asks for Permissions',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 10),
                          _PermPurposeRow(
                            icon: Icons.location_on_rounded,
                            title: 'Location (Always / While Using)',
                            body:
                                'Logs your daily places and movement privately on-device — raw GPS never leaves your phone.',
                          ),
                          SizedBox(height: 8),
                          _PermPurposeRow(
                            icon: Icons.notifications_active_rounded,
                            title: 'Notifications',
                            body:
                                'Sends 1-tap Vibe Checks, gentle anti-doomscroll nudges, and Close Circle updates.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF22F3A8),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _acceptPermissionsAndEnter,
                        child: const Text(
                          'Continue & Allow',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _skipPermissionsAndEnter,
                      child: const Text(
                        'Not now',
                        style: TextStyle(color: Colors.white54),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PermPurposeRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _PermPurposeRow({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: const Color(0xFF22F3A8)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                body,
                style: const TextStyle(fontSize: 11, color: Colors.white60),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

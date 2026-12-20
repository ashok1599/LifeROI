import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'providers/life_roi_provider.dart';
import 'screens/ask_week_screen.dart';
import 'screens/map_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/swap_timer_screen.dart';
import 'screens/timeline_screen.dart';
import 'screens/weekly_digest_screen.dart';
import 'services/activity_suggestions_service.dart';
import 'services/firestore_sync_service.dart';
import 'services/notification_service.dart';
import 'widgets/biometric_gate.dart';
import 'widgets/vibe_check_sheet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirestoreSyncService.instance.initialize();
  await NotificationService.instance.initialize();
  runApp(const LifeRoiApp());
}

class LifeRoiApp extends StatelessWidget {
  const LifeRoiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => LifeRoiProvider()..loadLast30Days(),
      child: MaterialApp(
        title: 'TimeLine',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF080A0F),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF22F3A8),
            brightness: Brightness.dark,
            surface: const Color(0xFF121622),
          ),
          textTheme: ThemeData.dark().textTheme.copyWith(
                headlineSmall: const TextStyle(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
                titleLarge: const TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
                titleMedium: const TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF080A0F),
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            centerTitle: false,
          ),
          cardTheme: CardTheme(
            color: const Color(0xFF121622),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.white.withOpacity(0.08)),
            ),
          ),
          chipTheme: ChipThemeData(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            side: BorderSide(color: Colors.white.withOpacity(0.09)),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFF121622),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: const Color(0xFF0D1018),
            indicatorColor: const Color(0xFF22F3A8).withOpacity(0.16),
            iconTheme: WidgetStateProperty.resolveWith((states) {
              final selected = states.contains(WidgetState.selected);
              return IconThemeData(
                color: selected ? const Color(0xFF22F3A8) : Colors.white60,
              );
            }),
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              final selected = states.contains(WidgetState.selected);
              return TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? const Color(0xFF22F3A8) : Colors.white60,
              );
            }),
          ),
        ),
        home: SplashScreen(homeBuilder: (_) => const _HomeShell()),
      ),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell();

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  static const MethodChannel _deepLinkChannel =
      MethodChannel('com.liferoi.app/deep_link');
  int _index = 0;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          context.read<LifeRoiProvider>().loadLast30Days();
        }
      },
    );
    _deepLinkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onAction' && call.arguments is String) {
        _handleDeepLinkAction(call.arguments as String);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowWelcome();
      _consumePendingDeepLink();
    });
  }

  Future<void> _consumePendingDeepLink() async {
    try {
      final action =
          await _deepLinkChannel.invokeMethod<String>('consumePendingAction');
      if (action != null && action.isNotEmpty) {
        _handleDeepLinkAction(action);
      }
    } catch (_) {}
  }

  void _handleDeepLinkAction(String action) {
    if (!mounted) return;
    if (action == 'swap_timer') {
      final idea = ActivitySuggestionsService.instance
          .suggestionsForMaxMinutes(15)
          .first;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SwapTimerScreen(suggestion: idea),
        ),
      );
    } else if (action == 'vibe_check') {
      showVibeCheckSheet(
        context,
        onSubmit: (preset, note, photoPath) => context
            .read<LifeRoiProvider>()
            .logVibeCheck(preset, note: note, photoPath: photoPath),
      );
    }
  }

  Future<void> _maybeShowWelcome() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('onboarding_seen_v1') == true) return;
    await prefs.setBool('onboarding_seen_v1', true);
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/images/liferoi_logo.png',
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Welcome to TimeLine',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const _WelcomeStep(
              icon: Icons.sensors_rounded,
              title: '1. Auto-Pilot logs your real-world stops',
              sub: 'No manual timers—10+ min stays appear automatically.',
            ),
            const SizedBox(height: 12),
            const _WelcomeStep(
              icon: Icons.touch_app_rounded,
              title: '2. Tap what you actually did',
              sub: 'Pick one or more activities (WFH, Focus, Doomscrolling, or your own).',
            ),
            const SizedBox(height: 12),
            const _WelcomeStep(
              icon: Icons.bolt_rounded,
              title: '3. Break the Scroll anytime',
              sub: 'Tap the mint button to launch a 5–30m off-screen reset and earn XP.',
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Got it, let\'s go'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  static const _titles = [
    'Timeline',
    'Mirror',
    'Map',
    'Ask',
    'Settings',
  ];

  static const _screens = [
    TimelineScreen(),
    BiometricGate(title: 'Mirror', child: WeeklyDigestScreen()),
    BiometricGate(title: 'Map', child: MapScreen()),
    BiometricGate(title: 'Ask My Week', child: AskWeekScreen()),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final untaggedCount = context.select<LifeRoiProvider, int>(
      (p) => p.untaggedStays.length,
    );
    final gamification = context.select<LifeRoiProvider, dynamic>(
      (p) => p.gamification,
    );

    return Scaffold(
      extendBody: false,
      appBar: AppBar(
        backgroundColor: const Color(0xFF080A0F),
        titleSpacing: 14,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/liferoi_logo.png',
                width: 26,
                height: 26,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _titles[_index],
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.lightImpact();
                _showSosResetSheet(context);
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF22F3A8),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bolt_rounded,
                      size: 14,
                      color: Color(0xFF080A0F),
                    ),
                    SizedBox(width: 3),
                    Text(
                      'Reset',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF080A0F),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() => _index = 1),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF161B26),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      size: 14,
                      color: Colors.amber,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Lv ${gamification.level} · ${gamification.streakDays}d',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: _screens,
      ),
      bottomNavigationBar: _FloatingNavBar(
        selectedIndex: _index,
        untaggedCount: untaggedCount,
        onSelected: (i) {
          HapticFeedback.selectionClick();
          setState(() => _index = i);
        },
      ),
    );
  }

  void _showSosResetSheet(BuildContext context) {
    final quickResets =
        ActivitySuggestionsService.instance.suggestionsForMaxMinutes(30);
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Color(0xFF22F3A8)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'SOS: Break the Scroll',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      final pool = ActivitySuggestionsService.instance
                          .suggestionsForMaxMinutes(15);
                      final chosen =
                          pool[math.Random().nextInt(pool.length)];
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SwapTimerScreen(suggestion: chosen),
                        ),
                      );
                    },
                    icon: const Icon(Icons.casino_rounded, size: 16),
                    label: const Text('Surprise Me'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Pick a quick reset to launch Phone-Down Mode right now.',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              const SizedBox(height: 12),
              ...quickResets.take(4).map(
                    (item) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor:
                            item.targetBucket.color.withOpacity(0.18),
                        child: Icon(
                          item.icon,
                          color: item.targetBucket.color,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        '${item.title} (${item.durationMinutes}m)',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        item.description,
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: FilledButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SwapTimerScreen(suggestion: item),
                            ),
                          );
                        },
                        child: const Text('Start'),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _FloatingNavBar extends StatelessWidget {
  final int selectedIndex;
  final int untaggedCount;
  final ValueChanged<int> onSelected;

  const _FloatingNavBar({
    required this.selectedIndex,
    required this.untaggedCount,
    required this.onSelected,
  });

  static const _items = [
    (Icons.timeline_rounded, 'Timeline'),
    (Icons.pie_chart_rounded, 'Mirror'),
    (Icons.map_rounded, 'Map'),
    (Icons.auto_awesome_rounded, 'Ask'),
    (Icons.tune_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF121622).withOpacity(0.88),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white.withOpacity(0.12)),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 20,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(_items.length, (i) {
                  final selected = i == selectedIndex;
                  final item = _items[i];
                  Widget icon = Icon(
                    item.$1,
                    size: 20,
                    color:
                        selected ? const Color(0xFF080A0F) : Colors.white60,
                  );
                  if (i == 0 && untaggedCount > 0) {
                    icon = Badge(
                      label: Text('$untaggedCount'),
                      child: icon,
                    );
                  }
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelected(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFF22F3A8)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            icon,
                            const SizedBox(height: 2),
                            Text(
                              item.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: selected
                                    ? const Color(0xFF080A0F)
                                    : Colors.white60,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeStep extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;

  const _WelcomeStep({
    required this.icon,
    required this.title,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: const Color(0xFF22F3A8).withOpacity(0.15),
          child: Icon(icon, size: 17, color: const Color(0xFF22F3A8)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                sub,
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

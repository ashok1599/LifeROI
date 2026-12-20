import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/loyalty_provider.dart';
import 'screens/loyalty_hub_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LoopPerksApp());
}

class LoopPerksApp extends StatelessWidget {
  const LoopPerksApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => LoyaltyProvider()..loadAll(),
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
          cardTheme: CardTheme(
            color: const Color(0xFF121622),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.white.withOpacity(0.08)),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFF121622),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: const Color(0xFF0D1018),
            indicatorColor: const Color(0xFF22F3A8).withOpacity(0.16),
          ),
        ),
        home: const LoyaltyHubScreen(),
      ),
    );
  }
}

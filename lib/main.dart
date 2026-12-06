import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/app_state.dart';
import 'core/theme.dart';
import 'features/auth/auth_screens.dart';
import 'features/home/home_shell.dart';

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (d) {
      FlutterError.presentError(d);
    };
    PlatformDispatcher.instance.onError = (e, st) {
      debugPrint('Uncaught: $e\n$st');
      return true; // handled: never kill the app
    };
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (e) {
      debugPrint('SystemChrome failed: $e');
    }
    await initFirebase();
    runApp(ChangeNotifierProvider(create: (_) => AppState()..init(), child: const DukansApp()));
  }, (e, st) => debugPrint('Uncaught (zone): $e\n$st'));
}

/// Firebase is optional for now: any failure is logged and ignored.
Future<void> initFirebase() async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp().timeout(const Duration(seconds: 8));
    }
  } catch (e) {
    debugPrint('Firebase init skipped: $e');
  }
}

class DukansApp extends StatelessWidget {
  const DukansApp({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.watch<AppState>();
    return MaterialApp(
      title: 'DUKANS INDIA',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: a.themeMode,
      home: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: KeyedSubtree(key: ValueKey('${a.boot}|${a.session?.shopId}'), child: _gate(a))),
    );
  }

  Widget _gate(AppState a) => switch (a.boot) {
        Boot.loading => const SplashScreen(),
        Boot.onboarding => const OnboardingScreen(),
        Boot.signedOut => const AuthScreen(),
        Boot.needsShop => const ShopSetupScreen(),
        Boot.ready => const HomeShell(),
        Boot.error => Scaffold(
            body: Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Could not start: ${a.bootError}', textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: a.retry, child: const Text('Try again')),
                    ])))),
      };
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Logo(size: 96),
            SizedBox(height: 16),
            Text('DUKANS INDIA', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
          ]),
        ),
      );
}

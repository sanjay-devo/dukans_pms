import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/app_state.dart';
import 'core/theme.dart';
import 'features/auth/auth_screens.dart';
import 'features/home/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(ChangeNotifierProvider(create: (_) => AppState()..init(), child: const DukansApp()));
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
        Boot.error => Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not start: ${a.bootError}', textAlign: TextAlign.center)))),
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

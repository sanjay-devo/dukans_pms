import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:dukans_india/main.dart' as app;

/// Smoke test: cold start -> onboarding -> register owner -> create shop ->
/// visit every bottom tab. Fails on any uncaught exception.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester t, [int s = 3]) async {
    for (var i = 0; i < s * 4; i++) {
      await t.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> tapText(WidgetTester t, String text) async {
    final f = find.text(text).last;
    await t.ensureVisible(f);
    await settle(t, 1);
    await t.tap(f);
    await settle(t);
  }

  Future<void> fill(WidgetTester t, String label, String v) async {
    final f = find.widgetWithText(TextFormField, label).first;
    await t.ensureVisible(f);
    await t.enterText(f, v);
    await t.pump();
  }

  testWidgets('launch and navigate main screens', timeout: const Timeout(Duration(minutes: 6)), (t) async {
    app.main();
    await settle(t, 6);
    debugPrint('SMOKE: started');

    if (find.text('Skip').evaluate().isNotEmpty) await tapText(t, 'Skip');
    if (find.text('New shop? Create an account').evaluate().isNotEmpty) {
      await tapText(t, 'New shop? Create an account');
      await fill(t, 'Your name', 'Smoke Owner');
      await fill(t, 'Email', 'smoke${DateTime.now().millisecondsSinceEpoch}@test.in');
      await fill(t, 'Mobile number', '9876543210');
      await fill(t, 'Password', 'Smoke12345');
      await tapText(t, 'Create account');
      await settle(t, 3);
      if (find.text('I saved it').evaluate().isNotEmpty) await tapText(t, 'I saved it');
    }
    if (find.text('Create shop').evaluate().isNotEmpty) {
      await fill(t, 'Shop / business name', 'Smoke Shop');
      await fill(t, 'Owner name', 'Smoke Owner');
      await fill(t, 'Shop phone', '9876543210');
      await tapText(t, 'Create shop');
      await settle(t, 3);
    }
    debugPrint('SMOKE: reached home shell');
    expect(find.text('Home'), findsWidgets);
    for (final tab in ['Sales', 'Products', 'Stock', 'More', 'Home']) {
      await t.tap(find.text(tab).last);
      await settle(t, 2);
      expect(t.takeException(), isNull, reason: 'exception on $tab');
    }
  });
}

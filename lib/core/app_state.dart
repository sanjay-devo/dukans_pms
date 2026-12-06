import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/auth_repository.dart';
import '../data/database.dart';
import '../data/repositories.dart';
import '../data/session.dart';

enum Boot { loading, onboarding, signedOut, needsShop, ready, error }

/// App-wide state: database, repositories, session, theme. `version` bumps after
/// every write so visible screens reload from persisted data.
class AppState extends ChangeNotifier {
  final store = AppDatabase();
  late SharedPreferences prefs;
  late AuthRepository auth;
  late ShopRepository shops;
  late CatalogRepository catalog;
  late SalesRepository sales;
  late PurchaseRepository purchases;
  late PartyRepository customers, suppliers;
  late StaffRepository staff;
  late ReportRepository reports;

  Boot boot = Boot.loading;
  String? bootError;
  Rec? user;
  Session? session;
  int version = 0;
  ThemeMode themeMode = ThemeMode.system;

  Session get s => session!;

  Future<void> init() async {
    try {
      prefs = await SharedPreferences.getInstance();
      themeMode = ThemeMode.values[prefs.getInt('theme') ?? 0];
      await store.open().timeout(const Duration(seconds: 15));
      _repos();
      if (!(prefs.getBool('onboarded') ?? false)) {
        boot = Boot.onboarding;
      } else {
        await _restore();
      }
    } catch (e) {
      boot = Boot.error;
      bootError = '$e';
    }
    notifyListeners();
  }

  /// Retry start-up after a failure (shown on the error screen).
  Future<void> retry() async {
    boot = Boot.loading;
    bootError = null;
    notifyListeners();
    await init();
  }

  void _repos() {
    final d = store.db;
    auth = AuthRepository(d);
    shops = ShopRepository(d);
    catalog = CatalogRepository(d);
    sales = SalesRepository(d);
    purchases = PurchaseRepository(d);
    customers = PartyRepository(d, 'customers');
    suppliers = PartyRepository(d, 'suppliers');
    staff = StaffRepository(d);
    reports = ReportRepository(d);
  }

  Future<void> _restore() async {
    final uid = prefs.getString('uid');
    user = uid == null ? null : await auth.userById(uid);
    if (user == null) {
      boot = Boot.signedOut;
      return;
    }
    await _loadShop();
  }

  Future<void> _loadShop() async {
    final ms = await auth.membershipsFor(user!['id'] as String);
    if (ms.isEmpty) {
      session = null;
      boot = Boot.needsShop;
      return;
    }
    final pref = prefs.getString('shop');
    final m = ms.firstWhere((e) => e['shop_id'] == pref, orElse: () => ms.first);
    final shop = await shops.shop(m['shop_id'] as String);
    session = Session(user!, shop!, Map.of(m));
    await prefs.setString('shop', shop['id'] as String);
    await store.db.update('members', {'last_active': DateTime.now().millisecondsSinceEpoch}, where: 'id = ?', whereArgs: [m['id']]);
    boot = Boot.ready;
  }

  Future<void> finishOnboarding() async {
    await prefs.setBool('onboarded', true);
    await _restore();
    notifyListeners();
  }

  Future<void> signedIn(Rec u) async {
    user = u;
    await prefs.setString('uid', u['id'] as String);
    await _loadShop();
    notifyListeners();
  }

  Future<void> shopCreated() async {
    await _loadShop();
    notifyListeners();
  }

  /// Re-reads shop + membership (after settings/permission changes).
  Future<void> refreshSession() async {
    if (user == null) return;
    user = await auth.userById(user!['id'] as String);
    if (user == null) return signOut();
    await _loadShop();
    changed();
  }

  Future<void> signOut() async {
    await prefs.remove('uid');
    user = null;
    session = null;
    boot = Boot.signedOut;
    notifyListeners();
  }

  void changed() {
    version++;
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode m) async {
    themeMode = m;
    await prefs.setInt('theme', m.index);
    notifyListeners();
  }

  /// Replace the local database with a backup file (validated first).
  Future<void> restoreBackup(String file) async {
    final f = File(file);
    final head = await f.openRead(0, 16).first;
    if (String.fromCharCodes(head.take(15)) != 'SQLite format 3') throw AppError('This is not a DUKANS backup file.');
    final path = await store.path();
    await store.close();
    await f.copy(path);
    await store.open();
    _repos();
    await _restore();
    changed();
  }
}

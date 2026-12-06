import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';
import '../core/money.dart';
import 'session.dart';

/// Local account store. Passwords are salted + iterated SHA-256 (never plaintext).
class AuthRepository {
  final Database db;
  AuthRepository(this.db);

  static String _salt() {
    final r = Random.secure();
    return base64Url.encode(List.generate(16, (_) => r.nextInt(256)));
  }

  static String hash(String secret, String salt) {
    List<int> bytes = utf8.encode('$salt:$secret');
    for (var i = 0; i < 12000; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return base64Url.encode(bytes);
  }

  static String? validatePassword(String p) {
    if (p.length < 8) return 'At least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(p) || !RegExp(r'\d').hasMatch(p)) return 'Use letters and numbers';
    return null;
  }

  static String? validateEmail(String e) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e.trim()) ? null : 'Enter a valid email';

  static String? validatePhone(String p, {bool required = false}) {
    final v = p.trim();
    if (v.isEmpty) return required ? 'Required' : null;
    return RegExp(r'^(\+91)?[6-9]\d{9}$').hasMatch(v.replaceAll(' ', '')) ? null : 'Enter a valid 10-digit mobile number';
  }

  /// Creates a user; returns the one-time recovery code shown to the owner.
  Future<({Rec user, String recovery})> register({required String name, required String email, String? phone, required String password}) async {
    final e = email.trim().toLowerCase();
    final exists = await db.query('users', where: 'email = ?', whereArgs: [e]);
    if (exists.isNotEmpty) throw AppError('An account with this email already exists.');
    final salt = _salt();
    final recovery = _recoveryCode();
    final row = {
      'id': newId(), 'name': name.trim(), 'email': e, 'phone': phone?.trim(),
      'pass_hash': hash(password, salt), 'salt': salt, 'recovery_hash': hash(recovery, salt), 'created_at': nowMs(),
    };
    await db.insert('users', row);
    return (user: row, recovery: recovery);
  }

  static String _recoveryCode() {
    const c = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(3, (_) => List.generate(4, (_) => c[r.nextInt(c.length)]).join()).join('-');
  }

  Future<Rec> signIn(String email, String password) async {
    final rows = await db.query('users', where: 'email = ?', whereArgs: [email.trim().toLowerCase()]);
    if (rows.isEmpty) throw AppError('Email or password is incorrect.');
    final u = rows.first;
    final locked = u['locked_until'] as int? ?? 0;
    if (locked > nowMs()) {
      throw AppError('Too many attempts. Try again in ${((locked - nowMs()) / 60000).ceil()} min.');
    }
    if (hash(password, u['salt'] as String) != u['pass_hash']) {
      final f = (u['failed'] as int? ?? 0) + 1;
      await db.update('users', {'failed': f >= 5 ? 0 : f, 'locked_until': f >= 5 ? nowMs() + 5 * 60000 : 0}, where: 'id = ?', whereArgs: [u['id']]);
      throw AppError('Email or password is incorrect.');
    }
    await db.update('users', {'failed': 0, 'locked_until': 0}, where: 'id = ?', whereArgs: [u['id']]);
    return u;
  }

  Future<bool> verify(String userId, String password) async {
    final u = await userById(userId);
    return u != null && hash(password, u['salt'] as String) == u['pass_hash'];
  }

  Future<Rec?> userById(String id) async {
    final r = await db.query('users', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : r.first;
  }

  /// Forgot password: email + recovery code -> new password. Returns a fresh recovery code.
  Future<String> resetWithRecovery(String email, String code, String newPassword) async {
    final rows = await db.query('users', where: 'email = ?', whereArgs: [email.trim().toLowerCase()]);
    if (rows.isEmpty || rows.first['recovery_hash'] == null ||
        hash(code.trim().toUpperCase(), rows.first['salt'] as String) != rows.first['recovery_hash']) {
      throw AppError('Email or recovery code is incorrect. Staff can ask the owner to reset their password.');
    }
    return _setPassword(rows.first['id'] as String, newPassword);
  }

  Future<String> _setPassword(String userId, String pw) async {
    final salt = _salt();
    final rec = _recoveryCode();
    await db.update('users', {'salt': salt, 'pass_hash': hash(pw, salt), 'recovery_hash': hash(rec, salt), 'failed': 0, 'locked_until': 0},
        where: 'id = ?', whereArgs: [userId]);
    return rec;
  }

  Future<String> changePassword(String userId, String current, String next) async {
    if (!await verify(userId, current)) throw AppError('Current password is incorrect.');
    return _setPassword(userId, next);
  }

  /// Owner resets a staff member's password (staff must belong to owner's shop).
  Future<void> ownerResetStaff(Session s, String staffUserId, String pw) async {
    s.require(Perm.staff);
    final m = await db.query('members', where: 'shop_id = ? AND user_id = ? AND role = ?', whereArgs: [s.shopId, staffUserId, 'staff']);
    if (m.isEmpty) throw AppError('Staff member not found.');
    await _setPassword(staffUserId, pw);
  }

  Future<List<Rec>> membershipsFor(String userId) =>
      db.rawQuery('SELECT m.*, s.name AS shop_name FROM members m JOIN shops s ON s.id = m.shop_id WHERE m.user_id = ? AND m.active = 1', [userId]);

  /// Deletes the account. An owner's shop and all its data are deleted too.
  Future<void> deleteAccount(Session s, String password) async {
    if (!await verify(s.userId, password)) throw AppError('Password is incorrect.');
    await db.transaction((t) async {
      if (s.isOwner) {
        final staff = await t.query('members', where: 'shop_id = ? AND role = ?', whereArgs: [s.shopId, 'staff']);
        for (final m in staff) {
          await t.delete('users', where: 'id = ?', whereArgs: [m['user_id']]);
        }
        await t.delete('audit_log', where: 'shop_id = ?', whereArgs: [s.shopId]);
        await t.delete('shops', where: 'id = ?', whereArgs: [s.shopId]);
      } else {
        await t.delete('members', where: 'user_id = ?', whereArgs: [s.userId]);
      }
      await t.delete('users', where: 'id = ?', whereArgs: [s.userId]);
    });
  }
}

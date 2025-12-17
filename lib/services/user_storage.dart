// lib/services/user_storage.dart

import 'package:hive_flutter/hive_flutter.dart';
import '../models/app_user.dart';

class UserStorage {
  static const String boxName = 'users_box';
  static const String keyUser = 'current_user';
  static const String keyLoggedIn = 'logged_in';

  static late Box _box;

  /// À appeler dans main() AVANT runApp()
  static Future<void> init() async {
    _box = await Hive.openBox(boxName);
  }

  // ---------- Utilisateur enregistré ----------

  static Future<void> saveUser(AppUser user) async {
    await _box.put(keyUser, user.toMap());
  }

  static AppUser? getCurrentUser() {
    final raw = _box.get(keyUser);
    if (raw == null) return null;
    if (raw is! Map) return null;

    final map = Map<String, dynamic>.from(raw);
    return AppUser.fromMap(map);
  }

  // ---------- État de connexion (login / logout) ----------

  static Future<void> setLoggedIn(bool value) async {
    await _box.put(keyLoggedIn, value);
  }

  static bool isLoggedIn() {
    return _box.get(keyLoggedIn, defaultValue: false) as bool;
  }

  static Future<void> logout() async {
    await setLoggedIn(false);
  }
}

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import 'session_store.dart'
    if (dart.library.js_interop) '../web/session_store.dart'
    as store;

class Session {
  Session._();
  static final Session instance = Session._();

  int? id;
  String? name;
  String? email;
  String? token;
  String? photoPath;

  bool get isLoggedIn => id != null && (token?.isNotEmpty ?? false);
  Future<void>? _writes;

  // Serialize changes so logout always wins over a pending login save.
  Future<void> _save(String? value) {
    final next = (_writes ?? Future<void>.value()).then((_) async {
      try {
        await store.writeSession(value);
      } catch (_) {
        // A restricted browser or device may only support an in-memory session.
      }
    });
    _writes = next;
    return next.whenComplete(() {
      if (identical(_writes, next)) _writes = null;
    });
  }

  void _assign(Map<String, dynamic> clinician) {
    id = clinician['id'] as int;
    name = clinician['name'] as String;
    email = clinician['email'] as String;
    photoPath = clinician['photo_path'] as String? ?? '';
    token = clinician['token'] as String?;
  }

  Future<void> set(Map<String, dynamic> user, {required String server}) {
    _assign(user);
    return _save(
      jsonEncode({
        'id': id,
        'name': name,
        'email': email,
        'token': token,
        'server': server,
      }),
    );
  }

  Future<void> clear() {
    id = null;
    name = email = token = photoPath = null;
    return _save(null);
  }

  Future<void> migratePreferences({required String server}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key
          in prefs
              .getKeys()
              .where((key) => key.startsWith('history_') && key.contains('@'))
              .toList()) {
        await prefs.remove(key);
      }
      final legacy = prefs.getString('active_session');
      if (legacy != null) {
        try {
          if (await store.readSession() == null) {
            final user = jsonDecode(legacy) as Map<String, dynamic>;
            await store.writeSession(
              jsonEncode({
                for (final field in ['id', 'name', 'email', 'token'])
                  field: user[field],
                'server': server,
              }),
            );
          }
        } finally {
          await prefs.remove('active_session');
        }
      }
    } catch (_) {
      // No persistent storage is required to sign in.
    }
  }

  Future<bool> restoreSession({required String server}) async {
    final pending = _writes;
    if (pending != null) await pending;
    try {
      final value = await store.readSession();
      if (value == null || value.isEmpty) return false;
      final stored = jsonDecode(value) as Map<String, dynamic>;
      // The server preference is shared by tabs, but each tab has its own token.
      if (stored['server'] != server) {
        await clear();
        return false;
      }
      _assign(stored);
      return isLoggedIn;
    } catch (_) {
      await clear();
      return false;
    }
  }

  String get doctorId => id?.toString() ?? '';
  String get displayName => name ?? 'Clinician';
  String get initial =>
      displayName.isNotEmpty ? displayName[0].toUpperCase() : 'C';
}

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _store = FlutterSecureStorage();
const _key = 'sentry_session_v2';

Future<String?> readSession() => _store.read(key: _key);
Future<void> writeSession(String? value) => value == null
    ? _store.delete(key: _key)
    : _store.write(key: _key, value: value);

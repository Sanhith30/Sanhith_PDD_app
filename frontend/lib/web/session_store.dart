import 'package:web/web.dart' as web;

// Keep the bearer token out of persistent browser preferences.
const _key = 'sentry_session_v2';

Future<String?> readSession() async => web.window.sessionStorage.getItem(_key);
Future<void> writeSession(String? value) async {
  final store = web.window.sessionStorage;
  if (value == null) {
    store.removeItem(_key);
  } else {
    store.setItem(_key, value);
  }
}

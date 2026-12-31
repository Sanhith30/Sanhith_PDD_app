import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oral_ulcer_ai/db/local_db.dart';
import 'package:oral_ulcer_ai/db/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Only accept HTTPS and local development servers', () {
    expect(LocalDb.validServer('https://clinic.example'), isTrue);
    expect(LocalDb.validServer('http://localhost:5000'), isTrue);
    expect(LocalDb.validServer('http://clinic.example'), isFalse);
    expect(LocalDb.validServer('https://name@clinic.example'), isFalse);
  });

  test('Changing servers clears the previous clinician session', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await Session.instance.set({
      'id': 1,
      'name': 'Example',
      'email': 'test@example.org',
      'token': 'example',
    }, server: LocalDb.baseUrl);
    await LocalDb.setBaseUrl('http://localhost:5000/');
    expect(LocalDb.baseUrl, 'http://localhost:5000');
    expect(Session.instance.isLoggedIn, isFalse);
    expect(LocalDb.instance.headers.containsKey('Authorization'), isFalse);
  });
}

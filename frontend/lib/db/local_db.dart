import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'session.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  API SERVICE  ·  Connects to PostgreSQL FastAPI Backend
// ─────────────────────────────────────────────────────────────────────────────

class LocalDb {
  LocalDb._();
  static final LocalDb instance = LocalDb._();

  // Runtime override for the configured backend.
  static String? _dynamicBaseUrl;

  static String get baseUrl {
    return _dynamicBaseUrl ??
        const String.fromEnvironment(
          'API_BASE_URL',
          defaultValue: 'https://sanhith30-oral-ulcer-ai-backend.hf.space',
        );
  }

  static Future<void> loadBaseUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('server_base_url_v2');
      if (saved != null && validServer(saved)) _dynamicBaseUrl = saved;
    } catch (_) {}
  }

  static bool validServer(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    return uri.scheme == 'https' ||
        (uri.scheme == 'http' &&
            ['localhost', '127.0.0.1', '10.0.2.2'].contains(uri.host));
  }

  static Future<void> setBaseUrl(String newUrl) async {
    final url = newUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (!validServer(url)) throw const FormatException('Invalid server URL');
    if (url == baseUrl) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('active_session');
    await Session.instance.clear();
    await prefs.setString('server_base_url_v2', url);
    _dynamicBaseUrl = url;
  }

  Future<bool> restoreSession() async {
    final session = Session.instance;
    if (!await session.restoreSession(server: baseUrl) || !session.isLoggedIn) {
      return false;
    }
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/auth/session'), headers: headers)
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 401 || response.statusCode == 403) {
        await session.clear();
        return false;
      }
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['id'] is int &&
            data['email'] is String &&
            data['name'] is String) {
          await session.set({...data, 'token': session.token}, server: baseUrl);
        }
        session.photoPath = data['photo_path'] as String?;
        return true;
      }
    } catch (_) {
      // Only a validated session can enter the clinical workspace.
    }
    await session.clear();
    return false;
  }

  Future<int?> pingServer() async {
    try {
      final stopwatch = Stopwatch()..start();
      final res = await http
          .get(Uri.parse(baseUrl))
          .timeout(const Duration(seconds: 4));
      stopwatch.stop();
      if (res.statusCode == 200) {
        return stopwatch.elapsedMilliseconds;
      }
    } catch (_) {}
    return null; // disconnected
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  APP SETTINGS / ONBOARDING
  // ══════════════════════════════════════════════════════════════════════════

  Future<bool> isOnboardingDone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('onboarding_done') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> markOnboardingDone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_done', true);
    } catch (_) {}
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  CLINICIAN / AUTH
  // ══════════════════════════════════════════════════════════════════════════

  Future<Map<String, dynamic>?> signIn(String email, String password) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/login'),
            headers: {
              'Content-Type': 'application/json',
              'Bypass-Tunnel-Reminder': 'true',
            },
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final user = data['user'] as Map<String, dynamic>;
        user['token'] = data['access_token'];
        return user;
      } else {
        if (res.statusCode == 429) {
          throw const FormatException(
            'Too many attempts. Wait before signing in again.',
          );
        }
        if (res.statusCode == 401 || res.statusCode == 403) return null;
        throw const FormatException(
          'Sign-in is unavailable. Please try again.',
        );
      }
    } on FormatException catch (error) {
      throw Exception(
        error.source == null
            ? error.message
            : 'Sign-in is unavailable. Please try again.',
      );
    } catch (_) {
      throw Exception('Check your connection and try signing in again.');
    }
  }

  Future<Map<String, dynamic>?> signUp(
    String name,
    String email,
    String password,
  ) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/signup'),
            headers: {
              'Content-Type': 'application/json',
              'Bypass-Tunnel-Reminder': 'true',
            },
            body: jsonEncode({
              'name': name,
              'email': email,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final user = data['user'] as Map<String, dynamic>;
        user['token'] = data['access_token'];
        // Mark as new signup for tour
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('show_tour_next', true);
        return user;
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/reset_password'),
            headers: {
              'Content-Type': 'application/json',
              'Bypass-Tunnel-Reminder': 'true',
            },
            body: jsonEncode({'email': email}),
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        return {"success": true, "message": "If registered, check your email."};
      }
      return {
        "success": false,
        "message": res.statusCode == 429
            ? 'Wait before requesting another code.'
            : 'Unable to request a code. Check your email address and try again.',
      };
    } catch (_) {
      return {"success": false, "message": "Network error. Please try again."};
    }
  }

  // A null result means success. Do not return raw server errors to a form.
  Future<String?> confirmPasswordReset(
    String email,
    String otp,
    String newPassword,
  ) => _passwordRequest('confirm_password_reset', {
    'email': email,
    'otp': otp,
    'new_password': newPassword,
  });

  Future<String?> changePassword(
    String email,
    String oldPassword,
    String newPassword,
  ) => _passwordRequest('change_password', {
    'email': email,
    'old_password': oldPassword,
    'new_password': newPassword,
  }, signedIn: true);

  Future<String?> _passwordRequest(
    String operation,
    Map<String, String> body, {
    bool signedIn = false,
  }) async {
    final session = Session.instance;
    final originalToken = session.token;
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/$operation'),
            headers: signedIn ? headers : {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));
      if (response.statusCode == 429) {
        return 'Too many requests. Wait before trying again.';
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        return 'Check your current password or sign in again.';
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        if (signedIn &&
            session.isLoggedIn &&
            session.token == originalToken &&
            data['access_token'] is String) {
          await session.set({
            'id': session.id,
            'name': session.name,
            'email': session.email,
            'token': data['access_token'],
            'photo_path': session.photoPath,
          }, server: baseUrl);
        }
        return null;
      }
      if (data['detail'] ==
          'Choose a password different from the last three.') {
        return 'Choose a password different from the last three.';
      }
      if (response.statusCode == 400 || response.statusCode == 422) {
        return signedIn
            ? 'Check the password requirements.'
            : 'Invalid or expired verification code. Request a new code.';
      }
    } catch (_) {}
    return 'Could not update your password. Check your connection and try again.';
  }

  Future<bool> updateProfilePhoto({
    String? localPhotoPath,
    Uint8List? imageBytes,
    String? fileName,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/clinicians/profile_photo');
      final request = http.MultipartRequest('POST', uri);

      final token = Session.instance.token;
      request.headers.addAll({'Bypass-Tunnel-Reminder': 'true'});
      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      if (kIsWeb) {
        if (imageBytes != null) {
          request.files.add(
            http.MultipartFile.fromBytes(
              'photo',
              imageBytes,
              filename: fileName ?? 'profile.jpg',
            ),
          );
        } else {
          return false;
        }
      } else {
        if (localPhotoPath != null) {
          request.files.add(
            await http.MultipartFile.fromPath('photo', localPhotoPath),
          );
        } else if (imageBytes != null) {
          request.files.add(
            http.MultipartFile.fromBytes(
              'photo',
              imageBytes,
              filename: fileName ?? 'profile.jpg',
            ),
          );
        } else {
          return false;
        }
      }

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final String serverPath = data['photo_path']?.toString() ?? '';
        if (serverPath.isNotEmpty) {
          Session.instance.photoPath = serverPath;
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<String?> uploadPatientPhoto({
    required String patientId,
    String? localPath,
    Uint8List? imageBytes,
    String? fileName,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/patients/profile_photo');
      final request = http.MultipartRequest('POST', uri);

      final token = Session.instance.token;
      request.headers.addAll({'Bypass-Tunnel-Reminder': 'true'});
      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      request.fields['patient_id'] = patientId;

      if (kIsWeb) {
        if (imageBytes != null) {
          request.files.add(
            http.MultipartFile.fromBytes(
              'photo',
              imageBytes,
              filename: fileName ?? 'profile.jpg',
            ),
          );
        } else {
          return null;
        }
      } else {
        if (localPath != null) {
          request.files.add(
            await http.MultipartFile.fromPath('photo', localPath),
          );
        } else if (imageBytes != null) {
          request.files.add(
            http.MultipartFile.fromBytes(
              'photo',
              imageBytes,
              filename: fileName ?? 'profile.jpg',
            ),
          );
        } else {
          return null;
        }
      }

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['photo_path']?.toString();
      }
    } catch (_) {}
    return null;
  }

  Map<String, String> get headers {
    final token = Session.instance.token;
    final Map<String, String> h = {
      'Content-Type': 'application/json',
      'Bypass-Tunnel-Reminder': 'true',
    };
    if (token != null) {
      h['Authorization'] = 'Bearer $token';
    }
    return h;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  PATIENTS
  // ══════════════════════════════════════════════════════════════════════════

  Future<Map<String, dynamic>?> getPatient(String patientId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/patients/${Uri.encodeComponent(patientId)}'),
        headers: headers,
      );
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  Future<void> savePatient({
    required String patientId,
    required String name,
    required int age,
    required String sex,
    String photoPath = '',
    Map<String, dynamic> clinicalData = const {},
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/patients'),
      headers: headers,
      body: jsonEncode({
        'patient_id': patientId,
        'name': name,
        'age': age,
        'sex': sex,
        'photo_path': photoPath,
        'clinical_json': jsonEncode(clinicalData),
        'doctor_id': Session.instance.doctorId,
        'last_updated': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    if (res.statusCode != 200 || jsonDecode(res.body)["success"] != true) {
      final detail = res.statusCode == 409 || res.statusCode == 422
          ? jsonDecode(res.body)['detail']
          : null;
      throw Exception(detail is String ? detail : 'Patient could not be saved');
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  CASES
  // ══════════════════════════════════════════════════════════════════════════

  Future<int> insertCase({
    required String patientId,
    required String patientName,
    required String doctorId,
    required Map<String, dynamic> clinicalData,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/cases'),
      headers: headers,
      body: jsonEncode({
        'patient_id': patientId,
        'patient_name': patientName,
        'doctor_id': doctorId,
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'clinical_json': jsonEncode(clinicalData),
      }),
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      return data['id'] as int;
    }
    throw Exception("Case could not be created");
  }

  Future<void> completeCase({
    required int caseId,
    required String imagePath,
    required double riskScore,
    double clinicalScore = 0.0,
    double visualScore = 0.0,
    required String riskCategory,
    required String biopsyRecommendation,
    required String confidence,
    required List<String> riskExplanation,
    required List<String> clinicalSuggestions,
  }) async {
    final res = await http.put(
      Uri.parse('$baseUrl/cases/$caseId/complete'),
      headers: headers,
      body: jsonEncode({
        'image_path': imagePath,
        'risk_score': riskScore,
        'clinical_score': clinicalScore,
        'visual_score': visualScore,
        'risk_category': riskCategory,
        'biopsy_recommendation': biopsyRecommendation,
        'confidence': confidence,
        'risk_explanation_json': jsonEncode(riskExplanation),
        'suggestions_json': jsonEncode(clinicalSuggestions),
      }),
    );
    if (res.statusCode != 200 || jsonDecode(res.body)["success"] != true) {
      throw Exception("Assessment could not be saved");
    }
  }

  Future<Map<String, dynamic>?> getCase(int caseId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/cases/$caseId'),
        headers: headers,
      );
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  Future<List<Map<String, dynamic>>> getCases(
    String doctorId, {
    bool completed = false,
    bool reportFailure = false,
  }) async {
    try {
      final res = await http
          .get(
            Uri.parse('$baseUrl/cases').replace(
              queryParameters: completed ? {'completed': 'true'} : null,
            ),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as List<dynamic>;
        return data.cast<Map<String, dynamic>>();
      }
    } catch (_) {}
    if (reportFailure) {
      throw const FormatException('Unable to load patient records.');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getPatientHistory(String patientId) async {
    try {
      final res = await http.get(
        Uri.parse(
          '$baseUrl/patients/${Uri.encodeComponent(patientId)}/history',
        ),
        headers: headers,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as List<dynamic>;
        return data.cast<Map<String, dynamic>>();
      }
    } catch (_) {}
    return [];
  }

  // ── APP TOUR STATE ────────────────────────────────────────────────────────
  Future<bool> isTourDone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('tour_done') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> markTourDone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('tour_done', true);
    } catch (_) {}
  }

  Future<bool> updateCasePatientDetails({
    required int caseId,
    required String patientId,
    required String patientName,
  }) async {
    try {
      final res = await http
          .put(
            Uri.parse('$baseUrl/cases/$caseId/details'),
            headers: headers,
            body: jsonEncode({
              'patient_id': patientId,
              'patient_name': patientName,
            }),
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {}
    return false;
  }

  static String resolveUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    final base = baseUrl;
    return path.startsWith('/') ? '$base$path' : '$base/$path';
  }
}

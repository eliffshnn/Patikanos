import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_config.dart';
/// Aktivite seçenekleri: (ekrandaki ad, backend'deki kod).
const activityOptions = [
  ('Bisiklet', 'cycling'),
  ('Yürüyüş', 'walking'),
  ('İkisi de', 'both'),
];

/// Backend kodundan ekrandaki ada; bilinmeyen ya da boş kodda 'Bisiklet'.
String activityLabel(String? code) {
  for (final (label, c) in activityOptions) {
    if (c == code) return label;
  }
  return 'Bisiklet';
}


/// Backend'deki kullanıcı (POST /users ve POST /users/login cevabı).
class AppUser {
  const AppUser({required this.id, required this.name, required this.email, required this.token, this.activityCode});

  final int id;
  final String name;
  final String email;

  /// Oturum anahtarı; hesaba ait isteklerde gönderilir.
  final String token;

  /// Kayıtlı tercih: 'cycling', 'walking' veya 'both'; yoksa null.
  final String? activityCode;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as int,
        name: json['name'] as String,
        email: json['email'] as String,
        token: json['token'] as String,
        activityCode: (json['preferences'] as Map<String, dynamic>?)?['activity'] as String?,
      );
}

class UserServiceException implements Exception {
  const UserServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// E-posta zaten kayıtlı (409): yeni hesap yerine giriş yapılmalı.
class EmailTakenException extends UserServiceException {
  const EmailTakenException() : super('Bu e-posta zaten kayıtlı.');
}

/// /users, /users/login, /users/logout ve /users/{id}/preferences uç noktalarıyla konuşur.
class UserService {
  /// Testlerde sahte istemci vermek için değiştirilebilir.
  @visibleForTesting
  static http.Client client = http.Client();

  static String get _base => ApiConfig.baseUrl;
  static const _json = {'Content-Type': 'application/json'};
  static const _timeout = Duration(seconds: 10);

  static Future<AppUser> createUser({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await client
        .post(
          Uri.parse('$_base/users'),
          headers: _json,
          body: jsonEncode({'name': name, 'email': email, 'password': password}),
        )
        .timeout(_timeout);

    if (response.statusCode == 409) throw const EmailTakenException();
    if (response.statusCode == 422) {
      throw const UserServiceException('Bilgileri kontrol et: e-posta adresi geçerli olmalı.');
    }
    if (response.statusCode != 201) {
      throw UserServiceException(
          'Hesap oluşturulamadı (${response.statusCode}).');
    }
    return _user(response);
  }

  static Future<AppUser> login({required String email, required String password}) async {
    final response = await client
        .post(
          Uri.parse('$_base/users/login'),
          headers: _json,
          body: jsonEncode({'email': email, 'password': password}),
        )
        .timeout(_timeout);

    if (response.statusCode == 401) {
      throw const UserServiceException('E-posta veya şifre hatalı.');
    }
    if (response.statusCode != 200) {
      throw UserServiceException('Giriş yapılamadı (${response.statusCode}).');
    }
    return _user(response);
  }

  /// Hesap varsa e-postasına sıfırlama kodu gönderilir. Sunucu hesabın olup olmadığını söylemez.
  static Future<void> requestPasswordReset(String email) async {
    final response = await client
        .post(
          Uri.parse('$_base/users/password-reset'),
          headers: _json,
          body: jsonEncode({'email': email}),
        )
        .timeout(_timeout);
    if (response.statusCode != 202) {
      throw UserServiceException('Kod gönderilemedi (${response.statusCode}).');
    }
  }

  static Future<AppUser> resetPassword({
    required String email,
    required String code,
    required String password,
  }) async {
    final response = await client
        .post(
          Uri.parse('$_base/users/password-reset/confirm'),
          headers: _json,
          body: jsonEncode({'email': email, 'code': code, 'password': password}),
        )
        .timeout(_timeout);
    if (response.statusCode == 400) {
      throw const UserServiceException('Kod hatalı ya da süresi dolmuş.');
    }
    if (response.statusCode != 200) {
      throw UserServiceException('Şifre değiştirilemedi (${response.statusCode}).');
    }
    return _user(response);
  }

  /// Oturumu sunucuda da kapatır. Ulaşılamazsa cihazdan çıkış yine yapılır.
  static Future<void> logout(String token) async {
    try {
      await client.post(Uri.parse('$_base/users/logout'), headers: bearer(token)).timeout(_timeout);
    } catch (e) {
      debugPrint('Oturum sunucuda kapatılamadı: $e');
    }
  }

  static Map<String, String> bearer(String? token) =>
      {if (token != null) 'Authorization': 'Bearer $token'};

  static Future<void> updatePreferences(
    int userId,
    Map<String, dynamic> preferences, {
    required String? token,
  }) async {
    final response = await client
        .put(
          Uri.parse('$_base/users/$userId/preferences'),
          headers: {..._json, ...bearer(token)},
          body: jsonEncode({'preferences': preferences}),
        )
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw UserServiceException(
          'Tercihler kaydedilemedi (${response.statusCode}).');
    }
  }

  static AppUser _user(http.Response response) =>
      AppUser.fromJson(jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
}

/// Onboarding'de girilen bilgiler. [userId] backend'e ulaşılamadan devam edildiyse null.
class SessionData {
  const SessionData({this.userId, this.token, required this.name, required this.email, required this.activity});

  final int? userId;

  /// Girişte sunucudan gelen anahtar; hesap yoksa null.
  final String? token;
  final String name;
  final String email;

  /// 'Bisiklet', 'Yürüyüş' veya 'İkisi de' (Bugün ekranındaki seçimle aynı)
  final String activity;
}

/// Cihazda tutulan oturum bilgisi: onboarding bitti mi, kullanıcı kim.
class Session {
  static const _kOnboarded = 'onboarding_done';
  static const _kUserId = 'user_id';
  static const _kToken = 'token';
  static const _kName = 'name';
  static const _kEmail = 'email';
  static const _kActivity = 'activity';

  /// Ekranlar bunu dinler; giriş/çıkışta kendiliğinden güncellenir.
  static final current = ValueNotifier<SessionData?>(null);

  /// Hesaba ait isteklere eklenen başlık.
  static Map<String, String> get authHeaders => UserService.bearer(current.value?.token);

  /// Uygulama açılırken bir kez çağrılır. Onboarding tamamlandıysa true döner.
  static Future<bool> load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_kOnboarded) ?? false)) return false;
    // Şifreli girişten önce açılmış oturum: bir kez yeniden giriş gerekir
    if (prefs.getInt(_kUserId) != null && prefs.getString(_kToken) == null) return false;
    current.value = SessionData(
      userId: prefs.getInt(_kUserId),
      token: prefs.getString(_kToken),
      name: prefs.getString(_kName) ?? '',
      email: prefs.getString(_kEmail) ?? '',
      activity: prefs.getString(_kActivity) ?? 'Bisiklet',
    );
    return true;
  }

  static Future<void> save(SessionData data) async {
    final prefs = await SharedPreferences.getInstance();
    if (data.userId != null) {
      await prefs.setInt(_kUserId, data.userId!);
    } else {
      await prefs.remove(_kUserId);
    }
    if (data.token != null) {
      await prefs.setString(_kToken, data.token!);
    } else {
      await prefs.remove(_kToken);
    }
    await prefs.setString(_kName, data.name);
    await prefs.setString(_kEmail, data.email);
    await prefs.setString(_kActivity, data.activity);
    await prefs.setBool(_kOnboarded, true);
    current.value = data;
  }

  /// Çıkış: cihazdaki bilgileri siler. Backend'deki kullanıcı kaydı silinmez.
  static Future<void> clear() async {
    final token = current.value?.token;
    if (token != null) UserService.logout(token); // beklemeden
    final prefs = await SharedPreferences.getInstance();
    for (final k in [_kOnboarded, _kUserId, _kToken, _kName, _kEmail, _kActivity]) {
      await prefs.remove(k);
    }
    current.value = null;
  }
}

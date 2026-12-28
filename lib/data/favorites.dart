import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_config.dart';
import 'user_service.dart';

/// Favori rota ID'leri.
///
/// - Kullanıcı kimliği onboarding'deki [Session]'dan gelir (ayrı bir misafir
///   kullanıcı açılmaz, böylece SharedPreferences'taki `user_id` çakışmaz).
/// - Hesap varsa (userId != null) değişiklikler /users/{id}/favorites'e yazılır;
///   sunucuya yazılamazsa ekrandaki değişiklik geri alınır.
/// - Hesap yoksa ("hesap oluşturmadan devam et") favoriler yalnızca cihazda tutulur.
/// - Her durumda son liste cihazda da saklanır; uygulama çevrimdışı açılırsa
///   favoriler boş görünmez.
class Favorites {
  static final ids = ValueNotifier<Set<String>>({});

  /// Testlerde sahte istemci vermek için değiştirilebilir.
  @visibleForTesting
  static http.Client client = http.Client();

  static const _kLocal = 'favorite_ids';
  static const _timeout = Duration(seconds: 10);

  /// Hangi kullanıcının favorilerinin sunucudan yüklendiği.
  static int? _syncedFor;
  static bool _listening = false;

  static int? get _userId => Session.current.value?.userId;

  static bool contains(String id) => ids.value.contains(id);

  /// main() içinde Session.load()'dan sonra bir kez çağrılır.
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    ids.value = (prefs.getStringList(_kLocal) ?? const <String>[]).toSet();
    if (!_listening) {
      Session.current.addListener(_onSessionChanged);
      _listening = true;
    }
    await sync();
  }

  /// Giriş (onboarding bitti) ya da çıkış olduğunda çalışır.
  static void _onSessionChanged() {
    if (Session.current.value == null) {
      // Çıkış: bir sonraki kullanıcı öncekinin favorilerini görmesin
      _syncedFor = null;
      _apply(<String>{});
      return;
    }
    if (_userId != _syncedFor) sync();
  }

  /// Sunucudaki listeyi çeker; sunucudaki liste esas alınır.
  static Future<void> sync() async {
    final userId = _userId;
    if (userId == null) return; // hesap yok: cihazdaki liste geçerli

    try {
      final response = await client
          .get(Uri.parse('${ApiConfig.baseUrl}/users/$userId/favorites'), headers: Session.authHeaders)
          .timeout(_timeout);
      if (_userId != userId) return; // bu arada kullanıcı değişti
      if (response.statusCode == 404) {
        // Kullanıcı sunucuda yok (ör. veritabanı sıfırlandı). Cihazdaki listeyle devam.
        debugPrint('Favoriler: kullanıcı $userId sunucuda bulunamadı');
        return;
      }
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final features = body['features'] as List<dynamic>;
      _syncedFor = userId;
      _apply({
        for (final f in features)
          ((f as Map<String, dynamic>)['properties'] as Map<String, dynamic>)['id']
              as String,
      });
    } catch (e) {
      debugPrint('Favoriler yüklenemedi, cihazdaki liste kullanılıyor: $e');
    }
  }

  /// Favoriye ekler/çıkarır. Kaydedildiyse true, geri alındıysa false döner.
  static Future<bool> toggle(String id) async {
    final wasFav = contains(id);
    _set(id, !wasFav); // ekranda hemen değişsin

    final userId = _userId;
    if (userId == null) return true; // hesap yok: sadece cihazda

    try {
      final base = '${ApiConfig.baseUrl}/users/$userId/favorites';
      final response = wasFav
          ? await client.delete(Uri.parse('$base/$id'), headers: Session.authHeaders).timeout(_timeout)
          : await client
              .post(
                Uri.parse(base),
                headers: {'Content-Type': 'application/json', ...Session.authHeaders},
                body: jsonEncode({'route_id': id}),
              )
              .timeout(_timeout);

      // 409 = zaten favoride, silerken 404 = zaten yok: sonuç aynı, sorun değil
      final ok = response.statusCode == 201 ||
          response.statusCode == 204 ||
          response.statusCode == 409 ||
          (wasFav && response.statusCode == 404);
      if (!ok) throw Exception('HTTP ${response.statusCode}');
      return true;
    } catch (e) {
      _set(id, wasFav); // kaydedilemedi: geri al
      debugPrint('Favori kaydedilemedi: $e');
      return false;
    }
  }

  static void _set(String id, bool favorite) {
    final next = {...ids.value};
    if (favorite) {
      next.add(id);
    } else {
      next.remove(id);
    }
    _apply(next);
  }

  static void _apply(Set<String> next) {
    ids.value = next;
    SharedPreferences.getInstance()
        .then((p) => p.setStringList(_kLocal, next.toList()))
        .catchError((Object e) {
      debugPrint('Favoriler cihaza yazılamadı: $e');
      return false;
    });
  }

  /// Sadece testler için: durumu sıfırlar.
  @visibleForTesting
  static void resetForTest() {
    if (_listening) Session.current.removeListener(_onSessionChanged);
    _listening = false;
    _syncedFor = null;
    ids.value = {};
    client = http.Client();
  }
}

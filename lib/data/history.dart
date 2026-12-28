import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api/api_config.dart';
import 'user_service.dart';

/// Tamamlanan bir rota. Alanlar docs/backend-api.md ile aynı.
class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.routeId,
    required this.routeName,
    required this.region,
    required this.activity,
    required this.distanceKm,
    required this.completedAt,
    this.durationMin,
  });

  final int id;
  final String routeId;
  final String routeName;
  final String region;
  final String activity; // walking | cycling
  final double distanceKm;
  final DateTime completedAt; // telefonun yerel saati
  final int? durationMin;

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        id: j['id'] as int,
        routeId: j['route_id'] as String,
        routeName: j['route_name'] as String,
        region: j['region'] as String,
        activity: j['activity'] as String,
        distanceKm: (j['distance_km'] as num).toDouble(),
        completedAt: DateTime.parse(j['completed_at'] as String).toLocal(),
        durationMin: (j['duration_min'] as num?)?.toInt(),
      );
}

/// Profildeki toplamlar (GET /users/{id}/stats).
class HistoryStats {
  const HistoryStats({this.completed = 0, this.totalKm = 0, this.totalMinutes = 0});

  final int completed;
  final double totalKm;
  final int totalMinutes;

  factory HistoryStats.fromJson(Map<String, dynamic> j) => HistoryStats(
        completed: j['completed'] as int,
        totalKm: (j['total_km'] as num).toDouble(),
        totalMinutes: j['total_minutes'] as int,
      );
}

/// /users/{id}/history ve /users/{id}/stats uç noktalarıyla konuşur.
class HistoryService {
  /// Testlerde sahte istemci vermek için değiştirilebilir.
  @visibleForTesting
  static http.Client client = http.Client();

  static const _timeout = Duration(seconds: 10);

  /// Profil ekranı bunu dinler; rota eklenince/silinince güncellenir.
  static final stats = ValueNotifier<HistoryStats>(const HistoryStats());
  static int? _statsFor;

  static int? get _userId => Session.current.value?.userId;

  /// Hesap oluşturmadan devam edenlerin geçmişi tutulmaz.
  static bool get hasAccount => _userId != null;

  static Uri _uri(String path) {
    final userId = _userId;
    if (userId == null) {
      throw const UserServiceException('Geçmiş için hesap gerekli.');
    }
    return Uri.parse('${ApiConfig.baseUrl}/users/$userId/$path');
  }

  static Future<HistoryEntry> add(String routeId, {int? durationMin}) async {
    final response = await client
        .post(
          _uri('history'),
          headers: {'Content-Type': 'application/json', ...Session.authHeaders},
          body: jsonEncode({'route_id': routeId, 'duration_min': durationMin}),
        )
        .timeout(_timeout);
    if (response.statusCode != 201) {
      throw UserServiceException('Rota kaydedilemedi (${response.statusCode}).');
    }
    final entry = HistoryEntry.fromJson(_decode(response) as Map<String, dynamic>);
    await refreshStats();
    return entry;
  }

  /// En yeni kayıt başta.
  static Future<List<HistoryEntry>> list() async {
    final response = await client.get(_uri('history?limit=100'), headers: Session.authHeaders).timeout(_timeout);
    if (response.statusCode != 200) {
      throw UserServiceException('Geçmiş yüklenemedi (${response.statusCode}).');
    }
    return [
      for (final j in _decode(response) as List<dynamic>)
        HistoryEntry.fromJson(j as Map<String, dynamic>),
    ];
  }

  static Future<void> remove(int entryId) async {
    final response = await client.delete(_uri('history/$entryId'), headers: Session.authHeaders).timeout(_timeout);
    // 404 = zaten silinmiş, sonuç aynı
    if (response.statusCode != 204 && response.statusCode != 404) {
      throw UserServiceException('Kayıt silinemedi (${response.statusCode}).');
    }
    await refreshStats();
  }

  /// Hata olursa ekranda son bilinen sayılar kalır.
  static Future<void> refreshStats() async {
    final userId = _userId;
    if (userId != _statsFor) {
      // Yeni kullanıcı öncekinin sayılarını görmesin
      _statsFor = userId;
      stats.value = const HistoryStats();
    }
    if (userId == null) return;
    try {
      final response = await client.get(_uri('stats'), headers: Session.authHeaders).timeout(_timeout);
      if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
      if (_userId != userId) return; // bu arada kullanıcı değişti
      stats.value = HistoryStats.fromJson(_decode(response) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('İstatistikler yüklenemedi: $e');
    }
  }

  static Object? _decode(http.Response r) => jsonDecode(utf8.decode(r.bodyBytes));

  @visibleForTesting
  static void resetForTest() {
    client = http.Client();
    _statsFor = null;
    stats.value = const HistoryStats();
  }
}

import 'dart:convert';

import '../api/api_config.dart';
import '../weather/weather_service.dart';
import 'swim_model.dart';

class SwimService {
  Future<Map<String, dynamic>> _get(String path, Map<String, String> query) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path').replace(queryParameters: query);
    // Hava servisiyle aynı istemci: testlerde MockClient ile değiştirilir.
    final r = await WeatherService.client.get(uri).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw Exception('Sunucu hatası (${r.statusCode})');
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  Future<List<CoveSummary>> ranked({String day = 'today'}) async {
    final body = await _get('/swim/today', {'day': day});
    return [
      for (final c in body['coves'] as List) CoveSummary.fromJson(Map<String, dynamic>.from(c as Map))
    ];
  }

  /// Haritadaki koy işaretleri için tüm koylar.
  Future<List<CovePlace>> coves() async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/swim/coves');
    final r = await WeatherService.client.get(uri).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw Exception('Sunucu hatası (${r.statusCode})');
    return [
      for (final c in jsonDecode(utf8.decode(r.bodyBytes)) as List)
        CovePlace.fromJson(Map<String, dynamic>.from(c as Map))
    ];
  }

  Future<CoveForecast> cove(String id, {String day = 'today'}) async {
    return CoveForecast.fromJson(await _get('/swim/score', {'cove_id': id, 'day': day}));
  }
}

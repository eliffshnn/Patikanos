import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api/api_config.dart';

/// Forest fire risk and the seasonal forest entry ban for one place (#30).
/// Comes from the backend's GET /fire-risk (B-6); fields match docs/backend-api.md.
class FireRisk {
  final double index; // Fosberg Fire Weather Index, 0-100
  final String level; // low, moderate, high, very_high
  final String peakTime; // riskiest hour of the day, e.g. "14:00"
  final bool banActive;
  final String banPeriod; // e.g. "01.06–31.10"
  final String banSource;
  final List<String> warnings;
  final String note;

  const FireRisk({
    required this.index,
    required this.level,
    required this.peakTime,
    required this.banActive,
    required this.banPeriod,
    required this.banSource,
    required this.warnings,
    required this.note,
  });

  factory FireRisk.fromJson(Map<String, dynamic> j) => FireRisk(
        index: (j['index'] as num).toDouble(),
        level: j['level'] as String,
        peakTime: j['peak_time'] as String? ?? '',
        banActive: j['ban_active'] as bool? ?? false,
        banPeriod: j['ban_period'] as String? ?? '',
        banSource: j['ban_source'] as String? ?? '',
        warnings: ((j['warnings'] as List?) ?? const []).cast<String>(),
        note: j['note'] as String? ?? '',
      );

  String get levelLabel => switch (level) {
        'very_high' => 'Çok yüksek',
        'high' => 'Yüksek',
        'moderate' => 'Orta',
        _ => 'Düşük',
      };
}

class FireRiskService {
  /// Fire risk at a route's start point.
  static Future<FireRisk> forPoint(double lat, double lon) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/fire-risk').replace(
      queryParameters: {'lat': '$lat', 'lon': '$lon'},
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    return FireRisk.fromJson(jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
  }
}

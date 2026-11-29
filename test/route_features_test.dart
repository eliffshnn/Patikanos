import 'package:flutter_test/flutter_test.dart';

import 'package:patikanos/data/fire_risk.dart';
import 'package:patikanos/data/route_model.dart';

Map<String, dynamic> feature(String id, double lon, double lat, {Map<String, dynamic>? geometry}) => {
      'type': 'Feature',
      'properties': {
        'id': id,
        'name': 'Rota $id',
        'region': 'Menteşe',
        'activity': ['walking'],
        'distance_km': 5.0,
        'elevation_gain_m': 100,
        'difficulty': 1,
        'start': [lon, lat],
        'warnings': <String>[],
      },
      'geometry': geometry,
    };

void main() {
  group('Route line (#32)', () {
    test('LineString [lon, lat] becomes LatLng(lat, lon)', () {
      final r = TrailRoute.fromFeature(feature('R07', 28.63, 36.99, geometry: {
        'type': 'LineString',
        'coordinates': [
          [28.63, 36.99],
          [28.64, 37.0],
        ],
      }));
      expect(r.line, hasLength(2));
      expect(r.line.first.latitude, 36.99);
      expect(r.line.first.longitude, 28.63);
    });

    test('route without geometry has an empty line', () {
      expect(TrailRoute.fromFeature(feature('R01', 29.1, 36.5)).line, isEmpty);
    });
  });

  group('Nearest route (#38)', () {
    final routes = [
      TrailRoute.fromFeature(feature('R10', 28.37209, 37.21618)), // Değirmendere
      TrailRoute.fromFeature(feature('R12', 28.37553, 37.1827)), // Kötekli
      TrailRoute.fromFeature(feature('R16', 27.68559, 36.72408)), // Datça
    ];

    test('picks the closest start point', () {
      final n = RouteRepository.nearestLocal(routes, 37.165, 28.37)!; // Kötekli kampüsü
      expect(n.route.id, 'R12');
      expect(n.km, inInclusiveRange(1.5, 2.5));
    });

    test('distance is in kilometres with decimals', () {
      final n = RouteRepository.nearestLocal(routes, 36.73, 27.68)!;
      expect(n.route.id, 'R16');
      expect(n.km, lessThan(1));
      expect(n.km, greaterThan(0));
    });

    test('empty list gives null', () {
      expect(RouteRepository.nearestLocal(const [], 37, 28), isNull);
    });
  });

  group('Fire risk (#30)', () {
    test('reads the /fire-risk response', () {
      final risk = FireRisk.fromJson({
        'date': '2026-07-15',
        'index': 42.3,
        'level': 'high',
        'peak_time': '14:00',
        'ban_active': true,
        'ban_period': '01.06–31.10',
        'ban_source': 'Muğla Valiliği genel emri 2026/1',
        'warnings': ['Yangın riski yüksek', 'Orman giriş yasağı'],
        'note': 'Tahmini risk; resmi uyarı değildir.',
      });
      expect(risk.levelLabel, 'Yüksek');
      expect(risk.banActive, isTrue);
      expect(risk.warnings, hasLength(2));
      expect(risk.peakTime, '14:00');
    });

    test('labels every level', () {
      String label(String level) => FireRisk.fromJson({'index': 0, 'level': level}).levelLabel;
      expect(label('low'), 'Düşük');
      expect(label('moderate'), 'Orta');
      expect(label('very_high'), 'Çok yüksek');
    });
  });
}

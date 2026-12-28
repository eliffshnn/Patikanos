import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patikanos/swim/cove_map_layer.dart';
import 'package:patikanos/swim/cove_screen.dart';
import 'package:patikanos/swim/swim_model.dart';
import 'package:patikanos/swim/swim_notification.dart';
import 'package:patikanos/swim/swim_screen.dart';
import 'package:patikanos/theme/app_theme.dart';
import 'package:patikanos/weather/weather_service.dart';

Map<String, dynamic> cove(String id, String name, int score, double? water) => {
      'cove': {'id': id, 'name': name, 'district': 'Fethiye', 'lat': 36.5, 'lon': 29.1, 'sandy': true},
      'max_score': score,
      'now_score': score,
      'water_temp': water,
      'wave': 0.3,
      'best_window': score >= 7 ? {'start': '11:00', 'end': '13:00'} : null,
      'stale': false,
    };

final rankedJson = jsonEncode({
  'day': 'today',
  'coves': [cove('oludeniz', 'Ölüdeniz', 8, 23.0), cove('kabak', 'Kabak Koyu', 4, null)],
});

final coveJson = jsonEncode({
  'cove': {'id': 'oludeniz', 'name': 'Ölüdeniz', 'district': 'Fethiye', 'lat': 36.5, 'lon': 29.1, 'sandy': true},
  'day': 'today',
  'updated_at': '12:05',
  'stale': false,
  'marine_available': true,
  'water_temp': 18.4,
  'max_score': 4,
  'daylight': {'start': '07:50', 'end': '17:25'},
  'now': {
    'time': '12:00',
    'score': 3,
    'water_temp': 18.2,
    'wave': 0.4,
    'tips': [
      {'type': 'water', 'text': 'Su serin (18°C): kısa yüz, çıkınca hemen kurulan'}
    ],
  },
  'best_window': null,
  'hourly': [
    for (var h = 0; h < 24; h++)
      {
        'time': '${h.toString().padLeft(2, '0')}:00',
        'score': 3,
        'water_temp': 18.2,
        'wave': 0.4,
        'feels_like': 16.0,
        'wind': 10.0,
        'rain_prob': 0,
        'uv': 2.0,
        'is_day': h >= 8 && h < 17,
      }
  ],
});

void fakeServer() {
  WeatherService.client = MockClient((request) async {
    final body = request.url.path.endsWith('/swim/today') ? rankedJson : coveJson;
    return http.Response.bytes(utf8.encode(body), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});
  });
}

Widget app(Widget child) => MaterialApp(theme: AppTheme.light, home: child);

void main() {
  tearDown(() => WeatherService.client = http.Client());

  test('parses a cove forecast', () {
    final f = CoveForecast.fromJson(jsonDecode(coveJson) as Map<String, dynamic>);
    expect(f.name, 'Ölüdeniz');
    expect(f.waterTemp, 18.4);
    expect(f.nowScore, 3);
    expect(f.nowWave, 0.4);
    expect(f.tips.single.type, 'water');
    expect(f.bestStart, isNull);
    expect(f.hourly, hasLength(24));
    expect(f.hourly[3].isDay, isFalse);
    expect(waterLabel(null), 'Su: veri yok');
    expect(waterLabel(18.4), 'Su 18°C');
  });

  testWidgets('swim list is ranked and shows water temperature', (tester) async {
    fakeServer();
    await tester.pumpWidget(app(const SwimScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Ölüdeniz'), findsOneWidget);
    expect(find.text('23°C'), findsOneWidget);
    expect(find.text('–'), findsOneWidget); // Kabak: su verisi yok
    expect(find.textContaining('En iyi 11:00–13:00'), findsOneWidget);
    expect(find.textContaining('Uygun saat yok'), findsOneWidget);
  });

  testWidgets('tapping a cove opens its detail with tips', (tester) async {
    fakeServer();
    await tester.pumpWidget(app(const SwimScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ölüdeniz'));
    await tester.pumpAndSettle();

    expect(find.byType(CoveScreen), findsOneWidget);
    expect(find.text('Zor'), findsOneWidget);
    expect(find.textContaining('Su 18°C'), findsOneWidget);
    expect(find.textContaining('kısa yüz'), findsOneWidget);
    expect(find.text('Bu gün için uygun saat yok'), findsOneWidget);
  });

  testWidgets('entry card opens the swim list', (tester) async {
    fakeServer();
    await tester.pumpWidget(app(const Scaffold(body: Center(child: SwimEntryCard()))));
    await tester.tap(find.text('Bugün yüzülür mü?'));
    await tester.pumpAndSettle();

    expect(find.text('Yüzme koyları'), findsOneWidget);
  });

  test('morning notification names the best cove', () {
    final best = CoveSummary.fromJson(cove('oludeniz', 'Ölüdeniz', 8, 23.0));
    final msg = bestCoveMessage([best])!;
    expect(msg.title, contains('Ölüdeniz'));
    expect(msg.body, contains('8/10'));
    expect(msg.body, contains('su 23°C'));
    expect(msg.body, contains('11:00–13:00'));
  });

  test('morning notification says when no cove is good', () {
    final msg = bestCoveMessage([CoveSummary.fromJson(cove('kabak', 'Kabak Koyu', 3, null))])!;
    expect(msg.title, contains('uygun koy yok'));
    expect(msg.body, contains('Kabak Koyu (3/10)'));
    expect(bestCoveMessage([]), isNull);
  });

  test('parses a cove for the map', () {
    final c = CovePlace.fromJson({'id': 'akyaka', 'name': 'Akyaka', 'district': 'Ula', 'lat': 37.054, 'lon': 28.326});
    expect(c.name, 'Akyaka');
    expect(c.lon, 28.326);
  });

  testWidgets('tapping a cove marker opens the cove', (tester) async {
    fakeServer();
    final c = CovePlace.fromJson({'id': 'oludeniz', 'name': 'Ölüdeniz', 'district': 'Fethiye', 'lat': 36.5, 'lon': 29.1});
    await tester.pumpWidget(app(Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: SizedBox(
            width: 34,
            height: 34,
            child: CoveMarker(
              cove: c,
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => CoveScreen(coveId: c.id))),
            ),
          ),
        ),
      ),
    )));
    await tester.tap(find.byType(CoveMarker));
    await tester.pumpAndSettle();

    expect(find.byType(CoveScreen), findsOneWidget);
    expect(find.text('Ölüdeniz'), findsOneWidget);
  });

  testWidgets('tomorrow list shows the day\'s highest wave', (tester) async {
    final tomorrow = {...cove('kabak', 'Kabak Koyu', 4, 21.0), 'wave': null, 'max_wave': 1.2};
    final body = jsonEncode({'day': 'tomorrow', 'coves': [tomorrow]});
    WeatherService.client = MockClient((request) async => http.Response.bytes(utf8.encode(body), 200,
        headers: {'content-type': 'application/json; charset=utf-8'}));
    await tester.pumpWidget(app(const SwimScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Dalga en çok 1.2 m'), findsOneWidget);
  });
}

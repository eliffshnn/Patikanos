import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patikanos/data/route_model.dart';
import 'package:patikanos/theme/app_theme.dart';
import 'package:patikanos/weather/notification_settings.dart';
import 'package:patikanos/weather/notification_settings_screen.dart';
import 'package:patikanos/weather/route_weather_badge.dart';
import 'package:patikanos/weather/weather_screen.dart';
import 'package:patikanos/weather/weather_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Backend'in /weather/score cevabının sahtesi.
String scoreJson({bool stale = false, int score = 8}) => jsonEncode({
      'activity': 'walk',
      'day': 'today',
      'updated_at': '22:38',
      'stale': stale,
      'daylight': {'start': '07:57', 'end': '17:50'},
      'now': {
        'time': '14:00',
        'score': score,
        'tips': [
          {'type': 'sun', 'text': 'Güneş kremi sür'}
        ],
      },
      'best_window': {'start': '15:00', 'end': '17:00'},
      'warnings': <String>[],
      'hourly': [
        for (var h = 0; h < 24; h++)
          {
            'time': '${h.toString().padLeft(2, '0')}:00',
            'score': score,
            'feels_like': 17.0,
            'wind': 5.0,
            'rain_prob': 0,
            'uv': 2.0,
          }
      ],
    });

void fakeServer(int status, [String body = '{}']) {
  WeatherService.client = MockClient((request) async => http.Response.bytes(
        utf8.encode(body),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ));
}

Widget app(Widget child) => MaterialApp(theme: AppTheme.light, home: child);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => WeatherService.client = http.Client());

  Future<void> bigScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('weather screen shows score, tips, best time and daylight', (tester) async {
    await bigScreen(tester);
    fakeServer(200, scoreJson());
    await tester.pumpWidget(app(const WeatherScreen(activity: 'walk')));
    await tester.pumpAndSettle();

    expect(find.text('8'), findsOneWidget);
    expect(find.text('İyi'), findsOneWidget);
    expect(find.text('Güneş kremi sür'), findsOneWidget);
    expect(find.text('15:00 – 17:00'), findsOneWidget);
    expect(find.textContaining('Gün ışığı 07:57–17:50'), findsOneWidget);
    expect(find.text('Hava servisine şu an ulaşılamıyor'), findsNothing);
  });

  testWidgets('stale data shows a warning', (tester) async {
    await bigScreen(tester);
    fakeServer(200, scoreJson(stale: true));
    await tester.pumpWidget(app(const WeatherScreen(activity: 'walk')));
    await tester.pumpAndSettle();

    expect(find.text('Hava servisine şu an ulaşılamıyor'), findsOneWidget);
  });

  testWidgets('server error shows the error view with retry', (tester) async {
    await bigScreen(tester);
    fakeServer(503);
    await tester.pumpWidget(app(const WeatherScreen(activity: 'bike')));
    await tester.pumpAndSettle();

    expect(find.text('Hava durumu alınamadı'), findsOneWidget);
    expect(find.text('Tekrar dene'), findsOneWidget);
  });

  testWidgets('route card badge shows the score of the route start', (tester) async {
    fakeServer(200, scoreJson(score: 6));
    final route = TrailRoute(
      id: 'test-route',
      name: 'Deneme rotası',
      region: 'Fethiye',
      activity: const ['walking'],
      distanceKm: 5,
      elevationGainM: 100,
      difficulty: 1,
      startLat: 36.55,
      startLon: 29.12,
      warnings: const [],
    );
    await tester.pumpWidget(app(Scaffold(body: Center(child: RouteWeatherBadge(route: route)))));
    await tester.pumpAndSettle();

    expect(find.text('6/10'), findsOneWidget);
  });

  testWidgets('turning notifications off is saved and hides the options', (tester) async {
    await bigScreen(tester);
    await tester.pumpWidget(app(const NotificationSettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Sessiz saatler'), findsOneWidget);

    await tester.tap(find.text('Bildirimler'));
    await tester.pumpAndSettle();

    expect(find.text('Kapalı'), findsOneWidget);
    expect(find.text('Sessiz saatler'), findsNothing);
    expect((await NotificationSettings.load()).enabled, isFalse);
  });

  testWidgets('choosing walking is saved', (tester) async {
    await bigScreen(tester);
    await tester.pumpWidget(app(const NotificationSettingsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Yürüyüş'));
    await tester.pumpAndSettle();

    expect((await NotificationSettings.load()).activity, 'walk');
  });
}

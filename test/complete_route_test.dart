import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patikanos/data/history.dart';
import 'package:patikanos/data/route_model.dart';
import 'package:patikanos/data/user_service.dart';
import 'package:patikanos/theme/app_theme.dart';
import 'package:patikanos/widgets/complete_route_button.dart';

final _route = TrailRoute(
  id: 'R07',
  name: 'Toparlar Şelalesi',
  region: 'Köyceğiz',
  activity: const ['walking'],
  distanceKm: 6.58,
  elevationGainM: 100,
  difficulty: 1,
  estDurationMin: 90,
  startLat: 36.98,
  startLon: 28.65,
  warnings: const [],
);

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

Widget _app() => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: CompleteRouteButton(route: _route))),
    );

void main() {
  setUp(() {
    HistoryService.resetForTest();
    Session.current.value =
        const SessionData(userId: 7, name: 'Tuba', email: 't@x.com', activity: 'Yürüyüş');
  });
  tearDown(() => Session.current.value = null);

  testWidgets('süre seçilip kaydedilir', (tester) async {
    Object? sent;
    HistoryService.client = MockClient((req) async {
      if (req.method == 'GET') {
        return _json({'completed': 1, 'total_km': 6.6, 'total_minutes': 100});
      }
      sent = jsonDecode(req.body);
      return _json({
        'id': 1,
        'route_id': 'R07',
        'route_name': 'Toparlar Şelalesi',
        'region': 'Köyceğiz',
        'activity': 'walking',
        'distance_km': 6.58,
        'completed_at': '2026-12-22T10:13Z',
        'duration_min': 100,
      }, 201);
    });

    await tester.pumpWidget(_app());
    await tester.tap(find.text('Rotayı tamamladım'));
    await tester.pumpAndSettle();
    expect(find.text('1 sa 30 dk'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    expect(find.text('1 sa 40 dk'), findsOneWidget);

    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(sent, {'route_id': 'R07', 'duration_min': 100});
    expect(find.text('Ne kadar sürdü?'), findsNothing);
    expect(find.textContaining('Tebrikler!'), findsOneWidget);
    expect(HistoryService.stats.value.completed, 1);
  });

  testWidgets('sunucu hata verirse pencere açık kalır', (tester) async {
    HistoryService.client = MockClient((req) async => http.Response('', 500));

    await tester.pumpWidget(_app());
    await tester.tap(find.text('Rotayı tamamladım'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(find.text('Rota kaydedilemedi (500).'), findsOneWidget);
    expect(find.text('Kaydet'), findsOneWidget);
  });

  testWidgets('hesap yoksa pencere açılmaz, uyarı çıkar', (tester) async {
    Session.current.value = const SessionData(name: 'Tuba', email: '', activity: 'Yürüyüş');

    await tester.pumpWidget(_app());
    await tester.tap(find.text('Rotayı tamamladım'));
    await tester.pumpAndSettle();

    expect(find.text('Ne kadar sürdü?'), findsNothing);
    expect(find.textContaining('hesap gerekli'), findsOneWidget);
  });
}
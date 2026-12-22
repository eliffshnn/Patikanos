import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patikanos/data/history.dart';
import 'package:patikanos/data/user_service.dart';
import 'package:patikanos/screens/history_screen.dart';
import 'package:patikanos/theme/app_theme.dart';

http.Response _json(Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

const _entry = {
  'id': 5,
  'route_id': 'R07',
  'route_name': 'Toparlar Şelalesi',
  'region': 'Köyceğiz',
  'activity': 'walking',
  'distance_km': 6.58,
  'completed_at': '2026-12-22T10:13Z',
  'duration_min': 95,
};

Widget _app() => MaterialApp(theme: AppTheme.light, home: const HistoryScreen());

void main() {
  setUp(() {
    HistoryService.resetForTest();
    Session.current.value =
        const SessionData(userId: 7, name: 'Tuba', email: 't@x.com', activity: 'Yürüyüş');
  });
  tearDown(() => Session.current.value = null);

  test('tarih Türkçe yazılır', () {
    expect(formatHistoryDate(DateTime(2026, 12, 22, 13, 5)), '22 Aralık 2026, 13:05');
  });

  testWidgets('kayıt listelenir ve silinir', (tester) async {
    final deleted = <String>[];
    HistoryService.client = MockClient((req) async {
      if (req.method == 'DELETE') {
        deleted.add(req.url.path);
        return http.Response('', 204);
      }
      if (req.url.path.endsWith('/stats')) {
        return _json({'completed': 0, 'total_km': 0, 'total_minutes': 0});
      }
      return _json([_entry]);
    });

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Toparlar Şelalesi'), findsOneWidget);
    expect(find.text('Köyceğiz · 6.6 km · 1 sa 35 dk'), findsOneWidget);

    await tester.tap(find.byTooltip('Kaydı sil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();

    expect(deleted, ['/users/7/history/5']);
    expect(find.text('Henüz tamamladığın rota yok'), findsOneWidget);
  });

  testWidgets('hata olursa tekrar denenebilir', (tester) async {
    var down = true;
    HistoryService.client =
        MockClient((req) async => down ? http.Response('', 500) : _json([_entry]));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Geçmiş açılamadı'), findsOneWidget);

    down = false;
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.text('Toparlar Şelalesi'), findsOneWidget);
  });
}
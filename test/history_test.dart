import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patikanos/data/history.dart';
import 'package:patikanos/data/user_service.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

const _entry = {
  'id': 1,
  'route_id': 'R07',
  'route_name': 'Toparlar Şelalesi',
  'region': 'Köyceğiz',
  'activity': 'walking',
  'distance_km': 6.58,
  'completed_at': '2026-11-28T07:30Z',
  'duration_min': 95,
  'weather_score': null,
};
const _stats = {
  'completed': 1,
  'distinct_routes': 1,
  'total_km': 6.6,
  'total_minutes': 95,
  'walking': 1,
  'cycling': 0,
};
const _user = SessionData(userId: 7, token: 'anahtar', name: 'Tuba', email: 't@x.com', activity: 'Yürüyüş');
const _guest = SessionData(name: 'Tuba', email: '', activity: 'Yürüyüş');

void main() {
  setUp(() {
    HistoryService.resetForTest();
    Session.current.value = _user;
  });

  test('rota eklenince kayıt döner ve istatistik güncellenir', () async {
    HistoryService.client = MockClient((req) async {
      expect(req.headers['Authorization'], 'Bearer anahtar');
      if (req.method == 'POST') {
        expect(req.url.path, '/users/7/history');
        expect(jsonDecode(req.body), {'route_id': 'R07', 'duration_min': 95});
        return _json(_entry, 201);
      }
      expect(req.url.path, '/users/7/stats');
      return _json(_stats);
    });

    final entry = await HistoryService.add('R07', durationMin: 95);

    expect(entry.routeName, 'Toparlar Şelalesi');
    expect(entry.completedAt.toUtc(), DateTime.utc(2026, 11, 28, 7, 30));
    expect(HistoryService.stats.value.completed, 1);
    expect(HistoryService.stats.value.totalKm, 6.6);
  });

  test('geçmiş listesi okunur', () async {
    HistoryService.client = MockClient((req) async {
      expect(req.headers['Authorization'], 'Bearer anahtar');
      expect(req.url.queryParameters['limit'], '100');
      return _json([_entry]);
    });

    expect((await HistoryService.list()).single.durationMin, 95);
  });

  test('sunucu hata verirse kayıt başarısız olur', () async {
    HistoryService.client = MockClient((req) async => http.Response('', 500));

    await expectLater(HistoryService.add('R07'), throwsA(isA<UserServiceException>()));
    expect(HistoryService.stats.value.completed, 0);
  });

  test('hesap yoksa sunucuya istek atılmaz', () async {
    Session.current.value = _guest;
    HistoryService.client = MockClient((req) async => fail('istek atılmamalıydı'));

    expect(HistoryService.hasAccount, isFalse);
    await expectLater(HistoryService.add('R07'), throwsA(isA<UserServiceException>()));
    await HistoryService.refreshStats();
  });

  test('kullanıcı değişince eski sayılar silinir', () async {
    HistoryService.client = MockClient((req) async => _json(_stats));
    await HistoryService.refreshStats();
    expect(HistoryService.stats.value.completed, 1);

    Session.current.value = null; // çıkış
    await HistoryService.refreshStats();
    expect(HistoryService.stats.value.completed, 0);
  });
}
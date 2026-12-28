import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patikanos/data/favorites.dart';
import 'package:patikanos/data/user_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _features(List<String> ids) => http.Response(
      jsonEncode({
        'type': 'FeatureCollection',
        'features': [
          for (final id in ids)
            {
              'type': 'Feature',
              'properties': {'id': id},
            },
        ],
      }),
      200,
    );

const _user = SessionData(userId: 7, token: 'anahtar', name: 'Tuba', email: 't@x.com', activity: 'Bisiklet');
const _offlineUser = SessionData(name: 'Tuba', email: 't@x.com', activity: 'Bisiklet');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Favorites.resetForTest();
    Session.current.value = null;
  });

  test('hesap varsa açılışta favoriler sunucudan gelir', () async {
    Session.current.value = _user;
    Favorites.client = MockClient((req) async {
      expect(req.url.path, '/users/7/favorites');
      return _features(['R01', 'R07']);
    });

    await Favorites.init();

    expect(Favorites.ids.value, {'R01', 'R07'});
  });

  test('ekleme POST atar, sunucu hata verirse geri alınır', () async {
    Session.current.value = _user;
    final calls = <String>[];
    var fail = false;
    Favorites.client = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      expect(req.headers['Authorization'], 'Bearer anahtar');
      if (req.method == 'GET') return _features([]);
      return http.Response('', fail ? 500 : 201);
    });
    await Favorites.init();

    expect(await Favorites.toggle('R03'), isTrue);
    expect(Favorites.contains('R03'), isTrue);
    expect(calls.last, 'POST /users/7/favorites');

    fail = true;
    expect(await Favorites.toggle('R05'), isFalse);
    expect(Favorites.contains('R05'), isFalse); // geri alındı
  });

  test('zaten favorideyse (409) başarı sayılır', () async {
    Session.current.value = _user;
    Favorites.client = MockClient((req) async =>
        req.method == 'GET' ? _features([]) : http.Response('', 409));
    await Favorites.init();

    expect(await Favorites.toggle('R02'), isTrue);
    expect(Favorites.contains('R02'), isTrue);
  });

  test('hesap yoksa sunucuya hiç istek atılmaz, favori cihazda kalır', () async {
    Session.current.value = _offlineUser;
    Favorites.client = MockClient((req) async => fail('istek atılmamalıydı'));
    await Favorites.init();

    expect(await Favorites.toggle('R04'), isTrue);
    final prefs = await SharedPreferences.getInstance();
    await Future<void>.delayed(Duration.zero); // cihaza yazma bitsin
    expect(prefs.getStringList('favorite_ids'), ['R04']);
  });

  test('onboarding bitince (Session değişince) favoriler yüklenir', () async {
    Favorites.client = MockClient((req) async => _features(['R09']));
    await Favorites.init(); // henüz kullanıcı yok
    expect(Favorites.ids.value, isEmpty);

    Session.current.value = _user; // onboarding Session.save çağırdı
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(Favorites.ids.value, {'R09'});
  });

  test('çıkışta favoriler temizlenir', () async {
    Session.current.value = _user;
    Favorites.client = MockClient((req) async => _features(['R01']));
    await Favorites.init();
    expect(Favorites.ids.value, {'R01'});

    Session.current.value = null; // Session.clear()

    expect(Favorites.ids.value, isEmpty);
  });

  test('sunucuya ulaşılamazsa cihazdaki liste korunur', () async {
    SharedPreferences.setMockInitialValues({
      'favorite_ids': ['R06'],
    });
    Session.current.value = _user;
    Favorites.client = MockClient((req) async => throw http.ClientException('bağlantı yok'));

    await Favorites.init();

    expect(Favorites.ids.value, {'R06'});
  });
}

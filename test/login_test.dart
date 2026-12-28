import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:patikanos/data/route_model.dart';
import 'package:patikanos/data/user_service.dart';
import 'package:patikanos/main.dart';
import 'package:patikanos/screens/forgot_password_screen.dart';
import 'package:patikanos/widgets/nature.dart';

const _user = {
  'id': 7,
  'name': 'Tuba',
  'email': 'tuba@example.com',
  'token': 'anahtar',
  'preferences': {'activity': 'walking'},
};

http.Response _json(Object body, int status) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  setUp(() {
    rootBundle.clear();
    RouteRepository.clearCache();
    SharedPreferences.setMockInitialValues({});
    Session.current.value = null;
    RouteMapPreview.enabled = false; // testte ağ yok
  });
  tearDown(() => UserService.client = http.Client());

  void bigPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> openSetup(WidgetTester tester) async {
    bigPhone(tester);
    await tester.pumpWidget(const MyApp(onboarded: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atla'));
    await tester.pumpAndSettle();
  }

  testWidgets('Logging in restores the name and activity of the account', (tester) async {
    UserService.client = MockClient((request) async {
      expect(request.url.path, '/users/login');
      expect(jsonDecode(request.body), {'email': 'tuba@example.com', 'password': 'patika-1234'});
      return _json(_user, 200);
    });
    await openSetup(tester);

    await tester.tap(find.text('Zaten hesabın var mı? Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('ADIN'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'tuba@example.com');
    await tester.enterText(find.byType(TextField).last, 'patika-1234');
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();

    expect(find.text('MERHABA, TUBA 👋'), findsOneWidget);
    expect(Session.current.value!.userId, 7);
    expect(Session.current.value!.token, 'anahtar');
    expect(Session.current.value!.activity, 'Yürüyüş');
  });

  testWidgets('Wrong e-mail or password shows an error and stays on the form', (tester) async {
    UserService.client = MockClient((_) async => _json({'detail': 'Wrong e-mail or password'}, 401));
    await openSetup(tester);
    await tester.tap(find.text('Zaten hesabın var mı? Giriş yap'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'yok@example.com');
    await tester.enterText(find.byType(TextField).last, 'patika-1234');
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();

    expect(find.text('E-posta veya şifre hatalı.'), findsOneWidget);
    expect(Session.current.value, isNull);
  });

  testWidgets('Signing up with a taken e-mail offers login and keeps the e-mail', (tester) async {
    UserService.client = MockClient((_) async => _json({'detail': 'Email already registered'}, 409));
    await openSetup(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Tuba');
    await tester.enterText(find.byType(TextField).at(1), 'tuba@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'patika-1234');
    await tester.tap(find.text('Keşfetmeye başla'));
    await tester.pumpAndSettle();

    expect(find.text('Bu e-posta zaten kayıtlı. Giriş yapabilirsin.'), findsOneWidget);
    expect(find.text('Giriş yap'), findsOneWidget);
    expect(find.text('tuba@example.com'), findsOneWidget);
  });

  testWidgets('A short password is not sent', (tester) async {
    UserService.client = MockClient((_) async => fail('istek atılmamalıydı'));
    await openSetup(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Tuba');
    await tester.enterText(find.byType(TextField).at(1), 'tuba@example.com');
    await tester.enterText(find.byType(TextField).at(2), '1234567');
    await tester.tap(find.text('Keşfetmeye başla'));
    await tester.pumpAndSettle();
    expect(find.text('Şifre en az 8 karakter olmalı.'), findsOneWidget);
  });

  testWidgets('The password is hidden until the eye icon is tapped', (tester) async {
    await openSetup(tester);
    bool hidden() => tester.widget<TextField>(find.byType(TextField).last).obscureText;
    expect(hidden(), isTrue);
    await tester.tap(find.byTooltip('Şifreyi göster'));
    await tester.pump();
    expect(hidden(), isFalse);
  });

  testWidgets('A forgotten password is changed with the code from the e-mail', (tester) async {
    final calls = <String, Object?>{};
    UserService.client = MockClient((request) async {
      calls[request.url.path] = jsonDecode(request.body);
      return request.url.path.endsWith('/confirm') ? _json(_user, 200) : _json({}, 202);
    });
    await openSetup(tester);
    await tester.tap(find.text('Zaten hesabın var mı? Giriş yap'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'tuba@example.com');
    await tester.tap(find.text('Şifremi unuttum'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kod gönder')); // e-posta giriş formundan gelir
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reset-code')), '123456');
    await tester.enterText(find.byKey(const Key('reset-password')), 'yeni-sifre-1');
    await tester.tap(find.text('Şifreyi değiştir'));
    await tester.pumpAndSettle();

    expect(calls, {
      '/users/password-reset': {'email': 'tuba@example.com'},
      '/users/password-reset/confirm': {
        'email': 'tuba@example.com', 'code': '123456', 'password': 'yeni-sifre-1',
      },
    });
    expect(Session.current.value!.token, 'anahtar');
    expect(find.text('MERHABA, TUBA 👋'), findsOneWidget);
  });

  testWidgets('A wrong reset code shows an error', (tester) async {
    UserService.client = MockClient((request) async =>
        request.url.path.endsWith('/confirm') ? _json({}, 400) : _json({}, 202));
    bigPhone(tester);
    await tester.pumpWidget(const MaterialApp(home: ForgotPasswordScreen(email: 'tuba@example.com')));
    await tester.tap(find.text('Kod gönder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reset-code')), '000000');
    await tester.enterText(find.byKey(const Key('reset-password')), 'yeni-sifre-1');
    await tester.tap(find.text('Şifreyi değiştir'));
    await tester.pumpAndSettle();
    expect(find.text('Kod hatalı ya da süresi dolmuş.'), findsOneWidget);
  });

  test('A session saved before passwords has to sign in again', () async {
    SharedPreferences.setMockInitialValues({'onboarding_done': true, 'user_id': 7, 'name': 'Tuba'});
    expect(await Session.load(), isFalse);
  });

  test('Signing out also ends the session on the server', () async {
    http.Request? sent;
    UserService.client = MockClient((request) async {
      sent = request;
      return http.Response('', 204);
    });
    await Session.save(const SessionData(
        userId: 7, token: 'anahtar', name: 'Tuba', email: 'tuba@example.com', activity: 'Bisiklet'));
    await Session.clear();
    expect(sent!.url.path, '/users/logout');
    expect(sent!.headers['Authorization'], 'Bearer anahtar');
    expect(await Session.load(), isFalse);
  });

  group('Activity preference on the profile', () {
    Future<void> pickWalking(WidgetTester tester) async {
      bigPhone(tester);
      Session.current.value = const SessionData(
          userId: 7, token: 'anahtar', name: 'Tuba', email: 'tuba@example.com', activity: 'Bisiklet');
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aktivite tercihi'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Yürüyüş').last);
      await tester.pumpAndSettle();
    }

    testWidgets('is saved to the account', (tester) async {
      Object? sent;
      UserService.client = MockClient((request) async {
        expect(request.url.path, '/users/7/preferences');
        expect(request.headers['Authorization'], 'Bearer anahtar');
        sent = jsonDecode(request.body);
        return _json({'activity': 'walking'}, 200);
      });
      await pickWalking(tester);
      expect(sent, {'preferences': {'activity': 'walking'}});
      expect(Session.current.value!.activity, 'Yürüyüş');
    });

    testWidgets('does not change when the server refuses it', (tester) async {
      UserService.client = MockClient((_) async => _json({}, 500));
      await pickWalking(tester);
      expect(find.textContaining('Tercih kaydedilemedi'), findsOneWidget);
      expect(Session.current.value!.activity, 'Bisiklet');
    });
  });
}

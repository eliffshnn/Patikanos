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
import 'package:patikanos/widgets/nature.dart';

const _user = {
  'id': 7,
  'name': 'Tuba',
  'email': 'tuba@example.com',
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
      return _json(_user, 200);
    });
    await openSetup(tester);

    await tester.tap(find.text('Zaten hesabın var mı? Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('ADIN'), findsNothing);

    await tester.enterText(find.byType(TextField), 'tuba@example.com');
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();

    expect(find.text('MERHABA, TUBA 👋'), findsOneWidget);
    expect(Session.current.value!.userId, 7);
    expect(Session.current.value!.activity, 'Yürüyüş');
  });

  testWidgets('Unknown e-mail shows an error and stays on the form', (tester) async {
    UserService.client = MockClient((_) async => _json({'detail': 'User not found'}, 404));
    await openSetup(tester);
    await tester.tap(find.text('Zaten hesabın var mı? Giriş yap'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'yok@example.com');
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();

    expect(find.text('Bu e-postayla kayıtlı hesap yok.'), findsOneWidget);
    expect(Session.current.value, isNull);
  });

  testWidgets('Signing up with a taken e-mail offers login and keeps the e-mail', (tester) async {
    UserService.client = MockClient((_) async => _json({'detail': 'Email already registered'}, 409));
    await openSetup(tester);
    await tester.enterText(find.byType(TextField).first, 'Tuba');
    await tester.enterText(find.byType(TextField).last, 'tuba@example.com');
    await tester.tap(find.text('Keşfetmeye başla'));
    await tester.pumpAndSettle();

    expect(find.text('Bu e-posta zaten kayıtlı. Giriş yapabilirsin.'), findsOneWidget);
    expect(find.text('Giriş yap'), findsOneWidget);
    expect(find.text('tuba@example.com'), findsOneWidget);
  });

  group('Activity preference on the profile', () {
    Future<void> pickWalking(WidgetTester tester) async {
      bigPhone(tester);
      Session.current.value = const SessionData(
          userId: 7, name: 'Tuba', email: 'tuba@example.com', activity: 'Bisiklet');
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
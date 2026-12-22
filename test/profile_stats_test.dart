import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patikanos/data/history.dart';
import 'package:patikanos/data/user_service.dart';
import 'package:patikanos/screens/profile_screen.dart';
import 'package:patikanos/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('profil tamamlanan rota ve mesafeyi gösterir', (tester) async {
    SharedPreferences.setMockInitialValues({});
    HistoryService.resetForTest();
    Session.current.value =
        const SessionData(userId: 7, name: 'Tuba', email: 't@x.com', activity: 'Yürüyüş');
    addTearDown(() => Session.current.value = null);
    HistoryService.client = MockClient((req) async {
      expect(req.url.path, '/users/7/stats');
      return http.Response(
        jsonEncode({'completed': 2, 'total_km': 13.2, 'total_minutes': 95}),
        200,
      );
    });

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: ProfileScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
    expect(find.text('13.2 km'), findsOneWidget);
  });
}
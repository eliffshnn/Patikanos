import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:patikanos/data/route_photos.dart';

/// Her rotanın bir fotoğraf kaydı var ve hepsi serbest lisanslı (Wikimedia Commons).
void main() {
  final photos = (jsonDecode(File('assets/routes/photos.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>()
      .map(RoutePhoto.fromJson)
      .toList();
  final routeIds = ((jsonDecode(File('docs/routes.geojson').readAsStringSync()) as Map)['features'] as List)
      .map((f) => f['properties']['id'] as String)
      .toSet();

  test('every route has exactly one photo entry', () {
    expect(photos.map((p) => p.id).toSet(), routeIds);
    expect(photos.length, routeIds.length);
  });

  test('photos are free to use and credited', () {
    for (final p in photos) {
      expect(p.license, matches(RegExp(r'^CC BY(-SA)? \d\.\d$')), reason: p.id);
      expect(p.author, isNotEmpty, reason: p.id);
      expect(p.source, startsWith('https://commons.wikimedia.org/wiki/File:'), reason: p.id);
      expect(p.asset, 'assets/routes/${p.id}.jpg');
      expect(p.credit, contains(p.author));
    }
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:patikanos/data/route_photos.dart';

/// Fotoğraf kayıtları gerçek rotalara ait ve hepsi serbest lisanslı (Wikimedia Commons).
void main() {
  final photos = (jsonDecode(File('assets/routes/photos.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>()
      .map(RoutePhoto.fromJson)
      .toList();
  final routeIds = ((jsonDecode(File('docs/routes.geojson').readAsStringSync()) as Map)['features'] as List)
      .map((f) => f['properties']['id'] as String)
      .toSet();

  // Commons'ta uygun fotoğrafı olmayan rota (ör. R10) listede yoktur, detayında fotoğraf kartı görünmez.
  test('photo entries belong to existing routes, one per route', () {
    final ids = photos.map((p) => p.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(routeIds.containsAll(ids), isTrue);
    expect(ids.length, greaterThanOrEqualTo(routeIds.length - 2));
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

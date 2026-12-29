import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Rotanın fotoğrafı ve fotoğrafı çekenin bilgisi (Wikimedia Commons, serbest lisans).
/// Liste: assets/routes/photos.json, dosyalar: assets/routes/R01.jpg ... R24.jpg
/// (indirmek için: tool/download_route_photos.ps1).
class RoutePhoto {
  const RoutePhoto({
    required this.id,
    required this.asset,
    required this.caption,
    required this.author,
    required this.license,
    required this.source,
  });

  final String id;
  final String asset;
  final String caption;
  final String author;
  final String license;
  final String source;

  /// Fotoğrafın altındaki atıf satırı, ör. "Kabak Koyu · Rumpeltux · CC BY-SA 3.0 · Wikimedia Commons"
  String get credit => '$caption · $author · $license · Wikimedia Commons';

  factory RoutePhoto.fromJson(Map<String, dynamic> j) => RoutePhoto(
        id: j['id'] as String,
        asset: j['file'] as String,
        caption: j['caption'] as String,
        author: j['author'] as String,
        license: j['license'] as String,
        source: j['source'] as String,
      );
}

class RoutePhotos {
  static const listAsset = 'assets/routes/photos.json';
  static Future<Map<String, RoutePhoto>>? _all;

  /// photos.json'daki bütün kayıtlar (rota id → fotoğraf). Dosya yoksa boş.
  static Future<Map<String, RoutePhoto>> all() => _all ??= _load();

  static Future<Map<String, RoutePhoto>> _load() async {
    try {
      final list = jsonDecode(await rootBundle.loadString(listAsset)) as List;
      return {
        for (final j in list.cast<Map<String, dynamic>>()) j['id'] as String: RoutePhoto.fromJson(j),
      };
    } catch (_) {
      return {};
    }
  }

  /// Rotanın fotoğrafı ve resmin baytları; listede yoksa ya da .jpg henüz indirilmediyse null.
  static Future<(RoutePhoto, Uint8List)?> forRoute(String routeId) async {
    final photo = (await all())[routeId];
    if (photo == null) return null;
    try {
      final data = await rootBundle.load(photo.asset);
      return (photo, data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  /// Uygulamanın "Lisanslar" sayfası için atıf metni.
  static Future<String> licenseText() async {
    final photos = (await all()).values;
    return [
      'Rota fotoğrafları Wikimedia Commons\'tan, her biri kendi lisansıyla kullanılmıştır:',
      '',
      for (final p in photos) '${p.id}: ${p.caption} — ${p.author}, ${p.license}\n${p.source}',
    ].join('\n');
  }

  /// Testler için önbelleği temizler.
  static void reset() => _all = null;
}

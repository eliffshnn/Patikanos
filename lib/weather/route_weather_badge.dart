import 'package:flutter/material.dart';

import '../data/route_model.dart';
import '../theme/app_theme.dart';
import 'weather_model.dart';
import 'weather_service.dart';

/// Aynı nokta için 30 dakika boyunca tekrar istek atılmaz (liste kaydırınca da).
class _Entry {
  final DateTime at;
  final Future<int?> score;
  _Entry(this.at, this.score);
}

final _cache = <String, _Entry>{};
const _ttl = Duration(minutes: 30);

Future<int?> nowScoreFor(double lat, double lon, String activity) {
  final key = '${lat.toStringAsFixed(2)},${lon.toStringAsFixed(2)},$activity';
  final hit = _cache[key];
  if (hit != null && DateTime.now().difference(hit.at) < _ttl) return hit.score;
  final future = WeatherService()
      .getScore(lat: lat, lon: lon, activity: activity)
      .then<int?>((s) => s.nowScore)
      .catchError((Object _) {
    _cache.remove(key); // hata kalıcı olmasın, sonra tekrar denensin
    return null;
  });
  _cache[key] = _Entry(DateTime.now(), future);
  return future;
}

/// Rota kartında, rotanın başlangıç noktasındaki şu anki hava skoru (ör. 8/10).
class RouteWeatherBadge extends StatelessWidget {
  const RouteWeatherBadge({super.key, required this.route});

  final TrailRoute route;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int?>(
      future: nowScoreFor(route.startLat, route.startLon, route.weatherActivity),
      builder: (context, snapshot) {
        final score = snapshot.data;
        if (score == null) return const SizedBox.shrink(); // yükleniyor ya da veri yok
        final color = scoreColor(score);
        return Tooltip(
          message: 'Şu anki hava uygunluğu: ${scoreLabel(score)}',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wb_sunny_rounded, size: 14, color: color),
              const SizedBox(width: 3),
              Text('$score/10',
                  style: AppText.caption.copyWith(fontWeight: FontWeight.w700, color: color)),
            ],
          ),
        );
      },
    );
  }
}

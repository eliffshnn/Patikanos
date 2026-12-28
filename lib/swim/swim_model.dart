import '../weather/weather_model.dart';

double? _d(Object? v) => (v as num?)?.toDouble();

/// Haritadaki bir koy: adı ve konumu.
class CovePlace {
  final String id;
  final String name;
  final String district;
  final double lat;
  final double lon;

  CovePlace.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        district = j['district'] as String,
        lat = (j['lat'] as num).toDouble(),
        lon = (j['lon'] as num).toDouble();
}

/// Liste ekranındaki bir koy: günün en iyi skoru, su sıcaklığı, en iyi zaman.
class CoveSummary {
  final String id;
  final String name;
  final String district;
  final int maxScore;
  final int? nowScore;
  final double? waterTemp;
  final double? wave;
  final double? maxWave; // gün içindeki en yüksek dalga (yarın için)
  final String? bestStart;
  final String? bestEnd;

  CoveSummary.fromJson(Map<String, dynamic> j)
      : id = (j['cove'] as Map)['id'] as String,
        name = (j['cove'] as Map)['name'] as String,
        district = (j['cove'] as Map)['district'] as String,
        maxScore = (j['max_score'] as num).toInt(),
        nowScore = (j['now_score'] as num?)?.toInt(),
        waterTemp = _d(j['water_temp']),
        wave = _d(j['wave']),
        maxWave = _d(j['max_wave']),
        bestStart = (j['best_window'] as Map?)?['start'] as String?,
        bestEnd = (j['best_window'] as Map?)?['end'] as String?;
}

class SwimHour {
  final String time;
  final int score;
  final double? waterTemp;
  final double? wave;
  final double feelsLike;
  final bool isDay;

  SwimHour.fromJson(Map<String, dynamic> j)
      : time = j['time'] as String,
        score = (j['score'] as num).toInt(),
        waterTemp = _d(j['water_temp']),
        wave = _d(j['wave']),
        feelsLike = (j['feels_like'] as num).toDouble(),
        isDay = j['is_day'] as bool? ?? true;
}

/// Tek koyun ayrıntılı tahmini (/swim/score).
class CoveForecast {
  final String id;
  final String name;
  final String district;
  final String? updatedAt;
  final bool stale;
  final bool marineAvailable;
  final double? waterTemp;
  final int maxScore;
  final String? daylightStart;
  final String? daylightEnd;
  final String? nowTime;
  final int? nowScore;
  final double? nowWave;
  final List<Tip> tips;
  final String? bestStart;
  final String? bestEnd;
  final List<SwimHour> hourly;

  CoveForecast.fromJson(Map<String, dynamic> j)
      : id = (j['cove'] as Map)['id'] as String,
        name = (j['cove'] as Map)['name'] as String,
        district = (j['cove'] as Map)['district'] as String,
        updatedAt = j['updated_at'] as String?,
        stale = j['stale'] as bool? ?? false,
        marineAvailable = j['marine_available'] as bool? ?? false,
        waterTemp = _d(j['water_temp']),
        maxScore = (j['max_score'] as num).toInt(),
        daylightStart = (j['daylight'] as Map?)?['start'] as String?,
        daylightEnd = (j['daylight'] as Map?)?['end'] as String?,
        nowTime = (j['now'] as Map?)?['time'] as String?,
        nowScore = ((j['now'] as Map?)?['score'] as num?)?.toInt(),
        nowWave = _d((j['now'] as Map?)?['wave']),
        tips = [
          for (final t in ((j['now'] as Map?)?['tips'] as List? ?? const []))
            Tip.fromJson(Map<String, dynamic>.from(t as Map))
        ],
        bestStart = (j['best_window'] as Map?)?['start'] as String?,
        bestEnd = (j['best_window'] as Map?)?['end'] as String?,
        hourly = [
          for (final h in (j['hourly'] as List)) SwimHour.fromJson(Map<String, dynamic>.from(h as Map))
        ];
}

String waterLabel(double? t) => t == null ? 'Su: veri yok' : 'Su ${t.toStringAsFixed(0)}°C';

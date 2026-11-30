import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:patikanos/weather/weather_model.dart';

const fullJson = '''
{"activity": "walk", "day": "today", "updated_at": "22:38", "stale": false,
 "daylight": {"start": "07:57", "end": "17:50"},
 "now": {"time": "14:00", "score": 8, "tips": [{"type": "sun", "text": "Güneş kremi sür"}]},
 "best_window": {"start": "15:00", "end": "17:00"},
 "warnings": ["UV 4, güneş kremi ve şapka önerilir"],
 "hourly": [{"time": "14:00", "score": 8, "feels_like": 17.5, "wind": 6.0, "rain_prob": 0, "uv": 4.0, "is_day": true}]}
''';

const minimalJson = '''
{"activity": "bike", "day": "tomorrow", "now": null, "best_window": null, "warnings": [],
 "hourly": [{"time": "00:00", "score": 3, "feels_like": 4, "wind": 10, "rain_prob": 20, "uv": 0}]}
''';

void main() {
  test('parses the /weather/score answer', () {
    final s = WeatherScore.fromJson(jsonDecode(fullJson) as Map<String, dynamic>);
    expect(s.activity, 'walk');
    expect(s.nowScore, 8);
    expect(s.nowTime, '14:00');
    expect(s.nowTips.single.text, 'Güneş kremi sür');
    expect(s.updatedAt, '22:38');
    expect(s.stale, isFalse);
    expect(s.daylightStart, '07:57');
    expect(s.daylightEnd, '17:50');
    expect(s.bestStart, '15:00');
    expect(s.bestEnd, '17:00');
    expect(s.warnings, hasLength(1));
    expect(s.hourly.single.feelsLike, 17.5);
  });

  test('optional fields may be missing (tomorrow, no good window)', () {
    final s = WeatherScore.fromJson(jsonDecode(minimalJson) as Map<String, dynamic>);
    expect(s.nowScore, isNull);
    expect(s.nowTips, isEmpty);
    expect(s.bestStart, isNull);
    expect(s.updatedAt, isNull);
    expect(s.stale, isFalse);
    expect(s.daylightStart, isNull);
    expect(s.hourly.single.feelsLike, 4.0);
  });

  test('score labels match the five bands', () {
    expect(scoreLabel(10), 'Harika');
    expect(scoreLabel(9), 'Harika');
    expect(scoreLabel(7), 'İyi');
    expect(scoreLabel(5), 'İdare eder, hazırlıklı çık');
    expect(scoreLabel(3), 'Zor');
    expect(scoreLabel(0), 'Önerilmez');
  });
}

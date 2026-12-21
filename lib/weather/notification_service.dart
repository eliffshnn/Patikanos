import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../swim/swim_notification.dart';
import '../swim/swim_service.dart';
import 'notification_settings.dart';
import 'weather_model.dart';
import 'weather_service.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _details = NotificationDetails(
    iOS: DarwinNotificationDetails(),
    android: AndroidNotificationDetails('weather', 'Hava önerileri'),
  );

  static Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    await _plugin.initialize(
      settings: const InitializationSettings(
        iOS: DarwinInitializationSettings(),
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _ready = true;
  }

  static Future<void> _schedule(int id, tz.TZDateTime at, String title, String body) {
    return _plugin.zonedSchedule(
      id: id,
      scheduledDate: at,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
    );
  }

  /// Ayarlara göre (#53) bugünün kalan gündüz saatleri için saat başı bildirim
  /// ve 21:00'de yarın önerisi kurar. Aktivite ekrandan değil ayarlardan gelir.
  static Future<void> scheduleAll([String? screenActivity]) async {
    final settings = await NotificationSettings.load();
    await init();
    await _plugin.cancelAll();
    if (!settings.enabled) return;

    final activity = settings.activity;
    final service = WeatherService();
    final now = tz.TZDateTime.now(tz.local);
    final emoji = activity == 'bike' ? '🚲' : '🚶';
    final name = activity == 'bike' ? 'Bisiklet' : 'Yürüyüş';

    final slots = settings.hourlySlots(afterHour: now.hour);
    if (slots.isNotEmpty) {
      final today = await service.getScore(
          lat: WeatherService.muglaLat, lon: WeatherService.muglaLon, activity: activity);
      for (final h in today.hourly) {
        final hour = int.parse(h.time.substring(0, 2));
        if (!slots.contains(hour)) continue;
        final at = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour);
        if (!at.isAfter(now)) continue;
        await _schedule(hour, at, '$emoji ${h.time} · $name ${h.score}/10', _hourMessage(h));
      }
    }

    final evening = tz.TZDateTime(
        tz.local, now.year, now.month, now.day, NotificationSettings.eveningHour);
    if (settings.sendEvening && evening.isAfter(now)) {
      final tomorrow = await service.getScore(
          lat: WeatherService.muglaLat, lon: WeatherService.muglaLon, activity: activity, day: 'tomorrow');
      final body = tomorrow.bestStart == null
          ? 'Yarın ${name.toLowerCase()} için uygun saat görünmüyor.'
          : 'Yarın ${tomorrow.bestStart}–${tomorrow.bestEnd} ${name.toLowerCase()} için ideal.';
      await _schedule(100, evening, '$emoji Yarın için öneri', body);
    }

    // #75: sabah 09:00'da günün en iyi koyu (saat geçtiyse yarın sabah için)
    if (settings.sendSwimMorning) {
      var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, NotificationSettings.swimHour);
      final tomorrow = !at.isAfter(now);
      if (tomorrow) at = at.add(const Duration(days: 1));
      final coves = await SwimService().ranked(day: tomorrow ? 'tomorrow' : 'today');
      final msg = bestCoveMessage(coves);
      if (msg != null) await _schedule(200, at, msg.title, msg.body);
    }
  }

  static String _hourMessage(HourlyWeather h) {
    if (h.score >= 8) return 'Çıkmak için harika bir saat.';
    if (h.rainProb >= 30) return 'Yağmur ihtimali %${h.rainProb}.';
    if (h.wind >= 20) return 'Rüzgâr ${h.wind.toStringAsFixed(0)} km/s.';
    if (h.feelsLike <= 12) return 'Hava serin (${h.feelsLike.toStringAsFixed(0)}°C).';
    if (h.uv >= 6) return 'UV yüksek, gölge tercih et.';
    return 'Şartlar idare eder.';
  }

  /// Deneme: 5 saniye sonra bir bildirim.
  static Future<void> testIn5Seconds() async {
    await init();
    await _schedule(999, tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5)),
        '🔔 Patikanos', 'Bildirimler çalışıyor!');
  }
}

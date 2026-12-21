import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kullanıcının bildirim tercihleri; telefonda saklanır (#53).
class NotificationSettings {
  final bool enabled;
  final String activity; // 'bike' veya 'walk'
  final bool hourly; // gündüz saat başı skor bildirimi
  final bool evening; // 21:00'de yarın önerisi
  final bool swimMorning; // 09:00'da günün en iyi koyu (#75)
  final int quietStart; // sessiz saat başlangıcı (0-23)
  final int quietEnd; // sessiz saat bitişi (0-23)

  const NotificationSettings({
    this.enabled = true,
    this.activity = 'bike',
    this.hourly = true,
    this.evening = true,
    this.swimMorning = false,
    this.quietStart = 22,
    this.quietEnd = 6,
  });

  static const eveningHour = 21;
  static const swimHour = 9;

  NotificationSettings copyWith({
    bool? enabled,
    String? activity,
    bool? hourly,
    bool? evening,
    bool? swimMorning,
    int? quietStart,
    int? quietEnd,
  }) =>
      NotificationSettings(
        enabled: enabled ?? this.enabled,
        activity: activity ?? this.activity,
        hourly: hourly ?? this.hourly,
        evening: evening ?? this.evening,
        swimMorning: swimMorning ?? this.swimMorning,
        quietStart: quietStart ?? this.quietStart,
        quietEnd: quietEnd ?? this.quietEnd,
      );

  /// Sessiz saatler gece yarısını geçebilir (ör. 22 → 06).
  bool isQuiet(int hour) {
    if (quietStart == quietEnd) return false;
    if (quietStart < quietEnd) return hour >= quietStart && hour < quietEnd;
    return hour >= quietStart || hour < quietEnd;
  }

  /// Saat başı bildirim gidecek saatler: 06–20 arası, sessiz saatler ve geçmiş saatler hariç.
  List<int> hourlySlots({int afterHour = -1}) {
    if (!enabled || !hourly) return const [];
    return [
      for (var h = 6; h <= 20; h++)
        if (h > afterHour && !isQuiet(h)) h,
    ];
  }

  /// 21:00 "yarın" bildirimi gidecek mi.
  bool get sendEvening => enabled && evening && !isQuiet(eveningHour);

  /// 09:00 "bugünün en iyi koyu" bildirimi gidecek mi.
  bool get sendSwimMorning => enabled && swimMorning && !isQuiet(swimHour);

  // ---- Telefonda saklama
  static const _p = 'notif_';
  static final current = ValueNotifier<NotificationSettings>(const NotificationSettings());

  static Future<NotificationSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const d = NotificationSettings();
      final s = NotificationSettings(
        enabled: prefs.getBool('${_p}enabled') ?? d.enabled,
        activity: prefs.getString('${_p}activity') ?? d.activity,
        hourly: prefs.getBool('${_p}hourly') ?? d.hourly,
        evening: prefs.getBool('${_p}evening') ?? d.evening,
        swimMorning: prefs.getBool('${_p}swimMorning') ?? d.swimMorning,
        quietStart: prefs.getInt('${_p}quietStart') ?? d.quietStart,
        quietEnd: prefs.getInt('${_p}quietEnd') ?? d.quietEnd,
      );
      current.value = s;
      return s;
    } catch (_) {
      return current.value; // depolama yoksa (ör. testte) varsayılanlar
    }
  }

  Future<void> save() async {
    current.value = this;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('${_p}enabled', enabled);
    await prefs.setString('${_p}activity', activity);
    await prefs.setBool('${_p}hourly', hourly);
    await prefs.setBool('${_p}evening', evening);
    await prefs.setBool('${_p}swimMorning', swimMorning);
    await prefs.setInt('${_p}quietStart', quietStart);
    await prefs.setInt('${_p}quietEnd', quietEnd);
  }
}

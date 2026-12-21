import 'package:flutter_test/flutter_test.dart';
import 'package:patikanos/weather/notification_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('default: hourly 06-20 and the 21:00 notification', () {
    const s = NotificationSettings();
    expect(s.hourlySlots(), [for (var h = 6; h <= 20; h++) h]);
    expect(s.sendEvening, isTrue);
  });

  test('quiet hours can wrap past midnight', () {
    const s = NotificationSettings(quietStart: 22, quietEnd: 7);
    expect(s.isQuiet(23), isTrue);
    expect(s.isQuiet(3), isTrue);
    expect(s.isQuiet(6), isTrue);
    expect(s.isQuiet(7), isFalse);
    expect(s.isQuiet(12), isFalse);
  });

  test('quiet hours in the middle of the day remove those hours', () {
    const s = NotificationSettings(quietStart: 12, quietEnd: 14);
    expect(s.hourlySlots(), [6, 7, 8, 9, 10, 11, 14, 15, 16, 17, 18, 19, 20]);
  });

  test('only hours after now are planned', () {
    expect(const NotificationSettings().hourlySlots(afterHour: 18), [19, 20]);
  });

  test('turned off: no notifications at all', () {
    const s = NotificationSettings(enabled: false);
    expect(s.hourlySlots(), isEmpty);
    expect(s.sendEvening, isFalse);
  });

  test('evening notification respects quiet hours and its own switch', () {
    expect(const NotificationSettings(quietStart: 20, quietEnd: 7).sendEvening, isFalse);
    expect(const NotificationSettings(evening: false).sendEvening, isFalse);
    expect(const NotificationSettings(hourly: false).hourlySlots(), isEmpty);
  });

  test('settings are saved on the device and loaded back', () async {
    SharedPreferences.setMockInitialValues({});
    await const NotificationSettings(enabled: false, activity: 'walk', quietStart: 21, quietEnd: 8).save();
    final loaded = await NotificationSettings.load();
    expect(loaded.enabled, isFalse);
    expect(loaded.activity, 'walk');
    expect(loaded.quietStart, 21);
    expect(loaded.quietEnd, 8);
    expect(NotificationSettings.current.value.activity, 'walk');
  });

  test('morning swim notification is off by default and respects settings', () {
    expect(const NotificationSettings().sendSwimMorning, isFalse);
    expect(const NotificationSettings(swimMorning: true).sendSwimMorning, isTrue);
    expect(const NotificationSettings(swimMorning: true, enabled: false).sendSwimMorning, isFalse);
    expect(const NotificationSettings(swimMorning: true, quietStart: 22, quietEnd: 10).sendSwimMorning, isFalse);
  });

  test('morning swim choice is saved', () async {
    SharedPreferences.setMockInitialValues({});
    await const NotificationSettings(swimMorning: true).save();
    expect((await NotificationSettings.load()).swimMorning, isTrue);
  });
}

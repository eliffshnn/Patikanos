import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'notification_service.dart';
import 'notification_settings.dart';

String _hourLabel(int h) => '${h.toString().padLeft(2, '0')}:00';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  NotificationSettings? _s;

  @override
  void initState() {
    super.initState();
    NotificationSettings.load().then((s) {
      if (mounted) setState(() => _s = s);
    });
  }

  Future<void> _update(NotificationSettings next) async {
    setState(() => _s = next);
    await next.save();
    // Yeni ayarlarla bildirimleri yeniden kur; kapatıldıysa hepsi silinir.
    NotificationService.scheduleAll().catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Bildirim ayarları')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: SwitchListTile(
                    title: const Text('Bildirimler'),
                    subtitle: Text(s.enabled ? 'Açık' : 'Kapalı'),
                    value: s.enabled,
                    onChanged: (v) => _update(s.copyWith(enabled: v)),
                  ),
                ),
                if (s.enabled) ...[
                  const SizedBox(height: 20),
                  Text('Hangi aktivite için?', style: textTheme.titleMedium),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                          value: 'bike', label: Text('Bisiklet'), icon: Icon(Icons.directions_bike_rounded)),
                      ButtonSegment(value: 'walk', label: Text('Yürüyüş'), icon: Icon(Icons.hiking_rounded)),
                    ],
                    selected: {s.activity},
                    onSelectionChanged: (Set<String> sel) => _update(s.copyWith(activity: sel.first)),
                  ),
                  const SizedBox(height: 20),
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          title: const Text('Saat başı skor'),
                          subtitle: const Text('Gündüz her saat o saatin uygunluğu'),
                          value: s.hourly,
                          onChanged: (v) => _update(s.copyWith(hourly: v)),
                        ),
                        SwitchListTile(
                          title: const Text('Yarın için öneri'),
                          subtitle: Text('Her akşam ${_hourLabel(NotificationSettings.eveningHour)}'),
                          value: s.evening,
                          onChanged: (v) => _update(s.copyWith(evening: v)),
                        ),
                        SwitchListTile(
                          title: const Text('Sabah yüzme önerisi'),
                          subtitle: Text('Her sabah ${_hourLabel(NotificationSettings.swimHour)} günün en iyi koyu'),
                          value: s.swimMorning,
                          onChanged: (v) => _update(s.copyWith(swimMorning: v)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Sessiz saatler', style: textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text('Bu saatler arasında bildirim gelmez', style: textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _HourPicker(
                          label: 'Başlangıç',
                          value: s.quietStart,
                          onChanged: (h) => _update(s.copyWith(quietStart: h)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _HourPicker(
                          label: 'Bitiş',
                          value: s.quietEnd,
                          onChanged: (h) => _update(s.copyWith(quietEnd: h)),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _HourPicker extends StatelessWidget {
  const _HourPicker({required this.label, required this.value, required this.onChanged});

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            DropdownButton<int>(
              value: value,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              items: [
                for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text(_hourLabel(h))),
              ],
              onChanged: (h) {
                if (h != null) onChanged(h);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Profil ekranındaki "Bildirimler" satırı: durumu gösterir, dokununca ayarları açar.
class NotificationSettingsRow extends StatefulWidget {
  const NotificationSettingsRow({super.key});

  @override
  State<NotificationSettingsRow> createState() => _NotificationSettingsRowState();
}

class _NotificationSettingsRowState extends State<NotificationSettingsRow> {
  @override
  void initState() {
    super.initState();
    NotificationSettings.load();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<NotificationSettings>(
      valueListenable: NotificationSettings.current,
      builder: (context, s, _) => ListTile(
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: AppColors.seaLight, borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.notifications_none_rounded, size: 20, color: AppColors.sea),
        ),
        title: const Text('Bildirimler', style: AppText.body),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.enabled ? 'Açık' : 'Kapalı', style: Theme.of(context).textTheme.bodyMedium),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
        ),
      ),
    );
  }
}

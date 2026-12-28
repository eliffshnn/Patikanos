import 'package:flutter/material.dart';

import '../data/favorites.dart';
import '../data/history.dart';
import '../data/user_service.dart';
import '../theme/app_theme.dart';
import '../weather/notification_settings_screen.dart';
import 'history_screen.dart';
import 'onboarding_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    HistoryService.refreshStats();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Text('Profil ve Ayarlar', style: textTheme.headlineLarge),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: AppColors.heroGradient,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.glass,
                      border: Border.all(color: AppColors.glassBorder, width: 2),
                    ),
                    child: const Icon(Icons.person_rounded, size: 34, color: AppColors.onDark),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ValueListenableBuilder<SessionData?>(
                      valueListenable: Session.current,
                      builder: (context, session, _) {
                        final name = session?.name ?? '';
                        final email = session?.email ?? '';
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isEmpty ? 'Misafir' : name,
                              style: AppText.title.copyWith(color: AppColors.onDark),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              session?.userId == null ? '${email.isEmpty ? '' : '$email · '}Hesap oluşturulmadı' : email,
                              style: AppText.caption.copyWith(color: AppColors.onDarkMuted),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ListenableBuilder(
                listenable: Listenable.merge([Favorites.ids, HistoryService.stats]),
                builder: (context, _) {
                  final stats = HistoryService.stats.value;
                  return Row(
                    children: [
                      _Stat(value: '${Favorites.ids.value.length}', label: 'Favori rota'),
                      _Stat(value: '${stats.completed}', label: 'Tamamlanan'),
                      _Stat(value: '${stats.totalKm.toStringAsFixed(1)} km', label: 'Toplam mesafe'),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _SettingsGroup(
          children: [
            _SettingsRow(
              icon: Icons.history_rounded,
              label: 'Geçmişim',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const HistoryScreen()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Tercihler', style: textTheme.titleLarge),
        const SizedBox(height: 10),
        _SettingsGroup(
          children: [
            ValueListenableBuilder<SessionData?>(
              valueListenable: Session.current,
              builder: (context, session, _) => _SettingsRow(
                icon: Icons.directions_bike_rounded,
                label: 'Aktivite tercihi',
                value: session?.activity ?? 'Bisiklet',
                onTap: () => _pickActivity(context),
              ),
            ),
            const _SettingsRow(icon: Icons.thermostat_rounded, label: 'Sıcaklık birimi', value: '°C'),
            const NotificationSettingsRow(),
            const _SettingsRow(icon: Icons.language_rounded, label: 'Dil', value: 'Türkçe'),
          ],
        ),
        const SizedBox(height: 24),
        Text('Uygulama', style: textTheme.titleLarge),
        const SizedBox(height: 10),
        _SettingsGroup(
          children: [
            _SettingsRow(
              icon: Icons.info_outline_rounded,
              label: 'Hakkında',
              value: 'v1.0.0',
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Patikanos'),
                  content: const Text("Muğla'da bisiklet ve yürüyüş rotaları, hava skoru ve yüzme koyları.\n\n"
                      'Hava verisi: Open-Meteo\nHarita: © OpenStreetMap katkıcıları'),
                  actions: [
                    TextButton(
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: 'Patikanos',
                        applicationVersion: 'v1.0.0',
                      ),
                      child: const Text('Lisanslar'),
                    ),
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
                  ],
                ),
              ),
            ),
            _SettingsRow(
              icon: Icons.groups_outlined,
              label: 'Ekip',
              value: 'WTECH',
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('WTECH'),
                  content: const Text('Elif Şahin\nEsma Gül Baş\nTuba Arpaçay\nİrem Çakmak'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () => _logout(context),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Çıkış yap'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.bad,
            side: const BorderSide(color: AppColors.bad),
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: AppText.button,
          ),
        ),
      ],
    );
  }

  /// Aktivite tercihi: cihaza hemen, hesap varsa sunucuya da kaydedilir.
  Future<void> _pickActivity(BuildContext context) async {
    final session = Session.current.value;
    final messenger = ScaffoldMessenger.of(context);
    final picked = await showModalBottomSheet<(String, String)>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in activityOptions)
              ListTile(
                title: Text(option.$1, style: AppText.body),
                trailing: option.$1 == (session?.activity ?? 'Bisiklet')
                    ? const Icon(Icons.check_rounded, color: AppColors.sea)
                    : null,
                onTap: () => Navigator.pop(context, option),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;

    final (label, code) = picked;
    final userId = session?.userId;
    try {
      if (userId != null) {
        await UserService.updatePreferences(userId, {'activity': code}, token: session?.token);
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Tercih kaydedilemedi. Bağlantını kontrol edip tekrar dene.')),
      );
      return;
    }
    await Session.save(SessionData(
      userId: userId,
      token: session?.token,
      name: session?.name ?? '',
      email: session?.email ?? '',
      activity: label,
    ));
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Çıkış yapılsın mı?'),
        content: const Text('Bu cihazdaki adın, e-postan ve tercihlerin silinir. Uygulama baştan başlar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.bad),
            child: const Text('Çıkış yap'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await Session.clear();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const OnboardingScreen()),
      (_) => false,
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.glass,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(value, style: AppText.section.copyWith(color: AppColors.onDark)),
            const SizedBox(height: 2),
            Text(label, style: AppText.caption.copyWith(color: AppColors.onDarkMuted)),
          ],
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(indent: 60),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.icon, required this.label, this.value = '', this.onTap});

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: AppColors.seaLight, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, size: 20, color: AppColors.sea),
      ),
      title: Text(label, style: AppText.body),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: Theme.of(context).textTheme.bodyMedium),
          // Ok işareti yalnızca bir yere giden satırlarda
          if (onTap != null) const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
      onTap: onTap,
    );
  }
}

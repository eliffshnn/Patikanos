import 'package:flutter/material.dart';

import '../data/history.dart';
import '../data/route_model.dart';
import '../data/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/nature.dart';

const _months = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];

/// Örnek: "22 Aralık 2026, 13:05"
String formatHistoryDate(DateTime d) {
  final hour = d.hour.toString().padLeft(2, '0');
  final minute = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${_months[d.month - 1]} ${d.year}, $hour:$minute';
}

/// Tamamlanan rotalar, en yeni başta. Profilden açılır.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryEntry>? _entries; // null: yükleniyor
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final entries = await HistoryService.list();
      if (mounted) setState(() => _entries = entries);
    } on UserServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Sunucuya bağlanılamadı.');
    }
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  Future<void> _delete(HistoryEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kayıt silinsin mi?'),
        content: Text('${entry.routeName} geçmişinden ve toplamlarından çıkarılır.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.bad),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    String? error;
    try {
      await HistoryService.remove(entry.id);
    } on UserServiceException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Sunucuya bağlanılamadı.';
    }
    if (error != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    if (!mounted) return;
    setState(() {
      _entries = [
        for (final e in _entries ?? const <HistoryEntry>[])
          if (e.id != entry.id) e,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Geçmişim')),
      body: _body(),
    );
  }

  Widget _body() {
    final error = _error;
    if (error != null) {
      return _Message(
        icon: Icons.cloud_off_rounded,
        title: 'Geçmiş açılamadı',
        text: error,
        // Hesap yoksa tekrar denemek işe yaramaz
        onRetry: HistoryService.hasAccount ? _retry : null,
      );
    }
    final entries = _entries;
    if (entries == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (entries.isEmpty) {
      return const _Message(
        icon: Icons.hiking_rounded,
        title: 'Henüz tamamladığın rota yok',
        text: 'Bir rotayı bitirince rota sayfasındaki "Rotayı tamamladım" butonuna dokun, burada görünsün.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _HistoryCard(entry: entries[i], onDelete: () => _delete(entries[i])),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry, required this.onDelete});

  final HistoryEntry entry;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cycling = entry.activity == 'cycling';
    final duration = entry.durationMin;
    final details = [
      entry.region,
      '${entry.distanceKm.toStringAsFixed(1)} km',
      if (duration != null) formatDuration(duration),
    ].join(' · ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.seaLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                cycling ? Icons.directions_bike_rounded : Icons.hiking_rounded,
                color: AppColors.sea,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.routeName, style: AppText.cardTitle),
                  const SizedBox(height: 2),
                  Text(details, style: AppText.bodyMuted),
                  const SizedBox(height: 2),
                  Text(formatHistoryDate(entry.completedAt), style: AppText.caption),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Kaydı sil',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Boş liste ve hata durumları.
class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.text, this.onRetry});

  final IconData icon;
  final String title;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Icon(icon, size: 56, color: AppColors.sea),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: AppText.section),
            const SizedBox(height: 6),
            Text(text, textAlign: TextAlign.center, style: AppText.bodyMuted),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              PillButton(label: 'Tekrar dene', icon: Icons.refresh_rounded, onPressed: onRetry),
            ],
          ],
        ),
      ),
    );
  }
}
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../weather/weather_model.dart';
import 'swim_model.dart';
import 'swim_service.dart';

/// Tek koyun yüzme ayrıntısı: şu anki skor, su, dalga, öneriler, saatlik skor.
class CoveScreen extends StatefulWidget {
  const CoveScreen({super.key, required this.coveId, this.day = 'today'});

  final String coveId;
  final String day;

  @override
  State<CoveScreen> createState() => _CoveScreenState();
}

class _CoveScreenState extends State<CoveScreen> {
  late Future<CoveForecast> _future = SwimService().cove(widget.coveId, day: widget.day);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CoveForecast>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        return Scaffold(
          appBar: AppBar(title: Text(data?.name ?? 'Koy')),
          body: snap.connectionState != ConnectionState.done
              ? const Center(child: CircularProgressIndicator())
              : snap.hasError
                  ? Center(
                      child: TextButton.icon(
                        onPressed: () =>
                            setState(() => _future = SwimService().cove(widget.coveId, day: widget.day)),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Koy bilgisi alınamadı, tekrar dene'),
                      ),
                    )
                  : _Body(data: data!, tomorrow: widget.day == 'tomorrow'),
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.data, required this.tomorrow});

  final CoveForecast data;
  final bool tomorrow;

  @override
  Widget build(BuildContext context) {
    final score = tomorrow ? data.maxScore : (data.nowScore ?? data.maxScore);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        Text(
          '${data.district}'
          '${data.updatedAt != null ? ' · Son güncelleme ${data.updatedAt}' : ''}'
          '${data.daylightStart != null ? ' · Gün ışığı ${data.daylightStart}–${data.daylightEnd}' : ''}',
          style: AppText.caption,
        ),
        const SizedBox(height: 10),
        if (data.stale)
          const Card(
            child: ListTile(
              leading: Icon(Icons.cloud_off_rounded, color: AppColors.sunset),
              title: Text('Servise ulaşılamıyor, son bilinen veri gösteriliyor'),
            ),
          ),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: AppColors.heroGradient, borderRadius: BorderRadius.circular(24)),
          child: Row(
            children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: scoreColor(score),
                child: Text('$score',
                    style: AppText.title.copyWith(color: AppColors.onDark)),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tomorrow ? 'Yarın en iyi' : 'Şu an · ${data.nowTime ?? '-'}',
                        style: AppText.caption.copyWith(color: AppColors.onDarkMuted)),
                    const SizedBox(height: 4),
                    Text(scoreLabel(score),
                        style: AppText.title.copyWith(color: AppColors.onDark)),
                    const SizedBox(height: 4),
                    Text(
                      '${waterLabel(data.waterTemp)}'
                      '${data.nowWave != null ? ' · Dalga ${data.nowWave!.toStringAsFixed(1)} m' : ''}',
                      style: AppText.caption.copyWith(color: AppColors.onDarkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (data.tips.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Bunları unutma', style: AppText.cardTitle),
                  const SizedBox(height: 6),
                  for (final tip in data.tips)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(tipIcon(tip.type), size: 20, color: AppColors.sea),
                          const SizedBox(width: 10),
                          Expanded(child: Text(tip.text, style: AppText.body)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.wb_twilight_rounded, color: AppColors.sunset),
            title: const Text('En iyi yüzme zamanı', style: AppText.caption),
            subtitle: Text(
              data.bestStart != null ? '${data.bestStart} – ${data.bestEnd}' : 'Bu gün için uygun saat yok',
              style: AppText.cardTitle,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Saatlik yüzme skoru', style: AppText.cardTitle),
                const SizedBox(height: 12),
                SizedBox(
                  height: 90,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final h in data.hourly)
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                height: 6 + 60 * h.score / 10,
                                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                decoration: BoxDecoration(
                                  color: scoreColor(h.score).withValues(alpha: h.isDay ? 0.85 : 0.35),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  int.parse(h.time.substring(0, 2)) % 3 == 0 ? h.time.substring(0, 2) : '',
                                  maxLines: 1,
                                  style: AppText.caption,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Koordinatlar yaklaşıktır. Bayrak ve cankurtaran uyarılarına her zaman uy.',
          style: AppText.caption,
        ),
      ],
    );
  }
}

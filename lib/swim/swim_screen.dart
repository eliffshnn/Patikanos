import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../weather/weather_model.dart';
import 'cove_screen.dart';
import 'swim_model.dart';
import 'swim_service.dart';

/// Bugün (ya da yarın) yüzmek için en uygun koylar, skora göre sıralı.
class SwimScreen extends StatefulWidget {
  const SwimScreen({super.key});

  @override
  State<SwimScreen> createState() => _SwimScreenState();
}

class _SwimScreenState extends State<SwimScreen> {
  final _service = SwimService();
  String _day = 'today';
  late Future<List<CoveSummary>> _future = _service.ranked(day: _day);

  void _load(String day) => setState(() {
        _day = day;
        _future = _service.ranked(day: day);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Yüzme koyları')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'today', label: Text('Bugün')),
                ButtonSegment(value: 'tomorrow', label: Text('Yarın')),
              ],
              selected: {_day},
              onSelectionChanged: (Set<String> s) => _load(s.first),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<CoveSummary>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(
                    child: TextButton.icon(
                      onPressed: () => _load(_day),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Koylar alınamadı, tekrar dene'),
                    ),
                  );
                }
                final coves = snap.data!;
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  itemCount: coves.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => _CoveTile(
                    cove: coves[i],
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => CoveScreen(coveId: coves[i].id, day: _day)),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CoveTile extends StatelessWidget {
  const _CoveTile({required this.cove, required this.onTap});

  final CoveSummary cove;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final best = cove.bestStart != null ? 'En iyi ${cove.bestStart}–${cove.bestEnd}' : 'Uygun saat yok';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: scoreColor(cove.maxScore),
                child: Text('${cove.maxScore}',
                    style: AppText.cardTitle.copyWith(color: AppColors.onDark)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cove.name, style: AppText.cardTitle),
                    const SizedBox(height: 2),
                    Text('${cove.district} · $best', style: AppText.caption),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.water_rounded, size: 16, color: AppColors.sea),
                      const SizedBox(width: 3),
                      Text(cove.waterTemp == null ? '–' : '${cove.waterTemp!.toStringAsFixed(0)}°C',
                          style: AppText.label),
                    ],
                  ),
                  if (cove.wave != null)
                    Text('Dalga ${cove.wave!.toStringAsFixed(1)} m', style: AppText.caption)
                  else if (cove.maxWave != null)
                    Text('Dalga en çok ${cove.maxWave!.toStringAsFixed(1)} m', style: AppText.caption),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Bugün" ekranındaki giriş kartı.
class SwimEntryCard extends StatelessWidget {
  const SwimEntryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      color: AppColors.seaLight,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SwimScreen())),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.pool_rounded, color: AppColors.sea, size: 30),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bugün yüzülür mü?', style: AppText.cardTitle),
                    SizedBox(height: 2),
                    Text('Koylarda su sıcaklığı, dalga ve en iyi saat', style: AppText.caption),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppColors.sea),
            ],
          ),
        ),
      ),
    );
  }
}

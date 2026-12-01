import 'package:flutter/material.dart';

import '../data/fire_risk.dart';
import '../data/route_model.dart';
import '../theme/app_theme.dart';

/// Rota detayındaki "Orman yangını" kartı (#30): rotanın başlangıç noktasındaki
/// tahmini yangın riski ve Muğla orman giriş yasağı. Veri backend'in /fire-risk
/// uç noktasından gelir (B-6).
class FireRiskCard extends StatefulWidget {
  const FireRiskCard({super.key, required this.route});

  final TrailRoute route;

  /// Widget testlerinde ağ olmadığı için kapatılır.
  static bool enabled = true;

  @override
  State<FireRiskCard> createState() => _FireRiskCardState();
}

class _FireRiskCardState extends State<FireRiskCard> {
  late final Future<FireRisk> _future =
      FireRiskService.forPoint(widget.route.startLat, widget.route.startLon);

  static Color colorFor(String level) => switch (level) {
        'very_high' => AppColors.bad,
        'high' => AppColors.sunset,
        'moderate' => AppColors.okay,
        _ => AppColors.good,
      };

  @override
  Widget build(BuildContext context) {
    if (!FireRiskCard.enabled) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: FutureBuilder<FireRisk>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _Header(
              trailing: Text('Bilgi alınamadı', style: AppText.caption),
            );
          }
          if (!snapshot.hasData) {
            return const _Header(
              trailing: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final risk = snapshot.data!;
          final color = colorFor(risk.level);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Header(
                iconColor: color,
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(risk.levelLabel, style: AppText.label.copyWith(color: color)),
                ),
              ),
              if (risk.peakTime.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Bugün en riskli saat: ${risk.peakTime}', style: AppText.bodyMuted),
              ],
              for (final w in risk.warnings) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.sunset),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(w, style: AppText.body)),
                  ],
                ),
              ],
              if (!risk.banActive && risk.banPeriod.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Orman giriş yasağı şu an yürürlükte değil (yasak dönemi ${risk.banPeriod}).',
                  style: AppText.bodyMuted,
                ),
              ],
              const SizedBox(height: 10),
              Text(
                [risk.note, if (risk.banSource.isNotEmpty) 'Yasak kaynağı: ${risk.banSource}'].join(' '),
                style: AppText.caption,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.trailing, this.iconColor = AppColors.muted});

  final Widget trailing;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.local_fire_department_rounded, color: iconColor),
        const SizedBox(width: 8),
        const Expanded(child: Text('Orman yangını', style: AppText.cardTitle)),
        trailing,
      ],
    );
  }
}

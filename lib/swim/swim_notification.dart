import 'swim_model.dart';

/// Sabah bildiriminin metni: listenin başındaki (en yüksek skorlu) koy.
({String title, String body})? bestCoveMessage(List<CoveSummary> coves) {
  if (coves.isEmpty) return null;
  final best = coves.first;
  final water = best.waterTemp == null ? '' : ', su ${best.waterTemp!.toStringAsFixed(0)}°C';
  if (best.maxScore < 5) {
    return (
      title: '🏊 Bugün yüzmek için uygun koy yok',
      body: 'En iyisi ${best.name} (${best.maxScore}/10$water). Dalga ve hava durumuna dikkat.',
    );
  }
  final time = best.bestStart != null ? ' En iyi saat ${best.bestStart}–${best.bestEnd}.' : '';
  return (
    title: '🏊 Bugünün en iyi koyu: ${best.name}',
    body: '${best.district} · ${best.maxScore}/10$water.$time',
  );
}

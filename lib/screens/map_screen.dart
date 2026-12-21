import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/route_model.dart';
import '../swim/cove_map_layer.dart';
import '../theme/app_theme.dart';
import '../weather/location_service.dart';
import '../widgets/nature.dart';
import '../widgets/route_card.dart';
import 'route_detail_screen.dart';

/// Harita ekranı (#34): Muğla haritası, 16 rotanın başlangıç noktaları
/// ve OpenStreetMap atfı (#35). Rotalar RouteRepository'den okunur.
/// GPX'ten eklenen rota çizgileri (#32) işaretlerin altında çizilir;
/// "En yakın rota" butonu (#38) kullanıcıya en yakın başlangıç noktasını bulur.
class MapScreen extends StatelessWidget {
  const MapScreen({super.key});

  LatLng _start(TrailRoute r) => LatLng(r.startLat, r.startLon);

  void _showRoute(BuildContext context, TrailRoute route) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                RouteThumb(route: route, size: 64),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.place_outlined, size: 13, color: AppColors.sea),
                          const SizedBox(width: 2),
                          Text(
                            route.region,
                            style: AppText.label.copyWith(color: AppColors.sea),
                          ),
                          const SizedBox(width: 8),
                          DifficultyPill(difficulty: route.difficulty),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(route.name, style: Theme.of(sheetContext).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          InfoChip(icon: Icons.straighten_rounded, label: '${route.distanceKm.toStringAsFixed(1)} km'),
                          InfoChip(icon: Icons.trending_up_rounded, label: '${route.elevationGainM} m'),
                          InfoChip(icon: Icons.schedule_rounded, label: formatDuration(route.durationMin)),
                        ],
                      ),
                    ],
                  ),
                ),
                FavoriteButton(routeId: route.id),
              ],
            ),
            const SizedBox(height: 18),
            PillButton(
              label: 'Rota detayını aç',
              expand: true,
              onPressed: () {
                Navigator.pop(sheetContext);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => RouteDetailScreen(route: route)),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<TrailRoute>>(
      future: RouteRepository.load(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Rotalar yüklenemedi: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final routes = snapshot.data!;

        return Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                // Bütün başlangıç noktaları ekrana sığacak şekilde açılır.
                initialCameraFit: CameraFit.coordinates(
                  coordinates: routes.map(_start).toList(),
                  padding: const EdgeInsets.fromLTRB(40, 110, 40, 40),
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.patikanos',
                ),
                // #32: rota çizgileri (çizgisi olmayan rotalar sadece işaretle görünür)
                PolylineLayer(
                  polylines: [
                    for (final r in routes)
                      if (r.line.length >= 2)
                        Polyline(
                          points: r.line,
                          strokeWidth: 4,
                          color: r.isCycling && !r.isWalking ? AppColors.sea : AppColors.pine,
                        ),
                  ],
                ),
                _ClusteredMarkers(
                  routes: routes,
                  pointOf: _start,
                  onRouteTap: (r) => _showRoute(context, r),
                ),
                // #73: yüzme koyları
                const CoveMarkerLayer(),
                // #38: kullanıcıya en yakın rota
                Align(
                  alignment: Alignment.bottomLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _NearestRouteButton(onFound: (r) => _showRoute(context, r)),
                  ),
                ),
                // #35: OpenStreetMap atfı
                Align(
                  alignment: Alignment.bottomRight,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      '© OpenStreetMap contributors',
                      style: AppText.caption,
                    ),
                  ),
                ),
              ],
            ),
            Positioned(
              left: 16,
              right: 16,
              top: 12,
              child: _MapHeader(count: routes.length),
            ),
          ],
        );
      },
    );
  }
}

/// Ekranda birbirine çok yakın düşen başlangıç noktalarını tek bir sayı balonunda toplar.
/// Kamera değiştikçe (yakınlaştırma) yeniden hesaplanır; balona dokununca o rotalara yakınlaşır.
class _ClusteredMarkers extends StatelessWidget {
  const _ClusteredMarkers({required this.routes, required this.pointOf, required this.onRouteTap});

  final List<TrailRoute> routes;
  final LatLng Function(TrailRoute) pointOf;
  final ValueChanged<TrailRoute> onRouteTap;

  static const _markerSize = 36.0;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);

    // Basit açgözlü gruplama: her rota, ekranda işaret boyundan yakın olduğu ilk gruba girer.
    final clusters = <List<TrailRoute>>[];
    final centers = <Offset>[];
    for (final r in routes) {
      final p = camera.projectAtZoom(pointOf(r));
      final i = centers.indexWhere((c) => (c - p).distance < _markerSize);
      if (i == -1) {
        clusters.add([r]);
        centers.add(p);
      } else {
        clusters[i].add(r);
      }
    }

    return MarkerLayer(
      markers: [
        for (final group in clusters)
          if (group.length == 1)
            Marker(
              point: pointOf(group.single),
              width: _markerSize,
              height: _markerSize,
              child: _RouteMarker(route: group.single, onTap: () => onRouteTap(group.single)),
            )
          else
            Marker(
              point: _average(group.map(pointOf)),
              width: _markerSize + 4,
              height: _markerSize + 4,
              child: _ClusterMarker(
                count: group.length,
                onTap: () => MapController.of(context).fitCamera(
                  CameraFit.coordinates(
                    coordinates: group.map(pointOf).toList(),
                    padding: const EdgeInsets.all(120),
                    maxZoom: 14,
                  ),
                ),
              ),
            ),
      ],
    );
  }

  static LatLng _average(Iterable<LatLng> points) {
    var lat = 0.0, lon = 0.0;
    for (final p in points) {
      lat += p.latitude;
      lon += p.longitude;
    }
    return LatLng(lat / points.length, lon / points.length);
  }
}

/// Konumu alır (izin yoksa ya da Muğla dışındaysa Muğla merkez), en yakın rotayı
/// bulur, haritayı konum ile rotanın arasına sığdırır ve rotanın kartını açar.
class _NearestRouteButton extends StatefulWidget {
  const _NearestRouteButton({required this.onFound});

  final ValueChanged<TrailRoute> onFound;

  @override
  State<_NearestRouteButton> createState() => _NearestRouteButtonState();
}

class _NearestRouteButtonState extends State<_NearestRouteButton> {
  bool _busy = false;

  Future<void> _find() async {
    final map = MapController.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _busy = true);
    try {
      final place = await currentOrMugla();
      final nearest = await RouteRepository.nearest(place.lat, place.lon);
      if (!mounted || nearest == null) return;
      final route = nearest.route;
      map.fitCamera(
        CameraFit.coordinates(
          coordinates: [LatLng(place.lat, place.lon), LatLng(route.startLat, route.startLon)],
          padding: const EdgeInsets.fromLTRB(60, 140, 60, 80),
          maxZoom: 13,
        ),
      );
      final from = place.name == mugla.name ? 'Muğla merkeze' : 'Konumuna';
      messenger?.showSnackBar(SnackBar(
        content: Text('$from en yakın rota: ${route.name} (${nearest.km.toStringAsFixed(1)} km)'),
      ));
      widget.onFound(route);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: _busy ? null : _find,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.near_me_rounded, size: 18, color: AppColors.pine),
              const SizedBox(width: 6),
              const Text('En yakın rota', style: AppText.label),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClusterMarker extends StatelessWidget {
  const _ClusterMarker({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.sunset,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.onDark, width: 2.5),
          boxShadow: AppShadows.raised,
        ),
        child: Text(
          '$count',
          style: AppText.cardTitle.copyWith(color: AppColors.onDark),
        ),
      ),
    );
  }
}

class _RouteMarker extends StatelessWidget {
  const _RouteMarker({required this.route, required this.onTap});

  final TrailRoute route;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cycling = route.isCycling && !route.isWalking;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cycling ? AppColors.sea : AppColors.pine,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.onDark, width: 2.5),
          boxShadow: AppShadows.raised,
        ),
        child: Icon(
          cycling ? Icons.directions_bike_rounded : Icons.hiking_rounded,
          size: 18,
          color: AppColors.onDark,
        ),
      ),
    );
  }
}

class _MapHeader extends StatelessWidget {
  const _MapHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppShadows.raised,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Harita', style: Theme.of(context).textTheme.titleLarge),
                Text('Muğla\'da $count rota', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const _LegendDot(color: AppColors.pine, label: 'Yürüyüş'),
          const SizedBox(width: 12),
          const _LegendDot(color: AppColors.sea, label: 'Bisiklet'),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: AppText.label),
      ],
    );
  }
}

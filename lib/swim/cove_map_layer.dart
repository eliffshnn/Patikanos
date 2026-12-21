import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../theme/app_theme.dart';
import 'cove_screen.dart';
import 'swim_model.dart';
import 'swim_service.dart';

/// Haritada yüzme koyları (#73). Backend'e ulaşılamazsa hiçbir şey çizmez.
class CoveMarkerLayer extends StatefulWidget {
  const CoveMarkerLayer({super.key});

  @override
  State<CoveMarkerLayer> createState() => _CoveMarkerLayerState();
}

class _CoveMarkerLayerState extends State<CoveMarkerLayer> {
  static Future<List<CovePlace>>? _cache; // koy listesi değişmez, bir kez çekilir

  late final Future<List<CovePlace>> _future = _cache ??= SwimService().coves().catchError((Object _) {
    _cache = null; // hata kalıcı olmasın
    return <CovePlace>[];
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<CovePlace>>(
      future: _future,
      builder: (context, snap) {
        final coves = snap.data ?? const <CovePlace>[];
        return MarkerLayer(
          markers: [
            for (final c in coves)
              Marker(
                point: LatLng(c.lat, c.lon),
                width: 34,
                height: 34,
                child: CoveMarker(
                  cove: c,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => CoveScreen(coveId: c.id)),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class CoveMarker extends StatelessWidget {
  const CoveMarker({super.key, required this.cove, required this.onTap});

  final CovePlace cove;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '${cove.name} · ${cove.district}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.seaLight,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.seaBright, width: 2.5),
            boxShadow: AppShadows.raised,
          ),
          child: const Icon(Icons.pool_rounded, size: 18, color: AppColors.sea),
        ),
      ),
    );
  }
}

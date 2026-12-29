import 'package:flutter/material.dart';

import '../data/route_photos.dart';
import '../theme/app_theme.dart';

/// Rota detayında rotanın fotoğrafı ve altında atıf satırı (çeken kişi, lisans).
/// Rotanın fotoğrafı yoksa hiçbir şey göstermez.
class RoutePhotoCard extends StatefulWidget {
  const RoutePhotoCard({super.key, required this.routeId});

  final String routeId;

  @override
  State<RoutePhotoCard> createState() => _RoutePhotoCardState();
}

class _RoutePhotoCardState extends State<RoutePhotoCard> {
  late final _photo = RoutePhotos.forRoute(widget.routeId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _photo,
      builder: (context, snapshot) {
        final result = snapshot.data;
        if (result == null) return const SizedBox.shrink();
        final (photo, bytes) = result;
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    semanticLabel: photo.caption,
                    errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.sandDark),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.photo_camera_outlined, size: 14, color: AppColors.muted),
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(photo.credit, style: AppText.caption)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

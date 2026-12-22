import 'package:flutter/material.dart';

import '../data/history.dart';
import '../data/route_model.dart';
import '../data/user_service.dart';
import '../theme/app_theme.dart';
import 'nature.dart';

/// Rota detayındaki "Rotayı tamamladım" butonu: süreyi sorar, geçmişe kaydeder.
class CompleteRouteButton extends StatelessWidget {
  const CompleteRouteButton({super.key, required this.route});

  final TrailRoute route;

  @override
  Widget build(BuildContext context) {
    return PillButton(
      label: 'Rotayı tamamladım',
      icon: Icons.check_rounded,
      expand: true,
      onPressed: () => _open(context),
    );
  }

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!HistoryService.hasAccount) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('Geçmiş için hesap gerekli. Profilden çıkış yapıp hesap oluşturabilirsin.'),
        ));
      return;
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      enableDrag: false,
      builder: (_) => _CompleteSheet(route: route),
    );
    if (saved == true) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Tebrikler! ${route.name} geçmişine eklendi.')));
    }
  }
}

class _CompleteSheet extends StatefulWidget {
  const _CompleteSheet({required this.route});

  final TrailRoute route;

  @override
  State<_CompleteSheet> createState() => _CompleteSheetState();
}

class _CompleteSheetState extends State<_CompleteSheet> {
  static const _step = 10;
  static const _max = 24 * 60; // backend sınırı

  /// Tahmini süreyle başlar, 10 dakikaya yuvarlanır.
  late int _minutes = ((widget.route.durationMin / _step).round() * _step).clamp(_step, _max);
  bool _saving = false;
  String? _error;

  void _change(int delta) => setState(() => _minutes = (_minutes + delta).clamp(_step, _max));

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      await HistoryService.add(widget.route.id, durationMin: _minutes);
    } on UserServiceException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Sunucuya bağlanılamadı. Tekrar dener misin?';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving, // kaydederken pencere kapanmasın
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Ne kadar sürdü?', style: AppText.title),
              const SizedBox(height: 4),
              Text(
                '${widget.route.name} · ${widget.route.distanceKm.toStringAsFixed(1)} km',
                style: AppText.bodyMuted,
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton.outlined(
                    tooltip: '10 dakika azalt',
                    onPressed: _saving || _minutes <= _step ? null : () => _change(-_step),
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  Text(formatDuration(_minutes), style: AppText.hero),
                  IconButton.outlined(
                    tooltip: '10 dakika artır',
                    onPressed: _saving || _minutes >= _max ? null : () => _change(_step),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(color: AppColors.bad),
                ),
              ],
              const SizedBox(height: 24),
              PillButton(
                label: 'Kaydet',
                icon: Icons.check_rounded,
                expand: true,
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/widgets/routines_day_view.dart' show kRoutineAccent;

/// Le bouton flottant de l'app (2027-01-02) : un petit ■ qui arrête le chrono. Le nom et le temps sont dans la bande ([RunningBand]).
class StopChronoButton extends StatelessWidget {
  final String name;
  final VoidCallback onStop;
  const StopChronoButton({super.key, required this.name, required this.onStop});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FloatingActionButton.small(
      key: const ValueKey('fab-stop-activity'),
      heroTag: 'fab_stop_activity',
      tooltip: 'Arrêter $name',
      backgroundColor: cs.error,
      foregroundColor: cs.onError,
      onPressed: onStop,
      child: const Icon(Icons.stop_rounded),
    );
  }
}

/// Le petit ▶ de l'onglet Activités seulement : toutes les activités, quand celle qu'on cherche n'est pas dans le focus.
class AllActivitiesButton extends StatelessWidget {
  final VoidCallback onTap;
  const AllActivitiesButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => FloatingActionButton.small(
        key: const ValueKey('fab-all-activities'),
        heroTag: 'fab_all_activities',
        tooltip: 'Toutes les activités',
        backgroundColor: const Color(0xFF3FC7A0),
        foregroundColor: const Color(0xFF0D1A12),
        onPressed: onTap,
        child: const Icon(Icons.play_arrow_rounded),
      );
}

/// Le petit bouton de l'onglet Routines seulement : toutes les routines, les faites aussi.
class AllRoutinesButton extends StatelessWidget {
  final VoidCallback onTap;
  const AllRoutinesButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => FloatingActionButton.small(
        key: const ValueKey('fab-all-routines'),
        heroTag: 'fab_all_routines',
        tooltip: 'Toutes les routines',
        backgroundColor: kRoutineAccent,
        foregroundColor: const Color(0xFF2B1608),
        onPressed: onTap,
        child: const Icon(Icons.format_list_bulleted_rounded),
      );
}

/// Ce qui tourne, en haut de chaque onglet : le nom, le temps, et un ■ qui l'arrête.
class RunningBand extends StatefulWidget {
  final String name;
  final DateTime? since;

  /// Fin d'un minuteur : tant qu'elle n'est pas passée, la bande dit le temps qui reste, avec un petit minuteur.
  final DateTime? endsAt;
  final VoidCallback onStop;

  /// Couleur du domaine de l'activité.
  final Color? color;
  const RunningBand({super.key, required this.name, required this.since, this.endsAt, required this.onStop, this.color});

  @override
  State<RunningBand> createState() => _RunningBandState();
}

class _RunningBandState extends State<RunningBand> {
  late final Timer _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  static String _clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final s = d.isNegative ? Duration.zero : d;
    return s.inHours > 0 ? '${s.inHours}:${two(s.inMinutes % 60)}:${two(s.inSeconds % 60)}' : '${two(s.inMinutes)}:${two(s.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final left = widget.endsAt?.difference(now);
    final counting = left != null && left > Duration.zero;
    final shown = counting ? left : (widget.since == null ? null : now.difference(widget.since!));
    final c = widget.color ?? cs.primary;
    return Container(
      color: c.withValues(alpha: .18),
      padding: const EdgeInsets.only(left: 16),
      child: Row(children: [
        Icon(Icons.circle, size: 8, color: c),
        const SizedBox(width: 10),
        Expanded(
          child: Text(widget.name,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: cs.onSurface)),
        ),
        if (shown != null) ...[
          const SizedBox(width: 8),
          if (counting) ...[Icon(Icons.timer_outlined, size: 15, color: cs.onSurface), const SizedBox(width: 3)],
          Text(_clock(shown),
              style: TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w800, color: cs.onSurface, fontFeatures: const [FontFeature.tabularFigures()])),
        ],
        // Toute la hauteur de la bande est touchable, pas seulement le carré.
        IconButton(
          key: const ValueKey('band-stop-activity'),
          tooltip: 'Arrêter ${widget.name}',
          onPressed: widget.onStop,
          icon: Icon(Icons.stop_rounded, color: cs.error),
        ),
      ]),
    );
  }
}

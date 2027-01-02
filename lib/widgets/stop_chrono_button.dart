import 'dart:async';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';

/// Le seul bouton flottant de l'app (2027-01-02) : pendant un chrono, son activité, son temps, et un tap l'arrête.
class StopChronoButton extends StatefulWidget {
  final String name;
  final DateTime? since;
  final VoidCallback onStop;
  const StopChronoButton({super.key, required this.name, required this.since, required this.onStop});

  @override
  State<StopChronoButton> createState() => _StopChronoButtonState();
}

class _StopChronoButtonState extends State<StopChronoButton> {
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
    return Semantics(
      button: true,
      label: 'Arrêter ${widget.name}',
      excludeSemantics: true,
      onTap: widget.onStop,
      child: FloatingActionButton.extended(
        key: const ValueKey('fab-stop-activity'),
        heroTag: 'fab_stop_activity',
        backgroundColor: cs.error,
        foregroundColor: cs.onError,
        onPressed: widget.onStop,
        icon: const Icon(Icons.stop_rounded),
        label: Row(mainAxisSize: MainAxisSize.min, children: [
          // Un nom long se coupe, le temps reste entier.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .42),
            child: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: kAppFont, fontWeight: FontWeight.w700)),
          ),
          if (widget.since != null) ...[
            const SizedBox(width: 8),
            Text(_clock(DateTime.now().difference(widget.since!)),
                style: TextStyle(fontFamily: kAppFont, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ]),
      ),
    );
  }
}

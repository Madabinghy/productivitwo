import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:productivitwo_v1/catalog/activity_scenes.dart';
import 'package:productivitwo_v1/utils/activity_cards.dart';
import 'package:productivitwo_v1/widgets/udarnik_view.dart' show showBigCard;
import 'package:productivitwo_v1/widgets/weld.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

const _frames = [Color(0xFF3A4D43), Color(0xFFD9924F), Color(0xFFD3DEE6), Color(0xFFFFD257)];
const _gold = Color(0xFFFFD257);

/// La carte d'une activité : elle se soude en direct pendant son chrono.
class ActivityCardView extends StatefulWidget {
  final ActivityCard card;
  final double width;
  const ActivityCardView({super.key, required this.card, required this.width});

  @override
  State<ActivityCardView> createState() => _ActivityCardViewState();
}

class _ActivityCardViewState extends State<ActivityCardView> with SingleTickerProviderStateMixin {
  final _beat = ValueNotifier(0);
  late final Ticker _loop = createTicker((_) => _beat.value++);

  @override
  void dispose() {
    _loop.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    final live = c.since != null && c.hoursAt(DateTime.now()) < kActivityStages.last && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (live != _loop.isActive) live ? _loop.start() : _loop.stop();
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(widget.width, widget.width * 1.4),
        painter: _Painter(
          art: WeldPieces.of(kActivityScenes[c.drawing])!,
          at: () => c.hoursAt(DateTime.now()),
          arc: () => live ? weldArc(reflectBeats()) : 0,
          repaint: Listenable.merge([_beat, WeldPieces.ready]),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  final WeldPieces art;
  final double Function() at, arc;
  _Painter({required this.art, required this.at, required this.arc, required Listenable repaint}) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final hours = at(), won = activityStagesWon(hours);
    final box = RRect.fromRectAndRadius(const Rect.fromLTWH(3, 3, 94, 134), const Radius.circular(10));
    canvas.drawRRect(
        box,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(50, 66), 78, [
            Color.lerp(const Color(0xFF1B2B23), const Color(0xFF2C4A3C), math.min(1, hours / kActivityStages.first))!,
            const Color(0xFF101A15)
          ]));
    canvas.save();
    canvas.clipRRect(box);
    if (won == 0) {
      // Le sujet seul, agrandi.
      final b = art.base!, k = .88 / b.k;
      canvas
        ..translate(6 - b.x * k, 26 - b.y * k)
        ..scale(k);
    } else if (won == 1) {
      canvas
        ..translate(-3, -8)
        ..scale(1.06);
    }
    paintWeldPieces(canvas, art, activityPiecesAt(hours), force: arc(), big: size.width > 140);
    canvas.restore();
    canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = won > 0 ? 4 : 2.6
          ..color = _frames[won]);
  }

  @override
  bool shouldRepaint(covariant _Painter o) => true;
}

Future<void> showActivityCard(BuildContext context, ActivityCard c, {VoidCallback? onAll}) {
  final h = c.hoursAt(DateTime.now());
  return showBigCard(context, ActivityCardView(card: c, width: 300), c.name, '${activityCount(h)} · ${activityNext(h).toLowerCase()}', key: const Key('activity-card-big'), action: onAll == null ? null : ('Toutes mes cartes', onAll));
}

/// Dans la fiche d'une activité : la carte et ce qu'il lui reste.
class ActivityCardRow extends StatelessWidget {
  final ActivityCard card;
  const ActivityCardRow({super.key, required this.card});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, h = card.hoursAt(DateTime.now());
    return InkWell(
      key: const Key('activity-card-row'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => showActivityCard(context, card),
      child: Row(children: [
        ActivityCardView(card: card, width: 112),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(activityCount(h), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: cs.onSurface)),
            const SizedBox(height: 2),
            Text(activityNext(h), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: activityStagesWon(h) == kActivityStages.length ? _gold : cs.onSurface.withValues(alpha: .75))),
            const SizedBox(height: 8),
            Text(card.since != null && activityStagesWon(h) < kActivityStages.length ? 'Ton chrono la soude en ce moment.' : 'Chaque heure de chrono la soude, rien ne se perd.',
                style: TextStyle(fontSize: 13, height: 1.3, color: cs.onSurface.withValues(alpha: .6))),
          ]),
        ),
      ]),
    );
  }
}

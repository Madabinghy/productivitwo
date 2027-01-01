import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/catalog/udarnik_drawing.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/widgets/weld_card.dart';

const _gold = Color(0xFFFFB45C);

/// L'Udarnik des rangs (maquette validée 2027-01-01) : un rang = une pièce, des bottes au regard. Il suit le rang, donc une
/// pièce peut repartir. Rien n'annonce la suite, et il s'appelle « Qui est-ce ? » tant que le rang 25 n'a pas été atteint.
String udarnikTitle(int? top) => rankUnlocked(kRankMax, top) ? 'L’Udarnik' : 'Qui est-ce ?';
String udarnikPieces(int level) => '$level ${level > 1 ? 'pièces' : 'pièce'} sur $kRankMax';

/// Le dessin avec [level] pièces. [from] plus petit = les pièces gagnées depuis se soudent sous les yeux.
class UdarnikView extends StatefulWidget {
  final int level;
  final int? from;
  final double width;
  const UdarnikView({super.key, required this.level, this.from, required this.width});

  @override
  State<UdarnikView> createState() => _UdarnikViewState();
}

class _UdarnikViewState extends State<UdarnikView> with SingleTickerProviderStateMixin {
  late final int _from = math.min(widget.from ?? widget.level, widget.level);
  late final _weld = AnimationController(vsync: this, duration: Duration(milliseconds: 2600 * math.min(3, math.max(1, widget.level - _from))), value: 1);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || _from == widget.level) return;
    _started = true;
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _weld.forward(from: 0);
  }

  @override
  void dispose() {
    _weld.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.width, widget.width * 1.4),
          painter: _UdarnikPainter(() => widget.level - (widget.level - _from) * (1 - _weld.value), () => _weld.isAnimating ? 1 : 0, _weld),
        ),
      );
}

class _UdarnikPainter extends CustomPainter {
  final double Function() at, arc;
  _UdarnikPainter(this.at, this.arc, Listenable repaint) : super(repaint: Listenable.merge([repaint, WeldPieces.ready]));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final v = at(), done = v >= kRankMax;
    final box = RRect.fromRectAndRadius(const Rect.fromLTWH(2, 2, 96, 136), const Radius.circular(9));
    canvas.drawRRect(box, Paint()..shader = ui.Gradient.radial(const Offset(50, 56), 92, const [Color(0xFF4A1512), Color(0xFF17100E)]));
    canvas.save();
    canvas.clipRRect(box);
    canvas.translate(4, 8);
    canvas.scale(.92);
    paintWeldPieces(canvas, WeldPieces.of(kUdarnikDrawing)!, v, force: arc(), big: size.width > 140, plan: false);
    canvas.restore();
    canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = done ? 3.4 : 1.6
          ..color = done ? _gold : const Color(0xFF6B3A2C));
  }

  @override
  bool shouldRepaint(covariant _UdarnikPainter o) => true;
}

/// Sa place en tête de l'atelier.
class UdarnikRow extends StatelessWidget {
  final HoursRank rank;
  final int? top;

  /// Le minimum : le rang ne bouge plus.
  final bool frozen;
  const UdarnikRow({super.key, required this.rank, this.top, this.frozen = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, n = rank.level;
    final next = frozen
        ? 'Figé pendant Le minimum.'
        : rank.isMax
            ? 'Il est entier.'
            : 'Encore ${spanExact(rank.toNextMin)} actives pour la pièce ${n + 1}.';
    return Material(
      color: cs.onSurface.withValues(alpha: .06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const Key('workshop-udarnik'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => showBigCard(context, UdarnikView(level: n, width: 270), udarnikTitle(top), udarnikPieces(n)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            UdarnikView(level: n, width: 104),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(udarnikTitle(top), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface)),
                const SizedBox(height: 2),
                Text(udarnikPieces(n), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _gold)),
                const SizedBox(height: 8),
                Text('Un rang = une pièce. $next', style: TextStyle(fontSize: 13, height: 1.35, color: cs.onSurface.withValues(alpha: .65))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Un rang gagné : sa pièce se soude, le nom du rang dessous. Toucher n'importe où ferme.
Future<void> showRankPiece(BuildContext context, {required int from, required int to, required String line, int? top, VoidCallback? onSee}) => showBigCard(
      context,
      UdarnikView(level: to, from: from, width: 250),
      line,
      'Rang $to · ${udarnikPieces(to)}',
      key: const Key('rank-change'),
      action: onSee == null ? null : ('Voir mes 7 jours', onSee),
    );

/// Un dessin en grand sur fond sombre, son nom et une ligne ; toucher l'écran = fermer.
/// Sans [title], [face] porte déjà son texte.
Future<void> showBigCard(BuildContext context, Widget face, String? title, String line, {Key key = const Key('workshop-big'), (String, VoidCallback)? action}) => showDialog<void>(
      context: context,
      barrierColor: const Color(0xE6060B09),
      builder: (ctx) => GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(ctx).pop(),
        child: SafeArea(
          child: Center(
            child: Material(
              color: Colors.transparent,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  face,
                  if (title != null) ...[
                    const SizedBox(height: 16),
                    SizedBox(width: 310, child: Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white))),
                    const SizedBox(height: 4),
                    Text(line, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _gold)),
                  ],
                  if (action != null) ...[
                    const SizedBox(height: 14),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, textStyle: TextStyle(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w700)),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        action.$2();
                      },
                      child: Text(action.$1),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:path_parsing/path_parsing.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/weld.dart';

class _PathProxy extends PathProxy {
  final Path path;
  _PathProxy(this.path);
  @override
  void close() => path.close();
  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) => path.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

/// Un morceau du dessin : son tracé, sa couleur de soudure, et ce qui se remplit quand la carte est finie.
class WeldShape {
  final Path path;
  final Color color;
  final Color? fill;
  final double length;
  WeldShape(this.path, this.color, this.fill) : length = path.computeMetrics().fold(0.0, (s, m) => s + m.length);
}

const _flame = '<path d="M52 8c5 17 25 25 25 49a27 27 0 0 1-54 0c0-12 7-19 12-27 3 7 7 10 11 11 5-11 1-22 6-33z" fill="#FF9A4A"/>'
    '<path d="M50 52c3 8 11 12 11 21a11 11 0 0 1-22 0c0-9 8-13 11-21z" fill="#FFD98A"/>';

final _cache = <String, List<WeldShape>>{};

/// Les dessins du catalogue (chemins, ronds, ovales, rectangles sur 100 × 100) en tracés à souder, dans leur ordre. Une forme
/// illisible est passée.
List<WeldShape> weldShapes(String? svg) => _cache.putIfAbsent(svg ?? _flame, () {
      final out = <WeldShape>[];
      for (final m in RegExp(r'<(path|circle|ellipse|rect)\s([^>]*)>').allMatches(svg ?? _flame)) {
        final at = {for (final a in RegExp(r'([\w-]+)="([^"]*)"').allMatches(m[2]!)) a[1]!: a[2]!};
        double n(String k) => double.tryParse(at[k] ?? '') ?? 0;
        Color? color(String k) {
          final v = int.tryParse((at[k] ?? '').replaceFirst('#', ''), radix: 16);
          return v == null || at[k]!.length != 7 ? null : Color(0xFF000000 | v);
        }

        var p = Path();
        try {
          switch (m[1]) {
            case 'path':
              writeSvgPathDataToPath(at['d'], _PathProxy(p));
            case 'rect':
              p.addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(n('x'), n('y'), n('width'), n('height')), Radius.circular(n('rx'))));
            default:
              final rx = m[1] == 'circle' ? n('r') : n('rx'), ry = m[1] == 'circle' ? n('r') : n('ry');
              p.addOval(Rect.fromCenter(center: Offset(n('cx'), n('cy')), width: rx * 2, height: ry * 2));
          }
        } catch (_) {
          continue;
        }
        final rot = RegExp(r'rotate\(([-\d.]+)[ ,]+([-\d.]+)[ ,]+([-\d.]+)\)').firstMatch(at['transform'] ?? '');
        if (rot != null) {
          final x = double.parse(rot[2]!), y = double.parse(rot[3]!);
          p = p.transform((Matrix4.translationValues(x, y, 0)
                ..rotateZ(double.parse(rot[1]!) * math.pi / 180)
                ..multiply(Matrix4.translationValues(-x, -y, 0)))
              .storage);
        }
        final fill = color('fill');
        var c = color('stroke') ?? fill ?? const Color(0xFFFFD98A);
        // Un détail sombre (le pare-brise, le fond d'un hublot) resterait invisible une fois soudé.
        if (c.computeLuminance() < .2) c = Color.lerp(c, Colors.white, .45)!;
        final s = WeldShape(p, c, fill);
        if (s.length > 0) out.add(s);
      }
      return out;
    });

/// La carte : son cadre, le plan en pointillé, ce qui est soudé ([at], de 0 à 1) et, pendant la soudure ([arc] > 0), le métal
/// qui rougit, le point lumineux et ses étincelles.
class WeldCardPainter extends CustomPainter {
  final WeldCard card;
  final double Function() at;
  final double Function() arc;
  WeldCardPainter({required this.card, required this.at, required this.arc, super.repaint});

  @override
  void paint(Canvas canvas, Size size) {
    final z = size.width / 100;
    canvas.scale(z);
    final full = at().clamp(0.0, 1.0), done = full >= 1;
    final box = RRect.fromRectAndRadius(const Rect.fromLTWH(3, 3, 94, 134), const Radius.circular(10));
    canvas.drawRRect(
        box,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(50, 66), 78,
              [Color.lerp(const Color(0xFF101A15), Color(card.art?.bg ?? 0xFF5A3018), .35 + .65 * full)!, const Color(0xFF101A15)]));
    canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = done ? 4 : 2.6
          ..color = done ? const Color(0xFFD9924F) : const Color(0xFF3A4D43));

    canvas.save();
    canvas.translate(9, 29);
    canvas.scale(.82);
    final shapes = weldShapes(card.art?.svg);
    final total = shapes.fold(0.0, (s, x) => s + x.length);
    final reach = total * full, force = arc();
    Paint line(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w
      ..color = c;
    final hot = total * .05;
    Offset? tip;
    var s = 0.0;
    for (final shape in shapes) {
      if (done && shape.fill != null) canvas.drawPath(shape.path, Paint()..color = shape.fill!);
      for (final m in shape.path.computeMetrics()) {
        final to = reach - s;
        if (to < m.length) {
          for (var d = math.max(0.0, to); d < m.length; d += 6) {
            canvas.drawPath(m.extractPath(d, math.min(m.length, d + 2.4)), line(const Color(0x66D6E8DE), 1.6));
          }
        }
        if (to > 0) {
          canvas.drawPath(m.extractPath(0, math.min(to, m.length)), line(shape.color, 4.6));
          if (force > 0 && to - hot < m.length) {
            const n = 8;
            for (var i = 0; i < n; i++) {
              final a = to - hot * (i + 1) / n, b = to - hot * i / n, q = 1 - i / n;
              if (b <= 0 || a >= m.length) continue;
              canvas.drawPath(m.extractPath(math.max(0, a), math.min(b, m.length)),
                  line(Color.fromRGBO(255, (110 + 135 * q * q).round(), (20 + 210 * q * q * q).round(), q), 5.6));
            }
          }
        }
        if (tip == null && to >= 0 && to <= m.length) tip = m.getTangentForOffset(to)?.position;
        s += m.length;
      }
    }
    if (tip != null && force > 0) _sparks(canvas, tip, force);
    canvas.restore();
  }

  void _sparks(Canvas canvas, Offset tip, double force) {
    // Chaque étincelle naît à une heure fixe de l'horloge des images : rien à retenir d'une image à l'autre.
    const gap = 22;
    final ms = SchedulerBinding.instance.currentSystemFrameTimeStamp.inMilliseconds;
    for (var k = ms ~/ gap - 24; k <= ms ~/ gap; k++) {
      final r = math.Random(k), life = .2 + r.nextDouble() * .32, age = (ms - k * gap) / 1000;
      if (age < 0 || age >= life) continue;
      final q = 1 - age / life, a = r.nextDouble() * 2 * math.pi, speed = 30 + r.nextDouble() * 70;
      final v = Offset(math.cos(a) * speed, math.sin(a) * speed - 20);
      final p = tip + v * age + Offset(0, 130 * age * age);
      canvas.drawLine(
          p,
          p - (v + Offset(0, 260 * age)) * .05,
          Paint()
            ..color = Color.fromRGBO(255, (120 + 130 * q).round(), (40 + 190 * q * q).round(), q * force)
            ..strokeWidth = 1 + 1.4 * q
            ..strokeCap = StrokeCap.round
            ..blendMode = BlendMode.plus);
    }
    for (final (size, c, a) in const [(20.0, Color(0xFFFF9632), .45), (10.0, Color(0xFFFFD68C), .85), (4.5, Colors.white, 1.0)]) {
      canvas.drawCircle(
          tip,
          size,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(tip, size, [c.withValues(alpha: a * force), c.withValues(alpha: 0)]));
    }
  }

  @override
  bool shouldRepaint(covariant WeldCardPainter o) => true;
}

/// La tuile BADGES d'Aujourd'hui (maquette validée 2027-01-01) : la carte de routine en cours de soudure. Une seule carte se
/// soude à la fois. Un jour qui vient d'être tenu se soude sous les yeux, au retour d'une feuille s'il le faut ; pendant le
/// chrono de l'activité liée, le point avance sur le trait du jour, au rythme du reflet des barres.
class WeldCardTile extends StatefulWidget {
  final List<WeldCard> cards;

  /// L'activité chronométrée et le début de son chrono.
  final String? runningId;
  final DateTime? runningSince;

  /// Ce que disait la tuile : « 3 séries à sauver » (en ambre) ou le nombre de cartes.
  final String note;
  final bool warn;
  final VoidCallback? onTap;
  const WeldCardTile({super.key, required this.cards, this.runningId, this.runningSince, required this.note, this.warn = false, this.onTap});

  @override
  State<WeldCardTile> createState() => _WeldCardTileState();
}

class _WeldCardTileState extends State<WeldCardTile> with TickerProviderStateMixin {
  late final _gain = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600), value: 1);
  final _beat = ValueNotifier(0);
  late final Ticker _loop = createTicker((_) => _beat.value++);

  /// La carte qui vient de gagner son trait : elle reste affichée, le temps de le voir.
  String? _held;
  bool _waiting = false;

  @override
  void didUpdateWidget(WeldCardTile old) {
    super.didUpdateWidget(old);
    final before = {for (final c in old.cards) c.id: c};
    for (final c in widget.cards) {
      final b = before[c.id];
      if (b == null || b.today || !c.today || c.heldDays != b.heldDays + 1) continue;
      _held = c.id;
      _waiting = true;
    }
    _play();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _play();
  }

  /// Le nouveau trait attend que la tuile soit visible (une feuille par-dessus, comme la lunette du Sniper).
  void _play() {
    if (!_waiting || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _waiting = false;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _gain.forward(from: 0);
  }

  @override
  void dispose() {
    _gain.dispose();
    _loop.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = pickWeldCard(widget.cards, runningId: widget.runningId, heldId: _held);
    if (c == null) return const SizedBox.shrink();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final live = widget.runningId != null && c.linkedId == widget.runningId && !c.today;
    if (live && !still) {
      if (!_loop.isActive) _loop.start();
    } else if (_loop.isActive) {
      _loop.stop();
    }
    double at() {
      if (live) {
        final min = DateTime.now().difference(widget.runningSince ?? DateTime.now()).inSeconds / 60;
        return (c.done + (min / (c.onceMin ?? 20)).clamp(.06, .92)) / kWeldStrokes;
      }
      final gained = c.id == _held && c.today;
      if (!gained) return c.done / kWeldStrokes;
      return (c.done - (_waiting ? 1 : 1 - Curves.easeInOut.transform(_gain.value))) / kWeldStrokes;
    }

    double arc() => live ? (still ? 0 : weldArc(reflectBeats())) : (c.id == _held && _gain.isAnimating ? 1 : 0);
    String nth(int n) => n == 1 ? '1er' : '${n}e';
    final state = live
        ? 'le ${nth(c.done + 1)} se soude'
        : c.finished
            ? 'carte finie'
            : c.today
                ? 'un trait de plus'
                : 'le ${nth(c.done + 1)} t’attend';
    return Semantics(
      button: true,
      label: 'Badges · ${c.name}, ${c.done} traits sur $kWeldStrokes, $state · ${widget.note}',
      excludeSemantics: true,
      child: Material(
        color: kBSurface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const Key('weld-tile'),
          borderRadius: BorderRadius.circular(14),
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBLine)),
            child: Row(children: [
              RepaintBoundary(
                child: CustomPaint(
                  size: const Size(66, 92.4),
                  painter: WeldCardPainter(card: c, at: at, arc: arc, repaint: Listenable.merge([_gain, _beat])),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.15, fontWeight: FontWeight.w800, color: kBText)),
                  const SizedBox(height: 3),
                  Text('${c.done} sur $kWeldStrokes',
                      key: const Key('weld-count'), maxLines: 1, style: const TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w800, color: Color(0xFFFFB45C))),
                  Text(state, maxLines: 2, style: const TextStyle(fontSize: 11, height: 1.2, color: kBText3)),
                  const SizedBox(height: 4),
                  Text(widget.note,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w700, color: widget.warn ? kBAttention : kBText4)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

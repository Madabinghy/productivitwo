import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path_parsing/path_parsing.dart';
import 'package:productivitwo_v1/catalog/routine_scenes.dart';
import 'package:productivitwo_v1/utils/activity_cards.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/widgets/activity_card_view.dart';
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

final _attr = RegExp(r'([\w-]+)="([^"]*)"');
Map<String, String> _attrs(String s) => {for (final a in _attr.allMatches(s)) a[1]!: a[2]!};

/// `rotate`, `translate` et `scale`, dans l'ordre écrit.
Matrix4 _matrix(String? transform) {
  final out = Matrix4.identity();
  for (final m in RegExp(r'(\w+)\(([^)]*)\)').allMatches(transform ?? '')) {
    final v = [for (final x in m[2]!.trim().split(RegExp(r'[\s,]+'))) double.tryParse(x) ?? 0];
    final x = v.length > 1 ? v[1] : 0.0;
    switch (m[1]) {
      case 'translate':
        out.multiply(Matrix4.translationValues(v[0], x, 0));
      case 'scale':
        out.multiply(Matrix4.diagonal3Values(v[0], v.length > 1 ? x : v[0], 1));
      case 'rotate':
        final y = v.length > 2 ? v[2] : 0.0;
        out
          ..multiply(Matrix4.translationValues(x, y, 0))
          ..rotateZ(v[0] * math.pi / 180)
          ..multiply(Matrix4.translationValues(-x, -y, 0));
    }
  }
  return out;
}

/// Le tracé d'une forme (chemin, rond, ovale, rectangle), sa transformation comprise ; null = illisible.
Path? _shapePath(String tag, Map<String, String> at) {
  double n(String k) => double.tryParse(at[k] ?? '') ?? 0;
  final p = Path();
  try {
    switch (tag) {
      case 'path':
        writeSvgPathDataToPath(at['d'], _PathProxy(p));
      case 'rect':
        p.addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(n('x'), n('y'), n('width'), n('height')), Radius.circular(n('rx'))));
      default:
        final rx = tag == 'circle' ? n('r') : n('rx'), ry = tag == 'circle' ? n('r') : n('ry');
        p.addOval(Rect.fromCenter(center: Offset(n('cx'), n('cy')), width: rx * 2, height: ry * 2));
    }
  } catch (_) {
    return null;
  }
  return at['transform'] == null ? p : p.transform(_matrix(at['transform']).storage);
}

/// Un dessin fait de traits (la flamme, un ancien dessin du serveur) en tracés à souder, dans leur ordre. Une forme illisible
/// est passée.
List<WeldShape> weldShapes(String? svg) => _cache.putIfAbsent(svg ?? _flame, () {
      final out = <WeldShape>[];
      for (final m in RegExp(r'<(path|circle|ellipse|rect)\s([^>]*)>').allMatches(svg ?? _flame)) {
        final at = _attrs(m[2]!);
        Color? color(String k) {
          final v = int.tryParse((at[k] ?? '').replaceFirst('#', ''), radix: 16);
          return v == null || at[k]!.length != 7 ? null : Color(0xFF000000 | v);
        }

        final p = _shapePath(m[1]!, at);
        if (p == null) continue;
        final fill = color('fill');
        var c = color('stroke') ?? fill ?? const Color(0xFFFFD98A);
        // Un détail sombre (le pare-brise, le fond d'un hublot) resterait invisible une fois soudé.
        if (c.computeLuminance() < .2) c = Color.lerp(c, Colors.white, .45)!;
        final s = WeldShape(p, c, fill);
        if (s.length > 0) out.add(s);
      }
      return out;
    });

const _kPlan = Color(0x52D6E8DE);

Path _dashed(Iterable<Path> paths) {
  final out = Path();
  for (final m in paths.expand((p) => p.computeMetrics())) {
    for (var d = 0.0; d < m.length; d += 4.4) {
      out.addPath(m.extractPath(d, math.min(m.length, d + 2)), Offset.zero);
    }
  }
  return out;
}

/// Un dessin découpé en pièces (`<g data-j="1">` …) : 23 pour la scène d'une routine, 25 pour l'Udarnik des rangs.
class WeldPieces {
  final String _head;
  final List<(int, String)> _groups;

  /// Hauteur du dessin pour 100 de large.
  final double height;
  final int count;

  /// Place du sujet dans une scène : décalage et échelle de son dessin de 100 × 100.
  final ({double x, double y, double k})? base;

  final _lines = <int, List<Path>>{}, _plans = <int, Path>{};

  /// Les contours à souder (`data-weld`) de la pièce [n], dans l'ordre ; lus à la demande.
  List<Path> contours(int n) => _lines.putIfAbsent(n, () => [for (final (j, xml) in _groups) if (j == n) ..._contours(xml)]);

  /// Les mêmes en pointillé : le plan de la pièce à venir.
  Path plan(int n) => _plans.putIfAbsent(n, () => _dashed(contours(n)));
  WeldPieces._(this._head, this._groups, this.height, this.count, this.base);

  static final _all = <String, WeldPieces?>{};

  /// null = un dessin sans pièces, soudé trait par trait.
  static WeldPieces? of(String? svg) => svg == null ? null : _all.putIfAbsent(svg, () => _parse(svg));

  static WeldPieces? _parse(String svg) {
    final cuts = [for (final m in RegExp(r'<g data-j="(\d+)">').allMatches(svg)) (m.start, int.parse(m[1]!))];
    if (cuts.isEmpty) return null;
    final end = svg.lastIndexOf('</svg>');
    final groups = [
      for (var i = 0; i < cuts.length; i++) (cuts[i].$2, svg.substring(cuts[i].$1, i + 1 < cuts.length ? cuts[i + 1].$1 : end)),
    ];
    final count = cuts.fold(0, (m, c) => math.max(m, c.$2));
    final height = double.tryParse(RegExp(r'viewBox="0 0 100 (\d+)"').firstMatch(svg)?[1] ?? '') ?? 100;
    final at = [for (final x in (RegExp(r'data-base="([^"]+)"').firstMatch(svg)?[1] ?? '').split(' ')) double.tryParse(x)].nonNulls.toList();
    return WeldPieces._(svg.substring(0, cuts.first.$1), groups, height, count, at.length == 3 ? (x: at[0], y: at[1], k: at[2]) : null);
  }

  static List<Path> _contours(String xml) {
    final out = <Path>[], stack = [Matrix4.identity()];
    for (final m in RegExp(r'<(/g|g|path|circle|ellipse|rect)\b([^>]*)>').allMatches(xml)) {
      final at = _attrs(m[2]!);
      switch (m[1]!) {
        case 'g':
          stack.add(stack.last.multiplied(_matrix(at['transform'])));
        case '/g':
          if (stack.length > 1) stack.removeLast();
        default:
          if (at['data-weld'] == null) continue;
          final p = _shapePath(m[1]!, at);
          if (p != null) out.add(p.transform(stack.last.storage));
      }
    }
    return out;
  }

  /// Le dessin quand [n] pièces sont posées ; à partir de [from], celles-là seules.
  String svgUpTo(int n, [int from = 1]) => '$_head${[for (final (j, xml) in _groups) if (j >= from && j <= n) xml].join()}</svg>';

  // En petit, tout l'atelier tient en mémoire (360 Ko l'image) ; en grand, une seule carte à la fois.
  static const _small = 256, _big = 1024;
  static final _images = {_small: <(WeldPieces, int, int), ui.Image?>{}, _big: <(WeldPieces, int, int), ui.Image?>{}};

  /// Prévient les cartes à l'écran qu'une image est prête.
  static final ready = ValueNotifier(0);

  /// Les [n] premières pièces en couleurs, prêtes à poser sur la carte ; null tant que l'image se prépare.
  ui.Image? image(int n, {bool big = false, int from = 1}) {
    final key = (this, n, from), px = big ? _big : _small, cache = _images[px]!;
    if (cache.containsKey(key)) return cache[key];
    if (cache.length >= (big ? 6 : 90)) cache.remove(cache.keys.first);
    cache[key] = null;
    _bake(n, px, from).then((img) {
      if (!cache.containsKey(key)) return;
      cache[key] = img;
      ready.value++;
    }, onError: (_) {});
    return null;
  }

  Future<ui.Image> _bake(int n, int px, int from) async {
    final info = await vg.loadPicture(SvgStringLoader(svgUpTo(n, from)), null);
    final rec = ui.PictureRecorder();
    Canvas(rec)
      ..scale(px / 100)
      ..drawPicture(info.picture);
    final pic = rec.endRecording();
    final img = await pic.toImage(px, (px * height / 100).round());
    pic.dispose();
    info.picture.dispose();
    return img;
  }
}

Paint _line(Color c, double w) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = w
  ..color = c;

/// La queue de soudure derrière le point, du blanc au rouge.
Color _hot(double q) => Color.fromRGBO(255, (110 + 135 * q * q).round(), (20 + 210 * q * q * q).round(), q);

/// Ce qui a déjà été dessiné une fois : éteint, comme du métal froid. Chaque jour tenu en rallume une pièce.
const _kCold = ColorFilter.matrix([.17, .28, .05, 0, 14, .14, .33, .05, 0, 20, .14, .28, .10, 0, 20, 0, 0, 0, .62, 0]);

/// Pièce par pièce : le contour de la prochaine en pointillé fin (jamais les suivantes : la carte ne se devine pas), celui de la pièce du jour qui se soude, puis ses couleurs.
/// [v] = pièces posées ; sans [plan], même la prochaine reste cachée. [known] = pièces déjà dessinées une fois : elles restent visibles, éteintes.
void paintWeldPieces(Canvas canvas, WeldPieces art, double v, {double force = 0, bool big = false, bool plan = true, int known = 0}) {
  final n = math.min(art.count, (v + 1e-6).floor()), frac = math.max(0.0, v - n);
  final cool = ((frac - kPieceTrace) / (1 - kPieceTrace)).clamp(0.0, 1.0);
  void image(int k, double alpha) {
    final img = k == 0 ? null : art.image(k, big: big);
    if (img == null || alpha <= 0) return;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(0, 0, 100, art.height),
        Paint()..color = Color.fromRGBO(0, 0, 0, alpha)..filterQuality = FilterQuality.medium);
  }

  final old = math.min(known, art.count);
  void cold(int from, double alpha) {
    final img = from > old ? null : art.image(old, big: big, from: from);
    if (img == null || alpha <= 0) return;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(0, 0, 100, art.height),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, alpha)
          ..colorFilter = _kCold
          ..filterQuality = FilterQuality.medium);
  }

  image(n, 1);
  // La suite se prépare pendant que le contour se soude.
  if (force > 0 && n < art.count) art.image(n + 1, big: big);
  if (n >= art.count) return;
  image(n + 1, cool);
  cold(n + 1, 1 - cool);
  if (force > 0 || cool > 0) cold(n + 2, cool);

  if (frac <= 0) {
    if (plan) canvas.drawPath(art.plan(n + 1), _line(_kPlan, 1.1));
    return;
  }

  final metrics = [for (final p in art.contours(n + 1)) ...p.computeMetrics()];
  final total = metrics.fold(0.0, (s, m) => s + m.length), reach = total * math.min(1.0, frac / kPieceTrace), hot = math.min(40.0, total * .3);
  Offset? tip;
  var s = 0.0;
  for (final m in metrics) {
    final to = reach - s;
    if (plan && to < m.length) canvas.drawPath(_dashed([m.extractPath(math.max(0, to), m.length)]), _line(_kPlan, 1.1));
    if (to > 0) {
      canvas.drawPath(m.extractPath(0, math.min(to, m.length)), _line(Color.lerp(const Color(0xFFFFC98A), const Color(0x00FF7A2A), cool)!, 2.6));
      if (force > 0 && cool <= 0 && to - hot < m.length) {
        const parts = 8;
        for (var i = 0; i < parts; i++) {
          final a = to - hot * (i + 1) / parts, b = to - hot * i / parts;
          if (b <= 0 || a >= m.length) continue;
          canvas.drawPath(m.extractPath(math.max(0, a), math.min(b, m.length)), _line(_hot(1 - i / parts), 3.6));
        }
      }
    }
    if (tip == null && to >= 0 && to <= m.length) tip = m.getTangentForOffset(to)?.position;
    s += m.length;
  }
  if (tip != null && force > 0 && cool <= 0) _sparks(canvas, tip, force);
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

/// Fer, cuivre, argent, or : un cadre par palier atteint.
const _kFrames = [Color(0xFF3A4D43), Color(0xFF7D8C99), Color(0xFFD9924F), Color(0xFFD3DEE6), Color(0xFFFFD257)];
const kWeldFrameNames = ['', 'cadre fer', 'cadre cuivre', 'cadre argent', 'cadre or'];

/// La carte : son cadre, la prochaine pièce en pointillé, ce qui est soudé après [at] jours d'affilée et, pendant la soudure ([arc] > 0), le
/// métal qui rougit, le point lumineux et ses étincelles. La vue s'éloigne à chaque palier.
class WeldCardPainter extends CustomPainter {
  final WeldCard card;
  final double Function() at;
  final double Function() arc;
  WeldCardPainter({required this.card, required this.at, required this.arc, Listenable? repaint})
      : super(repaint: Listenable.merge([repaint, WeldPieces.ready]));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final days = math.max(0.0, at()), won = kWeldStages.where((d) => days >= d || card.record >= d).length, stage = card.stage;
    final box = RRect.fromRectAndRadius(const Rect.fromLTWH(3, 3, 94, 134), const Radius.circular(10));
    canvas.drawRRect(
        box,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(50, 66), 78, [
            Color.lerp(const Color(0xFF101A15), Color(card.art?.bg ?? 0xFF5A3018), .35 + .65 * math.min(1, days / kWeldStages[stage]))!,
            const Color(0xFF101A15)
          ]));
    canvas.save();
    if (stage == 0) {
      canvas
        ..translate(6, 26)
        ..scale(.88);
      _strokes(canvas, math.min(1, days / kWeldStages.first), known: card.record);
    } else {
      canvas.clipRRect(box);
      _scene(canvas, days, stage, size.width > 140);
    }
    canvas.restore();
    canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = won > 0 ? 4 : 2.6
          ..color = _kFrames[won]);
  }

  void _scene(Canvas canvas, double days, int stage, bool big) {
    final art = WeldPieces.of(kRoutineScenes[card.art?.id] ?? kRoutineScenes['feu'])!;
    if (stage == 1) {
      // Le sujet seul, à la taille du dessin simple.
      final at = art.base!, k = .88 / at.k;
      canvas
        ..translate(6 - at.x * k, 26 - at.y * k)
        ..scale(k);
    } else if (stage == 2) {
      canvas
        ..translate(-5, -13)
        ..scale(1.1);
    }
    // Un palier atteint aujourd'hui se montre sans la suite.
    paintWeldPieces(canvas, art, weldPiecesAt(days), force: arc(), big: big, plan: days < card.goal, known: weldPiecesAt(card.record.toDouble()).ceil());
  }

  /// Le dessin simple, trait par trait : celui du catalogue, sinon la flamme.
  void _strokes(Canvas canvas, double full, {int known = 0}) {
    final shapes = weldShapes(kRoutineSketches[card.art?.id]), done = full >= 1, parts = kStagePieces.first;
    final total = shapes.fold(0.0, (s, x) => s + x.length);
    final reach = total * full, force = arc();
    // Le pointillé s'arrête à la fin de la prochaine pièce.
    final next = total * math.min(parts, (full * parts + 1e-6).floor() + 1) / parts, old = total * math.min(parts, known) / parts;
    final hot = total * .05;
    Offset? tip;
    var s = 0.0;
    for (final shape in shapes) {
      if (done && shape.fill != null) canvas.drawPath(shape.path, Paint()..color = shape.fill!);
      for (final m in shape.path.computeMetrics()) {
        final to = reach - s;
        final end = math.min(m.length, next - s), was = math.min(m.length, old - s);
        // Déjà dessiné une fois : le trait reste, éteint.
        if (math.max(0.0, to) < was) canvas.drawPath(m.extractPath(math.max(0, to), was), _line(const Color(0xFF34453D), 4.6));
        if (to < end) {
          for (var d = math.max(0.0, to); d < end; d += 6) {
            canvas.drawPath(m.extractPath(d, math.min(end, d + 2.4)), _line(const Color(0x66D6E8DE), 1.6));
          }
        }
        if (to > 0) {
          canvas.drawPath(m.extractPath(0, math.min(to, m.length)), _line(shape.color, 4.6));
          if (force > 0 && to - hot < m.length) {
            const n = 8;
            for (var i = 0; i < n; i++) {
              final a = to - hot * (i + 1) / n, b = to - hot * i / n, q = 1 - i / n;
              if (b <= 0 || a >= m.length) continue;
              canvas.drawPath(m.extractPath(math.max(0, a), math.min(b, m.length)),
                  _line(_hot(q), 5.6));
            }
          }
        }
        if (tip == null && to >= 0 && to <= m.length) tip = m.getTangentForOffset(to)?.position;
        s += m.length;
      }
    }
    if (tip != null && force > 0) _sparks(canvas, tip, force);
  }

  @override
  bool shouldRepaint(covariant WeldCardPainter o) => true;
}

/// Plus aucune carte à proposer : tout est tenu, ou le reste est écarté pour aujourd'hui.
String allWeldedLine(List<WeldCard> cards) =>
    cards.any((c) => c.daily && !c.today) ? 'Plus rien à souder aujourd’hui' : 'Tout est soudé aujourd’hui';

/// Le chrono en cours soude-t-il cette carte ?
bool weldIsLive(WeldCard c, String? runningId) => runningId != null && c.weldedBy(runningId) && !c.today;

/// Où en est la soudure, en jours : ce qui est tenu, la part cochée aujourd'hui, et le chrono en cours. Les couleurs de la pièce n'arrivent
/// qu'une fois le jour tenu : avant, seul son contour se soude.
double _weldAt(WeldCard c, {DateTime? since}) {
  if (since == null) return c.weldedDays;
  // Une fois cochée par ce chrono ne compte pas en double avec ses minutes.
  final before = c.hits.where((h) => h.isBefore(since)).length, need = math.max(1, c.need);
  final times = math.max(c.hits.length - before, DateTime.now().difference(since).inSeconds / 60 / (c.onceMin ?? 20));
  return c.drawn + c.weldShare(((before + times) / need).clamp(.06, .92));
}

/// « 4 jours sur 7 », puis « 66 jours » une fois la carte complète.
String weldCount(WeldCard c) => c.complete ? '${c.best} jours' : '${c.run} ${c.run > 1 ? 'jours' : 'jour'} sur ${c.goal}';

String _stateOf(WeldCard c, bool live) => c.complete
    ? 'carte complète'
    : live
        ? 'la pièce se soude'
        : c.today && c.left == 0
            ? '${kWeldFrameNames[c.frames]} gagné'
            : c.run < c.record
                ? 'tu l’avais dessinée jusqu’à ${c.record}'
                : c.pieceLeft == 0
                    ? 'pièce posée'
                    : c.pieceLeft == 1
                        ? (c.today ? 'demain, une pièce posée' : 'une pièce t’attend')
                        : 'une pièce dans ${c.pieceLeft} jours';

/// Une carte en grand qui vit : la soudure du chrono continue sous les yeux, et la pièce se pose si le jour est tenu entre-temps.
class LiveWeldCard extends StatefulWidget {
  final WeldCard card;
  final String? runningId;
  final DateTime? runningSince;
  final double width;

  /// Toucher le dessin : le voir en plus grand.
  final VoidCallback? onTap;
  const LiveWeldCard({super.key, required this.card, this.runningId, this.runningSince, required this.width, this.onTap});

  @override
  State<LiveWeldCard> createState() => _LiveWeldCardState();
}

class _LiveWeldCardState extends State<LiveWeldCard> with TickerProviderStateMixin {
  late final _gain = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200), value: 1);
  final _beat = ValueNotifier(0);
  late final Ticker _loop = createTicker((_) => _beat.value++);

  /// D'où part la soudure de ce qui vient d'être coché.
  double _from = 0;

  double _shown(LiveWeldCard w) {
    if (weldIsLive(w.card, w.runningId)) return _weldAt(w.card, since: w.runningSince);
    final to = _weldAt(w.card);
    return _gain.isAnimating ? ui.lerpDouble(_from, to, Curves.easeInOut.transform(_gain.value))! : to;
  }

  @override
  void didUpdateWidget(LiveWeldCard old) {
    super.didUpdateWidget(old);
    final was = _shown(old), c = widget.card;
    if (c.weldedDays <= old.card.weldedDays) {
      if (c.weldedDays < old.card.weldedDays) _gain.value = 1; // annulé : la pièce revient où elle en était
      return;
    }
    // Un chrono interrompu par la coche montrait parfois plus que la part cochée : rien à rejouer.
    if (was >= c.weldedDays || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) return;
    _from = was;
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
    final c = widget.card, still = MediaQuery.maybeDisableAnimationsOf(context) ?? false, live = weldIsLive(c, widget.runningId);
    if (live && !still) {
      if (!_loop.isActive) _loop.start();
    } else if (_loop.isActive) {
      _loop.stop();
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Semantics(
        button: widget.onTap != null,
        label: widget.onTap == null ? null : 'Voir la carte en grand',
        child: GestureDetector(
          key: const Key('weld-big-art'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(widget.width, widget.width * 1.4),
              painter: WeldCardPainter(
                card: c,
                at: () => _shown(widget),
                arc: () => live ? (still ? 0 : weldArc(reflectBeats())) : (_gain.isAnimating ? 1 : 0),
                repaint: Listenable.merge([_gain, _beat]),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      SizedBox(width: 310, child: Text(c.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white))),
      const SizedBox(height: 4),
      Text('${weldCount(c)} · ${_stateOf(c, live)}',
          key: const Key('weld-big-line'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFFFFB45C))),
    ]);
  }
}

/// La tuile BADGES d'Aujourd'hui (maquette validée 2027-01-01) : la carte de routine en cours de soudure. Une seule carte se
/// soude à la fois. Un jour qui vient d'être tenu se soude sous les yeux, au retour d'une feuille s'il le faut ; pendant le
/// chrono de l'activité liée, le point avance sur la pièce du jour, au rythme du reflet des barres.
class WeldCardTile extends StatefulWidget {
  final List<WeldCard> cards;

  /// L'activité chronométrée et le début de son chrono.
  final String? runningId;
  final DateTime? runningSince;

  /// Ce que disait la tuile : « 3 séries à sauver » (en ambre) ou le nombre de cartes.
  final String note;
  final bool warn;

  /// Reçoit la carte montrée.
  final void Function(WeldCard card)? onTap;

  /// La carte de l'activité chronométrée en ce moment, null sans chrono ou sans dessin. Elle prend la place quand aucune routine
  /// à tenir ne se soude avec ce chrono (retour user 2027-01-01 : un autre dessin s'affichait après une relance).
  final ActivityCard? activity;
  final void Function(ActivityCard card)? onActivity;

  /// L'atelier, quand il n'y a plus de carte à montrer.
  final VoidCallback? onAll;

  /// Écartées pour aujourd'hui, et repoussées à plus tard.
  final Set<String> skip, later;

  /// Le dessin seul, dans la carte « Maintenant » d'Aujourd'hui.
  final bool faceOnly;
  const WeldCardTile({super.key, this.faceOnly = false, this.skip = const {}, this.later = const {}, required this.cards, this.runningId, this.runningSince, required this.note, this.warn = false, this.onTap, this.activity, this.onActivity, this.onAll});

  @override
  State<WeldCardTile> createState() => _WeldCardTileState();
}

/// La pièce gagnée se soude, puis la carte reste le temps de la voir avant de laisser sa place à la suivante.
const kWeldGain = Duration(milliseconds: 3200), kWeldStay = Duration(milliseconds: 3800);

class _WeldCardTileState extends State<WeldCardTile> with TickerProviderStateMixin {
  late final _gain = AnimationController(vsync: this, duration: kWeldGain + kWeldStay, value: 1, animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && _held != null) setState(() => _held = null);
    });

  /// Avancée de la soudure, de 0 à 1 ; 1 pendant que la carte attend d'être vue.
  double get _weld => MediaQuery.maybeDisableAnimationsOf(context) ?? false
      ? 1
      : math.min(1, _gain.value * (kWeldGain + kWeldStay).inMilliseconds / kWeldGain.inMilliseconds);
  final _beat = ValueNotifier(0);
  late final Ticker _loop = createTicker((_) => _beat.value++);

  /// La carte qui vient de gagner sa pièce : elle reste affichée, le temps de la voir.
  String? _held;
  bool _waiting = false;

  /// D'où part la soudure de ce qui vient d'être coché.
  double _from = 0;

  double _shown(WeldCardTile w, WeldCard c) {
    if (weldIsLive(c, w.runningId)) return _weldAt(c, since: w.runningSince);
    final to = _weldAt(c);
    if (c.id != _held) return to;
    return _waiting ? _from : ui.lerpDouble(_from, to, Curves.easeInOut.transform(_weld))!;
  }

  @override
  void didUpdateWidget(WeldCardTile old) {
    super.didUpdateWidget(old);
    final before = {for (final c in old.cards) c.id: c};
    for (final c in widget.cards) {
      final b = before[c.id];
      if (b == null) continue;
      if (c.weldedDays <= b.weldedDays) {
        if (c.id == _held && c.weldedDays < b.weldedDays) _held = null; // annulé
        continue;
      }
      // Plusieurs coches sous une feuille : tout se soude d'un trait, depuis la première.
      if (!(_waiting && _held == c.id)) _from = _shown(old, b);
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

  /// La nouvelle pièce attend que la tuile soit visible (une feuille par-dessus, comme la lunette du Sniper).
  void _play() {
    if (!_waiting || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _waiting = false;
    _gain.forward(from: 0);
  }

  @override
  void dispose() {
    _gain.dispose();
    _loop.dispose();
    _beat.dispose();
    super.dispose();
  }

  /// Plus rien à tenir aujourd'hui : plus de carte, la tuile mène à l'atelier.
  Widget _allDone() => widget.faceOnly ? WeldDoor(key: const Key('weld-all-done'), label: allWeldedLine(widget.cards), onTap: widget.onAll) : Material(
        color: kBSurface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const Key('weld-all-done'),
          borderRadius: BorderRadius.circular(14),
          onTap: widget.onAll,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBLine)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(allWeldedLine(widget.cards), style: const TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w800, color: kBText)),
              const SizedBox(height: 4),
              const Text('Voir mes cartes', style: TextStyle(fontSize: 11.5, height: 1.2, color: kBText3)),
              const SizedBox(height: 4),
              Text(widget.note,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w700, color: widget.warn ? kBAttention : kBText4)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = pickWeldCard(widget.cards, runningId: widget.runningId, heldId: _held, skip: widget.skip, later: widget.later);
    final act = widget.activity;
    if (act != null && (c == null || (c.id != _held && !weldIsLive(c, widget.runningId)))) {
      if (_loop.isActive) _loop.stop();
      final h = act.hoursAt(DateTime.now()), count = activityCount(h), next = activityNext(h);
      return _tile(
        label: 'Carte de l’activité en cours · ${act.name}, $count, $next · ${widget.note}',
        onTap: widget.onActivity == null ? null : () => widget.onActivity!(act),
        face: ActivityCardView(key: ValueKey('weld-activity-${act.id}'), card: act, width: _w),
        live: true,
        name: act.name,
        count: count,
        state: next,
      );
    }
    if (c == null) return _allDone();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final live = weldIsLive(c, widget.runningId);
    if (live && !still) {
      if (!_loop.isActive) _loop.start();
    } else if (_loop.isActive) {
      _loop.stop();
    }
    double arc() => live ? (still ? 0 : weldArc(reflectBeats())) : (c.id == _held && _gain.isAnimating && _weld < 1 ? 1 : 0);
    final rest = c.need - c.hits.length, state = !live && c.part > 0 && rest > 0 ? 'encore $rest aujourd’hui' : _stateOf(c, live);
    return _tile(
      label: 'Atelier · ${c.name}, ${weldCount(c)}, $state · ${widget.note}',
      onTap: widget.onTap == null ? null : () => widget.onTap!(c),
      face: RepaintBoundary(
        child: CustomPaint(
          size: Size(_w, _w * 1.4),
          painter: WeldCardPainter(card: c, at: () => _shown(widget, c), arc: arc, repaint: Listenable.merge([_gain, _beat])),
        ),
      ),
      live: live,
      name: c.name,
      count: weldCount(c),
      state: state,
    );
  }

  double get _w => widget.faceOnly ? 76 : 66;

  Widget _tile({required bool live, required String label, VoidCallback? onTap, required Widget face, required String name, required String count, required String state}) {
    if (widget.faceOnly) {
      return Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          key: const Key('weld-tile'),
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9), boxShadow: [if (live) BoxShadow(color: const Color(0xFFFFB45C).withValues(alpha: .4), blurRadius: 14)]),
            child: face,
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: kBSurface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const Key('weld-tile'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBLine)),
            child: Row(children: [
              face,
              const SizedBox(width: 9),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.15, fontWeight: FontWeight.w800, color: kBText)),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(count,
                        key: const Key('weld-count'), maxLines: 1, style: const TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w800, color: Color(0xFFFFB45C))),
                  ),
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

/// La porte de l'atelier, à la place du dessin quand il n'y a rien à souder.
class WeldDoor extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const WeldDoor({super.key, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$label · voir mes cartes',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: kBLine)),
            child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.style_outlined, size: 22, color: Color(0xFFFFB45C)),
              SizedBox(height: 4),
              Text('Mes cartes', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 11, color: kBText2)),
            ]),
          ),
        ),
      );
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/utils/game_rules.dart' show kRuleHoursRank;
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart' show kBLine, kBSurface, kBText, kBText2, kBText3;
import 'package:productivitwo_v1/widgets/active_sides_view.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show showFiche, FicheHeader, FicheTitle;
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart';
import 'package:productivitwo_v1/widgets/info_dot.dart' show InfoDot;
import 'package:productivitwo_v1/widgets/rank_plan_sheet.dart';
import 'package:productivitwo_v1/widgets/rank_story_view.dart';
import 'package:productivitwo_v1/widgets/weld.dart';

/// Les 168 dernières heures en compteur (maquette validée 2026-11-11) : carte en tête d'Organisation, feuille en grand au tap.
/// Redessiné le 2026-11-18 (maquette « Couleurs de la jauge », choix user) : palette plus vive, temps libre en tirets,
/// une graduation par jour, et « le socle d'abord » : sommeil → détente → bien-être → projets.
/// Tout le temps tracé (2026-12-30, demande user) : le chiffre dit ce qui est tracé en tout sur les
/// 168 h ; les heures actives, le sommeil et la détente se lisent sur les deux barres (`active_sides_view.dart`).
/// Le foncé ne veut dire qu'une chose : les heures actives qui partent demain si rien.
const kHoursActive = Color(0xFF3DDC84);
const kHoursLeisure = Color(0xFFF08BC0);
/// Le bien-être, l'autre côté des heures actives (2026-12-29, maquette validée « Heures actives, projets et bien-être »).
const kHoursWell = Color(0xFFB794FF);
const kHoursSleep = Color(0xFF6F92F2);
const kHoursFree = Color(0xFF7FF0D6);
const kHoursLoss = Color(0xFFF5B041);
/// Le doré des rangs (`utils/hours_rank.dart`).
const kRankGold = Color(0xFFFFD98A);

/// La couleur d'une partie de la jauge : celle du domaine qui y pèse le plus ([WeekHours.kindColors], demande user
/// 2026-12-30), sinon sa couleur d'origine. Le temps libre garde toujours la sienne.
Color hoursKindColor(HoursKind k, [WeekHours? h]) {
  final own = h?.kindColors[k];
  if (own != null) return Color(own);
  return _baseKindColor(k);
}

/// L'aiguille quand rien ne tourne : éteinte.
const kNeedleOff = Color(0xFF75857C);

/// La couleur de l'aiguille : éteinte sans chrono, sinon celle de la partie qui tourne.
Color hoursNeedleColor(WeekHours h) => h.nowKind == HoursKind.free ? kNeedleOff : hoursKindColor(h.nowKind, h);

/// La même, éclaircie juste ce qu'il faut pour se lire en texte sur le fond sombre.
Color hoursKindInk(HoursKind k, WeekHours h) {
  var c = hoursKindColor(k, h);
  while (c.computeLuminance() < .24) {
    c = Color.lerp(c, Colors.white, .12)!;
  }
  return c;
}

Color _baseKindColor(HoursKind k) => switch (k) {
      HoursKind.active => kHoursActive,
      HoursKind.leisure => kHoursLeisure,
      HoursKind.well => kHoursWell,
      HoursKind.sleep => kHoursSleep,
      HoursKind.free => kHoursFree,
    };

String hoursLabel(int min) => '${(min / 60).round()} h';

String _deltaLabel(int min) {
  final h = (min / 60).round();
  return h == 0 ? 'comme les 7 jours d\'avant' : '${h > 0 ? '+' : '−'}${h.abs()} h sur les 7 jours d\'avant';
}

/// Le compteur : arc de 240° (les 168 h). Le socle d'abord (choix user 2026-11-18) : sommeil (il remplit le bout
/// arrondi du départ) → détente, puis les heures actives (bien-être, projets), puis le temps libre en tirets. L'actif touche le
/// temps libre, dans lequel il grandit.
///
/// L'aiguille est au bout de la partie qui tourne en ce moment, qui s'éclaire (demande user 2026-12-30, « ma sieste tourne ») ;
/// sans chrono, grise et redescendue là où les heures actives en seront demain ([GaugeLayout.needleAt]). Le triangle
/// blanc est au bout de la partie qui tournait il y a 7 jours à la même minute (absent si rien n'était tracé).
///
/// Quand un chrono d'heures actives démarre ou s'arrête, l'aiguille y va en une seconde et demie ([kNeedleTravel]) ; quand on
/// change de MODE, vers ou depuis la détente ou le sommeil, elle fait un tour entier et se pose à sa nouvelle place
/// ([kNeedleSpin]), pendant qu'un rond à la couleur du mode s'ouvre au centre.
const kNeedleTravel = Duration(milliseconds: 1500);
const kNeedleSpin = Duration(milliseconds: 1800);

/// Le mode change-t-il « de monde » ? Vrai dès que l'un des deux n'est ni « sans chrono » ni « actif ».
bool needleSpins(HoursKind from, HoursKind to) {
  bool green(HoursKind k) => k == HoursKind.free || isActiveKind(k);
  return from != to && !(green(from) && green(to));
}

class WeekHoursGauge extends StatefulWidget {
  final WeekHours h;
  final double size;
  const WeekHoursGauge({super.key, required this.h, required this.size});

  @override
  State<WeekHoursGauge> createState() => _WeekHoursGaugeState();
}

/// L'aiguille est la MÊME partout (demande user 2026-11-20 : la tuile d'Aujourd'hui, la feuille qu'elle ouvre et la
/// carte d'Organisation montraient chacune la leur — la feuille s'ouvrait aiguille déjà arrivée pendant que celle de
/// la tuile glissait encore). Le trajet est daté sur l'horloge des images : une jauge qui s'ouvre ou revient à
/// l'écran en cours de route reprend l'aiguille là où elle en est. La première jauge affichée est en place, sans
/// glissement ; plus aucune jauge à l'écran = on oublie tout.
class HoursNeedle {
  HoursNeedle._();

  static int _gauges = 0;
  static double _from = 0, _to = 0;
  static HoursKind _kind = HoursKind.free;

  /// Début du trajet en cours, null = l'aiguille est en place.
  static Duration? _start;

  /// Le trajet en cours est un tour entier (changement de mode), de [_sweep] radians.
  static bool _spin = false;
  static double _sweep = 0;
  static final _moves = _Bell();

  /// En dessous, la cible a seulement dérivé (une minute de plus) : l'aiguille suit sans repartir pour un trajet.
  static const _drift = 2 * math.pi / 180;

  /// Le dépassement à l'arrivée d'un tour, et la part du temps que prend le tour avant de revenir se poser.
  static const _over = 7 * math.pi / 180;
  static const _land = .78;

  // L'heure de la dernière image (elle reste lisible entre deux images, au contraire de `currentFrameTimeStamp`).
  static Duration get _clock => SchedulerBinding.instance.currentSystemFrameTimeStamp;

  static double get _t {
    final s = _start;
    if (s == null) return 1;
    final d = _spin ? kNeedleSpin : kNeedleTravel;
    return ((_clock - s).inMicroseconds / d.inMicroseconds).clamp(0.0, 1.0);
  }

  static bool get moving => _start != null && _t < 1;

  /// Depuis combien de secondes elle est posée ; null = elle bouge encore.
  static double? get restingFor {
    final s = _start;
    if (s == null) return double.infinity;
    final d = (_clock - s - (_spin ? kNeedleSpin : kNeedleTravel)).inMicroseconds / 1e6;
    return d < 0 ? null : d;
  }

  /// Où est l'aiguille en ce moment.
  static double get angle {
    final t = _t;
    if (!_spin || t >= 1) return _from + (_to - _from) * Curves.easeInOutCubic.transform(t);
    final start = _to - _sweep;
    if (t < _land) return start + (_sweep + _over) * Curves.easeInOutCubic.transform(t / _land);
    return _to + _over * (1 - Curves.easeOutCubic.transform((t - _land) / (1 - _land)));
  }

  /// Pendant un tour : où en est le rond qui s'ouvre au centre (0 → 1), null sinon.
  static double? get ping => _spin && moving ? _t : null;

  /// Redessine les jauges quand l'aiguille bouge.
  static Listenable get moves => _moves;

  // Un angle ramené sur le cadran (un tour en cours le dépasse).
  static double _onDial(double a) {
    const low = kGaugeStart - math.pi / 3;
    return a - 2 * math.pi * ((a - low) / (2 * math.pi)).floorToDouble();
  }

  static void _attach(double target, HoursKind kind, {required bool still}) {
    _gauges++;
    if (_gauges == 1) {
      _from = _to = target;
      _kind = kind;
      _start = null;
      _spin = false;
      return;
    }
    aim(target, kind: kind, still: still);
  }

  static void _detach() {
    _gauges--;
    if (_gauges > 0) return;
    _gauges = 0;
    _start = null;
    _spin = false;
  }

  /// Nouvelle cible, pour le mode [kind]. [still] = animations coupées : tout de suite en place.
  static void aim(double target, {required HoursKind kind, bool still = false}) {
    final turn = needleSpins(_kind, kind);
    if (target == _to && !turn) {
      _kind = kind;
      return;
    }
    if (still) {
      _from = _to = target;
      _start = null;
      _spin = false;
    } else if (turn) {
      // Toujours dans le sens des aiguilles d'une montre, un tour entier au moins.
      final from = _onDial(angle);
      var sweep = target - from;
      while (sweep < 2 * math.pi) {
        sweep += 2 * math.pi;
      }
      _from = from;
      _to = target;
      _sweep = sweep;
      _spin = true;
      _start = _clock;
    } else if ((target - _to).abs() < _drift) {
      if (moving) {
        // La cible a seulement dérivé : le trajet (ou le tour) en cours continue vers elle.
        _to = target;
      } else {
        _from = _to = target;
        _start = null;
        _spin = false;
      }
    } else {
      _from = _onDial(angle);
      _to = target;
      _spin = false;
      _start = _clock;
    }
    _kind = kind;
    _moves.ring();
  }
}

class _Bell extends ChangeNotifier {
  void ring() => notifyListeners();
}

class _WeekHoursGaugeState extends State<WeekHoursGauge> with TickerProviderStateMixin {
  // Le battement de CETTE jauge : coupé quand son onglet est caché, il ne sert qu'à redessiner pendant le trajet.
  late final Ticker _beat;
  late GaugeLayout _layout = gaugeLayout(widget.h);
  bool _attached = false;

  double get _target => _layout.needleAt;
  // La soudure a son battement à elle : elle ne redessine que sa couche, jamais le cadran.
  final _spark = _Bell();
  late final Ticker _welder = createTicker((_) => _spark.ring());

  /// La pointe soude pendant un chrono d'heures actives (choix user 2027-01-01) ; ni le sommeil ni la détente.
  bool get _welds => isActiveKind(widget.h.nowKind) && !_still;

  void _syncWeld() {
    if (_welds && !_welder.isActive) _welder.start();
    if (!_welds && _welder.isActive) _welder.stop();
  }

  bool get _still => MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  @override
  void initState() {
    super.initState();
    _beat = createTicker((_) {
      HoursNeedle._moves.ring();
      if (!HoursNeedle.moving) _beat.stop();
    });
    HoursNeedle._moves.addListener(_follow);
  }

  void _follow() {
    if (HoursNeedle.moving && !_beat.isActive) _beat.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWeld();
    if (_attached) return;
    _attached = true;
    HoursNeedle._attach(_target, widget.h.nowKind, still: _still);
    _follow();
  }

  @override
  void didUpdateWidget(covariant WeekHoursGauge old) {
    super.didUpdateWidget(old);
    _layout = gaugeLayout(widget.h);
    HoursNeedle.aim(_target, kind: widget.h.nowKind, still: _still);
    _syncWeld();
  }

  @override
  void dispose() {
    HoursNeedle._moves.removeListener(_follow);
    _beat.dispose();
    _welder.dispose();
    _spark.dispose();
    if (_attached) HoursNeedle._detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final size = Size(widget.size, widget.size * .76);
    final dial = CustomPaint(
      size: size,
      painter: _GaugePainter(widget.h, _layout,
          track: cs.onSurface.withValues(alpha: .09), needle: cs.onSurface, hole: cs.surface),
    );
    if (!_welds) return dial;
    final part = _layout.arcs.where((a) => a.kind == widget.h.nowKind);
    return Stack(children: [
      RepaintBoundary(child: dial),
      RepaintBoundary(
        child: CustomPaint(
          key: const ValueKey('hours-weld'),
          size: size,
          painter: WeldPainter(
            angle: _target,
            restingFor: () => HoursNeedle.restingFor,
            part: part.isEmpty ? 0 : part.first.len,
            radius: kGaugeRadius,
            stroke: kGaugeStroke,
            centerY: kGaugeCenterY,
            beat: _spark,
          ),
        ),
      ),
    ]);
  }
}

/// Le cadran, en parts de sa largeur : rayon et épaisseur de la bande, longueur de l'aiguille. La pointe s'arrête juste
/// avant la bande, liséré compris (2026-12-31, demande user : « pointe sur la jauge sans dépasser »).
const kGaugeRadius = .358, kGaugeStroke = .067, kNeedleLength = kGaugeRadius - kGaugeStroke / 2 - .014, kGaugeCenterY = .467;

class _GaugePainter extends CustomPainter {
  final WeekHours h;
  final GaugeLayout g;
  final Color track, needle, hole;
  _GaugePainter(this.h, this.g, {required this.track, required this.needle, required this.hole})
      : super(repaint: HoursNeedle.moves);

  /// Où est l'aiguille en ce moment (elle glisse vers `g.needleAt`) : la même pour toutes les jauges.
  double get needleAt => HoursNeedle.angle;

  static const _start = kGaugeStart;
  static const _sweep = kGaugeSweep;
  static const _deg = math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = w * kGaugeStroke;
    final r = w * kGaugeRadius;
    final c = Offset(w / 2, w * kGaugeCenterY);
    final rect = Rect.fromCircle(center: c, radius: r);
    Offset at(double radius, double a) => c + Offset(math.cos(a), math.sin(a)) * radius;
    Paint band(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    // Une graduation par jour : 168 h = 7 traits de 24 h.
    for (var d = 0; d <= 7; d++) {
      final a = _start + _sweep * d / 7;
      final edge = d == 0 || d == 7;
      canvas.drawLine(
          at(r + stroke / 2 + w * .015, a),
          at(r + stroke / 2 + w * (edge ? .042 : .032), a),
          Paint()
            ..color = needle.withValues(alpha: edge ? .7 : .35)
            ..strokeWidth = math.max(1, w * .008));
    }
    canvas.drawArc(rect, _start, _sweep, false, band(track)..strokeCap = StrokeCap.round);

    Paint glow(Color col) => band(col.withValues(alpha: .45))..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * .55);
    var first = true;
    for (final arc in g.arcs) {
      final col = hoursKindColor(arc.kind, h);
      // Le morceau en cours s'éclaire.
      if (h.nowKind == arc.kind) canvas.drawArc(rect, arc.start, arc.len, false, glow(col));
      if (first) {
        // Le premier morceau remplit le bout arrondi du départ.
        canvas.drawArc(rect, arc.start, .2 * _deg, false, band(col)..strokeCap = StrokeCap.round);
        first = false;
      }
      // Sans dégradé : c'est exactement la couleur du domaine.
      canvas.drawArc(rect, arc.start, arc.len, false, band(col));
    }
    final end = g.end;
    final idle = h.nowKind == HoursKind.free;
    final working = isActiveKind(h.nowKind);
    // Ce qui sort d'ici demain si rien : le bout de l'actif s'éteint, chaque côté dans sa couleur (sans chrono, et pendant
    // un chrono actif : c'est ce qu'il rattrape).
    if ((idle || working) && h.leavingMin > 0 && g.activeLen > 0) {
      for (final arc in g.arcs.where((a) => isActiveKind(a.kind))) {
        final from = math.max(arc.start, g.idleAt), to = arc.start + arc.len;
        if (to > from) canvas.drawArc(rect, from, to - from, false, band(Color.alphaBlend(hoursKindColor(arc.kind, h).withValues(alpha: .38), hole)));
      }
    }

    // Le temps libre : des tirets, des cases à remplir.
    const dash = 4.3 * _deg, space = 3.4 * _deg;
    final free = band(kHoursFree.withValues(alpha: .85));
    for (var d = g.trackedEnd + _deg; d < end - .002; d += dash + space) {
      canvas.drawArc(rect, d, math.min(dash, end - d), false, free);
    }
    // Le triangle blanc, au-dessus du cadran : ce qui tournait il y a 7 jours à la même minute.
    final pa = g.marks[h.pastKind];
    if (pa != null) {
      final t0 = at(r + stroke / 2 + w * .008, pa), tb = at(r + stroke / 2 + w * .05, pa);
      final side = Offset(math.cos(pa + math.pi / 2), math.sin(pa + math.pi / 2)) * (w * .023);
      canvas.drawPath(
          Path()
            ..moveTo(t0.dx, t0.dy)
            ..lineTo(tb.dx + side.dx, tb.dy + side.dy)
            ..lineTo(tb.dx - side.dx, tb.dy - side.dy)
            ..close(),
          Paint()..color = needle);
    }

    // Changement de mode : un rond à la couleur du mode s'ouvre au centre pendant que l'aiguille fait son tour.
    final ping = HoursNeedle.ping;
    if (ping != null) {
      final e = Curves.easeOutCubic.transform(ping);
      canvas.drawCircle(
          c,
          w * (.05 + .2 * e),
          Paint()
            ..color = hoursKindColor(h.nowKind, h).withValues(alpha: .55 * (1 - e))
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.5, w * .02 * (1 - e)));
    }

    // L'aiguille, effilée : sa pointe s'arrête au bord intérieur de la bande, sans la couvrir. Éteinte (grise) quand rien ne tourne ; sinon à la couleur de la
    // partie en cours, lisérée de blanc avec un léger halo.
    final na = needleAt;
    final lit = hoursNeedleColor(h);
    final tip = at(w * kNeedleLength, na);
    final b1 = at(w * .024, na + math.pi / 2), b2 = at(w * .024, na - math.pi / 2);
    final blade = Path()
      ..moveTo(b1.dx, b1.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(b2.dx, b2.dy)
      ..close();
    if (!idle) {
      canvas.drawPath(
          blade,
          Paint()
            ..color = lit.withValues(alpha: .7)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .025));
      canvas.drawPath(
          blade,
          Paint()
            ..color = needle
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = math.max(1.5, w * .012));
    }
    canvas.drawPath(blade, Paint()..color = lit);
    canvas.drawCircle(c, w * .042, Paint()..color = hole);
    canvas.drawCircle(
        c,
        w * .042,
        Paint()
          ..color = idle ? lit : needle
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.8, w * .015));
    canvas.drawCircle(c, w * .018, Paint()..color = lit);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter o) =>
      o.h.activeMin != h.activeMin ||
      o.h.leisureMin != h.leisureMin ||
      o.h.wellMin != h.wellMin ||
      o.h.sleepMin != h.sleepMin ||
      o.h.leavingMin != h.leavingMin ||
      o.h.nowKind != h.nowKind ||
      o.h.pastKind != h.pastKind ||
      !mapEquals(o.h.kindColors, h.kindColors) ||
      o.track != track ||
      o.needle != needle;
}

/// Carte compacte en tête d'Organisation.
class WeekHoursCard extends StatelessWidget {
  final AppLogic logic;
  final WeekHours hours;
  const WeekHoursCard({super.key, required this.logic, required this.hours});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final h = hours;
    final rank = hoursRankNow(logic, h);
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: .35),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: const ValueKey('week-hours-card'),
        borderRadius: BorderRadius.circular(18),
        onTap: () => showWeekHoursSheet(context, logic),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: kHoursActive.withValues(alpha: .45), width: 1.5)),
          child: Column(children: [
            Row(children: [
              WeekHoursGauge(h: h, size: 112),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('TES 7 DERNIERS JOURS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: mute)),
                  const SizedBox(height: 2),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: spanLabel(h.trackedMin), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: cs.onSurface)),
                    TextSpan(text: ' tracées sur 168 h', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: mute)),
                  ])),
                  // Le rang (2026-12-09) : un toutes les 4 h actives, figé pendant Le minimum.
                  Text('${rank.frozen ? '❄ ' : ''}Rang ${rank.rank.level} · ${rank.rank.name}',
                      key: const ValueKey('week-hours-rank'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kRankGold)),
                  // Le reste du cadran, dans son ordre et à ses couleurs.
                  Wrap(spacing: 10, runSpacing: 1, children: [
                    if (h.wellMin > 0) ...[
                      _part('week-hours-project', '${spanLabel(h.projectMin)} de projets', hoursKindInk(HoursKind.active, h)),
                      _part('week-hours-well', '${spanLabel(h.wellMin)} de bien-être', hoursKindInk(HoursKind.well, h)),
                    ],
                    if (h.sleepMin > 0) _part('week-hours-sleep', '${spanLabel(h.sleepMin)} de sommeil', hoursKindInk(HoursKind.sleep, h)),
                    if (h.leisureMin > 0) _part('week-hours-leisure', '${spanLabel(h.leisureMin)} de détente', hoursKindInk(HoursKind.leisure, h)),
                    if (h.untrackedMin > 0) _part('week-hours-free', '${spanLabel(h.untrackedMin)} libres', kHoursFree),
                  ]),
                  const SizedBox(height: 2),
                  Text('Dont ${spanLabel(h.activeMin)} actives', key: const ValueKey('week-hours-active'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.onSurface)),
                  Text(_deltaLabel(h.deltaMin), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: h.deltaMin >= 0 ? kHoursActive : const Color(0xFFF5B041))),
                ]),
              ),
            ]),
            // Le cadran est petit : ce que montrent l'aiguille et le triangle, en clair.
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Divider(height: 1, thickness: 1, color: cs.onSurface.withValues(alpha: .1)),
            ),
            const SizedBox(height: 8),
            // « Il y a 7 jours » juste sous « Maintenant » (demande user 2026-11-20) : les deux se comparent,
            // les deux projections de demain viennent ensuite.
            HoursMomentLine(h: h, now: true, labelWidth: 96, key: const ValueKey('week-hours-now')),
            const SizedBox(height: 3),
            HoursMomentLine(h: h, now: false, labelWidth: 96, key: const ValueKey('week-hours-past')),
            if (hoursShowsTomorrow(h)) ...[
              const SizedBox(height: 3),
              HoursTomorrowLine(h: h, labelWidth: 96, key: const ValueKey('week-hours-tomorrow')),
              const SizedBox(height: 3),
              HoursTomorrowLine(h: h, full: true, labelWidth: 96, key: const ValueKey('week-hours-full')),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _part(String key, String text, Color color) => Text(text, key: ValueKey(key), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color));
}

/// La jauge des 7 jours et le rang en UNE carte, en tête d'Aujourd'hui (proposition B validée le 2026-12-12,
/// « la jauge en tête ») : elle remplace la tuile carrée de la jauge et la tuile du rang. À gauche le rang, son nom,
/// ce qu'il faut aujourd'hui (tap = l'échelle de tous les rangs, la stratégie) ; à droite la
/// jauge, ▼ ce qui tournait il y a 7 jours et tout le temps tracé (tap = la feuille des 7 jours).
class WeekHoursHero extends StatelessWidget {
  final AppLogic logic;
  final WeekHours hours;

  /// Le programme des jours à venir, pour la stratégie (heures déjà posées en repère).
  final PlanSchedules? schedules;

  /// Tests : l'heure à la place de l'horloge.
  final DateTime? now;
  const WeekHoursHero({super.key, required this.logic, required this.hours, this.schedules, this.now});

  @override
  Widget build(BuildContext context) {
    final h = hours;
    final tomorrow = hoursShowsTomorrow(h);
    final rn = hoursRankNow(logic, h);
    final r = rn.rank;
    final rule = rn.frozen ? null : dayRuleNow(logic, h, now: now);
    final (status, statusColor) = rule == null ? ('figé pendant Le minimum', kBText3) : dayRuleStatus(rule);
    final next = rule == null ? null : dayRuleNext(rule);
    final gaugeLabel = 'Tes 7 derniers jours · ${spanLabel(h.trackedMin)} tracées sur 168 h, dont ${spanLabel(h.activeMin)} actives · rang ${r.level}, ${r.name}${rn.frozen ? ' (figé)' : ''} · maintenant : ${hoursMomentLabel(h.nowKind, h.nowName, now: true)}'
        '${tomorrow ? ' · demain si rien : ${hoursTomorrowLabel(h)} · demain à fond : ${hoursFullLabel(h)}' : ''}'
        ' · il y a 7 jours : ${hoursMomentLabel(h.pastKind, h.pastName)}';
    void openPlan() => showRankPlanSheet(context, logic, h, schedules: schedules, now: now);
    final goal = weekPriorityNow(logic, h, now: now);
    return Material(
      key: const Key('hours-hero'),
      color: kBSurface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: kBLine)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Le titre du rang ouvre la liste des 25 rangs ; le reste de la carte, la stratégie.
                Semantics(
                  button: true,
                  label: 'Rang ${r.level} sur $kRankMax, ${r.name} · ${ranksFound(r.level, rn.top)} rangs découverts · touche pour les voir',
                  child: InkWell(
                    key: const ValueKey('rank-tile-title'),
                    onTap: () => showWeekHoursSheet(context, logic, ranks: true),
                    child: ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 4, 5),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text('7 JOURS · RANG ${r.level}${rn.frozen ? ' ❄' : ''}',
                                key: const ValueKey('rank-tile-level'),
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(fontSize: 10.5, height: 1.2, letterSpacing: .9, fontWeight: FontWeight.w800, color: kRankGold)),
                          ),
                          const SizedBox(height: 4),
                          // Le nom du rang en entier : réduit s'il est long, jamais coupé.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(r.name, key: const ValueKey('rank-tile-name'), maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kBText, height: 1.18)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: '$status${next == null ? '' : ' · $next'} · touche pour ta stratégie de la semaine',
                    child: InkWell(
                      key: const ValueKey('rank-tile'),
                      onTap: openPlan,
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 3, 4, 4),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text(status, key: const ValueKey('rank-tile-status'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: statusColor, height: 1.25)),
                            if (next != null)
                              Text(next, key: const ValueKey('rank-tile-next'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kBText2, height: 1.25)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
                // ▼ ce qui tournait il y a 7 jours (le triangle blanc du cadran) : ici plutôt qu'au-dessus de la jauge,
                // pour qu'elle soit plus grande (maquette validée 2026-12-30, « Sous le rang »).
                InkWell(
                  key: const Key('hours-tile-past'),
                  onTap: () => showWeekHoursSheet(context, logic),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 5, 4, 11),
                    child: Row(children: [
                      CustomPaint(size: const Size(8, 7), painter: _TrianglePainter(Colors.white)),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text.rich(
                          TextSpan(text: 'il y a 7 jours ', children: [
                            TextSpan(
                                text: hoursPastShort(h),
                                style: TextStyle(fontWeight: FontWeight.w700, color: h.pastKind == HoursKind.free ? kBText2 : hoursKindInk(h.pastKind, h))),
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kBText3, height: 1.2),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
            Tooltip(
              message: gaugeLabel,
              child: Semantics(
                button: true,
                label: gaugeLabel,
                child: InkWell(
                  key: const Key('hours-tile'),
                  onTap: () => showWeekHoursSheet(context, logic),
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 5, 5, 4),
                      child: Center(
                        child: SizedBox(
                          width: 148,
                          height: 134,
                          child: Stack(alignment: Alignment.center, children: [
                            // Sous l'aiguille, tout le temps tracé des 168 h.
                            WeekHoursGauge(h: h, size: 148),
                            Positioned(
                              bottom: 2,
                              child: Column(children: [
                                Text(spanLabel(h.trackedMin),
                                    key: const Key('hours-tile-tracked'),
                                    maxLines: 1,
                                    textScaler: TextScaler.noScaling,
                                    style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: kBText, height: 1)),
                                const SizedBox(height: 2),
                                const Text('sur 168 h', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kBText2, height: 1)),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
        // Sous l'aiguille, les deux barres (heures actives sur l'échelle des rangs, puis le reste de la semaine), et la
        // semaine jour par jour en dessous (ordre demandé le 2026-12-30).
        const Divider(height: 1, thickness: 1, indent: 14, endIndent: 14, color: kBLine),
        InkWell(
          key: const ValueKey('hours-sides'),
          onTap: () => showWeekHoursSheet(context, logic),
          child: Padding(padding: const EdgeInsets.fromLTRB(14, 7, 14, 3), child: ActiveSidesBar(h: h, level: r.level, goalMin: goal?.sleep, best: logic.hoursRankTop, compact: true)),
        ),
        // Le reste de la semaine : sommeil et détente. Les deux barres ouvrent la feuille, qui porte le détail.
        InkWell(
          key: const ValueKey('hours-rest'),
          onTap: () => showWeekHoursSheet(context, logic),
          child: Padding(padding: const EdgeInsets.fromLTRB(14, 5, 14, 11), child: RestBar(h: h, reserve: goal?.priority.reserve ?? 0)),
        ),
        if (rule != null) ...[
          const Divider(height: 1, thickness: 1, indent: 14, endIndent: 14, color: kBLine),
          const SizedBox(height: 5),
          RankWeekChart(logic: logic, h: h, schedules: schedules, now: now),
        ],
      ]),
    );
  }
}

/// « Maintenant · ● Détente · Jeux vidéo » ou « Il y a 7 jours · ▼ Actif · Coder » (le triangle).
class HoursMomentLine extends StatelessWidget {
  final WeekHours h;
  final bool now;
  final double labelWidth;
  const HoursMomentLine({super.key, required this.h, required this.now, required this.labelWidth});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final kind = now ? h.nowKind : h.pastKind;
    final col = hoursKindColor(kind, h);
    return Row(children: [
      SizedBox(width: labelWidth, child: Text(now ? 'Maintenant' : 'Il y a 7 jours', style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .6)))),
      SizedBox(
        width: 16,
        child: now
            ? Align(alignment: Alignment.centerLeft, child: Container(width: 9, height: 9, decoration: BoxDecoration(color: col, shape: BoxShape.circle)))
            : Align(alignment: Alignment.centerLeft, child: CustomPaint(size: const Size(10, 8), painter: _TrianglePainter(cs.onSurface))),
      ),
      Expanded(
        child: Text(hoursMomentLabel(kind, now ? h.nowName : h.pastName, now: now),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: hoursKindInk(kind, h))),
      ),
    ]);
  }
}

/// Les deux lignes de demain (heures actives) : sans chrono, ou pendant un chrono actif.
bool hoursShowsTomorrow(WeekHours h) => h.nowKind == HoursKind.free || isActiveKind(h.nowKind);

/// « Demain si rien · ↘ 55 h actives · −12 h 27 » ou, [full], « Demain à fond · ↗ 79 h actives · +11 h 33 ».
class HoursTomorrowLine extends StatelessWidget {
  final WeekHours h;
  final bool full;
  final double labelWidth;
  const HoursTomorrowLine({super.key, required this.h, required this.labelWidth, this.full = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final col = full || h.leavingMin <= 0 ? kHoursActive : kHoursLoss;
    final icon = full ? Icons.north_east_rounded : (h.leavingMin > 0 ? Icons.south_east_rounded : Icons.east_rounded);
    return Row(children: [
      SizedBox(width: labelWidth, child: Text(full ? 'Demain à fond' : 'Demain si rien', style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .6)))),
      SizedBox(width: 16, child: Align(alignment: Alignment.centerLeft, child: Icon(icon, size: 12, color: col))),
      Expanded(
        child: Text(full ? hoursFullLabel(h) : hoursTomorrowLabel(h),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: col)),
      ),
    ]);
  }
}

/// Le triangle du cadran, en petit, pointe en bas.
class _TrianglePainter extends CustomPainter {
  final Color color;
  _TrianglePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close(),
      Paint()..color = color);

  @override
  bool shouldRepaint(covariant _TrianglePainter o) => o.color != color;
}


/// La feuille des 7 derniers jours (maquette validée 2026-12-30, « Allégée ») : ce que la carte ne dit plus. Deux
/// onglets, « Ma semaine » et « Les 25 rangs » ([ranks] : ouverte sur les rangs).
Future<void> showWeekHoursSheet(BuildContext context, AppLogic logic, {bool ranks = false}) {
  return showFiche<void>(context, builder: (ctx, scroll) => _WeekHoursSheet(logic: logic, scroll: scroll, ranks: ranks));
}

class _WeekHoursSheet extends StatefulWidget {
  final AppLogic logic;
  final ScrollController scroll;
  final bool ranks;
  const _WeekHoursSheet({required this.logic, required this.scroll, required this.ranks});

  @override
  State<_WeekHoursSheet> createState() => _WeekHoursSheetState();
}

class _WeekHoursSheetState extends State<_WeekHoursSheet> {
  final _meKey = GlobalKey();
  late bool _ranks = widget.ranks;
  bool _help = false;

  AppLogic get logic => widget.logic;

  @override
  void initState() {
    super.initState();
    if (_ranks) _showMe();
  }

  /// La liste arrive sur le rang du moment, un peu au-dessus du milieu : ceux à gagner se voient au-dessus.
  void _showMe() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final me = _meKey.currentContext;
        if (me != null) Scrollable.ensureVisible(me, alignment: .4);
      });

  void _go(bool ranks) {
    if (ranks == _ranks) return;
    setState(() => _ranks = ranks);
    if (widget.scroll.hasClients) widget.scroll.jumpTo(0);
    if (ranks) _showMe();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final h = weekHoursNow(logic, DateTime.now());
    Widget tab(String key, String label, bool ranks) {
      final on = _ranks == ranks;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            key: ValueKey(key),
            borderRadius: BorderRadius.circular(10),
            onTap: () => _go(ranks),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(color: on ? cs.onSurface.withValues(alpha: .13) : null, borderRadius: BorderRadius.circular(10)),
              child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: on ? cs.onSurface : cs.onSurface.withValues(alpha: .65))),
            ),
          ),
        ),
      );
    }

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const FicheHeader(title: 'Tes 7 derniers jours', info: InfoDot(kRuleHoursRank)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .06), borderRadius: BorderRadius.circular(13)),
            child: Material(
              color: Colors.transparent,
              child: Row(children: [tab('week-hours-tab-week', 'Ma semaine', false), tab('week-hours-tab-ranks', 'Les $kRankMax rangs', true)]),
            ),
          ),
        ]),
      ),
      Expanded(
        child: ListView(
          controller: widget.scroll,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: _ranks ? _ranksTab(context, h) : _weekTab(context, h),
        ),
      ),
    ]);
  }

  List<Widget> _ranksTab(BuildContext context, WeekHours h) {
    final mute = Theme.of(context).colorScheme.onSurface.withValues(alpha: .7);
    final now = hoursRankNow(logic, h);
    final found = ranksFound(now.rank.level, now.top);
    return [
      Text('$found ${found > 1 ? 'rangs découverts' : 'rang découvert'}${found > 0 ? ' · ton record : ${spanExact(rankFloorMin(found))}' : ''}',
          key: const ValueKey('rank-known'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kRankGold)),
      if (now.frozen)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('Figé pendant Le minimum : ton rang ne monte ni ne descend.', key: const ValueKey('hours-rank-frozen'), style: TextStyle(fontSize: 12.5, color: mute)),
        ),
      const SizedBox(height: 10),
      RankStoryRow(
          story: rankStoryNow(logic, h, DateTime.now()),
          onTap: () => showRankStory(context, listenable: logic.listenable, story: () => rankStoryNow(logic, weekHoursNow(logic, DateTime.now()), DateTime.now()))),
      _link('week-hours-progress', 'Ma progression au fil des mois ›', () => showHoursRankSheet(context, logic, h, progressOnly: true)),
      RankRows(logic: logic, h: h, meKey: _meKey),
    ];
  }

  Widget _link(String key, String label, VoidCallback onTap) => Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          key: ValueKey(key),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHoursActive)),
          ),
        ),
      );

  List<Widget> _weekTab(BuildContext context, WeekHours h) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .7);
    // Le domaine qui donne sa couleur à la partie : « surtout Business ».
    String mostly(HoursKind k, String otherwise) {
      final id = h.topDomain[k];
      for (final d in logic.state.domains) {
        if (d.id == id) return 'surtout ${d.name}';
      }
      return otherwise;
    }

    final parts = [
      ('project', 'Projets', mostly(HoursKind.active, 'travail, argent, entretien'), h.projectMin, hoursKindColor(HoursKind.active, h)),
      ('well', 'Bien-être', mostly(HoursKind.well, 'toi, repas et douche compris'), h.wellMin, hoursKindColor(HoursKind.well, h)),
      ('sleep', 'Sommeil', 'tes nuits', h.sleepMin, hoursKindColor(HoursKind.sleep, h)),
      ('leisure', 'Détente', mostly(HoursKind.leisure, 'pour souffler, t’amuser'), h.leisureMin, hoursKindColor(HoursKind.leisure, h)),
      ('free', 'Libre', 'pas encore tracé', h.untrackedMin, kHoursFree.withValues(alpha: .55)),
    ];
    final most = parts.fold(1, (m, p) => math.max(m, p.$4));
    Widget part((String, String, String, int, Color) p) => Padding(
          key: ValueKey('week-part-${p.$1}'),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(p.$2, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Expanded(child: Text(p.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: mute))),
              const SizedBox(width: 8),
              Text(spanExact(p.$4), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 7,
                child: ColoredBox(
                  color: cs.onSurface.withValues(alpha: .08),
                  child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: p.$4 / most, child: ColoredBox(color: p.$5)),
                ),
              ),
            ),
          ]),
        );

    final frozen = hoursRankNow(logic, h).frozen;
    final me = rankLevelOf(h.activeMin);
    Widget tomorrow(String key, String label, int min, Color Function(int level) color) {
      final level = rankLevelOf(min);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: mute))),
          Text('${spanExact(min)} actives · ${frozen ? 'rang figé' : 'rang $level'}',
              key: ValueKey(key), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color(level))),
        ]),
      );
    }

    return [
      Center(child: WeekHoursGauge(h: h, size: 250)),
      Center(
        child: Column(children: [
          Text(spanLabel(h.trackedMin), style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1)),
          const SizedBox(height: 4),
          Text('tracées sur 168 h', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: mute)),
        ]),
      ),
      const SizedBox(height: 20),
      const FicheTitle('OÙ VA TON TEMPS'),
      const SizedBox(height: 2),
      for (final p in parts) part(p),
      if (leisureActivityIds.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('Pour compter tes loisirs à part, crée un domaine (« Chill », « Loisirs »…) ou donne la nature Détente à un domaine existant : appui long sur sa tuile.',
              key: const ValueKey('week-hours-leisure-hint'), style: TextStyle(fontSize: 12.5, height: 1.4, color: mute)),
        ),
      _link('week-hours-sort', 'Ranger mes domaines ›', () async {
        await showActiveSides(context, logic);
        if (mounted) setState(() {});
      }),
      const SizedBox(height: 8),
      const FicheTitle('DEMAIN, À LA MÊME HEURE'),
      const SizedBox(height: 4),
      tomorrow('week-hours-sheet-tomorrow', 'Si tu ne fais rien', h.tomorrowActiveMin, (l) => l < me ? kHoursLoss : cs.onSurface),
      tomorrow('week-hours-sheet-full', 'À fond', h.fullTomorrowActiveMin, (_) => kHoursActive),
      const SizedBox(height: 18),
      const FicheTitle('L’AIGUILLE ET LE TRIANGLE'),
      const SizedBox(height: 8),
      HoursMomentLine(h: h, now: true, labelWidth: 104, key: const ValueKey('week-hours-sheet-now')),
      const SizedBox(height: 6),
      HoursMomentLine(h: h, now: false, labelWidth: 104, key: const ValueKey('week-hours-sheet-past')),
      const SizedBox(height: 4),
      _link('week-hours-help', _help ? 'Fermer l’explication' : 'Comment lire la jauge ›', () => setState(() => _help = !_help)),
      if (_help)
        Text(
            'L’aiguille est grise quand rien ne tourne : elle montre où tes heures actives retombent demain si tu ne fais rien. Avec un chrono, elle va au bout de la partie qui tourne et prend sa couleur. Le triangle montre ce que tu faisais il y a 7 jours à la même minute. '
            'Chaque partie a la couleur du domaine qui y pèse le plus ; le bout foncé est ce qui sort d’ici demain si tu ne fais rien.',
            key: const ValueKey('week-hours-reading'),
            style: TextStyle(fontSize: 13, height: 1.45, color: mute)),
    ];
  }
}

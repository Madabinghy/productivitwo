import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/utils/active_sides.dart' show wellShareSentence;
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart' show kBLine, kBSurface, kBText, kBText2, kBText3;
import 'package:productivitwo_v1/widgets/active_sides_view.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show showFiche, FicheHeader, FicheTitle;
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart';
import 'package:productivitwo_v1/widgets/rank_plan_sheet.dart';

/// Les 168 dernières heures en compteur (maquette validée 2026-11-11) : carte en tête d'Organisation, feuille en grand au tap.
/// Redessiné le 2026-11-18 (maquette « Couleurs de la jauge », choix user) : palette plus vive, temps libre en tirets,
/// une graduation par jour, et « le socle d'abord » : sommeil → détente → bien-être → projets.
/// Aiguille et repère (maquette validée 2026-11-19) : l'aiguille suit ce qui tourne maintenant, le triangle blanc
/// dit ce qui tournait il y a 7 jours à la même minute.
/// L'aiguille qui redescend (maquette validée 2026-11-19, demande user) : sans chrono, l'aiguille quitte les tirets et
/// se pose DANS le vert, là où il s'arrêtera demain à la même heure si rien n'est fait ; le bout du vert qui la
/// dépasse passe en foncé (ce qui sort de la fenêtre d'ici là).
/// Partie verte éclaircie (2026-12-30, demande user : « on ne sait plus à quoi correspondent les différents traits ») :
/// le foncé ne veut dire qu'une chose, ce qui part demain si rien ; plus de crans, de trait doré, de bande « à fond ».
/// L'aiguille suit ce que tu fais (maquette validée 2026-11-20) : chrono actif = elle montre demain à fond.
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
  if (own != null) return softDomainColor(Color(own));
  return _baseKindColor(k);
}

/// La teinte du domaine, dans la douceur des couleurs d'origine de la jauge (retour user 2026-12-30 : « un côté apaisant ») :
/// on garde la teinte, on ramène l'intensité et la clarté à celles de [kHoursWell], [kHoursSleep], [kHoursLeisure].
Color softDomainColor(Color c) {
  final x = HSLColor.fromColor(c);
  return x.withSaturation(x.saturation < .12 ? x.saturation : x.saturation.clamp(.6, .85)).withLightness(x.lightness.clamp(.65, .76)).toColor();
}

/// Le léger dégradé d'une partie : sa couleur, qui s'éclaircit vers la fin.
Color hoursGlow(Color c) => Color.lerp(c, Colors.white, .32)!;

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
/// L'aiguille suit ce que tu fais (maquette validée 2026-11-20, variante A) : sommeil, détente →
/// au bout du morceau en cours, qui s'éclaire ; sans chrono → elle recule dans le vert, là où il s'arrêtera demain
/// à la même heure si rien n'est fait ([GaugeLayout.idleAt]), le bout du vert qui la dépasse est foncé ; chrono
/// ACTIF → elle passe de l'autre côté, là où le vert arrivera demain à fond ([GaugeLayout.fullAt], 24 h moins
/// la nuit). Le triangle blanc se pose de la
/// même façon sur ce qui tournait il y a 7 jours : alignés = tu fais pareil.
///
/// Deux façons de changer de place (demande user 2026-11-21) :
/// - un chrono ACTIF qui démarre ou s'arrête (sans chrono ↔ actif, les deux bouts du vert) : l'aiguille monte ou
///   redescend en une minute ([kNeedleTravel]) ;
/// - un changement de MODE vers ou depuis la détente ou le sommeil : elle fait un tour entier,
///   se pose sur le morceau en dépassant un peu puis revient ([kNeedleSpin]), pendant qu'un rond à la couleur du
///   mode s'ouvre au centre.
const kNeedleTravel = Duration(seconds: 60);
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

class _WeekHoursGaugeState extends State<WeekHoursGauge> with SingleTickerProviderStateMixin {
  // Le battement de CETTE jauge : coupé quand son onglet est caché, il ne sert qu'à redessiner pendant le trajet.
  late final Ticker _beat;
  late GaugeLayout _layout = gaugeLayout(widget.h);
  bool _attached = false;

  double get _target => _layout.marks[widget.h.nowKind]!;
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
  }

  @override
  void dispose() {
    HoursNeedle._moves.removeListener(_follow);
    _beat.dispose();
    if (_attached) HoursNeedle._detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return CustomPaint(
      size: Size(widget.size, widget.size * .76),
      painter: _GaugePainter(widget.h, _layout,
          track: cs.onSurface.withValues(alpha: .09), needle: cs.onSurface, hole: cs.surface),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final WeekHours h;
  final GaugeLayout g;
  final Color track, needle, hole;
  _GaugePainter(this.h, this.g, {required this.track, required this.needle, required this.hole})
      : super(repaint: HoursNeedle.moves);

  /// Où est l'aiguille en ce moment (elle glisse vers `g.marks[h.nowKind]`) : la même pour toutes les jauges.
  double get needleAt => HoursNeedle.angle;

  static const _start = kGaugeStart;
  static const _sweep = kGaugeSweep;
  static const _deg = math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = w * .067;
    final r = w * .358;
    final c = Offset(w / 2, w * .467);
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
      // La couleur s'éclaircit doucement le long du morceau.
      canvas.drawArc(
          rect,
          arc.start,
          arc.len,
          false,
          band(col)
            ..shader = SweepGradient(
              colors: [col, hoursGlow(col)],
              endAngle: math.max(arc.len, .01),
              transform: GradientRotation(arc.start),
            ).createShader(rect));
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
    final pa = g.marks[h.pastKind]!;
    final t0 = at(r + stroke / 2 + w * .008, pa), tb = at(r + stroke / 2 + w * .05, pa);
    final side = Offset(math.cos(pa + math.pi / 2), math.sin(pa + math.pi / 2)) * (w * .023);
    canvas.drawPath(
        Path()
          ..moveTo(t0.dx, t0.dy)
          ..lineTo(tb.dx + side.dx, tb.dy + side.dy)
          ..lineTo(tb.dx - side.dx, tb.dy - side.dy)
          ..close(),
        Paint()..color = needle);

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

    // L'aiguille, effilée. Sans chrono ou en actif, elle montre demain : elle traverse la bande.
    final na = needleAt;
    final tip = at(idle || working ? r + stroke / 2 + w * .004 : r - w * .008, na);
    final b1 = at(w * .022, na + math.pi / 2), b2 = at(w * .022, na - math.pi / 2);
    canvas.drawPath(
        Path()
          ..moveTo(b1.dx, b1.dy)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(b2.dx, b2.dy)
          ..close(),
        Paint()..color = needle);
    canvas.drawCircle(c, w * .042, Paint()..color = hole);
    canvas.drawCircle(
        c,
        w * .042,
        Paint()
          ..color = needle
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.8, w * .015));
    canvas.drawCircle(c, w * .018, Paint()..color = hoursKindColor(h.nowKind, h));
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
                    TextSpan(text: spanLabel(h.activeMin), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: cs.onSurface)),
                    TextSpan(text: ' actives', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: mute)),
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
                  Text('${hoursLabel(h.trackedMin)} / 168 h tracées', style: TextStyle(fontSize: 12.5, color: mute)),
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
/// jauge, ▼ ce qui tournait il y a 7 jours et les heures actives (tap = la feuille des 7 jours).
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
    final gaugeLabel = 'Tes 7 derniers jours · ${spanLabel(h.activeMin)} actives · rang ${r.level}, ${r.name}${rn.frozen ? ' (figé)' : ''} · maintenant : ${hoursMomentLabel(h.nowKind, h.nowName, now: true)}'
        '${tomorrow ? ' · demain si rien : ${hoursTomorrowLabel(h)} · demain à fond : ${hoursFullLabel(h)}' : ''}'
        ' · il y a 7 jours : ${hoursMomentLabel(h.pastKind, h.pastName)}';
    void openPlan() => showRankPlanSheet(context, logic, h, schedules: schedules, now: now);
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
                // Le titre du rang ouvre tous les rangs ; le reste de la carte, la stratégie.
                Semantics(
                  button: true,
                  label: 'Rang ${r.level} sur $kRankMax, ${r.name} · touche pour voir tous les rangs',
                  child: InkWell(
                    key: const ValueKey('rank-tile-title'),
                    onTap: () => showHoursRankSheet(context, logic, h),
                    child: ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 4, 5),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text('7 JOURS · RANG ${r.level} SUR $kRankMax${rn.frozen ? ' ❄' : ''}',
                              key: const ValueKey('rank-tile-level'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10.5, height: 1.2, letterSpacing: .9, fontWeight: FontWeight.w800, color: kRankGold)),
                          const SizedBox(height: 5),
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
                      padding: const EdgeInsets.fromLTRB(2, 8, 8, 2),
                      child: Center(
                        child: SizedBox(
                          width: 124,
                          height: 122,
                          child: Stack(alignment: Alignment.center, children: [
                            // En haut, ▼ ce qui tournait il y a 7 jours (le triangle du cadran) ; la jauge descend
                            // un peu pour lui faire la place. Sous l'aiguille, les heures actives des 7 jours.
                            Padding(padding: const EdgeInsets.only(top: 14), child: WeekHoursGauge(h: h, size: 106)),
                            Positioned(
                              top: 0,
                              left: 4,
                              right: 4,
                              child: Row(key: const Key('hours-tile-past'), mainAxisAlignment: MainAxisAlignment.center, children: [
                                CustomPaint(size: const Size(7, 6), painter: _TrianglePainter(Colors.white)),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(hoursPastShort(h),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textScaler: TextScaler.noScaling,
                                      style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          height: 1,
                                          color: h.pastKind == HoursKind.free ? Colors.white.withValues(alpha: .45) : hoursKindInk(h.pastKind, h))),
                                ),
                              ]),
                            ),
                            Positioned(
                              bottom: 8,
                              child: Text(spanLabel(h.activeMin),
                                  key: const Key('hours-tile-active'),
                                  maxLines: 1,
                                  textScaler: TextScaler.noScaling,
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kBText, height: 1)),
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
          onTap: () => showActiveSides(context, logic),
          child: Padding(padding: const EdgeInsets.fromLTRB(14, 9, 14, 6), child: ActiveSidesBar(h: h, level: r.level)),
        ),
        // Le reste de la semaine : sommeil et détente sur 68 h, et ce qui est tracé en tout ; tap = le détail des 7 jours.
        InkWell(
          key: const ValueKey('hours-rest'),
          onTap: () => showWeekHoursSheet(context, logic),
          child: Padding(padding: const EdgeInsets.fromLTRB(14, 7, 14, 9), child: RestBar(h: h)),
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

/// « Maintenant · ● Détente · Jeux vidéo » (le point de l'aiguille) ou « Il y a 7 jours · ▼ Actif · Coder » (le triangle).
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

/// Les deux lignes de demain s'affichent quand l'aiguille parle de demain : sans chrono, ou pendant un chrono actif.
bool hoursShowsTomorrow(WeekHours h) => h.nowKind == HoursKind.free || isActiveKind(h.nowKind);

/// « Demain si rien · ↘ 55 h · −12 h 27 » (où va l'aiguille sans chrono) ou, [full], « Demain à fond · ↗ 79 h ·
/// +11 h 33 » (où elle va pendant un chrono actif).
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

const _dayLetters = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
const _dayNames = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

Future<void> showWeekHoursSheet(BuildContext context, AppLogic logic) {
  return showFiche<void>(context, builder: (ctx, scroll) => _WeekHoursSheet(logic: logic, scroll: scroll));
}

class _WeekHoursSheet extends StatefulWidget {
  final AppLogic logic;
  final ScrollController scroll;
  const _WeekHoursSheet({required this.logic, required this.scroll});

  @override
  State<_WeekHoursSheet> createState() => _WeekHoursSheetState();
}

class _WeekHoursSheetState extends State<_WeekHoursSheet> {
  AppLogic get logic => widget.logic;
  ScrollController get scroll => widget.scroll;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final h = weekHoursNow(logic, DateTime.now());
    final leisure = h.dayLeisure.sublist(h.dayLeisure.length - 7);
    final well = h.dayWell.sublist(h.dayWell.length - 7);
    // Les 7 derniers jours calendaires (le plus ancien, en partie dans la fenêtre, n'a pas de barre).
    final days = h.days.sublist(h.days.length - 7);
    final values = h.dayActive.sublist(h.dayActive.length - 7);
    final maxV = [for (var i = 0; i < 7; i++) values[i] + leisure[i]].fold<int>(60, math.max);
    final best = () {
      var b = -1;
      for (var i = 0; i < values.length; i++) {
        if (values[i] > 0 && (b < 0 || values[i] > values[b])) b = i;
      }
      return b;
    }();
    // Le domaine qui donne sa couleur à la partie : « surtout Business ».
    String mostly(HoursKind k, String otherwise) {
      final id = h.topDomain[k];
      for (final d in logic.state.domains) {
        if (d.id == id) return 'surtout ${d.name}';
      }
      return otherwise;
    }

    Widget row(Color col, String label, String hint, int min) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600))),
            Flexible(child: Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: mute))),
            SizedBox(width: 60, child: Text(spanLabel(min), textAlign: TextAlign.right, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700))),
          ]),
        );
    return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
      const FicheHeader(title: 'Tes 7 derniers jours', chip: '168 h glissantes', chipColor: kHoursActive),
      const SizedBox(height: 6),
      Text('La fenêtre glisse : maintenant moins 7 jours.', style: TextStyle(fontSize: 13, color: mute)),
      const SizedBox(height: 14),
      Center(child: WeekHoursGauge(h: h, size: 300)),
      Center(
        child: Column(children: [
          Text(spanLabel(h.activeMin), style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1)),
          const SizedBox(height: 4),
          Text('actives sur 7 jours', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: mute)),
          // Tout compris (demande user 2026-11-23) : le total tracé sur les 168 h, puis de quoi il est fait.
          const SizedBox(height: 12),
          Text.rich(
            key: const ValueKey('week-hours-sheet-tracked'),
            TextSpan(children: [
              TextSpan(text: 'Tout compris : ', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: mute)),
              TextSpan(text: hoursLabel(h.trackedMin), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cs.onSurface)),
              TextSpan(text: ' tracées sur 168 h', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: mute)),
            ]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 3),
          Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 1, children: [
            if (h.projectMin > 0) _sheetPart('${spanLabel(h.projectMin)} de projets', hoursKindInk(HoursKind.active, h)),
            if (h.wellMin > 0) _sheetPart('${spanLabel(h.wellMin)} de bien-être', hoursKindInk(HoursKind.well, h)),
            if (h.sleepMin > 0) _sheetPart('${spanLabel(h.sleepMin)} de sommeil', hoursKindInk(HoursKind.sleep, h)),
            if (h.leisureMin > 0) _sheetPart('${spanLabel(h.leisureMin)} de détente', hoursKindInk(HoursKind.leisure, h)),
            if (h.untrackedMin > 0) _sheetPart('${spanLabel(h.untrackedMin)} libres', kHoursFree),
          ]),
        ]),
      ),
      const SizedBox(height: 14),
      // Le rang : un toutes les 4 h actives ; tap = l'échelle.
      HoursRankBlock(logic: logic, h: h),
      const SizedBox(height: 12),
      // Les deux côtés des heures actives, et la porte du rangement des domaines (2026-12-29).
      Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .05), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ActiveSidesBar(h: h, level: hoursRankNow(logic, h).rank.level),
          const SizedBox(height: 9),
          Text(wellShareSentence(h.wellMin, h.activeMin), key: const ValueKey('week-hours-share'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.35)),
          InkWell(
            key: const ValueKey('week-hours-sort'),
            onTap: () async {
              await showActiveSides(context, logic);
              if (mounted) setState(() {});
            },
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Ranger mes domaines ›', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kHoursActive)),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      // L'aiguille et le triangle, en clair, puis ce que ça change : la minute d'il y a 7 jours sort, celle de maintenant entre.
      Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .05), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          HoursMomentLine(h: h, now: true, labelWidth: 104, key: const ValueKey('week-hours-sheet-now')),
          const SizedBox(height: 4),
          HoursMomentLine(h: h, now: false, labelWidth: 104, key: const ValueKey('week-hours-sheet-past')),
          if (hoursShowsTomorrow(h)) ...[
            const SizedBox(height: 4),
            HoursTomorrowLine(h: h, labelWidth: 104, key: const ValueKey('week-hours-sheet-tomorrow')),
            const SizedBox(height: 4),
            HoursTomorrowLine(h: h, full: true, labelWidth: 104, key: const ValueKey('week-hours-sheet-full')),
          ],
          const SizedBox(height: 8),
          Text(hoursMoveSentence(h.nowKind, h.pastKind), key: const ValueKey('week-hours-move'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.35)),
        ]),
      ),
      const SizedBox(height: 12),
      // Comment lire le compteur : ses deux repères et ses couleurs.
      Text.rich(
        TextSpan(style: TextStyle(fontSize: 12.5, height: 1.45, color: mute), children: [
          TextSpan(text: 'L\'aiguille', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface)),
          const TextSpan(
              text: ' suit ce que tu fais. Un chrono actif qui démarre ou s\'arrête : elle monte ou redescend en une minute. Détente, sommeil : elle fait un tour et se pose dessus. Sans chrono, elle recule dans tes heures actives, là où elles s\'arrêteront demain à la même heure si tu ne '
                  'fais rien : la partie foncée est ce qui sort de ta fenêtre d\'ici là. Dès qu\'un chrono actif tourne, elle passe de l\'autre côté, dans ton temps libre : '
                  'là où tu arriveras demain si tu y vas à fond, c\'est-à-dire tout le temps d\'ici là sauf ta nuit. C\'est un plafond. '),
          TextSpan(text: 'Le triangle blanc', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface)),
          const TextSpan(
              text: ' montre de la même façon ce que tu faisais il y a 7 jours à la même minute (rien de tracé : il se pose là où va l\'aiguille sans chrono ; actif : dans ton temps libre) : '
                  'c\'est la minute qui sort de ta fenêtre. Alignés, tu fais pareil. '),
          TextSpan(text: 'Les couleurs', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface)),
          const TextSpan(text: ' sont celles de tes domaines : chaque partie prend la couleur du domaine qui y pèse le plus sur ces 7 jours. '),
          TextSpan(text: 'Tes heures actives', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface)),
          TextSpan(text: ', projets et bien-être, touchent ton temps libre et grandissent dedans : ${hoursLabel(h.trackedMin)} tracées sur 168. '),
          TextSpan(text: 'Les 7 jours d\'avant', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface)),
          TextSpan(text: ' : ${hoursLabel(h.prevActiveMin)} actives · ${_deltaLabel(h.deltaMin)}.'),
        ]),
        key: const ValueKey('week-hours-reading'),
      ),
      const SizedBox(height: 14),
      row(hoursKindColor(HoursKind.active, h), 'Projets', mostly(HoursKind.active, 'ce que tu construis'), h.projectMin),
      row(hoursKindColor(HoursKind.well, h), 'Bien-être', mostly(HoursKind.well, 'toi, repas compris'), h.wellMin),
      row(hoursKindColor(HoursKind.sleep, h), 'Sommeil', mostly(HoursKind.sleep, 'tes nuits, tes siestes'), h.sleepMin),
      row(hoursKindColor(HoursKind.leisure, h), 'Détente', leisureActivityIds.isEmpty ? 'aucun domaine' : mostly(HoursKind.leisure, 'loisirs, jeux'), h.leisureMin),
      row(kHoursFree, 'Libre', 'pas encore investi', h.untrackedMin),
      if (leisureActivityIds.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Pour compter ton temps de détente à part : crée un domaine (Détente, Loisirs, Chill…) ou donne la nature Détente à un domaine, par appui long sur sa tuile.',
              key: const ValueKey('week-hours-leisure-hint'), style: TextStyle(fontSize: 12.5, color: mute)),
        )
      else if (h.leisureMin > 0 || h.prevLeisureMin > 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Détente : ${spanLabel(h.leisureMin)} sur 7 jours · ${spanLabel(h.prevLeisureMin)} les 7 jours d\'avant.', style: TextStyle(fontSize: 12.5, color: mute)),
        ),
      const SizedBox(height: 14),
      FicheTitle(h.leisureMin > 0 ? 'JOUR PAR JOUR · ACTIF ET DÉTENTE' : 'JOUR PAR JOUR · HEURES ACTIVES'),
      const SizedBox(height: 8),
      SizedBox(
        height: 130,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                // Toujours sur une ligne, réduite si la colonne est étroite : sur deux lignes (« 57 min »), un jour
                // qui empile détente et actif débordait de la hauteur.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(values[i] == 0 ? '' : spanLabel(values[i]),
                      maxLines: 1, softWrap: false, style: TextStyle(fontSize: 11, color: i == 6 ? cs.onSurface : mute, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 4),
                if (leisure[i] > 0)
                  Container(
                    width: 26,
                    height: math.max(3, 80 * leisure[i] / maxV),
                    margin: const EdgeInsets.only(bottom: 2),
                    decoration: BoxDecoration(color: hoursKindColor(HoursKind.leisure, h).withValues(alpha: i == 6 ? 1 : .75), borderRadius: BorderRadius.circular(4)),
                  ),
                Container(
                  width: 26,
                  height: math.max(4, 80 * values[i] / maxV),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .08), borderRadius: BorderRadius.circular(5)),
                  foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: i == 6 ? Border.all(color: cs.onSurface, width: 1.5) : null),
                  // Les projets en bas, le bien-être dessus.
                  child: values[i] == 0
                      ? null
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (well[i] > 0) Expanded(flex: well[i], child: ColoredBox(color: hoursKindColor(HoursKind.well, h).withValues(alpha: i == 6 ? 1 : .75))),
                          if (values[i] > well[i]) Expanded(flex: values[i] - well[i], child: ColoredBox(color: hoursKindColor(HoursKind.active, h).withValues(alpha: i == 6 ? 1 : .75))),
                        ]),
                ),
                const SizedBox(height: 6),
                Text(_dayLetters[days[i].weekday - 1], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: i == 6 ? cs.onSurface : mute)),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: kHoursActive.withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('TA ZONE D\'ACCÉLÉRATION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: kHoursActive)),
          const SizedBox(height: 4),
          Text('≈ ${hoursLabel(h.perDayMin.round())} actives par jour', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          if (best >= 0) Text('Ton meilleur jour : ${_dayNames[days[best].weekday - 1]}, ${hoursLabel(values[best])}.', style: TextStyle(fontSize: 12.5, color: mute)),
          Text(
              h.leavingMin > 0
                  ? 'D\'ici demain, ${hoursLabel(h.leavingMin)} actives sortent de la fenêtre : il faudra les refaire pour ne pas redescendre.'
                  : 'Rien d\'actif ne sort de la fenêtre d\'ici demain : tout ce que tu fais d\'actif fait grandir ton total.',
              style: TextStyle(fontSize: 12.5, color: mute)),
        ]),
      ),
    ]);
  }
}

Widget _sheetPart(String text, Color color) => Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color));

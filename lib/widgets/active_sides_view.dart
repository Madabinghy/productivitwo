import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/life_nature_store.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/active_sides.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/week_priority.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show showFiche, FicheHeader;
import 'package:productivitwo_v1/widgets/weld.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show hoursKindColor, hoursKindInk, kRankGold;

/// Les heures actives sur l'échelle des rangs, les 25 rangs (100 h), en UNE barre à deux couleurs (maquette validée 2026-12-29, choix B) :
/// les projets puis le bien-être, chacun à la couleur du domaine qui y pèse le plus. Un seul rang : il compte les deux.
class ActiveSidesBar extends StatelessWidget {
  final WeekHours h;

  /// Le rang affiché (figé pendant Le minimum).
  final int level;

  /// Le sommeil à dépasser, en minutes : un trait blanc sur la barre (null = pas de trait).
  final int? goalMin;

  /// Le meilleur rang jamais atteint : une petite coupe au-dessus de sa case (null = pas de coupe).
  final int? best;

  /// Sur la carte d'Aujourd'hui : la barre seule ; le détail est dans la feuille des 7 jours.
  final bool compact;
  const ActiveSidesBar({super.key, required this.h, required this.level, this.goalMin, this.best, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final mute = Theme.of(context).colorScheme.onSurface.withValues(alpha: .7);
    // Un rang qui vient d'être battu compte tout de suite.
    final cup = best == null ? 0 : math.max(best!, level).clamp(0, kRankMax);
    return _Running(on: isActiveKind(h.nowKind), builder: (context, t) => Semantics(
      label: 'Heures actives ${spanExact(h.activeMin)}, rang $level sur $kRankMax${cup > 0 ? ', meilleur rang $cup' : ''} · projets ${spanExact(h.projectMin)} · bien-être ${spanExact(h.wellMin)}',
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(text: 'Heures actives ', children: [TextSpan(text: spanExact(h.activeMin), style: const TextStyle(fontWeight: FontWeight.w800))]),
                  maxLines: 1,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(text: 'rang ', children: [
                TextSpan(text: '$level', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kRankGold)),
                const TextSpan(text: ' / $kRankMax'),
              ]),
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mute),
            ),
          ]),
          if (cup > 0)
            // Sans hauteur en plus pour la carte : le vide au-dessus de l'icône mord sur l'interligne du titre.
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: SizedBox(
                height: 9,
                child: Row(children: [
                  if (cup > 1) Spacer(flex: cup - 1),
                  Expanded(
                    child: OverflowBox(
                      minHeight: 12,
                      maxHeight: 12,
                      alignment: Alignment.bottomCenter,
                      child: Icon(Icons.emoji_events_rounded, key: const ValueKey('active-sides-best'), size: 12, color: kRankGold.withValues(alpha: .8)),
                    ),
                  ),
                  if (cup < kRankMax) Spacer(flex: kRankMax - cup),
                ]),
              ),
            )
          else
            const SizedBox(height: 7),
          SizedBox(key: const ValueKey('active-sides-bar'), height: 14, child: CustomPaint(painter: _SidesPainter(h.projectMin, h.wellMin, hoursKindColor(HoursKind.active, h), hoursKindColor(HoursKind.well, h), goal: goalMin, running: h.nowKind, t: t))),
          if (!compact) ...[
            const SizedBox(height: 7),
            Wrap(spacing: 16, runSpacing: 2, children: [
              _part('active-sides-project', 'Projets', HoursKind.active, h.projectMin, h, t),
              _part('active-sides-well', 'Bien-être', HoursKind.well, h.wellMin, h, t),
            ]),
          ],
        ]),
      ),
    ));
  }
}

class _SidesPainter extends CustomPainter {
  final int project, well;
  final int? goal;
  final Color projectCol, wellCol;
  final HoursKind running;
  final ValueListenable<double>? t;
  _SidesPainter(this.project, this.well, this.projectCol, this.wellCol, {this.goal, required this.running, this.t}) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 1.5;
    const top = kRankMax * kRankStepMin;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5)));
    double x(int min) => size.width * math.min(1, min / top);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF22382E));
    canvas.drawRect(Rect.fromLTRB(0, 0, x(project), size.height), Paint()..color = projectCol);
    canvas.drawRect(Rect.fromLTRB(x(project), 0, x(project + well), size.height), Paint()..color = wellCol);
    if (running == HoursKind.active) _reflect(canvas, 0, x(project), size.height, t);
    if (running == HoursKind.well) _reflect(canvas, x(project), x(project + well), size.height, t);
    if (project > 0 && well > 0) _split(canvas, x(project), size.height);
    // Un cran par rang.
    final cut = Paint()..color = const Color(0xFF0E1813);
    for (var i = 1; i < kRankMax; i++) {
      canvas.drawRect(Rect.fromLTWH(size.width * i / kRankMax - gap / 2, 0, gap, size.height), cut);
    }
    canvas.restore();
    // Le sommeil à dépasser : un trait qui sort de la barre, pour ne pas le confondre avec un cran.
    if (goal != null && goal! <= top) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x(goal!) - 1, -4, x(goal!) + 1, size.height + 4), const Radius.circular(1)), Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _SidesPainter o) => o.project != project || o.goal != goal || o.well != well || o.projectCol != projectCol || o.wellCol != wellCol || o.running != running || o.t != t;
}

/// Le reflet (animation A, maquette validée 2026-12-30) : quand un chrono tourne, une lumière glisse dans la partie
/// qui se remplit, vers là où elle grandit, et le point de sa légende bat. Rien ne tourne = rien ne bouge.
/// Son battement est celui de la soudure de la jauge (`weld.dart`).
/// Donne à [builder] le battement du reflet tant que [on] ; null = à l'arrêt, ou animations coupées sur l'appareil.
class _Running extends StatefulWidget {
  final bool on;
  final Widget Function(BuildContext context, ValueListenable<double>? t) builder;
  const _Running({required this.on, required this.builder});

  @override
  State<_Running> createState() => _RunningState();
}

class _RunningState extends State<_Running> with SingleTickerProviderStateMixin {
  final _phase = ValueNotifier<double>(0);
  late final _loop = createTicker((_) => _phase.value = reflectBeats() % 1);
  bool _moves = false;

  void _sync() {
    _moves = widget.on && !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (_moves && !_loop.isActive) {
      _phase.value = reflectBeats() % 1;
      _loop.start();
    }
    if (!_moves) _loop.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Running old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _loop.dispose();
    _phase.dispose();
    super.dispose();
  }

  // À part du reste de la carte : seule la barre se redessine à chaque image.
  @override
  Widget build(BuildContext context) => RepaintBoundary(child: widget.builder(context, _moves ? _phase : null));
}

/// Le reflet dans la partie qui va de [from] à [to]. Sans battement ([t] null) : la partie est seulement plus claire.
void _reflect(Canvas canvas, double from, double to, double height, ValueListenable<double>? t) {
  if (to - from < 1) return;
  final part = Rect.fromLTRB(from, 0, to, height);
  if (t == null) {
    canvas.drawRect(part, Paint()..color = Colors.white.withValues(alpha: .3));
    return;
  }
  if (t.value >= kReflectEnd) return;
  final band = part.shift(Offset(part.width * reflectShift(t.value), 0));
  canvas.save();
  canvas.clipRect(part);
  canvas.drawRect(
      band,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00FFFFFF), Color(0x9CFFFFFF), Color(0x00FFFFFF)],
          stops: [.35, kReflectPeak, .72],
        ).createShader(band));
  canvas.restore();
}

/// Le point de la légende ; celui de la partie en cours émet un rond qui s'éteint.
class _DotPainter extends CustomPainter {
  final Color color;
  final ValueListenable<double>? t;
  _DotPainter(this.color, this.t) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    final v = (t?.value ?? 1) / .7;
    if (v < 1) {
      final e = Curves.easeOut.transform(v);
      canvas.drawCircle(c, r * (1 + 1.6 * e), Paint()..color = color.withValues(alpha: .7 * (1 - e)));
    }
    canvas.drawCircle(c, r, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _DotPainter o) => o.color != color || o.t != t;
}

/// La limite entre deux parts : elle se voit même si leurs domaines ont des couleurs proches.
void _split(Canvas canvas, double x, double height) => canvas.drawRect(Rect.fromLTWH(x - 1.5, 0, 3, height), Paint()..color = const Color(0xFFF2FBF6));

/// « ● Projets 28 h » : une part d'une barre, à sa couleur.
Widget _part(String key, String label, HoursKind kind, int min, WeekHours h, ValueListenable<double>? t) => Row(mainAxisSize: MainAxisSize.min, children: [
      CustomPaint(size: const Size.square(8), painter: _DotPainter(hoursKindColor(kind, h), kind == h.nowKind ? t : null)),
      const SizedBox(width: 6),
      Text.rich(
        TextSpan(text: '$label ', children: [TextSpan(text: spanExact(min), style: TextStyle(fontWeight: FontWeight.w800, color: hoursKindInk(kind, h)))]),
        key: ValueKey(key),
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3),
      ),
    ]);

/// Le reste de la semaine (maquette validée 2026-12-30) : les 68 h qui complètent les 100 h de la barre des rangs, avec ce
/// qui en est tracé en sommeil et en détente. Des cases de 4 h, alignées sur celles de l'autre barre ; le détail est dans
/// la feuille des 7 jours.
class RestBar extends StatelessWidget {
  final WeekHours h;
  const RestBar({super.key, required this.h});

  @override
  Widget build(BuildContext context) {
    final got = h.sleepMin + h.leisureMin;
    const cells = kRestHoursMin ~/ kRankStepMin;
    return _Running(on: h.nowKind == HoursKind.sleep || h.nowKind == HoursKind.leisure, builder: (context, t) => Semantics(
      label: 'Sommeil et détente ${spanExact(got)} sur 68 h · sommeil ${spanExact(h.sleepMin)} · détente ${spanExact(h.leisureMin)}',
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(text: 'Sommeil et détente ', children: [TextSpan(text: spanExact(got), style: const TextStyle(fontWeight: FontWeight.w800))]),
              maxLines: 1,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 7),
          Row(children: [
            Expanded(
              flex: cells,
              child: SizedBox(key: const ValueKey('rest-bar'), height: 14, child: CustomPaint(painter: _RestPainter(h.sleepMin, h.leisureMin, hoursKindColor(HoursKind.sleep, h), hoursKindColor(HoursKind.leisure, h), running: h.nowKind, t: t))),
            ),
            // Une heure prend la même largeur sur les deux barres : leurs longueurs se comparent.
            const Spacer(flex: kRankMax - cells),
          ]),
        ]),
      ),
    ));
  }
}

class _RestPainter extends CustomPainter {
  final int sleep, leisure;
  final Color sleepCol, leisureCol;
  final HoursKind running;
  final ValueListenable<double>? t;
  _RestPainter(this.sleep, this.leisure, this.sleepCol, this.leisureCol, {required this.running, this.t}) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 1.5;
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5)));
    // Au-delà de 68 h, les deux parts se partagent la barre pleine : la détente ne sort jamais du dessin.
    final top = math.max(kRestHoursMin, sleep + leisure);
    double x(int min) => size.width * min / top;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF22382E));
    canvas.drawRect(Rect.fromLTRB(0, 0, x(sleep), size.height), Paint()..color = sleepCol);
    canvas.drawRect(Rect.fromLTRB(x(sleep), 0, x(sleep + leisure), size.height), Paint()..color = leisureCol);
    if (running == HoursKind.sleep) _reflect(canvas, 0, x(sleep), size.height, t);
    if (running == HoursKind.leisure) _reflect(canvas, x(sleep), x(sleep + leisure), size.height, t);
    if (sleep > 0 && leisure > 0) _split(canvas, x(sleep), size.height);
    final cut = Paint()..color = const Color(0xFF0E1813);
    for (var m = kRankStepMin; m < kRestHoursMin; m += kRankStepMin) {
      canvas.drawRect(Rect.fromLTWH(size.width * m / kRestHoursMin - gap / 2, 0, gap, size.height), cut);
    }
  }

  @override
  bool shouldRepaint(covariant _RestPainter o) => o.sleep != sleep || o.leisure != leisure || o.sleepCol != sleepCol || o.leisureCol != leisureCol || o.running != running || o.t != t;
}

/// L'objectif du moment en court, à la place de la date en haut d'Aujourd'hui (demande user 2026-12-30) :
/// « −8 h 13 actives », puis en petit ce que le chrono en cours y fait et la détente gagnée. Toucher = l'objectif en entier, avec sa raison.
class WeekPriorityTitle extends StatelessWidget {
  final WeekHours h;
  final WeekPriority priority;

  /// Ouvre la feuille de l'objectif et ses activités ; null = l'objectif en entier seul.
  final VoidCallback? onTap;
  const WeekPriorityTitle({super.key, required this.h, required this.priority, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Les heures actives mêlent deux parties : pas la couleur d'une seule.
    final ink = priority.kind == HoursKind.active
        ? cs.onSurface
        : cs.brightness == Brightness.dark ? hoursKindInk(priority.kind, h) : hoursKindColor(priority.kind, h);
    final running = priority.running(h);
    return Semantics(
      button: true,
      label: '${priority.title}. ${priority.why}${running == null ? '' : ' ${running.$1} ${running.$2}.'}${priority.reserve > 0 ? ' ${priority.reserveLabel}.' : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap ?? () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), child: WeekPriorityLine(h: h, priority: priority))),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(priority.held ? Icons.check_circle_rounded : Icons.flag_rounded, size: 24, color: ink),
                const SizedBox(width: 6),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: priority.shortTime, style: TextStyle(color: cs.onSurface)),
                    TextSpan(text: ' ${priority.shortPart}', style: TextStyle(color: ink)),
                  ]),
                  maxLines: 1,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -.3),
                ),
              ]),
            ),
            if (running != null) _RunningLine(h: h, name: running.$1, says: running.$2, indent: 4),
            if (priority.reserve > 0) _ReserveLine(h: h, priority: priority, indent: 4),
          ]),
        ),
      ),
    );
  }
}

/// Pendant un chrono qui fait baisser l'objectif : « Louange compte · bien-être » (demande user 2027-01-01).
class _RunningLine extends StatelessWidget {
  final WeekHours h;
  final String name, says;
  final double indent;
  const _RunningLine({required this.h, required this.name, required this.says, this.indent = 0});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .7));
    return Padding(
      padding: EdgeInsets.only(left: indent, top: 2),
      child: FittedBox(
        key: const ValueKey('week-priority-running'),
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 16,
            child: Center(child: Container(width: 9, height: 9, decoration: BoxDecoration(color: hoursKindColor(h.nowKind, h), shape: BoxShape.circle))),
          ),
          const SizedBox(width: 10),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
          Text(' $says', maxLines: 1, style: style),
        ]),
      ),
    );
  }
}

/// La détente gagnée, discrète : « 4 h de détente en réserve » (un droit, jamais l'objectif).
class _ReserveLine extends StatelessWidget {
  final WeekHours h;
  final WeekPriority priority;
  final double indent;
  const _ReserveLine({required this.h, required this.priority, this.indent = 0});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = cs.brightness == Brightness.dark ? hoursKindInk(HoursKind.leisure, h) : hoursKindColor(HoursKind.leisure, h);
    return Padding(
      padding: EdgeInsets.only(left: indent, top: 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.weekend_rounded, size: 16, color: ink),
          const SizedBox(width: 10),
          Text(priority.reserveLabel,
              key: const ValueKey('week-priority-reserve'),
              maxLines: 1,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: .7))),
        ]),
      ),
    );
  }
}

/// L'objectif du moment en entier : ce qu'il faut faire grandir, et pourquoi.
class WeekPriorityLine extends StatelessWidget {
  final WeekHours h;
  final WeekPriority priority;
  const WeekPriorityLine({super.key, required this.h, required this.priority});

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: priority.kind == HoursKind.active ? Theme.of(context).colorScheme.onSurface : hoursKindColor(priority.kind, h), shape: BoxShape.circle)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(priority.title, key: const ValueKey('week-priority-title'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, height: 1.25)),
            const SizedBox(height: 2),
            Text(priority.why,
                key: const ValueKey('week-priority-why'),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.35, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .7))),
            if (priority.reserve > 0) ...[
              const SizedBox(height: 4),
              _ReserveLine(h: h, priority: priority),
              Text(priority.reserveWhy,
                  key: const ValueKey('week-priority-reserve-why'),
                  style: TextStyle(fontSize: 12.5, height: 1.35, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .6))),
            ],
          ]),
        ),
      ]);
}

/// « Ce qui compte pour toi » : chaque domaine d'un côté ou de l'autre.
Future<void> showActiveSides(BuildContext context, AppLogic logic) =>
    showFiche<void>(context, builder: (ctx, scroll) => ActiveSidesSheet(logic: logic, scroll: scroll));

class ActiveSidesSheet extends StatefulWidget {
  final AppLogic logic;
  final ScrollController scroll;

  /// Tests : l'heure à la place de l'horloge.
  final DateTime? now;
  const ActiveSidesSheet({super.key, required this.logic, required this.scroll, this.now});

  @override
  State<ActiveSidesSheet> createState() => _ActiveSidesSheetState();
}

class _ActiveSidesSheetState extends State<ActiveSidesSheet> {
  @override
  Widget build(BuildContext context) {
    final logic = widget.logic, st = widget.logic.state;
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .65);
    final now = widget.now ?? DateTime.now();
    logic.refreshLeisure();
    final h = weekHoursNow(logic, now);
    final byDomain = activeMinByDomain(sessions: st.sessions, activities: st.activities, now: now);
    final natures = LifeNatureStore.overrides;
    final domains = sidedDomains(st.domains, st.activities, natures)..sort((a, b) => (byDomain[b.id] ?? 0).compareTo(byDomain[a.id] ?? 0));
    Widget row(Domain d) {
      final well = isWellDomain(d, st.activities, natures: natures, sides: logic.activeSides);
      final min = byDomain[d.id] ?? 0;
      Widget choice(String text, bool value, Color col) {
        final on = well == value;
        return Semantics(
          button: true,
          selected: on,
          child: InkWell(
            key: ValueKey('side-${d.id}-${value ? kSideWell : kSideProject}'),
            borderRadius: BorderRadius.circular(11),
            onTap: on
                ? null
                : () {
                    logic.setActiveSide(d.id, value);
                    setState(() {});
                  },
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: BoxDecoration(color: on ? col.withValues(alpha: .2) : null, borderRadius: BorderRadius.circular(11), border: Border.all(color: on ? col : Colors.transparent)),
              child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? col : mute)),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              Text(min == 0 ? 'rien ces 7 jours' : spanExact(min), style: TextStyle(fontSize: 12.5, color: mute)),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .06), borderRadius: BorderRadius.circular(12)),
            child: IntrinsicHeight(
              child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                choice('Projets', false, hoursKindInk(HoursKind.active, h)),
                choice('Bien-être', true, hoursKindInk(HoursKind.well, h)),
              ]),
            ),
          ),
        ]),
      );
    }

    return ListView(controller: widget.scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
      const FicheHeader(title: 'Ce qui compte pour toi'),
      const SizedBox(height: 4),
      Text('Touche pour ranger un domaine d’un côté ou de l’autre.', style: TextStyle(fontSize: 13.5, color: mute)),
      const SizedBox(height: 16),
      ActiveSidesBar(h: h, level: hoursRankNow(logic, h).rank.level, best: logic.hoursRankTop),
      const SizedBox(height: 14),
      for (final d in domains) row(d),
      const SizedBox(height: 12),
      Text('Les repas et la douche comptent toujours dans Bien-être. Le sommeil, la sieste et la détente restent à part. Ton rang compte les deux côtés : ranger un domaine ne le change pas.',
          style: TextStyle(fontSize: 12.5, height: 1.4, color: mute)),
    ]);
  }
}

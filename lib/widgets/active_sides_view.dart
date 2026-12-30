import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/life_nature_store.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/active_sides.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show showFiche, FicheHeader;
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show hoursGlow, hoursKindColor, hoursKindInk, kRankGold;

/// Les heures actives sur l'échelle des 25 rangs, en UNE barre à deux couleurs (maquette validée 2026-12-29, choix B) :
/// les projets puis le bien-être, chacun à la couleur du domaine qui y pèse le plus. Un seul rang : il compte les deux.
class ActiveSidesBar extends StatelessWidget {
  final WeekHours h;

  /// Le rang affiché (figé pendant Le minimum).
  final int level;
  const ActiveSidesBar({super.key, required this.h, required this.level});

  @override
  Widget build(BuildContext context) {
    final mute = Theme.of(context).colorScheme.onSurface.withValues(alpha: .7);
    return Semantics(
      label: 'Heures actives ${spanExact(h.activeMin)}, rang $level sur $kRankMax · projets ${spanExact(h.projectMin)} · bien-être ${spanExact(h.wellMin)}',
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
          const SizedBox(height: 7),
          SizedBox(key: const ValueKey('active-sides-bar'), height: 14, child: CustomPaint(painter: _SidesPainter(h.projectMin, h.wellMin, hoursKindColor(HoursKind.active, h), hoursKindColor(HoursKind.well, h)))),
          const SizedBox(height: 7),
          Wrap(spacing: 16, runSpacing: 2, children: [
            _part('active-sides-project', 'Projets', HoursKind.active, h.projectMin, h),
            _part('active-sides-well', 'Bien-être', HoursKind.well, h.wellMin, h),
          ]),
        ]),
      ),
    );
  }
}

class _SidesPainter extends CustomPainter {
  final int project, well;
  final Color projectCol, wellCol;
  _SidesPainter(this.project, this.well, this.projectCol, this.wellCol);

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 1.5, top = kRankMax * kRankStepMin;
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5)));
    double x(int min) => size.width * math.min(1, min / top);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF22382E));
    _fill(canvas, 0, x(project), size.height, projectCol);
    _fill(canvas, x(project), x(project + well), size.height, wellCol);
    if (project > 0 && well > 0) _split(canvas, x(project), size.height);
    // Un cran par rang.
    final cut = Paint()..color = const Color(0xFF0E1813);
    for (var i = 1; i < kRankMax; i++) {
      canvas.drawRect(Rect.fromLTWH(size.width * i / kRankMax - gap / 2, 0, gap, size.height), cut);
    }
  }

  @override
  bool shouldRepaint(covariant _SidesPainter o) => o.project != project || o.well != well || o.projectCol != projectCol || o.wellCol != wellCol;
}

/// La limite entre deux parts : elle se voit même si leurs domaines ont des couleurs proches.
void _split(Canvas canvas, double x, double height) => canvas.drawRect(Rect.fromLTWH(x - 1.5, 0, 3, height), Paint()..color = const Color(0xFFF2FBF6));

/// Une part d'une barre : sa couleur, qui s'éclaircit doucement comme sur la jauge à aiguille.
void _fill(Canvas canvas, double from, double to, double height, Color col) {
  if (to <= from) return;
  final rect = Rect.fromLTRB(from, 0, to, height);
  canvas.drawRect(rect, Paint()..shader = LinearGradient(colors: [col, hoursGlow(col)]).createShader(rect));
}

/// « ● Projets 28 h » : une part d'une barre, à sa couleur.
Widget _part(String key, String label, HoursKind kind, int min, WeekHours h) => Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: hoursKindColor(kind, h), shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text.rich(
        TextSpan(text: '$label ', children: [TextSpan(text: spanExact(min), style: TextStyle(fontWeight: FontWeight.w800, color: hoursKindInk(kind, h)))]),
        key: ValueKey(key),
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3),
      ),
    ]);

/// Le reste de la semaine (maquette validée 2026-12-30) : les 68 h qui complètent les 100 h de la barre des rangs, avec ce
/// qui en est tracé en sommeil et en détente. Mêmes cases de 4 h : la barre fait 68 % de la largeur de l'autre.
class RestBar extends StatelessWidget {
  final WeekHours h;
  const RestBar({super.key, required this.h});

  @override
  Widget build(BuildContext context) {
    final mute = Theme.of(context).colorScheme.onSurface.withValues(alpha: .7);
    final got = h.sleepMin + h.leisureMin;
    final pct = restTracedPct(h), week = weekTracedPct(h);
    return Semantics(
      label: 'Sommeil et détente ${spanExact(got)} sur 68 h, $pct % tracé · sommeil ${spanExact(h.sleepMin)} · détente ${spanExact(h.leisureMin)} · '
          'semaine tracée ${spanExact(h.trackedMin)} sur 168 h, $week %',
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(text: 'Sommeil et détente ', children: [TextSpan(text: spanExact(got), style: const TextStyle(fontWeight: FontWeight.w800))]),
                  maxLines: 1,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('sur 68 h', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mute)),
          ]),
          const SizedBox(height: 7),
          Row(children: [
            Expanded(
              flex: kRestHoursMin,
              child: SizedBox(key: const ValueKey('rest-bar'), height: 14, child: CustomPaint(painter: _RestPainter(h.sleepMin, h.leisureMin, hoursKindColor(HoursKind.sleep, h), hoursKindColor(HoursKind.leisure, h)))),
            ),
            Expanded(
              flex: kRankMax * kRankStepMin - kRestHoursMin,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text.rich(
                  TextSpan(text: '$pct %', children: [TextSpan(text: ' tracé', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mute))]),
                  key: const ValueKey('rest-pct'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, height: 1),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 7),
          Wrap(spacing: 16, runSpacing: 2, children: [
            _part('rest-sleep', 'Sommeil', HoursKind.sleep, h.sleepMin, h),
            _part('rest-leisure', 'Détente', HoursKind.leisure, h.leisureMin, h),
          ]),
          const SizedBox(height: 11),
          Text.rich(
            TextSpan(text: 'Semaine tracée ', children: [
              TextSpan(text: spanExact(h.trackedMin), style: const TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: ' sur 168 h · $week %', style: TextStyle(color: mute)),
            ]),
            key: const ValueKey('week-traced'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ]),
      ),
    );
  }
}

class _RestPainter extends CustomPainter {
  final int sleep, leisure;
  final Color sleepCol, leisureCol;
  _RestPainter(this.sleep, this.leisure, this.sleepCol, this.leisureCol);

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 1.5;
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5)));
    // Au-delà de 68 h, les deux parts se partagent la barre pleine : la détente ne sort jamais du dessin.
    final top = math.max(kRestHoursMin, sleep + leisure);
    double x(int min) => size.width * min / top;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF22382E));
    _fill(canvas, 0, x(sleep), size.height, sleepCol);
    _fill(canvas, x(sleep), x(sleep + leisure), size.height, leisureCol);
    if (sleep > 0 && leisure > 0) _split(canvas, x(sleep), size.height);
    final cut = Paint()..color = const Color(0xFF0E1813);
    for (var m = kRankStepMin; m < kRestHoursMin; m += kRankStepMin) {
      canvas.drawRect(Rect.fromLTWH(size.width * m / kRestHoursMin - gap / 2, 0, gap, size.height), cut);
    }
  }

  @override
  bool shouldRepaint(covariant _RestPainter o) => o.sleep != sleep || o.leisure != leisure || o.sleepCol != sleepCol || o.leisureCol != leisureCol;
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
      ActiveSidesBar(h: h, level: hoursRankNow(logic, h).rank.level),
      const SizedBox(height: 14),
      for (final d in domains) row(d),
      const SizedBox(height: 12),
      Text('Les repas et la douche comptent toujours dans Bien-être. Le sommeil, la sieste et la détente restent à part. Ton rang compte les deux côtés : ranger un domaine ne le change pas.',
          style: TextStyle(fontSize: 12.5, height: 1.4, color: mute)),
    ]);
  }
}

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/game_rules.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/day_planner_screen.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show showFiche, FicheHeader;
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart' show showHoursRankSheet;
import 'package:productivitwo_v1/widgets/info_dot.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show kHoursActive, kHoursLoss, kRankGold;
import 'package:shared_preferences/shared_preferences.dart';

/// Garder ou gagner un rang (maquette validée 2026-12-21 « Monter de rang ») : la règle du jour de la carte des
/// 7 jours, et la stratégie de la semaine (rang visé dimanche, effort par jour).

typedef PlanSchedules = Future<List<DailySchedule>> Function(String fromYmd, String toYmd);

/// Ce que dit la journée sur ton rang : gardé, encore à garder, ou trop tard.
(String, Color) dayRuleStatus(DayRule r) {
  if (r.level == 0) return ('Tout reste à gagner', kHoursActive);
  if (r.kept) return ('Rang ${r.level} gardé ce soir', kHoursActive);
  if (r.reachable(r.level)) return ('Encore ${spanExact(r.leftFor(r.level))} pour garder le rang ${r.level}', kHoursLoss);
  return ('Ce soir, rang ${r.tonight} si tu t\'arrêtes là', kHoursLoss);
}

String dayRuleNext(DayRule r) {
  if (r.level >= kRankMax) return 'au sommet';
  final n = r.level + 1;
  return r.reachable(n) ? 'encore ${spanExact(r.leftFor(n))} pour le rang $n' : 'le rang $n se jouera un autre jour';
}

/// La règle : les heures actives du jour avancent vers les rangs ; sous chaque trait, ce que la journée doit faire.
class DayRuleBar extends StatelessWidget {
  final DayRule rule;
  const DayRuleBar({super.key, required this.rule});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final marks = rule.marks;
    final span = rule.spanMin;
    return Semantics(
      label: 'Aujourd\'hui ${spanExact(rule.done)} actives · ${[for (final l in marks) 'rang $l à ${spanExact(rule.needFor(l))}'].join(' · ')}',
      child: ExcludeSemantics(
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          const label = 56.0;
          return SizedBox(
            height: 46,
            child: Stack(children: [
              Positioned(
                left: 0,
                right: 0,
                top: 18,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                      key: const ValueKey('day-rule-bar'), value: (rule.done / span).clamp(0.0, 1.0), minHeight: 10, color: kHoursActive, backgroundColor: cs.onSurface.withValues(alpha: .1)),
                ),
              ),
              for (final l in marks)
                Builder(builder: (_) {
                  final ok = rule.done >= rule.needFor(l);
                  final col = ok ? kHoursActive : kRankGold;
                  final x = w * rule.needFor(l) / span;
                  final left = (x - label / 2).clamp(0.0, math.max(0.0, w - label)).toDouble();
                  return Positioned.fill(
                    child: Stack(children: [
                      Positioned(left: (x - 1).clamp(0.0, w - 2).toDouble(), top: 14, child: Container(width: 2, height: 18, color: ok ? cs.onSurface : col)),
                      Positioned(
                        left: left,
                        top: 0,
                        width: label,
                        child: Text(ok ? '✓ $l' : '$l',
                            key: ValueKey('day-rule-mark-$l'),
                            textAlign: TextAlign.center,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(fontSize: 12, height: 1.1, fontWeight: FontWeight.w800, color: col)),
                      ),
                      Positioned(
                        left: left,
                        top: 33,
                        width: label,
                        child: Text(spanExact(rule.needFor(l)),
                            key: ValueKey('day-rule-need-$l'),
                            maxLines: 1,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(fontSize: 11, height: 1.1, color: cs.onSurface.withValues(alpha: .6))),
                      ),
                    ]),
                  );
                }),
            ]),
          );
        }),
      ),
    );
  }
}

/// « Demain · mardi dernier : 1 h 38 · bon jour pour monter ».
class DayRuleTomorrow extends StatelessWidget {
  final DayRule rule;
  const DayRuleTomorrow({super.key, required this.rule});

  @override
  Widget build(BuildContext context) {
    final t = rule.today;
    final day = DateTime(t.year, t.month, t.day + 1);
    final min = rule.past[1];
    final hint = switch (weightOf(min, rule.level)) { DayWeight.easy => ' · facile de monter', DayWeight.hard => ' · dur à tenir', DayWeight.normal => '' };
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text('Demain · ${lastWeekLabel(day, min)}$hint',
          key: const ValueKey('day-rule-tomorrow'),
          maxLines: 1,
          softWrap: false,
          style: TextStyle(fontSize: 12, height: 1.25, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .7))),
    );
  }
}

/// La stratégie vivait sur l'appareil jusqu'au 2026-12-22 : elle passe une fois dans le compte (main.dart).
class RankGoalStore {
  static const _key = 'rank_goal';

  /// Rend le rang visé resté sur l'appareil et l'oublie ; null s'il n'y en a pas.
  static Future<RankGoal?> take() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return null;
      await p.remove(_key);
      return RankGoal.from(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }
}

Future<void> showRankPlanSheet(BuildContext context, AppLogic logic, WeekHours h, {PlanSchedules? schedules, DateTime? now}) =>
    showFiche<void>(context, builder: (ctx, scroll) => RankPlanSheet(logic: logic, h: h, schedules: schedules, scroll: scroll, now: now));

class RankPlanSheet extends StatefulWidget {
  final AppLogic logic;
  final WeekHours h;
  final PlanSchedules? schedules;
  final ScrollController? scroll;
  final DateTime? now;
  const RankPlanSheet({super.key, required this.logic, required this.h, this.schedules, this.scroll, this.now});

  @override
  State<RankPlanSheet> createState() => _RankPlanSheetState();
}

class _RankPlanSheetState extends State<RankPlanSheet> {
  late final DayRule _rule = dayRuleNow(widget.logic, widget.h, now: widget.now);
  late final String _sunday = planYmd(planSunday(_rule.today));

  List<int> get _choices => goalChoices(_rule.level, _goal);

  /// Le rang visé et les jours réglés du compte (`logic.rankGoal`) : relus à chaque dessin, donc aussi quand le web ou
  /// Claude les change. Un rang visé pour un dimanche passé ne compte plus.
  RankGoal? get _saved => widget.logic.rankGoal?.sunday == _sunday ? widget.logic.rankGoal : null;
  int get _goal => _saved?.goal ?? defaultGoal(_rule.level);
  Map<String, int> get _edits => _saved?.edits ?? const {};
  Map<String, int> _posted = const {};
  int _picked = 0;

  @override
  void initState() {
    super.initState();
    widget.logic.listenable.addListener(_onLogic);
    _loadPosted();
  }

  @override
  void dispose() {
    widget.logic.listenable.removeListener(_onLogic);
    super.dispose();
  }

  void _onLogic() {
    if (mounted) setState(() {});
  }

  Future<void> _loadPosted() async {
    final f = widget.schedules;
    if (f == null) return;
    try {
      final list = await f(planYmd(_rule.today), _sunday);
      final byId = {for (final a in widget.logic.state.activities) a.id: a};
      // Aujourd'hui : seulement ce qui reste à venir, le fait est déjà compté par les chronos.
      final now = widget.now ?? DateTime.now();
      final today = planYmd(_rule.today);
      final nowMin = now.difference(_rule.today).inMinutes;
      if (mounted) setState(() => _posted = {for (final s in list) s.date: postedActiveMin(s, byId, fromMin: s.date == today ? nowMin : 0)});
    } catch (_) {}
  }

  void _set({int? goal, required Map<String, int> edits}) {
    widget.logic.saveRankGoal(RankGoal(sunday: _sunday, goal: goal ?? _goal, edits: edits));
    if (mounted) setState(() {});
  }

  void _step(PlanDay d, int by) {
    _set(edits: {..._edits, planYmd(d.day): stepEffort(d.min, by, floor: _picked == 0 ? _rule.done : 0)});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final top = widget.logic.hoursRankTop;
    final frozen = hoursRankNow(widget.logic, widget.h).frozen;
    final links = Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        key: const ValueKey('rank-plan-all'),
        onPressed: () => showHoursRankSheet(context, widget.logic, widget.h),
        child: const Text('Tous les rangs ›'),
      ),
    );
    if (frozen) {
      return ListView(controller: widget.scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
        const FicheHeader(title: 'Monter de rang', info: InfoDot(kRuleHoursRank)),
        const SizedBox(height: 10),
        const Text('Ton rang est figé pendant Le minimum : rien à tenir. La stratégie reprend après.', style: TextStyle(fontSize: 14.5, height: 1.4)),
        const SizedBox(height: 8),
        links,
      ]);
    }
    final limits = widget.logic.dayLimits;
    final plan = rankPlan(_rule, _goal, edits: _edits, limits: limits);
    final best = reachableLevel(_rule, _goal, limits: limits);
    final end = plan.last;
    final last7 = plan.length > 7 ? plan.sublist(plan.length - 7) : plan;
    final avg = last7.fold(0, (a, d) => a + d.min) ~/ last7.length;
    // Le haut du T : ce qui est posé au programme (aujourd'hui, par-dessus ce qui est déjà fait).
    int postedTop(int i) {
      final m = _posted[planYmd(plan[i].day)] ?? 0;
      return m == 0 ? 0 : m + (i == 0 ? _rule.done : 0);
    }

    final (postedSum, toDo) = postedOverPlan(_rule, plan, _posted);
    var maxV = plan.fold(8 * 60, (m, d) => math.max(m, math.max(d.min, d.lastWeek)));
    for (var i = 0; i < plan.length; i++) {
      maxV = math.max(maxV, postedTop(i));
    }
    final p = _picked.clamp(0, plan.length - 1);
    final sel = plan[p];
    final posted = _posted[planYmd(sel.day)] ?? 0;
    String named(int l) => rankUnlocked(l, top) ? 'rang $l · ${rankName(l)}' : 'rang $l';
    const barH = 130.0;

    Widget column(int i) {
      final d = plan[i];
      final col = d.delta >= 0 ? kHoursActive : kHoursLoss;
      double hh(int m) => barH * m / maxV;
      return Expanded(
        child: Semantics(
          button: true,
          label: '${planDayName(d.day)}, ${d.rest ? 'repos' : '${spanExact(d.min)} prévues'}, ${lastWeekLabel(d.day, d.lastWeek, planned: d.lastWeekPlanned)}, rang ${d.level} le soir${postedTop(i) > 0 ? ', ${spanExact(_posted[planYmd(d.day)]!)} au programme' : ''}',
          child: InkWell(
            key: ValueKey('rank-plan-day-$i'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _picked = i),
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(color: i == p ? cs.onSurface.withValues(alpha: .09) : null, borderRadius: BorderRadius.circular(10)),
                child: Column(children: [
                  Text('${d.level}', key: ValueKey('rank-plan-level-$i'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kRankGold)),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: barH + 2,
                    child: Stack(alignment: Alignment.bottomCenter, children: [
                      Positioned(
                        left: 5,
                        right: 5,
                        bottom: 0,
                        height: hh(d.min),
                        child: DecoratedBox(decoration: BoxDecoration(color: col.withValues(alpha: i == 0 ? .45 : 1), borderRadius: const BorderRadius.vertical(top: Radius.circular(5)))),
                      ),
                      // Aujourd'hui : ce qui est déjà fait, en plein.
                      if (i == 0) Positioned(left: 5, right: 5, bottom: 0, height: hh(math.min(_rule.done, d.min)), child: ColoredBox(color: col)),
                      if (postedTop(i) > 0)
                        Positioned(
                          key: ValueKey('rank-plan-t-$i'),
                          left: 0,
                          right: 0,
                          bottom: i == 0 ? hh(_rule.done) : 0,
                          height: math.max(5, hh(postedTop(i)) - (i == 0 ? hh(_rule.done) : 0)),
                          child: const CustomPaint(painter: PostedT()),
                        ),
                      Positioned(left: 1, right: 1, bottom: hh(d.lastWeek), height: 2, child: CustomPaint(painter: RankDashes(cs.onSurface))),
                    ]),
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(d.rest ? 'repos' : '${d.min ~/ 60}h${'${d.min % 60}'.padLeft(2, '0')}', key: ValueKey('rank-plan-min-$i'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(i == 0 ? 'auj.' : '${planDayName(d.day).substring(0, 3)}.', style: TextStyle(fontSize: 11.5, color: mute))),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    Widget key(Widget mark, String t) => Row(mainAxisSize: MainAxisSize.min, children: [mark, const SizedBox(width: 5), Text(t, style: TextStyle(fontSize: 12, color: mute))]);
    Widget box(Color c) => Container(width: 12, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)));

    return ListView(controller: widget.scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
      const FicheHeader(title: 'Monter de rang', info: InfoDot(kRuleHoursRank)),
      const SizedBox(height: 6),
      Text('Chaque jour remplace le même jour de la semaine passée. Fais plus : tu montes. Fais moins : tu descends.', style: TextStyle(fontSize: 13, height: 1.4, color: mute)),
      const SizedBox(height: 16),
      Text('RANG VISÉ LE DIM. ${end.day.day}', key: const ValueKey('rank-plan-sunday'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: kRankGold)),
      const SizedBox(height: 8),
      Row(children: [
        for (final l in _choices)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: l == _choices.last ? 0 : 8),
              child: Semantics(
                button: true,
                selected: l == _goal,
                child: Material(
                  color: l == _goal ? kRankGold : cs.onSurface.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: ValueKey('rank-goal-$l'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _set(goal: l, edits: const {}),
                    child: SizedBox(
                      height: 44,
                      child: Center(child: Text('$l', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: l == _goal ? const Color(0xFF1C1503) : cs.onSurface))),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      Text('${spanExact(avg)} actives par jour d\'ici dimanche', key: const ValueKey('rank-plan-avg'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 2),
      Text('Dimanche soir : ${named(end.level)}',
          key: const ValueKey('rank-plan-end'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: end.level >= _goal ? kHoursActive : kHoursLoss)),
      if (best < _goal)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Avec tes limites, la semaine monte au rang $best, pas au $_goal.', key: const ValueKey('rank-plan-out'), style: const TextStyle(fontSize: 13.5, color: kHoursLoss)),
        ),
      const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var i = 0; i < plan.length; i++) column(i)]),
      const SizedBox(height: 10),
      Wrap(spacing: 14, runSpacing: 4, children: [
        key(box(kHoursActive), 'tu montes'),
        key(box(kHoursLoss), 'tu descends'),
        key(SizedBox(width: 16, height: 2, child: CustomPaint(painter: RankDashes(cs.onSurface))), 'la semaine passée'),
      ]),
      if (postedSum > 0) ...[
        const SizedBox(height: 8),
        Row(children: [
          const SizedBox(width: 14, height: 13, child: CustomPaint(painter: PostedT())),
          const SizedBox(width: 6),
          Expanded(
            child: Text('au programme : ${spanExact(postedSum)} sur ${spanExact(toDo)} à faire',
                key: const ValueKey('rank-plan-ratio'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kPostedBlue)),
          ),
        ]),
      ],
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .06), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          IconButton.filledTonal(
              key: const ValueKey('rank-plan-minus'), tooltip: 'Alléger de 30 min', onPressed: sel.min > (p == 0 ? _rule.done : 0) ? () => _step(sel, -30) : null, icon: const Icon(Icons.remove_rounded)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p == 0 ? 'Aujourd\'hui' : '${planDayName(sel.day)[0].toUpperCase()}${planDayName(sel.day).substring(1)}'} · ${sel.rest ? 'repos' : spanExact(sel.min)}',
                  key: const ValueKey('rank-plan-picked'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(lastWeekLabel(sel.day, sel.lastWeek, planned: sel.lastWeekPlanned), key: const ValueKey('rank-plan-last'), style: TextStyle(fontSize: 13, color: mute)),
              Text(sel.delta == 0 ? 'pareil : ton total ne bouge pas' : '${sel.delta > 0 ? '+' : '−'}${spanExact(sel.delta.abs())} sur tes 7 jours',
                  key: const ValueKey('rank-plan-delta'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: sel.delta >= 0 ? kHoursActive : kHoursLoss)),
              if (limits.of(sel.day) case final int l)
                Text(l == 0 ? 'jour de repos, chaque semaine' : 'limite : ${spanExact(l)}, chaque semaine', key: const ValueKey('rank-plan-limit'), style: TextStyle(fontSize: 13, color: mute)),
              if (p == 0) Text('déjà fait : ${spanExact(_rule.done)}', style: TextStyle(fontSize: 13, color: mute)),
              if (posted > 0) Text('${p == 0 ? 'encore posé' : 'déjà posé'} au programme : ${spanExact(posted)}', key: const ValueKey('rank-plan-posted'), style: TextStyle(fontSize: 13, color: mute)),
            ]),
          ),
          const SizedBox(width: 10),
          IconButton.filledTonal(key: const ValueKey('rank-plan-plus'), tooltip: 'Intensifier de 30 min', onPressed: sel.min < kPlanDayMax ? () => _step(sel, 30) : null, icon: const Icon(Icons.add_rounded)),
        ]),
      ),
      if (widget.schedules != null) ...[
        const SizedBox(height: 10),
        FilledButton(
          key: const ValueKey('rank-plan-open-day'),
          style: FilledButton.styleFrom(backgroundColor: kPostedBlue, foregroundColor: const Color(0xFF06202F), minimumSize: const Size.fromHeight(48)),
          onPressed: () async {
            await showDayPlanner(context, widget.logic, days: [for (final d in plan) DayTarget(d.day, d.min)], index: p, done: _rule.done);
            _loadPosted();
          },
          child: Text('Planifier ${p == 0 ? 'aujourd\'hui' : planDayName(sel.day)} ›', style: TextStyle(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w800)),
        ),
      ],
      const SizedBox(height: 6),
      if (_edits.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(key: const ValueKey('rank-plan-reset'), onPressed: () => _set(edits: const {}), child: const Text('Répartir à parts égales')),
        ),
      links,
    ]);
  }
}

/// Le T du temps déjà posé au programme : son trait monte avec les blocs, sa barre dit où on en est de l'effort visé.
/// Bordé de sombre pour rester lisible sur le vert et l'ambre.
class PostedT extends CustomPainter {
  const PostedT();

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2, half = math.min(9.0, size.width / 2 - 1);
    for (final (w, c) in [(5.5, const Color(0xFF07100D)), (3.0, kPostedBlue)]) {
      final paint = Paint()
        ..color = c
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x, 2), Offset(x, size.height), paint..strokeCap = StrokeCap.butt);
      canvas.drawLine(Offset(x - half + 2, 2), Offset(x + half - 2, 2), paint..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(covariant PostedT o) => false;
}

class RankDashes extends CustomPainter {
  final Color color;
  RankDashes(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(math.min(x + 4, size.width), size.height / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant RankDashes o) => o.color != color;
}

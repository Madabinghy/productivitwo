import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/game_rules.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/rank_band.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/day_planner_screen.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show showFiche, FicheHeader;
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart' show showHoursRankSheet;
import 'package:productivitwo_v1/widgets/info_dot.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show hoursKindColor, kHoursActive, kHoursLoss, kHoursWell, kRankGold;
import 'package:productivitwo_v1/web/theme_tokens.dart' show kBText, kBText3;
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

Future<void> showRankPlanSheet(BuildContext context, AppLogic logic, WeekHours h, {PlanSchedules? schedules, DateTime? now, DateTime? day}) =>
    showFiche<void>(context, builder: (ctx, scroll) => RankPlanSheet(logic: logic, h: h, schedules: schedules, scroll: scroll, now: now, day: day));

class RankPlanSheet extends StatefulWidget {
  final AppLogic logic;
  final WeekHours h;
  final PlanSchedules? schedules;
  final ScrollController? scroll;
  final DateTime? now;

  /// Le jour ouvert en premier (aujourd'hui sinon).
  final DateTime? day;
  const RankPlanSheet({super.key, required this.logic, required this.h, this.schedules, this.scroll, this.now, this.day});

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
  late int _picked = math.max(0, DateTime.utc((widget.day ?? _rule.today).year, (widget.day ?? _rule.today).month, (widget.day ?? _rule.today).day).difference(DateTime.utc(_rule.today.year, _rule.today.month, _rule.today.day)).inDays);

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
    final plan = rankPlan(_rule, _goal, edits: _edits);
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

    Widget column(int i) {
      final d = plan[i];
      final t = postedTop(i);
      return Expanded(
        child: RankDayColumn(
          key: ValueKey('rank-plan-day-$i'),
          level: d.level,
          levelKey: ValueKey('rank-plan-level-$i'),
          postedKey: ValueKey('rank-plan-t-$i'),
          min: d.min,
          lastWeek: d.lastWeek,
          today: i == 0,
          done: i == 0 ? _rule.done : 0,
          posted: _posted[planYmd(d.day)] ?? 0,
          maxV: maxV,
          barH: 130,
          name: i == 0 ? 'auj.' : '${planDayName(d.day).substring(0, 3)}.',
          picked: i == p,
          label:
              '${planDayName(d.day)}, ${spanExact(d.min)} prévues, ${lastWeekLabel(d.day, d.lastWeek, planned: d.lastWeekPlanned)}, rang ${d.level} le soir${t > 0 ? ', ${spanExact(_posted[planYmd(d.day)]!)} au programme' : ''}',
          onTap: () => setState(() => _picked = i),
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
              Text('${p == 0 ? 'Aujourd\'hui' : '${planDayName(sel.day)[0].toUpperCase()}${planDayName(sel.day).substring(1)}'} · ${spanExact(sel.min)}',
                  key: const ValueKey('rank-plan-picked'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(lastWeekLabel(sel.day, sel.lastWeek, planned: sel.lastWeekPlanned), key: const ValueKey('rank-plan-last'), style: TextStyle(fontSize: 13, color: mute)),
              Text(sel.delta == 0 ? 'pareil : ton total ne bouge pas' : '${sel.delta > 0 ? '+' : '−'}${spanExact(sel.delta.abs())} sur tes 7 jours',
                  key: const ValueKey('rank-plan-delta'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: sel.delta >= 0 ? kHoursActive : kHoursLoss)),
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

/// Un jour de la stratégie (feuille « Monter de rang » et carte des 7 jours) : le rang du soir, l'effort en barre — vert
/// = plus que la semaine passée, ambre = moins —, le même jour la semaine passée en pointillé, le T du temps posé.
class RankDayColumn extends StatelessWidget {
  final int level, min, lastWeek, done, posted, maxV;

  /// Ce qui est fait, en deux couleurs : la part du bien-être (null = une seule couleur, comme dans la stratégie).
  final int? well;

  /// Les couleurs de ces deux parts : celles des domaines qui y pèsent le plus.
  final Color projectColor, wellColor;
  final bool today, past, picked;
  final double barH;
  final String name, label;
  final Key? levelKey, postedKey;
  final VoidCallback onTap;
  const RankDayColumn({
    super.key,
    required this.level,
    required this.min,
    required this.lastWeek,
    required this.maxV,
    required this.barH,
    required this.name,
    required this.label,
    required this.onTap,
    this.today = false,
    this.past = false,
    this.picked = false,
    this.done = 0,
    this.posted = 0,
    this.well,
    this.projectColor = kHoursActive,
    this.wellColor = kHoursWell,
    this.levelKey,
    this.postedKey,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final split = well != null && (today || past);
    final col = split ? projectColor : (min >= lastWeek ? kHoursActive : kHoursLoss);
    final made = today ? math.min(done, min) : min;
    final mine = split ? math.min(well!, made) : 0;
    // Dans la carte (barres courtes), tout se resserre.
    final tight = barH < 100;
    double hh(int m) => barH * m / maxV;
    Widget fit(String t, TextStyle style, {Key? key}) => FittedBox(fit: BoxFit.scaleDown, child: Text(t, key: key, maxLines: 1, softWrap: false, style: style));
    return Semantics(
      button: true,
      selected: picked,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: ExcludeSemantics(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: tight ? 3 : 6),
            decoration: BoxDecoration(color: picked ? cs.onSurface.withValues(alpha: .09) : null, borderRadius: BorderRadius.circular(10)),
            child: Column(children: [
              fit('$level', TextStyle(fontSize: tight ? 14 : 15, height: 1.2, fontWeight: FontWeight.w800, color: kRankGold), key: levelKey),
              SizedBox(height: tight ? 4 : 6),
              SizedBox(
                height: barH + 2,
                child: Stack(alignment: Alignment.bottomCenter, children: [
                  Positioned(
                    left: 5,
                    right: 5,
                    bottom: 0,
                    height: hh(min),
                    child: DecoratedBox(
                        decoration: BoxDecoration(color: col.withValues(alpha: today ? .45 : (past && !split ? .6 : 1)), borderRadius: const BorderRadius.vertical(top: Radius.circular(5)))),
                  ),
                  // Aujourd'hui : ce qui est déjà fait, en plein.
                  if (today) Positioned(left: 5, right: 5, bottom: 0, height: hh(made), child: ColoredBox(color: col)),
                  // Le bien-être au-dessus des projets.
                  if (mine > 0)
                    Positioned(
                      left: 5,
                      right: 5,
                      bottom: hh(made - mine),
                      height: hh(mine),
                      child: DecoratedBox(decoration: BoxDecoration(color: wellColor, borderRadius: BorderRadius.vertical(top: Radius.circular(today && done < min ? 0 : 5)))),
                    ),
                  if (posted > 0)
                    Positioned(
                      key: postedKey,
                      left: 0,
                      right: 0,
                      bottom: hh(done),
                      height: math.max(5, hh(posted)),
                      child: const CustomPaint(painter: PostedT()),
                    ),
                  Positioned(left: 1, right: 1, bottom: hh(lastWeek), height: 2, child: CustomPaint(painter: RankDashes(cs.onSurface))),
                ]),
              ),
              SizedBox(height: tight ? 3 : 5),
              fit('${min ~/ 60}h${'${min % 60}'.padLeft(2, '0')}', TextStyle(fontSize: tight ? 11.5 : 12, height: 1.25, fontWeight: FontWeight.w700)),
              fit(name, TextStyle(fontSize: 11.5, height: 1.25, color: cs.onSurface.withValues(alpha: .6))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// La semaine dans la carte des 7 jours (maquette validée 2026-12-22 « La semaine sous le widget ») : la stratégie de
/// « Monter de rang » du lundi au dimanche. Toucher un jour = « Monter de rang » ouvert dessus (carte allégée, 2026-12-30).
class RankWeekChart extends StatefulWidget {
  final AppLogic logic;
  final WeekHours h;
  final PlanSchedules? schedules;
  final DateTime? now;

  /// Sept petites jauges à gauche, sans chiffres (page Aujourd'hui) ; la droite reste libre pour le bouton du Sniper.
  final bool compact;
  const RankWeekChart({super.key, required this.logic, required this.h, this.schedules, this.now, this.compact = false});

  @override
  State<RankWeekChart> createState() => _RankWeekChartState();
}

class _RankWeekChartState extends State<RankWeekChart> {
  /// Le programme des jours restants est relu au plus toutes les dix minutes, ou dès que celui d'aujourd'hui bouge.
  static const _fresh = Duration(minutes: 10);

  List<DailySchedule> _programme = const [];
  DateTime? _readAt;
  String _seen = '';

  DayRule get _rule => dayRuleNow(widget.logic, widget.h, now: widget.now);
  List<DateTime> get _dates {
    final t = _rule.today;
    return [for (var i = 1; i <= 7; i++) DateTime(t.year, t.month, t.day - t.weekday + i)];
  }

  String get _todaySig => '${planYmd(_rule.today)}|${[for (final b in widget.logic.todayBlocks) '${b.id}${b.status}${b.startTime}${b.durationMin}'].join(',')}';

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(RankWeekChart old) {
    super.didUpdateWidget(old);
    if (_readAt == null || _todaySig != _seen || DateTime.now().difference(_readAt!) > _fresh) _read();
  }

  Future<void> _read() async {
    final f = widget.schedules;
    if (f == null) return;
    _readAt = DateTime.now();
    _seen = _todaySig;
    try {
      final list = await f(planYmd(_rule.today), planYmd(_dates.last));
      if (mounted) setState(() => _programme = list);
    } catch (_) {}
  }

  Future<void> _open(BandDay d) async {
    await showRankPlanSheet(context, widget.logic, widget.h, schedules: widget.schedules, now: widget.now, day: d.planned ? d.day : null);
    if (mounted) _read();
  }

  @override
  Widget build(BuildContext context) {
    final rule = _rule;
    final dates = _dates;
    final today = planYmd(rule.today);
    final byId = {for (final a in widget.logic.state.activities) a.id: a};
    final nowMin = (widget.now ?? DateTime.now()).difference(rule.today).inMinutes;
    final facts = weekFactsNow(widget.logic, widget.h, dates, now: widget.now);
    final band = rankBand(
      facts: facts,
      dates: dates,
      saved: widget.logic.rankGoal,
      posted: {for (final s in _programme) s.date: postedActiveMin(s, byId, fromMin: s.date == today ? nowMin : 0)},
    );
    final days = [for (final d in dates) band.dayOf(d)!];
    final maxV = days.fold(8 * 60, (m, d) => math.max(m, math.max(math.max(d.min, d.lastWeek), d.covered)));
    bool isToday(BandDay d) => d.day == rule.today;
    String said(BandDay d) => isToday(d)
        ? 'aujourd\'hui : ${spanExact(d.done)} sur ${spanExact(d.min)}'
        : '${planDayName(d.day)} : ${spanExact(d.min)} ${d.planned ? 'visées' : 'faites'}';
    String labelOf(BandDay d) => '${said(d)}, la semaine passée ${spanExact(d.lastWeek)}, rang ${d.level} le soir${d.posted > 0 ? ', ${spanExact(d.posted)} au programme' : ''}';
    if (widget.compact) {
      final top = days.fold(8 * 60, (m, d) => math.max(m, math.max(d.min, d.done)));
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 9),
        child: Row(children: [
          for (final (i, d) in days.indexed)
            Expanded(
              flex: 11,
              child: WeekMiniDay(
                key: ValueKey('hero-day-$i'),
                aimed: d.planned ? d.min / top : 0,
                done: (d.planned ? d.done : d.min) / top,
                color: hoursKindColor(HoursKind.active, widget.h),
                today: isToday(d),
                name: '${planDayName(d.day).substring(0, 3)}.',
                label: labelOf(d),
                onTap: () => _open(d),
              ),
            ),
          const Spacer(flex: 24),
        ]),
      );
    }
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, d) in days.indexed)
            Expanded(
              child: RankDayColumn(
                key: ValueKey('hero-day-$i'),
                level: d.level,
                levelKey: ValueKey('hero-level-$i'),
                postedKey: ValueKey('hero-t-$i'),
                min: d.min,
                lastWeek: d.lastWeek,
                today: isToday(d),
                past: !d.planned,
                done: d.done,
                well: facts.well[planYmd(d.day)] ?? 0,
                projectColor: hoursKindColor(HoursKind.active, widget.h),
                wellColor: hoursKindColor(HoursKind.well, widget.h),
                posted: d.posted,
                maxV: maxV,
                barH: 66,
                name: isToday(d) ? 'auj.' : '${planDayName(d.day).substring(0, 3)}.',
                picked: isToday(d),
                label: labelOf(d),
                onTap: () => _open(d),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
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

/// Un jour de la semaine en petit : plein = fait, pointillé = l'effort visé.
class WeekMiniDay extends StatelessWidget {
  static const _h = 38.0;
  final double aimed, done;
  final Color color;
  final bool today;
  final String name, label;
  final VoidCallback onTap;
  const WeekMiniDay({super.key, required this.aimed, required this.done, required this.color, required this.today, required this.name, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(height: _h, width: double.infinity, child: CustomPaint(painter: _MiniDayPainter(aimed, done, today ? color : color.withValues(alpha: .58)))),
              const SizedBox(height: 4),
              Text(name,
                  maxLines: 1,
                  softWrap: false,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: 11, height: 1.2, fontWeight: today ? FontWeight.w800 : FontWeight.w500, color: today ? kBText : kBText3)),
            ]),
          ),
        ),
      );
}

class _MiniDayPainter extends CustomPainter {
  final double aimed, done;
  final Color color;
  _MiniDayPainter(this.aimed, this.done, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    RRect box(double part, {double inset = 0}) {
      final h = part <= 0 ? 0.0 : math.max(3.0, size.height * part.clamp(0, 1));
      return RRect.fromRectAndRadius(Rect.fromLTRB(inset, size.height - h + inset, size.width - inset, size.height - inset), const Radius.circular(4));
    }

    if (aimed > done) {
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = kBText3.withValues(alpha: .6);
      for (final m in (Path()..addRRect(box(aimed, inset: .6))).computeMetrics()) {
        for (var at = 0.0; at < m.length; at += 6) {
          canvas.drawPath(m.extractPath(at, math.min(at + 3.5, m.length)), line);
        }
      }
    }
    if (done > 0) canvas.drawRRect(box(done), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MiniDayPainter o) => o.aimed != aimed || o.done != done || o.color != color;
}

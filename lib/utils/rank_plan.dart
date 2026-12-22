import 'dart:math' as math;

import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/leisure.dart' show isLeisureId;
import 'package:productivitwo_v1/utils/planning.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedBlock, isBasicNeedName;
import 'package:productivitwo_v1/utils/today_logic.dart' show blockEndMin, blockStartMin;
import 'package:productivitwo_v1/utils/week_capacity.dart' show DayLimits, DayWindow;
import 'package:productivitwo_v1/utils/week_hours.dart';

/// Garder ou gagner un rang (maquette validée 2026-12-21 « Monter de rang »). Une journée vécue remplace le même jour
/// de la semaine passée : au-dessus, le total des 7 jours monte ; en dessous, il descend.

DateTime _day(DateTime d, int plus) => DateTime(d.year, d.month, d.day + plus);

/// La règle du jour : ce que la journée doit faire pour finir à un rang.
class DayRule {
  final DateTime today;

  /// Les heures actives des 7 jours vécus d'avant, le plus ancien (même jour, semaine passée) d'abord.
  final List<int> past;

  /// Déjà fait aujourd'hui, et ce qu'il reste de minutes avant la bascule de la journée.
  final int done, leftMin;

  /// Le rang affiché en ce moment.
  final int level;
  const DayRule({required this.today, required this.past, required this.done, required this.leftMin, required this.level});

  int get baseMin => past.skip(1).fold(0, (a, b) => a + b);

  /// Le total que la journée doit atteindre pour finir au rang [l] (0 = il tient tout seul).
  int needFor(int l) => math.max(0, rankFloorMin(l) - baseMin);
  int leftFor(int l) => math.max(0, needFor(l) - done);

  /// Le rang de ce soir si on s'arrête là.
  int get tonight => rankLevelOf(baseMin + done);
  bool get kept => leftFor(level) == 0;
  bool reachable(int l) => leftFor(l) <= leftMin;

  /// Les rangs marqués sur la règle : le sien (s'il demande quelque chose), le suivant, et celui d'après s'il tient
  /// dans une très grosse journée.
  List<int> get marks => [
        if (needFor(level) > 0) level,
        if (level < kRankMax) level + 1,
        if (level + 2 <= kRankMax && needFor(level + 2) <= kPlanDayMax) level + 2,
      ];

  /// Le bout de la règle, en minutes.
  int get spanMin => [60, done, for (final l in marks) needFor(l)].reduce(math.max) * 109 ~/ 100;
}

DayRule dayRule({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  required int level,
  Set<String> leisureIds = const {},
  int dayStartMin = 0,
}) {
  final today = livedDayOf(now, dayStartMin);
  final days = [for (var k = 7; k >= 0; k--) _day(today, -k)];
  final v = activeMinBetween(
    sessions: sessions,
    activities: activities,
    now: now,
    leisureIds: leisureIds,
    cuts: [for (final d in days) d.add(Duration(minutes: dayStartMin)), livedDayEnd(today, dayStartMin)],
  );
  return DayRule(
    today: today,
    past: v.sublist(0, 7),
    done: v.last,
    leftMin: math.max(0, livedDayEnd(today, dayStartMin).difference(now).inMinutes),
    level: level,
  );
}

/// La plus grosse journée qu'on propose.
const kPlanDayMax = 17 * 60;

/// Le dimanche visé : celui de cette semaine tant qu'il reste au moins 4 jours, sinon le suivant.
DateTime planSunday(DateTime today) {
  final left = DateTime.sunday - today.weekday;
  return _day(today, left >= 3 ? left : left + 7);
}

class PlanDay {
  final DateTime day;
  final int min;

  /// Ce que le même jour, une semaine plus tôt, a fait (ou est prévu faire) : la barre à dépasser.
  final int lastWeek;
  final bool lastWeekPlanned;

  /// Les 7 jours, au soir de ce jour.
  final int total;

  /// Jour de repos ; effort arrêté par la limite du jour.
  final bool rest, limited;
  const PlanDay({
    required this.day,
    required this.min,
    required this.lastWeek,
    required this.lastWeekPlanned,
    required this.total,
    this.rest = false,
    this.limited = false,
  });
  int get delta => min - lastWeek;
  int get level => rankLevelOf(total);
}

String planYmd(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// Le plus haut effort proposé un jour : sa limite, sinon la journée active ([kPlanDayMax] sans réglage).
int _capOf(DayLimits? limits, DateTime d) => math.min(limits?.maxFor(d) ?? kPlanDayMax, kPlanDayMax);

/// L'effort commun à tous les jours pour finir le dimanche visé au rang [goal] : le plus petit qui suffit quand chaque
/// jour s'arrête à sa limite ([limits]) — ce qu'un jour ne prend pas passe donc sur les autres. Une journée déjà
/// au-dessus allège les autres. Hors d'atteinte = le maximum.
int evenEffort(DayRule r, int goal, {DayLimits? limits}) {
  final n = (planSunday(r.today).difference(r.today).inHours + 12) ~/ 24 + 1; // jours, aujourd'hui compris
  // Les 7 jours qui comptent ce dimanche-là : ceux du plan, et les jours déjà passés qui y sont encore.
  final need = rankFloorMin(goal) - (n >= 7 ? 0 : r.past.sublist(n).fold(0, (a, b) => a + b));
  final caps = [for (var i = math.max(0, n - 7); i < n; i++) (i, _capOf(limits, _day(r.today, i)))];
  int sum(int e) => caps.fold(0, (a, c) => a + math.max(math.min(e, c.$2), c.$1 == 0 ? r.done : 0));
  final top = caps.fold(0, (m, c) => math.max(m, c.$2));
  var lo = 0, hi = top;
  while (lo < hi) {
    final mid = (lo + hi) ~/ 2;
    if (sum(mid) >= need) {
      hi = mid;
    } else {
      lo = mid + 1;
    }
  }
  return lo;
}

/// Un jour réglé à la main ([edits]) passe avant sa limite et ne change pas les autres.
List<PlanDay> rankPlan(DayRule r, int goal, {Map<String, int> edits = const {}, DayLimits? limits}) {
  final sunday = planSunday(r.today);
  final e = evenEffort(r, goal, limits: limits);
  final all = [...r.past];
  final out = <PlanDay>[];
  for (var i = 0;; i++) {
    final d = _day(r.today, i);
    if (d.isAfter(sunday)) break;
    final edit = edits[planYmd(d)];
    final limit = limits?.of(d);
    var m = edit ?? math.min(e, _capOf(limits, d));
    if (i == 0) m = math.max(m, r.done);
    all.add(m);
    out.add(PlanDay(
      day: d,
      min: m,
      lastWeek: all[all.length - 8],
      lastWeekPlanned: i >= 7,
      total: all.sublist(all.length - 7).fold(0, (a, b) => a + b),
      rest: m == 0 && (edit ?? limit) == 0,
      limited: edit == null && limit != null && limit > 0 && m == limit,
    ));
  }
  return out;
}

/// Le rang du dimanche visé sans aucun jour réglé à la main : sous [goal] = les limites le rendent hors d'atteinte.
int reachableLevel(DayRule r, int goal, {DayLimits? limits}) => rankPlan(r, goal, limits: limits).last.level;

/// Ce que l'effort visé laisse poser, jour par jour (`caser une tâche`) ; vide sans rang CHOISI pour ce dimanche.
Map<String, int> chosenEfforts(DayRule r, RankGoal? saved, {DayLimits? limits}) => saved?.sunday != planYmd(planSunday(r.today))
    ? const {}
    : {for (final d in rankPlan(r, saved!.goal, edits: saved.edits, limits: limits)) planYmd(d.day): d.min};

/// Quatre rangs autour du sien ; celui qu'on vise y est toujours, même si le rang a bougé depuis.
List<int> goalChoices(int level, int goal) {
  var lo = math.min(math.max(1, level), goal);
  lo = math.min(math.max(lo, goal - 3), kRankMax - 3);
  return [for (var l = lo; l < lo + 4; l++) l];
}

/// Le rang visé tant que rien n'est choisi : le suivant.
int defaultGoal(int level) => math.min(math.max(1, level + 1), kRankMax);

/// Le cran de 30 min suivant dans le sens de [by], jamais sous [floor] (ce qui est déjà fait).
int stepEffort(int min, int by, {int floor = 0}) => (by > 0 ? (min ~/ 30 + 1) * 30 : ((min + 29) ~/ 30 - 1) * 30).clamp(floor, kPlanDayMax);

/// Ce qui est posé au programme face à ce qu'il reste à faire d'ici le dimanche visé : `(posé, à faire)`.
(int, int) postedOverPlan(DayRule r, List<PlanDay> plan, Map<String, int> posted) => (
      plan.fold(0, (a, d) => a + (posted[planYmd(d.day)] ?? 0)),
      plan.fold(0, (a, d) => a + d.min) - r.done,
    );

const _names = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
String planDayName(DateTime d) => _names[d.weekday - 1];

/// « mardi dernier : 1 h 38 » (ou « prévu mardi : 9 h 43 » quand ce jour-là n'est pas encore passé).
String lastWeekLabel(DateTime day, int min, {bool planned = false}) =>
    planned ? 'prévu ${planDayName(day)} d\'avant : ${spanExact(min)}' : '${planDayName(day)} dernier : ${spanExact(min)}';

/// Demain en un mot : facile de monter quand il y a peu à remplacer, dur à tenir quand il y a beaucoup.
enum DayWeight { easy, normal, hard }

DayWeight weightOf(int lastWeekMin, int level) {
  final avg = rankFloorMin(math.max(1, level)) / 7;
  if (lastWeekMin <= avg * .65) return DayWeight.easy;
  return lastWeekMin >= avg * 1.3 ? DayWeight.hard : DayWeight.normal;
}

/// Le temps actif déjà posé au programme d'un jour : blocs à faire, hors pauses, besoins de base et détente ; deux
/// blocs en parallèle ne comptent qu'une fois. [fromMin] = seulement ce qui reste après cette minute du jour.
int postedActiveMin(DailySchedule s, Map<String, Activity> byId, {int fromMin = 0}) {
  final spans = <(int, int)>[];
  for (final b in s.blocks) {
    if (b.status != 'pending' || b.category == 'break' || b.durationMin <= 0) continue;
    if (b.isLeisureBlock || isLeisureId(b.activityId) || isBasicNeedBlock(b, byId)) continue;
    final p = b.startTime.split(':');
    final at = (int.tryParse(p.first) ?? 0) * 60 + (p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
    spans.add((at, at + b.durationMin));
  }
  spans.sort((a, b) => a.$1.compareTo(b.$1));
  var sum = 0, end = fromMin;
  for (final (a, b) in spans) {
    final from = math.max(a, end);
    if (b > from) sum += b - from;
    end = math.max(end, b);
  }
  return sum;
}

/// Jusqu'où « Propose-moi la journée » remplit l'effort visé : une part du temps actif ne se programme pas (vaisselle,
/// soins, courses), et un programme trop plein est faux dès la première interruption.
const kProposeRatio = .8;

/// Les créneaux où proposer un bloc : temps libre de la journée active après [fromMin], 15 min d'air autour des blocs
/// posés, 12 h 30 → 13 h 30 gardé pour déjeuner si aucun repas n'est posé, 45 min au moins.
List<PlanGap> proposeGaps(List<ScheduleBlock> blocks, DayWindow w, Map<String, Activity> byId, {int fromMin = 0}) {
  final start = math.max(w.startMin, fromMin);
  if (start >= w.endMin) return const [];
  bool posed(ScheduleBlock b) => b.status == 'pending' || b.status == 'done';
  final lunch = blocks.any((b) => posed(b) && isBasicNeedBlock(b, byId) && blockStartMin(b) < 14 * 60 + 30 && blockEndMin(b) > 11 * 60 + 30);
  final edges = <int>{for (final b in blocks) if (posed(b)) ...[blockStartMin(b), blockEndMin(b)]};
  final out = <PlanGap>[];
  for (final g in freeGaps(blocks, DayWindow(start, w.endMin))) {
    final a = edges.contains(g.startMin) ? g.startMin + 15 : g.startMin;
    final b = edges.contains(g.endMin) ? g.endMin - 15 : g.endMin;
    for (final (x, y) in lunch ? [(a, b)] : [(a, math.min(b, 12 * 60 + 30)), (math.max(a, 13 * 60 + 30), b)]) {
      if (y - x >= 45) out.add(PlanGap(x, y));
    }
  }
  return out;
}

/// Les blocs proposés (Deep work, Petites choses) pour monter à [kProposeRatio] de [target] quand [covered] minutes
/// sont déjà faites ou posées.
List<ScheduleBlock> proposeEffort({
  required List<ScheduleBlock> blocks,
  required DayWindow window,
  required Map<String, Activity> byId,
  required int target,
  required int covered,
  int fromMin = 0,
}) {
  final budget = (target * kProposeRatio).round() - covered;
  if (budget < 30) return const [];
  final wants = budget < 90
      ? [PlanWant(activityId: timeWantId('small', 1), title: kTimeBlockLabels['small']!, minutes: budget, reason: '')]
      : timeBlockWants(budget);
  return [for (final p in proposeDay(proposeGaps(blocks, window, byId, fromMin: fromMin), wants, budget)) planOrTimeBlockOf(p)];
}

/// Les activités-temps les plus chronométrées sur 30 jours, hors besoins de base.
List<Activity> frequentActivities(List<Session> sessions, List<Activity> activities, DateTime now, {int max = 6}) {
  final since = now.subtract(const Duration(days: 30));
  final min = <String, int>{};
  for (final s in sessions) {
    if (s.deleted || s.startAt.isBefore(since)) continue;
    min[s.activityId] = (min[s.activityId] ?? 0) + (s.endAt ?? now).difference(s.startAt).inMinutes;
  }
  final list = [
    for (final a in activities)
      if (!a.isHabit && !a.deleted && !isBasicNeedName(a.name) && (min[a.id] ?? 0) > 0) a,
  ]..sort((a, b) => min[b.id]!.compareTo(min[a.id]!));
  return list.take(max).toList();
}

/// La stratégie (`data/meta.rankGoal`, partagée avec le web et Claude) : le rang visé, pour quel dimanche, et les
/// jours réglés à la main.
class RankGoal {
  final String sunday;
  final int goal;
  final Map<String, int> edits;
  const RankGoal({required this.sunday, required this.goal, this.edits = const {}});

  Map<String, dynamic> toJson() => {'sunday': sunday, 'goal': goal, 'edits': edits};

  static RankGoal? from(Object? raw) {
    try {
      final m = raw as Map;
      return RankGoal(
        sunday: m['sunday'] as String,
        goal: (m['goal'] as num).toInt().clamp(1, kRankMax),
        edits: {for (final e in (m['edits'] as Map? ?? {}).entries) '${e.key}': (e.value as num).toInt().clamp(0, kPlanDayMax)},
      );
    } catch (_) {
      return null;
    }
  }

  bool sameAs(RankGoal? o) =>
      o != null && o.sunday == sunday && o.goal == goal && o.edits.length == edits.length && edits.entries.every((e) => o.edits[e.key] == e.value);
}

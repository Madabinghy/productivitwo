import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';

/// Le bandeau « Rang visé » de Cette semaine sur le web (maquette validée 2026-12-22) : la stratégie de « Monter de
/// rang » posée jour par jour sur la semaine affichée, jours passés compris.

/// Ce que disent les chronos : la règle du jour, et les heures actives des jours affichés (et de la semaine d'avant).
class WeekFacts {
  final DayRule rule;
  final Map<String, int> active;

  /// La part du bien-être, par jour, aujourd'hui compris (2026-12-29).
  final Map<String, int> well;
  const WeekFacts({required this.rule, required this.active, this.well = const {}});
}

/// [known] : la règle du jour déjà calculée.
WeekFacts weekFacts({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  required List<DateTime> dates,
  Set<String> leisureIds = const {},
  Set<String> wellIds = const {},
  int dayStartMin = 0,
  DayRule? known,
}) {
  final rule = known ??
      dayRule(
        sessions: sessions,
        activities: activities,
        now: now,
        level: rankLevelOf(weekHours(sessions: sessions, activities: activities, leisureIds: leisureIds, now: now).activeMin),
        leisureIds: leisureIds,
        dayStartMin: dayStartMin,
      );
  final first = dates.first;
  // Un jour passé affiché a besoin des 6 jours d'avant (son rang) et du même jour de la semaine d'avant.
  final days = <DateTime>[];
  for (var d = DateTime(first.year, first.month, first.day - 7); d.isBefore(rule.today) && !d.isAfter(dates.last); d = DateTime(d.year, d.month, d.day + 1)) {
    days.add(d);
  }
  final before = days.length;
  if (!rule.today.isBefore(DateTime(first.year, first.month, first.day - 7)) && !rule.today.isAfter(dates.last)) days.add(rule.today);
  if (days.isEmpty) return WeekFacts(rule: rule, active: const {});
  final v = activeSplitBetween(
    sessions: sessions,
    activities: activities,
    now: now,
    leisureIds: leisureIds,
    wellIds: wellIds,
    cuts: [for (final d in days) d.add(Duration(minutes: dayStartMin)), livedDayEnd(days.last, dayStartMin)],
  );
  return WeekFacts(rule: rule, active: {
    for (var i = 0; i < before; i++) planYmd(days[i]): v[i].$1,
  }, well: {
    for (var i = 0; i < days.length; i++) planYmd(days[i]): v[i].$2,
  });
}

class BandDay {
  final DateTime day;

  /// L'effort visé ; ce qui a été fait pour un jour passé.
  final int min;
  final int lastWeek;
  final bool lastWeekPlanned;

  /// Le rang au soir de ce jour.
  final int level;

  /// Faux = un jour passé.
  final bool planned;

  /// Posé au programme (aujourd'hui : ce qui reste à venir) et déjà fait aujourd'hui.
  final int posted, done;
  const BandDay({
    required this.day,
    required this.min,
    required this.lastWeek,
    required this.level,
    required this.planned,
    this.lastWeekPlanned = false,
    this.posted = 0,
    this.done = 0,
  });
  int get covered => posted + done;
  bool get climbs => min >= lastWeek;
}

class RankBandData {
  final List<DateTime> dates;
  final Map<String, BandDay> days;
  final DateTime today, sunday;
  final int goal;
  final List<int> choices;
  final Map<String, int> edits;

  /// Le rang du dimanche visé avec ces efforts.
  final int endLevel;

  /// L'effort à parts égales.
  final int evenMin;

  /// Le minimum : le rang est figé, rien à viser.
  final bool frozen;
  const RankBandData({
    required this.dates,
    required this.days,
    required this.today,
    required this.sunday,
    required this.goal,
    required this.choices,
    required this.edits,
    required this.endLevel,
    required this.evenMin,
    required this.frozen,
  });

  BandDay? dayOf(DateTime d) => days[planYmd(d)];
  Iterable<BandDay> get planned => days.values.where((d) => d.planned);

  /// Sur les jours affichés de la stratégie : `(posé au programme, reste à faire)`.
  (int, int) get postedOver => (planned.fold(0, (a, d) => a + d.posted), planned.fold(0, (a, d) => a + d.min - d.done));
}

/// [posted] : minutes actives posées, par jour affiché. [saved] ne compte que pour le dimanche visé en cours.
RankBandData rankBand({
  required WeekFacts facts,
  required List<DateTime> dates,
  required RankGoal? saved,
  required Map<String, int> posted,
  bool frozen = false,
}) {
  final rule = facts.rule;
  final sunday = planSunday(rule.today);
  final mine = saved?.sunday == planYmd(sunday) ? saved : null;
  final goal = mine?.goal ?? defaultGoal(rule.level);
  final edits = mine?.edits ?? const <String, int>{};
  final plan = rankPlan(rule, goal, edits: edits);
  final byYmd = {for (final p in plan) planYmd(p.day): p};
  final days = <String, BandDay>{};
  for (final d in dates) {
    final ymd = planYmd(d);
    final p = byYmd[ymd];
    if (p != null) {
      if (frozen) continue;
      days[ymd] = BandDay(
        day: d,
        min: p.min,
        lastWeek: p.lastWeek,
        lastWeekPlanned: p.lastWeekPlanned,
        level: p.level,
        planned: true,
        posted: posted[ymd] ?? 0,
        done: d == rule.today ? rule.done : 0,
      );
    } else if (d.isBefore(rule.today)) {
      int at(int back) => facts.active[planYmd(DateTime(d.year, d.month, d.day - back))] ?? 0;
      days[ymd] = BandDay(day: d, min: at(0), lastWeek: at(7), level: rankLevelOf([for (var k = 0; k < 7; k++) at(k)].fold(0, (a, b) => a + b)), planned: false);
    }
  }
  return RankBandData(
    dates: dates,
    days: days,
    today: rule.today,
    sunday: sunday,
    goal: goal,
    choices: goalChoices(rule.level, goal),
    edits: edits,
    endLevel: plan.last.level,
    evenMin: evenEffort(rule, goal),
    frozen: frozen,
  );
}

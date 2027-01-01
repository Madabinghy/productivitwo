import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/utils/active_sides.dart' show wellActivityIds;
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/domain_colors.dart' show domainColor;
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/minimum.dart' show minimumOn;
import 'package:productivitwo_v1/utils/rank_history.dart';
import 'package:productivitwo_v1/utils/rank_band.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/rank_story.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isSleepBlock;
import 'package:productivitwo_v1/utils/sleep_stats.dart' show sleepActivityOf, sleepTargetMin;
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/week_priority.dart';

/// Le rang à afficher maintenant. Pendant « Le minimum », il est FIGÉ : c'est celui du début de la période, il ne
/// monte ni ne descend ([frozen], choix user 2026-12-09) ; [real] reste le rang des heures réelles.
class HoursRankNow {
  final HoursRank rank, real;
  final bool frozen;
  /// Le plus haut rang atteint : au-dessus, les noms sont cachés.
  final int? top;
  const HoursRankNow({required this.rank, required this.real, required this.frozen, required this.top});
}

/// La nuit que « Demain à fond » ne compte pas (2026-12-12) : la durée du bloc Sommeil du programme de la journée
/// vécue (le dernier, s'il y en a deux), sinon la cible d'une nuit (minimum de l'activité Sommeil, 7 h 30 par
/// défaut), ramenée à l'heure supérieure.
int sleepAheadNow(AppLogic logic) {
  final acts = logic.state.activities;
  final byId = {for (final a in acts) a.id: a};
  int? planned;
  for (final b in logic.todayBlocks) {
    if (b.status == 'deleted' || b.status == 'skipped' || b.durationMin <= 0) continue;
    if (isSleepBlock(b, byId)) planned = b.durationMin;
  }
  return sleepAheadOf(planned ?? sleepTargetMin(sleepActivityOf(acts)));
}

/// Les 7 derniers jours de l'app, maintenant : chronos, détente, et la nuit retirée de « Demain à fond ».
WeekHours weekHoursNow(AppLogic logic, DateTime now) => weekHours(
      sessions: logic.state.sessions,
      activities: logic.state.activities,
      leisureIds: leisureActivityIds,
      wellIds: wellActivityIds,
      now: now,
      sleepAheadMin: sleepAheadNow(logic),
      domainColors: {for (final d in logic.state.domains) d.id: domainColor(d.id, logic.state.domains)!.toARGB32()},
    );

/// L'objectif du moment et le sommeil à dépasser. Rien pendant « Le minimum » (on ne réclame rien), ni sans aucun chrono.
({WeekPriority priority, int sleep})? weekPriorityNow(AppLogic logic, WeekHours h, {DateTime? now}) {
  if (h.trackedMin == 0 || logic.minimumNow != null) return null;
  final night = sleepTargetMin(sleepActivityOf(logic.state.activities));
  return (priority: weekPriority(h, day: dayRuleNow(logic, h, now: now), nightTargetMin: night), sleep: sleepToBeat(h.sleepMin, night));
}

DateTime? _startOfLivedDay(String ymd, int dayStartMin) {
  final d = ymd.replaceAll('-', '');
  if (d.length != 8) return null;
  final y = int.tryParse(d.substring(0, 4)), m = int.tryParse(d.substring(4, 6)), day = int.tryParse(d.substring(6, 8));
  if (y == null || m == null || day == null) return null;
  return DateTime(y, m, day).add(Duration(minutes: dayStartMin));
}

HoursRankNow hoursRankNow(AppLogic logic, WeekHours h) {
  final real = rankOf(h.activeMin);
  final min = logic.minimumNow;
  final at = min == null ? null : _startOfLivedDay(min.from, logic.dayStartMin);
  if (at == null || !at.isBefore(DateTime.now())) {
    return HoursRankNow(rank: real, real: real, frozen: false, top: logic.hoursRankTop);
  }
  // Le rang figé ne bouge pas de la période : calculé une fois par période et par état des chronos.
  final key = '${min!.from}|${logic.dayStartMin}|${logic.state.sessions.length}|${leisureActivityIds.length}';
  if (_frozenKey != key) {
    _frozenKey = key;
    _frozenMin = weekHours(sessions: logic.state.sessions, activities: logic.state.activities, leisureIds: leisureActivityIds, now: at).activeMin;
  }
  return HoursRankNow(rank: rankOf(_frozenMin), real: real, frozen: true, top: logic.hoursRankTop);
}

/// La progression du rang de la semaine, telle que l'app l'a affichée : aujourd'hui = le rang du moment ([h]) ; un
/// jour passé au minimum porte le rang FIGÉ de sa période (celui de son début).
List<RankDay> rankWeekNow(AppLogic logic, WeekHours h, DateTime now, {int days = 7}) {
  final sessions = logic.state.sessions, acts = logic.state.activities;
  final week = rankWeek(sessions: sessions, activities: acts, now: now, leisureIds: leisureActivityIds, dayStartMin: logic.dayStartMin, days: days);
  final shown = hoursRankNow(logic, h);
  final frozenAt = <String, int>{};
  return [
    for (final d in week)
      if (d.today)
        d.copyWith(activeMin: shown.frozen ? shown.rank.activeMin : h.activeMin, frozen: shown.frozen)
      else
        () {
          final p = minimumOn(logic.minimumPeriods, ymdOf(d.day));
          final at = p == null ? null : _startOfLivedDay(p.from, logic.dayStartMin);
          if (p == null || at == null) return d;
          final min = frozenAt.putIfAbsent(p.from, () => activeMinAt(sessions: sessions, activities: acts, now: now, leisureIds: leisureActivityIds, ends: [at]).first);
          return d.copyWith(activeMin: min, frozen: true);
        }(),
  ];
}

String? _frozenKey;
int _frozenMin = 0;

final _rules = Expando<DayRule>();

/// La règle du jour de l'app ; la même jauge [h] garde la même règle (elle est recalculée avec elle, chaque minute).
DayRule dayRuleNow(AppLogic logic, WeekHours h, {DateTime? now}) => _rules[h] ??= dayRule(
      sessions: logic.state.sessions,
      activities: logic.state.activities,
      now: now ?? DateTime.now(),
      level: rankLevelOf(h.activeMin),
      leisureIds: leisureActivityIds,
      dayStartMin: logic.dayStartMin,
    );

final _facts = Expando<WeekFacts>();

/// Les heures actives de la semaine [dates] (celle de [dayRuleNow]) ; gardées avec la jauge [h], comme la règle du jour.
WeekFacts weekFactsNow(AppLogic logic, WeekHours h, List<DateTime> dates, {DateTime? now}) => _facts[h] ??= weekFacts(
      sessions: logic.state.sessions,
      activities: logic.state.activities,
      now: now ?? DateTime.now(),
      dates: dates,
      leisureIds: leisureActivityIds,
      wellIds: wellActivityIds,
      dayStartMin: logic.dayStartMin,
      known: dayRuleNow(logic, h, now: now),
    );

String? _closedKey;
List<int> _closed = const [];

/// Le rang de chaque journée close depuis le début de l'historique ; recalculé une fois par jour ou quand les chronos changent.
List<int> closedLevelsNow(AppLogic logic, WeekHours h, DateTime now) {
  final sessions = logic.state.sessions, today = livedDayOf(now, logic.dayStartMin);
  final closed = [for (final s in sessions) if (s.endAt != null && !s.deleted) s].length;
  final key = '${identityHashCode(logic)}|$today|${logic.dayStartMin}|$closed|${leisureActivityIds.length}|${logic.minimumPeriods.length}';
  if (key == _closedKey) return _closed;
  final start = historyStart(sessions: sessions, now: now, dayStartMin: logic.dayStartMin);
  _closedKey = key;
  return _closed = start == null
      ? const []
      : [
          for (final d in rankWeekNow(logic, h, now, days: (today.difference(start).inHours + 12) ~/ 24 + 1))
            if (!d.today) d.level,
        ];
}

/// Où en est l'histoire des rangs.
RankStoryNow rankStoryNow(AppLogic logic, WeekHours h, DateTime now) {
  final r = hoursRankNow(logic, h), levels = closedLevelsNow(logic, h, now);
  final found = keptRank(levels), kept = found > (logic.rankKept ?? 0) ? found : logic.rankKept ?? 0;
  return RankStoryNow(rank: r.rank, kept: kept, streak: heldDays(levels, kept + 1), top: r.top, frozen: r.frozen, live: !r.frozen && isActiveKind(h.nowKind));
}

/// Les mois de l'historique des rangs, tels que l'app les a affichés, et les heures actives de chaque jour.
(List<RankMonth>, Map<DateTime, int>) rankHistoryNow(AppLogic logic, WeekHours h, DateTime now) {
  final start = historyStart(sessions: logic.state.sessions, now: now, dayStartMin: logic.dayStartMin);
  if (start == null) return (const [], const {});
  final today = livedDayOf(now, logic.dayStartMin);
  final days = rankWeekNow(logic, h, now, days: (today.difference(start).inHours + 12) ~/ 24 + 1);
  final active = activeMinBetween(
    sessions: logic.state.sessions,
    activities: logic.state.activities,
    now: now,
    leisureIds: leisureActivityIds,
    cuts: [for (final d in days) d.day.add(Duration(minutes: logic.dayStartMin)), livedDayEnd(today, logic.dayStartMin)],
  );
  return (rankMonths(days), {for (var i = 0; i < days.length; i++) days[i].day: active[i]});
}

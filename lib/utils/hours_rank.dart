import 'dart:math' as math;

import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';

/// Les rangs (maquette validée 2026-12-09 « Projets, travail et rangs ») : un rang toutes les 4 h actives sur les
/// 168 dernières heures, 25 rangs, le sommet à 100 h. Le rang est RECALCULÉ à partir de la jauge, jamais stocké : il
/// monte quand on travaille et redescend tout seul quand une heure ancienne sort de la fenêtre.
const kRankStepMin = 4 * 60;
const kRankMax = 25;

/// Huit familles de trois niveaux : c'est l'adjectif qui monte.
const kRankFamilies = ['Flemmard', 'Touriste', 'Stagiaire', 'Bosseur', 'Pilier', 'Forgeron', 'Machine', 'Forcené'];
const _adjectives = [
  ['assumé', 'récidiviste', 'en rémission'],
  ['égaré', 'curieux', 'assidu'],
  ['perdu', 'motivé', 'prometteur'],
  ['honnête', 'appliqué', 'acharné'],
  ['fiable', 'solide', 'indispensable'],
  ['occasionnel', 'déterminé', 'irrécupérable'],
  ['rodée', 'bien huilée', 'de guerre'],
  ['en herbe', 'décoré', 'légendaire'],
];
const kRankFloorName = 'Encéphalogramme plat';
const kRankSummitName = 'Udarnik';

/// « Pilier indispensable » (15), « Encéphalogramme plat » (0), « Udarnik » (25).
String rankName(int level) {
  if (level <= 0) return kRankFloorName;
  if (level >= kRankMax) return kRankSummitName;
  final f = (level - 1) ~/ 3;
  return '${kRankFamilies[f]} ${_adjectives[f][(level - 1) % 3]}';
}

int rankLevelOf(int activeMin) => (math.max(0, activeMin) ~/ kRankStepMin).clamp(0, kRankMax);

/// Les heures actives qu'il faut pour tenir ce rang.
int rankFloorMin(int level) => level.clamp(0, kRankMax) * kRankStepMin;

class HoursRank {
  final int level, activeMin;
  const HoursRank(this.level, this.activeMin);
  String get name => rankName(level);
  bool get isMax => level >= kRankMax;
  int get floorMin => rankFloorMin(level);
  /// Le seuil du rang suivant (le sommet n'en a pas : il garde le sien).
  int get nextMin => isMax ? floorMin : floorMin + kRankStepMin;
  int get toNextMin => isMax ? 0 : math.max(0, nextMin - activeMin);
  /// Où on en est entre ce rang et le suivant (1 au sommet).
  double get progress => isMax ? 1 : ((activeMin - floorMin) / kRankStepMin).clamp(0.0, 1.0);
}

HoursRank rankOf(int activeMin) => HoursRank(rankLevelOf(activeMin), math.max(0, activeMin));

/// Le rang de demain à la même heure si rien n'est fait d'ici là.
HoursRank rankTomorrow(WeekHours h) => rankOf(h.tomorrowActiveMin);

/// Ce qu'il faut faire d'actif d'ici demain à la même heure pour garder son rang (0 = il tient tout seul).
int rankKeepNeedMin(WeekHours h) => math.max(0, rankFloorMin(rankLevelOf(h.activeMin)) - h.tomorrowActiveMin);

/// Les noms sont cachés tant que le rang n'a pas été atteint (demande user 2026-12-09) : [top] = le plus haut rang
/// atteint (`data/meta.hoursRankTop`) ; tout ce qui est en dessous est connu.
bool rankUnlocked(int level, int? top) => top != null && level <= top;

/// La barre des heures actives (demande user 2026-12-30) : elle va jusqu'au meilleur rang atteint, et une case à part
/// montre le rang suivant, à débloquer. [top] null (pas encore connu) = les 25 rangs, sans case.
class RankBarScale {
  /// Le nombre de cases de la barre.
  final int cells;

  /// Le rang de la case dorée ; null = plus rien à débloquer.
  final int? next;

  /// Ce qui remplit déjà la case dorée, de 0 à 1.
  final double nextFill;

  /// Le record en une phrase, en heures totales : jamais un « encore … » qui contredirait celui du jour.
  final String? line;
  const RankBarScale({required this.cells, this.next, this.nextFill = 0, this.line});
}

RankBarScale rankBarScale(int activeMin, int? top) {
  if (top == null) return const RankBarScale(cells: kRankMax);
  final level = rankLevelOf(activeMin);
  final best = math.max(level, top.clamp(0, kRankMax));
  if (best >= kRankMax) return const RankBarScale(cells: kRankMax);
  final cells = math.max(1, best), next = cells + 1;
  String at(int rank) => 'rang $rank à ${spanExact(rankFloorMin(rank))}';
  return RankBarScale(
    cells: cells,
    next: next,
    nextFill: ((activeMin - rankFloorMin(cells)) / kRankStepMin).clamp(0.0, 1.0),
    line: best == 0
        ? 'Ton premier ${at(1)}'
        : level == best
            ? 'Record égalé · ${at(next)}'
            : 'Ton record : ${at(best)}',
  );
}

/// Le nom s'il est connu, sinon « Rang 16 ».
String rankLabel(int level, int? top) => rankUnlocked(level, top) ? rankName(level) : 'Rang $level';

/// « Encore 1 h 20 pour passer Forgeron occasionnel. » — le nom du rang suivant seulement s'il a déjà été atteint.
String rankNextLine(HoursRank r, int? top) {
  if (r.isMax) return 'Tu es au sommet. Tiens-le.';
  final next = r.level + 1;
  return 'Encore ${spanExact(r.toNextMin)} pour ${rankUnlocked(next, top) ? 'passer ${rankName(next)}' : 'découvrir le rang $next'}.';
}

/// « Promu : Forgeron occasionnel · nouveau rang découvert » / « Rétrogradé : Pilier solide · 57 h actives sur 7 jours ».
String rankChangeLine({required int from, required int to, required int activeMin, bool discovered = false}) {
  final name = rankName(to);
  if (to > from) return 'Promu : $name${discovered ? ' · nouveau rang découvert' : ''}';
  return 'Rétrogradé : $name · ${spanLabel(activeMin)} actives sur 7 jours';
}

/// Le rang d'un jour de la semaine : celui de la FIN de sa journée vécue (maintenant, pour aujourd'hui).
class RankDay {
  /// Le jour vécu (minuit du jour calendaire qui le porte).
  final DateTime day;
  final int activeMin;
  final bool today;
  /// Rang figé ce jour-là (Le minimum).
  final bool frozen;
  const RankDay({required this.day, required this.activeMin, this.today = false, this.frozen = false});
  int get level => rankLevelOf(activeMin);
  RankDay copyWith({int? activeMin, bool? frozen}) =>
      RankDay(day: day, activeMin: activeMin ?? this.activeMin, today: today, frozen: frozen ?? this.frozen);
}

/// Le jour vécu de [now] : la journée bascule à [dayStartMin] (5 h par défaut dans l'app), pas à minuit.
DateTime livedDayOf(DateTime now, int dayStartMin) {
  final t = now.subtract(Duration(minutes: dayStartMin));
  return DateTime(t.year, t.month, t.day);
}

/// La fin de la journée vécue [day] : le début de la suivante.
DateTime livedDayEnd(DateTime day, int dayStartMin) => DateTime(day.year, day.month, day.day + 1).add(Duration(minutes: dayStartMin));

/// La progression du rang jour par jour (demande user 2026-12-16) : les [days] derniers jours vécus, du plus ancien
/// à aujourd'hui. Chaque jour = les heures actives des 168 h qui finissent à la fin de ce jour.
List<RankDay> rankWeek({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  Set<String> leisureIds = const {},
  int dayStartMin = 0,
  int days = 7,
}) {
  final today = livedDayOf(now, dayStartMin);
  final list = [for (var k = days - 1; k >= 0; k--) DateTime(today.year, today.month, today.day - k)];
  final mins = activeMinAt(
    sessions: sessions,
    activities: activities,
    now: now,
    leisureIds: leisureIds,
    ends: [for (final d in list) d == today ? now : livedDayEnd(d, dayStartMin)],
  );
  return [for (var i = 0; i < list.length; i++) RankDay(day: list[i], activeMin: mins[i], today: list[i] == today)];
}

const _weekdays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const _weekdaysShort = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

String rankDayShort(RankDay d) => d.today ? 'auj.' : _weekdaysShort[d.day.weekday - 1];

/// « +2 rangs depuis mardi » · « −1 rang depuis mardi » · « même rang que mardi ».
String rankWeekLine(List<RankDay> week) {
  if (week.length < 2) return '';
  final since = _weekdays[week.first.day.weekday - 1];
  final delta = week.last.level - week.first.level;
  if (delta == 0) return 'même rang que $since';
  final n = delta.abs();
  return '${delta > 0 ? '+' : '−'}$n rang${n > 1 ? 's' : ''} depuis $since';
}

/// « mar. 15 déc. · Forgeron occasionnel · 65 h 20 actives » — le nom seulement s'il est déjà découvert.
String rankDayLine(RankDay d, int? top) {
  const months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  final when = d.today ? 'Aujourd\'hui' : '${_weekdaysShort[d.day.weekday - 1]} ${d.day.day} ${months[d.day.month - 1]}';
  final name = d.level > 0 && !rankUnlocked(d.level, top) ? 'rang ${d.level}' : rankName(d.level);
  return '$when · $name · ${spanExact(d.activeMin)} actives${d.frozen ? ' · figé ❄' : ''}';
}

/// Le reste de la semaine : 168 h moins les 100 h de l'échelle des rangs = 68 h, pour le sommeil et la détente.
const int kRestHoursMin = kWeekHoursMin - kRankMax * kRankStepMin;

/// La part tracée de ces 68 h, en pour cent (100 au plus : dormir et souffler peuvent dépasser 68 h).
int restTracedPct(WeekHours h) => (100 * (h.sleepMin + h.leisureMin) / kRestHoursMin).round().clamp(0, 100);

/// La part tracée des 168 h.
int weekTracedPct(WeekHours h) => (100 * h.trackedMin / kWeekHoursMin).round().clamp(0, 100);

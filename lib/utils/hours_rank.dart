import 'dart:math' as math;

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

/// Les crans du cadran : un trait par rang déjà passé, dans le vert ([notches]), et le seuil du rang suivant
/// ([nextAt], dans le temps libre ; null au sommet). Angles en radians, comme [GaugeLayout].
class RankMarks {
  final List<double> notches;
  final double? nextAt;
  const RankMarks(this.notches, this.nextAt);
}

RankMarks rankMarks(GaugeLayout g, int activeMin) {
  final r = rankOf(activeMin);
  final notches = <double>[
    if (activeMin > 0 && g.activeLen > 0)
      for (var k = 1; k <= r.level; k++)
        if (k * kRankStepMin < activeMin) g.activeStart + g.activeLen * (k * kRankStepMin / activeMin),
  ];
  final nextAt = r.isMax ? null : math.min(g.end, g.activeEnd + kGaugeSweep * r.toNextMin / kWeekHoursMin);
  return RankMarks(notches, nextAt);
}

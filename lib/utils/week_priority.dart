import 'dart:math' as math;

import 'package:productivitwo_v1/utils/hours_rank.dart' show kRankMax, kRankStepMin, kRestHoursMin;
import 'package:productivitwo_v1/utils/rank_plan.dart' show DayRule;
import 'package:productivitwo_v1/utils/week_hours.dart';

/// L'objectif du moment, lu sur les deux barres des 7 jours (règle d'Emeric, revue le 2027-01-01 : la détente se gagne
/// au même pourcentage que la cible de 100 h). Un conseil, jamais un blocage. L'objectif reste toujours quelque chose à
/// construire ; la détente gagnée est une réserve à côté ([reserve]), un droit et pas une consigne (2027-01-01).
class WeekPriority {
  /// La partie à faire grandir : bien-être seul, ou toutes les heures actives ([HoursKind.active] : projets ET
  /// bien-être, le rang compte les deux) ; détente = la cible de 100 h est tenue ce soir.
  final HoursKind kind;

  /// Ce qu'il reste à faire ; 0 = la journée a fait sa part.
  final int minutes;

  /// Le rang visé CE SOIR et celui du moment : le même chiffre que la carte des 7 jours ([DayRule]).
  final int rank, level;

  /// Les heures actives doivent d'abord repasser devant le sommeil.
  final bool behind;

  /// La détente gagnée, à prendre quand on veut ; 0 = aucune.
  final int reserve;

  /// D'où vient la réserve, en une phrase ; vide sans réserve.
  final String reserveWhy;
  const WeekPriority(this.kind, this.minutes, {this.rank = 0, this.level = 0, this.behind = false, this.reserve = 0, this.reserveWhy = ''});

  bool get held => minutes == 0;
  bool get _top => held && rank >= kRankMax;

  String get reserveLabel => '${spanExact(reserve)} de détente en réserve';

  String get title {
    if (_top) return 'Cible tenue';
    if (held) return rank < level ? 'Rang $rank ce soir' : 'Rang $rank gardé ce soir';
    return 'Objectif : ${spanExact(minutes)} ${kind == HoursKind.well ? 'pour toi' : 'actives'}';
  }

  /// En haut d'Aujourd'hui, à la place de la date : « −8 h 13 » puis « actives ». Le moins = un temps qu'il reste
  /// à faire et qui descend.
  String get shortTime => _top ? 'Cible' : held ? 'Rang $rank' : '−${spanExact(minutes)}';
  String get shortPart {
    if (_top) return 'tenue';
    if (held) return rank < level ? 'ce soir' : 'gardé ce soir';
    return kind == HoursKind.well ? 'de bien-être' : 'actives';
  }

  /// Le temps de cette partie fait baisser le chiffre : le bien-être seul pour son objectif, projets et bien-être sinon.
  bool countsFor(HoursKind k) => kind == HoursKind.active ? isActiveKind(k) : k == kind;

  /// Ce que le chrono en cours change : « Louange » puis « compte · bien-être » ; null s'il ne fait rien baisser.
  (String, String)? running(WeekHours h) => held || !countsFor(h.nowKind) || (h.nowName ?? '').isEmpty
      ? null
      : (h.nowName!, 'compte · ${h.nowKind == HoursKind.well ? 'bien-être' : 'projets'}');

  String get why {
    if (kind == HoursKind.well) return 'Tu passeras alors plus de temps à prendre soin de toi qu’à te détendre.';
    if (_top) return '100 h actives sur 7 jours, rien à rattraper.';
    if (behind) return 'Tu repasseras alors devant ton sommeil.';
    if (rank > level) return 'Pour finir la journée au rang $rank, en route vers tes 100 h.';
    if (rank < level) return '${held ? '' : 'Pour finir la journée au rang $rank. '}Le rang $level n’est plus jouable aujourd’hui.';
    return held ? 'Le rang ${level + 1} se jouera un autre jour.' : 'Pour garder le rang $rank ce soir.';
  }
}

/// Une nuit plus courte que la cible de plus d'une demi-heure ne baisse pas l'objectif : dormir moins ne fait pas gagner.
const kShortNightMin = 30;

/// Le sommeil à dépasser : celui des 7 jours, avec pour plancher sept nuits à la cible moins une demi-heure.
int sleepToBeat(int sleepMin, int nightTargetMin) => math.max(sleepMin, 7 * (nightTargetMin - kShortNightMin));

/// La cible des heures actives : 100 h sur 7 jours, le dernier rang.
const kActiveGoalMin = kRankStepMin * kRankMax;

/// En dessous de 5 min, on ne parle pas de détente.
const kLeisureFloorMin = 5;

/// La détente gagnée sur 7 jours : ce que les 68 h laissent une fois sept nuits à la cible, au même pourcentage que les
/// heures actives sur leurs 100 h (65 h actives, nuits de 7 h : 65 % de 19 h = 12 h 21).
int leisureEarned(int activeMin, int nightTargetMin) =>
    math.max(0, kRestHoursMin - 7 * nightTargetMin) * math.min(activeMin, kActiveGoalMin) ~/ kActiveGoalMin;

/// Le rang que la journée peut viser : garder le sien, sinon le plus haut encore jouable ; une fois gardé, le suivant
/// s'il est jouable d'ici la fin de la journée.
int rankTonight(DayRule day) {
  var keep = day.level;
  while (keep > 0 && !day.reachable(keep)) {
    keep--;
  }
  final next = keep + 1;
  return keep == day.level && day.kept && next <= kRankMax && day.reachable(next) ? next : keep;
}

/// Le bien-être d'abord : il compte aussi dans les heures actives, donc il aide les deux règles. Puis les heures actives, pour
/// le rang de ce soir ([rankTonight]). Dès que les heures actives dépassent le sommeil, la réserve s'ouvre : la détente
/// gagnée ([leisureEarned]) moins celle des 7 jours, sans jamais faire passer la détente devant le bien-être.
WeekPriority weekPriority(WeekHours h, {required DayRule day, required int nightTargetMin}) {
  if (h.wellMin <= h.leisureMin) return WeekPriority(HoursKind.well, h.leisureMin - h.wellMin + 1);
  final lead = h.activeMin - sleepToBeat(h.sleepMin, nightTargetMin);
  final rank = rankTonight(day);
  final toRank = day.leftFor(rank);
  if (-lead > toRank) return WeekPriority(HoursKind.active, -lead, rank: rank, level: day.level, behind: true);
  final earned = leisureEarned(h.activeMin, nightTargetMin);
  final capped = h.wellMin < earned;
  final left = math.min(earned, h.wellMin) - h.leisureMin;
  final reserve = lead > 0 && left > kLeisureFloorMin ? left : 0;
  return WeekPriority(toRank == 0 && rank >= kRankMax ? HoursKind.leisure : HoursKind.active, toRank,
      rank: rank,
      level: day.level,
      reserve: reserve,
      reserveWhy: reserve == 0
          ? ''
          : capped
              ? 'Autant que ton bien-être sur 7 jours (${spanExact(h.wellMin)}), moins ${spanExact(h.leisureMin)} déjà prises.'
              : '${math.min(100, h.activeMin * 100 ~/ kActiveGoalMin)} % de ta cible : ${spanExact(earned)} gagnées, ${spanExact(h.leisureMin)} déjà prises sur 7 jours.');
}

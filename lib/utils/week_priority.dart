import 'dart:math' as math;

import 'package:productivitwo_v1/utils/hours_rank.dart' show kRankMax, kRestHoursMin;
import 'package:productivitwo_v1/utils/rank_plan.dart' show DayRule;
import 'package:productivitwo_v1/utils/week_hours.dart';

/// L'objectif du moment, lu sur les deux barres des 7 jours (règle d'Emeric, revue le 2026-12-31 : la détente se gagne
/// par part du jour, sans dépasser les 68 h). Un conseil, jamais un blocage. L'objectif reste toujours quelque chose à
/// construire ; la détente gagnée est une réserve à côté ([reserve]), un droit et pas une consigne (2027-01-01).
class WeekPriority {
  /// La partie à faire grandir : bien-être, projets ; détente = la cible de 100 h est tenue ce soir.
  final HoursKind kind;

  /// Ce qu'il reste à faire ; 0 = la journée a fait sa part.
  final int minutes;

  /// Le rang visé CE SOIR et celui du moment : le même chiffre que la carte des 7 jours ([DayRule]).
  final int rank, level;

  /// Les projets doivent d'abord repasser devant le sommeil et la détente du jour.
  final bool behind;

  /// La détente gagnée, à prendre quand on veut ; 0 = aucune.
  final int reserve;
  const WeekPriority(this.kind, this.minutes, {this.rank = 0, this.level = 0, this.behind = false, this.reserve = 0});

  bool get held => minutes == 0;
  bool get _top => held && rank >= kRankMax;

  String get reserveLabel => '${spanExact(reserve)} de détente en réserve';

  String get title {
    if (_top) return 'Cible tenue';
    if (held) return rank < level ? 'Rang $rank ce soir' : 'Rang $rank gardé ce soir';
    return 'Objectif : ${spanExact(minutes)} ${kind == HoursKind.well ? 'pour toi' : 'sur tes projets'}';
  }

  /// En haut d'Aujourd'hui, à la place de la date : « −8 h 13 » puis « de projets ». Le moins = un temps qu'il reste
  /// à faire et qui descend.
  String get shortTime => _top ? 'Cible' : held ? 'Rang $rank' : '−${spanExact(minutes)}';
  String get shortPart {
    if (_top) return 'tenue';
    if (held) return rank < level ? 'ce soir' : 'gardé ce soir';
    return kind == HoursKind.well ? 'de bien-être' : 'de projets';
  }

  String get why {
    if (kind == HoursKind.well) return 'Tu passeras alors plus de temps à prendre soin de toi qu’à te détendre.';
    if (_top) return '100 h actives sur 7 jours, rien à rattraper.';
    if (behind) return 'Tu repasseras alors devant ton sommeil et ta détente du jour.';
    if (rank > level) return 'Pour finir la journée au rang $rank, en route vers tes 100 h.';
    if (rank < level) return '${held ? '' : 'Pour finir la journée au rang $rank. '}Le rang $level n’est plus jouable aujourd’hui.';
    return held ? 'Le rang ${level + 1} se jouera un autre jour.' : 'Pour garder le rang $rank ce soir.';
  }
}

/// Une nuit plus courte que la cible de plus d'une demi-heure ne baisse pas l'objectif : dormir moins ne fait pas gagner.
const kShortNightMin = 30;

/// Le sommeil à dépasser : celui des 7 jours, avec pour plancher sept nuits à la cible moins une demi-heure.
int sleepToBeat(int sleepMin, int nightTargetMin) => math.max(sleepMin, 7 * (nightTargetMin - kShortNightMin));

/// La détente d'une journée, épargne comprise, ne dépasse jamais 4 h ; en dessous de 5 min, on n'en propose pas.
const kLeisureDayMaxMin = 4 * 60;
const kLeisureFloorMin = 5;

/// Ce que la journée peut prendre de détente : un septième de ce que le sommeil laisse dans les 68 h, plus ce qui n'a
/// pas été pris les jours d'avant ([earlierMin] = détente des 7 jours, sans aujourd'hui), 4 h au plus.
int leisureDayShare(int sleepMin, int earlierMin) {
  final share = math.max(0, kRestHoursMin - sleepMin) ~/ 7;
  return math.min(kLeisureDayMaxMin, share + math.max(0, share * 6 - earlierMin));
}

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

/// Le bien-être d'abord : il compte aussi dans les heures actives, donc il aide les deux règles. Puis les projets, pour
/// le rang de ce soir ([rankTonight]). La détente gagnée va en réserve : la part du jour, sans dépasser l'avance sur le
/// sommeil, les 68 h, ni le bien-être. [leisureTodayMin] = la détente déjà prise dans la journée vécue.
WeekPriority weekPriority(WeekHours h, {required DayRule day, required int nightTargetMin, required int leisureTodayMin}) {
  if (h.wellMin <= h.leisureMin) return WeekPriority(HoursKind.well, h.leisureMin - h.wellMin + 1);
  final sleep = sleepToBeat(h.sleepMin, nightTargetMin);
  final lead = h.activeMin - sleep - leisureTodayMin;
  final credit = [
    lead,
    leisureDayShare(sleep, h.leisureMin - leisureTodayMin) - leisureTodayMin,
    kRestHoursMin - h.sleepMin - h.leisureMin,
    h.wellMin - h.leisureMin,
  ].reduce(math.min);
  final rank = rankTonight(day);
  final toRank = day.leftFor(rank);
  if (-lead > toRank) return WeekPriority(HoursKind.active, -lead, rank: rank, level: day.level, behind: true);
  return WeekPriority(toRank == 0 && rank >= kRankMax ? HoursKind.leisure : HoursKind.active, toRank,
      rank: rank, level: day.level, reserve: credit > kLeisureFloorMin ? credit : 0);
}

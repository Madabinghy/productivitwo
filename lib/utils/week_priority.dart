import 'dart:math' as math;

import 'package:productivitwo_v1/utils/hours_rank.dart' show kRankMax, kRankStepMin, kRestHoursMin;
import 'package:productivitwo_v1/utils/week_hours.dart';

/// L'objectif du moment, lu sur les deux barres des 7 jours (règle d'Emeric, revue le 2026-12-31 : la détente se gagne
/// par part du jour, sans dépasser les 68 h). Un conseil, jamais un blocage.
class WeekPriority {
  /// La partie à faire grandir : bien-être, projets ; détente = du temps à prendre, ou la cible tenue (0 minute).
  final HoursKind kind;

  /// Ce qu'il reste à faire ; pour la détente, ce qu'on peut prendre maintenant.
  final int minutes;

  /// Le rang visé et ce qui l'en sépare ; null quand il n'y a plus de rang à gagner.
  final int? nextRank;
  final int toNextRank;

  /// Les projets doivent d'abord repasser devant le sommeil et la détente du jour.
  final bool behind;
  const WeekPriority(this.kind, this.minutes, {this.nextRank, this.toNextRank = 0, this.behind = false});

  bool get held => kind == HoursKind.leisure && minutes == 0;

  String get title => switch (kind) {
        HoursKind.well => 'Objectif : ${spanExact(minutes)} pour toi',
        HoursKind.active => 'Objectif : ${spanExact(minutes)} sur tes projets',
        _ => held ? 'Cible tenue' : 'Ta détente du jour : ${spanExact(minutes)}',
      };

  /// En haut d'Aujourd'hui, à la place de la date : « −8 h 13 » puis « de projets ». Le moins = un temps qu'il reste
  /// à faire et qui descend ; la détente est un temps gagné, sans moins.
  String get shortTime => held ? 'Cible' : '${kind == HoursKind.leisure ? '' : '−'}${spanExact(minutes)}';
  String get shortPart => switch (kind) {
        HoursKind.well => 'de bien-être',
        HoursKind.active => 'de projets',
        _ => held ? 'tenue' : 'de détente',
      };

  String get why => switch (kind) {
        HoursKind.well => 'Tu passeras alors plus de temps à prendre soin de toi qu’à te détendre.',
        HoursKind.active => behind
            ? 'Tu repasseras alors devant ton sommeil et ta détente du jour.'
            : 'Pour le rang $nextRank, en route vers tes 100 h.',
        _ => held
            ? '100 h actives sur 7 jours, rien à rattraper.'
            : 'À prendre quand tu veux.${nextRank == null ? '' : ' Sinon, ${spanExact(toNextRank)} de projets pour le rang $nextRank.'}',
      };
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

/// Le bien-être d'abord : il compte aussi dans les heures actives, donc il aide les deux règles. Puis la détente
/// gagnée : la part du jour, sans dépasser l'avance sur le sommeil, les 68 h, ni le bien-être. Sinon les projets,
/// jusqu'au rang suivant. [leisureTodayMin] = la détente déjà prise dans la journée vécue.
WeekPriority weekPriority(WeekHours h, {required int nightTargetMin, required int leisureTodayMin}) {
  if (h.wellMin <= h.leisureMin) return WeekPriority(HoursKind.well, h.leisureMin - h.wellMin + 1);
  final sleep = sleepToBeat(h.sleepMin, nightTargetMin);
  final lead = h.activeMin - sleep - leisureTodayMin;
  final credit = [
    lead,
    leisureDayShare(sleep, h.leisureMin - leisureTodayMin) - leisureTodayMin,
    kRestHoursMin - h.sleepMin - h.leisureMin,
    h.wellMin - h.leisureMin,
  ].reduce(math.min);
  final top = h.activeMin >= kRankMax * kRankStepMin;
  final rank = top ? null : h.activeMin ~/ kRankStepMin + 1;
  final toRank = top ? 0 : rank! * kRankStepMin - h.activeMin;
  if (credit > kLeisureFloorMin) return WeekPriority(HoursKind.leisure, credit, nextRank: rank, toNextRank: toRank);
  if (-lead > toRank) return WeekPriority(HoursKind.active, -lead, nextRank: rank, toNextRank: toRank, behind: true);
  return top ? const WeekPriority(HoursKind.leisure, 0) : WeekPriority(HoursKind.active, toRank, nextRank: rank, toNextRank: toRank);
}

import 'dart:math' as math;

import 'package:productivitwo_v1/utils/week_hours.dart';

/// L'objectif du moment, lu sur les deux barres des 7 jours (règle d'Emeric, maquette validée 2026-12-30) : les heures
/// actives doivent dépasser le sommeil, le bien-être doit dépasser la détente. Un conseil, jamais un blocage.
class WeekPriority {
  /// La partie à faire grandir : bien-être, projets, ou détente quand les deux règles sont tenues.
  final HoursKind kind;

  /// Ce qu'il manque pour passer devant ; pour la détente, ce qu'elle peut encore prendre.
  final int minutes;
  const WeekPriority(this.kind, this.minutes);

  String get title => switch (kind) {
        HoursKind.well => 'Objectif : ${spanExact(minutes)} pour toi',
        HoursKind.active => 'Objectif : ${spanExact(minutes)} sur tes projets',
        _ => 'Objectif tenu, profite',
      };

  /// En haut d'Aujourd'hui, à la place de la date : l'emoji, puis « 8 h 13 » et « de projets ».
  String get emoji => kind == HoursKind.leisure ? '✅' : '🎯';
  String get shortPart => switch (kind) {
        HoursKind.well => 'de bien-être',
        HoursKind.active => 'de projets',
        _ => 'de détente',
      };

  String get why => switch (kind) {
        HoursKind.well => 'Tu passeras alors plus de temps à prendre soin de toi qu’à te détendre.',
        HoursKind.active => 'Tu passeras alors plus de temps à avancer qu’à dormir.',
        _ => 'Tu peux te détendre ${spanExact(minutes)} sans déséquilibrer ta semaine.',
      };
}

/// Une nuit plus courte que la cible de plus d'une demi-heure ne baisse pas l'objectif : dormir moins ne fait pas gagner.
const kShortNightMin = 30;

/// Le sommeil à dépasser : celui des 7 jours, avec pour plancher sept nuits à la cible moins une demi-heure.
int sleepToBeat(int sleepMin, int nightTargetMin) => math.max(sleepMin, 7 * (nightTargetMin - kShortNightMin));

/// Le bien-être d'abord : il compte aussi dans les heures actives, donc il aide les deux règles.
WeekPriority weekPriority(WeekHours h, {required int nightTargetMin}) {
  if (h.wellMin <= h.leisureMin) return WeekPriority(HoursKind.well, h.leisureMin - h.wellMin + 1);
  final sleep = sleepToBeat(h.sleepMin, nightTargetMin);
  if (h.activeMin <= sleep) return WeekPriority(HoursKind.active, sleep - h.activeMin + 1);
  return WeekPriority(HoursKind.leisure, h.wellMin - h.leisureMin);
}

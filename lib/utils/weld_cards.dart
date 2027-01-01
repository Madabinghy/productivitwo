import 'dart:math' as math;

import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart' show routineReachedDays;
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/lived_day.dart';

/// Les cartes de routine qui se soudent (2027-01-01) : UNE carte par routine, en trois étapes. Le dessin simple, le dessin élaboré
/// et ses objets, puis la scène entière. Chaque jour tenu compte, un jour manqué n'enlève rien, et rien n'est stocké : tout vient
/// des coches. Changer une durée ici suffit.
const kWeldStages = [3, 21, 66];

/// Pièces de chaque étape : les traits du dessin simple, puis les pièces de la scène.
const kStagePieces = [3, 14, 9];

/// Le jour où chaque pièce est posée, du premier au dernier.
final List<int> weldEnds = [
  for (var s = 0; s < kWeldStages.length; s++)
    for (var i = 1, from = s == 0 ? 0 : kWeldStages[s - 1]; i <= kStagePieces[s]; i++) from + ((kWeldStages[s] - from) * i / kStagePieces[s]).round(),
];

/// Part d'une pièce passée à souder son contour ; le reste du temps, ses couleurs arrivent pendant que le métal refroidit.
const kPieceTrace = .74;

/// Pièces posées après [days] jours tenus (le dernier peut être en cours). Une pièce de plusieurs jours soude son contour un peu
/// chaque jour ; ses couleurs n'arrivent qu'à son dernier.
double weldPiecesAt(double days) {
  var from = 0;
  for (final (i, end) in weldEnds.indexed) {
    if (days < end) {
      final n = end - from, k = (days - from).floor(), t = days - from - k;
      if (k + 1 < n) return i + (k + t) / n * kPieceTrace;
      return i + (t > kPieceTrace ? t : (k + t / kPieceTrace) / n * kPieceTrace);
    }
    from = end;
  }
  return weldEnds.length.toDouble();
}

class WeldCard {
  final String id, name;

  /// Le dessin du catalogue, null = la flamme.
  final CatalogRoutine? art;

  /// Jours tenus depuis le début, et si aujourd'hui en fait partie.
  final int heldDays;
  final bool today;

  /// Activité chronométrée liée, et minutes d'une fois (le point de soudure avance à ce rythme).
  final String? linkedId;
  final int? onceMin;

  /// Une routine de la semaine ou du mois n'attend personne aujourd'hui : la tuile ne la propose pas d'elle-même.
  final bool daily;
  const WeldCard({required this.id, required this.name, this.art, required this.heldDays, required this.today, this.linkedId, this.onceMin, this.daily = true});

  /// L'étape en cours, 0 à 2 : celle qu'on finit aujourd'hui reste affichée jusqu'à demain.
  int get stage => math.min(kWeldStages.length - 1, kWeldStages.where((d) => heldDays - (today ? 1 : 0) >= d).length);

  /// Jours à tenir pour finir l'étape en cours.
  int get goal => kWeldStages[stage];

  /// Cadres gagnés : cuivre, argent, or.
  int get frames => kWeldStages.where((d) => heldDays >= d).length;
  bool get complete => frames == kWeldStages.length;
  int get left => math.max(0, goal - heldDays);

  /// Jours à tenir avant que la pièce en cours soit posée (aujourd'hui non tenu compris).
  int get pieceLeft => complete || (today && weldEnds.contains(heldDays)) ? 0 : weldEnds.firstWhere((e) => e > heldDays) - heldDays;

  /// Le chrono de l'activité liée soude la carte, ou celui de la routine elle-même (un minuteur sans activité liée).
  bool weldedBy(String activityId) => linkedId == activityId || id == activityId;
}

/// Les cartes des routines vivantes, jugées sur la journée vécue. Une routine quotidienne avance à chaque jour tenu, les
/// autres à chaque jour où elles sont faites.
List<WeldCard> weldCards(List<Activity> activities, List<HabitHit> hits, DateTime now,
    {int dayStartMin = kDefaultDayStartMin, CatalogRoutine? Function(Activity a)? artOf}) {
  final byId = <String, List<HabitHit>>{};
  for (final h in hits) {
    (byId[h.habitId] ??= []).add(h);
  }
  final today = ymdOf(livedDate(now, dayStartMin));
  return [
    for (final a in activities)
      if (!a.deleted && a.isHabit)
        () {
          final mine = byId[a.id] ?? const <HabitHit>[], daily = a.habitFreq == HabitFreq.daily;
          final held = daily
              ? routineReachedDays(a, mine, dayStartMin: dayStartMin, now: now)
              : {for (final h in mine) if (!h.ts.isAfter(now)) ymdOf(livedDate(h.ts, dayStartMin))};
          return WeldCard(
            id: a.id,
            name: a.name,
            art: artOf?.call(a),
            heldDays: held.length,
            today: held.contains(today),
            linkedId: a.linkedActivityId,
            onceMin: a.onceMin,
            daily: daily,
          );
        }(),
  ];
}

/// La carte à montrer : celle qu'on soude en ce moment (chrono sur son activité), sinon celle qui vient de gagner une pièce
/// ([heldId]), sinon la plus près de finir son étape parmi celles à tenir aujourd'hui. À égalité, un vrai dessin d'abord. null = tout est tenu :
/// une carte dont le jour est fait ne reste pas sur la page (retour user 2027-01-01). [skip] = écartées pour aujourd'hui,
/// [later] = repoussées : elles attendent que les autres soient faites.
WeldCard? pickWeldCard(List<WeldCard> cards, {String? runningId, String? heldId, Set<String> skip = const {}, Set<String> later = const {}}) {
  // Une carte complète n'a plus rien à finir.
  int rank(WeldCard c) => c.complete ? 1000 : c.left;
  WeldCard? best(Iterable<WeldCard> l) {
    WeldCard? b;
    for (final c in l) {
      if (b == null || rank(c) < rank(b) || (rank(c) == rank(b) && c.art != null && b.art == null)) b = c;
    }
    return b;
  }

  WeldCard? next(Iterable<WeldCard> l) => best(l.where((c) => c.art != null)) ?? best(l);
  final due = cards.where((c) => c.daily && !c.today && !skip.contains(c.id));
  return (runningId == null ? null : best(cards.where((c) => c.weldedBy(runningId) && !c.today))) ??
      cards.where((c) => c.id == heldId && c.today).firstOrNull ??
      next(due.where((c) => !later.contains(c.id))) ??
      next(due);
}

/// L'atelier : les cartes complètes (66 jours), celles en cours, la plus avancée d'abord, et les dessins du catalogue qu'aucune
/// routine ne soude encore. À égalité, les vrais dessins passent devant.
({List<WeldCard> finished, List<WeldCard> building, List<CatalogRoutine> toFind}) weldWorkshop(List<WeldCard> cards, List<CatalogRoutine> catalog) {
  int order(WeldCard a, WeldCard b) {
    final n = b.heldDays - a.heldDays, d = (a.art == null ? 1 : 0) - (b.art == null ? 1 : 0);
    return n != 0
        ? n
        : d != 0
            ? d
            : a.name.compareTo(b.name);
  }

  final used = {for (final c in cards) c.art?.id};
  return (
    finished: cards.where((c) => c.complete).toList()..sort(order),
    building: cards.where((c) => !c.complete).toList()..sort(order),
    toFind: [for (final r in catalog) if (!used.contains(r.id)) r],
  );
}

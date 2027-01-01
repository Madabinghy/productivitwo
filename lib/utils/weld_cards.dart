import 'dart:math' as math;

import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart' show RoutineSeries, routineReachedDays, routineSeries;
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/routine_cover.dart' show routineCover;
import 'package:productivitwo_v1/utils/lived_day.dart';

/// Les cartes de routine qui se soudent (2027-01-01) : UNE carte par routine, en quatre paliers de jours D'AFFILÉE. Le dessin simple,
/// le dessin élaboré, ses objets, puis la scène entière. Un palier atteint est acquis ; un jour manqué remet la série à zéro et le
/// dessin en cours s'éteint jusqu'à son record : on le rallume jour après jour. Rien n'est stocké, tout vient des coches.
const kWeldStages = [3, 7, 21, 66];

/// Pièces ajoutées à chaque palier : les traits du dessin simple, puis les pièces de la scène, qui compte depuis le premier jour.
const kStagePieces = [3, 7, 7, 9];

/// Le jour où chaque pièce de la scène est posée, du premier au dernier.
final List<int> weldEnds = [
  for (var s = 1; s < kWeldStages.length; s++)
    for (var i = 1, from = s == 1 ? 0 : kWeldStages[s - 1]; i <= kStagePieces[s]; i++) from + ((kWeldStages[s] - from) * i / kStagePieces[s]).round(),
];

/// Part d'une pièce passée à souder son contour ; le reste du temps, ses couleurs arrivent pendant que le métal refroidit.
const kPieceTrace = .74;

/// Pièces de la scène posées après [days] jours d'affilée (le dernier peut être en cours). Une pièce de plusieurs jours soude son contour un peu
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

  /// Jours d'affilée en cours, aujourd'hui compris s'il est tenu ([today]).
  final int run;
  final bool today;

  /// Plus longue série avant aujourd'hui : ce qui est acquis, et jusqu'où le dessin en cours a déjà été fait.
  final int record;

  /// Activité chronométrée liée, et minutes d'une fois (le point de soudure avance à ce rythme).
  final String? linkedId;
  final int? onceMin;

  /// Une routine de la semaine ou du mois n'attend personne aujourd'hui : la tuile ne la propose pas d'elle-même.
  final bool daily;

  /// Fois demandées aujourd'hui, et l'heure de celles déjà faites : chacune soude sa part de la pièce du jour (4 verres sur 5).
  final int need;
  final List<DateTime> hits;
  const WeldCard(
      {required this.id, required this.name, this.art, required this.run, int? record, required this.today, this.linkedId, this.onceMin, this.daily = true, this.need = 1, this.hits = const []})
      : record = record ?? run - (today ? 1 : 0);

  int get best => math.max(run, record);

  /// Le palier visé, 0 à 3 : celui qu'on atteint aujourd'hui reste affiché jusqu'à demain.
  int get stage => math.min(kWeldStages.length - 1, kWeldStages.where((d) => record >= d).length);

  /// Jours d'affilée à tenir pour atteindre le palier visé.
  int get goal => kWeldStages[stage];

  /// Cadres gagnés : fer, cuivre, argent, or.
  int get frames => kWeldStages.where((d) => best >= d).length;
  bool get complete => frames == kWeldStages.length;
  int get left => math.max(0, goal - run);

  /// Jours dessinés : une carte complète le reste, même si la série s'arrête.
  int get drawn => record >= kWeldStages.last ? record : run;

  /// Part du jour déjà faite, de 0 à 1 ; 0 une fois le jour tenu (il est dans [run]) ou la carte complète.
  double get part => today || record >= kWeldStages.last || need < 1 ? 0 : math.min(1, hits.length / need);

  /// Jours soudés, la part d'aujourd'hui comprise. Les couleurs de la pièce attendent que le jour soit tenu.
  double get weldedDays => drawn + weldShare(part);

  /// Ce qu'une part du jour soude : tout le trait du dessin simple, ou seulement le contour de la pièce.
  double weldShare(double part) => (stage == 0 ? 1 : kPieceTrace) * part;

  /// Jours à tenir avant que la pièce en cours soit posée (aujourd'hui non tenu compris).
  int get pieceLeft {
    if (complete || (today && (stage == 0 || weldEnds.contains(run)))) return 0;
    return stage == 0 ? 1 : weldEnds.firstWhere((e) => e > run) - run;
  }

  /// Le chrono de l'activité liée soude la carte, ou celui de la routine elle-même (un minuteur sans activité liée).
  bool weldedBy(String activityId) => linkedId == activityId || id == activityId;
}

/// Les cartes des routines vivantes, jugées sur la journée vécue. Une routine quotidienne compte ses jours d'affilée,
/// jours rattrapés ([bridgedOf]) et gelés ([frozenOf]) compris comme dans sa série ; les autres, chaque jour où elles sont faites.
List<WeldCard> weldCards(List<Activity> activities, List<HabitHit> hits, DateTime now,
    {int dayStartMin = kDefaultDayStartMin, CatalogRoutine? Function(Activity a)? artOf, Set<String> Function(Activity a)? bridgedOf, Set<String> Function(Activity a)? frozenOf}) {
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
          int run, record;
          bool done;
          if (daily) {
            RoutineSeries series(List<HabitHit> hits, DateTime at) =>
                routineSeries(a, hits, at, dayStartMin: dayStartMin, bridged: bridgedOf?.call(a) ?? const {}, frozen: frozenOf?.call(a) ?? const {});
            done = routineReachedDays(a, mine, dayStartMin: dayStartMin, now: now).contains(today);
            run = series(mine, now).current;
            record = series([for (final h in mine) if (ymdOf(livedDate(h.ts, dayStartMin)).compareTo(today) < 0) h], now.subtract(const Duration(days: 1))).longest;
          } else {
            final days = {for (final h in mine) if (!h.ts.isAfter(now)) ymdOf(livedDate(h.ts, dayStartMin))};
            done = days.contains(today);
            run = days.length;
            record = run - (done ? 1 : 0);
          }
          final todays = [if (daily && !done) for (final h in mine) if (ymdOf(livedDate(h.ts, dayStartMin)) == today) h.ts];
          return WeldCard(
            id: a.id,
            name: a.name,
            art: artOf?.call(a),
            run: run,
            record: record,
            today: done,
            linkedId: a.linkedActivityId,
            onceMin: a.onceMin,
            daily: daily,
            need: todays.isEmpty ? 1 : routineCover(a, mine, now, dayStartMin: dayStartMin, frozen: frozenOf?.call(a) ?? const {}).dayTarget,
            hits: todays,
          );
        }(),
  ];
}

/// La carte à montrer : celle qu'on soude en ce moment (chrono sur son activité), sinon celle qui vient d'être cochée
/// ([heldId]), sinon la plus près de son palier parmi celles à tenir aujourd'hui. À égalité, un vrai dessin d'abord. null = tout est tenu :
/// une carte dont le jour est fait ne reste pas sur la page (retour user 2027-01-01). [skip] = écartées pour aujourd'hui,
/// [later] = repoussées : elles attendent que les autres soient faites. Une routine déjà tenue dont le chrono repart reste là :
/// la page montre toujours ce qui est en cours.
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
      cards.where((c) => c.id == heldId).firstOrNull ??
      (runningId == null ? null : best(cards.where((c) => c.weldedBy(runningId)))) ??
      next(due.where((c) => !later.contains(c.id))) ??
      next(due);
}

/// L'atelier : les cartes complètes (66 jours), celles en cours, la plus avancée d'abord, et les dessins du catalogue qu'aucune
/// routine ne soude encore. À égalité, les vrais dessins passent devant.
({List<WeldCard> finished, List<WeldCard> building, List<CatalogRoutine> toFind}) weldWorkshop(List<WeldCard> cards, List<CatalogRoutine> catalog) {
  int order(WeldCard a, WeldCard b) {
    final n = b.best - a.best, d = (a.art == null ? 1 : 0) - (b.art == null ? 1 : 0);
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

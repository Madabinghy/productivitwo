import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart' show routineReachedDays;
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/lived_day.dart';

/// Les cartes de routine qui se soudent (maquette validée 2027-01-01) : un jour tenu = une pièce, [kWeldStrokes] pièces = la
/// carte est finie et la suivante commence. Un jour manqué n'enlève rien. Rien n'est stocké : tout vient des coches.
const kWeldStrokes = 7;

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

  /// Pièces soudées : une carte finie aujourd'hui reste entière jusqu'à demain.
  int get done => today && heldDays % kWeldStrokes == 0 ? kWeldStrokes : heldDays % kWeldStrokes;
  bool get finished => done == kWeldStrokes;

  /// Le chrono de l'activité liée soude la carte, ou celui de la routine elle-même (un minuteur sans activité liée).
  bool weldedBy(String activityId) => linkedId == activityId || id == activityId;

  /// Combien de fois la carte a été finie : elle reste alors entière dans l'atelier.
  int get rounds => heldDays ~/ kWeldStrokes;
}

/// Les cartes des routines vivantes, jugées sur la journée vécue. Une routine quotidienne gagne une pièce par jour tenu, les
/// autres par jour où elles sont faites.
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
/// ([heldId]), sinon la plus avancée parmi celles à tenir aujourd'hui. À égalité, un vrai dessin d'abord. null = tout est tenu :
/// une carte dont le jour est fait ne reste pas sur la page (retour user 2027-01-01). [skip] = écartées pour aujourd'hui,
/// [later] = repoussées : elles attendent que les autres soient faites.
WeldCard? pickWeldCard(List<WeldCard> cards, {String? runningId, String? heldId, Set<String> skip = const {}, Set<String> later = const {}}) {
  WeldCard? best(Iterable<WeldCard> l) {
    WeldCard? b;
    for (final c in l) {
      if (b == null || c.done > b.done || (c.done == b.done && c.art != null && b.art == null)) b = c;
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

/// L'atelier : les cartes déjà finies une fois (la plus soudée d'abord), celles en cours, et les dessins du catalogue qu'aucune
/// routine ne soude encore. Les vrais dessins passent devant les flammes.
({List<WeldCard> finished, List<WeldCard> building, List<CatalogRoutine> toFind}) weldWorkshop(List<WeldCard> cards, List<CatalogRoutine> catalog) {
  int order(WeldCard a, WeldCard b) {
    final d = (a.art == null ? 1 : 0) - (b.art == null ? 1 : 0);
    if (d != 0) return d;
    final n = b.rounds != a.rounds ? b.rounds - a.rounds : b.done - a.done;
    return n != 0 ? n : a.name.compareTo(b.name);
  }

  final used = {for (final c in cards) c.art?.id};
  return (
    finished: cards.where((c) => c.rounds > 0).toList()..sort(order),
    building: cards.where((c) => c.rounds == 0).toList()..sort(order),
    toFind: [for (final r in catalog) if (!used.contains(r.id)) r],
  );
}

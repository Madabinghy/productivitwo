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
  const WeldCard({required this.id, required this.name, this.art, required this.heldDays, required this.today, this.linkedId, this.onceMin});

  /// Pièces soudées : une carte finie aujourd'hui reste entière jusqu'à demain.
  int get done => today && heldDays % kWeldStrokes == 0 ? kWeldStrokes : heldDays % kWeldStrokes;
  bool get finished => done == kWeldStrokes;
}

/// Les cartes des routines quotidiennes vivantes, jugées sur la journée vécue.
List<WeldCard> weldCards(List<Activity> activities, List<HabitHit> hits, DateTime now,
    {int dayStartMin = kDefaultDayStartMin, CatalogRoutine? Function(Activity a)? artOf}) {
  final byId = <String, List<HabitHit>>{};
  for (final h in hits) {
    (byId[h.habitId] ??= []).add(h);
  }
  final today = ymdOf(livedDate(now, dayStartMin));
  return [
    for (final a in activities)
      if (!a.deleted && a.isHabit && a.habitFreq == HabitFreq.daily)
        () {
          final held = routineReachedDays(a, byId[a.id] ?? const [], dayStartMin: dayStartMin, now: now);
          return WeldCard(
            id: a.id,
            name: a.name,
            art: artOf?.call(a),
            heldDays: held.length,
            today: held.contains(today),
            linkedId: a.linkedActivityId,
            onceMin: a.onceMin,
          );
        }(),
  ];
}

/// La carte à montrer : celle qu'on soude en ce moment (chrono sur son activité), sinon celle qui vient de gagner une pièce
/// ([heldId]), sinon la plus avancée parmi celles à tenir aujourd'hui, sinon la plus avancée. À égalité, un vrai dessin d'abord.
WeldCard? pickWeldCard(List<WeldCard> cards, {String? runningId, String? heldId}) {
  WeldCard? best(Iterable<WeldCard> l) {
    WeldCard? b;
    for (final c in l) {
      if (b == null || c.done > b.done || (c.done == b.done && c.art != null && b.art == null)) b = c;
    }
    return b;
  }

  return (runningId == null ? null : best(cards.where((c) => c.linkedId == runningId && !c.today))) ??
      cards.where((c) => c.id == heldId && c.today).firstOrNull ??
      best(cards.where((c) => !c.today && c.art != null)) ??
      best(cards.where((c) => !c.today)) ??
      best(cards);
}

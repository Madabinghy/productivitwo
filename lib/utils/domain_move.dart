import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/now_choice.dart' show nowSpan;
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedName;

/// Le geste direct d'un domaine, sur sa tuile d'Organisation : une activité à lancer avec sa durée, sinon une routine à cocher.
class DomainMove {
  final Activity activity;

  /// Minutes à lancer ; 0 = une routine (+1).
  final int minutes;
  const DomainMove(this.activity, [this.minutes = 0]);

  bool get isRoutine => minutes == 0;
  String get label => isRoutine ? '${activity.name} · +1' : '${activity.name} · $minutes min';
}

/// D'abord ce que demande l'objectif du domaine ([committed]), puis l'activité la plus loin de son minimum sur 7 jours
/// ([missing], en minutes). [routines] : celles encore à faire aujourd'hui, déjà classées. null = tout est couvert.
DomainMove? domainMove({
  required Iterable<Activity> activities,
  required Map<String, int> missing,
  Set<String> committed = const {},
  List<Activity> routines = const [],
  int? freeMin,
}) {
  final late = [
    for (final a in activities)
      if (!a.deleted && !a.isHabit && a.role != ActivityRole.shopping && !isBasicNeedName(a.name) && (missing[a.id] ?? 0) > 0) a,
  ]..sort((x, y) {
      final c = (committed.contains(y.id) ? 1 : 0) - (committed.contains(x.id) ? 1 : 0);
      if (c != 0) return c;
      final m = missing[y.id]!.compareTo(missing[x.id]!);
      return m != 0 ? m : x.name.toLowerCase().compareTo(y.name.toLowerCase());
    });
  if (late.isNotEmpty) return DomainMove(late.first, nowSpan(missing[late.first.id]!, freeMin));
  if (routines.isEmpty) return null;
  return DomainMove(routines.where((r) => committed.contains(r.id)).firstOrNull ?? routines.first);
}

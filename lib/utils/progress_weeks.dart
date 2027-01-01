import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedName;
import 'package:productivitwo_v1/utils/week_hours.dart';

/// Ma progression, en tête d'Organisation (2027-01-01) : les heures actives semaine après semaine, et les activités qui montent.
/// Une « semaine » = 7 jours glissants ; la dernière finit maintenant, comme la jauge d'Aujourd'hui.
const kProgressWeeks = 8;

/// Une hausse plus petite ne se voit pas dans une semaine.
const kRiserMinMin = 20;

class ProgressWeeks {
  /// Minutes actives, de la plus ancienne à maintenant ; null = avant le premier chrono.
  final List<int?> weeks;
  final List<({Activity activity, int gainMin})> risers;
  const ProgressWeeks(this.weeks, this.risers);

  int get now => weeks.last ?? 0;
  int? get before => weeks.length < 2 ? null : weeks[weeks.length - 2];

  /// Combien de semaines de suite, juste avant, sont en dessous de celle-ci.
  int get beaten {
    var n = 0;
    for (var i = weeks.length - 2; i >= 0; i--) {
      final w = weeks[i];
      if (w == null || w >= now) break;
      n++;
    }
    return n;
  }
}

ProgressWeeks progressWeeks({
  required List<Session> sessions,
  required List<Activity> activities,
  required DateTime now,
  Set<String> leisureIds = const {},
  int weeks = kProgressWeeks,
}) {
  final live = [for (final s in sessions) if (!s.deleted) s];
  DateTime? first;
  for (final s in live) {
    if (first == null || s.startAt.isBefore(first)) first = s.startAt;
  }
  final ends = [for (var i = weeks - 1; i >= 0; i--) DateTime(now.year, now.month, now.day - 7 * i, now.hour, now.minute)];
  final mins = activeMinAt(sessions: live, activities: activities, now: now, ends: ends, leisureIds: leisureIds);
  // Une semaine à moitié suivie (le premier chrono tombe dedans) ne se compare pas.
  final out = <int?>[
    for (var i = 0; i < ends.length; i++)
      i == ends.length - 1 || (first != null && !first.isAfter(ends[i].subtract(const Duration(days: 6)))) ? mins[i] : null,
  ];

  final cut = now.subtract(const Duration(days: 7)), from = now.subtract(const Duration(days: 14));
  final gain = <String, int>{};
  int overlap(DateTime a, DateTime b, DateTime x, DateTime y) {
    final s = a.isAfter(x) ? a : x, e = b.isBefore(y) ? b : y;
    return e.isAfter(s) ? e.difference(s).inMinutes : 0;
  }

  for (final s in live) {
    final end = s.endAt ?? now;
    if (!end.isAfter(from)) continue;
    gain[s.activityId] = (gain[s.activityId] ?? 0) + overlap(s.startAt, end, cut, now) - overlap(s.startAt, end, from, cut);
  }
  final risers = [
    if (out.length > 1 && out[out.length - 2] != null)
      for (final a in activities)
        if (!a.deleted && !leisureIds.contains(a.id) && !isBasicNeedName(a.name) && (gain[a.id] ?? 0) >= kRiserMinMin) (activity: a, gainMin: gain[a.id]!),
  ]..sort((x, y) => y.gainMin.compareTo(x.gainMin));
  return ProgressWeeks(out, risers);
}

/// Ce que la semaine a de bon à dire ; sinon ce qu'il reste à faire pour rattraper celle d'avant. Jamais « moins bien ».
String progressHeadline(ProgressWeeks p, {bool minimum = false}) {
  final before = p.before;
  if (before == null) return 'Ta première semaine suivie';
  if (p.beaten >= p.weeks.length - 1) return 'Ta meilleure semaine depuis ${p.weeks.length} semaines';
  if (p.beaten >= 2) return 'Mieux que tes ${p.beaten} semaines d’avant';
  final d = p.now - before;
  if (d > 0) return '+${spanExact(d)} sur la semaine d’avant';
  if (d == 0) return 'Autant que la semaine d’avant';
  return minimum ? 'Tu tiens l’essentiel, le reste attend' : 'Encore ${spanExact(-d)} pour égaler la semaine d’avant';
}

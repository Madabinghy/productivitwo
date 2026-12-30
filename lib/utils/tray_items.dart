import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/block_push.dart';
import 'package:productivitwo_v1/utils/half_days.dart';
import 'package:productivitwo_v1/utils/planning.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart' show frequentActivities;
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedName;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;

/// Une carte de la réserve : un bloc prêt à poser.
class TrayItem {
  final String key, title;
  final int dur;

  /// « reste 1 h 20 » ; null = rien à dire.
  final String? note;

  /// Tout le temps voulu est déjà posé ce jour-là.
  final bool covered;
  final Activity? activity;
  final String? timeBlock;
  const TrayItem({required this.key, required this.title, required this.dur, this.note, this.covered = false, this.activity, this.timeBlock});

  ScheduleBlock build() => ScheduleBlock(
      startTime: '00:00',
      durationMin: dur,
      title: title,
      category: timeBlock != null ? timeBlockCategory(timeBlock!) : 'personal',
      activityId: activity?.id,
      timeBlock: timeBlock);
}

/// La réserve d'un jour, [daysAhead] jours après aujourd'hui : les blocs de temps, puis les activités à qui il reste
/// du temps (les plus en retard d'abord), complétées par les plus chronométrées. [fromMin] : aujourd'hui, un bloc
/// déjà passé ne couvre plus rien. [only] : les activités d'un domaine, TOUTES montrées, celles à qui il reste du temps
/// d'abord, puis par nom.
List<TrayItem> trayItems({
  required List<Activity> activities,
  required List<Session> sessions,
  required List<ActivityPace> pace,
  required List<ScheduleBlock> blocks,
  required DateTime now,
  required int daysAhead,
  int fromMin = 0,
  int max = 8,
  List<Activity>? only,
}) {
  final posted = <String, int>{};
  for (final b in blocks) {
    final a = b.activityId;
    if (a == null || b.status != 'pending') continue;
    final p = b.startTime.split(':');
    final start = (int.tryParse(p.first) ?? 0) * 60 + (p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
    final left = start + b.durationMin - (start > fromMin ? start : fromMin);
    if (left > 0) posted[a] = (posted[a] ?? 0) + left;
  }
  if (only != null) {
    final needs = {
      for (final p in pace) p.activity.id: daysAhead <= 0 ? p.missingMin : (daysAhead == 1 ? p.tomorrowNeedMin : p.activity.goalMin),
    };
    TrayItem card(Activity a) {
      final min = needs[a.id] ?? 0, left = min - (posted[a.id] ?? 0), asked = min >= 5;
      final dur = usualMin(a.id, sessions, now) ?? (asked ? snapUp(min).clamp(30, 90) : 60);
      final state = !asked ? '' : (left >= 5 ? ' · reste ${spanExact(left)}' : ' · tout est posé ✓');
      return TrayItem(key: a.id, title: a.name, dur: dur, note: '${spanExact(dur)}$state', covered: asked && left < 5, activity: a);
    }

    int rank(TrayItem t) => t.covered ? 2 : ((needs[t.key] ?? 0) >= 5 ? 0 : 1);
    return [for (final a in only) card(a)]..sort((a, b) {
        final c = rank(a).compareTo(rank(b));
        return c != 0 ? c : a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
  }
  final need = <(Activity, int)>[
    for (final p in pace)
      if (!isBasicNeedName(p.activity.name))
        (p.activity, daysAhead <= 0 ? p.missingMin : (daysAhead == 1 ? p.tomorrowNeedMin : p.activity.goalMin)),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  final out = [
    for (final k in const ['deep', 'small', 'leisure'])
      TrayItem(key: k, title: kTimeBlockLabels[k]!, dur: timeBlockDefaultMin(k), timeBlock: k),
  ];
  final covered = <TrayItem>[];
  final seen = <String>{};
  for (final (a, min) in need) {
    if (min < 5) continue;
    seen.add(a.id);
    final left = min - (posted[a.id] ?? 0);
    if (left >= 5) {
      if (out.length < max) {
        out.add(TrayItem(key: a.id, title: a.name, dur: snapUp(left).clamp(15, 90), note: 'reste ${spanExact(left)}', activity: a));
      }
    } else {
      covered.add(TrayItem(key: a.id, title: a.name, dur: snapUp(min).clamp(15, 90), note: 'tout est posé ✓', covered: true, activity: a));
    }
  }
  for (final a in frequentActivities(sessions, activities, now, max: max)) {
    if (out.length >= max) break;
    if (seen.add(a.id)) out.add(TrayItem(key: a.id, title: a.name, dur: 60, activity: a));
  }
  return [...out, ...covered.take(3)];
}

/// La durée habituelle d'une activité : la médiane de ses chronos des 90 derniers jours, au quart d'heure, 3 h au plus.
int? usualMin(String activityId, List<Session> sessions, DateTime now) {
  final since = now.subtract(const Duration(days: 90));
  final l = [
    for (final s in sessions)
      if (!s.deleted && s.activityId == activityId && s.endAt != null && s.startAt.isAfter(since) && s.endAt!.difference(s.startAt).inMinutes >= 10)
        s.endAt!.difference(s.startAt).inMinutes,
  ]..sort();
  return l.isEmpty ? null : snapUp(l[l.length ~/ 2]).clamp(15, 180);
}

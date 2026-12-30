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
/// déjà passé ne couvre plus rien.
List<TrayItem> trayItems({
  required List<Activity> activities,
  required List<Session> sessions,
  required List<ActivityPace> pace,
  required List<ScheduleBlock> blocks,
  required DateTime now,
  required int daysAhead,
  int fromMin = 0,
  int max = 8,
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

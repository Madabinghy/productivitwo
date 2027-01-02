import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/active_sides.dart' show wellActivityIds;
import 'package:productivitwo_v1/utils/half_days.dart';
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/utils/now_choice.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedName;
import 'package:productivitwo_v1/utils/today_logic.dart' show blockStartMin;
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/week_priority.dart';

/// Chaque activité face à son minimum sur 7 jours glissants (Montre suisse), hors domaines en veille.
Map<String, ActivityPace> watchPaceNow(AppLogic logic, DateTime now) {
  final st = logic.state;
  final resting = {for (final d in st.activeDomains) if (logic.isDomainResting(d.id)) d.id};
  final pace = paceOn(now,
      activities: st.activities.where((a) => !resting.contains(a.domainId)).toList(),
      minutes: minutesByActivityDay(st.sessions, now),
      frozenOf: (a) => logic.frozenOf(a.id));
  return {for (final p in pace) p.activity.id: p};
}

/// Quoi faire maintenant, avec l'état de l'app. Une activité sans minimum ne vient que du programme ; une activité
/// prévue plus tard aujourd'hui attend son heure.
NowChoice nowChoiceNow(AppLogic logic, WeekPriority goal, {DateTime? now, int? nowMin}) {
  final at = now ?? DateTime.now();
  final min = nowMin ?? logic.livedNowMinNow;
  final st = logic.state;
  final blocks = logic.todayBlocks;
  final later = {for (final b in blocks) if (b.status == 'pending' && b.activityId != null && blockStartMin(b) > min) b.activityId!};
  final last = <String, DateTime>{};
  for (final s in st.sessions) {
    if (s.deleted) continue;
    final end = s.endAt ?? at;
    final l = last[s.activityId];
    if (l == null || end.isAfter(l)) last[s.activityId] = end;
  }
  final today = livedDayStart(at, logic.dayStartMin);
  int? idle(String id) {
    final l = last[id];
    if (l == null) return null;
    final d = livedDayStart(l, logic.dayStartMin);
    return DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  }

  final all = <(HoursKind, NowCandidate)>[
    for (final p in watchPaceNow(logic, at).values)
      if (!p.activity.deleted && !p.activity.isHabit && p.activity.role != ActivityRole.shopping && p.activity.goalMin >= 5)
        if (!isBasicNeedName(p.activity.name) && !later.contains(p.activity.id) && !logic.isActivitySnoozed(p.activity.id, at))
          (hoursKindOfActivity(p.activity, leisureActivityIds, wellActivityIds), (activity: p.activity, missingMin: p.missingMin, idleDays: idle(p.activity.id))),
  ]..sort((x, y) {
      final m = y.$2.missingMin.compareTo(x.$2.missingMin);
      return m != 0 ? m : x.$2.activity.name.toLowerCase().compareTo(y.$2.activity.name.toLowerCase());
    });
  return chooseNow(
    blocks: blocks,
    nowMin: min,
    activities: st.activities,
    projects: logic.currentProjects,
    wellGapMin: goal.kind == HoursKind.well ? goal.minutes : 0,
    well: [for (final x in all) if (x.$1 == HoursKind.well) x.$2],
    behind: [for (final x in all) if (isActiveKind(x.$1) && x.$2.missingMin > 0) x.$2],
    reserveMin: goal.reserve,
  );
}

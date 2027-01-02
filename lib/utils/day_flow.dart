import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/utils/now_choice.dart';
import 'package:productivitwo_v1/utils/project_progress.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isSleepBlock, isSleepName;
import 'package:productivitwo_v1/utils/today_logic.dart' show blockEndMin, blockStartMin;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;

/// « Ma journée » (maquette validée le 2027-01-02) : un seul fil, ce qui est fait, ce que je fais, la suite. Rien de
/// stocké ; un bloc passé sans être fait n'y est pas (jamais de reproche).
class FlowItem {
  /// « 09:05 ».
  final String clock;
  final String title, sub;
  const FlowItem(this.clock, this.title, this.sub);
}

class DayFlow {
  final List<FlowItem> done, next;
  final FlowItem? now;

  /// Actions cochées aujourd'hui, et sur 7 jours.
  final int today, week;
  const DayFlow({this.done = const [], this.now, this.next = const [], this.today = 0, this.week = 0});

  bool get isEmpty => done.isEmpty && now == null && next.isEmpty;

  /// « 2 actions · 14 en 7 jours ».
  String? get count {
    String n(int x) => '$x action${x > 1 ? 's' : ''}';
    if (week == 0) return null;
    return today == 0 ? '${n(week)} en 7 jours' : '${n(today)} · $week en 7 jours';
  }
}

/// Un chrono plus court n'a pas sa ligne.
const kFlowMinMin = 3;

class _Run {
  final Activity activity;
  final DoneItem? action;
  final DateTime start;
  DateTime end;
  Duration time;
  _Run(this.activity, this.action, this.start, this.end) : time = end.difference(start);
}

String _clockAt(DateTime d) => '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}';
String _sub(List<String?> parts) => parts.nonNulls.where((x) => x.isNotEmpty).join(' · ');

DayFlow dayFlow({
  required Iterable<Project> projects,
  required Iterable<Activity> activities,
  required Iterable<Session> sessions,
  required List<ScheduleBlock> blocks,
  required DateTime now,
  required int dayStartMin,
}) {
  final byId = {for (final a in activities) a.id: a};
  final wall = weekWall(projects, activities, now, dayStartMin: dayStartMin);
  final ticked = {for (final x in wall.last.items) x.action.id: x};
  final from = livedDayStart(now, dayStartMin), nowMin = livedNowMin(now, dayStartMin);
  String? fromOf(DoneItem x) => x.project?.title ?? x.owner?.name;

  // Les chronos du jour : tous ceux d'une action cochée en une ligne, les autres réunis quand ils se suivent.
  final runs = <_Run>[];
  final day = [
    for (final s in sessions)
      if (!s.deleted && s.endAt != null && s.endAt!.isAfter(from) && byId[s.activityId] != null && !isSleepName(byId[s.activityId]!.name)) s,
  ]..sort((a, b) => a.startAt.compareTo(b.startAt));
  for (final s in day) {
    final action = ticked[s.actionId];
    final start = s.startAt.isBefore(from) ? from : s.startAt;
    final same = action != null
        ? runs.where((r) => r.action == action).firstOrNull
        : (runs.isNotEmpty && runs.last.action == null && runs.last.activity.id == s.activityId ? runs.last : null);
    if (same == null) {
      runs.add(_Run(byId[s.activityId]!, action, start, s.endAt!));
    } else {
      same.time += s.endAt!.difference(start);
      if (s.endAt!.isAfter(same.end)) same.end = s.endAt!;
    }
  }
  final done = <(DateTime, FlowItem)>[];
  for (final r in runs) {
    final min = r.time.inMinutes, x = r.action;
    if (x == null && min < kFlowMinMin) continue;
    final span = min == 0 ? null : spanExact(min);
    done.add((r.end, FlowItem(_clockAt(r.start), x?.action.title ?? r.activity.name, _sub([span, if (x != null) fromOf(x)]))));
  }
  for (final x in ticked.values) {
    if (runs.any((r) => r.action == x)) continue;
    done.add((x.at, FlowItem(_clockAt(x.at), x.action.title, _sub([fromOf(x)]))));
  }

  // Un bloc fait sans chrono ni action cochée (rendez-vous, routine) compte aussi.
  final midnight = DateTime(from.year, from.month, from.day);
  DateTime at(int min) => midnight.add(Duration(minutes: min));
  final live = [for (final b in blocks) if (b.status != 'deleted' && b.status != 'skipped' && !isSleepBlock(b, byId)) b]
    ..sort((a, b) => blockStartMin(a).compareTo(blockStartMin(b)));
  for (final b in live.where((b) => b.status == 'done' && b.timeBlock == null)) {
    final start = at(blockStartMin(b)), end = at(blockEndMin(b));
    final told = b.targetActionIds.any(ticked.containsKey) ||
        runs.any((r) => r.start.isBefore(end) && r.end.isAfter(start) && (r.activity.id == b.activityId || (b.projectId != null && r.action?.project?.id == b.projectId)));
    if (!told) done.add((end.isAfter(now) ? now : end, FlowItem(b.startTime, _titleOf(b, projects, activities, byId), spanExact(b.durationMin))));
  }
  done.sort((a, b) => a.$1.compareTo(b.$1));

  // Maintenant : le chrono, sinon le bloc commencé.
  final current = blockToDo(blocks.where((b) => !isSleepBlock(b, byId)), nowMin, projects, activities);
  final started = current != null && blockStartMin(current) <= nowMin ? current : null;
  final open = sessions.where((s) => !s.deleted && s.endAt == null && byId[s.activityId] != null).lastOrNull;
  FlowItem? item;
  if (open != null) {
    final x = findAction(open.actionId, projects, activities);
    final min = now.difference(open.startAt).inMinutes;
    item = FlowItem(_clockAt(open.startAt), x?.action.title ?? byId[open.activityId]!.name,
        _sub([min < 1 ? 'ça commence' : '${spanExact(min)} au chrono', x?.project?.title ?? x?.owner?.name]));
  } else if (started != null) {
    item = FlowItem(started.startTime, _titleOf(started, projects, activities, byId),
        _sub(['encore ${spanExact(blockEndMin(started) - nowMin)}', _fromOf(started, projects, activities)]));
  }

  return DayFlow(
    done: [for (final x in done) x.$2],
    now: item,
    next: [
      for (final b in live)
        if (b.status == 'pending' && b.category != 'break' && blockStartMin(b) > nowMin && !aimsDone(b, projects, activities))
          FlowItem(b.startTime, _titleOf(b, projects, activities, byId), _sub([spanExact(b.durationMin), _fromOf(b, projects, activities)])),
    ],
    today: ticked.length,
    week: wall.fold(0, (n, d) => n + d.items.length),
  );
}

String _titleOf(ScheduleBlock b, Iterable<Project> projects, Iterable<Activity> activities, Map<String, Activity> byId) {
  final x = openAim(b, projects, activities);
  final t = b.title.trim();
  return x?.action.title ?? (t.isNotEmpty ? t : byId[b.activityId]?.name ?? 'Bloc');
}

String? _fromOf(ScheduleBlock b, Iterable<Project> projects, Iterable<Activity> activities) {
  final x = openAim(b, projects, activities);
  final from = x?.project?.title ?? x?.owner?.name ?? projects.where((p) => p.id == b.projectId).firstOrNull?.title;
  return from == b.title.trim() ? null : from;
}

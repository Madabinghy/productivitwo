import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/dashboard_tiles.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/utils/now_choice.dart';
import 'package:productivitwo_v1/utils/project_progress.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isSleepBlock, isSleepName;
import 'package:productivitwo_v1/utils/today_logic.dart' show blockEndMin, blockStartMin;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;

/// Ce que dit la journée : minutes faites, restantes dans le bloc en cours, prévues ensuite, actions cochées, blocs à venir.
typedef DayFigures = ({int done, int left, int ahead, int ticked, ScheduleBlock? current, List<ScheduleBlock> next, String Function(ScheduleBlock) titleOf});

/// « Ma journée » (2027-01-02) : une tuile de la taille des autres, le temps fait puis la prochaine chose. Jamais la liste de
/// ce qui est fait : trop de petites choses dans une journée. Un bloc passé sans être fait n'est pas dit.
ProgramTile dayTile({
  required Iterable<Project> projects,
  required Iterable<Activity> activities,
  required Iterable<Session> sessions,
  required List<ScheduleBlock> blocks,
  required DateTime now,
  required int dayStartMin,
}) {
  final f = dayFigures(projects: projects, activities: activities, sessions: sessions, blocks: blocks, now: now, dayStartMin: dayStartMin);
  final (:done, :left, :ahead, :ticked, :current, :next, :titleOf) = f;
  final first = next.firstOrNull;

  return ProgramTile(
    badge: ticked == 0 ? null : '$ticked action${ticked > 1 ? 's' : ''}',
    value: done > 0 ? '${spanExact(done)} de fait' : (left > 0 ? titleOf(current!) : first != null ? titleOf(first) : 'Rien de prévu'),
    sub: first != null
        ? (done > 0 || left > 0 ? 'puis ${first.startTime} ${titleOf(first)}' : 'à ${first.startTime}')
        : done > 0 || left > 0
            ? 'plus rien de prévu ensuite'
            : 'touche pour ajouter un bloc',
    strip: done + left + ahead == 0
        ? const []
        : [
            if (done > 0) StripPiece(done, TileMark.on),
            if (left > 0) StripPiece(left, TileMark.current),
            if (ahead > 0) StripPiece(ahead, TileMark.off),
          ],
  );
}

DayFigures dayFigures({
  required Iterable<Project> projects,
  required Iterable<Activity> activities,
  required Iterable<Session> sessions,
  required List<ScheduleBlock> blocks,
  required DateTime now,
  required int dayStartMin,
}) {
  final byId = {for (final a in activities) a.id: a};
  final from = livedDayStart(now, dayStartMin), nowMin = livedNowMin(now, dayStartMin);
  final day = [
    for (final s in sessions)
      if (!s.deleted && (s.endAt ?? now).isAfter(from) && byId[s.activityId] != null && !isSleepName(byId[s.activityId]!.name)) s,
  ];
  var time = Duration.zero;
  for (final s in day) {
    time += (s.endAt ?? now).difference(s.startAt.isBefore(from) ? from : s.startAt);
  }
  var done = time.isNegative ? 0 : time.inMinutes;

  final midnight = DateTime(from.year, from.month, from.day);
  final live = [for (final b in blocks) if (b.status != 'deleted' && b.status != 'skipped' && !isSleepBlock(b, byId)) b]
    ..sort((a, b) => blockStartMin(a).compareTo(blockStartMin(b)));
  // Un rendez-vous coché sans chrono compte aussi.
  for (final b in live.where((b) => b.status == 'done')) {
    final start = midnight.add(Duration(minutes: blockStartMin(b))), end = midnight.add(Duration(minutes: blockEndMin(b)));
    if (!day.any((s) => s.startAt.isBefore(end) && (s.endAt ?? now).isAfter(start))) done += b.durationMin;
  }

  final todo = [for (final b in live) if (b.status == 'pending' && b.category != 'break' && !aimsDone(b, projects, activities)) b];
  final next = [for (final b in todo) if (blockStartMin(b) > nowMin) b];
  final current = blockToDo(todo, nowMin, projects, activities);
  final left = current != null && blockStartMin(current) <= nowMin ? blockEndMin(current) - nowMin : 0;
  final ahead = next.fold(0, (n, b) => n + b.durationMin);
  final ticked = weekWall(projects, activities, now, dayStartMin: dayStartMin).last.items.length;

  String titleOf(ScheduleBlock b) {
    final t = openAim(b, projects, activities)?.action.title ?? b.title.trim();
    return t.isNotEmpty ? t : byId[b.activityId]?.name ?? 'Bloc';
  }

  return (done: done, left: left, ahead: ahead, ticked: ticked, current: current, next: next, titleOf: titleOf);
}

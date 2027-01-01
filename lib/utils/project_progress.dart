import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/actions_logic.dart' show kFlowTaskId;
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/interventions.dart' show isMilestoneTask;
import 'package:productivitwo_v1/utils/lived_day.dart';

/// Ce qui a avancé dans les projets (2027-01) : une action cochée = une brique posée le jour où elle a été faite.
/// Rien de stocké : tout se relit dans `doneAt`. Le mur ne montre que du fait, jamais de retard.

class DoneItem {
  final TaskAction action;
  final Project? project;
  final ProjectTask? task;
  final Activity? owner;
  final DateTime at;
  const DoneItem({required this.action, required this.at, this.project, this.task, this.owner});
}

class WallDay {
  final DateTime day;
  final bool today;
  /// Dans l'ordre où elles ont été faites (la première posée en bas).
  final List<DoneItem> items;
  const WallDay({required this.day, required this.today, required this.items});
}

/// Les 7 dernières journées vécues, aujourd'hui en dernier.
List<WallDay> weekWall(Iterable<Project> projects, Iterable<Activity> activities, DateTime now, {required int dayStartMin}) {
  final today = livedDate(now, dayStartMin);
  final days = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
  final byDay = {for (final d in days) ymdOf(d): <DoneItem>[]};
  void add(DoneItem x) => byDay[ymdOf(livedDate(x.at, dayStartMin))]?.add(x);
  for (final p in projects) {
    if (p.status == 'deleted') continue;
    for (final t in p.tasks) {
      for (final a in t.actions) {
        if (a.done && a.doneAt != null) add(DoneItem(action: a, at: a.doneAt!, project: p, task: t));
      }
    }
  }
  for (final act in activities) {
    if (act.deleted) continue;
    for (final a in act.ownActions) {
      if (a.done && a.doneAt != null) add(DoneItem(action: a, at: a.doneAt!, owner: act));
    }
  }
  return [
    for (final d in days)
      WallDay(day: d, today: d == days.last, items: byDay[ymdOf(d)]!..sort((a, b) => a.at.compareTo(b.at))),
  ];
}

/// Actions faites par projet sur ces 7 jours.
Map<String, int> doneByProject(List<WallDay> wall) {
  final out = <String, int>{};
  for (final d in wall) {
    for (final x in d.items) {
      if (x.project != null) out.update(x.project!.id, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return out;
}

/// Une tâche dont toutes les actions sont cochées mais qui n'est pas encore passée en faite. Jamais « Au fil de
/// l'eau » (sans fin) ni la séance elle-même (🎯 : elle se clôt par son bilan).
bool isFullyTicked(ProjectTask t) =>
    t.id != kFlowTaskId &&
    t.status != 'done' &&
    t.status != 'skipped' &&
    !isMilestoneTask(t) &&
    t.actions.isNotEmpty &&
    t.actions.every((a) => a.done);

List<ProjectTask> fullyTickedTasks(Project p) => p.tasks.where(isFullyTicked).toList();

ProjectTask? taskOfAction(Project p, TaskAction a) => p.tasks.where((t) => t.actions.any((x) => x.id == a.id)).firstOrNull;

/// Ce qu'une action cochée a fait avancer. [finished] = la tâche qu'elle vient de finir.
String advanceLine(TaskAction a, {Project? project, ProjectTask? task, bool finished = false}) {
  if (project == null || task == null || task.id == kFlowTaskId) return '« ${a.title} » faite';
  if (finished) {
    final counted = project.tasks.where((t) => t.id != kFlowTaskId && t.status != 'skipped');
    return 'Tâche finie : ${shortTaskTitle(task)} · ${counted.where((t) => t.status == 'done').length} / ${counted.length}';
  }
  final left = task.actions.where((x) => !x.done).length;
  if (left == 0) return '« ${a.title} » faite';
  return 'Fait · encore $left dans « ${shortTaskTitle(task)} »';
}

/// Titre d'une tâche sans l'émoji de rôle en tête.
String shortTaskTitle(ProjectTask t) => t.title.replaceFirst(RegExp(r'^[^\p{L}\p{N}«(]+', unicode: true), '');

/// L'état d'un projet en deux mots : d'abord ce qui a avancé, sinon où il en est de son plan (fait − attendu).
({String label, bool good, bool late}) projectStateChip({required int doneThisWeek, required int planDelta}) {
  if (doneThisWeek > 0) return (label: '+$doneThisWeek en 7 jours', good: true, late: false);
  if (planDelta < 0) return (label: '${-planDelta} à rattraper', good: false, late: true);
  if (planDelta > 0) return (label: '+$planDelta d\'avance', good: true, late: false);
  return (label: 'à jour', good: true, late: false);
}

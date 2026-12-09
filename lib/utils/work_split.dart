import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/actions_logic.dart' show isFolderProject, isUpcomingTask, rootProjectOf, workDate;
import 'package:productivitwo_v1/utils/interventions.dart';

/// Projets d'un côté, travail de l'autre (maquette validée 2026-12-09 « Projets, travail et rangs », lot 2) :
/// **Mes projets** = ce qui a un but et une fin (l'app, la maison) ; **Mon travail** = ce qui revient de séance en
/// séance (les cours, les formations). Rien de neuf dans les projets : seul l'affichage se sépare.
enum ProjectSide { own, work }

const kSideOwn = 'own';
const kSideWork = 'work';

/// Les choix faits à la main (`data/meta.projectSides {<id de projet>: own|work}`).
Map<String, String> parseProjectSides(dynamic raw) => raw is Map
    ? {
        for (final e in raw.entries)
          if (e.value == kSideOwn || e.value == kSideWork) '${e.key}': '${e.value}',
      }
    : const {};

ProjectSide? _picked(String? v) => v == kSideWork ? ProjectSide.work : (v == kSideOwn ? ProjectSide.own : null);

/// Le côté d'un projet : celui choisi à la main pour lui, sinon pour son dossier, sinon deviné — du TRAVAIL dès
/// que le projet, ou un projet du même dossier, porte une séance datée.
ProjectSide sideOf(Project p, List<Project> all, {Map<String, String> overrides = const {}}) {
  final root = rootProjectOf(p, all);
  final picked = _picked(overrides[p.id]) ?? _picked(overrides[root.id]);
  if (picked != null) return picked;
  final family = all.where((x) => x.id == root.id || rootProjectOf(x, all).id == root.id);
  return family.any(hasSessions) ? ProjectSide.work : ProjectSide.own;
}

/// Le côté de tous les projets en une passe (clé = id du projet) : mêmes règles que [sideOf].
Map<String, ProjectSide> sidesOf(List<Project> all, {Map<String, String> overrides = const {}}) {
  final rootOf = {for (final p in all) p.id: rootProjectOf(p, all).id};
  final workRoots = {for (final p in all) if (hasSessions(p)) rootOf[p.id]!};
  return {
    for (final p in all)
      p.id: _picked(overrides[p.id]) ?? _picked(overrides[rootOf[p.id]]) ?? (workRoots.contains(rootOf[p.id]) ? ProjectSide.work : ProjectSide.own),
  };
}

/// Le projet porte-t-il de vraies séances ? Une séance native, ou un jalon accompagné de sa préparation ou de sa
/// clôture. Un simple jalon de plan (« V1 livrée ») n'en fait pas du travail récurrent.
bool hasSessions(Project p) => interventionsOf(p).any((i) => i.native != null || i.prep != null || i.closure != null);

bool _live(Project p) => p.status == 'active' && !p.paused;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Une séance à venir (ou passée sans être faite) du travail, avec son client.
class WorkSession {
  final Intervention session;
  /// Le dossier du projet (le client), sinon le projet lui-même.
  final Project client;
  final int daysTo;
  const WorkSession(this.session, this.client, this.daysTo);

  Project get project => session.project;
  bool get late => daysTo < 0;

  /// La séance est-elle prête ? Sans tâche de préparation, il n'y a rien à préparer.
  bool get prepared => switch (session.prepState) { PrepState.todo || PrepState.readyToPrint => false, _ => true };

  /// « prête » · « à imprimer » · « 1 / 3 préparé » · « à préparer ».
  String get prepLabel => switch (session.prepState) {
        PrepState.none => 'sans préparation',
        PrepState.done || PrepState.ready => 'prête',
        PrepState.readyToPrint => 'à imprimer',
        PrepState.todo => session.prepTotal == 0 ? 'à préparer' : '${session.prepTotal - session.prepOpen} / ${session.prepTotal} préparé',
      };

  /// « aujourd'hui » · « demain » · « dans 5 j » · « en retard ».
  String get whenLabel => daysTo < 0 ? 'en retard' : (daysTo == 0 ? 'aujourd\'hui' : (daysTo == 1 ? 'demain' : 'dans $daysTo j'));

  /// La tâche à ouvrir : la préparation tant qu'elle n'est pas finie, sinon la séance.
  ProjectTask get taskToOpen => !prepared && session.prep != null ? session.prep! : session.milestone;
}

int _startMinOf(Intervention i) {
  final t = i.native?.startTime.split(':');
  if (t == null || t.length != 2) return 0;
  return (int.tryParse(t[0]) ?? 0) * 60 + (int.tryParse(t[1]) ?? 0);
}

/// La fenêtre des séances à préparer (demande user 2026-12-09 : voir 30 séances d'un coup décourage) : du lundi
/// de cette semaine au dimanche de la semaine prochaine. Elle avance chaque lundi.
({DateTime from, DateTime to}) workWindow(DateTime today) {
  final monday = DateTime(today.year, today.month, today.day - (today.weekday - 1));
  return (from: monday, to: DateTime(monday.year, monday.month, monday.day + 13));
}

List<WorkSession> _openSessions(List<Project> all, DateTime today, Map<String, String> overrides, bool Function(DateTime date) keep) {
  final d = _day(today);
  final sides = sidesOf(all, overrides: overrides);
  final out = <WorkSession>[];
  for (final p in all) {
    if (!_live(p) || isFolderProject(p, all) || sides[p.id] != ProjectSide.work) continue;
    for (final i in interventionsOf(p)) {
      if (i.isDone || i.isCancelled || !keep(_day(i.date))) continue;
      out.add(WorkSession(i, rootProjectOf(p, all), _day(i.date).difference(d).inDays));
    }
  }
  out.sort((a, b) {
    final c = a.session.date.compareTo(b.session.date);
    return c != 0 ? c : _startMinOf(a.session).compareTo(_startMinOf(b.session));
  });
  return out;
}

/// Les séances du travail pas encore faites de la fenêtre ([workWindow]) : cette semaine et la suivante, par date
/// puis heure. Une séance de cette semaine déjà passée y reste, « en retard ».
List<WorkSession> workSessions(List<Project> all, DateTime today, {Map<String, String> overrides = const {}}) {
  final w = workWindow(today);
  return _openSessions(all, today, overrides, (date) => !date.isBefore(w.from) && !date.isAfter(w.to));
}

/// Les séances d'avant la fenêtre restées ouvertes : hors de la liste, rappelées d'une ligne (à clôturer).
List<WorkSession> pastWorkSessions(List<Project> all, DateTime today, {Map<String, String> overrides = const {}}) {
  final w = workWindow(today);
  return _openSessions(all, today, overrides, (date) => date.isBefore(w.from)).reversed.toList();
}

/// Les séances rangées par client, dans l'ordre de leur première séance.
List<(Project, List<WorkSession>)> sessionsByClient(List<WorkSession> sessions) {
  final order = <String>[];
  final by = <String, List<WorkSession>>{};
  final clients = <String, Project>{};
  for (final s in sessions) {
    if (!by.containsKey(s.client.id)) order.add(s.client.id);
    by.putIfAbsent(s.client.id, () => []).add(s);
    clients[s.client.id] = s.client;
  }
  return [for (final id in order) (clients[id]!, by[id]!)];
}

/// La première séance qui n'est pas prête : c'est elle qu'on prépare.
WorkSession? nextToPrepare(List<WorkSession> sessions) => sessions.where((s) => !s.prepared).firstOrNull;

bool _sessionTask(ProjectTask t) => t.interventionId != null || isPrepTask(t) || isMilestoneTask(t) || isClosureTask(t);

/// Au fil de l'eau : le travail sans séance datée. Pour chaque projet de travail vivant, sa prochaine action
/// ouverte hors des tâches de séance (tâche commencée, par date de travail puis dans l'ordre du plan).
List<({Project project, ProjectTask task, TaskAction action})> flowWork(List<Project> all, DateTime today,
    {Map<String, String> overrides = const {}}) {
  final sides = sidesOf(all, overrides: overrides);
  final out = <({Project project, ProjectTask task, TaskAction action})>[];
  for (final p in all) {
    if (!_live(p) || isFolderProject(p, all) || sides[p.id] != ProjectSide.work) continue;
    ({Project project, ProjectTask task, TaskAction action})? best;
    DateTime? bestDate;
    for (final t in p.tasks) {
      if (t.status != 'pending' || _sessionTask(t) || isUpcomingTask(t, today)) continue;
      for (final a in t.actions) {
        if (a.done) continue;
        final w = workDate(a, t);
        if (best == null || (w != null && (bestDate == null || w.isBefore(bestDate)))) {
          best = (project: p, task: t, action: a);
          bestDate = w;
        }
      }
    }
    if (best != null) out.add(best);
  }
  return out;
}

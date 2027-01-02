import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/actions_logic.dart' show isFocusedOn, isFolderProject, isUpcomingTask;
import 'package:productivitwo_v1/utils/interventions.dart';
import 'package:productivitwo_v1/utils/leisure.dart' show isLeisureId;
import 'package:productivitwo_v1/utils/active_sides.dart' show wellActivityIds;
import 'package:productivitwo_v1/utils/project_health.dart' show ganttOrder;
import 'package:productivitwo_v1/utils/project_moment.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedName, isRestName;
import 'package:productivitwo_v1/utils/work_split.dart' show ProjectSide, sidesOf, workWindow;

/// Un projet en cours à la fois (2027-01-01, maquette validée « Projets, en cours ») : un projet en grand, deux autres
/// au plus à côté, le reste attend dans « Prochains projets » sans compter comme du retard.
const kMaxInProgress = 3;

/// En retard d'autant de jours, un projet est proposé dans « Reprendre mes projets ».
const kResumeLateDays = 3;

/// `data/meta.projectFocus {current, later}`. [current] null = jamais choisi (un projet est proposé d'office) ;
/// [later] = ceux qu'on a remis à plus tard : on ne les redemande pas.
class ProjectFocus {
  final List<String>? current;
  final Set<String> later;
  const ProjectFocus({this.current, this.later = const {}});

  factory ProjectFocus.from(Object? raw) {
    if (raw is! Map) return const ProjectFocus();
    final c = raw['current'], l = raw['later'];
    return ProjectFocus(current: c is List ? [for (final x in c) '$x'] : null, later: l is List ? {for (final x in l) '$x'} : const {});
  }

  Map<String, dynamic> toJson() => {if (current != null) 'current': current, 'later': later.toList()};

  /// [id] passe en premier ; au-delà de [kMaxInProgress], le dernier retourne dans Prochains projets.
  ProjectFocus started(String id, List<String> shown) =>
      ProjectFocus(current: [id, ...shown.where((x) => x != id)].take(kMaxInProgress).toList(), later: later.difference({id}));

  /// [id] s'ajoute à la suite, ou attend s'il y en a déjà [kMaxInProgress].
  ProjectFocus resumed(String id, List<String> shown) {
    final next = shown.contains(id) ? shown : [...shown, id];
    return ProjectFocus(current: next.take(kMaxInProgress).toList(), later: later.difference({id}));
  }

  ProjectFocus postponed(String id, List<String> shown) => ProjectFocus(current: shown.where((x) => x != id).toList(), later: {...later, id});
}

/// Les projets en cours, dans l'ordre choisi. Sans choix : celui où l'on a le plus avancé cette semaine, sinon le
/// premier du classement.
List<ProjectMoment> inProgress(List<ProjectMoment> live, ProjectFocus focus, {Map<String, int> doneWeek = const {}}) {
  final picked = focus.current;
  if (picked != null) {
    final by = {for (final m in live) m.project.id: m};
    return [for (final id in picked) if (by[id] != null) by[id]!].take(kMaxInProgress).toList();
  }
  ProjectMoment? best;
  for (final m in live.where((m) => !focus.later.contains(m.project.id))) {
    if (best == null || (doneWeek[m.project.id] ?? 0) > (doneWeek[best.project.id] ?? 0)) best = m;
  }
  return [if (best != null) best];
}

typedef OpenAction = ({ProjectTask task, TaskAction action});

bool _open(ProjectTask t) => t.status != 'done' && t.status != 'skipped';

int actionMinutes(TaskAction a) => a.estimatedMin ?? kDefaultTaskEstimatedMin;

/// Par quoi commencer : celle dont le chrono tourne, puis visée aujourd'hui, puis déjà entamée, puis la plus courte,
/// parmi les premières du plan. « Une autre » passe à la suivante. [placed] : déjà au programme, elles laissent leur place.
List<OpenAction> starterActions(Project p, DateTime today, {Set<String> running = const {}, Set<String> placed = const {}}) {
  final all = <OpenAction>[
    for (final t in ganttOrder(p))
      if (_open(t))
        for (final a in t.actions)
          if (!a.done && (!placed.contains(a.id) || running.contains(a.id))) (task: t, action: a),
  ];
  final ready = all.where((x) => !isUpcomingTask(x.task, today) || running.contains(x.action.id)).toList();
  final list = ready.isEmpty ? all : ready;
  int rank(TaskAction a) => running.contains(a.id) ? 0 : (isFocusedOn(a, today) ? 1 : (a.checklist.any((c) => c.done) ? 2 : 3));
  final pool = [...list.where((x) => rank(x.action) < 3), ...list.where((x) => rank(x.action) == 3).take(8)];
  final at = {for (var i = 0; i < pool.length; i++) pool[i].action.id: i};
  pool.sort((a, b) {
    var c = rank(a.action).compareTo(rank(b.action));
    if (c == 0) c = actionMinutes(a.action).compareTo(actionMinutes(b.action));
    return c != 0 ? c : at[a.action.id]!.compareTo(at[b.action.id]!);
  });
  return pool;
}

int openActionCount(Project p) => p.tasks.where(_open).fold(0, (n, t) => n + t.actions.where((a) => !a.done).length);

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _plus(DateTime d, int days) => DateTime(d.year, d.month, d.day + days, d.hour, d.minute);
int _between(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// La plus ancienne date dépassée d'un projet (tâche ouverte, échéance d'une action, fin du projet), sinon null.
DateTime? oldestLate(Project p, DateTime today) {
  final d = _day(today);
  final dates = [
    for (final t in p.tasks.where((t) => _open(t) && t.interventionId == null)) ...[
      t.endDate,
      for (final a in t.actions) if (!a.done) a.dueDate,
    ],
    p.endDate,
  ].whereType<DateTime>().where((x) => _day(x).isBefore(d)).toList()
    ..sort();
  return dates.firstOrNull;
}

/// Les projets à reprendre : en retard depuis [kResumeLateDays] jours, et pas déjà remis à plus tard.
List<Project> projectsToResume(Iterable<Project> projects, List<Project> all, ProjectFocus focus, DateTime today) {
  final late = <(Project, DateTime)>[];
  for (final p in projects) {
    if (p.status != 'active' || p.paused || isFolderProject(p, all) || focus.later.contains(p.id)) continue;
    final d = oldestLate(p, today);
    if (d != null && _between(d, today) >= kResumeLateDays) late.add((p, d));
  }
  return [for (final x in late) x.$1];
}

/// Fait repartir les dates d'aujourd'hui : la tâche la plus en retard garde sa durée (une semaine au plus), les
/// suivantes gardent leurs écarts. Une fin de projet encore à venir ne bouge que si le plan la dépasse. Les jours visés
/// déjà passés s'effacent. Rend de quoi tout remettre comme avant.
void Function() restartDates(Project p, DateTime today) {
  final d = _day(today);
  final tasks = p.tasks.where((t) => _open(t) && t.interventionId == null).toList();
  final end = p.endDate;
  final dates = [for (final t in tasks) (t, t.startDate, t.endDate)];
  final actions = [for (final t in tasks) for (final a in t.actions) if (!a.done) (a, a.dueDate, a.focusDate)];

  ProjectTask? oldest;
  for (final t in tasks) {
    if (t.endDate == null || !_day(t.endDate!).isBefore(d)) continue;
    if (oldest == null || t.endDate!.isBefore(oldest.endDate!)) oldest = t;
  }
  if (oldest != null) {
    final shift = _between(oldest.endDate!, d) + _between(oldest.startDate, oldest.endDate!).clamp(0, 6);
    for (final t in tasks) {
      t.startDate = _plus(t.startDate, shift);
      if (t.endDate != null) t.endDate = _plus(t.endDate!, shift);
    }
  }
  for (final (a, due, focus) in actions) {
    if (due != null && _day(due).isBefore(d)) a.dueDate = null;
    if (focus != null && _day(focus).isBefore(d)) a.focusDate = null;
  }
  if (end != null) {
    var last = _day(end).isBefore(d) ? _plus(d, 7) : end;
    for (final t in tasks) {
      if (t.endDate != null && t.endDate!.isAfter(last)) last = t.endDate!;
    }
    p.endDate = last;
  }
  return () {
    p.endDate = end;
    for (final (t, s, e) in dates) {
      t.startDate = s;
      t.endDate = e;
    }
    for (final (a, due, focus) in actions) {
      a.dueDate = due;
      a.focusDate = focus;
    }
  };
}

/// Les séances d'avant cette semaine qui comptent encore comme du retard : la séance, sa préparation ou sa clôture est
/// restée ouverte.
List<Intervention> sessionsToClose(Iterable<Project> projects, DateTime today) {
  final from = workWindow(today).from;
  return [
    for (final p in projects)
      if (p.status == 'active' && !p.paused)
        for (final i in interventionsOf(p))
          if (!i.isCancelled &&
              _day(i.date).isBefore(from) &&
              (!i.isDone || (i.prep != null && _open(i.prep!)) || (i.closure != null && _open(i.closure!))))
            i,
  ]..sort((a, b) => a.date.compareTo(b.date));
}

/// Clôt une séance passée et ses tâches ; ses actions ne sont pas cochées (elles ne sont pas faites cette semaine).
void Function() closeSession(Intervention i) {
  final tasks = [i.milestone, i.prep, i.closure].whereType<ProjectTask>().toList();
  final before = [for (final t in tasks) (t, t.status)];
  final native = i.native?.status;
  for (final t in tasks) {
    if (_open(t)) t.status = 'done';
  }
  i.native?.status = 'done';
  return () {
    for (final (t, s) in before) {
      t.status = s;
    }
    if (native != null) i.native!.status = native;
  };
}

const _kMonths = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
String dayMonth(DateTime d) => '${d.day == 1 ? '1er' : d.day} ${_kMonths[d.month - 1]}';

/// « novembre et décembre » : les mois de ces séances.
String monthsOf(List<Intervention> sessions) {
  final m = {for (final s in sessions) _kMonths[s.date.month - 1]}.toList();
  return m.length < 2 ? m.join() : '${m.take(m.length - 1).join(', ')} et ${m.last}';
}

/// Le temps chronométré depuis [from], par activité, la plus longue d'abord : ce qui est fait sans être coché. Ni
/// bien-être, ni repas, ni nuit, ni détente.
List<({Activity activity, int min})> projectTime(Iterable<Activity> activities, List<Session> sessions, DateTime from, DateTime now) {
  final by = {
    for (final a in activities)
      if (!a.deleted && !isLeisureId(a.id) && !wellActivityIds.contains(a.id) && !isBasicNeedName(a.name) && !isRestName(a.name)) a.id: a,
  };
  final sec = <String, int>{};
  for (final s in sessions) {
    if (s.deleted || by[s.activityId] == null) continue;
    final a = s.startAt.isBefore(from) ? from : s.startAt;
    final b = s.endAt == null || s.endAt!.isAfter(now) ? now : s.endAt!;
    if (b.isAfter(a)) sec[s.activityId] = (sec[s.activityId] ?? 0) + b.difference(a).inSeconds;
  }
  return [
    for (final e in sec.entries)
      if (e.value >= 60) (activity: by[e.key]!, min: e.value ~/ 60),
  ]..sort((a, b) => b.min.compareTo(a.min));
}

/// Les projets personnels vivants rangés en deux : en cours, et ceux qui attendent. Le travail (séances) n'en fait pas
/// partie, il suit son calendrier. [ranked] = `rankProjectMoments` sur tous les projets.
({List<ProjectMoment> current, List<ProjectMoment> waiting}) splitOwn(List<ProjectMoment> ranked, ProjectFocus focus, Map<String, String> sides,
    {required List<Project> all, Map<String, int> doneWeek = const {}}) {
  final map = sidesOf(all, overrides: sides);
  final own = ranked.where((m) => map[m.project.id] != ProjectSide.work).toList();
  final current = inProgress([for (final m in own) if (!m.upcoming || (focus.current?.contains(m.project.id) ?? false)) m], focus, doneWeek: doneWeek);
  final ids = {for (final m in current) m.project.id};
  return (current: current, waiting: [for (final m in own) if (!m.upcoming && !ids.contains(m.project.id)) m]);
}

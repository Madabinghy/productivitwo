import 'dart:math' as math;

import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedName;
import 'package:productivitwo_v1/utils/today_logic.dart' show blockStartMin;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;

/// Quoi faire maintenant, en haut d'Aujourd'hui (essai demandé par Emeric, 2027-01-01) : UNE chose, sa durée et sa raison,
/// à la place du temps jusqu'au rang suivant, qui faisait doublon avec la barre des heures actives.
enum NowKind {
  /// Le programme : un bloc en cours, ou qui commence dans un instant.
  block,

  /// Du bien-être : la détente l'a rattrapé.
  well,

  /// L'activité la plus loin de son minimum sur 7 jours.
  behind,

  /// Tout est couvert.
  free,
}

/// Une action et d'où elle vient : sa tâche de projet, ou l'activité qui la porte.
typedef NowAction = ({TaskAction action, Project? project, ProjectTask? task, Activity? owner});

NowAction? findAction(String? id, Iterable<Project> projects, Iterable<Activity> activities) {
  if (id == null || id.isEmpty) return null;
  for (final p in projects) {
    for (final t in p.tasks) {
      for (final a in t.actions) {
        if (a.id == id) return (action: a, project: p, task: t, owner: null);
      }
    }
  }
  for (final o in activities.where((a) => !a.deleted)) {
    for (final a in o.ownActions) {
      if (a.id == id) return (action: a, project: null, task: null, owner: o);
    }
  }
  return null;
}

List<NowAction> _aims(ScheduleBlock b, Iterable<Project> projects, Iterable<Activity> activities) =>
    b.timeBlock != null ? const [] : [for (final id in b.targetActionIds) findAction(id, projects, activities)].nonNulls.toList();

/// L'action visée par un bloc et pas encore faite.
NowAction? openAim(ScheduleBlock b, Iterable<Project> projects, Iterable<Activity> activities) =>
    _aims(b, projects, activities).where((x) => !x.action.done).firstOrNull;

/// Un bloc posé pour des actions toutes déjà faites : il laisse la place à la suite.
bool aimsDone(ScheduleBlock b, Iterable<Project> projects, Iterable<Activity> activities) {
  final l = _aims(b, projects, activities);
  return l.isNotEmpty && l.length >= b.targets.length && l.every((x) => x.action.done);
}

/// [blockOfNow], sans ceux dont l'action est déjà faite.
ScheduleBlock? blockToDo(Iterable<ScheduleBlock> blocks, int nowMin, Iterable<Project> projects, Iterable<Activity> activities) =>
    blockOfNow(blocks.where((b) => !aimsDone(b, projects, activities)), nowMin);

class NowChoice {
  final NowKind kind;
  final String title;

  /// Durée proposée ; 0 = rien à chiffrer.
  final int minutes;
  final String why;
  final Activity? activity;
  final ScheduleBlock? block;

  /// L'action placée dans ce bloc.
  final NowAction? action;
  const NowChoice(this.kind, this.title, this.minutes, this.why, {this.activity, this.block, this.action});
}

/// Une activité candidate : ce qui lui manque sur 7 jours, et les jours depuis son dernier chrono (null = jamais).
typedef NowCandidate = ({Activity activity, int missingMin, int? idleDays});

/// Un bloc qui commence dans dix minutes passe déjà devant.
const kNowSoonMin = 10;

/// Sous cinq minutes, un bloc est fini : on passe à la suite.
const kNowBlockLeftMin = 5;
const kNowMinMin = 10, kNowMaxMin = 60;

bool _counts(ScheduleBlock b) => b.status == 'pending' && b.category != 'break' && b.durationMin > 0;

/// Le bloc du moment : celui en cours (le dernier commencé), sinon celui qui commence dans [kNowSoonMin] min.
ScheduleBlock? blockOfNow(Iterable<ScheduleBlock> blocks, int nowMin) {
  ScheduleBlock? current, soon;
  for (final b in blocks.where(_counts)) {
    final s = blockStartMin(b);
    if (s <= nowMin) {
      if (s + b.durationMin - nowMin >= kNowBlockLeftMin && (current == null || s > blockStartMin(current))) current = b;
    } else if (s - nowMin <= kNowSoonMin && (soon == null || s < blockStartMin(soon))) {
      soon = b;
    }
  }
  return current ?? soon;
}

/// Minutes libres avant le prochain bloc ; null = plus rien après.
int? freeBefore(Iterable<ScheduleBlock> blocks, int nowMin) {
  int? left;
  for (final b in blocks.where(_counts)) {
    final d = blockStartMin(b) - nowMin;
    if (d > 0 && (left == null || d < left)) left = d;
  }
  return left;
}

/// Ce qui manque, en une séance raisonnable : 10 à 60 min, aux 5 min, sans déborder sur le bloc suivant.
int nowSpan(int missingMin, int? freeMin) {
  final m = missingMin.clamp(kNowMinMin, kNowMaxMin);
  final round = (m + 4) ~/ 5 * 5;
  return freeMin == null ? round : math.max(kNowBlockLeftMin, math.min(round, freeMin));
}

String _clock(int min) => '${min ~/ 60 % 24}:${(min % 60).toString().padLeft(2, '0')}';

/// « pas touchée depuis 3 jours », sinon « il manque 1 h 20 sur 7 jours ».
String behindWhy(NowCandidate c) => (c.idleDays ?? 0) >= 2 ? 'pas touchée depuis ${c.idleDays} jours' : 'il manque ${spanExact(c.missingMin)} sur 7 jours';

/// L'ordre : le programme, le bien-être s'il est rattrapé par la détente ([wellGapMin] > 0), ce qui est le plus loin de
/// son minimum, puis la détente. [well] et [behind] sont déjà classés, le premier d'abord.
NowChoice chooseNow({
  required List<ScheduleBlock> blocks,
  required int nowMin,
  required int wellGapMin,
  required List<NowCandidate> well,
  required List<NowCandidate> behind,
  required int reserveMin,
  List<Activity> activities = const [],
  List<Project> projects = const [],
}) {
  final b = blockToDo(blocks, nowMin, projects, activities);
  if (b != null) {
    final s = blockStartMin(b), end = s + b.durationMin;
    final a = activities.where((x) => x.id == b.activityId && !x.deleted).firstOrNull;
    final x = openAim(b, projects, activities);
    final from = x?.project?.title ?? x?.owner?.name;
    final name = x != null ? x.action.title : b.title.trim().isEmpty ? a?.name ?? 'Bloc' : b.title.trim();
    return s <= nowMin
        ? NowChoice(NowKind.block, name, end - nowMin, from == null ? 'à ton programme jusqu’à ${_clock(end)}' : 'jusqu’à ${_clock(end)} · $from', activity: a, block: b, action: x)
        : NowChoice(NowKind.block, name, b.durationMin, from == null ? 'à ton programme à ${_clock(s)}' : 'à ${_clock(s)} · $from', activity: a, block: b, action: x);
  }
  final free = freeBefore(blocks, nowMin);
  if (wellGapMin > 0 && well.isNotEmpty) {
    final c = well.first;
    return NowChoice(NowKind.well, c.activity.name, nowSpan(math.max(c.missingMin, wellGapMin), free), 'le bien-être avant la détente', activity: c.activity);
  }
  if (behind.isNotEmpty) {
    final c = behind.first;
    return NowChoice(NowKind.behind, c.activity.name, nowSpan(c.missingMin, free), behindWhy(c), activity: c.activity);
  }
  return reserveMin > 0
      ? NowChoice(NowKind.free, 'de détente', reserveMin, 'tout est couvert, profite')
      : const NowChoice(NowKind.free, 'Tout est couvert', 0, 'continue ce qui te plaît');
}

/// ▶ lance un chrono avec sa durée ; faux = le bloc a son propre lancement (projet, tâche, bloc de temps, déroulé).
bool startsTimed(NowChoice c) {
  final a = c.activity, b = c.block;
  // Une nuit ou un repas n'a pas de minuteur : pas d'alarme à la fin du bloc Sommeil.
  if (a == null || a.isHabit || isBasicNeedName(a.name)) return false;
  return b == null ||
      (b.timeBlock == null && b.projectId == null && b.taskId == null && b.actionId == null && b.sessionTemplateId == null && b.extraTargets.isEmpty);
}

/// Un bloc sans rien derrière (rendez-vous libre) : rien à lancer.
bool nothingToStart(NowChoice c) {
  final b = c.block;
  if (b == null) return c.activity == null;
  return c.activity == null && b.activityId == null && b.projectId == null && b.timeBlock == null && b.sessionTemplateId == null;
}

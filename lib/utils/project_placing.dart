import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/block_push.dart' show snapUp;
import 'package:productivitwo_v1/utils/interventions.dart' show isMilestoneTask;
import 'package:productivitwo_v1/utils/planning.dart' show PlanGap, freeGaps;
import 'package:productivitwo_v1/utils/projects_in_progress.dart' show dayMonth;
import 'package:productivitwo_v1/utils/today_logic.dart' show blockEndMin, blockStartMin;
import 'package:productivitwo_v1/utils/week_capacity.dart' show DayWindow;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;

/// Placer un projet dans une journée (2027-01-02) : Projets dit quoi faire, cette ligne dit quand.

const kPlacingDurations = [30, 45, 60, 90];
const _midnight = 24 * 60;
const _kDays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Le prochain bloc à faire d'un projet.
class PlacedBlock {
  final DateTime day;
  final ScheduleBlock block;
  const PlacedBlock(this.day, this.block);
}

bool _aims(ScheduleBlock b, String projectId) => b.targets.any((t) => t.projectId == projectId);

/// Le prochain bloc du projet qui n'est pas fini. [byDay] : jour → blocs ; [nowMin] = la minute de [today].
PlacedBlock? nextPlaced(String projectId, Map<DateTime, List<ScheduleBlock>> byDay, DateTime today, int nowMin) {
  PlacedBlock? best;
  for (final e in byDay.entries) {
    if (e.key.isBefore(today)) continue;
    for (final b in e.value) {
      if (b.status != 'pending' || b.isPrep || !_aims(b, projectId)) continue;
      if (e.key == today && blockEndMin(b) <= nowMin) continue;
      if (best == null || e.key.isBefore(best.day) || (e.key == best.day && blockStartMin(b) < blockStartMin(best.block))) {
        best = PlacedBlock(e.key, b);
      }
    }
  }
  return best;
}

bool doneOn(String projectId, List<ScheduleBlock> blocks) => blocks.any((b) => b.status == 'done' && _aims(b, projectId));

bool isRunningNow(PlacedBlock p, DateTime today, int nowMin) => p.day == today && blockStartMin(p.block) <= nowMin;

/// Un rendez-vous d'agenda, une séance ou un bloc commencé ne se déplacent pas d'ici.
bool canReplace(PlacedBlock p, Project project, DateTime today, int nowMin) =>
    p.block.gcalEventId == null &&
    p.block.dayOffset == 0 &&
    p.block.kind == 'normal' &&
    !isRunningNow(p, today, nowMin) &&
    !project.tasks.any((t) => p.block.targetTaskIds.contains(t.id) && isMilestoneTask(t));

/// « aujourd'hui », « demain », « lundi », puis « le 12 janvier ».
String dayWord(DateTime day, DateTime today) {
  if (day == today) return 'aujourd\'hui';
  if (day == _addDays(today, 1)) return 'demain';
  return day.isBefore(_addDays(today, 7)) ? _kDays[day.weekday - 1] : 'le ${dayMonth(day)}';
}

String _cap(String s) => '${s[0].toUpperCase()}${s.substring(1)}';
String clockOf(int min) => '${(min ~/ 60 % 24).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}';

/// « À 10:30 · 45 min », « Demain à 10:30 · 45 min », « En ce moment · jusqu'à 11:15 ».
String placedLabel(PlacedBlock p, DateTime today, int nowMin) {
  final b = p.block;
  if (isRunningNow(p, today, nowMin)) return 'En ce moment · jusqu\'à ${clockOf(blockEndMin(b))}';
  final at = 'à ${clockOf(blockStartMin(b))} · ${spanExact(b.durationMin)}';
  return p.day == today ? _cap(at) : '${_cap(dayWord(p.day, today))} $at';
}

/// Avant 9 h, on ne propose pas de soi-même (à lui de choisir plus tôt s'il veut).
const kPlacingFromMin = 9 * 60;
const _kEarliest = 5 * 60;

/// Le début de la journée montrée : celui de la journée active, 5 h au plus tard.
int placingDayStart(DayWindow w) => w.startMin < _kEarliest ? w.startMin : _kEarliest;

/// Les trous d'un jour, jusqu'à minuit. [fromMin] : aujourd'hui, rien avant maintenant.
/// [moving] = le bloc qu'on change : sa place compte comme libre.
List<PlanGap> placingGaps(List<ScheduleBlock> blocks, DayWindow w, {int fromMin = 0, String? moving}) {
  final day = placingDayStart(w);
  final from = snapUp(fromMin > day ? fromMin : day);
  if (from >= _midnight) return const [];
  return [
    for (final g in freeGaps([for (final b in blocks) if (b.id != moving) b], DayWindow(from, _midnight)))
      if (g.endMin - snapUp(g.startMin) >= 15) PlanGap(snapUp(g.startMin), g.endMin),
  ];
}

/// L'heure libre la plus proche de [wanted] où [dur] tient. Null = plus de place.
int? nearestStart(List<PlanGap> gaps, int dur, int wanted) {
  int? best;
  for (final g in gaps) {
    if (g.minutes < dur) continue;
    final s = wanted.clamp(g.startMin, g.endMin - dur);
    if (best == null || (s - wanted).abs() < (best - wanted).abs()) best = s;
  }
  return best;
}

/// L'heure proposée : dans la journée active, à partir de 9 h ; sinon plus tôt le matin, sinon le soir.
int? firstStart(List<PlanGap> gaps, int dur, DayWindow w) {
  List<PlanGap> within(int from, int to) => [
        for (final g in gaps)
          if (g.endMin > from && g.startMin < to) PlanGap(g.startMin < from ? from : g.startMin, g.endMin > to ? to : g.endMin),
      ];
  return nearestStart(within(kPlacingFromMin, w.endMin), dur, kPlacingFromMin) ??
      nearestStart(within(w.startMin, w.endMin), dur, kPlacingFromMin) ??
      nearestStart(gaps, dur, w.endMin);
}

/// Le bloc posé : il vise le projet entier, et porte son activité de temps pour que le chrono parte sans question.
ScheduleBlock projectBlock(Project p, int start, int dur, Iterable<Activity> activities) => ScheduleBlock(
      startTime: clockOf(start),
      durationMin: dur,
      title: p.title,
      category: 'project',
      projectId: p.id,
      activityId: activities.any((a) => a.id == p.linkedActivityId && !a.isHabit && !a.deleted) ? p.linkedActivityId : null,
    );

/// La copie d'un bloc pour un autre jour : tout ce qu'il porte, sous un nouvel id.
ScheduleBlock movedCopy(ScheduleBlock b, int start, int dur) {
  final id = ScheduleBlock(startTime: '', durationMin: 0, title: '').id;
  return ScheduleBlock.from({...b.toJson(), 'id': id, 'startTime': clockOf(start), 'durationMin': dur, 'carriedFromDate': null});
}

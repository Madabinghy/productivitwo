import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/badge_center.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/parole.dart' show kParoleMin, paroleIndex, paroleOfDay;
import 'package:productivitwo_v1/utils/routine_moments.dart';
import 'package:productivitwo_v1/utils/sniper.dart';
import 'package:productivitwo_v1/utils/sniper_block.dart';
import 'package:productivitwo_v1/utils/sniper_container.dart';
import 'package:productivitwo_v1/utils/stakes.dart';
import 'package:productivitwo_v1/utils/time_spent.dart' show estimateFactor, spentByAction;
import 'package:productivitwo_v1/utils/today_logic.dart' show blockEndMin, blockStartMin;

/// Ce que le Sniper viserait là, maintenant : partagé par le viseur de l'écran
/// Sniper et par la miniature de la tuile du mode d'Aujourd'hui, pour qu'ils
/// disent la même chose.
typedef SniperBudget = ({int minutes, int untilMin, ScheduleBlock? until});

/// Les enjeux du jour vus par le Sniper (sans coupe) et les coches qui restent
/// aux routines. Sans deck de badges : rien.
({List<Stake> stakes, Map<String, int> routineLeft}) sniperStakesNow(AppLogic logic, BadgeCenter? bc) {
  if (bc == null) return (stakes: const [], routineLeft: const {});
  try {
    final st = logic.state;
    final facts = bc.todayFacts();
    final left = {for (final r in facts.routines) r.activity.id: r.target - r.done};
    final pd = paroleOfDay(logic.paroles, paroleIndex(logic.currentProjects, st.activeActivities), logic.livedTodayYmd, logic.dayStartMin);
    final board = buildStakeBoard(
      deck: bc.deck,
      facts: facts,
      hunts: logic.badgeHunts,
      projects: logic.currentProjects,
      activities: st.activeActivities,
      dayStartMin: logic.dayStartMin,
      parole: pd == null || pd.ids.length < kParoleMin ? null : pd,
      top: 1 << 20,
      familyCap: 1 << 20,
    );
    return (stakes: [...board.top, ...board.rest], routineLeft: left);
  } catch (_) {
    return (stakes: const [], routineLeft: const {});
  }
}

/// Réel / estimé des actions (1 quand rien n'est mesuré).
double sniperFactorNow(AppLogic logic) => estimateFactor(logic.currentProjects, spentByAction(logic.state.sessions)) ?? 1;

/// Le bloc « Miracle morning » à faire en cours (2026-12-09), sinon null : il réserve le moment Miracle Morning.
ScheduleBlock? miracleBlockNow(AppLogic logic) {
  try {
    final now = logic.livedNowMinNow;
    for (final b in logic.todayBlocks) {
      if (b.timeBlock != 'morning' || b.status != 'pending') continue;
      if (now >= blockStartMin(b) && now < blockEndMin(b)) return b;
    }
  } catch (_) {}
  return null;
}

/// Les moments de la journée vus par le Sniper : ceux du réglage, et pendant un bloc « Miracle morning », le Miracle
/// Morning à la fenêtre du bloc.
List<Moment> sniperMomentsNow(AppLogic logic) {
  final b = miracleBlockNow(logic);
  return b == null ? logic.moments : timedMomentsWithMiracleBlock(logic.moments, blockStartMin(b), blockEndMin(b));
}

/// Vrai pendant le Miracle Morning : sa fenêtre réglée, ou un bloc « Miracle morning » en cours.
bool inMiracleNow(AppLogic logic) {
  final now = logic.livedNowMinNow;
  final m = currentMoment(now, sniperMomentsNow(logic));
  return m.key == kMomentMiracle && now >= m.startMin && now < m.endMin;
}

/// Le moment vu par le Sniper, là, maintenant : les routines du moment, ce qui reste des moments d'avant, ce qui
/// attend plus tard. À moins d'un quart d'heure de la fin d'un moment, c'est déjà le suivant. Pendant le Miracle
/// Morning sans routine rangée dedans, le rituel prend les routines du matin.
SniperScope? sniperScopeNow(AppLogic logic) {
  try {
    final ms = sniperMomentsNow(logic);
    final shift = sniperMomentShift(logic.livedNowMinNow, ms);
    final ymd = logic.livedYmdNow;
    final ritualOf = hasMiracleRoutine(logic.state.activeActivities) ? null : kMomentMorning;
    return sniperScopeOf(ritualOf: ritualOf, buildRoutineDay(
      activities: logic.state.activeActivities,
      hits: logic.state.habitHits,
      now: DateTime.now().add(Duration(minutes: shift)),
      pushed: logic.routinePushed(ymd),
      deferred: logic.state.nowSkippedByYmd[ymd] ?? const [],
      dismissed: logic.nowDoneSet(ymd),
      dayStartMin: logic.dayStartMin,
      moments: ms,
    ));
  } catch (_) {
    return null;
  }
}

/// Le temps libre jusqu'au prochain bloc à faire, sinon la fin de la journée
/// active [endMin] (au moins une heure et demie quand elle est presque finie).
/// Avec un [scope], la lunette s'arrête aussi à la fin du moment : ce qui ne
/// tient pas passe au moment suivant.
///
/// [fromMin] = l'heure d'où partent les tirs (la fin du bloc en cours pour « Après le bloc »).
SniperBudget sniperBudgetNow(AppLogic logic, {int endMin = 22 * 60, SniperScope? scope, int? fromMin}) {
  final now = logic.livedNowMinNow;
  final nowMin = fromMin != null && fromMin > now ? fromMin : now;
  var end = nowMin >= endMin - 15 ? nowMin + 90 : endMin;
  final momentEnd = scope?.moment.endMin;
  if (momentEnd != null && momentEnd > nowMin && momentEnd < end) end = momentEnd;
  if (end <= nowMin) end = nowMin + 90;
  return sniperBudget(blocks: logic.todayBlocks, nowMin: nowMin, endMin: end);
}

/// Ce que chaque activité visée en temps peut contenir (l'activité comme contenant) : sa file d'actions,
/// par priorité.
Map<String, List<SniperStep>> sniperFillNow(AppLogic logic, List<Stake> stakes, double factor) {
  final out = <String, List<SniperStep>>{};
  final now = DateTime.now();
  for (final s in stakes) {
    final a = s.gesture.activity;
    if (s.gesture.kind != StakeGestureKind.activity || a == null || out.containsKey(a.id)) continue;
    try {
      out[a.id] = containerFill(a, logic.currentProjects, now, factor: factor);
    } catch (_) {}
  }
  return out;
}

/// Le bloc en cours que le Sniper peut viser (bloc de tâche ou d'activité commencé), sinon null.
ScheduleBlock? sniperBlockNow(AppLogic logic) {
  try {
    return sniperBlockOf(blocks: logic.todayBlocks, nowMin: logic.livedNowMinNow, activities: logic.state.activities, projects: logic.currentProjects);
  } catch (_) {
    return null;
  }
}

/// Le plan DANS le bloc en cours : ce qui reste du bloc, son contenu dans son ordre.
({SniperPlan plan, SniperBudget budget}) sniperBlockPlanNow(AppLogic logic, ScheduleBlock block) {
  final nowMin = logic.livedNowMinNow;
  final end = blockEndMin(block);
  final left = end - nowMin;
  final budget = (minutes: left < 0 ? 0 : left, untilMin: end, until: null);
  final stakes = blockSniperStakes(block: block, projects: logic.currentProjects, activities: logic.state.activities, today: DateTime.now(), factor: sniperFactorNow(logic));
  final fill = block.projectId == null ? logic.state.activities.where((a) => a.id == block.activityId && !a.deleted).firstOrNull : null;
  final plan = planBlockSniper(stakes: stakes, budgetMin: budget.minutes, untilMin: end, fill: fill, block: block);
  return (plan: plan, budget: budget);
}

/// Le plan que le viseur proposerait à l'ouverture : dans le bloc en cours s'il y en a un, sinon
/// le temps libre jusqu'au prochain bloc.
({SniperPlan plan, SniperBudget budget, SniperScope? scope}) sniperPlanNow(AppLogic logic, BadgeCenter? bc, {int endMin = 22 * 60}) {
  if (sniperBlockNow(logic) case final block?) {
    final b = sniperBlockPlanNow(logic, block);
    if (b.plan.aimed.isNotEmpty) return (plan: b.plan, budget: b.budget, scope: null);
  }
  final s = sniperStakesNow(logic, bc);
  final scope = sniperScopeNow(logic);
  final budget = sniperBudgetNow(logic, endMin: endMin, scope: scope);
  final factor = sniperFactorNow(logic);
  final plan = planSniper(
      stakes: s.stakes, budgetMin: budget.minutes, untilMin: budget.untilMin, routineLeft: s.routineLeft, factor: factor, scope: scope, fill: sniperFillNow(logic, s.stakes, factor));
  return (plan: plan, budget: budget, scope: scope);
}

// applogic.dart — version sans dailyTarget, cibles dérivées partout ✨

// ignore_for_file: deprecated_member_use

import 'package:productivitwo_v1/utils/projects_in_progress.dart' show ProjectFocus;
import 'package:productivitwo_v1/utils/freedom.dart';
import 'package:productivitwo_v1/utils/linked_routines.dart';
import 'dart:async';
import 'package:productivitwo_v1/utils/not_today.dart';
import 'dart:math' as math;
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:productivitwo_v1/utils/workouts.dart';
import 'package:productivitwo_v1/utils/routine_context.dart' show TimeContextDef, timeContextsWith;
import 'package:productivitwo_v1/utils/routine_moments.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/utils/routine_cover.dart';
import 'package:productivitwo_v1/utils/embers.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart' show routineReachedDays, routineSeries;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/day_settle.dart';
import 'package:productivitwo_v1/utils/mode.dart';
import 'package:productivitwo_v1/utils/rest_periods.dart';
import 'package:productivitwo_v1/utils/hard_days.dart';
import 'package:productivitwo_v1/utils/minimum.dart';
import 'package:productivitwo_v1/utils/finances.dart';
import 'package:productivitwo_v1/utils/groceries.dart';
import 'package:productivitwo_v1/utils/pantry.dart';
import 'package:productivitwo_v1/utils/meal_families.dart' show withFamilies;
import 'package:productivitwo_v1/utils/receipts.dart';
import 'package:productivitwo_v1/utils/seasons.dart';
import 'package:productivitwo_v1/utils/acquired.dart';
import 'package:productivitwo_v1/utils/elan_logic.dart' show elanBucket, kElanCorrectionMin, kFlemmeChronoMin;
import 'package:productivitwo_v1/utils/day_win.dart';
import 'package:productivitwo_v1/utils/default_estimate.dart';
import 'package:productivitwo_v1/utils/streak_logic.dart';
import 'package:productivitwo_v1/utils/progression.dart';
import 'package:productivitwo_v1/utils/auto_target.dart';
import 'package:productivitwo_v1/utils/time_scope.dart';
import 'package:productivitwo_v1/utils/today_logic.dart';
import 'package:productivitwo_v1/widgets/appbar_routines_summery.dart';
import 'package:productivitwo_v1/widgets/habit_settings_sheet.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/recharge.dart';
import 'package:productivitwo_v1/utils/badge_hunt.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/gamification_flags.dart';
import 'package:productivitwo_v1/gold_engine.dart';
import 'package:productivitwo_v1/utils/parole.dart';
import 'package:productivitwo_v1/utils/week_review.dart';
import 'package:productivitwo_v1/utils/miracle_morning.dart';
import 'package:productivitwo_v1/utils/leisure.dart';
import 'package:productivitwo_v1/utils/active_sides.dart';
import 'package:productivitwo_v1/utils/life_natures.dart' show leisureIdsOf;
import 'package:productivitwo_v1/utils/rank_plan.dart' show RankGoal;
import 'package:productivitwo_v1/life_nature_store.dart';
import 'package:productivitwo_v1/utils/modules.dart';
import 'package:productivitwo_v1/utils/module_journey.dart';
import 'package:productivitwo_v1/utils/meal_plan.dart' show MealWeek, PlannedMeal;
import 'package:productivitwo_v1/utils/sport_stats.dart' show SportOverrides, kSportSessionMin, resolveSportPick;
import 'package:productivitwo_v1/ui_sounds.dart';

// ---------- Constantes ----------
const int kMinDailyGoalMin = 1; // plancher dur pour activités "time"
const int kIdleZeroDays = 30; // sans chrono depuis n jours → plus de minimum
const int kOccasionalMin = 3; // moyenne < n min/j sur 30 j = occasionnelle → plus de minimum

// ---------- Périodes / compteurs ----------
class PeriodCount {
  final int done, target;
  double get ratio => target > 0 ? done / target : 0.0;
  const PeriodCount(this.done, this.target);
}

// ---------- Auto-tune (trace) ----------
class TuneChange {
  String activityId;
  String note;
  TuneChange(this.activityId, this.note);
}

sealed class RowItem {
  String get id;
  const RowItem();
}

class RowHeader extends RowItem {
  @override
  final String id;
  final String title;
  const RowHeader(this.id, this.title);
}

enum HabitAssocEventType { pinned, changeSuggested }

class HabitAssocEvent {
  final HabitAssocEventType type;
  final String habitId;
  final String? fromActivityId;
  final String? toActivityId;

  const HabitAssocEvent._(
    this.type, {
    required this.habitId,
    this.fromActivityId,
    this.toActivityId,
  });

  factory HabitAssocEvent.pinned(String habitId, String toActId) =>
      HabitAssocEvent._(HabitAssocEventType.pinned,
          habitId: habitId, toActivityId: toActId);

  factory HabitAssocEvent.changeSuggested(
          String habitId, String fromActId, String toActId) =>
      HabitAssocEvent._(HabitAssocEventType.changeSuggested,
          habitId: habitId, fromActivityId: fromActId, toActivityId: toActId);
}

class HabitTrendPoint {
  final DateTime day; // jour de l’axe (30 points)
  final double avg7; // moyenne brute / jour (sur 7 jours)
  final double ratio; // avg7 / rythmeAttendu (0..1+)
  const HabitTrendPoint(this.day, this.avg7, this.ratio);
}

// =====================================================
// ===============  LOGIQUE PRINCIPALE  ================
// =====================================================

/// Contexte de scoring d'une fenêtre : référence p90 du temps, minutes
/// totales/jour, et si la dimension temps est active pour l'utilisateur.
/// (La dimension « projets » a été retirée du score : le nombre d'actions
/// Gantt cochées est subjectif et pénalisait les journées deep work.)
typedef ScoreCtx = ({
  double timeRef,
  Map<String, int> totalMinByDay,
  bool timeActive,
});

/// Sous-score d'une dimension de productivité du jour (pour la triade visuelle).
/// [isFocus] = dimension active la plus basse (le levier à travailler).
typedef DimScore = ({
  String key,
  String label,
  double score,
  String detail,
  bool isFocus,
});

class AppLogic implements HuntStore {
  AppState state;

  final void Function() _rootOnChange;
  AppLogic(this.state, this._rootOnChange);

  /// Écouteurs légers en plus du callback racine (AppLogic n'est PAS un
  /// ChangeNotifier) : les vues qui doivent se redessiner sur TOUT onChange
  /// (ex : onglet Actions après édition de contextes depuis une fiche)
  /// s'abonnent ici. onChange reste l'unique canal de notification.
  final List<void Function()> _listeners = [];
  void addListener(void Function() l) => _listeners.add(l);
  void removeListener(void Function() l) => _listeners.remove(l);

  /// Les mêmes écouteurs vus comme un [Listenable] (ListenableBuilder, feuilles qui se redessinent sur onChange).
  late final Listenable listenable = _AppLogicListenable(this);

  /// Mode du jour observé par la racine (thème / ambiance) : mis à jour à
  /// chaque onChange, sans que l'arbre entier dépende d'AppLogic.
  static final ValueNotifier<DayMode> modeNotifier = ValueNotifier(DayMode.normal);

  void onChange() {
    final m = mode;
    if (modeNotifier.value != m) modeNotifier.value = m;
    _rootOnChange();
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  /// Domaine ACTIF le plus négligé = celui qui cumule le plus d'araignées/scorpions
  /// (jours/temps en retard). Sert à diriger le boss du donjon. null = aucun domaine.
  String? mostNeglectedDomainId() {
    final domains = state.activeDomains;
    if (domains.isEmpty) return null;
    final byDomain = <String, int>{};
    for (final a in state.activeActivities) {
      final toks = a.isHabit ? routineWaveTokens(a.id) : activityTimeTokens(a.id);
      final spiders = toks.where((t) => t.type == 'spider').length;
      byDomain[a.domainId] = (byDomain[a.domainId] ?? 0) + spiders;
    }
    String? best;
    var bestN = -1;
    for (final d in domains) {
      final n = byDomain[d.id] ?? 0;
      if (n > bestN) {
        bestN = n;
        best = d.id;
      }
    }
    return best;
  }

  /// Une étape du « cour‑donjon » : une chose à faire d'un domaine (sous‑action de
  /// tâche OU action libre d'activité), avec son statut de bouclier (touchée < 7 j).
  /// `activityId` = activité‑temps cible pour le chrono (null = pas chronométrable
  /// directement → liaison à proposer en Phase 2).
  List<
      ({
        String actionId,
        String title,
        String parent,
        String kind, // 'task' | 'own'
        String? activityId,
        bool shielded,
        int neglectedDays
      })> domainTodoSteps(String domainId) {
    final out = <({
      String actionId,
      String title,
      String parent,
      String kind,
      String? activityId,
      bool shielded,
      int neglectedDays
    })>[];

    int neglect(String actionId) {
      DateTime? last;
      for (final s in state.sessions) {
        if (s.actionId != actionId) continue;
        final dur = (s.endAt ?? DateTime.now()).difference(s.startAt);
        if (dur.inMinutes < 5) continue; // seul un vrai créneau « blinde »
        if (last == null || s.startAt.isAfter(last)) last = s.startAt;
      }
      if (last == null) return 9999; // jamais touchée
      return DateTime.now().difference(last).inDays;
    }

    // 1) Sous‑actions non faites des projets actifs du domaine.
    for (final p in currentProjects) {
      if (p.domainId != domainId) continue;
      if (p.status == 'archived' || p.status == 'done') continue;
      for (final t in p.tasks) {
        if (t.status == 'done' || t.status == 'skipped') continue;
        for (final a in t.actions) {
          if (a.done) continue;
          final n = neglect(a.id);
          out.add((
            actionId: a.id,
            title: a.title,
            parent: '${t.title} · ${p.title}',
            kind: 'task',
            activityId: (a.linkedActivityId ?? '').trim().isEmpty
                ? null
                : a.linkedActivityId!.trim(),
            shielded: n <= 7,
            neglectedDays: n,
          ));
        }
      }
    }

    // 2) Actions libres des activités‑temps du domaine (Activity.ownActions).
    for (final act in activitiesOfDomain(domainId)) {
      if (act.isHabit) continue;
      for (final a in act.ownActions) {
        if (a.done) continue;
        final n = neglect(a.id);
        out.add((
          actionId: a.id,
          title: a.title,
          parent: act.name,
          kind: 'own',
          activityId: act.id, // l'activité elle‑même porte le chrono
          shielded: n <= 7,
          neglectedDays: n,
        ));
      }
    }

    // Les plus négligées d'abord (priorité d'affichage si la cour est petite).
    out.sort((x, y) => y.neglectedDays.compareTo(x.neglectedDays));
    return out;
  }

  /// Action « blindée » = un créneau d'attention (≥ 5 min sur cet `actionId`) dans
  /// les 7 derniers jours. Sert au statut visuel et au franchissement (Phase 2).
  bool isActionShieldedByRecency(String actionId) {
    final since = DateTime.now().subtract(const Duration(days: 7));
    return state.sessions.any((s) =>
        s.actionId == actionId &&
        s.startAt.isAfter(since) &&
        (s.endAt ?? DateTime.now()).difference(s.startAt).inMinutes >= 5);
  }


  /// n'importe quelle feuille modale (ex. mode 5 min du donjon). Null si pas prêt.
  void Function(int minutes, String activityName,
      {String? routineId,
      String? expeditionNodeId,
      int expeditionBonus})? launchTimerHook;

  // Chrono lancé pendant un bloc en cours dont il n'est PAS la source
  // (vaisselle pendant « Contenu ») : l'UI demande quoi en faire — pour ce
  // bloc / parenthèse / décaler. Un seul point d'entrée pour tous les lanceurs.
  void Function(Session session, ScheduleBlock block)? onSessionOffBlock;
  /// L'utilisateur vient d'ARRÊTER un chrono (pas un changement de chrono) :
  /// le mobile demande « c'était pour quoi ? » si la session ne visait rien.
  void Function(Session session)? onUserStopped;

  /// Blocs du programme du jour, mis à jour par DailyScheduleView via son stream.
  /// Utilisé pour masquer « Programmer pour plus tard » quand un défi existe déjà.
  List<ScheduleBlock> todayBlocks = [];

  /// Le programme des jours à venir (relu par Projets et Activités) : ce qui y est déjà placé.
  Map<DateTime, List<ScheduleBlock>> aheadBlocks = const {};

  /// Accès Firestore pour les écritures autoritatives d'or (posé après
  /// construction dans main.dart). Null tant que non configuré.
  FirestoreSync? sync;

  /// Heure de bascule de la journée vécue des routines (`data/meta.dayStartMin`,
  /// défaut 5 h ; alimenté par `FirestoreSync.streamDayStartMin` dans main.dart).
  int dayStartMin = kDefaultDayStartMin;

  /// « Ton élan, là ? » à chaque moment (matin, après-midi, soir) plutôt
  /// qu'une fois par jour (`data/meta.elanPromptsAll`, défaut faux).
  bool elanPromptsAll = false;

  /// Clé `YYYYMMDD` de la journée vécue en cours — état du jour des routines
  /// (« pas maintenant », « pas aujourd'hui », reports).
  String get livedYmdNow => livedYmd(DateTime.now(), dayStartMin);

  /// Journée vécue côté PROGRAMME (lot 2, 2026-10) : jusqu'à la bascule,
  /// « aujourd'hui » est le programme de la veille et l'heure courante continue
  /// la veille (00:30 → 24 h 30) pour se comparer à ses blocs (Sommeil 22:00 →
  /// 05:00 est « en cours »). Les docs `daily_schedules` restent par date.
  DateTime get livedToday => livedDate(DateTime.now(), dayStartMin);
  String get livedTodayYmd => livedProgramYmd(DateTime.now(), dayStartMin);
  int get livedNowMinNow => livedNowMin(DateTime.now(), dayStartMin);
  bool isLivedToday(String ymd) => ymd == livedTodayYmd;

  /// Bornes réglées des moments (`data/meta.momentWindows`) ; vide = défauts.
  Map<String, (int, int)> momentWindows = const {};

  /// Les quatre moments horaires en vigueur (Soir → début de journée par défaut).
  List<Moment> get moments => timedMomentsWith(momentWindows, dayStartMin: dayStartMin);

  /// Les six moments, pour les vues qui listent aussi « Toute la journée » et « Libre ».
  List<Moment> get allMoments => momentsWith(momentWindows, dayStartMin: dayStartMin);

  /// Contextes horaires des routines alignés sur les moments réglés (coach,
  /// renégociation) — les clés des moments sont celles des contextes.
  Map<String, TimeContextDef> get timeContexts =>
      timeContextsWith({for (final m in moments) m.key: (m.startMin, m.endMin)});

  String? nowHabitId; // habitId actuellement affichée dans Maintenant (routine)
  String? _checkYmd; // pour reset journalier

  // Snapshot des projets actifs — mis à jour par updateGanttCounts()
  List<Project> currentProjects = [];

  /// `activityId` des routines/activités déjà planifiées dans les 30 prochains
  /// jours (programme du jour). Rafraîchi via [refreshPlannedActivityIds] ;
  /// lu par le donjon (`backlogEnemies`, action express) pour ne pas re-proposer
  /// une routine déjà programmée.
  Set<String> plannedActivityIds = {};

  /// Recharge [plannedActivityIds] depuis Firestore (no-op si sync absent).
  Future<void> refreshPlannedActivityIds() async {
    final s = sync;
    if (s == null) return;
    plannedActivityIds = await s.fetchPlannedActivityIds(days: 30);
  }

  /// Contexte GTD d'un bloc du programme : résolu à l'affichage via l'action
  /// liée (sous-action de tâche Gantt via [currentProjects], ou action propre
  /// d'une activité). Null si le bloc ne pointe vers aucune action contextualisée.
  String? contextOfBlock(ScheduleBlock block) {
    final actionId = block.actionId;
    if (actionId == null) return null;
    final taskId = block.taskId;
    if (block.projectId != null && taskId != null) {
      for (final p in currentProjects) {
        if (p.id != block.projectId) continue;
        for (final t in p.tasks) {
          if (t.id != taskId) continue;
          for (final a in t.actions) {
            if (a.id == actionId) return a.primaryContext;
          }
        }
      }
      return null;
    }
    final activityId = block.activityId;
    if (activityId != null) {
      for (final act in state.activities) {
        if (act.id != activityId) continue;
        for (final a in act.ownActions) {
          if (a.id == actionId) return a.primaryContext;
        }
      }
    }
    return null;
  }

  // ── Clés du donjon ──────────────────────────────────────────────────────────
  // Une routine ayant atteint sa cible AUJOURD'HUI = 1 clé, utilisable UNE fois
  // pour franchir un nœud du donjon (puis « déjà utilisée »). Remis à zéro chaque
  // jour. Permet de créditer dans le donjon une routine faite via le programme.

  void _resetDonjonKeysIfNewDay() {
    final ymd = yyyymmdd(DateTime.now());
    if (state.donjonKeysYmd != ymd) {
      state.donjonKeysUsed.clear();
      state.donjonKeysYmd = ymd;
    }
  }

  /// Vrai si la routine [routineId] a atteint sa cible aujourd'hui ET n'a pas
  /// encore été utilisée comme clé dans le donjon aujourd'hui.
  bool donjonKeyAvailable(String routineId) {
    _resetDonjonKeysIfNewDay();
    if (state.donjonKeysUsed.contains(routineId)) return false;
    final a = _firstWhereOrNull(state.activities, (x) => x.id == routineId);
    if (a == null || !a.isHabit) return false;
    final tgt = activeHabitTarget(a);
    return tgt > 0 && habitValueOn(routineId, DateTime.now()) >= tgt;
  }

  /// Consomme la clé d'une routine (franchissement d'un nœud du donjon).
  void useDonjonKey(String routineId) {
    _resetDonjonKeysIfNewDay();
    if (!state.donjonKeysUsed.contains(routineId)) {
      state.donjonKeysUsed.add(routineId);
      onChange();
    }
  }

  void updateGanttCounts(List<Project> projects) {
    currentProjects = projects;

    // Une passe sur les projets construit `doneByDay` (tout projet NON-draft,
    // statuts done/archivé inclus) → source unique de l'OR des actions Gantt,
    // alignée sur l'épée (1 action cochée = 1 or/épée), quelle que soit la
    // surface (web/mobile/focus). (Les actions Gantt ne comptent plus dans le
    // score de productivité.)
    final doneByDay = <String, int>{};
    for (final project in projects) {
      if (project.status == 'draft') continue; // planification = hors économie
      for (final task in project.tasks) {
        if (task.status == 'skipped') continue;
        for (final action in task.actions) {
          if (action.done && action.doneAt != null) {
            final ymd = yyyymmdd(action.doneAt!);
            doneByDay[ymd] = (doneByDay[ymd] ?? 0) + 1;
          }
        }
      }
    }

    // Réconcilie le compteur persistant `ganttActionsByDay` (lu par l'or, la
    // quête, la baseline épée et la matérialisation) sur les jours NON encore
    // bankés (curseur or exclu) → reflète toutes les surfaces. Les jours clos
    // (≤ curseur, déjà crédités au grand-livre) restent figés.
    final cursor = state.goldLastProcessedDay;
    bool unbanked(String ymd) => cursor == null || ymd.compareTo(cursor) > 0;
    state.ganttActionsByDay.removeWhere((ymd, _) => unbanked(ymd));
    doneByDay.forEach((ymd, n) {
      if (unbanked(ymd)) state.ganttActionsByDay[ymd] = n;
    });
  }

  /// Positionner à true avant une suppression pour éviter que le badge
  /// "journée parfaite" se déclenche sur un score artificiellement à 100%.
  bool skipBadgeCheck = false;

  String? _avg7CacheDayKey;
  double? _avg7CacheValue;

  final Map<String, Set<String>> _checkedTodayByHabit =
      {}; // habitId -> labels cochés

  final ValueNotifier<int> rev = ValueNotifier<int>(0);

  void bumpRev() => rev.value++;

  Future<void> attachLinkedActivityToRoutine(
    String habitId,
    String? linkedTimeActivityId,
  ) async {
    final acts = state.activeActivities;

    final idx = acts.indexWhere((a) => a.id == habitId);
    if (idx == -1) return;

    final routine = acts[idx];

    final updated = routine.copyWith(
      linkedActivityId: linkedTimeActivityId,
    );

    // remplace dans la liste existante
    acts[idx] = updated;

    // si tu as une persistance
    //await saveActivity(updated);

    // refresh UI
    onChange();
    rev.value++;
  }

  RoutineCatchupSummary routineCatchupSummary() {
    final routines = routineProgressItemsForCurrentPeriod();

    int achieved = 0;
    int remaining = 0;

    for (final r in routines) {
      if (r.done >= r.target) {
        achieved++;
      } else {
        remaining++;
      }
    }

    return RoutineCatchupSummary(
      achieved: achieved,
      remaining: remaining,
    );
  }

  RoutineProgressSummary routineProgressSummaryForCurrentPeriod() {
    final items = routineProgressItemsForCurrentPeriod();

    int reached = 0;
    int catchup = 0;

    for (final it in items) {
      if (it.isReached) {
        reached++;
      } else if (it.isCatchup) {
        catchup++;
      }
    }

    return RoutineProgressSummary(
      reached: reached,
      catchup: catchup,
    );
  }

  List<RoutineProgressItem> routineProgressItemsForCurrentPeriod() {
    final base = state.activeActivities.where((a) => a.isHabit).toList();

    double ratio(Activity a) {
      final tgt = activeHabitTarget(a);
      if (tgt <= 0) return 0.0;
      final done = activeHabitDone(a);
      return (done / tgt).clamp(0.0, 1.0);
    }

    base.sort((x, y) => (1 - ratio(x)).compareTo(1 - ratio(y)));

    return base
        .map((a) => RoutineProgressItem(
              activity: a,
              label: a.name,
              done: activeHabitDone(a),
              target: activeHabitTarget(a),
            ))
        .where((it) => it.target > 0)
        .toList();
  }

  Activity? getActivityById(String id) {
    for (final a in state.activeActivities) {
      if (a.id == id) return a;
    }
    return null;
  }

  double _expectedPerDay(Activity a) {
    final freq = effectiveHabitFreq(a);
    final target = effectiveHabitTarget(a).clamp(1, 999999);

    switch (freq) {
      case HabitFreq.daily:
        return target.toDouble(); // ex: 10/j
      case HabitFreq.weekly:
        return target / 7.0; // ex: 1/sem => ~0.142/j
      case HabitFreq.monthly:
        return target / 30.0; // ex: 1/mois => ~0.033/j
    }
  }

  List<int> habitBars30dUi(String habitId, DateTime now, {int maxBar = 10}) {
    final a = state.activeActivities.firstWhere((x) => x.id == habitId);
    final freq = effectiveHabitFreq(a);

    final end = DateTime(now.year, now.month, now.day);
    final start = end.subtract(const Duration(days: 29));

    int valueOn(DateTime d) =>
        habitValueOn(habitId, DateTime(d.year, d.month, d.day));

    double expectedPerDay() {
      final t = effectiveHabitTarget(a).clamp(1, 999999);
      switch (freq) {
        case HabitFreq.daily:
          return t.toDouble(); // ex 10/j
        case HabitFreq.weekly:
          return t / 7.0; // ex 1/sem => 0.14/j
        case HabitFreq.monthly:
          return t / 30.0; // ex 1/mois => 0.03/j
      }
    }

    double avg7At(DateTime d) {
      int sum = 0;
      for (int i = 0; i < 7; i++) {
        final dd = d.subtract(Duration(days: i));
        sum += valueOn(dd);
      }
      return sum / 7.0;
    }

    final out = <int>[];
    final exp = expectedPerDay();

    for (int i = 0; i < 30; i++) {
      final d = start.add(Duration(days: i));

      if (freq == HabitFreq.daily) {
        // ✅ exactement comme avant (barres brutes)
        final v = valueOn(d).clamp(0, maxBar);
        out.add(v);
      } else {
        // ✅ lissé + normalisé
        final avg7 = avg7At(d);
        final ratio = exp <= 0.000001 ? 0.0 : (avg7 / exp); // 1.0 = au rythme
        final scaled = (ratio * maxBar).round(); // 0..maxBar
        out.add(scaled.clamp(0, maxBar));
      }
    }

    return out;
  }

  List<HabitTrendPoint> habitTrend30dAvg7(String habitId, DateTime now) {
    final a = state.activeActivities.firstWhere((x) => x.id == habitId);
    final expected = _expectedPerDay(a); // rythme attendu / jour

    final end = _dayOnly(now);
    final start = end.subtract(const Duration(days: 29)); // 30 jours inclus

    // Pour accélérer : map ymd -> value
    final map = <String, int>{};
    for (final hp in state.habitProgress) {
      if (hp.activityId != habitId) continue;
      map[hp.yyyymmdd] = hp.value;
    }

    int valueOn(DateTime d) => map[yyyymmdd(d)] ?? 0;

    // calc avg7 sur fenêtre [d-6..d]
    double avg7At(DateTime d) {
      int sum = 0;
      for (int i = 0; i < 7; i++) {
        final dd = d.subtract(Duration(days: i));
        sum += valueOn(dd);
      }
      return sum / 7.0;
    }

    final out = <HabitTrendPoint>[];
    for (int i = 0; i < 30; i++) {
      final d = start.add(Duration(days: i));
      final avg7 = avg7At(d);

      // ratio “progression vs rythme attendu”
      final ratio = expected <= 0.000001 ? 0.0 : (avg7 / expected);

      out.add(HabitTrendPoint(d, avg7, ratio));
    }
    return out;
  }

  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  int habitValueOnYmd(String habitId, String ymd) {
    final idx = state.habitProgress.indexWhere(
      (h) => h.activityId == habitId && h.yyyymmdd == ymd,
    );
    if (idx < 0) return 0;
    return state.habitProgress[idx].value;
  }

  void deleteActivityCascade(String activityId) {
    final id = activityId.trim();
    if (id.isEmpty) return;

    // 1) stop si c’est l’activité en cours
    final running = runningActivity();
    if (running != null && running.id == id) {
      stopActive(notify: false);
    }

    // 2) soft-delete : marque deleted=true (JAMAIS removeWhere — sinon le merge
    //    Firestore la fait réapparaître à la réouverture, le remote la gardant
    //    en deleted:false). Même pattern que la suppression de domaine.
    final idx = state.activities.indexWhere((a) => a.id == id);
    if (idx >= 0) {
      final act = state.activities[idx];
      // Coût d'or : supprimer une routine (habit) coûte (déduction douce, plancher 0).
      // Coupé avec l'ancienne gamification (kOldGamificationEnabled).
      if (kOldGamificationEnabled && act.isHabit && sync != null) {
        sync!.applyGold(GoldLedgerEntry(
          delta: -GoldEconomy.deleteRoutine,
          category: 'loss',
          reasonCode: 'delete_routine',
          label: 'Suppression routine « ${act.name} »',
          refType: 'activity',
          refId: act.id,
        ));
      }
      act.deleted = true;
    }

    // 3) purge filtres
    state.filters.activityIds.remove(id);

    onChange();
  }

  Activity? _firstWhereOrNull<T extends Object>(
    Iterable<Activity> items,
    bool Function(Activity) test,
  ) {
    for (final x in items) {
      if (test(x)) return x;
    }
    return null;
  }

  String activityName(String activityId) {
    final a = _firstWhereOrNull(
      state.activeActivities,
      (x) => x.id == activityId,
    );
    return a?.name ?? 'Activité';
  }

  List<ActivityLog> logsBetween(DateTime from, DateTime to) {
    return state.activityLogs.where((l) {
      final e = l.end ?? DateTime.now();
      return l.start.isBefore(to) && e.isAfter(from); // intersection fenêtre
    }).toList();
  }

  void deleteLog(String logId) {
    state.activityLogs.removeWhere((l) => l.id == logId);
    onChange(); // persiste
  }

  void updateLog(String logId, {DateTime? start, DateTime? end}) {
    final idx = state.activityLogs.indexWhere((l) => l.id == logId);
    if (idx < 0) return;
    final old = state.activityLogs[idx];
    state.activityLogs[idx] = ActivityLog(
      id: old.id,
      activityId: old.activityId,
      start: start ?? old.start,
      end: end,
    );
    onChange();
  }

  void ensureChecklistDay(String ymd) {
    if (_checkYmd == ymd) return;
    _checkYmd = ymd;
    _checkedTodayByHabit.clear();
  }

  Set<String> checkedTodayForHabit(String habitId) =>
      _checkedTodayByHabit[habitId] ?? <String>{};

  void setCheckedToday(String habitId, String label, bool checked) {
    final s = _checkedTodayByHabit.putIfAbsent(habitId, () => <String>{});
    if (checked) {
      s.add(label);
    } else {
      s.remove(label);
    }
  }

  bool isActivitySnoozed(String? activityId, DateTime now) {
    final id = (activityId ?? '').trim();
    if (id.isEmpty) return false; // ✅ IMPORTANT

    final s = state.snoozedUntil[id];
    if (s == null || s.isEmpty) return false;

    final u = DateTime.tryParse(s);
    return u != null && u.isAfter(now);
  }

  void unsnoozeActivity(String? activityId) {
    final id = (activityId ?? '').trim();
    if (id.isEmpty) return;
    state.snoozedUntil.remove(id);
    onChange();
  }

  void snoozeActivityFar(String? activityId) {
    final id = (activityId ?? '').trim();
    if (id.isEmpty) return;
    state.snoozedUntil[id] = DateTime(2099, 12, 31).toIso8601String();
    onChange();
  }

  void toggleActivitySnooze(String? activityId) {
    final id = (activityId ?? '').trim();
    if (id.isEmpty) return; // ✅ IMPORTANT

    final now = DateTime.now();
    if (isActivitySnoozed(id, now)) {
      unsnoozeActivity(id);
    } else {
      snoozeActivityFar(id);
    }
  }

  void snoozeActivityUntil(String activityId, DateTime until) {
    state.snoozedUntil[activityId] = until.toIso8601String();
    onChange();
  }

  /// L'activité revient : le gel posé en la cachant se lève avec elle.
  void clearSnooze(String activityId) {
    final until = snoozedUntilOf(activityId);
    state.snoozedUntil.remove(activityId);
    if (until != null) {
      final next = withHideFreezeLifted(freezes, activityId, livedTodayYmd, _ymdDash(until));
      if (next.length != freezes.length || !next.every(freezes.contains)) {
        freezes = next;
        sync?.setFreezes([for (final p in freezes) p.toJson()]);
      }
    }
    onChange();
  }

  static String _ymdDash(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Cache une activité jusqu'au jour où elle revient ([back], exclu) : hors des listes, et gelée d'autant — elle ne
  /// réclame rien et ne casse rien pendant ce temps.
  void hideActivityUntil(String activityId, DateTime back) {
    final last = DateTime(back.year, back.month, back.day - 1);
    freezes = withHideFreeze(freezes, activityId, livedTodayYmd, _ymdDash(last));
    sync?.setFreezes([for (final p in freezes) p.toJson()]);
    snoozeActivityUntil(activityId, DateTime(last.year, last.month, last.day, 23, 59, 59));
  }

  String? _lastRolloverDay;
  final List<HabitAssocEvent> habitAssocEvents = [];

  String? forcedNowHabitId;

  void forceNowHabit(String habitId) {
    forcedNowHabitId = habitId;
  }

  void pinHabitToActivity(String habitId, String activityId) {
    habitAssocEvents.removeWhere(
        (e) => e.type == HabitAssocEventType.pinned && e.habitId == habitId);
    habitAssocEvents.add(HabitAssocEvent.pinned(habitId, activityId));
  }

  String? pinnedActivityForRoutine(String routineId) {
    for (var i = habitAssocEvents.length - 1; i >= 0; i--) {
      final e = habitAssocEvents[i];
      if (e.habitId == routineId && e.type == HabitAssocEventType.pinned) {
        return e.toActivityId;
      }
    }
    return null;
  }

  void pinRoutineToActivity(String routineId, String activityId) {
    // retire les anciens pinned de cette routine
    habitAssocEvents.removeWhere(
      (e) => e.habitId == routineId && e.type == HabitAssocEventType.pinned,
    );
    habitAssocEvents.add(HabitAssocEvent.pinned(routineId, activityId));
    onChange(); // si tu as déjà une persistance centrale; sinon setState côté UI
  }

  void deleteSession(String sessionId) {
    state.sessions.removeWhere((s) => s.id == sessionId);
    onChange();
  }

  void updateSession(
    String sessionId, {
    DateTime? startAt,
    DateTime? endAt,
    String? activityId,
  }) {
    final s = state.sessions.firstWhere((x) => x.id == sessionId);

    if (startAt != null) s.startAt = startAt;
    s.endAt = endAt;
    if (activityId != null) s.activityId = activityId;

    onChange();
  }

  Activity? runningActivity() {
    Session? last;
    for (final s in state.sessions) {
      if (s.endAt != null) continue;
      if (last == null || s.startAt.isAfter(last.startAt)) last = s;
    }
    if (last == null) return null;

    return state.activeActivities.firstWhere(
      (a) => a.id == last!.activityId,
      orElse: () => Activity(domainId: '', name: '', habitTarget: 1),
    );
  }

  String? runningActivityId() {
    // dernière session non terminée (si plusieurs, prends la plus récente)
    Session? last;
    for (final s in state.sessions) {
      if (s.endAt != null) continue;
      if (last == null || s.startAt.isAfter(last.startAt)) last = s;
    }
    return last?.activityId;
  }

  String? runningDomainId() {
    final actId = runningActivityId();
    if (actId == null) return null;

    final a = state.activeActivities.firstWhere(
      (x) => x.id == actId,
      orElse: () => Activity(domainId: '', name: '', habitTarget: 1),
    );
    return a.domainId.isEmpty ? null : a.domainId;
  }

  void rolloverUndoneOncePerDay({DateTime? now}) {
    final t = now ?? DateTime.now();
    final todayKey = yyyymmdd(DateTime(t.year, t.month, t.day));
    if (_lastRolloverDay == todayKey) return;

    rolloverUndone(now: t);
    _lastRolloverDay = todayKey;
  }

  // Retourne la liste d'activités du focus (en respectant les IDs)
  List<Activity> get focusToday {
    final ids = state.focusTodayIds.toSet();
    if (ids.isEmpty) return [];
    return state.activeActivities.where((a) => ids.contains(a.id)).toList();
  }

  bool isInFocus(String activityId) => state.focusTodayIds.contains(activityId);

  void toggleFocus(String activityId) {
    if (state.focusTodayIds.contains(activityId)) {
      state.focusTodayIds.remove(activityId);
    } else {
      state.focusTodayIds.add(activityId);
    }
    onChange();
  }

  void setActivityTodayFlag(String activityId, bool value) {
    final idx = state.activities.indexWhere((a) => a.id == activityId);
    if (idx < 0) return;
    state.activities[idx].todayFlag = value;
    onChange();
  }

  /// Sauvegarde la durée minuteur préférée pour une activité (null = chrono libre).
  void setActivityTimerMin(String activityId, int? minutes) {
    final idx = state.activities.indexWhere((a) => a.id == activityId);
    if (idx < 0) return;
    // Une routine n'a qu'une durée : le chrono qui coche la suit.
    state.activities[idx].setOnceMin(minutes);
    onChange();
  }

  // ── Priorités libres du jour ────────────────────────────────────────────────

  void addTodayItem(String text) {
    final today = DateTime.now();
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    // Purge les items de jours précédents (garde uniquement aujourd'hui)
    state.todayItems.removeWhere((i) => i.date != date);
    state.todayItems.add(TodayItem(text: text, date: date));
    onChange();
  }

  void toggleTodayItem(String id) {
    final idx = state.todayItems.indexWhere((i) => i.id == id);
    if (idx < 0) return;
    state.todayItems[idx].done = !state.todayItems[idx].done;
    onChange();
  }

  void removeTodayItem(String id) {
    state.todayItems.removeWhere((i) => i.id == id);
    onChange();
  }

  /// Optionnel : proposer automatiquement les habitudes quotidiennes non atteintes
  void suggestAutoFocusForToday({int maxCount = 4}) {
    final candidates = <Activity>[];

    // 1) routines quotidiennes non atteintes en priorité
    for (final a in state.activeActivities.where((x) => x.isHabit)) {
      if (effectiveHabitFreq(a) == HabitFreq.daily) {
        final tgt = activeHabitTarget(a);
        if (tgt > 0 && activeHabitDone(a) < tgt) {
          candidates.add(a);
        }
      }
    }

    // 2) compléter si besoin avec une ou deux activités "time" (déficitaires)
    if (candidates.length < maxCount) {
      final now = DateTime.now();
      final start = now.subtract(const Duration(hours: 24));
      final deficits = state.activeActivities.where((a) => !a.isHabit).map((a) {
        final done = totalForRangeByActivity(a.id, start, now).inMinutes;
        final need = a.goalMin;
        final deficit = (need - done).clamp(0, 1 << 30);
        return (a: a, deficit: deficit);
      }).toList()
        ..sort((b, a) => a.deficit.compareTo(b.deficit));

      for (final it in deficits) {
        if (candidates.length >= maxCount) break;
        if (it.deficit > 0) candidates.add(it.a);
      }
    }

    // écrire (sans dupliquer)
    final set = state.focusTodayIds.toSet();
    for (final a in candidates.take(maxCount)) {
      set.add(a.id);
    }
    state.focusTodayIds = set.toList();
    onChange();
  }

  bool isFocused(String activityId) => state.focusTodayIds.contains(activityId);

  DateTime? snoozedUntilOf(String activityId) {
    final s = state.snoozedUntil[activityId];
    if (s == null) return null;
    return DateTime.tryParse(s);
  }

// “Cacher” sans toucher au modèle (date lointaine)
  void hideActivity(String activityId) {
    snoozeActivityUntil(activityId, DateTime(2099, 12, 31));
  }

  bool isActivityHidden(String activityId) {
    final u = snoozedUntilOf(activityId);
    return u != null && u.year >= 2099;
  }

  // ---------- TEMPS (type=time) ----------
  // ── Déroulé actif (player de Maintenant) ─────────────────────────────────────
  // La séance lancée (template) + les étapes « check » cochées de CETTE
  // session — éphémères par nature : un déroulé se rejoue à chaque séance
  // (les étapes-routines, elles, persistent chez leur routine).
  SessionTemplate? activeSessionTemplate;
  final Set<String> sessionStepDone = {};

  void startTemplate(SessionTemplate t) {
    activeSessionTemplate = t;
    sessionStepDone.clear();
    start(t.activityId);
  }

  void toggleSessionStep(String key) {
    if (!sessionStepDone.remove(key)) sessionStepDone.add(key);
    onChange();
  }

  void start(String activityId, {String? taskId, String? actionId}) {
    // Nouveau chrono hors template → le déroulé précédent ne s'applique plus.
    if (activeSessionTemplate != null &&
        activeSessionTemplate!.activityId != activityId) {
      activeSessionTemplate = null;
      sessionStepDone.clear();
    }
    // ✅ si l’utilisateur démarre l’activité, on casse le snooze
    clearSnooze(activityId);

    // 1) stop sessions en cours
    for (final s in state.sessions.where((s) => s.endAt == null)) {
      s.endAt = DateTime.now();
    }

    // 2) nouvelle session (liée à une tâche Gantt / action si fournies)
    final session = Session(
        activityId: activityId,
        startAt: DateTime.now(),
        taskId: taskId,
        actionId: actionId);
    state.sessions.add(session);

    onChange();

    // 3) bloc en cours — ou qui commence dans les 15 min (cours de 14 h lancé
    //    à 13 h 55) — sur une AUTRE source → l'UI propose (pas d'écriture ici).
    //    Coupé depuis le 2026-10-30 (`askBlockOnChrono`, retour user : « il me
    //    demande systématiquement si ça correspond au bloc ») : le chrono fait
    //    foi ; rattachement à la main par « Bloc ▾ ».
    // 4) bloc LIBRE en cours (agenda, perso sans source) : revendiqué en
    //    silence par ce chrono (essai 2026-10-30) — il compte pour lui.
    final live0 = todayBlocks.where((b) => b.status != 'deleted').toList();
    final free = freeBlockToClaim(live0, livedNowMinNow);
    if (free != null) {
      claimFreeBlock(free, session);
      final date = free.docDate ?? livedTodayYmd;
      unawaited(sync?.upsertScheduleBlock(date, free, rememberMirror: false).catchError((_) {}));
      onChange();
    }

    final hook = onSessionOffBlock;
    if (hook != null && askBlockOnChrono) {
      final live = todayBlocks.where((b) => b.status != 'deleted').toList();
      final target = blockToAttachAt(live, livedNowMinNow)?.block;
      if (target != null && !sessionOnBlock(session, target)) {
        blockWatcher.markAsked(session, target);
        hook(session, target);
      }
    }
  }

  /// `sessionMatchesBlock` avec les activités liées résolues (projet, routine).
  bool sessionOnBlock(Session s, ScheduleBlock b) {
    final project = currentProjects.firstWhereOrNull((p) => p.id == b.projectId);
    final blockAct = state.activities.firstWhereOrNull((a) => a.id == b.activityId);
    return sessionMatchesBlock(s, b,
        projectLinkedActivityId: project?.linkedActivityId,
        activityLinkedActivityId: blockAct?.linkedActivityId);
  }

  String? _lastTickLivedYmd;
  String? _settledDayKey;

  /// « Règlement du soir » (2026-10) : à la bascule de journée vécue, les blocs
  /// de la veille dont le chrono a couvert ≥ 60 % du créneau passent « fait »
  /// (`doneBy: "chrono"`), pour que Sommeil 22:00 → 05:00 et la journée
  /// parfaite comptent. Une fois par journée et par appareil (préférence
  /// `day_settled_ymd`) ; idempotent de toute façon.
  Future<void> settleFinishedDay() async {
    final s = sync;
    if (s == null) return;
    final now = DateTime.now();
    final prev = livedDate(now, dayStartMin).subtract(const Duration(days: 1));
    final key = ymdOf(prev);
    if (_settledDayKey == key) return;
    _settledDayKey = key;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString('day_settled_ymd') == key) return;
      final sched = await s.fetchDailySchedule(key);
      if (sched != null) {
        final meta = await s.fetchMetaDocRaw();
        final raw = meta['mirrorActivities'];
        if (raw is Map) {
          applyMirrorMemory(sched.blocks, {for (final e in raw.entries) e.key.toString(): e.value.toString()});
        }
        final settled = blocksSettledByChrono(blocks: sched.blocks, sessions: state.sessions, date: prev, now: now);
        for (final b in settled) {
          // Fait à la fin de son créneau (pas à la bascule du lendemain) : il tombe
          // dans la bonne fenêtre d'élan (victoire sur la flemme, malgré tout).
          final end = DateTime(prev.year, prev.month, prev.day).add(Duration(minutes: blockStartMin(b) + b.durationMin));
          await s.updateBlockStatus(key, b.id, 'done', doneBy: 'chrono', doneAt: end.isAfter(now) ? now : end);
        }
      }
      await prefs.setString('day_settled_ymd', key);
    } catch (_) {
      _settledDayKey = null; // on réessaiera au prochain tick
    }
  }

  /// Réveil au changement de bloc : appelé à chaque minute par l'UI. Un bloc
  /// vient de devenir courant alors que le chrono tourne sur autre chose →
  /// même feuille qu'au démarrage, une fois par couple session × bloc.
  final blockWatcher = BlockTransitionWatcher();

  /// Question « Pour ce bloc ? » au lancement d'un chrono et au changement de
  /// bloc. false depuis le 2026-10-30 (retour user, sans réglage) : on ne
  /// demande plus, le rattachement se fait à la main par « Bloc ▾ ».
  static const askBlockOnChrono = false;

  /// Victoire sur la flemme en direct (maquette « Malgré tout », 2026-10-30) :
  /// un chrono lancé en Flemme sur autre chose qu'un besoin de base atteint
  /// [kFlemmeChronoMin] min → l'UI l'annonce, une fois par session.
  void Function(Session session, String activityName)? onFlemmeVictory;
  final Set<String> _flemmeAnnounced = {};

  /// Temps de détente (2026-11-18) : recalcule les activités des domaines de
  /// nature Détente (nom du domaine, ou nature choisie dans Organisation),
  /// et celles du bien-être (2026-12-29, `utils/active_sides.dart`).
  void refreshLeisure() {
    leisureActivityIds = leisureIdsOf(state.domains, state.activities, LifeNatureStore.overrides);
    wellActivityIds = wellIdsOf(state.domains, state.activities, natures: LifeNatureStore.overrides, sides: activeSides);
  }

  void _checkFlemmeChrono() {
    final hook = onFlemmeVictory;
    if (hook == null || !kMoodModesEnabled) return;
    final now = DateTime.now();
    for (final s in state.sessions) {
      if (s.deleted || s.endAt != null || _flemmeAnnounced.contains(s.id)) continue;
      if (now.difference(s.startAt).inMinutes < kFlemmeChronoMin) continue;
      if (modeAt(state.moodMarks, s.startAt, dayStartMin) != DayMode.low) continue;
      final name = state.activities.where((a) => a.id == s.activityId).firstOrNull?.name;
      if (isBasicNeedName(name) || isLeisureId(s.activityId)) continue;
      _flemmeAnnounced.add(s.id);
      hook(s, name ?? 'ton chrono');
    }
  }

  /// Séance de sport (2026-11-01) : après [kSportSessionMin] min de chrono sur
  /// une activité de sport, la routine de séance liée (Footing → Courir) prend
  /// son +1 du jour si elle n'en a pas encore — une fois par session.
  final Set<String> _sportCounted = {};
  void Function(Activity routine)? onSportRoutineCounted;

  void _checkSportRoutine() {
    final now = DateTime.now();
    final open = [for (final s in state.sessions) if (!s.deleted && s.endAt == null && !_sportCounted.contains(s.id) && now.difference(s.startAt).inMinutes >= kSportSessionMin) s];
    if (open.isEmpty) return;
    final pick = resolveSportPick(state.activities, state.domains, sportOverrides);
    final start = livedDayStart(now, dayStartMin);
    for (final s in open) {
      _sportCounted.add(s.id);
      for (final r in pick.sessionRoutines) {
        if (r.linkedActivityId != s.activityId) continue;
        if (hasTimeHits(r, state.activities)) continue; // « 1 coche = n min » : c'est le chrono qui compte ses coches
        if (state.habitHits.any((h) => h.habitId == r.id && !h.ts.isBefore(start))) continue;
        // Coche rattachée à la session : l'arrêt du chrono ne redemande pas « pour quelle routine ? ».
        incHabit(r.id, 1, livedDate(now, dayStartMin), hitIds: [askedHitId(r.id, s.id, 1)]);
        onSportRoutineCounted?.call(r);
      }
    }
  }

  /// « 1 coche = n min » (2026-11-19) : le chrono de l'activité liée coche la
  /// routine. Chaque tranche pleine de la journée vécue pose UNE coche à l'id
  /// fixe (`timeHitId`) : jamais deux fois, même sur deux appareils. Une coche
  /// retirée à la main ne revient pas tant que l'app reste ouverte.
  final Map<String, int> _timeHitsDone = {};
  void Function(Activity routine, int added, int minutes)? onTimeHits;

  void checkTimeHits() {
    final now = DateTime.now();
    final ymd = livedTodayYmd;
    for (final r in [...state.activeActivities]) {
      final per = chronoHitMin(r, state.activities);
      if (per == null) continue;
      final earned = timeHitsEarned(r, state.sessions, now, dayStartMin: dayStartMin, all: state.activities);
      if (earned <= 0) continue;
      final key = '${r.id}|$ymd';
      final given = math.max(_timeHitsDone[key] ?? 0, timeHitsGiven(r.id, ymd, state.habitHits));
      if (earned <= given) continue;
      _timeHitsDone[key] = earned;
      incHabit(r.id, earned - given, livedDate(now, dayStartMin), hitIds: [for (var k = given + 1; k <= earned; k++) timeHitId(r.id, ymd, k)]);
      onTimeHits?.call(r, earned - given, earned * per);
    }
  }

  /// Sessions dont le minuteur d'une routine est allé au bout : on sait déjà pour quelle routine c'était.
  final Set<String> _timerRoutineSessions = {};

  /// Le minuteur de la routine [routineId] est allé au bout, le chrono continue. La coche porte l'id de la
  /// session, pour que l'arrêt du chrono ne la compte pas une deuxième fois ([routineCountedIn]).
  void countRoutineTimer(String routineId, DateTime day) {
    Session? open;
    for (final s in state.sessions) {
      if (s.deleted || s.endAt != null) continue;
      if (open == null || s.startAt.isAfter(open.startAt)) open = s;
    }
    if (open != null) _timerRoutineSessions.add(open.id);
    final r = state.activities.where((a) => a.id == routineId).firstOrNull;
    // « 1 coche = n min » : c'est le chrono qui pose les coches, pas la fin du minuteur.
    if (r != null && hasTimeHits(r, state.activities)) {
      checkTimeHits();
      return;
    }
    // Deuxième minuteur dans la même session : le rang suivant, jamais le même id.
    var k = 1;
    if (open != null) {
      while (state.habitHits.any((h) => h.id == askedHitId(routineId, open!.id, k))) {
        k++;
      }
    }
    // L'alarme de fin sonne déjà : pas de son de +1 par-dessus.
    incHabit(routineId, 1, day, hitIds: open == null ? null : [askedHitId(routineId, open.id, k)], sound: false);
  }

  /// Le temps de cette session a déjà donné sa coche à une routine : plus rien à demander à l'arrêt.
  bool routineCountedIn(Session s) =>
      _timerRoutineSessions.contains(s.id) || state.habitHits.any((h) => h.id.startsWith('ask-') && h.id.contains('-${s.id}-'));

  void tickBlockTransition() {
    // Bascule de journée vécue (ou premier tick) → règlement de la veille.
    final ymd = livedYmdNow;
    if (ymd != _lastTickLivedYmd) {
      _lastTickLivedYmd = ymd;
      unawaited(settleFinishedDay());
      unawaited(freezeTodayParole());
    }
    refreshLeisure();
    _checkFlemmeChrono();
    _checkSportRoutine();
    checkTimeHits();
    if (!askBlockOnChrono) return;
    final live = todayBlocks.where((b) => b.status != 'deleted').toList();
    Session? open;
    for (final s in state.sessions) {
      if (s.endAt != null) continue;
      if (open == null || s.startAt.isAfter(open.startAt)) open = s;
    }
    final b = blockWatcher.tick(
        blocks: live, nowMin: livedNowMinNow, open: open, matches: sessionOnBlock);
    final hook = onSessionOffBlock;
    if (b != null && open != null && hook != null) hook(open, b);
  }

  // Actions de projet LIÉES à une activité (chrono ciblé) — remonte (projet, tâche,
  // action) pour chaque action dont linkedActivityId == activityId.
  List<({Project project, ProjectTask task, TaskAction action})> actionsLinkedTo(
      String activityId) {
    final out = <({Project project, ProjectTask task, TaskAction action})>[];
    for (final p in currentProjects) {
      if (p.status == 'archived') continue;
      for (final t in p.tasks) {
        for (final a in t.actions) {
          if (a.linkedActivityId == activityId) {
            out.add((project: p, task: t, action: a));
          }
        }
      }
    }
    return out;
  }

  // ---------- Actions « propres » d'une activité (sans tâche/projet) ----------

  Activity? _activityById(String activityId) {
    for (final a in state.activities) {
      if (a.id == activityId) return a;
    }
    return null;
  }

  /// Actions propres (non supprimées) d'une activité, dans l'ordre de création.
  List<TaskAction> ownActionsOf(String activityId) {
    final a = _activityById(activityId);
    if (a == null) return const [];
    return List<TaskAction>.from(a.ownActions);
  }

  /// Retrouve (activité, action) pour une action propre par son id, partout.
  ({Activity activity, TaskAction action})? ownActionById(String actionId) {
    for (final a in state.activities) {
      for (final act in a.ownActions) {
        if (act.id == actionId) return (activity: a, action: act);
      }
    }
    return null;
  }

  TaskAction? addOwnAction(String activityId, String title) {
    final a = _activityById(activityId);
    if (a == null) return null;
    final action = TaskAction(
        title: title, linkedActivityId: activityId, estimatedMin: defaultEstimateFor(title));
    a.ownActions.add(action);
    onChange();
    return action;
  }

  void renameOwnAction(String activityId, String actionId, String newTitle) {
    final a = _activityById(activityId);
    if (a == null) return;
    for (final act in a.ownActions) {
      if (act.id == actionId) {
        act.title = newTitle;
        onChange();
        return;
      }
    }
  }

  void toggleOwnAction(String activityId, String actionId, [bool? value]) {
    final a = _activityById(activityId);
    if (a == null) return;
    for (final act in a.ownActions) {
      if (act.id == actionId) {
        final next = value ?? !act.done;
        act.done = next;
        act.doneAt = next ? DateTime.now() : null;
        onChange();
        return;
      }
    }
  }

  void removeOwnAction(String activityId, String actionId) {
    final a = _activityById(activityId);
    if (a == null) return;
    a.ownActions.removeWhere((act) => act.id == actionId);
    onChange();
  }

  List<String> checklistForHabit(String habitId) {
    return List<String>.from(
        state.habitChecklistByHabitId[habitId] ?? const <String>[]);
  }

  void addChecklistItem(String habitId, String label) {
    final list = List<String>.from(
        state.habitChecklistByHabitId[habitId] ?? const <String>[]);
    list.add(label);
    state.habitChecklistByHabitId[habitId] = list;
    onChange();
  }

  void renameChecklistItem(String habitId, int index, String newLabel) {
    final list = List<String>.from(
        state.habitChecklistByHabitId[habitId] ?? const <String>[]);
    if (index < 0 || index >= list.length) return;
    list[index] = newLabel;
    state.habitChecklistByHabitId[habitId] = list;
    onChange();
  }

  void removeChecklistItem(String habitId, int index) {
    final list = List<String>.from(
        state.habitChecklistByHabitId[habitId] ?? const <String>[]);
    if (index < 0 || index >= list.length) return;
    list.removeAt(index);
    state.habitChecklistByHabitId[habitId] = list;
    onChange();
  }

  // AppLogic
  Future<int> scanAllActivities({DateTime? now}) async {
    onChange();
    return 0;
  }

// AppLogic
  Future<void> devAddHabitHistory(
    String activityId, {
    int days = 7, // nb de jours à remplir (en remontant depuis aujourd’hui)
    int perDay = 1, // nb d’incréments par jour (ex: 2 verres/jour)
    DateTime? now, // pour tests (sinon DateTime.now())
  }) async {
    final t = now ?? DateTime.now();

    // sécurité : ne fait rien si ce n’est pas une routine
    final idx = state.activeActivities.indexWhere((a) => a.id == activityId);
    if (idx < 0 || !state.activeActivities[idx].isHabit) return;

    for (int i = 0; i < days; i++) {
      final d = DateTime(t.year, t.month, t.day).subtract(Duration(days: i));
      for (int k = 0; k < perDay; k++) {
        incHabit(activityId, 1, d); // incHabit appelle déjà onChange()
      }
    }
  }

// ---------------- INBOX ----------------
  void inboxAdd(String title) {
    if (title.trim().isEmpty) return;
    state.inbox.add(InboxItem(title: title.trim()));
    onChange();
  }

  void inboxRemove(String id) {
    state.inbox.removeWhere((x) => x.id == id);
    onChange();
  }

  // ─── Helpers onboarding ───────────────────────────────────────────────────

  Domain createDomain(String name) {
    final d = Domain(name: name);
    state.domains.add(d);
    onChange();
    return d;
  }

  void deleteDomain(Domain domain) {
    // Soft-delete : le doc reste dans Firestore avec deleted:true pour sync multi-device.
    // activeDomains filtre automatiquement les deleted:true.
    final idx = state.domains.indexWhere((d) => d.id == domain.id);
    if (idx >= 0) state.domains[idx].deleted = true;
    for (final a in state.activities) {
      if (a.domainId == domain.id) a.domainId = '';
    }
    onChange();
  }

  Activity createHabit({
    required String domainId,
    required String name,
    required HabitFreq freq,
    int target = 1,
  }) {
    final a = Activity(
      domainId: domainId,
      name: name,
      type: 'habit',
      habitFreq: freq,
      habitTarget: target,
      manualTarget: true,
      autoTune: false,
    );
    state.activities.add(a);
    onChange();
    return a;
  }

  void reorderDailyRoutines(int oldIndex, int newIndex) {
    final habits = state.activeActivities
        .where((a) => a.isHabit && effectiveHabitFreq(a) == HabitFreq.daily)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    if (newIndex > oldIndex) newIndex--;
    final moved = habits.removeAt(oldIndex);
    habits.insert(newIndex, moved);
    for (int i = 0; i < habits.length; i++) habits[i].order = i;
    onChange();
  }

// Sommes d'habitudes par domaine (range de dates)
  Map<String, int> habitTotalsByDomain(DateTime start, DateTime end) {
    // Si on regarde "aujourd'hui" (ou ~1 jour), on aligne sur 24h glissantes
    final useSliding24h = end.difference(start).inHours <= 24;

    final DateTime s, e;
    if (useSliding24h) {
      e = DateTime.now();
      s = e.subtract(const Duration(hours: 24));
    } else {
      s = DateTime(start.year, start.month, start.day);
      e = DateTime(end.year, end.month, end.day);
    }

    final map = <String, int>{};
    for (final d in state.activeDomains) {
      int sum = 0;
      for (final a
          in state.activeActivities.where((a) => a.domainId == d.id && a.isHabit)) {
        sum += habitSumForRange(a.id, s, e);
      }
      map[d.id] = sum;
    }
    return map;
  }

  Session? stopActive({bool notify = true}) {
    final run = state.sessions.where((s) => s.endAt == null).toList();
    if (run.isEmpty) return null;

    // Fin de séance → le déroulé se referme (il se rejouera au prochain ▶).
    activeSessionTemplate = null;
    sessionStepDone.clear();

    final ended = run.last;
    ended.endAt = DateTime.now();
    onChange();
    checkTimeHits();
    if (notify) onUserStopped?.call(ended);

    return ended;
  }

  Future<(Session?, String?, int?)> stopActiveWithAdjustment() async {
    final session = stopActive();
    return (session, null, null);
  }

  Duration totalForDay(DateTime day, {String? domainId}) {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    return totalForRange(start, end, domainId: domainId);
  }

  Duration totalForRange(DateTime start, DateTime end, {String? domainId}) {
    bool inRange(Session s) {
      final e = s.endAt ?? DateTime.now();
      return s.startAt.isBefore(end) && e.isAfter(start);
    }

    bool inDomain(Session s) {
      if (domainId == null) return true;
      final act = state.activeActivities.firstWhere(
        (a) => a.id == s.activityId,
        orElse: () => Activity(domainId: '', name: 'deleted', habitTarget: 1),
      );
      return act.domainId == domainId;
    }

    return state.sessions.where(inRange).where(inDomain).fold(Duration.zero,
        (sum, s) {
      final st = s.startAt.isBefore(start) ? start : s.startAt;
      final en = (s.endAt ?? DateTime.now()).isAfter(end)
          ? end
          : (s.endAt ?? DateTime.now());
      if (!en.isAfter(st)) return sum;
      return sum + en.difference(st);
    });
  }

  Duration totalForRangeByActivity(
      String activityId, DateTime start, DateTime end) {
    Duration sum = Duration.zero;
    for (final s in state.sessions.where((s) => s.activityId == activityId)) {
      final e = s.endAt ?? DateTime.now();
      if (s.startAt.isBefore(end) && e.isAfter(start)) {
        final st = s.startAt.isBefore(start) ? start : s.startAt;
        final en = e.isAfter(end) ? end : e;
        if (en.isAfter(st)) sum += en.difference(st);
      }
    }
    return sum;
  }

  Map<String, Duration> timeTotalsByDomain(DateTime start, DateTime end) {
    final map = <String, Duration>{};
    for (final d in state.activeDomains) {
      map[d.id] = totalForRange(start, end, domainId: d.id);
    }
    return map;
  }

  /// Retourne {domainId: {ymd: minutes}} en un seul pass sur les sessions.
  Map<String, Map<String, int>> timeMinutesPerDomainPerDay(
      DateTime start, DateTime end) {
    final activityDomain = {
      for (final a in state.activeActivities) a.id: a.domainId
    };
    final result = <String, Map<String, int>>{};

    for (final s in state.sessions) {
      final sEnd = s.endAt ?? DateTime.now();
      if (s.startAt.isAfter(end) || sEnd.isBefore(start)) continue;

      final domainId = activityDomain[s.activityId] ?? '';
      if (domainId.isEmpty) continue;

      final clampedStart = s.startAt.isBefore(start) ? start : s.startAt;
      final clampedEnd = sEnd.isAfter(end) ? end : sEnd;
      if (!clampedEnd.isAfter(clampedStart)) continue;

      // Distribue les minutes jour par jour si la session chevauche minuit
      var cursor = DateTime(clampedStart.year, clampedStart.month, clampedStart.day);
      while (!cursor.isAfter(clampedEnd)) {
        final dayEnd = cursor.add(const Duration(days: 1));
        final segStart = cursor.isBefore(clampedStart) ? clampedStart : cursor;
        final segEnd = dayEnd.isAfter(clampedEnd) ? clampedEnd : dayEnd;
        final mins = segEnd.difference(segStart).inMinutes;
        if (mins > 0) {
          final ymd =
              '${cursor.year}${cursor.month.toString().padLeft(2, '0')}${cursor.day.toString().padLeft(2, '0')}';
          (result[domainId] ??= {})[ymd] =
              ((result[domainId]!)[ymd] ?? 0) + mins;
        }
        cursor = dayEnd;
      }
    }
    return result;
  }

  String habitSubText({
    required HabitFreq freq,
    required int dayDone,
    required int dayQuota,
    required int weekDone,
    required int weekTarget,
    required int monthDone,
    required int monthTarget,
    required bool swowTodayText,
  }) {
    switch (freq) {
      case HabitFreq.daily:
        return swowTodayText
            ? "Focus : $dayDone / $dayQuota"
            : "$dayDone / $dayQuota";
      case HabitFreq.weekly:
        return "7 j : $weekDone / $weekTarget";
      case HabitFreq.monthly:
        return "30 j : $monthDone / $monthTarget";
    }
  }

  // ---------- HABITUDES (type=habit) ----------
  int habitValueOn(String activityId, DateTime day) {
    final key = yyyymmdd(day);
    final hp = state.habitProgress
        .where((h) => h.activityId == activityId && h.yyyymmdd == key)
        .toList();
    return hp.isEmpty ? 0 : hp.first.value;
  }

  int habitSumForRange(String activityId, DateTime start, DateTime end) {
    // normalise les bornes sur minuit
    DateTime d = DateTime(start.year, start.month, start.day);
    final until = DateTime(end.year, end.month, end.day); // exclusif

    int sum = 0;
    while (d.isBefore(until)) {
      sum += habitValueOn(activityId, d);
      d = d.add(const Duration(days: 1));
    }
    return sum;
  }

  HabitAssocEvent? incHabitWithAssocEvent(
      String activityId, int delta, DateTime day) {
    final key = yyyymmdd(day);

    // --- MAJ compteur (par jour) ---
    final prevIdx = state.habitProgress.indexWhere(
      (h) => h.activityId == activityId && h.yyyymmdd == key,
    );

    if (prevIdx < 0) {
      state.habitProgress.add(
        HabitProgress(
          activityId: activityId,
          yyyymmdd: key,
          value: math.max(0, delta),
        ),
      );
    } else {
      final v = state.habitProgress[prevIdx].value + delta;
      state.habitProgress[prevIdx].value = v < 0 ? 0 : v;
    }


    HabitAssocEvent? assocEvent;

    // --- LOG hit + PIN (uniquement sur incrément) ---
    if (delta > 0) {
      // Toujours un +1 posé à la main (lanceur de routines, compteur) : il sonne comme incHabit.
      UiSounds.play(UiSound.plus);
      final running = runningActivity(); // activité en cours (peut être null)

      // log du contexte (30j) : une trace par unité, comme incHabit.
      final now = DateTime.now();
      for (var i = 0; i < delta; i++) {
        state.habitHits.add(HabitHit(
          habitId: activityId,
          ts: now.add(Duration(milliseconds: i)),
          contextActivityId: running?.id,
        ));
      }

      // pin au 1er clic si activité en cours
      if (running != null) {
        final pinned = state.habitPinnedActivity[activityId];

        if (pinned == null) {
          state.habitPinnedActivity[activityId] = running.id;
          assocEvent = HabitAssocEvent.pinned(activityId, running.id);
        } else if (pinned != running.id) {
          // on ne change pas automatiquement : on demande confirmation via UI
          assocEvent =
              HabitAssocEvent.changeSuggested(activityId, pinned, running.id);
        }
      }
    } else if (delta < 0) {
      // Décrément UNIFIÉ : le compteur ET les hits redescendent ensemble.
      _removeLatestHits(activityId, day, -delta);
    }

    onChange();
    return assocEvent;
  }

  String checklistPeriodKey(String habitId, DateTime day) {
    final act = state.activeActivities.firstWhere((a) => a.id == habitId);
    final d = DateTime(day.year, day.month, day.day);

    final freq = effectiveHabitFreq(act);
    switch (freq) {
      case HabitFreq.daily:
        return yyyymmdd(d);

      case HabitFreq.weekly:
        final monday =
            d.subtract(Duration(days: (d.weekday - DateTime.monday)));
        return 'W:${yyyymmdd(monday)}';

      case HabitFreq.monthly:
        final mm = d.month.toString().padLeft(2, '0');
        return 'M:${d.year}-$mm';
    }
  }

  Set<int> checklistDoneSet(String habitId, DateTime day) {
    final key = checklistPeriodKey(habitId, day);
    final list = state.habitChecklistDone[habitId]?[key] ?? const <int>[];
    return list.toSet();
  }

  void toggleChecklistItem(String habitId, DateTime day, int index) {
    final key = checklistPeriodKey(habitId, day);

    final byPeriod = state.habitChecklistDone.putIfAbsent(
      habitId,
      () => <String, List<int>>{},
    );

    final cur = (byPeriod[key] ?? <int>[]).toSet();
    if (cur.contains(index)) {
      cur.remove(index);
    } else {
      cur.add(index);
    }

    byPeriod[key] = cur.toList()..sort();
    onChange();
  }

  void removeChecklistItemAndFixDone(
      String habitId, DateTime day, int removeIndex) {
    // 1) supprime le texte (template)
    removeChecklistItem(habitId, removeIndex);

    // 2) fixe les coches (progress)
    final key = checklistPeriodKey(habitId, day);
    final byPeriod = state.habitChecklistDone[habitId];
    if (byPeriod == null) {
      onChange();
      return;
    }

    final cur = (byPeriod[key] ?? <int>[]).toSet();

    final next = <int>{};
    for (final i in cur) {
      if (i == removeIndex) continue; // coche supprimée
      if (i > removeIndex)
        next.add(i - 1); // shift
      else
        next.add(i);
    }

    byPeriod[key] = next.toList()..sort();
    onChange();
  }

  void clearChecklistForPeriod(String habitId, DateTime day) {
    final key = checklistPeriodKey(habitId, day);
    final byPeriod = state.habitChecklistDone[habitId];
    if (byPeriod == null) return;
    byPeriod.remove(key);
    onChange();
  }

  /// Retire les [count] hits les plus récents de [activityId] sur la journée
  /// VÉCUE de [day] (un hit nocturne < 5 h appartient à la veille, comme
  /// partout). Local + Firestore : le merge par union ressusciterait un hit
  /// seulement retiré du local — c'est ce qui rendait le bouton − « sans
  /// effet » sur tous les affichages (12/7, heatmaps…), qui comptent les
  /// hits et non le compteur habitProgress.
  void _removeLatestHits(String activityId, DateTime day, int count) {
    final key = yyyymmdd(day);
    for (var i = 0; i < count; i++) {
      HabitHit? last;
      for (final h in state.habitHits) {
        if (h.habitId != activityId) continue;
        if (livedYmd(h.ts, dayStartMin) != key) continue;
        if (last == null || h.ts.isAfter(last.ts)) last = h;
      }
      if (last == null) return;
      state.habitHits.remove(last);
      final s = sync;
      if (s != null) unawaited(s.hardDelete('habitHits', last.id));
    }
  }

  // ── Élan (lot 2 badges, 2026-10) ───────────────────────────────────────────
  /// Créneaux d'élan passés d'un « × » (jamais redemandés dans la session) :
  /// « ymd:bucket ». En mémoire seulement : au prochain lancement la question
  /// peut revenir, sans conséquence.
  final Set<String> elanSkipped = {};

  /// Pointe l'état : un seul par (jour, créneau) pour l'élan, par bloc pour
  /// l'effort, par jour pour l'humeur — le nouveau remplace l'ancien.
  // ── Modes et coups (lot 0, 2026-10) ────────────────────────────────────────
  /// Domaines en veille (`data/meta.restDomains`, flux meta) et fenêtre de
  /// budget des minimums (7 | 14 j).
  Map<String, String> restDomains = const {};
  /// Historique des veilles (`data/meta.restPeriods`) : gèle les séries.
  List<RestPeriod> restPeriods = const [];
  int budgetWindowDays = 7;

  /// Finances, 100 % manuel (`data/meta.finances`, `utils/finances.dart`, 2026-11-02).
  Finances finances = const Finances();

  /// La routine « Suivre mon budget » : carte `budget` du catalogue, sinon par le nom.
  Activity? get budgetRoutine {
    final rs = state.activities.where((a) => !a.deleted && a.isHabit).toList();
    return rs.where((a) => a.catalogId == 'budget').firstOrNull ?? rs.where((a) => isBudgetRoutineName(a.name)).firstOrNull;
  }

  /// La routine « Planifier ma journée » (carte `planifier-journee`, sinon le nom) et « Boire de l'eau ».
  Activity? get planRoutine => planRoutineOf(state.activities);
  Activity? get waterRoutine => waterRoutineOf(state.activities);

  /// Journée posée dans l'écran de planification : la routine « Planifier ma
  /// journée » prend son +1 du jour vécu si elle ne l'a pas (une seule fois).
  bool countPlannedDay() {
    final r = planRoutine;
    if (r == null) return false;
    final start = livedDayStart(DateTime.now(), dayStartMin);
    if (state.habitHits.any((h) => h.habitId == r.id && !h.ts.isBefore(start))) return false;
    incHabit(r.id, 1, livedToday);
    return true;
  }

  String _newFinanceId() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${math.Random().nextInt(1 << 20).toRadixString(36)}';

  /// Un jour suivi coche une fois la routine « Suivre mon budget » de ce
  /// jour-là (aujourd'hui ou hier), jamais deux.
  void _countTrackedDay(String ymd) {
    final r = budgetRoutine;
    if (r == null) return;
    final day = DateTime.parse(ymd);
    final start = DateTime(day.year, day.month, day.day).add(Duration(minutes: dayStartMin));
    final end = start.add(const Duration(days: 1));
    final has = state.habitHits.any((h) => h.habitId == r.id && !h.ts.isBefore(start) && h.ts.isBefore(end));
    if (has) return;
    if (ymd == livedTodayYmd) {
      incHabit(r.id, 1, livedToday);
      return;
    }
    // Hier : la coche est posée dans la journée vécue d'hier (22 h).
    final key = yyyymmdd(day);
    final i = state.habitProgress.indexWhere((h) => h.activityId == r.id && h.yyyymmdd == key);
    if (i < 0) {
      state.habitProgress.add(HabitProgress(activityId: r.id, yyyymmdd: key, value: 1));
    } else {
      state.habitProgress[i].value += 1;
    }
    final ts = DateTime(day.year, day.month, day.day, 22);
    state.habitHits.add(HabitHit(habitId: r.id, ts: ts.isBefore(start) ? start : ts));
    onChange();
  }

  /// Finances relues depuis le serveur (un ticket enregistré par Claude…) :
  /// un jour devenu suivi (aujourd'hui ou hier) coche aussi la routine.
  void onFinancesFromServer(Finances next) {
    final before = trackedDays(finances);
    finances = next;
    final today = livedTodayYmd;
    for (final d in [today, prevYmd(today)]) {
      if (!before.contains(d) && isTracked(next, d)) _countTrackedDay(d);
    }
  }

  /// Note une dépense (aujourd'hui par défaut, ou hier) ; renvoie son id, null si refusée.
  Future<String?> logExpense({required int amount, required String envelopeId, String? note, String? ymd, String? domainId, String? projectId, List<String> items = const [], Map<String, int> byAisle = const {}}) async {
    final day = ymd ?? livedTodayYmd;
    if (amount <= 0 || !canLogOn(day, livedTodayYmd)) return null;
    final x = Expense(id: _newFinanceId(), ymd: day, amount: amount, envelopeId: envelopeId, note: note?.trim(), domainId: domainId, projectId: projectId, items: items, at: DateTime.now().millisecondsSinceEpoch, byAisle: byAisle);
    final wasNothing = finances.nothing.contains(day);
    finances = finances.copyWith(
      expenses: {...finances.expenses, x.id: x},
      nothing: wasNothing ? ({...finances.nothing}..remove(day)) : null,
    );
    _countTrackedDay(day);
    onChange();
    await sync?.setFinanceExpense(x.id, x.toJson());
    if (wasNothing) await sync?.setFinanceFields({'nothing': finances.nothing.toList()..sort()});
    return x.id;
  }

  /// Corrige une dépense déjà notée (même id, heure de saisie gardée) ; le jour reste aujourd'hui ou hier.
  Future<bool> updateExpense(Expense x) async {
    final old = finances.expenses[x.id];
    if (old == null || x.amount <= 0) return false;
    if (x.ymd != old.ymd && !canLogOn(x.ymd, livedTodayYmd)) return false;
    final y = Expense(
        id: x.id, ymd: x.ymd, amount: x.amount, envelopeId: x.envelopeId, note: x.note?.trim(), domainId: x.domainId, projectId: x.projectId, items: old.items, at: old.at, byAisle: old.byAisle, receiptId: old.receiptId);
    finances = finances.copyWith(expenses: {...finances.expenses, y.id: y});
    if (y.ymd != old.ymd) _countTrackedDay(y.ymd);
    onChange();
    await sync?.setFinanceExpense(y.id, y.toJson());
    return true;
  }

  /// « Pas encore dans le solde » : une dépense notée avant le solde recopié du même jour passe après lui, donc est retranchée.
  Future<void> expenseAfterBalance(String id) async {
    final x = finances.expenses[id];
    final balance = x == null ? null : finances.checks[x.ymd];
    if (x == null || balance == null) return;
    var cAt = finances.checksAt[x.ymd];
    if (cAt == null) {
      // Ancien solde sans heure (bug user 2026-11-03 : le lien ne faisait rien) :
      // on l'horodate juste avant cette dépense, qui passe ainsi après lui.
      cAt = (x.at ?? 1) - 1;
      finances = finances.copyWith(checksAt: {...finances.checksAt, x.ymd: cAt});
      await sync?.setFinanceCheck(x.ymd, balance, at: cAt);
    }
    final y = Expense(
        id: x.id, ymd: x.ymd, amount: x.amount, envelopeId: x.envelopeId, note: x.note, domainId: x.domainId, projectId: x.projectId, items: x.items, at: cAt + 1, byAisle: x.byAisle, receiptId: x.receiptId);
    finances = finances.copyWith(expenses: {...finances.expenses, y.id: y});
    onChange();
    await sync?.setFinanceExpense(y.id, y.toJson());
  }

  /// Change le domaine d'un article d'un ticket : le ticket est réécrit et ses
  /// dépenses recalculées (anciennes retirées, nouvelles `<ticket>-<n>`).
  Future<void> setReceiptLineDomain(String receiptId, int index, String? domainId) async {
    final r = finances.receipts[receiptId];
    if (r == null) return;
    final next = withReceiptLineDomain(r, index, domainId);
    final old = expensesOfReceipt(finances, receiptId);
    final fresh = receiptExpenses(next);
    final exp = {...finances.expenses}..removeWhere((_, x) => x.receiptId == receiptId);
    exp.addAll(fresh);
    finances = finances.copyWith(receipts: {...finances.receipts, receiptId: next}, expenses: exp);
    onChange();
    await sync?.setFinanceReceipt(receiptId, next.toJson());
    for (final x in old) {
      if (!fresh.containsKey(x.id)) await sync?.setFinanceExpense(x.id, null);
    }
    for (final x in fresh.values) {
      await sync?.setFinanceExpense(x.id, x.toJson());
    }
  }

  /// Remet une dépense retirée (« Annuler »), avec son id, son domaine et son heure.
  Future<void> restoreExpense(Expense x) async {
    finances = finances.copyWith(expenses: {...finances.expenses, x.id: x});
    onChange();
    await sync?.setFinanceExpense(x.id, x.toJson());
  }

  Future<void> removeExpense(String id) async {
    if (!finances.expenses.containsKey(id)) return;
    finances = finances.copyWith(expenses: {...finances.expenses}..remove(id));
    onChange();
    await sync?.setFinanceExpense(id, null);
  }

  /// « Rien dépensé » ce jour-là (aujourd'hui ou hier) ; [on] false le retire.
  Future<void> setNothingSpent(String ymd, bool on) async {
    if (on && !canLogOn(ymd, livedTodayYmd)) return;
    final next = {...finances.nothing};
    on ? next.add(ymd) : next.remove(ymd);
    finances = finances.copyWith(nothing: next);
    if (on) _countTrackedDay(ymd);
    onChange();
    await sync?.setFinanceFields({'nothing': next.toList()..sort()});
  }

  Future<void> saveEnvelopes(List<Envelope> list) async {
    finances = finances.copyWith(envelopes: list);
    onChange();
    await sync?.setFinanceFields({'envelopes': [for (final e in list) e.toJson()]});
  }

  Future<void> saveRecurring(List<Recurring> list) async {
    finances = finances.copyWith(recurring: list);
    onChange();
    await sync?.setFinanceFields({'recurring': [for (final r in list) r.toJson()]});
  }

  /// Coche un fixe ou un revenu comme passé ce mois-ci ([amount] null = le décocher).
  Future<void> setPaid(String recurringId, int? amount) async {
    final today = livedTodayYmd;
    final month = monthOf(today);
    final m = {...?finances.paid[month]};
    amount == null ? m.remove(recurringId) : m[recurringId] = Paid(amount, today, at: DateTime.now().millisecondsSinceEpoch);
    finances = finances.copyWith(paid: {...finances.paid, month: m});
    onChange();
    await sync?.setFinancePaid(month, recurringId, amount == null ? null : m[recurringId]!.toJson());
  }

  /// Liberté (2026-11-04, `utils/freedom.dart`) : les choses qu'on veut arrêter ou réduire, chacune à part
  /// (`data/meta.freedoms.<id>`).
  Map<String, Freedom> freedoms = const {};

  /// Modules allumés (`data/meta.modules`, 2026-11-16, `utils/modules.dart`). Absent = tout allumé.
  ModuleSettings modules = ModuleSettings.everything;

  bool moduleOn(AppModule m) => modules.isOn(m);

  Future<void> setModule(AppModule m, bool on) async {
    modules = withModule(modules, m, on);
    final clear = on && journey.pending == m;
    if (clear) journey = ModuleJourney(since: journey.since, lastProposed: journey.lastProposed, declined: journey.declined);
    onChange();
    await sync?.setMetaFields({'modules': {...modules.toJson(), if (clear) 'pending': null, if (clear) 'pendingBy': null}});
  }

  /// Les étapes de l'ANCIEN Miracle Morning (`utils/miracle_morning.dart`), null = jamais réglé. Depuis le
  /// 2026-11-21 le Miracle Morning est un moment de la journée déroulé par le Sniper : ces étapes ne servent
  /// plus qu'au passage ([runMiraclePassage]), fait une fois ([miracleMigrated], `data/meta.miracleMigrated`).
  MiracleMorning? miracleMorning;
  bool miracleMigrated = false;

  /// Le passage reste à faire : des étapes réglées, jamais passées en routines du moment.
  bool get miraclePassageDue => metaLoaded && !miracleMigrated && (miracleMorning?.steps.isNotEmpty ?? false);

  /// Le passage tel qu'il se ferait, étape par étape.
  List<PassageLine> get miraclePassageLines => miraclePassage(miracleMorning ?? const MiracleMorning([]), state.activeActivities);

  /// La fin du moment Miracle Morning après le passage : celle déjà réglée, sinon le temps des étapes.
  int get miraclePassageEnd =>
      moments.where((m) => m.key == kMomentMiracle).firstOrNull?.endMin ??
      withMiracleWindow(momentWindows, dayStartMin: dayStartMin, endMin: miracleEndFor(miracleMorning ?? const MiracleMorning([]), dayStartMin))[kMomentMiracle]?.$2 ??
      dayStartMin + 60;

  /// Fait le passage : le moment s'allume, les routines des étapes y passent dans leur ordre, les étapes libres
  /// gardées deviennent des routines. [dropped] = étapes libres à ne pas garder. Rien n'est effacé.
  Future<void> runMiraclePassage({Set<String> dropped = const {}}) async {
    final lines = miraclePassageLines;
    final used = <String, int>{};
    for (final l in lines) {
      if (l.routine case final a?) used[a.domainId] = (used[a.domainId] ?? 0) + 1;
    }
    final domain = used.isEmpty
        ? state.activeDomains.firstOrNull?.id
        : (used.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    final r = applyMiraclePassage(lines, dropped: dropped, domainId: domain ?? '');
    if (domain != null) state.activities.addAll(r.created);
    final lit = moments.any((m) => m.key == kMomentMiracle);
    if (!lit) {
      momentWindows = withMiracleWindow(momentWindows, dayStartMin: dayStartMin, endMin: miracleEndFor(miracleMorning ?? const MiracleMorning([]), dayStartMin));
    }
    miracleMigrated = true;
    onChange();
    if (!lit) await sync?.saveMomentWindows(momentWindows);
    await sync?.setMetaFields({'miracleMigrated': true});
  }

  /// Le parcours (lot 3) : la proposition en attente, les refus, le début (`data/meta.modules`).
  ModuleJourney journey = const ModuleJourney();

  /// Pose la proposition du jour (une seule fois : elle reste jusqu'à sa réponse).
  Future<void> proposeModule(AppModule m) async {
    if (journey.pending == m) return;
    final today = livedTodayYmd;
    journey = ModuleJourney(since: journey.since, pending: m, lastProposed: today, declined: journey.declined);
    onChange();
    await sync?.setMetaFields({'modules': {'pending': moduleInfo(m).key, 'lastProposed': today}});
  }

  /// « Repartir comme un débutant » (lot 4) : le cœur seul, le parcours à zéro, rien n'est effacé.
  Future<void> restartAsBeginner() async {
    final json = beginnerModules(modules, livedTodayYmd);
    modules = parseModules(json);
    journey = ModuleJourney.from(json);
    onChange();
    await sync?.replaceMetaField('modules', json);
  }

  /// « Retrouver mon app complète » : les modules d'avant le redémarrage.
  Future<void> restoreFullApp() async {
    final json = restoredModules(journey);
    modules = parseModules(json);
    journey = const ModuleJourney();
    onChange();
    await sync?.replaceMetaField('modules', json);
  }

  /// « Plus tard » (reproposé dans 30 jours) ou « Pas pour moi » (plus jamais).
  Future<void> declineModule(AppModule m, {bool never = false}) async {
    final v = never ? 'never' : 'later:${laterUntil(livedTodayYmd)}';
    journey = ModuleJourney(since: journey.since, lastProposed: journey.lastProposed, declined: {...journey.declined, m: v});
    onChange();
    await sync?.setMetaFields({'modules': {'pending': null, 'pendingBy': null, 'declined': {moduleInfo(m).key: v}}});
  }

  /// Cartes Liberté masquées de l'album (`data/meta.freedomCardsHidden`) : elles sortent alors du total et de Collectionneur.
  bool freedomCardsHidden = false;

  Future<void> setFreedomCardsHidden(bool hidden) async {
    freedomCardsHidden = hidden;
    onChange();
    await sync?.setMetaFields({'freedomCardsHidden': hidden});
  }

  Freedom freedomOf(String id) => freedoms[id] ?? const Freedom();
  List<String> get freedomIds => activeFreedomIds(freedoms);

  void _putFreedom(String id, Freedom f) {
    freedoms = {...freedoms, id: f};
    onChange();
  }

  Future<void> saveFreedomPlan(String id, FreedomPlan? plan) async {
    final f = freedomOf(id);
    _putFreedom(id, plan == null ? f.copyWith(clearPlan: true) : f.copyWith(plan: plan));
    await sync?.setFreedomPlan(id, plan?.toJson());
  }

  /// Note une envie (passée ou non) ; une envie non passée n'est pas un écart à elle seule.
  Future<void> logUrge(String id, FreedomUrge u) async {
    final f = freedomOf(id);
    _putFreedom(id, f.copyWith(urges: {...f.urges, u.id: u}));
    await sync?.setFreedomUrge(id, u.id, u.toJson());
  }

  /// Note un écart (arrêter) ou une consommation (réduire).
  Future<void> logSlip(String id, FreedomSlip s) async {
    final f = freedomOf(id);
    _putFreedom(id, f.copyWith(slips: {...f.slips, s.id: s}));
    await sync?.setFreedomSlip(id, s.id, s.toJson());
  }

  Future<void> removeSlip(String id, String slipId) async {
    final f = freedomOf(id);
    _putFreedom(id, f.copyWith(slips: {...f.slips}..remove(slipId)));
    await sync?.setFreedomSlip(id, slipId, null);
  }

  /// Séances de muscu (2026-11-04, `utils/workouts.dart`) : exercices et séances types (`data/meta.gym`) et
  /// séances faites (`workouts`, relues en direct par le flux de main.dart).
  Gym gym = const Gym();
  List<Workout> workouts = const [];

  /// Crée ou met à jour un exercice. Un nom déjà connu (sans accents ni casse) réutilise l'exercice existant.
  Future<Exercise> saveExercise(Exercise e) async {
    final known = gym.exercises.containsKey(e.id) ? null : exerciseByName(gym, e.name);
    final x = known == null ? e : known.copyWith(gear: e.gear, kind: e.kind, restSec: e.restSec, stepKg: e.stepKg);
    gym = gym.copyWith(exercises: {...gym.exercises, x.id: x});
    onChange();
    await sync?.setGymExercise(x.id, x.toJson());
    return x;
  }

  /// Repos retenu pour un exercice (« Garder 1 min 45 pour cet exercice »).
  Future<void> setExerciseRest(String exerciseId, int restSec) async {
    final e = gym.exercises[exerciseId];
    if (e == null) return;
    await saveExercise(e.copyWith(restSec: restSec.clamp(5, 900)));
  }

  Future<void> saveWorkoutTemplate(WorkoutTemplate t) async {
    gym = gym.copyWith(templates: {...gym.templates, t.id: t});
    onChange();
    await sync?.setGymTemplate(t.id, t.toJson());
  }

  /// Retrait doux : la séance type disparaît des listes, l'historique la garde.
  Future<void> removeWorkoutTemplate(String id) async {
    final t = gym.templates[id];
    if (t == null) return;
    await saveWorkoutTemplate(t.copyWith(deleted: true));
  }

  /// Enregistre (ou réécrit) une séance faite.
  Future<void> saveWorkout(Workout w) async {
    workouts = [...workouts.where((x) => x.id != w.id), w];
    onChange();
    await sync?.saveWorkout(w.toJson());
  }

  /// Courses générales (`data/meta.groceries`, `utils/groceries.dart`, 2026-11-02).
  Groceries groceries = const Groceries();

  /// Dernier domaine choisi pour une ligne à la main (proposé à la suivante).
  String? get lastGroceryDomainId {
    final list = groceries.items.values.where((x) => x.domainId != null).toList();
    return list.isEmpty ? null : list.reduce((a, b) => a.id.compareTo(b.id) >= 0 ? a : b).domainId;
  }

  void _rememberGrocery(GroceryItem x) {
    final key = normLabel(x.label);
    if (key.isEmpty) return;
    final m = (groceries.memory[key] ?? const GroceryMemory()).merge(domainId: x.domainId, projectId: x.projectId, store: x.store, aisle: x.aisle);
    groceries = groceries.copyWith(memory: {...groceries.memory, key: m});
    sync?.setGroceryMemory({key: m.toJson()});
  }

  /// Ajoute une ligne ; un mot déjà sur la liste (hors panier) n'est pas doublé.
  Future<GroceryItem> addGrocery({required String label, String qty = '', String? domainId, String? projectId, String? store, String source = 'hand', String? aisle}) async {
    final key = normLabel(label);
    for (final x in groceries.items.values) {
      if (normLabel(x.label) == key && !x.inBasket) return x;
    }
    final guess = guessFor(groceries, label, lastDomainId: lastGroceryDomainId);
    final x = GroceryItem(
      id: _newFinanceId(),
      label: label.trim(),
      qty: qty.trim(),
      domainId: domainId ?? guess.domainId,
      projectId: projectId ?? guess.projectId,
      store: store ?? guess.store ?? kMenuStore,
      source: source,
      aisle: aisle ?? aisleFor(groceries, label),
    );
    groceries = groceries.copyWith(items: {...groceries.items, x.id: x});
    _rememberGrocery(x);
    onChange();
    await sync?.setGroceryItem(x.id, x.toJson());
    return x;
  }

  Future<void> updateGrocery(GroceryItem x) async {
    groceries = groceries.copyWith(items: {...groceries.items, x.id: x});
    _rememberGrocery(x);
    onChange();
    await sync?.setGroceryItem(x.id, x.toJson());
  }

  Future<void> removeGrocery(String id) async {
    if (!groceries.items.containsKey(id)) return;
    groceries = groceries.copyWith(items: {...groceries.items}..remove(id));
    onChange();
    await sync?.setGroceryItem(id, null);
  }

  Future<void> setGroceryInBasket(String id, bool inBasket) async {
    final x = groceries.items[id];
    if (x == null) return;
    final y = x.copyWith(inBasket: inBasket);
    groceries = groceries.copyWith(items: {...groceries.items, id: y});
    onChange();
    await sync?.setGroceryItem(id, y.toJson());
  }

  /// Retire un ingrédient du menu de la liste pour cette semaine (le plat ne change pas).
  Future<void> skipMenuLine(String monday, String key, {bool skip = true}) async {
    final set = {...?groceries.skippedMenu[monday]};
    skip ? set.add(key) : set.remove(key);
    groceries = groceries.copyWith(skippedMenu: {...groceries.skippedMenu, monday: set});
    onChange();
    await sync?.setGroceriesFields({
      'skipped': {monday: set.toList()..sort()}
    });
  }

  /// Un ingrédient du menu devient une ligne libre de la liste (qu'on modifie,
  /// retire, met au panier comme les autres) ; il quitte la partie « menu » de
  /// la semaine. Renvoie la nouvelle ligne.
  Future<GroceryItem> detachMenuRow(GroceryRow r, String monday) async {
    final x = await addGrocery(label: r.label, qty: r.qty, domainId: r.domainId, projectId: r.projectId, store: r.store, source: 'menu', aisle: r.aisle);
    if (r.inBasket && !x.inBasket) await setGroceryInBasket(x.id, true);
    if (r.menuKey != null) await skipMenuLine(monday, r.menuKey!);
    return groceries.items[x.id] ?? x;
  }

  /// « J'en ai déjà » : le produit passe « J'en ai » au placard et quitte la liste.
  Future<void> alreadyHave(GroceryRow r, String monday) async {
    await setPantryState(r.label, PantryState.have, aisle: r.aisle);
    if (r.itemId != null) await removeGrocery(r.itemId!);
  }

  /// Ligne proposée par le placard mise dans le panier : elle devient une
  /// ligne de la liste (pour passer en caisse avec le reste).
  Future<void> basketPantryRow(GroceryRow r) async {
    final x = await addGrocery(label: r.label, domainId: r.domainId, projectId: r.projectId, store: r.store, source: 'pantry', aisle: r.aisle);
    await setGroceryInBasket(x.id, true);
  }

  Future<void> addGroceryStore(String name) async {
    final n = name.trim();
    if (n.isEmpty || groceries.stores.contains(n)) return;
    groceries = groceries.copyWith(stores: [...groceries.stores, n]);
    onChange();
    await sync?.setGroceryStores(groceries.stores);
  }

  // ── Mes placards (`utils/pantry.dart`, 2026-11-03) ──

  Future<void> _savePantry(Iterable<String> keys) async {
    await sync?.setPantryItems({for (final k in keys) k: groceries.pantry[k]?.toJson()});
  }

  /// Pose l'état d'un produit (J'en ai · Bientôt fini · Plus rien) ; le crée au besoin.
  Future<void> setPantryState(String label, PantryState state, {String? aisle}) async {
    groceries = withPantryState(groceries, label, state, aisle: aisle);
    onChange();
    await _savePantry([normLabel(label)]);
  }

  Future<void> updatePantryItem(PantryItem p) async {
    groceries = groceries.copyWith(pantry: {...groceries.pantry, p.key: p});
    final m = (groceries.memory[p.key] ?? const GroceryMemory()).merge(aisle: p.aisle);
    groceries = groceries.copyWith(memory: {...groceries.memory, p.key: m});
    onChange();
    await _savePantry([p.key]);
    await sync?.setGroceryMemory({p.key: m.toJson()});
  }

  Future<void> removePantryItem(String key) async {
    if (!groceries.pantry.containsKey(key)) return;
    groceries = groceries.copyWith(pantry: {...groceries.pantry}..remove(key));
    onChange();
    await sync?.setPantryItems({key: null});
  }

  /// Repas en 3 familles : retient la famille d'un produit pour son mot
  /// (vide = revenir à l'automatique, `utils/meal_families.dart`).
  Future<void> setFoodFamilies(String label, List<String> fams) async {
    final next = withFamilies(groceries, label, fams);
    final k = normLabel(label);
    if (k.isEmpty) return;
    groceries = next;
    onChange();
    await sync?.setFoodFamily(k, next.families[k]);
  }

  Future<void> _saveAisleChange(Groceries next) async {
    groceries = next;
    onChange();
    await sync?.setGroceriesFields({
      'aisles': next.aisles,
      'pantry': {for (final p in next.pantry.values) p.key: p.toJson()},
      'items': {for (final x in next.items.values) x.id: x.toJson()},
      'memory': next.memory.map((k, v) => MapEntry(k, v.toJson())),
    });
  }

  Future<void> addAisle(String name) => _saveAisleChange(withAisleAdded(groceries, name));
  Future<void> renameAisle(String from, String to) => _saveAisleChange(withAisleRenamed(groceries, from, to));
  Future<void> removeAisle(String name) => _saveAisleChange(withAisleRemoved(groceries, name));

  /// Passage en caisse : une dépense par part (domaine, projet) dans
  /// l'enveloppe Courses, les lignes à la main achetées quittent la liste,
  /// chaque mot retient son prix. Renvoie les ids des dépenses.
  Future<List<String>> checkoutGroceries({required List<CheckoutLine> lines, required List<TicketShare> shares, String? store, String? monday}) async {
    final env = finances.envelopeOf('courses')?.id ?? finances.envelopes.first.id;
    final ids = <String>[];
    final prices = learnedPrices(lines, shares, groceries.memory);
    for (final sh in shares) {
      if (sh.amount <= 0) continue;
      final id = await logExpense(
        amount: sh.amount,
        envelopeId: env,
        note: store == null ? 'Courses' : 'Courses · $store',
        domainId: sh.domainId,
        projectId: sh.projectId,
        items: sh.labels,
        byAisle: aisleSplit(sh.amount, sh.labels, prices, groceries),
      );
      if (id != null) ids.add(id);
    }
    final mem = {...groceries.memory};
    for (final e in prices.entries) {
      mem[e.key] = (mem[e.key] ?? const GroceryMemory()).merge(price: e.value);
    }
    final bought = {for (final l in lines) if (l.itemId != null) l.itemId!};
    final menuKeys = {for (final l in lines) if (l.menuKey != null) l.menuKey!};
    final boughtMenu = {...groceries.boughtMenu};
    if (monday != null && menuKeys.isNotEmpty) boughtMenu[monday] = {...?boughtMenu[monday], ...menuKeys};
    groceries = groceries.copyWith(memory: mem, boughtMenu: boughtMenu, items: {...groceries.items}..removeWhere((k, _) => bought.contains(k)));
    // Mes placards : ce qui vient d'être acheté passe « J'en ai ».
    final aisles = {for (final l in lines) normLabel(l.label): aisleFor(groceries, l.label)};
    groceries = afterPurchase(groceries, lines.map((l) => l.label), livedTodayYmd, aisles: aisles);
    onChange();
    await sync?.setPantryItems({for (final k in aisles.keys) if (groceries.pantry[k] != null) k: groceries.pantry[k]!.toJson()});
    await sync?.setGroceryMemory({for (final k in prices.keys) k: mem[k]!.toJson()});
    if (monday != null && menuKeys.isNotEmpty) await sync?.setGroceryBought(monday, boughtMenu[monday]!.toList()..sort());
    for (final id in bought) {
      await sync?.setGroceryItem(id, null);
    }
    return ids;
  }

  /// Le solde recopié lors du point de la semaine (aujourd'hui).
  Future<void> recordBalance(int cents) async {
    final today = livedTodayYmd;
    final at = DateTime.now().millisecondsSinceEpoch;
    finances = finances.copyWith(checks: {...finances.checks, today: cents}, checksAt: {...finances.checksAt, today: at});
    onChange();
    await sync?.setFinanceCheck(today, cents, at: at);
  }

  /// Une rentrée ponctuelle (facture encaissée…), n'importe quel jour passé.
  Future<String?> addIncome({required int amount, String? ymd, String? from, String? domainId, String? projectId, String? clientId}) async {
    final day = ymd ?? livedTodayYmd;
    if (amount <= 0 || day.compareTo(livedTodayYmd) > 0) return null;
    final x = Income(id: _newFinanceId(), ymd: day, amount: amount, from: from?.trim(), domainId: domainId, projectId: projectId, at: DateTime.now().millisecondsSinceEpoch, clientId: clientId);
    finances = finances.copyWith(incomes: {...finances.incomes, x.id: x});
    onChange();
    await sync?.setFinanceIncome(x.id, x.toJson());
    return x.id;
  }

  Future<void> removeIncome(String id) async {
    if (!finances.incomes.containsKey(id)) return;
    finances = finances.copyWith(incomes: {...finances.incomes}..remove(id));
    onChange();
    await sync?.setFinanceIncome(id, null);
  }

  /// Remet une rentrée retirée (« Annuler »), avec son id d'origine.
  Future<void> restoreIncome(Income x) async {
    finances = finances.copyWith(incomes: {...finances.incomes, x.id: x});
    onChange();
    await sync?.setFinanceIncome(x.id, x.toJson());
  }

  /// Gels d'une activité ou d'une routine (`data/meta.freezes`, 2026-11-02).
  List<RestPeriod> freezes = const [];

  /// Jours gelés d'une activité ou routine : veille de son domaine ∪ ses gels propres.
  Set<String> frozenOf(String activityId) {
    final a = state.activities.where((x) => x.id == activityId).firstOrNull;
    if (a == null) return const {};
    final own = frozenDaysOfActivity(activityId, freezes, livedTodayYmd);
    final dom = frozenDaysOf(a.domainId, restPeriods, restDomains, livedTodayYmd);
    final hard = hardDaysUpTo(hardDays, livedTodayYmd);
    final mini = minimumFrozenDaysOf(activityId, minimumPeriods, livedTodayYmd, routine: a.isHabit);
    if (own.isEmpty && hard.isEmpty && mini.isEmpty) return dom;
    return {...dom, ...own, ...hard, ...mini};
  }

  /// Le minimum (`data/meta.minimumPeriods`, 2026-11-06) : périodes difficiles, routines gardées, les autres gelées.
  List<MinimumPeriod> minimumPeriods = const [];

  MinimumPeriod? get minimumNow => currentMinimum(minimumPeriods, livedTodayYmd);

  Future<void> _saveMinimum() async {
    onChange();
    await sync?.setMetaFields({'minimumPeriods': minimumPeriodsToJson(minimumPeriods)});
  }

  /// Passe au minimum avec [keep] ; [fromYesterday] = la période prend hier avec elle (séries cassées hier gelées).
  Future<void> startMinimum(List<String> keep, {bool fromYesterday = false}) async {
    final from = fromYesterday && !yesterdayIsHard ? livedYesterdayYmd : livedTodayYmd;
    minimumPeriods = withMinimumStarted(minimumPeriods, from, keep, livedTodayYmd);
    await _saveMinimum();
  }

  Future<void> endMinimum() async {
    minimumPeriods = withMinimumEnded(minimumPeriods, livedTodayYmd);
    await _saveMinimum();
  }

  /// La remontée en cours (lot 3), sinon null.
  MinimumPeriod? get climbNow => currentClimb(minimumPeriods);

  /// « Ça va mieux » pas à pas : la période s'arrête hier, les séries gelées attendent d'être ravivées une à une.
  Future<void> startClimb() async {
    minimumPeriods = withClimbStarted(minimumPeriods, livedTodayYmd);
    await _saveMinimum();
  }

  /// Ravive [ids] : elles comptent de nouveau dès aujourd'hui.
  Future<void> reviveRoutines(Iterable<String> ids) async {
    final all = [for (final a in state.activeActivities) if (a.isHabit && a.habitFreq == HabitFreq.daily) a.id];
    minimumPeriods = withRevived(minimumPeriods, ids, all, livedTodayYmd);
    await _saveMinimum();
  }

  Future<void> extendMinimum() async {
    minimumPeriods = withMinimumExtended(minimumPeriods, livedTodayYmd);
    await _saveMinimum();
  }

  Future<void> setMinimumKeep(List<String> keep) async {
    minimumPeriods = withMinimumKeep(minimumPeriods, livedTodayYmd, keep);
    await _saveMinimum();
  }

  /// Journées difficiles déclarées (`data/meta.hardDays`, 2026-11-06) : toutes les séries y sont gelées.
  List<String> hardDays = const [];

  /// Hier, la journée vécue d'avant (`YYYY-MM-DD`).
  String get livedYesterdayYmd => ymdOf(livedDate(DateTime.now(), dayStartMin).subtract(const Duration(days: 1)));

  bool get yesterdayIsHard => hardDays.contains(livedYesterdayYmd);
  bool get canDeclareYesterdayHard => canDeclareHardDay(hardDays, livedYesterdayYmd);
  /// Dernière journée difficile avant hier, sinon null (pour dire quand elle redevient possible).
  String? get lastHardDay => lastHardDayBefore(hardDays, livedYesterdayYmd);

  Future<void> declareYesterdayHard() async {
    hardDays = withHardDay(hardDays, livedYesterdayYmd);
    onChange();
    await sync?.setMetaFields({'hardDays': hardDays});
  }

  Future<void> cancelYesterdayHard() async {
    hardDays = withoutHardDay(hardDays, livedYesterdayYmd);
    onChange();
    await sync?.setMetaFields({'hardDays': hardDays});
  }

  /// Séries qu'hier aurait cassées sans la journée difficile (pour dire « n séries gardées »).
  List<LostSeries> lostSeriesIfNotHard() {
    final saved = hardDays;
    hardDays = withoutHardDay(hardDays, livedYesterdayYmd);
    try {
      return lostSeriesYesterday();
    } finally {
      hardDays = saved;
    }
  }

  /// Gel en cours ou à venir d'une activité / routine, sinon null.
  RestPeriod? freezeOf(String activityId) => currentFreezeOf(freezes, activityId, livedTodayYmd);

  Future<void> freezeActivity(String activityId, String fromYmd, String toYmd) async {
    freezes = withFreezeSet(freezes, activityId, livedTodayYmd, fromYmd, toYmd);
    onChange();
    await sync?.setFreezes([for (final p in freezes) p.toJson()]);
  }

  Future<void> unfreezeActivity(String activityId) async {
    freezes = withFreezeLifted(freezes, activityId, livedTodayYmd);
    onChange();
    await sync?.setFreezes([for (final p in freezes) p.toJson()]);
  }

  /// Mode du jour = dernier pointage d'élan de la journée vécue (jamais stocké).
  DayMode get mode => !kMoodModesEnabled ? DayMode.normal : modeOf(state.moodMarks, DateTime.now(), dayStartMin);

  /// Recharge (2026-10-30, `utils/recharge.dart`) : depuis quand la personne
  /// recharge (sommeil commencé sans pointage depuis, chrono Sommeil qui tourne,
  /// ou matin avant le premier geste) ; null = éveillée. D'après [todayBlocks].
  DateTime? get rechargeSinceNow {
    final now = DateTime.now();
    final dayStart = livedDayStart(now, dayStartMin);
    final byId = {for (final a in state.activities) a.id: a};
    final ymd = livedProgramYmd(now, dayStartMin);
    DateTime? lastSleep;
    for (final s in state.sessions) {
      if (s.deleted || !isSleepName(byId[s.activityId]?.name)) continue;
      if (s.startAt.isAfter(now) || now.difference(s.startAt).inHours > 16) continue;
      if (lastSleep == null || s.startAt.isAfter(lastSleep)) lastSleep = s.startAt;
    }
    return rechargeSince(
      now: now,
      dayStart: dayStart,
      sleepStarts: sleepStartsOf(dayStart: dayStart, sessions: state.sessions, activitiesById: byId),
      dayMarks: [for (final m in state.moodMarks) if (m.isElan && m.ymd == ymd) m],
      sessions: state.sessions,
      hits: state.habitHits,
      blocks: todayBlocks,
      activitiesById: byId,
      lastSleepStart: lastSleep,
    );
  }

  bool get inRecharge => rechargeSinceNow != null;

  /// Pointages d'élan + recharges virtuelles des jours de [byYmd] : pour les
  /// statistiques d'élan (la nuit ne pèse ni dans l'élan, ni dans la flemme).
  List<MoodMark> elanMarksWithRecharge(Map<String, DailySchedule> byYmd) {
    final marks = state.moodMarks;
    final r = rechargeByYmd(schedulesByYmd: byYmd, marks: marks, sessions: state.sessions, activities: state.activities, dayStartMin: dayStartMin);
    return withRechargeMarks(marks, r, DateTime.now());
  }

  /// Poser un mode = pointer l'élan correspondant au créneau courant (zéro
  /// double saisie : coach, badges et `get_user_context` lisent la même donnée).
  Future<void> setMode(DayMode m) async {
    final mark = logMood(kMoodElan, modeElanValue(m), moment: elanBucket(livedNowMinNow));
    try {
      await sync?.saveMoodMark(mark);
    } catch (_) {}
  }

  bool isDomainResting(String? domainId) => isResting(domainId, restDomains, DateTime.now());

  MoodMark logMood(String kind, int value, {String? moment, ScheduleBlock? block}) {
    final now = DateTime.now();
    final ymd = livedProgramYmd(now, dayStartMin);
    // Élan : chaque changement est gardé (historique de la journée), sauf un
    // changement moins de 5 min après le précédent, qui le remplace (correction).
    // Effort / humeur : un seul par bloc / par jour.
    bool same(MoodMark m) =>
        m.kind == kind &&
        m.ymd == ymd &&
        (kind == kMoodElan
            ? now.difference(m.at).inMinutes < kElanCorrectionMin
            : kind == kMoodEffort
                ? m.blockId == block?.id
                : true);
    final replaced = state.moodMarks.where(same).map((m) => m.id).toList();
    state.moodMarks.removeWhere(same);
    // Le pointage remplacé disparaît aussi de Firestore, sinon il revient à la
    // fusion suivante.
    if (replaced.isNotEmpty) sync?.deleteMoodMarks(replaced).catchError((_) {});
    final mark = MoodMark(
      at: now,
      ymd: ymd,
      kind: kind,
      value: value,
      moment: moment,
      blockId: block?.id,
      activityId: block?.activityId,
      projectId: block?.projectId,
      taskId: block?.taskId,
      actionId: block?.actionId,
    );
    state.moodMarks.add(mark);
    onChange();
    return mark;
  }

  // ── Parole tenue (2026-10-31, `utils/parole.dart`) ───────────────────────
  /// Paroles gelées par jour (`data/meta.paroles`, alimentées par le flux meta).
  Map<String, ParoleDay> paroles = const {};

  /// Revues du dimanche par lundi (`data/meta.weekReviews`, `utils/week_review.dart`).
  Map<String, WeekReview> weekReviews = const {};
  /// Le doc meta a été lu au moins une fois (revues, réglages) : les cartes
  /// qui en dépendent attendent ce premier passage pour ne pas clignoter.
  bool metaLoaded = false;

  /// Le plus haut rang atteint sur la jauge des 7 jours (`data/meta.hoursRankTop`, `utils/hours_rank.dart`) : les
  /// noms des rangs au-dessus restent cachés. Null = jamais posé (le premier passage le pose sans rien annoncer).
  int? hoursRankTop;

  /// Le plus haut rang tenu 21 jours de suite (`data/meta.rankKept`, `utils/rank_story.dart`) : ses épisodes sont acquis. Null = jamais
  /// calculé.
  int? rankKept;

  /// Note le rang acquis ; vrai quand il vient de monter.
  bool noteRankKept(int level) {
    final old = rankKept;
    if (!metaLoaded || (old != null && level <= old)) return false;
    rankKept = level;
    sync?.setMetaFields({'rankKept': level});
    return old != null;
  }

  /// Le rang visé et les jours réglés de « Monter de rang » (`data/meta.rankGoal`, `utils/rank_plan.dart`).
  RankGoal? rankGoal;

  void saveRankGoal(RankGoal g) {
    rankGoal = g;
    onChange();
    // Remplacé en entier : une fusion garderait les jours remis à parts égales.
    unawaited(sync?.replaceMetaField('rankGoal', g.toJson()) ?? Future<void>.value());
  }

  /// Projets rangés à la main dans « Mes projets » ou « Mon travail » (`data/meta.projectSides`, `utils/work_split.dart`) ;
  /// sans choix, le côté est deviné (un projet à séances = du travail).
  Map<String, String> projectSides = const {};

  /// Domaines rangés à la main côté bien-être ou projets (`data/meta.activeSides`, `utils/active_sides.dart`) ; les
  /// autres suivent leur nature.
  Map<String, String> activeSides = const {};

  Future<void> setActiveSide(String domainId, bool well) async {
    activeSides = {...activeSides, domainId: well ? kSideWell : kSideProject};
    refreshLeisure();
    onChange();
    await sync?.setMetaFields({'activeSides': {domainId: activeSides[domainId]}});
  }

  /// Range un projet d'un côté ([side] = `own` | `work`), ou rend le choix au tri automatique (null).
  Future<void> setProjectSide(String projectId, String? side) async {
    final next = {...projectSides};
    if (side == null) {
      next.remove(projectId);
    } else {
      next[projectId] = side;
    }
    projectSides = next;
    onChange();
    // Le champ est remplacé en entier : une fusion garderait un choix retiré.
    await sync?.replaceMetaField('projectSides', next);
  }

  /// Les projets en cours, 3 au plus (`data/meta.projectFocus`, `utils/projects_in_progress.dart`).
  ProjectFocus projectFocus = const ProjectFocus();

  Future<void> setProjectFocus(ProjectFocus next) async {
    projectFocus = next;
    onChange();
    await sync?.replaceMetaField('projectFocus', next.toJson());
  }

  /// Note le rang du moment : vrai quand il vient d'être DÉCOUVERT (plus haut que tout ce qui a été atteint).
  bool noteHoursRank(int level) {
    if (!metaLoaded) return false;
    final top = hoursRankTop;
    if (top != null && level <= top) return false;
    hoursRankTop = level;
    sync?.setMetaFields({'hoursRankTop': level});
    return top != null;
  }

  /// Enregistre la revue de la semaine qui commence à [monday].
  Future<void> saveWeekReview(String monday, WeekReview r) async {
    weekReviews = {...weekReviews, monday: r};
    onChange();
    await sync?.setWeekReview(monday, r.toJson());
  }

  /// Menu et courses par lundi (`data/meta.meals`, `utils/meal_plan.dart`).
  Map<String, MealWeek> meals = const {};

  MealWeek mealWeek(String monday) => meals[monday] ?? const MealWeek();

  Future<void> setMeal(String monday, String key, PlannedMeal? meal) async {
    final w = mealWeek(monday);
    final slots = {...w.slots};
    if (meal == null) {
      slots.remove(key);
    } else {
      slots[key] = meal;
    }
    meals = {...meals, monday: MealWeek(slots: slots, checked: w.checked, extra: w.extra)};
    onChange();
    await sync?.setMealSlot(monday, key, meal?.toJson());
  }

  Future<void> setShoppingChecked(String monday, Set<String> checked) async {
    final w = mealWeek(monday);
    meals = {...meals, monday: MealWeek(slots: w.slots, checked: checked, extra: w.extra)};
    onChange();
    await sync?.setShopping(monday, checked: checked.toList()..sort());
  }

  Future<void> setShoppingExtra(String monday, List<ShoppingItem> extra) async {
    final w = mealWeek(monday);
    meals = {...meals, monday: MealWeek(slots: w.slots, checked: w.checked, extra: extra)};
    onChange();
    await sync?.setShopping(monday, extra: [for (final x in extra) x.toJson()]);
  }

  /// « Mes activités de sport » (`data/meta.sportPick`, `utils/sport_stats.dart`).
  SportOverrides sportOverrides = const SportOverrides();

  Future<void> saveSportOverrides(SportOverrides o) async {
    sportOverrides = o;
    onChange();
    await sync?.setSportPick(o.toJson());
  }
  String? _paroleFrozenYmd;

  /// Gèle la parole du jour vécu : les actions visées pour aujourd'hui avant
  /// la bascule. Une fois par jour et par appareil ; rien à geler = rien d'écrit.
  Future<void> freezeTodayParole() async {
    final s = sync;
    if (s == null) return;
    final ymd = livedTodayYmd;
    if (_paroleFrozenYmd == ymd) return;
    _paroleFrozenYmd = ymd;
    try {
      final index = paroleIndex(await s.fetchProjects(), state.activities);
      final next = freezeParole(paroles, ymd, paroleCandidates(index, ymd, dayStartMin));
      if (identical(next, paroles) || next[ymd] == null) return;
      paroles = next;
      await s.setParoleDay(ymd, next[ymd]!.toJson());
    } catch (_) {
      _paroleFrozenYmd = null;
    }
  }

  /// « Donner ma parole » (Planification) : gèle la parole de [ymd] avec ces actions.
  Future<void> giveParole(String ymd, List<String> ids) async {
    final next = freezeParole(paroles, ymd, ids, givenAt: DateTime.now());
    if (next[ymd] == null) return;
    paroles = next;
    onChange();
    await (sync ?? FirestoreSync()).setParoleDay(ymd, next[ymd]!.toJson());
  }

  // ── Braises (2026-10-30, `utils/embers.dart`) ─────────────────────────────
  /// Rallumages (`data/meta.emberSpends`, alimentés par le flux meta).
  List<EmberSpend> emberSpends = const [];
  /// Registre posé par `BadgeCenter` à chaque calcul du deck.
  EmberLedger embers = EmberLedger.empty;

  /// Jours comblés d'une routine (séries des fiches, lignes, pages domaine).
  /// Avec les jours RATTRAPÉS d'une routine rattrapable (2026-11-19) : ils recollent la série, rien d'autre.
  Set<String> bridgedOf(String activityId) {
    final ember = embers.bridged[activityId] ?? const <String>{};
    final a = state.activities.firstWhereOrNull((x) => x.id == activityId);
    if (a == null || !isCatchUpRoutine(a)) return ember;
    final fixed = repairedOf(a);
    return fixed.isEmpty ? ember : {...ember, ...fixed};
  }

  /// Jours ratés puis rattrapés d'une routine « rattrapable » ou « sur 7 jours ».
  Set<String> repairedOf(Activity a) =>
      catchUpOf(a, state.habitHits, DateTime.now(), dayStartMin: dayStartMin, frozen: frozenOf(a.id)).repaired;

  /// Registre recalculé maintenant : journées parfaites du dernier deck,
  /// rallumages et +1 de l'état local (un +1 rend effectif un rallumage en
  /// attente sans attendre le prochain calcul du deck).
  EmberLedger emberLedgerNow() {
    final routines = state.activeActivities.where((a) => a.isHabit && a.habitFreq == HabitFreq.daily);
    return emberLedger(
      perfectYmds: embers.perfectYmds,
      heldWeekYmds: embers.heldWeekYmds,
      spends: emberSpends,
      reached: {for (final a in routines) a.id: routineReachedDays(a, state.habitHits, dayStartMin: dayStartMin)},
      todayYmd: livedTodayYmd,
    );
  }

  /// Séries cassées hier, rallumables ou non.
  List<LostSeries> lostSeriesYesterday() {
    final routines = state.activeActivities.where((a) => a.isHabit && a.habitFreq == HabitFreq.daily).toList();
    final ledger = emberLedgerNow();
    // Un jour rattrapé aujourd'hui n'est plus une série cassée.
    final reached = {for (final a in routines) a.id: {...routineReachedDays(a, state.habitHits, dayStartMin: dayStartMin), ...repairedOf(a)}};
    return lostYesterday(
      routines: [for (final a in routines) (a.id, a.name)],
      reached: reached,
      ledger: ledger,
      todayYmd: livedTodayYmd,
      frozen: {for (final a in routines) a.id: frozenOf(a.id)},
    );
  }

  // ── Chasse aux badges (lot A, 2026-10) ────────────────────────────────────
  /// Chasses en cours (`data/meta.badgeHunts`, alimentées par le flux meta).
  List<BadgeHunt> badgeHunts = const [];
  /// Badges visés attrapés depuis le lancement : le signal d'Aujourd'hui les
  /// annonce « Badge visé obtenu » au lieu de « Badge obtenu ».
  final Set<String> caughtHuntBadgeIds = {};

  @override
  List<BadgeHunt> get hunts => badgeHunts;
  @override
  Future<void> hunt(BadgeHunt h) => huntBadge(h);
  @override
  Future<void> stop(Iterable<String> badgeIds) => stopHunts(badgeIds);

  Future<void> huntBadge(BadgeHunt h) async {
    final list = [...badgeHunts.where((x) => x.badgeId != h.badgeId), h];
    if (list.length > kMaxBadgeHunts) return;
    badgeHunts = list;
    onChange();
    await (sync ?? FirestoreSync()).setBadgeHunts(list.map((x) => x.toJson()).toList());
  }

  // ── Routine acquise (2026-10-30, `utils/acquired.dart`) ────────────────────
  /// `data/meta.acquired` et `data/meta.acquireAsked`, alimentés par le flux meta.
  Map<String, Acquired> acquired = const {};
  Set<String> acquireAsked = const {};

  /// Routines acquises aujourd'hui (journée vécue) : hors journée parfaite et enjeux.
  Set<String> get acquiredIds => acquiredOn(acquired, livedTodayYmd);
  bool isAcquired(String id) => isAcquiredOn(acquired, id, livedTodayYmd);

  Future<void> _saveAcquired() async {
    onChange();
    await (sync ?? FirestoreSync()).setAcquired({for (final e in acquired.entries) e.key: e.value.toJson()}, acquireAsked.toList());
  }

  /// Passe la routine en acquise à partir d'aujourd'hui.
  Future<void> acquireRoutine(String id) async {
    acquired = {...acquired, id: Acquired(livedTodayYmd)};
    acquireAsked = {...acquireAsked, id};
    await _saveAcquired();
  }

  /// La remet en routine active.
  Future<void> releaseRoutine(String id) async {
    acquired = {...acquired}..remove(id);
    acquireAsked = {...acquireAsked, id};
    await _saveAcquired();
  }

  /// « La garder comme maintenant » : la question ne revient plus.
  Future<void> declineAcquire(String id) async {
    acquireAsked = {...acquireAsked, id};
    await _saveAcquired();
  }

  /// « C'est voulu » : plus d'alerte de décrochage pendant quatre semaines.
  Future<void> quietAcquired(String id) async {
    final a = acquired[id];
    if (a == null) return;
    acquired = {...acquired, id: Acquired(a.since, quietUntil: quietUntilFrom(livedToday))};
    await _saveAcquired();
  }

  // ── Saisons (lot 3, 2026-10-30, `utils/seasons.dart`) ──────────────────────
  /// `data/meta.seasons`, alimentées par le flux meta.
  List<Season> seasons = const [];

  Season? get season => currentSeason(seasons, livedTodayYmd);

  Future<void> _saveSeasons() async {
    onChange();
    await (sync ?? FirestoreSync()).setSeasons(seasons.map((s) => s.toJson()).toList());
  }

  /// Ouvre une saison (refonte 2026-11-04) : les objectifs visés et leur cible,
  /// sur [weeks] semaines. Une saison en cours est close d'office.
  Future<void> openSeason(List<SeasonGoal> goals, {int weeks = kSeasonWeeks}) async {
    seasons = withSeasonOpened(seasons, goals, livedTodayYmd, weeks: weeks);
    await _saveSeasons();
  }

  /// Change la cible d'un objectif de la saison en cours.
  Future<void> setSeasonTarget(String objectiveId, double target) async {
    final s = season;
    if (s == null) return;
    seasons = withSeasonReplaced(seasons, s.copyWith(goals: [for (final g in s.goals) g.objectiveId == objectiveId ? g.copyWith(target: target) : g]));
    await _saveSeasons();
  }

  /// Ferme le bilan d'une saison : résultat figé (badge Saisons) et décisions par objectif.
  Future<void> closeSeasonBilan(Season s, {required int held, required Map<String, SeasonDecision> decisions}) async {
    seasons = withSeasonReplaced(
        seasons, s.copyWith(bilanSeen: true, held: held, total: s.goals.length, goals: [for (final g in s.goals) decisions[g.objectiveId] == null ? g : g.copyWith(decision: decisions[g.objectiveId])]));
    await _saveSeasons();
  }

  Future<void> stopHunts(Iterable<String> badgeIds) async {
    final ids = badgeIds.toSet();
    if (!badgeHunts.any((x) => ids.contains(x.badgeId))) return;
    badgeHunts = badgeHunts.where((x) => !ids.contains(x.badgeId)).toList();
    onChange();
    await (sync ?? FirestoreSync()).setBadgeHunts(badgeHunts.map((x) => x.toJson()).toList());
  }

  /// Enregistre une session d'Enchaîner (récap atteint) pour les badges.
  void recordChainRun(ChainRun r) {
    // Une session reprise réécrit la même (même id) : total cumulé, pas de doublon.
    state.chainRuns.removeWhere((x) => x.id == r.id);
    state.chainRuns.add(r);
    onChange();
  }

  void incHabit(String activityId, int delta, DateTime day, {List<String>? hitIds, bool sound = true}) {
    final key = yyyymmdd(day);
    // Un +1 posé à la main s'entend ; ceux que le chrono pose seul (`hitIds`) non.
    if (delta > 0 && hitIds == null && sound) UiSounds.play(UiSound.plus);

    // --- valeur AVANT modif (pour détecter création / seuils)
    final prevIdx = state.habitProgress.indexWhere(
      (h) => h.activityId == activityId && h.yyyymmdd == key,
    );

    // --- MAJ compteur ---
    if (prevIdx < 0) {
      state.habitProgress.add(
        HabitProgress(
          activityId: activityId,
          yyyymmdd: key,
          value: math.max(0, delta), // pas de négatif à la création
        ),
      );
    } else {
      final v = state.habitProgress[prevIdx].value + delta;
      state.habitProgress[prevIdx].value = v < 0 ? 0 : v;
    }

    // --- après MAJ compteur ---

    if (delta > 0) {
      // Une trace par unité (compteur « +3 » = trois hits) : les comptes du
      // jour vécu, séries et badges lisent les hits, pas le compteur.
      final running = runningActivity();
      final now = DateTime.now();
      for (var i = 0; i < delta; i++) {
        state.habitHits.add(HabitHit(
          id: hitIds != null && i < hitIds.length ? hitIds[i] : null,
          habitId: activityId,
          ts: now.add(Duration(milliseconds: i)),
          contextActivityId: running?.id,
        ));
      }
    } else if (delta < 0) {
      // Décrément UNIFIÉ : le compteur ET les hits redescendent ensemble.
      _removeLatestHits(activityId, day, -delta);
    }

    onChange();
  }

  Map<String, int> habitActivityCounts30d(String habitId, DateTime now) {
    final start = now.subtract(const Duration(days: 30));
    final counts = <String, int>{};

    for (final h in state.habitHits) {
      if (h.habitId != habitId) continue;
      if (h.ts.isBefore(start)) continue;
      final actId = h.contextActivityId;
      if (actId == null) continue;
      counts[actId] = (counts[actId] ?? 0) + 1;
    }
    return counts;
  }

  bool activityUnderGoal(Activity a, DateTime day) {
    final base = a.goalMin;
    if (base <= 0) return false;
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    final doneMin = totalForRangeByActivity(a.id, start, end).inMinutes;
    return doneMin < base;
  }

  String? suggestedActivityForHabit({
    required String habitId,
    required DateTime now,
  }) {
    final counts = habitActivityCounts30d(habitId, now);
    if (counts.isEmpty) return null;

    String? bestId;
    var best = 0;
    var total = 0;

    counts.forEach((id, c) {
      total += c;
      if (c > best) {
        best = c;
        bestId = id;
      }
    });

    // ✅ seuil de confiance (évite 1 seul test qui “colle” une activité)
    final strongEnough = best >= 2 || (total > 0 && (best / total) >= 0.5);
    if (!strongEnough) return null;

    return bestId;
  }

  // ---------- Cibles dérivées (habits) ----------
  HabitFreq effectiveHabitFreq(Activity a) {
    if (!a.isHabit) return HabitFreq.monthly;

    // ✅ manuel = vérité
    if (a.manualTarget == true) {
      return a.habitFreq ?? HabitFreq.monthly;
    }

    // auto = ce que tu as calculé
    return a.habitFreq ?? HabitFreq.monthly;
  }

  int effectiveHabitTarget(Activity a) {
    if (!a.isHabit) return 0;

    // ✅ manuel = vérité
    if (a.manualTarget == true) {
      return (a.habitTarget ?? 1).clamp(1, 999999);
    }

    // auto = ce que tu as calculé
    return (a.habitTarget ?? 1).clamp(1, 999999);
  }

  /// Progression par paliers : évaluation hebdo DÉTERMINISTE de chaque routine
  /// quotidienne à cap (`finalTarget`). Une seule évaluation par semaine
  /// (`stepUpdatedWeek`), décision par les hits réels (utils/progression).
  /// Retourne les changements à annoncer (« Pompes : palier 3 → 5, tenu 6 j/7 »).
  List<String> applyWeeklyProgression({DateTime? now}) {
    final t = now ?? DateTime.now();
    final monday = mondayOf(t);
    final mondayYmd =
        '${monday.year.toString().padLeft(4, '0')}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
    final notes = <String>[];
    var touched = false;
    for (final a in state.activities) {
      if (a.deleted) continue;
      final d = weeklyStepDecision(a, state.habitHits, t);
      if (d == null) continue;
      a.stepUpdatedWeek = mondayYmd; // fait posé même sur « hold »
      touched = true;
      if (d.newTarget != a.effHabitTarget) {
        final old = a.effHabitTarget;
        // Les jours déjà vécus restent jugés avec le palier d'avant.
        a.keepTargetUntil(_yesterdayYmd(t));
        a.habitTarget = d.newTarget;
        notes.add(d.verdict == 'up'
            ? '${a.name} : palier $old → ${d.newTarget} (tenu ${d.daysMet} j/7)'
            : '${a.name} : palier $old → ${d.newTarget} (tenu ${d.daysMet} j/7 — on consolide)');
      }
    }
    if (touched) onChange();
    return notes;
  }

  String _yesterdayYmd(DateTime t) {
    final d = livedDate(t, dayStartMin);
    return ymdOf(DateTime(d.year, d.month, d.day - 1));
  }

  /// Cible automatique (2026-11-20, `utils/auto_target.dart`) : pour chaque routine quotidienne qui l'a
  /// allumée, un cran de plus à 120 % sur 7 jours clos, un cran de moins sous 50 %, une fois par semaine au
  /// plus. Les jours déjà vécus gardent la cible d'avant (`Activity.targetLog`) : une hausse ne casse aucune
  /// série. Retourne les changements à annoncer.
  List<String> applyAutoTargets({DateTime? now}) {
    final t = now ?? DateTime.now();
    final notes = <String>[];
    for (final a in state.activeActivities) {
      if (!a.autoTarget) continue;
      final d = autoTargetDecision(a, state.habitHits, t, dayStartMin: dayStartMin, frozen: frozenOf(a.id));
      if (d == null) continue;
      a.keepTargetUntil(_yesterdayYmd(t));
      a.habitTarget = d.to;
      a.lastTuneAt = t;
      notes.add(d.note(a.name));
    }
    if (notes.isNotEmpty) onChange();
    return notes;
  }

  /// La cible d'une routine changée à la main : la cible automatique attend une semaine pleine à cette
  /// nouvelle cible avant de la juger.
  void setRoutineTarget(Activity a, int target) {
    a.habitTarget = target.clamp(1, 999);
    if (a.autoTarget) a.lastTuneAt = DateTime.now();
  }

  // Période active -> "fait" & "cible" (utile à l'UI)
  PeriodCount habitPeriod(Activity a, {DateTime? now}) {
    final t = now ?? DateTime.now();
    switch (effectiveHabitFreq(a)) {
      case HabitFreq.daily:
        final d = DateTime(t.year, t.month, t.day);
        return PeriodCount(habitValueOn(a.id, d), dayQuotaFor(a));
      case HabitFreq.weekly:
        return PeriodCount(habitSliding(a.id, 7).done, weekTargetFrom(a));
      case HabitFreq.monthly:
        return PeriodCount(habitSliding(a.id, 30).done, monthTargetFrom(a));
    }
  }

  // ---------- Domaines ----------
  List<Activity> activitiesOfDomain(String domainId) =>
      state.activeActivities.where((a) => a.domainId == domainId).toList();

  int domainGoalMinDay(String domainId) {
    final d = state.activeDomains.firstWhere((x) => x.id == domainId);
    if (!d.autoGoal) return d.goalMinDay ?? 0;
    return state.activeActivities
        .where((a) => a.domainId == domainId && !a.isHabit)
        .fold<int>(0, (s, a) => s + a.goalMin);
  }

  double domainProgressOnDay(String domainId, DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    final dur = totalForRange(start, end, domainId: domainId);
    final goalMin = domainGoalMinDay(domainId);
    if (goalMin <= 0) return 0.0;
    return dur.inMinutes / goalMin;
  }

  // ---------- Tri/filtre “sous cap” ----------
  List<Activity> listUnderCapSorted({
    String? domainId,
    required bool habits,
    bool onlyUnderCap = false,
    bool dailyStrict = false,
  }) {
    Iterable<Activity> src = state.activeActivities.where((a) => a.isHabit == habits);
    if (domainId != null) src = src.where((a) => a.domainId == domainId);
    final items = src.toList();

    bool underCap(Activity a) {
      if (a.isHabit) {
        final r1 = habitSliding(a.id, 1).ratio;
        final r7 = habitSliding(a.id, 7).ratio;
        final r30 = habitSliding(a.id, 30).ratio;
        return dailyStrict
            ? (r1 < 1.0)
            : !((r1 >= 1.0) || (r7 >= 1.0 && r30 >= 1.0));
      } else {
        final r1 = timeSliding(a.id, 1).ratio;
        final r7 = timeSliding(a.id, 7).ratio;
        final r30 = timeSliding(a.id, 30).ratio;
        return dailyStrict
            ? (r1 < 1.0)
            : !((r1 >= 1.0) || (r7 >= 1.0 && r30 >= 1.0));
      }
    }

    final filtered = onlyUnderCap ? items.where(underCap).toList() : items;

    double urgency(Activity a) {
      if (a.isHabit) {
        final r1 = habitSliding(a.id, 1).ratio;
        final r7 = habitSliding(a.id, 7).ratio;
        final r30 = habitSliding(a.id, 30).ratio;
        final pick =
            dailyStrict ? r1 : [r1, r7, r30].reduce((x, y) => x > y ? x : y);
        return 1.0 - pick;
      } else {
        final r1 = timeSliding(a.id, 1).ratio;
        final r7 = timeSliding(a.id, 7).ratio;
        final r30 = timeSliding(a.id, 30).ratio;
        final pick =
            dailyStrict ? r1 : [r1, r7, r30].reduce((x, y) => x > y ? x : y);
        return 1.0 - pick;
      }
    }

    filtered.sort((a, b) => urgency(a).compareTo(urgency(b)));
    return filtered;
  }

  // ---------- Auto-ajustement (TIME) en temps réel (soft) ----------
  final Map<String, DateTime> _lastAutoAdjust = {};
  final Map<String, String> _autoAdjustDay = {};
  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  ({DateTime start, DateTime end, int days}) _monthWin(DateTime now) {
    final end =
        DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    final start = end.subtract(const Duration(days: 30));
    return (start: start, end: end, days: 30);
  }

  Future<int?> maybeAutoAdjustActivity(
    String activityId, {
    DateTime? now,
    double threshold = 1.20,
    double targetTime = 0.95,
    double targetHabit = 1.00, // (pas utilisé ici)
    int minStepMin = 5,
    int floorMin = kMinDailyGoalMin,
    int cooldownHours = 3,
    bool ignoreCooldown = false,
  }) async {
    final t = now ?? DateTime.now();

    final last = _lastAutoAdjust[activityId];
    if (!ignoreCooldown &&
        last != null &&
        t.difference(last) < Duration(hours: cooldownHours)) {
      return null;
    }

    if (ignoreCooldown) {
      final today = _ymd(t);
      if (_autoAdjustDay[activityId] == today) return null;
    }

    final a = state.activeActivities.firstWhere(
      (x) => x.id == activityId,
      orElse: () => Activity(domainId: '', name: 'deleted', habitTarget: 1),
    );

    final win = _monthWin(t);

    if (!a.isHabit) {
      final doneMin =
          totalForRangeByActivity(a.id, win.start, win.end).inMinutes;
      final target = a.goalMin * win.days;
      if (target <= 0) return null;
      final ratio = doneMin / target;
      if (ratio <= threshold) return null;

      final computed = (doneMin / (targetTime * win.days)).ceil();
      final stepped = (computed / minStepMin).ceil() * minStepMin;
      final adj = stepped.clamp(floorMin, 12 * 60);
      if (adj > a.goalMin) {
        final delta = adj - a.goalMin;
        a.goalMin = adj;
        _lastAutoAdjust[activityId] = t;
        if (ignoreCooldown) _autoAdjustDay[activityId] = _ymd(t);
        onChange();
        return delta;
      }
    }

    return null;
  }

  /// Calibration DÉTERMINISTE des cibles de temps (« plug and play ») : la
  /// cible quotidienne suit le RÉEL mesuré sur 30 jours glissants — une
  /// activité créée à 1 min/j qui vit à 40 min/j voit sa cible monter par
  /// paliers (±20 %/sem, cooldown 48 h, zone morte 0,80-1,10 : pas de churn).
  /// L'épinglage manuel est la vérité : `targetSource == 'user'` n'est JAMAIS
  /// touché (posé quand le user édite la cible à la main). Un ajustement
  /// auto trace sa provenance (`targetSource = 'orion'`) et retourne son fait
  /// (« Louanges : cible 1 → 5 min/j — mesuré ~4 min/j sur 30 j »).
  Future<List<String>> autoAdjustStandardsRealtime({
    DateTime? now,
    int floorMin = kMinDailyGoalMin,
    int maxPerDayMin = 12 * 60,
    double raiseTrigger = 1.20,
    double aimUp = 0.95,
    double deadbandLow = 0.80,
    double deadbandHigh = 1.10,
    double lowerHard = 0.50,
    double aimDown = 0.90,
    int minStepMin = 5,
    double maxWeeklyPct = 0.20,
    Duration coolDown = const Duration(hours: 48),
  }) async {
    final t = now ?? DateTime.now();
    final notes = <String>[];
    bool touched = false;

    void applied(Activity a, int oldGoal, int measuredAvg) {
      a.targetSource = 'orion';
      a.lastTuneAt = t;
      touched = true;
      notes.add(
          '${a.name} : cible $oldGoal → ${a.goalMin} min/j (mesuré ~$measuredAvg min/j sur 30 j)');
    }

    for (final a in state.activeActivities.where((x) => !x.isHabit)) {
      // Épinglée à la main = vérité utilisateur — la calibration n'y touche pas.
      if (a.targetSource == 'user' || a.role == ActivityRole.shopping) continue;
      // Activité d'au moins 30 jours, sans chrono ou occasionnelle sur 30 j
      // (< kOccasionalMin min/j en moyenne : une demi-heure toutes les deux
      // semaines) : plus de minimum. Il remonte tout seul si elle revit
      // vraiment (branche « seed », dès ~3,2 min/j).
      if (a.goalMin > 0 && t.difference(a.createdAt).inDays >= kIdleZeroDays) {
        final done = totalForRangeByActivity(
                a.id, t.subtract(const Duration(days: kIdleZeroDays)), t)
            .inMinutes;
        if (done < kOccasionalMin * kIdleZeroDays) {
          final old = a.goalMin;
          a.goalMin = 0;
          a.targetSource = 'orion';
          a.lastTuneAt = t;
          touched = true;
          notes.add(done == 0
              ? '${a.name} : cible $old → aucune (pas de chrono depuis $kIdleZeroDays j)'
              : '${a.name} : cible $old → aucune (occasionnelle : $done min sur $kIdleZeroDays j)');
          continue;
        }
      }
      // Micro-cible potentielle (< 10 min, jamais réglée) : peut être un
      // déclencheur VOULU (10 pompes en 1 min) — c'est une QUESTION pour le
      // user (carte « ORION · RÉGLAGE »), pas un réglage silencieux.
      if (a.goalMin < 10 && a.targetSource == 'default') continue;

      final s30 = timeSliding(a.id, 30, now: t); // doneMin/targetMin/ratio
      final avg30 = (s30.doneMin / 30.0).round();
      // Ratio NON clampé : timeSliding plafonne à 1,0 (affichage) — le
      // déclencheur de hausse (≥ 1,20) ne partirait jamais avec lui.
      final ratio30 =
          s30.targetMin > 0 ? s30.doneMin / s30.targetMin : 0.0;

      // 0 = « pas de minimum » assumé : le plancher ne s'applique qu'aux cibles posées.
      if (a.goalMin > 0 && a.goalMin < floorMin) a.goalMin = floorMin;

      if (a.lastTuneAt != null &&
          t.difference(a.lastTuneAt!).compareTo(coolDown) < 0) {
        continue;
      }

      if (s30.targetMin <= 0 && s30.doneMin > 0) {
        final avg = (s30.doneMin / 30.0)
            .clamp(floorMin.toDouble(), maxPerDayMin.toDouble());
        final seed = _roundTo5(avg * 0.80);
        if (seed > a.goalMin) {
          final old = a.goalMin;
          a.goalMin = seed;
          applied(a, old, avg30);
        }
        continue;
      }

      if (ratio30 >= deadbandLow && ratio30 <= deadbandHigh) continue;

      // Matérialité : un écart mesuré < pas mini (5 min/j) ne justifie aucun
      // mouvement — sinon une cible minuscule oscillerait (1 ↔ 6) à chaque
      // passage, le ratio étant hors zone morte des deux côtés.
      if ((avg30 - a.goalMin).abs() < minStepMin) continue;

      // max(pas mini, 20 %) : sur une cible minuscule (1 min), 20 % = 0 min
      // bloquait toute croissance — le pas de 5 min garantit la sortie du
      // défaut « plug and play ».
      final maxDelta = math.max(minStepMin, (a.goalMin * maxWeeklyPct).round());

      int capUp(int proposed) {
        final ceil = (a.goalMin + maxDelta).clamp(floorMin, maxPerDayMin);
        return proposed.clamp(floorMin, ceil);
      }

      int capDown(int proposed) {
        final floor = (a.goalMin - maxDelta).clamp(floorMin, maxPerDayMin);
        return proposed.clamp(floor, a.goalMin);
      }

      if (ratio30 >= raiseTrigger) {
        final desired = (s30.doneMin / 30.0) / aimUp;
        var proposed = _roundTo5(desired);
        if (proposed < a.goalMin + minStepMin)
          proposed = a.goalMin + minStepMin;
        proposed = capUp(proposed);
        if (proposed > a.goalMin) {
          final old = a.goalMin;
          a.goalMin = proposed;
          applied(a, old, avg30);
        }
        continue;
      }

      if (ratio30 <= lowerHard && a.goalMin > floorMin) {
        final desired = (s30.doneMin / 30.0) / aimDown;
        var proposed = _roundTo5(desired);
        if (proposed > a.goalMin - minStepMin)
          proposed = a.goalMin - minStepMin;
        proposed = capDown(proposed);
        if (proposed < a.goalMin) {
          final old = a.goalMin;
          a.goalMin = proposed;
          if (a.goalMin < floorMin) a.goalMin = floorMin;
          applied(a, old, avg30);
        }
      }
    }

    if (touched) onChange();
    return notes;
  }

  // ---------- Mesures glissantes ----------
  DateTimeRange lastNDays(int n, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final end = t;
    final start = t.subtract(Duration(days: n));
    return DateTimeRange(start: start, end: end);
  }

  ({int doneMin, int targetMin, double ratio}) timeSliding(
      String activityId, int days,
      {DateTime? now}) {
    final r = lastNDays(days, now: now);
    final dur = totalForRangeByActivity(activityId, r.start, r.end);
    final a = state.activeActivities.firstWhere((x) => x.id == activityId);
    final target = (a.goalMin * days).clamp(0, 24 * 60 * days);
    final done = dur.inMinutes;
    final ratio = target > 0 ? (done / target).clamp(0.0, 1.0) : 0.0;
    return (doneMin: done, targetMin: target, ratio: ratio);
  }

  ({int done, int target, double ratio}) habitSliding(
    String activityId,
    int days, {
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();

    // Fenêtre CALENDAIRE (pas glissante à l’heure) :
    final today0 = DateTime(t.year, t.month, t.day);
    final start = today0.subtract(Duration(days: days - 1)); // J-(days-1) 00:00
    final end = today0.add(const Duration(days: 1)); // demain 00:00

    final done = habitSumForRange(activityId, start, end);

    final a = state.activeActivities.firstWhere((x) => x.id == activityId);

    // Cible proportionnelle à la fenêtre demandée
    final int target;
    final t2 = effectiveHabitTarget(a);
    switch (effectiveHabitFreq(a)) {
      case HabitFreq.daily:
        target = t2 * days;
      case HabitFreq.weekly:
        target = (t2 * days / 7.0).round().clamp(1, 999999);
      case HabitFreq.monthly:
        target = (t2 * days / 30.0).round().clamp(1, 999999);
    }

    final ratio = target > 0 ? (done / target).clamp(0.0, 1.0) : 0.0;

    return (done: done, target: target, ratio: ratio);
  }

  // ---------- Graph helpers ----------
  List<double> timeHoursPerDay(DateTime start, int days, {String? domainId}) {
    final List<double> res = List.filled(days, 0);
    for (int i = 0; i < days; i++) {
      final s =
          DateTime(start.year, start.month, start.day).add(Duration(days: i));
      final e = s.add(const Duration(days: 1));
      final dur = totalForRange(s, e, domainId: domainId);
      res[i] = dur.inMinutes / 60.0;
    }
    return res;
  }

  List<int> habitCountPerDay(DateTime start, int days, {String? domainId}) {
    final res = List<int>.filled(days, 0);

    for (int i = 0; i < days; i++) {
      // Jour i : fenêtre glissante de 24h qui SE TERMINE à la fin de ce jour
      final dayEnd = DateTime(start.year, start.month, start.day)
          .add(Duration(days: i + 1)); // minuit du jour suivant
      final dayStart = dayEnd.subtract(const Duration(hours: 24)); // glissant

      final acts = state.activeActivities.where(
        (a) => a.isHabit && (domainId == null || a.domainId == domainId),
      );

      int sum = 0;
      for (final a in acts) {
        sum += habitSumForRange(a.id, dayStart, dayEnd);
      }
      res[i] = sum;
    }
    return res;
  }

  /// Objectif total d’habitudes/jour (somme des quotas journaliers dérivés)
  int habitDailyTarget({String? domainId}) {
    final acts = (domainId == null)
        ? state.activeActivities.where((a) => a.isHabit)
        : state.activeActivities.where((a) => a.isHabit && a.domainId == domainId);
    int t = 0;
    for (final a in acts) {
      t += dayQuotaFor(a); // ✅ plus de dailyTarget
    }
    return t;
  }

  // ---------- Aujourd’hui / Demain ----------

// app_logic.dart
  void applyHabitSettings(
    Activity act, {
    required HabitFreq freq,
    required int target,
    required bool isAuto,
  }) {
    final safeTarget = target < 1 ? 1 : target;

    act.habitFreq = freq;

    if (isAuto) {
      act.manualTarget = false;
      act.autoTune = true;
    } else {
      act.autoTune = false;
      act.manualTarget = true;
      act.habitTarget = safeTarget;
    }

    onChange();
  }


  String habitFreqLabel(HabitFreq f) {
    switch (f) {
      case HabitFreq.daily:
        return "Quotidienne";
      case HabitFreq.weekly:
        return "Hebdomadaire";
      case HabitFreq.monthly:
        return "Mensuelle";
    }
  }

  Map<String, String?> routineToActivityId(List<HabitAssocEvent> events) {
    final pinned = <String, String>{};
    final suggested = <String, String>{};

    for (final e in events) {
      if (e.type == HabitAssocEventType.pinned && e.toActivityId != null) {
        pinned[e.habitId] = e.toActivityId!;
      } else if (e.type == HabitAssocEventType.changeSuggested &&
          e.toActivityId != null) {
        suggested[e.habitId] = e.toActivityId!;
      }
    }

    final out = <String, String?>{};
    for (final id in {...pinned.keys, ...suggested.keys}) {
      out[id] = pinned[id] ?? suggested[id];
    }
    return out;
  }

  // =====================
// HABITS: helpers cible/done + atteint ?
// =====================

// Quota "jour" pour l’anneau
  int dayQuotaFor(Activity a) {
    final f = a.habitFreq ?? HabitFreq.monthly;
    final t = a.habitTarget ?? 1;
    return (f == HabitFreq.daily) ? t : 1; // hebdo/mensuel = 1/jour
  }

  /// Routine quotidienne avec la pire tendance sur 7j, non encore atteinte aujourd'hui.
  /// Retourne null si toutes sont à jour, si le défi a été passé aujourd'hui,
  /// ou s'il n'y a aucune routine quotidienne.
  Activity? dailyChallengeHabit(String todayYmd) {
    if (state.skippedChallengeDates.contains(todayYmd)) return null;

    final todayDate = DateTime(
      int.parse(todayYmd.substring(0, 4)),
      int.parse(todayYmd.substring(4, 6)),
      int.parse(todayYmd.substring(6, 8)),
    );
    final sevenDaysAgo = todayDate.subtract(const Duration(days: 7));

    Activity? worst;
    double worstRatio = double.infinity;

    for (final act in state.activeActivities.where((a) => a.isHabit)) {
      if (effectiveHabitFreq(act) != HabitFreq.daily) continue;
      final quota = dayQuotaFor(act);
      if (quota <= 0) continue;
      if (habitValueOn(act.id, todayDate) >= quota) continue; // déjà fait

      final done7 = habitSumForRange(act.id, sevenDaysAgo, todayDate);
      final ratio = done7 / (quota * 7);
      if (ratio < worstRatio) {
        worstRatio = ratio;
        worst = act;
      }
    }

    return worst;
  }

  void skipChallengeForToday(String todayYmd) {
    if (!state.skippedChallengeDates.contains(todayYmd)) {
      state.skippedChallengeDates.add(todayYmd);
      onChange();
    }
  }

  void unskipChallengeForToday(String todayYmd) {
    if (state.skippedChallengeDates.remove(todayYmd)) onChange();
  }

  // ───────── « Challenge me » (défi ORION sur une activité temps) ─────────

  /// Activité « temps » la plus en retard sur sa cible du jour (goalMin).
  /// C'est le levier d'action : « fais ça maintenant ». Null si tout est à jour.
  Activity? challengeActivity({Set<String> exclude = const {}}) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    Activity? worst;
    double worstRemaining = 0;
    for (final a in state.activeActivities) {
      if (a.isHabit || a.role == ActivityRole.shopping) continue;
      if (exclude.contains(a.id)) continue; // défi déjà programmé sur cette activité
      final target = a.goalMin;
      if (target <= 0) continue;
      // Cible < 10 min NON confirmée = défaut « plug and play » pas encore
      // réglé : « il en manque 1 vers ta cible » n'est pas un défi. La carte
      // « ORION · RÉGLAGE » pose la question au user ; une micro-cible
      // ÉPINGLÉE ('user' — déclencheur assumé : 10 pompes en 1 min) reste
      // challengeable, à sa taille réelle.
      if (target < 10 && a.targetSource != 'user') continue;
      final doneMin = totalForRangeByActivity(a.id, todayStart, now).inMinutes;
      if (doneMin >= target) continue; // déjà atteinte aujourd'hui
      final remaining = (target - doneMin) / target; // 1.0 = rien fait
      if (remaining > worstRemaining) {
        worstRemaining = remaining;
        worst = a;
      }
    }
    return worst;
  }

  /// Durée suggérée du défi en minutes : le reste vers la cible (ou le minuteur
  /// préféré), borné à [10, 45] et arrondi à 5.
  int challengeDurationFor(Activity a) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final doneMin = totalForRangeByActivity(a.id, todayStart, now).inMinutes;
    final base = a.timerMin ?? (a.goalMin - doneMin);
    // Micro-cible (déclencheur assumé) : la durée RÉELLE, jamais gonflée à
    // 10 — « Défi : Musculation — 1 min », c'est exactement le contrat.
    if (base < 10) return base.clamp(1, 45);
    final clamped = base.clamp(10, 45);
    return (clamped / 5).round() * 5;
  }

  /// Enregistre un défi relevé : compteur total + streak de jours consécutifs.
  void recordChallengeAccepted(String todayYmd) {
    final last = state.lastChallengeYmd;
    if (last != todayYmd) {
      final d = DateTime(
        int.parse(todayYmd.substring(0, 4)),
        int.parse(todayYmd.substring(4, 6)),
        int.parse(todayYmd.substring(6, 8)),
      );
      final y = d.subtract(const Duration(days: 1));
      final yYmd =
          '${y.year}${y.month.toString().padLeft(2, '0')}${y.day.toString().padLeft(2, '0')}';
      state.challengeStreak = (last == yYmd) ? state.challengeStreak + 1 : 1;
      state.lastChallengeYmd = todayYmd;
    }
    state.challengesDone += 1;
    state.challengeWinsByDay[todayYmd] =
        (state.challengeWinsByDay[todayYmd] ?? 0) + 1;
    onChange();
  }

  // ─── Niveau global ────────────────────────────────────────────────────────

  // Niveaux 1-15 (Débutant→Mythique). Les 10 premiers seuils sont historiques
  // (inchangés pour ne rétrograder personne) ; les 5 suivants étendent la courbe
  // afin qu'on n'atteigne plus le « bout » trop vite. Au-delà : prestige Mythique
  // I/II… par crans de `_prestigeStep` (long grind volontaire).
  // Seuils de niveau & pas de prestige : source de vérité partagée dans
  // GoldEconomy (levelThresholds / prestigeStep / thresholdForLevel).
  static const _levelTitles = [
    'Débutant', 'Curieux', 'Régulier', 'Déterminé', 'Discipliné',
    'Expert', 'Champion', 'Maître', 'Légende', 'Élite',
    'Virtuose', 'Maître d\'œuvre', 'Sage', 'Titan', 'Mythique',
  ];

  int _xpForBadge(BadgeId id) {
    switch (id) {
      case BadgeId.streak3:      return 10;
      case BadgeId.streak7:      return 25;
      case BadgeId.streak21:     return 75;
      case BadgeId.streak66:     return 200;
      case BadgeId.streak100:    return 500;
      case BadgeId.scoreFirst100:return 30;
      case BadgeId.score7dAt80:  return 50;
      case BadgeId.score30dAt80: return 150;
      case BadgeId.actions10:    return 15;
      case BadgeId.actions50:    return 50;
      case BadgeId.actions100:   return 100;
      case BadgeId.actions200:   return 150;
      case BadgeId.actions300:   return 200;
      case BadgeId.actions500:   return 300;
      case BadgeId.actions750:   return 400;
      case BadgeId.actions1000:  return 500;
      case BadgeId.actions1500:  return 650;
      case BadgeId.actions2000:  return 800;
      case BadgeId.actions3000:  return 1000;
      case BadgeId.actions5000:  return 1500;
      case BadgeId.actions7500:  return 2000;
      case BadgeId.actions10000: return 3000;
    }
  }

  /// XP « action » cumulatif (en plus de l'XP de badges) :
  /// temps 1/h · routine complétée 2 · défi 5 · action Gantt 1.
  int actionXp() {
    int totalMin = 0;
    for (final s in state.sessions) {
      final end = s.endAt ?? DateTime.now();
      totalMin += end.difference(s.startAt).inMinutes;
    }
    final hours = totalMin ~/ 60;

    final byId = {for (final a in state.activities) a.id: a};
    int routineCompletions = 0;
    for (final hp in state.habitProgress) {
      final a = byId[hp.activityId];
      if (a == null || !a.isHabit) continue;
      final tgt = activeHabitTarget(a);
      if (tgt > 0 && hp.value >= tgt) routineCompletions++;
    }

    final ganttTotal =
        state.ganttActionsByDay.values.fold(0, (a, b) => a + b);
    return hours +
        routineCompletions * 2 +
        state.challengesDone * 5 +
        ganttTotal;
  }

  /// XP gagné un jour donné (pour « XP du jour » + courbe 7 jours).
  /// temps 1/h · routine complétée 2 · défi 5 · action Gantt 1.
  int xpForDay(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final ymd =
        '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
    final hours = totalForDay(d).inMinutes ~/ 60;

    final byId = {for (final a in state.activities) a.id: a};
    int routines = 0;
    for (final hp in state.habitProgress) {
      if (hp.yyyymmdd != ymd) continue;
      final a = byId[hp.activityId];
      if (a == null || !a.isHabit) continue;
      final tgt = activeHabitTarget(a);
      if (tgt > 0 && hp.value >= tgt) routines++;
    }
    final challenges = state.challengeWinsByDay[ymd] ?? 0;
    final gantt = state.ganttActionsByDay[ymd] ?? 0;
    return hours + routines * 2 + challenges * 5 + gantt;
  }

  static String _roman(int n) {
    const numerals = [
      [10, 'X'], [9, 'IX'], [5, 'V'], [4, 'IV'], [1, 'I'],
    ];
    var v = n;
    final sb = StringBuffer();
    for (final pair in numerals) {
      final value = pair[0] as int;
      final sym = pair[1] as String;
      while (v >= value) {
        sb.write(sym);
        v -= value;
      }
    }
    return sb.toString();
  }

  /// XP total (badges + actions), niveau + titre, bornes du palier courant.
  /// Niveaux 1-10 (Débutant→Élite) ; au-delà de 7000 : prestige Élite I/II/…
  /// par crans de 2000 XP (toujours un palier suivant).
  /// XP « historique » dérivé (ancien système, badges + actions cumulées).
  /// Sert uniquement à initialiser l'or à la migration (voir `seedGoldIfNeeded`).
  int legacyDerivedXp() {
    final badgeXp = state.earnedBadges.fold(0, (sum, b) => sum + _xpForBadge(b.id));
    return badgeXp + actionXp();
  }

  /// Seuil d'XP (or à vie) requis pour atteindre [level]. Gère le prestige.
  int _thresholdForLevel(int level) => GoldEconomy.thresholdForLevel(level);

  /// Titre d'un niveau (prestige Mythique I/II… au-delà du dernier palier nommé).
  String _titleForLevel(int level) {
    if (level <= 1) return _levelTitles.first;
    if (level <= GoldEconomy.levelThresholds.length) return _levelTitles[level - 1];
    return '${_levelTitles.last} ${_roman(level - GoldEconomy.levelThresholds.length)}';
  }

  int _levelFromXp(int xp) {
    const thresholds = GoldEconomy.levelThresholds;
    if (xp >= thresholds.last) {
      final prestige = (xp - thresholds.last) ~/ GoldEconomy.prestigeStep;
      return thresholds.length + prestige;
    }
    int level = 1;
    for (int i = thresholds.length - 1; i >= 0; i--) {
      if (xp >= thresholds[i]) {
        level = i + 1;
        break;
      }
    }
    return level;
  }

  /// Niveau ATTEINT par l'or à vie matérialisé (jours clos). Sert au grant du
  /// rang (`unlockedLevel`) à la migration/backfill — PAS le provisoire du jour.
  int earnedLevelFromXp() => _levelFromXp(state.goldLifetime);

  /// Idem mais EN INCLUANT les gains provisoires du jour (affichage live :
  /// éligibilité à révéler un niveau dès que la journée pousse au-dessus du seuil).
  int earnedLevelFromXpLive() =>
      _levelFromXp(state.goldLifetime + provisionalGoldToday());

  /// Niveau EFFECTIF = le plus haut niveau révélé (payé). Gate séquentiel :
  /// l'XP rend éligible, mais c'est `unlockedLevel` qui fait foi pour le rang,
  /// les titres et l'accès boutique.
  int effectiveLevel() => state.unlockedLevel < 1 ? 1 : state.unlockedLevel;

  ({int xp, int level, String title, int xpCurrent, int xpNext}) userLevelData() {
    // Live : on inclut les gains provisoires du jour pour que le total et la
    // barre de progression bougent en direct (matérialisés le lendemain). On
    // PLAFONNE au seuil du prochain niveau : une fois le palier atteint l'XP
    // affiche « plein → à révéler » et le surplus part visiblement en or (pas
    // d'overshoot type 262/30, y compris si du XP a été injecté en dev).
    final level = effectiveLevel();
    final next = _thresholdForLevel(level + 1);
    final raw = state.goldLifetime + provisionalGoldToday();
    final xp = raw > next ? next : raw;
    return (
      xp: xp,
      level: level,
      title: _titleForLevel(level),
      xpCurrent: _thresholdForLevel(level),
      xpNext: next,
    );
  }

  /// État de la révélation du prochain niveau (titre masqué tant que non payé).
  /// `pending` = l'XP suffit pour révéler le niveau suivant.
  ({bool pending, int nextLevel, int cost, bool affordable}) levelRevealInfo() {
    final eff = effectiveLevel();
    final next = eff + 1;
    final pending = earnedLevelFromXpLive() >= next;
    final cost = GoldEconomy.revealCost(next);
    return (
      pending: pending,
      nextLevel: next,
      cost: cost,
      affordable: state.gold >= cost,
    );
  }

  // ──────────────────────────────────────────────────────────────────────────

  // Score journalier pour un jour passé (daily habits uniquement).
  /// Score moyen sur une semaine (lundi → until, excluant les jours vides).
  double _weekScore(DateTime monday, {DateTime? until, ScoreCtx? ctx}) {
    final c = ctx ?? _scoreContext();
    final end = until ?? DateTime.now();
    final endDay = DateTime(end.year, end.month, end.day);
    double sum = 0;
    int count = 0;
    for (int i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      if (d.isAfter(endDay)) break;
      final hasRoutines = state.activeActivities.any((a) =>
          a.isHabit &&
          effectiveHabitFreq(a) == HabitFreq.daily &&
          dayQuotaFor(a) > 0);
      if (!hasRoutines) continue;
      sum += _dailyScoreFor(d, c);
      count++;
    }
    return count == 0 ? 0.0 : sum / count;
  }

  /// Score semaine courante, semaine précédente, et scores journaliers lun-dim.
  /// Les jours futurs ont la valeur -1 dans days7.
  ({double current, double previous, List<double> days7}) weeklyScoreData() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final prevMonday = monday.subtract(const Duration(days: 7));

    final ctx = _scoreContext();
    final current = _weekScore(monday, ctx: ctx);
    final previous = _weekScore(prevMonday,
        until: prevMonday.add(const Duration(days: 6)), ctx: ctx);

    final days7 = List.generate(7, (i) {
      final d = monday.add(Duration(days: i));
      if (d.isAfter(today)) return -1.0;
      return _dailyScoreFor(d, ctx);
    });

    return (current: current, previous: previous, days7: days7);
  }

  /// Signal de menace pour le jeu de territoire (accountability) : déclin de la
  /// DERNIÈRE semaine complète vs la précédente. Comparaison de deux semaines
  /// CLOSES → stable (pas le bruit d'une semaine courante partielle). `drop` =
  /// chute relative 0..1 (0 si semaine égale ou meilleure) ; `weekKey` = lundi de
  /// la semaine COURANTE (clé d'idempotence : un seul déclenchement par semaine) ;
  /// `hadData` = false si moins de 2 semaines exploitables (→ pas de menace).
  ({double drop, String weekKey, bool hadData}) territoryThreatSignal() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final lastMonday = thisMonday.subtract(const Duration(days: 7));
    final prevMonday = lastMonday.subtract(const Duration(days: 7));
    final ctx = _scoreContext();
    final lastWeek = _weekScore(lastMonday,
        until: lastMonday.add(const Duration(days: 6)), ctx: ctx);
    final prevWeek = _weekScore(prevMonday,
        until: prevMonday.add(const Duration(days: 6)), ctx: ctx);
    final weekKey = yyyymmdd(thisMonday);
    if (prevWeek <= 0 || lastWeek <= 0) {
      return (drop: 0.0, weekKey: weekKey, hadData: false);
    }
    final drop = ((prevWeek - lastWeek) / prevWeek).clamp(0.0, 1.0);
    return (drop: drop, weekKey: weekKey, hadData: true);
  }

  /// Score moyen par jour de la semaine sur les N dernières semaines.
  /// Index 0 = lundi, 6 = dimanche. -1 si pas de données.
  List<double> weekdayAverageScores({int weeks = 12}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final byWeekday = List.generate(7, (_) => <double>[]);
    final ctx = _scoreContext(days: weeks * 7);

    for (int i = 0; i < weeks * 7; i++) {
      final d = today.subtract(Duration(days: i));
      if (d.isAfter(today)) continue;
      final hasRoutines = state.activeActivities.any(
          (a) => a.isHabit && effectiveHabitFreq(a) == HabitFreq.daily);
      if (!hasRoutines) continue;
      byWeekday[d.weekday - 1].add(_dailyScoreFor(d, ctx));
    }

    return byWeekday.map((scores) {
      if (scores.isEmpty) return -1.0;
      return scores.reduce((a, b) => a + b) / scores.length;
    }).toList();
  }

  /// Contexte de calcul du score de productivité sur une fenêtre : référence
  /// "pleine journée" (p90 du standard propre de l'user) + minutes totales/jour
  /// + dimension temps active. Calculé UNE fois par lot de scores (heatmap = 84 j).
  ScoreCtx _scoreContext({int days = 84}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(Duration(days: days - 1));
    final end = today.add(const Duration(days: 1));

    // Temps total loggué par jour (somme de tous les domaines).
    final perDomain = timeMinutesPerDomainPerDay(start, end);
    final totalMin = <String, int>{};
    for (final dayMap in perDomain.values) {
      dayMap.forEach((ymd, m) => totalMin[ymd] = (totalMin[ymd] ?? 0) + m);
    }
    // Référence temps = p90 des jours actifs, planchée à 60 min (évite qu'une
    // seule courte journée ne rende la barre dérisoire).
    final timeRef =
        percentileOf(totalMin.values.toList(), 0.90).clamp(60.0, double.infinity);

    // Une dimension n'entre dans le score que si l'user la pratique sur la
    // fenêtre (sinon ne pas la pénaliser).
    return (
      timeRef: timeRef,
      totalMinByDay: totalMin,
      timeActive: totalMin.isNotEmpty,
    );
  }

  /// Scores journaliers des N derniers jours pour la heatmap.
  List<({String ymd, double score, bool hasData})> recentDailyScores(
      {int days = 84}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final ctx = _scoreContext(days: days);
    final hasRoutines = state.activeActivities
        .any((a) => a.isHabit && effectiveHabitFreq(a) == HabitFreq.daily);
    // Du contenu existe si l'user a des routines OU du temps loggué —
    // sinon la heatmap reste grise.
    final hasTracking = hasRoutines || ctx.totalMinByDay.isNotEmpty;

    return List.generate(days, (i) {
      final d = today.subtract(Duration(days: days - 1 - i));
      final ymd = yyyymmdd(d);
      final isFuture = d.isAfter(today);
      return (
        ymd: ymd,
        score: isFuture ? 0.0 : _dailyScoreFor(d, ctx),
        hasData: hasTracking && !isFuture,
      );
    });
  }

  double dailyScore(String ymd) {
    final parts = [
      int.parse(ymd.substring(0, 4)),
      int.parse(ymd.substring(4, 6)),
      int.parse(ymd.substring(6, 8)),
    ];
    return _dailyScoreFor(DateTime(parts[0], parts[1], parts[2]), _scoreContext());
  }

  /// Plancher par dimension dans la moyenne géométrique : une dimension à zéro
  /// tire le score vers le bas sans tout annuler.
  static const double _scoreFloor = 0.20;

  /// Score de productivité du jour = moyenne GÉOMÉTRIQUE des dimensions actives
  /// (routines / temps), chacune normalisée sur le standard propre de
  /// l'utilisateur (p90) puis planchée à [_scoreFloor]. La géométrique valorise
  /// l'équilibre : être bon partout bat cartonner sur une seule dimension, et
  /// négliger une dimension coûte plus qu'avec une moyenne simple.
  double _dailyScoreFor(DateTime day, ScoreCtx ctx) {
    final d = DateTime(day.year, day.month, day.day);
    final ymd = yyyymmdd(d);

    int routinesDone = 0, routinesTotal = 0;
    for (final act in state.activeActivities.where((a) => a.isHabit)) {
      if (effectiveHabitFreq(act) != HabitFreq.daily) continue;
      final quota = dayQuotaFor(act);
      if (quota <= 0) continue;
      routinesTotal++;
      if (habitValueOn(act.id, d) >= quota) routinesDone++;
    }

    double cap1(double v) => v > 1.0 ? 1.0 : v;
    final scores = <double>[];
    if (routinesTotal > 0) scores.add(cap1(routinesDone / routinesTotal));
    if (ctx.timeActive) scores.add(cap1((ctx.totalMinByDay[ymd] ?? 0) / ctx.timeRef));

    if (scores.isEmpty) return 0.0;
    if (scores.length == 1) return scores.first; // une seule dimension : pas de plancher
    final product = scores.fold<double>(
        1.0, (p, s) => p * (s < _scoreFloor ? _scoreFloor : s));
    return math.pow(product, 1.0 / scores.length).toDouble();
  }

  String _fmtHmShort(int mins) {
    if (mins < 60) return '${mins}min';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
  }

  /// Sous-scores de productivité d'AUJOURD'HUI par dimension active, pour la
  /// triade visuelle. La dimension active la plus basse porte isFocus = true
  /// (le levier qui fera le plus monter le score géométrique du jour).
  List<DimScore> todayDimensionScores() {
    final ctx = _scoreContext();
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day);
    final ymd = yyyymmdd(d);

    final raw = <({String key, String label, double score, String detail})>[];

    int rDone = 0, rTotal = 0;
    for (final act in state.activeActivities.where((a) => a.isHabit)) {
      if (effectiveHabitFreq(act) != HabitFreq.daily) continue;
      final quota = dayQuotaFor(act);
      if (quota <= 0) continue;
      rTotal++;
      if (habitValueOn(act.id, d) >= quota) rDone++;
    }
    if (rTotal > 0) {
      raw.add((
        key: 'routines',
        label: 'Routines',
        score: (rDone / rTotal).clamp(0.0, 1.0),
        detail: '$rDone/$rTotal',
      ));
    }
    if (ctx.timeActive) {
      final mins = ctx.totalMinByDay[ymd] ?? 0;
      raw.add((
        key: 'time',
        label: 'Temps',
        score: (mins / ctx.timeRef).clamp(0.0, 1.0),
        detail: _fmtHmShort(mins),
      ));
    }
    if (raw.isEmpty) return const [];
    var minScore = 2.0;
    for (final r in raw) {
      if (r.score < minScore) minScore = r.score;
    }
    final result = <DimScore>[];
    var focusUsed = false;
    for (final r in raw) {
      final isFocus = !focusUsed && raw.length > 1 && r.score == minScore;
      if (isFocus) focusUsed = true;
      result.add((
        key: r.key,
        label: r.label,
        score: r.score,
        detail: r.detail,
        isFocus: isFocus,
      ));
    }
    return result;
  }

  /// Seuil sous lequel une dimension "décroche" → ORION en parle dans son brief.
  static const double _leverThreshold = 0.60;

  /// Snapshot sérialisable de la productivité d'aujourd'hui, écrit dans Firestore
  /// pour qu'ORION (Cloud Function) coache le « levier du jour ». Le levier n'est
  /// renseigné QUE si la dimension la plus faible décroche (< [_leverThreshold]).
  Map<String, dynamic> productivitySnapshot() {
    final now = DateTime.now();
    final ymd = yyyymmdd(DateTime(now.year, now.month, now.day));
    final dims = todayDimensionScores();

    Map<String, dynamic>? lever;
    for (final d in dims) {
      if (d.isFocus && d.score < _leverThreshold) {
        lever = {
          'key': d.key,
          'label': d.label,
          'detail': d.detail,
          'score': d.score,
        };
      }
    }

    return {
      'date': ymd,
      'score': dailyScore(ymd),
      'dimensions': [
        for (final d in dims)
          {
            'key': d.key,
            'label': d.label,
            'score': d.score,
            'detail': d.detail,
            'isFocus': d.isFocus,
          }
      ],
      'lever': lever,
    };
  }

  /// Vérifie tous les paliers et ajoute les badges manquants dans `state.earnedBadges`.
  /// Retourne la liste des badges nouvellement débloqués.
  /// [ganttDoneCount] = nombre total de tâches Gantt validées (passé depuis main).
  List<EarnedBadge> checkAndAwardBadges({int ganttDoneCount = 0}) {
    final today = yyyymmdd(DateTime.now());
    final now = DateTime.now();
    final newBadges = <EarnedBadge>[];

    void award(BadgeId id, {String? habitId}) {
      if (state.earnedBadges
          .any((b) => b.id == id && b.habitId == habitId)) return;
      final badge = EarnedBadge(id: id, habitId: habitId, earnedAt: today);
      state.earnedBadges.add(badge);
      newBadges.add(badge);
    }

    // --- Streaks par routine quotidienne ---
    for (final act in state.activeActivities.where((a) => a.isHabit)) {
      if (effectiveHabitFreq(act) != HabitFreq.daily) continue;
      final streak = habitCurrentStreak(act.id);
      if (streak >= 3) award(BadgeId.streak3, habitId: act.id);
      if (streak >= 7) award(BadgeId.streak7, habitId: act.id);
      if (streak >= 21) award(BadgeId.streak21, habitId: act.id);
      if (streak >= 66) award(BadgeId.streak66, habitId: act.id);
      if (streak >= 100) award(BadgeId.streak100, habitId: act.id);
    }

    // --- Tâches Gantt validées (historique total) ---
    if (ganttDoneCount >= 10)    award(BadgeId.actions10);
    if (ganttDoneCount >= 50)    award(BadgeId.actions50);
    if (ganttDoneCount >= 100)   award(BadgeId.actions100);
    if (ganttDoneCount >= 200)   award(BadgeId.actions200);
    if (ganttDoneCount >= 300)   award(BadgeId.actions300);
    if (ganttDoneCount >= 500)   award(BadgeId.actions500);
    if (ganttDoneCount >= 750)   award(BadgeId.actions750);
    if (ganttDoneCount >= 1000)  award(BadgeId.actions1000);
    if (ganttDoneCount >= 1500)  award(BadgeId.actions1500);
    if (ganttDoneCount >= 2000)  award(BadgeId.actions2000);
    if (ganttDoneCount >= 3000)  award(BadgeId.actions3000);
    if (ganttDoneCount >= 5000)  award(BadgeId.actions5000);
    if (ganttDoneCount >= 7500)  award(BadgeId.actions7500);
    if (ganttDoneCount >= 10000) award(BadgeId.actions10000);

    // --- Score journalier (basé sur les routines uniquement) ---
    final routineSummary = routineProgressSummaryForCurrentPeriod();
    final scoreDone = routineSummary.reached;
    final scoreTotal = routineSummary.total;

    if (scoreTotal > 0 && scoreDone >= scoreTotal) {
      award(BadgeId.scoreFirst100);

      // Vérifie N jours consécutifs passés à 80%+
      final scoreCtx = _scoreContext();
      bool consecutiveDaysAt80(int days) {
        final base = DateTime(now.year, now.month, now.day);
        for (int i = 1; i <= days; i++) {
          if (_dailyScoreFor(base.subtract(Duration(days: i)), scoreCtx) <
              0.80) {
            return false;
          }
        }
        return true;
      }

      if (consecutiveDaysAt80(7)) award(BadgeId.score7dAt80);
      if (consecutiveDaysAt80(30)) award(BadgeId.score30dAt80);
    }

    return newBadges;
  }

  /// Routine « sur 7 jours » (2026-11-19) : ses jours tenus, avance comprise ; null = chaque jour.
  Set<String>? _rollingHeld(Activity a) =>
      isRollingRoutine(a) ? rollingHeldDays(a, state.habitHits, DateTime.now(), dayStartMin: dayStartMin) : null;

  /// Où en est une routine « sur 7 jours » aujourd'hui ; null = routine « chaque jour ».
  /// Une routine « rattrapable » a aussi la sienne : sa cible du jour, sans avance, et ses jours à rattraper.
  RoutineCover? routineCoverOf(Activity a) => isCatchUpRoutine(a)
      ? routineCover(a, state.habitHits, DateTime.now(), dayStartMin: dayStartMin, frozen: frozenOf(a.id))
      : null;

  /// Ce que la routine quotidienne demande AUJOURD'HUI : sa cible, ou ce que
  /// l'avance des 6 jours passés laisse à faire (0 = couverte).
  int routineAskedToday(Activity a) => routineCoverOf(a)?.dayTarget ?? routineDayTargetOf(a);

  /// Nombre de jours consécutifs où le quota est atteint (en partant d'aujourd'hui ou d'hier).
  /// Retourne 0 pour les routines hebdo/mensuelles.
  /// Longueur de série se terminant le jour [anchor] (inclus s'il est fait/gelé).
  /// Sert au gain d'or croissant avec la série (cohérent avec habitCurrentStreak).
  int habitStreakEndingOn(String habitId, DateTime anchor) {
    final act = state.activeActivities.firstWhereOrNull((a) => a.id == habitId);
    if (act == null || effectiveHabitFreq(act) != HabitFreq.daily) return 0;
    final quota = dayQuotaFor(act);
    if (quota <= 0) return 0;
    final held = _rollingHeld(act);
    final fixed = isCatchUpRoutine(act) ? repairedOf(act) : const <String>{};
    DateTime d = DateTime(anchor.year, anchor.month, anchor.day);
    int streak = 0;
    while (streak < 3650) {
      final ymd = yyyymmdd(d);
      if (fixed.contains(ymdOf(d)) || (held != null ? held.contains(ymdOf(d)) : habitValueOn(habitId, d) >= act.targetOnYmd(ymdOf(d)))) {
        streak++;
        d = d.subtract(const Duration(days: 1));
      } else if (state.goldGelDays.contains('${habitId}_$ymd')) {
        d = d.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return streak;
  }

  int habitCurrentStreak(String habitId) => habitStreakInfo(habitId).streak;

  /// Série + joker hebdomadaire automatique (utils/streak_logic.dart) : un
  /// jour raté par semaine glissante ne casse pas la série.
  StreakInfo habitStreakInfo(String habitId, {DateTime? today}) {
    const none = StreakInfo(streak: 0, jokerDay: null, jokerAvailable: true);
    final act = state.activeActivities.firstWhereOrNull((a) => a.id == habitId);
    if (act == null || effectiveHabitFreq(act) != HabitFreq.daily) return none;
    final quota = dayQuotaFor(act);
    if (quota <= 0) return none;
    final held = _rollingHeld(act);
    final fixed = isCatchUpRoutine(act) ? repairedOf(act) : const <String>{};
    return computeStreak(
      today: today ?? DateTime.now(),
      reached: (d) => fixed.contains(ymdOf(d)) || (held != null ? held.contains(ymdOf(d)) : habitValueOn(habitId, d) >= act.targetOnYmd(ymdOf(d))),
      frozen: (d) => state.goldGelDays.contains('${habitId}_${yyyymmdd(d)}'),
    );
  }

  /// Meilleur streak jamais atteint (jours consécutifs avec quota atteint).
  /// Retourne 0 pour les routines hebdo/mensuelles.
  int habitBestStreak(String habitId) {
    final act = state.activeActivities.firstWhereOrNull((a) => a.id == habitId);
    if (act == null || effectiveHabitFreq(act) != HabitFreq.daily) return 0;

    final quota = dayQuotaFor(act);
    if (quota <= 0) return 0;

    final ymds = state.habitProgress
        .where((h) => h.activityId == habitId)
        .map((h) => h.yyyymmdd)
        .toSet()
        .toList()
      ..sort();

    if (ymds.isEmpty) return 0;

    int best = 0;
    int current = 0;
    DateTime? prev;

    for (final ymd in ymds) {
      final day = DateTime(
        int.parse(ymd.substring(0, 4)),
        int.parse(ymd.substring(4, 6)),
        int.parse(ymd.substring(6, 8)),
      );
      if (habitValueOn(habitId, day) >= act.targetOnYmd(ymdOf(day))) {
        if (prev != null && day.difference(prev).inDays == 1) {
          current++;
        } else {
          current = 1;
        }
        if (current > best) best = current;
      } else {
        current = 0;
      }
      prev = day;
    }

    return best;
  }

// Cible semaine (affichage)
  int weekTargetFrom(Activity a) {
    final f = a.habitFreq ?? HabitFreq.monthly;
    final t = a.habitTarget ?? 1;
    switch (f) {
      case HabitFreq.daily:
        return t * 7;
      case HabitFreq.weekly:
        return t;
      case HabitFreq.monthly:
        return (t / 4).ceil(); // approx 4 semaines
    }
  }

// Cible mois (affichage)
  int monthTargetFrom(Activity a) {
    final f = a.habitFreq ?? HabitFreq.monthly;
    final t = a.habitTarget ?? 1;
    switch (f) {
      case HabitFreq.daily:
        return t * 30;
      case HabitFreq.weekly:
        return t * 4; // approx 4 semaines
      case HabitFreq.monthly:
        return t;
    }
  }

// A-t-on atteint la cible active (selon la fréquence actuelle) ?
  bool habitReached(Activity a) {
    final f = a.habitFreq ?? HabitFreq.monthly;

    int target;
    int done;

    if (f == HabitFreq.daily) {
      target = dayQuotaFor(a);
      done = habitSliding(a.id, 1).done;
    } else if (f == HabitFreq.weekly) {
      target = weekTargetFrom(a);
      done = habitSliding(a.id, 7).done;
    } else {
      target = monthTargetFrom(a);
      done = habitSliding(a.id, 30).done;
    }

    return target > 0 && done >= target;
  }

// Cible active (selon la fréquence courante de la routine)
  int activeHabitTarget(Activity a) {
    final f = a.habitFreq ?? HabitFreq.monthly; // défaut raisonnable
    switch (f) {
      case HabitFreq.daily:
        return dayQuotaFor(a); // ex: 1/jour
      case HabitFreq.weekly:
        return weekTargetFrom(a); // ex: 1/sem
      case HabitFreq.monthly:
        return monthTargetFrom(a); // ex: 4/mois
    }
  }

// Réalisé à date sur la fenêtre active (1, 7 ou 30 jours)
  int activeHabitDone(Activity a) {
    final f = a.habitFreq ?? HabitFreq.monthly;
    switch (f) {
      case HabitFreq.daily:
        return habitSliding(a.id, 1).done;
      case HabitFreq.weekly:
        return habitSliding(a.id, 7).done;
      case HabitFreq.monthly:
        return habitSliding(a.id, 30).done;
    }
  }

  /// Somme des cibles actives pour un domaine (ou tous si null).
  int sumHabitTarget(String? domainId, int days) {
    // on choisit le mode : si days=1 → daily, si 7 → weekly, si 30 → monthly
    return state.activeActivities
        .where((a) => a.isHabit && (domainId == null || a.domainId == domainId))
        .fold<int>(0, (sum, a) {
      final freq = effectiveHabitFreq(a);
      int perDay;
      switch (freq) {
        case HabitFreq.daily:
          perDay = effectiveHabitTarget(a);
          break;
        case HabitFreq.weekly:
          perDay = (effectiveHabitTarget(a) / 7).ceil();
          break;
        case HabitFreq.monthly:
          perDay = (effectiveHabitTarget(a) / 30).ceil();
          break;
      }
      return sum + perDay * days;
    });
  }

  /// Taux d'adhérence quotidien sur les N derniers jours (valeur 0.0–1.0 par jour).
  /// Utilisé pour afficher l'évolution en mini-barres dans l'AppBar.
  List<double> habitDailyAdherenceRates(int days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dailyTarget = sumHabitTarget(null, 1);
    if (dailyTarget <= 0) return List.filled(days, 0.0);

    return List.generate(days, (i) {
      final day = today.subtract(Duration(days: days - 1 - i));
      int done = 0;
      for (final a in state.activeActivities.where((a) => a.isHabit)) {
        done += habitValueOn(a.id, day);
      }
      return (done / dailyTarget).clamp(0.0, 1.0);
    });
  }

  /// Somme des réalisés sur N jours pour un domaine.
  int sumHabitDone(String? domainId, int days) {
    final r = lastNDays(days); // [now - days, now)
    final acts = state.activeActivities.where(
      (a) => a.isHabit && (domainId == null || a.domainId == domainId),
    );

    int done = 0;
    for (final a in acts) {
      done += habitSumForRange(a.id, r.start, r.end);
    }
    return done;
  }
}

class DashboardDomainOrder {
  final Map<String, double> scoreByDomain;
  final Map<String, bool> haloReachedByDomain;
  final List<Domain> sortedDomains;
  final Map<String, int> rankByDomain;

  DashboardDomainOrder({
    required this.scoreByDomain,
    required this.haloReachedByDomain,
    required this.sortedDomains,
    required this.rankByDomain,
  });
}

class SuggestedActivity {
  final Activity activity;
  final int remainingMin;
  final int doneMin;

  SuggestedActivity({
    required this.activity,
    required this.remainingMin,
    required this.doneMin,
  });
}

// =====================================================
// ===================  EXTENSIONS  ====================
// =====================================================

/// Valeur d'un report annulé dans `routinePushedByYmd` (voir `routinePushed`).
const kPushCleared = '-';

extension TodayLogic on AppLogic {
  Set<String> nowSkippedSet(String ymd) =>
      (state.nowSkippedByYmd[ymd] ?? const <String>[]).toSet();

  Set<String> nowDoneSet(String ymd) =>
      (state.nowDoneByYmd[ymd] ?? const <String>[]).toSet();

  // ── Journée gagnée (utils/day_win.dart) ─────────────────────────────────

  DayGoal get dayGoal => DayGoal(state.dayGoalRoutines, state.dayGoalBlocks);

  void setDayGoal(DayGoal g, DateTime today) {
    state.dayGoalRoutines = g.routines;
    state.dayGoalBlocks = g.blocks;
    state.dayGoalSince = ymdKey(today);
    onChange();
  }

  /// Routines quotidiennes atteintes ce jour (quota atteint) ∪ validées ✅.
  int routinesReachedOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final validated = nowDoneSet(yyyymmdd(d));
    var n = 0;
    for (final a in state.activeActivities) {
      if (!a.isHabit || effectiveHabitFreq(a) != HabitFreq.daily) continue;
      final q = dayQuotaFor(a);
      if ((q > 0 && habitValueOn(a.id, d) >= q) || validated.contains(a.id)) n++;
    }
    return n;
  }

  /// Jour « au repos » : un week-end sans aucune trace d'usage (ni session,
  /// ni routine) — enjambé par la série, jamais compté comme perdu.
  bool dayIdle(DateTime day) {
    if (day.weekday < 6) return false;
    final d0 = DateTime(day.year, day.month, day.day);
    final d1 = d0.add(const Duration(days: 1));
    final hasSession = state.sessions.any((s) => !s.startAt.isBefore(d0) && s.startAt.isBefore(d1));
    if (hasSession) return false;
    return !state.habitHits.any((h) => !h.ts.isBefore(d0) && h.ts.isBefore(d1));
  }

  /// Marque la journée gagnée (idempotent) ; true si c'est nouveau.
  bool markDayWon(DateTime day) {
    final k = ymdKey(day);
    if (state.wonDays.contains(k)) return false;
    state.wonDays.add(k);
    onChange();
    return true;
  }

  int dayWinStreak(DateTime today) =>
      wonStreak(wonDays: state.wonDays.toSet(), today: today, isIdle: dayIdle);

  /// À l'ouverture d'un jour : deux journées perdues d'affilée → un cran de
  /// moins, sans rien demander. Retourne le nouveau seuil si descendu.
  DayGoal? adaptDayGoalOnOpen(DateTime today) {
    final next = stepDownIfNeeded(
        goal: dayGoal,
        today: today,
        wonDays: state.wonDays.toSet(),
        isIdle: dayIdle,
        since: state.dayGoalSince);
    if (next == null) return null;
    setDayGoal(next, today);
    return next;
  }

  void setNowSkipped(String ymd, Set<String> ids) {
    state.nowSkippedByYmd[ymd] = ids.toList();
    onChange();
  }

  /// Série en cours d'une routine (jours atteints, rallumés, gelés), pour le message du « Pas aujourd'hui ».
  int currentSeriesOf(Activity a) =>
      routineSeries(a, state.habitHits, DateTime.now(), dayStartMin: dayStartMin, bridged: bridgedOf(a.id), frozen: frozenOf(a.id)).current;

  /// Message à montrer après « Pas aujourd'hui » sur [a] (`utils/not_today.dart`).
  String notTodayMessage(Activity a) =>
      notTodayLine(a.name, series: currentSeriesOf(a), daily: a.isHabit && a.habitFreq == HabitFreq.daily);

  /// Routines quotidiennes écartées « pas aujourd'hui » dans la journée vécue (pas de braise ce soir).
  int excusedRoutinesToday() {
    final ids = nowDoneSet(livedYmdNow);
    return state.activeActivities.where((a) => a.isHabit && a.habitFreq == HabitFreq.daily && ids.contains(a.id)).length;
  }

  void setNowDone(String ymd, Set<String> ids) {
    state.nowDoneByYmd[ymd] = ids.toList();
    onChange();
  }

  /// Vue Routines : reports du jour routine → moment (« Cet après-midi »).
  /// Reports du jour (routine → moment). Un report annulé est gardé en base
  /// sous la valeur [kPushCleared] : la fusion entre appareils fait primer le
  /// local par routine, une simple suppression ressusciterait le report.
  Map<String, String> routinePushed(String ymd) => {
        for (final e in state.routinePushedByYmd[ymd] ?? const <String>[])
          if (e.contains(':') && e.substring(e.indexOf(':') + 1) != kPushCleared)
            e.substring(0, e.indexOf(':')): e.substring(e.indexOf(':') + 1),
      };


  void setRoutinePushed(String ymd, Map<String, String> pushed) {
    final cleared = {
      for (final e in state.routinePushedByYmd[ymd] ?? const <String>[])
        if (e.endsWith(':$kPushCleared')) e.substring(0, e.indexOf(':')),
    }..removeAll(pushed.keys);
    state.routinePushedByYmd[ymd] = [
      for (final e in pushed.entries) '${e.key}:${e.value}',
      for (final id in cleared) '$id:$kPushCleared',
    ];
    onChange();
  }

  /// Annule le report d'une routine : elle revient dans son moment.
  void clearRoutinePushed(String ymd, String routineId) {
    final pushed = routinePushed(ymd)..remove(routineId);
    final raw = [for (final e in pushed.entries) '${e.key}:${e.value}'];
    for (final e in state.routinePushedByYmd[ymd] ?? const <String>[]) {
      if (e.endsWith(':$kPushCleared') && !e.startsWith('$routineId:')) raw.add(e);
    }
    raw.add('$routineId:$kPushCleared');
    state.routinePushedByYmd[ymd] = raw;
    onChange();
  }

  void setSortTodayByDashboard(bool v) {
    state.sortTodayByDashboard = v;
    onChange();
  }

  String? _domainIdOfSession(Session s) {
    final a = state.activeActivities.firstWhere(
      (x) => x.id == s.activityId,
      orElse: () => Activity(domainId: '', name: '', habitTarget: 1),
    );
    return a.domainId.isEmpty ? null : a.domainId;
  }

  Map<String, Duration> timeTotalsByDomain(DateTime start, DateTime end) {
    final totals = <String, Duration>{};

    for (final s in state.sessions) {
      final domainId = _domainIdOfSession(s);
      if (domainId == null) continue;

      final st = s.startAt;
      final en = s.endAt ?? DateTime.now();

      // pas d'intersection
      if (en.isBefore(start) || st.isAfter(end)) continue;

      final a = st.isBefore(start) ? start : st;
      final b = en.isAfter(end) ? end : en;

      if (!b.isAfter(a)) continue;

      totals[domainId] = (totals[domainId] ?? Duration.zero) + b.difference(a);
    }

    return totals;
  }

  DashboardDomainOrder computeDashboardDomainOrder({
    DateTime? now,
    double haloReachedThreshold = 0.85, // mets ta valeur réelle si besoin
  }) {
    final t = now ?? DateTime.now();

    final todayStart = DateTime(t.year, t.month, t.day);
    final todayEnd = t;

    final start24 = t.subtract(const Duration(hours: 24));
    final end24 = t;

    final start7 = todayStart.subtract(const Duration(days: 7));
    final end7 = todayStart; // exclut aujourd’hui (comme ton dashboard)

    final totalsTodayAll = timeTotalsByDomain(todayStart, todayEnd);
    final totals24All = timeTotalsByDomain(start24, end24);
    final totals7All = timeTotalsByDomain(start7, end7);

    final scoreByDomain = <String, double>{};
    final haloReachedByDomain = <String, bool>{};

    for (final d in state.activeDomains) {
      final hoursToday = (totalsTodayAll[d.id]?.inMinutes ?? 0) / 60.0;
      final hours24 = (totals24All[d.id]?.inMinutes ?? 0) / 60.0;

      final avgWeekHoursPerDay =
          ((totals7All[d.id]?.inMinutes ?? 0) / 60.0) / 7.0;

      final denom = avgWeekHoursPerDay;

      final big = denom > 0 ? (hours24 / denom).clamp(0.0, 1.0) : 0.0;
      final outer = denom > 0 ? (hoursToday / denom).clamp(0.0, 1.0) : 0.0;

      scoreByDomain[d.id] = (big - outer).abs();
      haloReachedByDomain[d.id] = outer >= haloReachedThreshold;
    }

    final sortedDomains = [...state.activeDomains]..sort((a, b) {
        final aReached = haloReachedByDomain[a.id] ?? false;
        final bReached = haloReachedByDomain[b.id] ?? false;

        if (aReached != bReached) return aReached ? 1 : -1;

        final sa = scoreByDomain[a.id] ?? 0.0;
        final sb = scoreByDomain[b.id] ?? 0.0;
        return sb.compareTo(sa);
      });

    final rankByDomain = {
      for (var i = 0; i < sortedDomains.length; i++) sortedDomains[i].id: i,
    };

    return DashboardDomainOrder(
      scoreByDomain: scoreByDomain,
      haloReachedByDomain: haloReachedByDomain,
      sortedDomains: sortedDomains,
      rankByDomain: rankByDomain,
    );
  }

  List<Domain> sortDomainsLikeDashboard({
    required Map<String, double> scoreByDomain,
    required Map<String, bool> haloReachedByDomain,
  }) {
    final sorted = [...state.activeDomains]..sort((a, b) {
        final aReached = haloReachedByDomain[a.id] ?? false;
        final bReached = haloReachedByDomain[b.id] ?? false;

        // 1) non atteint -> en haut
        if (aReached != bReached) {
          return aReached ? 1 : -1;
        }

        // 2) score desc
        final sa = scoreByDomain[a.id] ?? 0.0;
        final sb = scoreByDomain[b.id] ?? 0.0;
        return sb.compareTo(sa);
      });

    return sorted;
  }

  Map<String, int> domainRankFromSorted(List<Domain> sorted) {
    return {for (var i = 0; i < sorted.length; i++) sorted[i].id: i};
  }

  Map<String, int> dashboardDomainRank({
    required Map<String, double> scoreByDomain,
    required Map<String, bool> haloReachedByDomain,
  }) {
    final sorted = sortDomainsLikeDashboard(
      scoreByDomain: scoreByDomain,
      haloReachedByDomain: haloReachedByDomain,
    );
    return domainRankFromSorted(sorted);
  }

  Activity? shoppingActivity() {
    for (final a in state.activeActivities) {
      if (!a.isHabit && a.role == ActivityRole.shopping) {
        return a;
      }
    }
    return null;
  }

  void clearNowSkippedFor(String ymd) {
    state.nowSkippedByYmd.remove(ymd);
    onChange();
  }

  void clearNowDoneFor(String ymd) {
    state.nowDoneByYmd.remove(ymd);
    onChange();
  }

// Option pratique : tout remettre visible
  void clearNowHiddenFor(String ymd) {
    state.nowSkippedByYmd.remove(ymd);
    state.nowDoneByYmd.remove(ymd);
    onChange();
  }

  Map<String, Duration> timeTotalsByActivity(
    DateTime start,
    DateTime endExcl,
  ) {
    final Map<String, Duration> totals = {};

    for (final s in state.sessions) {
      final DateTime sStart = s.startAt;
      final DateTime sEnd = s.endAt ?? DateTime.now();

      // hors fenêtre → skip
      if (sEnd.isBefore(start) || !sStart.isBefore(endExcl)) {
        continue;
      }

      // clamp dans la fenêtre
      final DateTime a = sStart.isBefore(start) ? start : sStart;
      final DateTime b = sEnd.isAfter(endExcl) ? endExcl : sEnd;

      if (!b.isAfter(a)) continue;

      final dur = b.difference(a);

      totals[s.activityId] = (totals[s.activityId] ?? Duration.zero) + dur;
    }

    return totals;
  }

  SuggestedActivity? suggestedCatchUpTimeByRemainingToday({
    Domain? domain, // null = tous domaines
    bool excludeCourses = true,
  }) {
    final domainId = domain?.id;

    final base = state.activeActivities
        .where((a) =>
            !a.isHabit &&
            a.goalMin > 0 &&
            (domainId == null || a.domainId == domainId))
        .toList();

    bool excluded(Activity a) =>
        excludeCourses && a.name.trim().toLowerCase() == 'courses';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final totalsToday = timeTotalsByActivity(today, now);

    final candidates = <SuggestedActivity>[];

    for (final a in base) {
      if (excluded(a)) continue;
      // ✅ EXCLUSION SNOOZE
      if (isActivitySnoozed(a.id, now)) continue;

      final doneMin = totalsToday[a.id]?.inMinutes ?? 0;
      final remaining = a.goalMin - doneMin;

      if (remaining <= 0) continue;

      candidates.add(SuggestedActivity(
        activity: a,
        remainingMin: remaining,
        doneMin: doneMin,
      ));
    }

    candidates.sort((x, y) {
      final c1 = x.remainingMin.compareTo(y.remainingMin);
      if (c1 != 0) return c1;
      return y.doneMin.compareTo(x.doneMin);
    });

    final best = candidates.first;

    return best;
  }

  Activity? suggestedCatchUpActivity({
    Domain? domain, // null = tous les domaines
    required bool isHabitsTab,
    bool excludeCourses = true,
    double snap = 0.95,
  }) {
    final String? domainId = domain?.id;

    // --- base (exactement comme ton écran) ---
    final base = isHabitsTab
        ? state.activeActivities
            .where((a) =>
                a.isHabit && (domainId == null || a.domainId == domainId))
            .toList()
        : state.activeActivities
            .where((a) =>
                !a.isHabit && (domainId == null || a.domainId == domainId))
            .toList();

    if (base.isEmpty) return null;

    // Exclusion "Courses" (simple MVP)
    bool isExcluded(Activity a) {
      if (!excludeCourses) return false;
      return a.name.trim().toLowerCase() == 'courses';
    }

    if (isHabitsTab) {
      // ---- HABITS : même logique que ton écran ----
      final notReached = <Activity>[];

      for (final a in base) {
        if (isExcluded(a)) continue;
        if (!habitReached(a)) notReached.add(a);
      }

      // tri “proche de 100% en haut”
      int cmpByExit(Activity x, Activity y) {
        double ratio(Activity a) {
          final tgt = activeHabitTarget(a);
          if (tgt <= 0) return 0.0;
          final done = activeHabitDone(a);
          return (done / tgt).clamp(0.0, 1.0);
        }

        return (1 - ratio(x)).compareTo(1 - ratio(y));
      }

      notReached.sort(cmpByExit);
      return notReached.isEmpty ? null : notReached.first;
    } else {
      // ---- TIME : même logique que ton écran ----
      final cache = <String, bool>{};

      bool reached(Activity a) => cache.putIfAbsent(
            a.id,
            () => isTimeReachedByAvg7(
              this,
              a,
              sessions: state.sessions,
              snap: snap,
            ),
          );

      final under = base.where((a) => !isExcluded(a) && !reached(a)).toList();

      // ⚠️ Ici ton écran ne trie pas explicitement under,
      // donc pour être "identique", on garde l'ordre de base.
      // Si tu veux le même tri que l'écran "À rattraper" (si tu en ajoutes un),
      // tu le mets ici aussi.

      return under.isEmpty ? null : under.first;
    }
  }

  void rolloverUndone({DateTime? now}) {
    // DayPlanItem supprimé — plus de rollover à faire
  }

  int avgMinutesPerDayInclToday(int days, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);

    final start =
        today.subtract(Duration(days: days - 1)); // inclut aujourd’hui
    final end = today.add(const Duration(days: 1)); // demain exclu

    final totals = timeTotalsByDomain(start, end);
    final totalMin = totals.values.fold<int>(0, (a, d) => a + d.inMinutes);

    return (totalMin / days.toDouble()).round();
  }

// (optionnel pour la sheet)
  int totalMinutesInclToday(int days, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);

    final start = today.subtract(Duration(days: days - 1));
    final end = today.add(const Duration(days: 1));

    final totals = timeTotalsByDomain(start, end);
    return totals.values.fold<int>(0, (a, d) => a + d.inMinutes);
  }

  double avg7HoursPerDayCached() {
    final t = DateTime.now();
    final key = "${t.year}-${t.month}-${t.day}";
    if (_avg7CacheDayKey == key && _avg7CacheValue != null)
      return _avg7CacheValue!;
    final v = avg7HoursPerDay(now: t);
    _avg7CacheDayKey = key;
    _avg7CacheValue = v;
    return v;
  }

  String fmtMinutesPerDay(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    return "${h}h${m.toString().padLeft(2, '0')}/j";
  }

  String fmtPct24(int mins) {
    final pct = ((mins / 1440.0) * 100).round();
    return "$pct%";
  }

  int avg7MinutesPerDayInclToday({DateTime? now}) {
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);

    final start = today
        .subtract(const Duration(days: 6)); // inclut aujourd’hui => 7 jours
    final end = DateTime(t.year, t.month, t.day)
        .add(const Duration(days: 1)); // demain exclu

    final totals = timeTotalsByDomain(start, end);
    final totalMin = totals.values.fold<int>(0, (a, d) => a + d.inMinutes);

    return (totalMin / 7.0).round(); // minute près
  }

  double avg7HoursPerDay({DateTime? now}) {
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);

    final start7 = today.subtract(const Duration(days: 7));
    final end7 = today; // exclut aujourd’hui

    final totals7 = timeTotalsByDomain(start7, end7);
    final total7Dur =
        totals7.values.fold<Duration>(Duration.zero, (a, b) => a + b);

    final activeDays = totals7.values.where((d) => d > Duration.zero).length;
    if (activeDays == 0) return 0.0;

    return (total7Dur.inMinutes / 60.0) / activeDays;
  }

  List<int> minutesByHourLast24(DateTime now) {
    final t = now;

    DateTime floorToHour(DateTime d) =>
        DateTime(d.year, d.month, d.day, d.hour);

    // ✅ Axe horaire calendaire :
    // - dernière barre = heure courante (ex: 22:00 -> 23:00)
    // - première barre = heure courante - 23h
    final currentHour = floorToHour(t);
    final base = currentHour.subtract(const Duration(hours: 23));
    final windowStart = base;
    final windowEnd = currentHour.add(const Duration(hours: 1));

    final bins = List<int>.filled(24, 0);

    for (final s in state.sessions) {
      final start = s.startAt;
      final end = s.endAt ?? t;

      // clamp à la fenêtre [base .. currentHour+1h)
      final s0 = start.isAfter(windowStart) ? start : windowStart;
      final s1 = end.isBefore(windowEnd) ? end : windowEnd;
      if (!s0.isBefore(s1)) continue;

      var cur = s0;

      while (cur.isBefore(s1)) {
        final hStart = floorToHour(cur);
        final hEnd = hStart.add(const Duration(hours: 1));
        final chunkEnd = s1.isBefore(hEnd) ? s1 : hEnd;

        final minutes = chunkEnd.difference(cur).inMinutes;
        if (minutes > 0) {
          final idx = hStart.difference(base).inHours;
          if (idx >= 0 && idx < 24) {
            bins[idx] += minutes;
            if (bins[idx] > 60) bins[idx] = 60; // sécurité
          }
        }

        cur = chunkEnd;
      }
    }

    return bins;
  }

  // Retourne le domainId dominant (le plus de minutes) pour chacune des 24 heures.
  // null = aucune session dans cette heure.
  List<String?> domainByHourLast24(DateTime now) => domainMinutesByHourLast24(now).map((map) {
        if (map.isEmpty) return null;
        return map.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
      }).toList();

  /// Minutes par domaine pour chacune des 24 dernières heures (la dernière =
  /// l'heure en cours) : barres empilées de la pilule et de la feuille 24 h.
  List<Map<String, int>> domainMinutesByHourLast24(DateTime now) {
    final t = now;
    DateTime floorToHour(DateTime d) =>
        DateTime(d.year, d.month, d.day, d.hour);

    final currentHour = floorToHour(t);
    final base = currentHour.subtract(const Duration(hours: 23));
    final windowEnd = currentHour.add(const Duration(hours: 1));

    final activityDomain = {
      for (final a in state.activeActivities) a.id: a.domainId
    };

    // Par heure : domainId → minutes
    final bins = List<Map<String, int>>.generate(24, (_) => {});

    for (final s in state.sessions) {
      final domainId = activityDomain[s.activityId] ?? '';
      if (domainId.isEmpty) continue;

      final start = s.startAt;
      final end = s.endAt ?? t;
      final s0 = start.isAfter(base) ? start : base;
      final s1 = end.isBefore(windowEnd) ? end : windowEnd;
      if (!s0.isBefore(s1)) continue;

      var cur = s0;
      while (cur.isBefore(s1)) {
        final hStart = floorToHour(cur);
        final hEnd = hStart.add(const Duration(hours: 1));
        final chunkEnd = s1.isBefore(hEnd) ? s1 : hEnd;
        final minutes = chunkEnd.difference(cur).inMinutes;
        if (minutes > 0) {
          final idx = hStart.difference(base).inHours;
          if (idx >= 0 && idx < 24) {
            bins[idx][domainId] = (bins[idx][domainId] ?? 0) + minutes;
          }
        }
        cur = chunkEnd;
      }
    }

    return bins;
  }

  // ── Blocs journaliers ──────────────────────────────────────────────────────

  bool isBlockDisabledForDay(String blockId, String ymd) {
    return (state.disabledBlocksByYmd[ymd] ?? []).contains(blockId);
  }

  void toggleBlockDisabledForDay(String blockId, String ymd) {
    final list = state.disabledBlocksByYmd[ymd] ??= [];
    if (list.contains(blockId)) {
      list.remove(blockId);
    } else {
      list.add(blockId);
    }
    onChange();
  }

  // Trouve le bloc associé à l'activité en cours via la chaîne
  // timer → linkedActivityId → routine → block.activityIds
  DayBlock? blockForRunningActivity(String ymd) {
    final running = runningActivity();
    if (running == null) return null;

    // Routines qui ont cette activité comme timer lié
    final linkedRoutines = state.activeActivities
        .where((a) => a.isHabit && a.linkedActivityId == running.id)
        .toList();

    if (linkedRoutines.isEmpty) return null;

    // Cherche le bloc qui contient l'une de ces routines.
    // Si ce bloc est désactivé pour aujourd'hui, on le réactive
    // automatiquement — lancer le timer est un signal d'intention explicite.
    final sorted = [...state.blocks]..sort((a, b) => a.order.compareTo(b.order));
    for (final block in sorted) {
      final hasRoutine =
          linkedRoutines.any((r) => block.activityIds.contains(r.id));
      if (!hasRoutine) continue;
      if (isBlockDisabledForDay(block.id, ymd)) {
        toggleBlockDisabledForDay(block.id, ymd); // réactive
      }
      return block;
    }

    return null;
  }

  void createBlock(String name, {String? emoji}) {
    final maxOrder = state.blocks.isEmpty
        ? 0
        : state.blocks.map((b) => b.order).reduce(math.max) + 1;
    state.blocks.add(DayBlock(name: name, emoji: emoji, order: maxOrder));
    onChange();
  }

  void deleteBlock(String blockId) {
    state.blocks.removeWhere((b) => b.id == blockId);
    onChange();
  }

  void updateBlock(String blockId,
      {String? name,
      String? emoji,
      bool clearEmoji = false,
      int? startHour,
      int? startMinute,
      bool clearStartTime = false}) {
    final b = state.blocks.firstWhereOrNull((b) => b.id == blockId);
    if (b == null) return;
    if (name != null) b.name = name;
    if (clearEmoji) {
      b.emoji = null;
    } else if (emoji != null) {
      b.emoji = emoji;
    }
    if (clearStartTime) {
      b.startHour = null;
      b.startMinute = null;
    } else if (startHour != null) {
      b.startHour = startHour;
      b.startMinute = startMinute ?? 0;
    }
    onChange();
  }

  void reorderBlocks(int oldIndex, int newIndex) {
    final sorted = [...state.blocks]..sort((a, b) => a.order.compareTo(b.order));
    if (newIndex > oldIndex) newIndex--;
    final b = sorted.removeAt(oldIndex);
    sorted.insert(newIndex, b);
    for (int i = 0; i < sorted.length; i++) {
      sorted[i].order = i;
    }
    onChange();
  }

  void addActivityToBlock(String blockId, String activityId) {
    final b = state.blocks.firstWhereOrNull((b) => b.id == blockId);
    if (b == null) return;
    if (!b.activityIds.contains(activityId)) b.activityIds.add(activityId);
    onChange();
  }

  void removeActivityFromBlock(String blockId, String activityId) {
    final b = state.blocks.firstWhereOrNull((b) => b.id == blockId);
    if (b == null) return;
    b.activityIds.remove(activityId);
    onChange();
  }

}

// =====================================================
// =================  OUTILS ANNEXES  ==================
// =====================================================

class FocusItem {
  final String kind; // 'time' | 'habit' | 'goal'
  final double score;
  final String reason;
  final Activity? activity;
  final Duration? timeDeficit;
  final int? habitDeficit;
  final String? titleOverride;
  final String? subtitleOverride;

  FocusItem({
    required this.kind,
    required this.score,
    required this.reason,
    this.activity,
    this.timeDeficit,
    this.habitDeficit,
    this.titleOverride,
    this.subtitleOverride,
  });
}

// Auto-tune “intelligent” (respecte manualTarget, cooldown)
List<TuneChange> autoTuneHabit(AppLogic l, Activity a, {DateTime? now}) {
  final res = <TuneChange>[];
  if (!a.isHabit || (a.autoTune == false) || (a.manualTarget == true))
    return res;

  final t = now ?? DateTime.now();
  if (a.lastTuneAt != null && t.difference(a.lastTuneAt!).inDays < 7)
    return res;

  final freq = l.effectiveHabitFreq(a);
  int target = l.effectiveHabitTarget(a);

  final w = l.habitSliding(a.id, 7).done;
  final m = l.habitSliding(a.id, 30).done;

  bool changed = false;

  int clampMin(int v) => v < 1 ? 1 : v;

  if (freq == HabitFreq.monthly) {
    if (m >= target + 1) {
      target += 1;
      changed = true;
    }
    if (!changed && target >= 4) {
      a.habitFreq = HabitFreq.weekly;
      target = (target / 4.0).ceil();
      changed = true;
    }
  } else if (freq == HabitFreq.weekly) {
    if (w >= target + 1) {
      target += 1;
      changed = true;
    }
    if (!changed && target >= 6) {
      a.habitFreq = HabitFreq.daily;
      target = 1;
      changed = true;
    }
  } else {
    // daily : optionnel (on garde simple)
  }

  if (!changed) {
    final p = l.habitPeriod(a, now: t);
    if (p.ratio < 0.6 && target > 1) {
      target -= 1;
      changed = true;
    }
  }

  if (changed) {
    a.habitTarget = clampMin(target);
    a.lastTuneAt = t;
    l.onChange();
    res.add(TuneChange(a.id, 'auto-tune → ${a.habitFreq} x${a.habitTarget}'));
  }
  return res;
}

void autoTuneHabitFrom30d(AppLogic l, Activity act) {
  if (!act.isHabit || act.manualTarget == true) return;

  final done30 = l.habitSliding(act.id, 30).done;

  // Calculs sur 30 jours
  final dailyTarget = (done30 / 30.0).floor(); // 30 -> 1/j ; 60 -> 2/j
  final weeklyTarget = (done30 / 4.0).floor(); // ≈ 4 semaines sur 30j

  // 1) Daily si possible
  if (dailyTarget >= 1) {
    act.habitFreq = HabitFreq.daily;
    act.habitTarget = dailyTarget; // >= 1
    return;
  }

  // 2) Weekly seulement si >= 1
  if (weeklyTarget >= 1) {
    act.habitFreq = HabitFreq.weekly;
    act.habitTarget = weeklyTarget; // >= 1
    return;
  }

  // 3) Sinon Monthly (minimum 1)
  act.habitFreq = HabitFreq.monthly;
  act.habitTarget = math.max(1, done30);
}

// Hausse immédiate si >120% de la période active (respecte manualTarget)
void autoTuneHabitImmediate(AppLogic l, Activity a) {
  if (!a.isHabit || (a.manualTarget == true)) return;

  final freq = l.effectiveHabitFreq(a);
  final target = l.effectiveHabitTarget(a);
  if (target <= 0) return;

  int done;
  switch (freq) {
    case HabitFreq.daily:
      done = l.habitSliding(a.id, 1).done;
      break;
    case HabitFreq.weekly:
      done = l.habitSliding(a.id, 7).done;
      break;
    case HabitFreq.monthly:
      done = l.habitSliding(a.id, 30).done;
      break;
  }

  final ratio = target > 0 ? (done / target) : 0.0;

  if (ratio >= 1.20) {
    int newTarget;
    if (freq == HabitFreq.monthly) {
      if (done >= 4) {
        a.habitFreq = HabitFreq.weekly;
        a.habitTarget = 1;
        return;
      }
      newTarget = (done / 0.95).ceil();
      if (newTarget < target + 1) newTarget = target + 1;
      a.habitTarget = newTarget;
      return;
    }
    if (freq == HabitFreq.weekly) {
      if (done >= 7) {
        a.habitFreq = HabitFreq.daily;
        a.habitTarget = 1;
        return;
      }
      newTarget = (done / 0.95).ceil();
      if (newTarget < target + 1) newTarget = target + 1;
      a.habitTarget = newTarget;
      return;
    }
    // daily
    newTarget = (done / 0.95).ceil();
    if (newTarget < target + 1) newTarget = target + 1;
    a.habitTarget = newTarget;
  }
}

// ---------- Utilitaires ----------
int _roundTo5(num x) => (x / 5.0).round() * 5;

// ---------- Sliding helpers pour domaines/graphs ----------
extension SlidingProgress on AppLogic {
  double timePct(String activityId, DateTime start, DateTime end, int days) {
    final doneMin = totalForRangeByActivity(activityId, start, end).inMinutes;
    final goalDay =
        state.activeActivities.firstWhere((a) => a.id == activityId).goalMin;
    final target = goalDay * days;
    if (target <= 0) return 0.0;
    return doneMin / target;
  }
}


class StepButton extends StatelessWidget {
  const StepButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 22),
        ),
      ),
    );
  }
}

class MiniHistogram30d extends StatelessWidget {
  const MiniHistogram30d({
    super.key,
    required this.values,
    this.maxValue,
    this.highlightLast = true,
    this.color,
  });

  final List<double> values;
  final double? maxValue;
  final bool highlightLast;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final barColor = color ?? cs.primary.withOpacity(0.9);
    return CustomPaint(
      painter: _MiniHistogramPainter(
        values: values,
        maxValue: maxValue,
        color: barColor.withOpacity(0.7),
        baseColor: cs.onSurface.withOpacity(0.12),
        highlightColor: barColor,
        highlightLast: highlightLast,
      ),
      size: Size.infinite,
    );
  }
}

class _MiniHistogramPainter extends CustomPainter {
  _MiniHistogramPainter({
    required this.values,
    required this.color,
    required this.baseColor,
    required this.highlightColor,
    required this.highlightLast,
    this.maxValue,
  });

  final List<double> values;
  final Color color;
  final Color baseColor;
  final Color highlightColor;
  final bool highlightLast;
  final double? maxValue;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    final basePaint = Paint()
      ..color = baseColor
      ..strokeWidth = 1;

    final baselineY = size.height - 1;
    canvas.drawLine(
        Offset(0, baselineY), Offset(size.width, baselineY), basePaint);

    double vmax = maxValue ?? values.fold<double>(0, (m, v) => v > m ? v : m);
    if (vmax <= 0) vmax = 1.0;

    final n = values.length;
    final gap = 2.0;
    final barW = ((size.width - gap * (n - 1)) / n).clamp(1.0, 999.0);

    for (int i = 0; i < n; i++) {
      final v = values[i];
      final t = (v / vmax).clamp(0.0, 1.0);

      double h = t * (size.height - 2);
      if (v > 0 && h < 2) h = 2;

      final x = i * (barW + gap);
      final y = size.height - h;

      final isLast = highlightLast && i == n - 1;

      final paint = Paint()
        ..color = (v <= 0)
            ? baseColor.withOpacity(0.45)
            : (isLast ? highlightColor : color);

      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barW, h),
        const Radius.circular(2),
      );

      canvas.drawRRect(r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniHistogramPainter old) {
    if (old.values.length != values.length) return true;
    if (old.maxValue != maxValue) return true;
    if (old.highlightLast != highlightLast) return true;
    for (int i = 0; i < values.length; i++) {
      if (old.values[i] != values[i]) return true;
    }
    return false;
  }
}

class _AppLogicListenable implements Listenable {
  final AppLogic logic;
  _AppLogicListenable(this.logic);
  @override
  void addListener(VoidCallback listener) => logic.addListener(listener);
  @override
  void removeListener(VoidCallback listener) => logic.removeListener(listener);
}

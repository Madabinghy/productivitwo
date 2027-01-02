import 'package:productivitwo_v1/gamification_flags.dart';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:math' as math;
import 'package:productivitwo_v1/now_choice_now.dart';
import 'package:productivitwo_v1/utils/activity_cards.dart';
import 'package:productivitwo_v1/utils/block_colors.dart';
import 'package:productivitwo_v1/utils/now_choice.dart';
import 'package:productivitwo_v1/widgets/activity_card_view.dart';
import 'package:productivitwo_v1/widgets/now_choice_line.dart';
import 'package:productivitwo_v1/widgets/mode_glyph.dart' show ModeGlyph;
import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/widgets/season_widgets.dart' show SeasonBilanCard, showSeasonBilanSheet;
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/utils/week_priority.dart' show WeekPriority;
import 'package:productivitwo_v1/utils/parole.dart';
import 'package:productivitwo_v1/widget_service.dart';
import 'package:productivitwo_v1/widgets/objective_readings_card.dart' show noteReadingQuick;
import 'package:productivitwo_v1/widgets/acquired_view.dart' show AcquiredPrompts;
import 'package:productivitwo_v1/utils/game_rules.dart';
import 'package:productivitwo_v1/widgets/info_dot.dart';
import 'package:productivitwo_v1/widgets/deep_work_sheet.dart' show showDeepWorkSheet;
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/badge_center.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart';
import 'package:productivitwo_v1/widgets/badge_gallery_screen.dart';
import 'package:productivitwo_v1/widgets/objectives_day_view.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/widgets/focused_action_create.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/widgets/project_fiche_sheet.dart' show showProjectFiche;
import 'package:productivitwo_v1/utils/domain_colors.dart';
import 'package:productivitwo_v1/utils/duration_fmt.dart';
import 'package:productivitwo_v1/utils/actions_logic.dart' show focusToday, isFocusedOn, kFlowTaskId;
import 'package:productivitwo_v1/utils/day_win.dart';
import 'package:productivitwo_v1/utils/engagement_stats.dart';
import 'package:productivitwo_v1/utils/morning_three.dart';
import 'package:productivitwo_v1/utils/today_logic.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/utils/objective_day.dart';
import 'package:productivitwo_v1/utils/objective_progress.dart';
import 'package:productivitwo_v1/utils/objective_trajectory.dart' show isReadingDue;
import 'package:productivitwo_v1/widgets/fiche.dart';
import 'package:productivitwo_v1/widgets/chain_screen.dart';
import 'package:productivitwo_v1/utils/objective_end.dart' show endedObjectives, isObjectiveEnded;
import 'package:productivitwo_v1/utils/routine_cover.dart' show livedMinutesOn;
import 'package:productivitwo_v1/utils/lived_day.dart' show livedDate, livedDayStart, mergeLivedDay, nextYmd;
import 'package:productivitwo_v1/utils/evening_ledger.dart';
import 'package:productivitwo_v1/widgets/daily_schedule_view.dart';
import 'package:productivitwo_v1/widgets/block_tray.dart';
import 'package:productivitwo_v1/widgets/day_timeline_view.dart';
import 'package:productivitwo_v1/widgets/gcal_settings_sheet.dart';
import 'package:productivitwo_v1/widgets/focus_screen.dart';
import 'package:productivitwo_v1/widgets/next_actions_section.dart' show showCreateActionOrProjectSheet;
import 'package:productivitwo_v1/widgets/now_card.dart';
import 'package:productivitwo_v1/widgets/now_coach_zone.dart';
import 'package:productivitwo_v1/widgets/plan_day_screen.dart';
import 'package:productivitwo_v1/widgets/routine_detail_sheet.dart';
import 'package:productivitwo_v1/widgets/routine_chain_screen.dart';
import 'package:productivitwo_v1/widgets/routines_day_view.dart';
import 'package:productivitwo_v1/widgets/stakes_section.dart';
import 'package:productivitwo_v1/run_session_store.dart' show RunSessionStore;
import 'package:productivitwo_v1/utils/guerilla.dart' show kGuerillaKind;
import 'package:productivitwo_v1/utils/offensive.dart' show kOffensiveKind;
import 'package:productivitwo_v1/widgets/guerilla_screen.dart' show kGuerillaAccent, showGuerillaScreen;
import 'package:productivitwo_v1/widgets/offensive_screen.dart' show kOffensiveAccent, showOffensiveScreen;
import 'package:productivitwo_v1/widgets/sniper_screen.dart' show kSniperAccent, showSniperScreen;
import 'package:productivitwo_v1/widgets/card_reveal.dart' show CardRevealPrompt;
import 'package:productivitwo_v1/utils/sniper.dart' show SniperPlan, SniperScope, kSniperKind;
import 'package:productivitwo_v1/sniper_now.dart';
import 'package:productivitwo_v1/utils/run_session.dart' show PendingRun;
import 'package:productivitwo_v1/widgets/sniper_scope.dart' show MagRound, SniperModeTile, sniperRounds;
import 'package:productivitwo_v1/utils/mode.dart' show DayMode;
import 'package:productivitwo_v1/widgets/plan_screen.dart' show showPlanScreen, kPlanAccent;
import 'package:productivitwo_v1/widgets/mode_sheet.dart' show ModePill;
import 'package:productivitwo_v1/widgets/pending_run_card.dart';
import 'package:productivitwo_v1/widgets/recharge_card.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isSleepName, bedtimePrompt;
import 'package:productivitwo_v1/widgets/watch_minimums_sheet.dart';
import 'package:productivitwo_v1/widgets/minimum_view.dart' show ClimbCard, MinimumCard, minimumTile, showMinimumSheet;
import 'package:productivitwo_v1/widgets/embers_view.dart' show LostYesterdaySection;
import 'package:productivitwo_v1/utils/palier_colors.dart' show kPalierGreen, kPalierAmber;
import 'package:productivitwo_v1/widgets/dashboard_tiles.dart';
import 'package:productivitwo_v1/catalog/catalog_art.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';
import 'package:productivitwo_v1/widgets/workshop_sheet.dart';
import 'package:productivitwo_v1/widgets/udarnik_view.dart';
import 'package:productivitwo_v1/widgets/rank_story_view.dart';
import 'package:productivitwo_v1/utils/rank_story.dart';
import 'package:productivitwo_v1/catalog/rank_story.dart';
import 'package:productivitwo_v1/widgets/routine_catalog_screen.dart' show showRoutineCatalog;
import 'package:productivitwo_v1/utils/dashboard_tiles.dart';
import 'package:productivitwo_v1/utils/stakes.dart';
import 'package:productivitwo_v1/widgets/action_focus_screen.dart' show showActionFocusScreen;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:productivitwo_v1/utils/now_pick.dart' show kNowPostponeWarn, kNowSnoozeMin, postponesCleared;
import 'package:productivitwo_v1/utils/week_review.dart';
import 'package:productivitwo_v1/widgets/miracle_passage.dart' show MiraclePassageCard;
import 'package:productivitwo_v1/widgets/week_review_screen.dart' show showWeekReviewScreen, WeekReviewCard, WeekIntentionCard;
import 'package:productivitwo_v1/widgets/freedom_screens.dart' show PendingUrgeCard;
import 'package:productivitwo_v1/utils/modules.dart';
import 'package:productivitwo_v1/utils/active_sides.dart' show wellActivityIds;
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/hours_rank_now.dart' show hoursRankNow, rankStoryNow, sleepAheadNow, weekHoursNow, weekPriorityNow;
import 'package:productivitwo_v1/hours_rank_store.dart';
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart' show showSummitCard;
import 'package:productivitwo_v1/widgets/card_page.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show WeekHoursHero, hoursKindColor, showWeekHoursSheet;
import 'package:productivitwo_v1/utils/module_journey.dart';
import 'package:productivitwo_v1/widgets/coach_messages.dart';
import 'package:productivitwo_v1/widgets/coach_step_card.dart';
import 'package:productivitwo_v1/widgets/module_proposal_card.dart';

/// Onglet « Aujourd'hui » : carte MAINTENANT (bloc en cours + chrono) en tête,
/// puis le programme horaire du jour, avec bascule vers « Demain » pour
/// préparer la journée suivante (planif du lendemain).
class TodayView extends StatefulWidget {
  final AppLogic logic;
  final FirestoreSync? sync; // segment Objectifs (2026-10) : lecture des objectifs
  final BadgeCenter? badges; // lot 3 : signal « Badge obtenu », une fois
  // Lancer un bloc (▶) : démarre le chrono de la tâche/activité liée + focus.
  final void Function(ScheduleBlock block)? onLaunch;
  // Tap sur un bloc issu d'une source → ouvre sa fiche (tâche/routine/activité).
  final void Function(ScheduleBlock block)? onOpenSource;
  // Onglet réellement affiché ? Transmis aux vues pour que l'auto-scroll
  // « maintenant » (one-shot) attende la première ouverture visible.
  final bool visible;
  // Carte MAINTENANT (handoff iOS 2026-09) : session/minuteur en cours et
  // callbacks de l'écran principal. `onNowLaunch` lance sans changer d'onglet.
  final Project? focusProject;
  final ProjectTask? focusTask;
  final DateTime? countdownEndsAt;
  final int? countdownTotalSec;
  final void Function(ScheduleBlock block)? onNowLaunch;
  final VoidCallback? onStopTimer;

  /// Arrête le chrono et son minuteur sans demander « c'était pour quoi ? » : la page d'une carte le sait déjà.
  final VoidCallback? onStopQuiet;
  final VoidCallback? onStopCountdown;
  final VoidCallback? onOpenRoutines;
  final VoidCallback? onOpenActivities;

  /// L'objectif du moment, avec les activités qui le font avancer.
  final void Function(WeekHours h, WeekPriority goal)? onOpenGoal;
  // PR 2 : onglet unique — tâche en retard → fiche projet ; résumé du jour ;
  // défi ORION de la carte coach ; minuteur d'une routine (« Le meilleur à faire »).
  final void Function(Project project, ProjectTask task)? onOpenTask;
  /// Tuiles du tableau de bord (lot 3) : ouvrir l'onglet Actions / Projets.
  final VoidCallback? onOpenActions;

  /// Ouvre « Mon coach » (carte de l'étape qui reste avec son coach).
  final VoidCallback? onOpenCoach;
  final VoidCallback? onOpenProjects;
  final void Function(Activity activity, int minutes)? onStartTimed;
  /// Modes et coups (lot 2) : lancer un bloc avec un minuteur (« 10 min, malgré tout »).
  final void Function(ScheduleBlock block, int minutes)? onNowLaunchTimed;

  const TodayView(
      {super.key,
      required this.logic,
    this.badges,
    this.sync,
      this.onLaunch,
      this.onOpenSource,
      this.visible = true,
      this.focusProject,
      this.focusTask,
      this.countdownEndsAt,
      this.countdownTotalSec,
      this.onNowLaunch,
      this.onStopTimer,
      this.onStopQuiet,
      this.onStopCountdown,
      this.onOpenRoutines,
      this.onOpenCoach,
      this.onOpenActivities,
    this.onOpenGoal,
      this.onOpenTask,
      this.onOpenActions,
      this.onOpenProjects,
      this.onStartTimed,
      this.onNowLaunchTimed});

  @override
  State<TodayView> createState() => TodayViewState();
}

class TodayViewState extends State<TodayView> {
  bool _showTomorrow = false;
  // Programme du jour : UNIQUE abonnement de l'onglet (carte MAINTENANT,
  // en-tête « n / N blocs · restantes », zone coach).
  StreamSubscription<DailySchedule?>? _schedSub, _nextSub;
  DailySchedule? _schedule, _dayDoc, _nextDoc;
  String _schedDate = '';
  // Ouvertures de l'onglet (déclencheur n° 1 de la question d'état, 24a).
  final List<DateTime> _tabOpens = [];
  // Timeline 24 h (façon Calendar) ⇄ liste compacte. La timeline est l'outil
  // de planification (drag, resize, ajout au créneau) ; la liste — vue par
  // DÉFAUT (demande user) — donne la journée d'un coup d'œil et se coche vite.
  // Le choix est persisté par appareil : l'app rouvre dans la dernière vue.
  static const _timelinePrefKey = 'today_view_timeline';
  // « Une carte, une fiche » (lot 4, 2026-10) : plus de segment Actions ·
  // Routines · Objectifs — Routines et Objectifs sont deux lignes « en
  // parallèle » sous le programme, dont la fiche héberge la vue du moment.
  List<StrategicObjective> _objectives = const [];
  bool _timeline = false;
  bool _syncing = false;
  // Badges obtenus depuis la dernière ouverture (lot 3) : montrés une fois.
  List<BadgeState> _badgeSignals = const [];
  // Scroll de la page — la jauge-minimap saute la timeline à l'heure tapée.
  final _scroll = ScrollController();
  Timer? _gaugeTick;
  /// « Pas maintenant » : enjeux repoussés (clé → fin, ms) et nombre de reports par clé.
  Map<String, int> _nowSnooze = {};
  Map<String, int> _nowPostpones = {};
  /// Dernier report par clé (ms) : un chrono de 5 min ou un +1 APRÈS lui remet le compteur à zéro.
  Map<String, int> _nowPostponedAt = {};
  static const _kNowSnooze = 'now_snooze';
  static const _kNowPostpones = 'now_postpones';
  static const _kNowPostponedAt = 'now_postponed_at';

  @override
  void initState() {
    super.initState();
    _loadBadgeSignals();
    HoursRankStore.load();
    widget.sync?.fetchDayWindow().then((w) {
      if (mounted && w.endMin != _dayEndMin) setState(() => _dayEndMin = w.endMin);
    }).catchError((_) {});
    widget.sync?.fetchStrategicObjectives().then((all) {
      if (mounted) setState(() => _objectives = all);
    }).catchError((_) {});
    SharedPreferences.getInstance().then((p) {
      final saved = p.getBool(_timelinePrefKey);
      if (saved != null && mounted && saved != _timeline) {
        setState(() => _timeline = saved);
      }
      final morning = p.getString(_kMorningDismissed);
      final skip = p.getString(_kProjectSkipped);
      if (skip != null && mounted) setState(() => _projectSkippedRaw = skip);
      if (mounted) setState(() => _morningDismissedYmd = morning);
      Map<String, int> readMap(String k) {
        try {
          final raw = jsonDecode(p.getString(k) ?? '{}') as Map;
          return {for (final e in raw.entries) '${e.key}': (e.value as num).toInt()};
        } catch (_) {
          return {};
        }
      }
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final snooze = readMap(_kNowSnooze)..removeWhere((_, until) => until <= nowMs);
      if (mounted) {
        setState(() {
          _nowSnooze = snooze;
          _nowPostpones = readMap(_kNowPostpones);
          _nowPostponedAt = readMap(_kNowPostponedAt);
        });
        _clearPostpones();
      }
    });
    _subscribeSchedule();
    if (widget.visible) _tabOpens.add(DateTime.now());
    // Journée gagnée : à l'ouverture, deux journées perdues d'affilée font
    // redescendre le seuil d'un cran (sans rien demander).
    widget.logic.adaptDayGoalOnOpen(DateTime.now());
    // La jauge suit le chrono en cours + le trait « maintenant » ; passage de
    // minuit → le stream bascule sur le nouveau jour.
    _gaugeTick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      if (widget.logic.livedTodayYmd != _schedDate) _subscribeSchedule();
      _clearPostpones();
      if (!_showTomorrow) setState(() {});
    });
  }

  @override
  void didUpdateWidget(TodayView old) {
    super.didUpdateWidget(old);
    if (!old.visible && widget.visible) _tabOpens.add(DateTime.now());
  }

  @override
  void dispose() {
    _gaugeTick?.cancel();
    _schedSub?.cancel();
    _nextSub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _subscribeSchedule() {
    _schedSub?.cancel();
    _schedDate = widget.logic.livedTodayYmd;
    _tabOpens.clear();
    _nextSub?.cancel();
    _dayDoc = null;
    _nextDoc = null;
    // Journée vécue : le doc du lendemain apporte les blocs de la nuit.
    void recompose() {
      final merged = mergeLivedDay(_schedDate, _dayDoc, _nextDoc, widget.logic.dayStartMin);
      setState(() => _schedule = merged);
      widget.logic.todayBlocks = merged?.blocks ?? [];
      widget.badges?.liveToday = merged;
      // Widgets iOS (Journée parfaite, Maintenant…) : un bloc coché se voit tout de suite.
      WidgetService.update(widget.logic);
    }
    _schedSub = FirestoreSync().streamDailySchedule(_schedDate).listen((s) {
      if (!mounted) return;
      _dayDoc = s;
      recompose();
    });
    _nextSub = FirestoreSync().streamDailySchedule(nextYmd(_schedDate)).listen((s) {
      if (!mounted) return;
      _nextDoc = s;
      recompose();
    });
  }

  // « Le matin en trois choses » fermé à la main → plus ce jour-là.
  static const _kMorningDismissed = 'morning_three_dismissed';
  // Tuile PROJETS : projets « passés » aujourd'hui (« ymd|id,id »), jour vécu.
  static const _kProjectSkipped = 'project_tile_skipped';
  String? _projectSkippedRaw;

  Set<String> get _projectSkipped {
    final raw = _projectSkippedRaw;
    if (raw == null) return const {};
    final parts = raw.split('|');
    if (parts.length != 2 || parts[0] != widget.logic.livedTodayYmd || parts[1].isEmpty) return const {};
    return parts[1].split(',').toSet();
  }

  Future<void> _skipProjectToday(String id) async {
    final raw = '${widget.logic.livedTodayYmd}|${{..._projectSkipped, id}.join(',')}';
    setState(() => _projectSkippedRaw = raw);
    final p = await SharedPreferences.getInstance();
    await p.setString(_kProjectSkipped, raw);
  }

  /// Tuile PROJETS : la fiche du projet du moment, avec ses DÉCISIONS ; à la
  /// fermeture la tuile se recalcule (un autre projet, ou le même s'il reste
  /// le plus pertinent).
  Future<void> _openProjectTile(String? id) async {
    final p = widget.logic.currentProjects.where((x) => x.id == id).firstOrNull;
    if (p == null) {
      widget.onOpenProjects?.call();
      return;
    }
    final st = widget.logic.state;
    await showProjectFiche(context,
        project: p,
        allProjects: widget.logic.currentProjects,
        domains: st.activeDomains,
        activities: st.activeActivities,
        sessions: st.sessions,
        sync: widget.sync,
        logic: widget.logic,
        onStartTimer: (act, project, task) => widget.logic.start(act.id, taskId: task.id),
        onSkipToday: () => _skipProjectToday(p.id),
        actionsOpenFocus: true);
    if (mounted) setState(() {});
  }
  String? _morningDismissedYmd;


  Future<void> _dismissMorning(DateTime now) async {
    final k = ymdKey(now);
    setState(() => _morningDismissedYmd = k);
    final p = await SharedPreferences.getInstance();
    await p.setString(_kMorningDismissed, k);
  }


  /// « Le matin en trois choses » : avant 9 h, bloc clé + routine en retard +
  /// action en retard la plus ancienne. Disparaît dès qu'une des trois est
  /// faite, à 9 h, ou d'un ✕ pour la journée.
  Widget? _morningCard(ColorScheme cs, DateTime now, Color text3) {
    if (!isMorningWindow(now) || _morningDismissedYmd == ymdKey(now)) return null;
    final logic = widget.logic;
    final st = logic.state;
    final blocks = _liveBlocks;
    bool reached(Activity a) {
      final q = logic.dayQuotaFor(a);
      return q > 0 && logic.habitValueOn(a.id, now) >= q;
    }
    final three = MorningThree(
      keyBlock: keyBlockOf(blocks),
      routine: laggingRoutineOf(st.activeActivities,
          weekDone: (a) => rollingStatFor(a, st.habitHits)?.done ?? 0,
          weekTarget: (a) => rollingStatFor(a, st.habitHits)?.target ?? 0,
          reachedToday: reached),
      overdue: oldestOverdueOf(logic.currentProjects, now),
    );
    if (three.count < 2) return null;
    // Une des trois faite → la carte a joué son rôle.
    if (blocks.any((b) => b.status == 'done')) return null;
    final dark = cs.brightness == Brightness.dark;
    final primary = dark ? kBPrimary : cs.primary;
    final surface = dark ? kBSurface : cs.surface;
    final alert = dark ? kBAlert : cs.error;
    String hm(int min) =>
        '${(min ~/ 60).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}';

    Widget row(IconData icon, Color color, String title, String sub, VoidCallback? onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.onSurface)),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: text3)),
                ]),
              ),
              if (onTap != null) Icon(Icons.chevron_right, size: 18, color: text3),
            ]),
          ),
        );

    final b = three.keyBlock;
    final r = three.routine;
    final o = three.overdue;
    final launch = widget.onNowLaunch ?? widget.onLaunch;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.onSurface.withOpacity(.08)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.wb_twilight_rounded, size: 14, color: text3),
          const SizedBox(width: 6),
          Expanded(
            child: Text('AUJOURD\'HUI, TROIS CHOSES',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.3, color: text3)),
          ),
          IconButton(
            tooltip: 'Pas aujourd\'hui',
            visualDensity: VisualDensity.compact,
            onPressed: () => _dismissMorning(now),
            icon: Icon(Icons.close, size: 16, color: text3),
          ),
        ]),
        if (b != null)
          row(Icons.play_circle_outline, primary, b.title,
              '${hm(blockStartMin(b))} → ${hm(blockEndMin(b))} · le bloc clé',
              launch == null || (b.projectId == null && b.activityId == null) ? null : () => launch(b)),
        if (r != null)
          row(Icons.repeat_rounded, dark ? kBAttention : Colors.orange.shade700, r.name,
              'la routine la plus en retard cette semaine',
              () => showRoutineSheet(context, logic: logic, habitId: r.id, day: now,
                  onSaved: () { if (mounted) setState(() {}); })),
        if (o != null)
          row(Icons.flag_outlined, alert, o.task.title,
              '${o.project.title} · en retard depuis le ${o.task.endDate!.day}/${o.task.endDate!.month.toString().padLeft(2, '0')}',
              widget.onOpenTask == null ? null : () => widget.onOpenTask!(o.project, o.task)),
      ]),
    );
  }


  List<ScheduleBlock> get _liveBlocks =>
      (_schedule?.blocks ?? const <ScheduleBlock>[])
          .where((b) => b.status != 'deleted')
          .toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

  /// Navigation programmée vers l'onglet (lancement, widget, Siri…) : la carte
  /// MAINTENANT est en tête, on y revient.
  /// Ouvertures depuis une notification (`main.dart`, `_onNotificationTap`).
  void openProgramSheet() => _openProgramSheet();
  void openPerfectDaySheet() => _openPerfectDaySheet();
  void openStakesSheet() => _openStakesSheet();

  void scrollToTop() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(0,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 🗑 « Reprogrammer la journée » (réveil tardif, maladie, imprévu) :
  /// retire les blocs RESTANTS d'aujourd'hui (soft-delete — le fait reste,
  /// les miroirs Google Agenda et ce qui est fait ne bougent pas), puis
  /// rouvre la planification depuis maintenant (étape « tes blocs d'abord »
  /// incluse, cache ignoré : les contraintes viennent de changer).
  Future<void> _replanToday() async {
    final today = widget.logic.livedTodayYmd;
    final sync = FirestoreSync();
    final sched = await sync.fetchDailySchedule(today);
    final pending = (sched?.blocks ?? const <ScheduleBlock>[])
        .where((b) => b.status == 'pending' && b.gcalEventId == null)
        .toList();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reprogrammer la journée ?'),
        content: Text(pending.isEmpty
            ? 'Rien à retirer — on repart directement sur une '
                'planification depuis maintenant.'
            : 'Les ${pending.length} blocs restants d\'aujourd\'hui seront '
                'retirés (ce qui est fait et tes rendez-vous Google Agenda '
                'ne bougent pas), puis tu replanifies depuis maintenant.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete_outline, size: 16),
            label: const Text('Vider et replanifier'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    for (final b in pending) {
      unawaited(sync.updateBlockStatus(today, b.id, 'deleted'));
    }
    final count = await Navigator.of(context).push<int>(MaterialPageRoute(
      builder: (_) => PlanDayScreen(
        logic: widget.logic,
        targetDate: today,
        rattrapage: true,
        onLaunchBlock: widget.onLaunch,
        forceRegenerate: true,
      ),
    ));
    if (count != null && mounted) {
      ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
        content: Text('Journée reposée — $count blocs'),
        duration: const Duration(seconds: 3),
      ));
    }
    if (mounted) setState(() {});
  }

  // ── Jauge verticale 00:00 → 23:59 (façon Waze) ────────────────────────────
  //
  // Le temps LOGGUÉ du jour (dont le chrono en cours), segmenté aux couleurs
  // des DOMAINES — la composition de la journée en un coup d'œil, toute la
  // journée visible sans scroller. Le vide reste neutre translucide (pas
  // noir : le vide n'est pas une faute, et le noir disparaît en thème
  // sombre). Tap/drag = minimap → la timeline saute à cette heure.

  /// Segments loggués d'un JOUR donné (minuit → minuit), bornés à la journée.
  List<({int start, int end, Color color})> _gaugeSegments(
      DateTime day, DateTime now) {
    final dayEnd = day.add(const Duration(days: 1));
    final out = <({int start, int end, Color color})>[];
    for (final s in widget.logic.state.sessions) {
      final end = s.endAt ?? now;
      if (!end.isAfter(day) || !s.startAt.isBefore(dayEnd)) continue;
      Activity? a;
      for (final x in widget.logic.state.activities) {
        if (x.id == s.activityId) { a = x; break; }
      }
      if (a == null || a.deleted) continue;
      final st = s.startAt.isBefore(day) ? 0 : s.startAt.difference(day).inMinutes;
      final en = end.isAfter(dayEnd) ? 1440 : end.difference(day).inMinutes;
      if (en - st < 1) continue;
      out.add((
        start: st,
        end: en,
        color: domainColor(a.domainId, widget.logic.state.activeDomains) ??
            Colors.teal,
      ));
    }
    return out;
  }

  // « Scroll vers HH:mm » exposé par la vue liste (les offsets d'une liste de
  // blocs ne sont pas linéaires en temps — seule la vue sait où vit chaque bloc).
  void Function(int minute)? _listScrollToMinute;

  /// Saut minimap : minute du jour → scroll de la vue active.
  /// Timeline : offset linéaire (1 h = 100 px, ~120 px d'en-tête avant 00:00).
  /// Liste (blocs) : délégué à DailyScheduleView (bloc le plus proche).
  void _jumpTo(int minute) {
    // Aujourd'hui : le programme vit dans sa feuille, la jauge l'ouvre.
    if (!_showTomorrow) {
      _openProgramSheet();
      return;
    }
    if (!_timeline) {
      _listScrollToMinute?.call(minute);
      return;
    }
    if (!_scroll.hasClients) return;
    final target = (120.0 + minute / 60.0 * 100.0 - 220.0)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  /// Une bande verticale 00:00 → 23:59 d'un jour. [thin] = jauge d'HIER :
  /// plus étroite, tamisée, sans trait ni interaction — le point de
  /// comparaison, pas l'objet du jour.
  Widget _gaugeStrip(
    ColorScheme cs,
    List<({int start, int end, Color color})> segments,
    double h, {
    int? nowMin,
    bool thin = false,
  }) {
    double y(int min) => min / 1440.0 * h;
    final opacity = thin ? .45 : .85;
    return Container(
      width: thin ? 7 : 14,
      height: h,
      decoration: BoxDecoration(
        color: cs.onSurface.withOpacity(thin ? .05 : .08),
        borderRadius: BorderRadius.circular(thin ? 4 : 7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        for (final s in segments)
          Positioned(
            top: y(s.start),
            left: thin ? 1 : 2,
            right: thin ? 1 : 2,
            height: (y(s.end) - y(s.start)).clamp(2.0, h),
            child: Container(
              decoration: BoxDecoration(
                color: s.color.withOpacity(opacity),
                borderRadius: BorderRadius.circular(thin ? 2 : 4),
              ),
            ),
          ),
        if (nowMin != null)
          Positioned(
            top: y(nowMin) - 1,
            left: 0,
            right: 0,
            height: 2,
            child: Container(color: const Color(0xFFE53935)),
          ),
      ]),
    );
  }

  Widget _dayGauge(ColorScheme cs, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final segments = _gaugeSegments(today, now);
    // Hier COLLÉ à aujourd'hui (bande fine et tamisée) : la comparaison des
    // deux journées d'un coup d'œil — le benchmark, pas l'objet du jour.
    final ySegments =
        _gaugeSegments(today.subtract(const Duration(days: 1)), now);
    final nowMin = now.hour * 60 + now.minute;
    // À GAUCHE, CENTRÉES verticalement (demande user) : les jauges occupent
    // la moitié de la hauteur, au milieu de la page — présentes d'un coup
    // d'œil sans dominer le bord.
    return Positioned(
      top: 0,
      bottom: 0,
      left: 3,
      width: 23,
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          heightFactor: .5,
          child: LayoutBuilder(builder: (gctx, box) {
            final h = box.maxHeight;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _jumpTo(
                  (d.localPosition.dy / h * 1440).round().clamp(0, 1439)),
              onVerticalDragUpdate: (d) => _jumpTo(
                  (d.localPosition.dy / h * 1440).round().clamp(0, 1439)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _gaugeStrip(cs, ySegments, h, thin: true),
                  const SizedBox(width: 2),
                  _gaugeStrip(cs, segments, h, nowMin: nowMin),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }

  /// Sync agenda À LA DEMANDE (aujourd'hui + demain) : un RDV modifié côté
  /// Google est repris immédiatement dans les miroirs — utile juste avant de
  /// planifier demain, sans attendre la sync d'ouverture.
  Future<void> _forceSync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final sync = FirestoreSync();
    var ok = false;
    String? reason;
    for (final d in [widget.logic.livedToday, widget.logic.livedToday.add(const Duration(days: 1))]) {
      final r = await gcalSyncDay(sync, _ymd(d));
      if (r?['ok'] == true) ok = true;
      reason ??= r?['reason'] as String?;
    }
    if (!mounted) return;
    setState(() => _syncing = false);
    ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
      content: Text(ok
          ? '🗓️ Agenda synchronisé — aujourd\'hui et demain sont à jour.'
          : reason == 'not_connected'
              ? 'Google Agenda non connecté — Paramètres → Google Agenda.'
              : 'Synchronisation impossible — réessaie.'),
      duration: const Duration(seconds: 3),
      behavior: SnackBarBehavior.floating,
    ));
  }

  /// État vide du jour selon les domaines (Partie D) : rien de nommé → le
  /// programme ne peut pas exister ; nommé mais rien de défini → il attend le
  /// rang 1. Sinon : état vide standard (null).
  String? _domainsPlaceholder() {
    final domains =
        widget.logic.state.domains.where((d) => !d.deleted).toList();
    final named = domains.where((d) => d.definitionStatus == 'named').toList();
    final started = domains.any((d) =>
        d.definitionStatus == 'active' || d.definitionStatus == 'draft');
    if (named.isEmpty && !started) {
      return 'Ton programme apparaîtra ici.\nIl se construit à partir de tes domaines — c\'est l\'étape juste au-dessus.';
    }
    if (!started && named.isNotEmpty) {
      return 'Le programme se remplit dès que ${named.first.name} est défini — ce soir si tu veux.';
    }
    return null;
  }

  static const _kDays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

  Future<void> _openPlan(String date) async {
    final count = await Navigator.of(context).push<int>(MaterialPageRoute(
      builder: (_) => PlanDayScreen(
        logic: widget.logic,
        targetDate: date,
        rattrapage: !_showTomorrow,
        onLaunchBlock: _showTomorrow ? null : widget.onLaunch,
      ),
    ));
    if (count != null && mounted) {
      ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
        content: Text('Journée posée — $count blocs'),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  /// Le parcours (lot 3 des modules) : UN module proposé quand un signal montre qu'on est prêt.
  Widget? _moduleProposal() {
    final logic = widget.logic;
    if (logic.modules.isEverything || !logic.metaLoaded) return null;
    final st = logic.state;
    final facts = journeyFactsOf(
      sessions: st.sessions,
      hits: st.habitHits,
      activities: st.activities,
      domains: st.domains,
      moods: st.moodMarks,
      objectives: _objectives,
      now: DateTime.now(),
      dayStartMin: logic.dayStartMin,
      since: logic.journey.since,
    );
    final m = nextProposal(
      settings: logic.modules,
      journey: logic.journey,
      facts: facts,
      today: logic.livedTodayYmd,
      blocked: logic.minimumNow != null || logic.climbNow != null || logic.yesterdayIsHard,
    );
    if (m == null) return null;
    if (logic.journey.pending != m) {
      WidgetsBinding.instance.addPostFrameCallback((_) => logic.proposeModule(m));
    }
    return ModuleProposalCard(logic: logic, module: m, facts: facts);
  }

  /// Modules (2026-11-16) : ce qui n'est pas du cœur suit son interrupteur.
  bool _on(AppModule m) => widget.logic.moduleOn(m);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final stakes = _showTomorrow || !_on(AppModule.game) ? null : _stakeBoard();
    final lostYesterday = _showTomorrow ? 0 : widget.logic.lostSeriesYesterday().length;
    final now = DateTime.now();
    // Journée vécue : avant la bascule (5 h), « aujourd'hui » = la veille.
    final date = _showTomorrow
        ? _ymd(widget.logic.livedToday.add(const Duration(days: 1)))
        : widget.logic.livedTodayYmd;
    final dark = cs.brightness == Brightness.dark;
    final text3 = dark ? kBText3 : cs.onSurface.withOpacity(.6);
    final link = dark ? kBPrimary : cs.primary;

    return SafeArea(
      child: Stack(
        children: [
          SingleChildScrollView(
            controller: _scroll,
            // Padding bas généreux : dégage la rangée du FAB pour que les
            // derniers items du programme restent cochables.
            // Gauche 30 px aujourd'hui : la jauge du jour (23 px, collée au
            // bord) ne doit pas mordre sur le contenu. Bas : juste de quoi dégager les boutons flottants
            // (72 px), pour que le tableau de bord tienne sur l'écran sans défiler (2026-12-12).
            padding: EdgeInsets.fromLTRB(_showTomorrow ? 16 : 30, 12, 16, _showTomorrow ? 140 : 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(cs, now, text3),
                ...[
                if (!_showTomorrow) ...[
                  // Ton coach passe avant tout le reste : un message non lu, une étape à finir ; rien le reste du temps.
                  if (widget.onOpenCoach case final open?) ...[
                    CoachMessageCard(onOpen: open),
                    CoachStepCard(onOpen: open),
                  ],
                  // Le tableau de bord tout en haut (essai, retour user 2026-11-19) : en arrivant sur la page,
                  // on voit d'abord où on en est (jauge des 7 jours, programme, journée parfaite).
                  const SizedBox(height: 10),
                  ..._parallelSection(cs, stakes),
                  // Recharge : la nuit hors des modes (matin avant le premier geste, soir au sommeil).
                  if (_on(AppModule.sleep)) ...[
                    if (kMoodModesEnabled) RechargeCard(logic: widget.logic),
                    _bedtimeCard(),
                  ],
                  PendingRunCard(logic: widget.logic, badges: widget.badges),
                  // Liberté (2026-11-04) : une envie en cours, écran quitté pour faire autre chose.
                  if (_on(AppModule.freedom)) PendingUrgeCard(logic: widget.logic),
                  // Badges en cartes (2026-11-01) : les cartes gagnées se retournent.
                  if (kCollectionMetaEnabled) CardRevealPrompt(badges: widget.badges, onOpenAlbum: _openBadgeGallery),
                  // Saisons (2026-11-04) : le bilan d'une saison close, une fois, en tête.
                  if (widget.sync case final sync? when _on(AppModule.seasons))
                    SeasonBilanCard(
                      logic: widget.logic,
                      onOpen: (season) => showSeasonBilanSheet(context, logic: widget.logic, season: season, objectives: _objectives, sync: sync, projects: widget.logic.currentProjects)
                          .then((_) {
                        if (mounted) setState(() {});
                      }),
                    ),
                  if (_on(AppModule.planning)) ..._weekReviewCards(),
                  if (_moduleProposal() case final card?) card,
                  // L'ancien Miracle Morning passe en moment de la journée (2026-11-21) : une fois.
                  MiraclePassageCard(logic: widget.logic),
                  // « Ta journée » (ou « Ce soir » après 19 h) en tête, à la place de
                  // l'ancienne carte « journée gagnée » (retour user 2026-10-30).
                  // Aujourd'hui allégé (`kTodayNowEnabled`) : sans le tableau, il ne reste que la ligne courte des séries
                  // cassées hier (la porte de la journée difficile et du minimum).
                  if (!kTodayNowEnabled) ...[
                    if (lostYesterday > 0) ...[const SizedBox(height: 12), _lostYesterdayLink(lostYesterday)],
                  ] else if (stakes case final board? when isEvening(widget.logic.livedNowMinNow) && !_eveningLedger(board).isEmpty) ...[
                    const SizedBox(height: 12),
                    EveningLedgerCard(ledger: _eveningLedger(board), compact: true, onTap: _openStakesSheet),
                    if (lostYesterday > 0) _lostYesterdayLink(lostYesterday),
                  ] else if (stakes case final board? when !isEvening(widget.logic.livedNowMinNow) && !board.isEmpty) ...[
                    const SizedBox(height: 12),
                    StakeScoreboard(board: board, elapsed: dayElapsed(widget.logic.livedNowMinNow), onTap: _openStakesSheet, lostYesterday: lostYesterday),
                  ] else if (lostYesterday > 0) ...[
                    const SizedBox(height: 12),
                    _lostYesterdayLink(lostYesterday),
                  ],
                  // Perdu hier (2026-11-11, retour user : avec Ta journée et MAINTENANT, ça faisait beaucoup) :
                  // plus de carte sur la page. La décision (journée difficile, le minimum) vit dans la feuille
                  // Ta journée, ouverte par le compteur PERDUS HIER (ou la ligne courte quand il n'est pas là).
                  // Routine acquise : la proposition à 66 jours, l'alerte de décrochage.
                  AcquiredPrompts(logic: widget.logic, onChanged: () {
                    widget.badges?.load(refresh: true);
                    if (mounted) setState(() {});
                  }),
                  if (kTodayNowEnabled) ...[
                  if (_morningCard(cs, now, text3) case final card?) card,
                  const SizedBox(height: 16),
                  NowCard(
                    onGoToBed: _goToBed,
                    stakes: stakes,
                    onStake: _runStake,
                    modeOfMoment: _modeKind == null || !_on(AppModule.modes)
                        ? null
                        : (kind: _modeKind!, label: switch (_modeKind) { kGuerillaKind => 'Guérilla', kOffensiveKind => 'Offensive', _ => 'Sniper' }),
                    onMode: openRun,
                    onPostpone: _postponeStake,
                    snoozed: {
                      for (final e in _nowSnooze.entries)
                        if (e.value > DateTime.now().millisecondsSinceEpoch) e.key,
                    },
                    badges: widget.badges,
                    logic: widget.logic,
                    blocks: _liveBlocks,
                    date: _schedDate,
                    focusProject: widget.focusProject,
                    focusTask: widget.focusTask,
                    countdownEndsAt: widget.countdownEndsAt,
                    countdownTotalSec: widget.countdownTotalSec,
                    onLaunch: widget.onNowLaunch ?? widget.onLaunch ?? (_) {},
                    onOpenSource: widget.onOpenSource,
                    onStopTimer: widget.onStopTimer ?? () {},
                    onStopCountdown: widget.onStopCountdown ?? () {},
                    onOpenRoutines: widget.onOpenRoutines,
                    onOpenActivities: widget.onOpenActivities,
                    onChain: widget.onStopTimer == null
                        ? null
                        : () => showChainScreen(
                              context,
                              logic: widget.logic,
                              sync: FirestoreSync(),
                              date: _schedDate,
                              onLaunch: widget.onNowLaunch ?? widget.onLaunch ?? (_) {},
                              onStopTimer: widget.onStopTimer!,
                              onOpenSource: widget.onOpenSource,
                            ),
                    onChainSmall: widget.onStopTimer == null
                        ? null
                        : () => showChainScreen(
                              context,
                              logic: widget.logic,
                              sync: FirestoreSync(),
                              date: _schedDate,
                              onLaunch: widget.onNowLaunch ?? widget.onLaunch ?? (_) {},
                              onStopTimer: widget.onStopTimer!,
                              onOpenSource: widget.onOpenSource,
                              small: true,
                            ),
                    onLaunchTimed: widget.onNowLaunchTimed,
                    onDeepWork: (widget.onNowLaunch ?? widget.onLaunch) == null
                        ? null
                        : () => showDeepWorkSheet(
                              context,
                              logic: widget.logic,
                              sync: widget.sync ?? FirestoreSync(),
                              date: _schedDate,
                              onLaunch: widget.onNowLaunch ?? widget.onLaunch!,
                              objectives: _objectives,
                            ),
                    onOpenFocus: widget.onStopTimer == null
                        ? null
                        : () => showFocusScreen(
                              context,
                              logic: widget.logic,
                              blocks: _liveBlocks,
                              date: _schedDate,
                              onStopTimer: widget.onStopTimer!,
                              onLaunch: widget.onNowLaunch ?? widget.onLaunch,
                              onOpenSource: widget.onOpenSource,
                            ),
                  ),
                  NowCoachZone(
                    logic: widget.logic,
                    schedule: _schedule,
                    date: _schedDate,
                    tabOpens: _tabOpens,
                    onLaunch: widget.onNowLaunch ?? widget.onLaunch,
                  ),
                  ],
                ],
                // Programme du jour : dans une feuille ouverte par la tuile
                // PROGRAMME (retour user 2026-10-30) ; Demain reste sur la page.
                if (_showTomorrow) ...[
                  const SizedBox(height: 22),
                  ..._programTop(cs, link, text3, tomorrow: true, refresh: () => setState(() {})),
                  const SizedBox(height: 10),
                  _programBody(date, tomorrow: true),
                ],
                if (_showTomorrow) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withOpacity(.35),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Prépare demain ce soir : un plan posé la veille se suit '
                      'beaucoup mieux le matin.',
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: cs.onSurface.withOpacity(.55)),
                    ),
                  ),
                ],
                ],
              ],
            ),
          ),
          // Jauge 00:00 → 23:59 (façon Waze) : le loggué du jour aux couleurs
          // des domaines, minimap tappable — uniquement sur Aujourd'hui.
          if (!_showTomorrow) _dayGauge(cs, now),
          // Les lanceurs en bas à gauche, face aux boutons flottants (proposition B, 2026-12-12).
          if (kTodayLaunchersEnabled && !_showTomorrow && (_on(AppModule.modes) || _on(AppModule.planning))) _floatingLaunchers(cs),
        ],
      ),
    );
  }

  /// UNE chose à faire maintenant, sa durée et sa raison ; pendant un chrono, où il en est. Le rang reste sur sa barre.
  Widget _nowLine(ColorScheme cs, WeekHours h, WeekPriority goal, DateTime now) {
    final logic = widget.logic, st = widget.logic.state;
    VoidCallback? open(HoursKind kind) => widget.onOpenGoal == null
        ? null
        : () => widget.onOpenGoal!(h, WeekPriority(kind, goal.minutes, rank: goal.rank, level: goal.level, reserve: goal.reserve, reserveWhy: goal.reserveWhy));
    final a = logic.runningActivity();
    final s = a == null ? null : st.sessions.where((x) => !x.deleted && x.endAt == null && x.activityId == a.id).lastOrNull;
    if (a != null && s != null) {
      final ends = widget.countdownEndsAt, total = widget.countdownTotalSec;
      final timed = ends != null && total != null && ends.isAfter(now);
      return NowChoiceLine(
        key: const ValueKey('now-line'),
        running: NowRunning(
          name: a.name,
          doneMin: math.max(0, now.difference(s.startAt).inMinutes),
          since: '${s.startAt.hour}:${s.startAt.minute.toString().padLeft(2, '0')}',
          leftMin: timed ? (ends.difference(now).inSeconds + 59) ~/ 60 : null,
          totalMin: timed ? total ~/ 60 : null,
        ),
        color: domainColor(a.domainId, st.activeDomains) ?? cs.primary,
        onRound: widget.onStopTimer,
        onOpen: open(goal.kind == HoursKind.well ? HoursKind.well : HoursKind.active),
      );
    }
    final c = nowChoiceNow(logic, goal, now: now);
    final launch = widget.onNowLaunch ?? widget.onLaunch;
    final Color? color = switch (c.kind) {
      NowKind.block => blockDomainColor(c.block!, activities: st.activities, projects: logic.currentProjects, domains: st.activeDomains),
      NowKind.free => c.minutes > 0 ? hoursKindColor(HoursKind.leisure, h) : null,
      _ => domainColor(c.activity!.domainId, st.activeDomains),
    };
    final VoidCallback? start = nothingToStart(c)
        ? null
        : startsTimed(c) && widget.onStartTimed != null
            ? () => widget.onStartTimed!(c.activity!, c.minutes)
            : c.block != null && launch != null
                ? () => launch(c.block!)
                : null;
    return NowChoiceLine(
      key: const ValueKey('now-line'),
      choice: c,
      color: color ?? cs.primary,
      onRound: start,
      onOpen: open(switch (c.kind) {
        NowKind.well => HoursKind.well,
        NowKind.free when c.minutes > 0 => HoursKind.leisure,
        _ => HoursKind.active,
      }),
    );
  }

  /// En-tête : quoi faire maintenant (sinon « Lundi 28 ») et le mode du jour sur une ligne (le compte des blocs est sur la tuile Programme).
  /// Sur Demain : le titre, une phrase, et les lanceurs à droite.
  Widget _header(ColorScheme cs, DateTime now, Color text3) {
    final day = _showTomorrow ? widget.logic.livedToday.add(const Duration(days: 1)) : widget.logic.livedToday;
    final name = _kDays[day.weekday - 1];
    final title = _showTomorrow
        ? 'Demain · ${name[0].toUpperCase()}${name.substring(1)} ${day.day}'
        : '${name[0].toUpperCase()}${name.substring(1)} ${day.day}';
    // Aujourd'hui sur un écran (proposition B, 2026-12-12) : la date et le mode du jour sur une ligne. Le compte
    // des blocs est sur la tuile Programme, les lanceurs en bas à gauche, face aux boutons flottants.
    // Quoi faire maintenant prend la place de la date (essai 2027-01-01) ; pendant Le minimum, la date revient.
    if (!_showTomorrow) {
      final hours = _on(AppModule.analysis) ? _hoursNow(now) : null;
      final goal = hours == null ? null : weekPriorityNow(widget.logic, hours, now: now);
      return Row(children: [
        Expanded(
          child: goal != null
              ? _nowLine(cs, hours!, goal.priority, now)
              : Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.3, color: cs.onSurface)),
        ),
        if (kMoodModesEnabled) ...[
          const SizedBox(width: 8),
          ModePill(logic: widget.logic, badges: widget.badges),
        ],
      ]);
    }
    const sub = 'Prépare la journée de demain';
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.3, color: cs.onSurface)),
          const SizedBox(height: 2),
          Text(sub,
              style: TextStyle(
                  fontSize: 13, color: text3, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
      // Lanceurs Guérilla et Offensive (2026-10-30, à la place de Badges et ORION : les badges restent sur la
      // tuile BADGES et l'onglet Objectifs, ORION dans le menu ⋯). Point = une session à reprendre.
      // Le mode du jour centré au-dessus des deux lanceurs (2026-10-30).
      if (kTodayLaunchersEnabled) Column(mainAxisSize: MainAxisSize.min, children: [
        if (!_showTomorrow) ...[
          ModePill(logic: widget.logic, badges: widget.badges),
          const SizedBox(height: 8),
        ],
        FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
          // Le mode du moment a son gros bouton sous l'en-tête (2026-11-01) : ici, les autres.
          for (final l in _launchers)
            if (_on(AppModule.modes) && (_showTomorrow || l.kind != _modeKind)) ...[
              _launcherBtn(cs, l.kind, l.tooltip, l.accent, l.light),
              const SizedBox(width: 8),
            ],
          if (_on(AppModule.planning)) _planBtn(cs),
        ])),
      ]),
    ]);
  }

  /// Largeur que prend la rangée des boutons flottants (trois petits de 48, le ▶ de 56, trois écarts de 10, la
  /// marge de 16) : les lanceurs s'arrêtent avant.
  static const _fabRowWidth = 3 * 48 + 56 + 3 * 10 + 16.0;

  /// Les deux autres modes et Planifier, en ronds, en bas à gauche, à la hauteur des boutons flottants. Ils se
  /// réduisent sur un écran étroit pour ne jamais passer dessous.
  Widget _floatingLaunchers(ColorScheme cs) {
    final room = MediaQuery.sizeOf(context).width - 16 - _fabRowWidth - 4;
    return Positioned(
      left: 16,
      bottom: 24,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: room < 60 ? 60 : room),
        child: FittedBox(
          key: const Key('today-launchers'),
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomLeft,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final l in _launchers)
              if (_on(AppModule.modes) && l.kind != _tileKind) ...[
                _launcherBtn(cs, l.kind, l.tooltip, l.accent, l.light, floating: true),
                const SizedBox(width: 8),
              ],
            if (_on(AppModule.planning)) _planBtn(cs, floating: true),
          ]),
        ),
      ),
    );
  }

  static const _launchers = [
    (kind: kGuerillaKind, tooltip: 'Guérilla · la flemme ou moi', accent: kGuerillaAccent, light: Color(0xFF5E6B2A), name: 'Guérilla', line: 'la flemme ou moi'),
    (kind: kSniperKind, tooltip: 'Sniper · chaque minute, pile où elle compte', accent: kSniperAccent, light: Color(0xFFB4532A), name: 'Sniper', line: 'chaque minute, pile où elle compte'),
    (kind: kOffensiveKind, tooltip: 'Offensive · en forme, à fond', accent: kOffensiveAccent, light: Color(0xFF2A6F94), name: 'Offensive', line: 'en forme, à fond'),
  ];

  /// Pendant le Miracle Morning : sa fenêtre réglée, ou un bloc « Miracle morning » en cours (2026-12-09).
  bool get _inMiracle => inMiracleNow(widget.logic);

  /// Le mode qui va avec l'élan du moment : Flemme → Guérilla, Normal →
  /// Sniper, En forme → Offensive ; rien en recharge.
  String? get _modeKind {
    // Pendant le moment Miracle Morning, c'est le Sniper qui porte le rituel : quel que soit l'élan, même au réveil.
    if (_inMiracle) return kSniperKind;
    if (widget.logic.inRecharge) return null;
    return switch (widget.logic.mode) {
      DayMode.low => kGuerillaKind,
      DayMode.normal => kSniperKind,
      DayMode.high => kOffensiveKind,
    };
  }

  /// Le mode que porte la tuile de la grille : celui du moment, et le Sniper en recharge (la grille garde ses
  /// six tuiles ; les deux autres modes sont en bas à gauche).
  String get _tileKind => _modeKind ?? kSniperKind;

  /// La tuile du mode du moment (maquette validée 2026-11-03 « Modes en
  /// tuile », large depuis la grille du 2026-12-12) : l'icône à la couleur du
  /// mode, son nom, un point quand une session de ce mode attend.
  Widget? _modeTile(ColorScheme cs) {
    final kind = _tileKind;
    final l = _launchers.firstWhere((x) => x.kind == kind);
    final dark = cs.brightness == Brightness.dark;
    final c = dark ? l.accent : l.light;
    final p = RunSessionStore.current;
    final pending = p != null && p.kind == kind && p.isLive(DateTime.now(), widget.logic.livedTodayYmd) ? p : null;
    final unit = kind == kSniperKind ? 'cible' : 'coup';
    final label = pending != null ? 'Reprendre · ${l.name} · ${pending.done} $unit${pending.done > 1 ? 's' : ''}' : '${l.name} · ${l.line}';
    if (kind == kSniperKind) return _sniperTile(pending: pending);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          key: const Key('mode-tile'),
          color: c.withValues(alpha: dark ? .16 : .12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.withValues(alpha: .6), width: 1.5)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => openRun(kind),
            child: Stack(children: [
              // Tuile large de la grille (2026-12-12) : l'icône à gauche, le nom et sa phrase à droite.
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Row(children: [
                  ExcludeSemantics(child: ModeGlyph(kind: kind, size: 50, color: c)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.name.toUpperCase(), maxLines: 1, style: TextStyle(fontSize: 10.5, letterSpacing: .9, fontWeight: FontWeight.w800, color: c)),
                        const SizedBox(height: 3),
                        Text(pending != null ? 'Reprendre · ${pending.done} $unit${pending.done > 1 ? 's' : ''}' : l.line,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w700, color: cs.onSurface)),
                      ]),
                    ),
                  ),
                ]),
              ),
              if (pending != null)
                Positioned(
                  right: 9,
                  top: 9,
                  child: Container(width: 11, height: 11, decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: cs.surface, width: 2))),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  // Le viseur de la tuile n'est recalculé qu'une fois par minute, ou quand la journée bouge
  // (chrono, coche, bloc, deck de badges).
  String? _sniperKey;
  ({SniperPlan plan, SniperBudget budget, SniperScope? scope})? _sniperAim;

  /// La tuile du Sniper = la miniature de son viseur (2026-11-20, demande user) : ce qu'il
  /// viserait là, maintenant, dans le temps libre, à la place de l'icône.
  ///
  /// Une session en cours (la feuille refermée après des tirs) : la tuile montre la session —
  /// un arc par cible visée, les touchées en vert, celle en cours en bleu — et « 2/4 touchées ».
  Widget _sniperTile({PendingRun? pending}) {
    final logic = widget.logic, st = logic.state, now = DateTime.now();
    final open = [for (final s in st.sessions) if (s.endAt == null && !s.deleted) s.activityId].join(',');
    // L'heure et la durée aussi : un bloc déplacé change le temps libre (demande user 2026-11-21).
    final blocks = [for (final b in logic.todayBlocks) '${b.id}${b.status}${b.dayOffset}${b.startTime}${b.durationMin}'].join(',');
    final key = '${now.day}-${now.hour}-${now.minute}|${st.sessions.length}|${st.habitHits.length}|$open|$blocks|${identityHashCode(widget.badges?.deck)}|$_dayEndMin';
    if (key != _sniperKey || _sniperAim == null) {
      _sniperKey = key;
      _sniperAim = sniperPlanNow(logic, widget.badges, endMin: _dayEndMin);
    }
    final aim = _sniperAim!;
    final n = aim.plan.aimed.length;
    final until = '${(aim.budget.untilMin ~/ 60 % 24).toString().padLeft(2, '0')}:${(aim.budget.untilMin % 60).toString().padLeft(2, '0')}';
    final rounds = pending == null ? null : sniperRounds(pending.extra);
    final ready = pending?.prepared ?? false;
    final String label;
    if (ready && rounds != null && rounds.isNotEmpty) {
      final min = pending!.intOf('aimedMin') ?? 0;
      label = 'Sniper prêt · ${rounds.length} cible${rounds.length > 1 ? 's' : ''}${min > 0 ? ' · ${fmtMin(min)}' : ''} · touche pour tirer';
    } else if (rounds != null && rounds.isNotEmpty) {
      final done = rounds.where((r) => r == MagRound.done).length;
      label = 'Reprendre le Sniper · $done cible${done > 1 ? 's' : ''} touchée${done > 1 ? 's' : ''} sur ${rounds.length}'
          '${rounds.contains(MagRound.current) && pending!.extra['cur'] != null ? ' · un tir en cours' : ''}';
    } else if (n == 0) {
      label = 'Sniper · rien à viser pour l’instant';
    } else {
      final moment = aim.scope == null ? '' : ' · ${aim.scope!.moment.thisOne}';
      label = 'Sniper$moment · $n cible${n > 1 ? 's' : ''} · ${fmtMin(aim.plan.totalMin)} visées sur ${fmtMin(aim.budget.minutes)} libres jusqu’à $until';
    }
    // La borne est fixe quand c'est un bloc, la fin de la journée active ou la fin du moment.
    final fixed = aim.budget.until != null || aim.budget.untilMin == _dayEndMin || aim.budget.untilMin == aim.scope?.moment.endMin;
    return SniperModeTile(
      plan: aim.plan,
      freeMin: aim.budget.minutes,
      label: label,
      pending: pending != null,
      session: rounds,
      ready: ready,
      wide: true,
      domains: widget.logic.state.domains,
      // Sans bloc à venir en fin de journée, la borne glisse avec l'heure : rien à recharger.
      until: fixed ? aim.budget.untilMin : null,
      onTap: () => openRun(kSniperKind),
    );
  }

  /// Fin de la journée active (réglage Capacité), lue une fois : le temps libre du viseur s'y arrête.
  int _dayEndMin = 22 * 60;

  // Les 7 jours ne sont recomptés qu'une fois par minute, ou quand un chrono démarre ou s'arrête.
  String? _hoursKey;
  WeekHours? _hours;

  /// Les 7 derniers jours, pour la tuile de la jauge et celle du rang.
  WeekHours _hoursNow(DateTime now, {bool note = true}) {
    final st = widget.logic.state;
    final open = [for (final s in st.sessions) if (s.endAt == null && !s.deleted) s.activityId].join(',');
    final night = sleepAheadNow(widget.logic);
    final key = '${now.day}-${now.hour}-${now.minute}|${st.sessions.length}|$open|${leisureActivityIds.length}|${Object.hashAllUnordered(wellActivityIds)}|$night';
    if (key != _hoursKey || _hours == null) {
      _hoursKey = key;
      _hours = weekHoursNow(widget.logic, now);
    }
    if (note) _noteRank(_hours!);
    return _hours!;
  }

  /// Le rang de la jauge (2026-12-09) : retient le plus haut atteint (les noms au-dessus restent cachés) et annonce
  /// « Promu » / « Rétrogradé » une fois par changement, avec son petit son (2026-12-16). Rien pendant Le minimum : le
  /// rang y est figé.
  int? _rankFound;
  void _noteRank(WeekHours h) {
    final logic = widget.logic;
    if (!logic.metaLoaded || !HoursRankStore.loaded || logic.minimumNow != null) return;
    final level = rankLevelOf(h.activeMin);
    if (logic.noteHoursRank(level)) _rankFound = level;
    final kept = kRankStoryEnabled ? _noteKept(h) : 0;
    final seen = HoursRankStore.seen;
    if (seen == level) return;
    // Un rang gagné soude sa pièce : il attend qu'on soit revenu sur la page.
    if (seen != null && level > seen && !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final discovered = _rankFound == level;
    HoursRankStore.save(level);
    if (seen == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      UiSounds.play(rankChangeSound(from: seen, to: level));
      if (discovered && level >= kRankMax) {
        showSummitCard(context, logic, h);
        return;
      }
      if (level > seen && !kRankStoryEnabled) {
        showRankPiece(context,
            from: seen,
            to: level,
            line: rankChangeLine(from: seen, to: level, activeMin: h.activeMin, discovered: discovered),
            onSee: () => showWeekHoursSheet(context, logic));
        return;
      }
      if (level > seen) {
        showRankEpisode(context,
            to: level,
            kept: kept,
            line: rankChangeLine(from: seen, to: level, activeMin: h.activeMin, discovered: discovered),
            udarnik: UdarnikView(level: level, from: seen, width: 70),
            pieces: '${udarnikTitle(logic.hoursRankTop)} · ${udarnikPieces(level)}',
            onStory: _openStory);
        return;
      }
      ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
        content: Text(rankChangeLine(from: seen, to: level, activeMin: h.activeMin, discovered: discovered), key: const Key('rank-change')),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: 'Voir', onPressed: () => showWeekHoursSheet(context, logic)),
      ));
    });
  }

  RankStoryNow _storyNow() {
    final now = DateTime.now();
    return rankStoryNow(widget.logic, weekHoursNow(widget.logic, now), now);
  }

  void _openStory() => showRankStory(context, listenable: widget.logic.listenable, story: _storyNow);

  /// Le rang acquis (tenu 21 jours de suite) : retenu, et annoncé quand il monte.
  int _noteKept(WeekHours h) {
    final kept = rankStoryNow(widget.logic, h, DateTime.now()).kept;
    if (widget.logic.noteRankKept(kept) && kept > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
          content: Text('Rang $kept tenu 3 semaines : l’épisode « ${kRankStory[kept - 1].title} » est acquis.', key: const Key('rank-kept')),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: 'Voir', onPressed: _openStory),
        ));
      });
    }
    return kept;
  }

  /// Lance (ou reprend) une Guérilla / une Offensive — boutons de l'en-tête
  /// et widget « Lanceurs » de l'écran d'accueil (lien `…://guerilla`).
  Future<void> openRun(String kind) async {
    final p = RunSessionStore.current;
    final pending = p != null && p.kind == kind && p.isLive(DateTime.now(), widget.logic.livedTodayYmd) ? p : null;
    if (kind == kGuerillaKind) {
      await showGuerillaScreen(context, widget.logic, resume: pending);
    } else if (kind == kSniperKind) {
      await showSniperScreen(context, widget.logic, badges: widget.badges, resume: pending);
    } else {
      await showOffensiveScreen(context, widget.logic, resume: pending, onChooseProject: widget.onOpenProjects);
    }
    if (mounted) setState(() {});
  }

  /// [floating] : posé sur la page (en bas à gauche), le rond a un fond plein pour rester lisible au-dessus du contenu.
  Widget _launcherBtn(ColorScheme cs, String kind, String tooltip, Color accent, Color lightAccent, {bool floating = false}) {
    final p = RunSessionStore.current;
    final pending = p != null && p.kind == kind && p.isLive(DateTime.now(), widget.logic.livedTodayYmd) ? p : null;
    final c = cs.brightness == Brightness.dark ? accent : lightAccent;
    Future<void> open() => openRun(kind);

    return Stack(clipBehavior: Clip.none, children: [
      SizedBox(
        width: 44,
        height: 44,
        child: Material(
          key: Key('launcher-$kind'),
          color: floating ? Color.alphaBlend(c.withValues(alpha: .14), cs.surface) : c.withValues(alpha: .12),
          elevation: floating ? 3 : 0,
          shape: CircleBorder(side: BorderSide(color: c.withValues(alpha: .55))),
          child: InkWell(
            onTap: open,
            customBorder: const CircleBorder(),
            child: Tooltip(message: pending != null && pending.prepared ? 'Sniper prêt · touche pour tirer' : pending != null ? 'Reprendre · ${pending.done} ${kind == kSniperKind ? 'cible' : 'coup'}${pending.done > 1 ? 's' : ''}' : tooltip, child: Center(child: ModeGlyph(kind: kind, size: 22, color: c, semanticLabel: tooltip))),
          ),
        ),
      ),
      if (pending != null)
        Positioned(
          right: -1,
          top: -1,
          child: Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: cs.surface, width: 2))),
        ),
    ]);
  }


  /// Lanceur du mode Planification (2026-10-31) : poser demain ou la fin de journée.
  DateTime? _bedSnooze;

  /// Carte « Je vais me coucher » avant le bloc Sommeil du soir (`bedtimePrompt`).
  Widget _bedtimeCard() {
    final logic = widget.logic;
    final byId = {for (final a in logic.state.activities) a.id: a};
    final sleep = (_schedule?.blocks ?? const <ScheduleBlock>[])
        .where((b) => b.status == 'pending' && blockStartMin(b) >= 18 * 60 && (isSleepName(b.title) || isSleepName(byId[b.activityId]?.name)))
        .toList()
      ..sort((a, b) => blockStartMin(a).compareTo(blockStartMin(b)));
    if (sleep.isEmpty) return const SizedBox.shrink();
    final d = logic.livedToday;
    final sleepAt = DateTime(d.year, d.month, d.day).add(Duration(minutes: blockStartMin(sleep.first)));
    final next = _nextDoc;
    final planned = next != null && next.generatedBy == 'plan' && next.plannedAt != null && !next.plannedSameDay;
    final step = bedtimePrompt(now: DateTime.now(), sleepAt: sleepAt, planned: planned, inRecharge: logic.inRecharge, snoozedUntil: _bedSnooze);
    if (step == null) return const SizedBox.shrink();
    return BedtimeCard(
      step: step,
      sleepAt: sleepAt,
      onPlan: openPlan,
      onBed: () => _goToBed(sleep.first),
      onSnooze: () => setState(() => _bedSnooze = DateTime.now().add(const Duration(minutes: 30))),
    );
  }

  /// Lance le chrono Sommeil (activité du bloc, sinon « Sommeil », créée au besoin).
  void _goToBed(ScheduleBlock block) {
    final logic = widget.logic;
    final acts = logic.state.activities.where((a) => !a.deleted && !a.isHabit).toList();
    var a = acts.where((a) => a.id == block.activityId && isSleepName(a.name)).firstOrNull ?? acts.where((a) => isSleepName(a.name)).firstOrNull;
    if (a == null) {
      final domains = logic.state.activeDomains;
      final dom = domains.where((d) => isSleepName(d.name) || d.name.toLowerCase().contains('santé')).firstOrNull ?? domains.firstOrNull;
      if (dom == null) return;
      a = Activity(domainId: dom.id, name: 'Sommeil', goalMin: 0);
      logic.state.activities.add(a);
      logic.onChange();
    }
    logic.start(a.id);
    setState(() {});
  }

  Future<void> openPlan() async {
    await showPlanScreen(context, widget.logic, badges: widget.badges, onOpenProgram: _openProgramSheet);
    if (mounted) setState(() {});
  }

  Widget _planBtn(ColorScheme cs, {bool floating = false}) {
    final c = cs.brightness == Brightness.dark ? kPlanAccent : const Color(0xFF3B5BB5);
    return SizedBox(
      width: 44,
      height: 44,
      child: Material(
        key: const Key('launcher-plan'),
        color: floating ? Color.alphaBlend(c.withValues(alpha: .14), cs.surface) : c.withValues(alpha: .12),
        elevation: floating ? 3 : 0,
        shape: CircleBorder(side: BorderSide(color: c.withValues(alpha: .55))),
        child: InkWell(
          onTap: openPlan,
          customBorder: const CircleBorder(),
          child: Tooltip(message: 'Planifier · prendre le cap', child: Icon(Icons.explore_outlined, size: 20, color: c)),
        ),
      ),
    );
  }

  // ── En parallèle : Routines · Objectifs (« une carte, une fiche », lot 4) ──

  List<Widget> _parallelSection(ColorScheme cs, StakeBoard? stakes) {
    final st = widget.logic.state;
    final now = DateTime.now();
    final live = [for (final o in _objectives) if (!isObjectiveEnded(o, now)) o];
    final days = buildObjectiveDays(
      objectives: live,
      activities: st.activeActivities,
      sessions: st.sessions,
      blocks: _liveBlocks,
      projects: widget.logic.currentProjects,
      now: now,
      dayStartMin: widget.logic.dayStartMin,
    );
    final ranked = rankObjectiveMoments(
      days,
      nowMin: widget.logic.livedNowMinNow,
      now: now,
      routineCount: (a) => routineTodayCount(widget.logic, a),
      weekPercent: (o) => computeObjectiveProgress(o, st.activities, st.sessions, st.habitHits, now).weekPercent,
      runningActivityId: widget.logic.runningActivity()?.id,
      // Même classement que la carte OBJECTIF DU MOMENT de la fiche (qui
      // tient compte du mode) : la ligne montre l'objectif qu'on retrouve en
      // tête en l'ouvrant.
      mode: widget.logic.mode,
    );
    final bc = widget.badges;
    final board = stakes ?? StakeBoard.empty;
    final today = focusToday(now);
    final aimed = actionsTile(projects: widget.logic.currentProjects, activities: st.activeActivities, today: today, parole: _paroleToday());
    final projectTile = projectsTile(widget.logic.currentProjects, today, sessions: st.sessions, skipped: _projectSkipped);
    final hours = _showTomorrow || !_on(AppModule.analysis) ? null : _hoursNow(now);
    final badges = _on(AppModule.game) ? badgesTile(bc?.deck, board) : null;
    return [
      DashboardTiles(
        program: _programNow(now),
        objectives: widget.sync == null ? null : objectivesTile([for (final r in ranked) (r.objective.title, r.weekPercent)],
            readingsDue: live.where((o) => o.status == 'active' && isReadingDue(o, now)).length, ended: _showTomorrow ? 0 : endedObjectives(_objectives, now).length),
        badges: badges,
        weld: badges == null ? null : _weldTile(badges, now),
        perfect: minimumTile(widget.logic) ?? perfectDayTile(bc?.todayFacts()),
        // Toujours là : c'est aussi par elle qu'on ajoute une action du jour (plus de bouton flottant).
        actions: aimed ??
            (widget.sync == null ? null : const DashTile(label: 'ACTIONS', value: '+ Ajouter', sub: 'une action à faire aujourd\'hui')),
        projects: kTodayNowEnabled ? projectTile : null,
        onProgram: _openProgramSheet,
        // La tuile Routines est retirée (2026-11-03) : Journée parfaite dit ce qui manque
        // aujourd'hui, le lanceur (FAB) montre toutes les routines.
        // Le mode du moment : la sixième tuile de la grille (2026-12-12).
        modeTile: _showTomorrow || !_on(AppModule.modes) ? null : _modeTile(cs),
        // La jauge des 7 jours et le rang, en une carte en tête (2026-12-12) : le rang ouvre l'échelle de tous
        // les rangs, la jauge la feuille des 7 jours.
        hero: hours == null ? null : WeekHoursHero(logic: widget.logic, hours: hours, schedules: widget.sync?.fetchDailySchedulesRange),
        onObjectives: widget.sync == null ? null : _openObjectivesFiche,
        // La tuile Badges ouvre l'album (ce qui se joue ce soir y est en tête, 2026-11-01).
        onBadges: bc == null ? null : _openBadges,
        onPerfect: bc == null ? null : _openPerfectDaySheet,
        onActions: aimed == null ? _addFocusedAction : _openFocusedActionsSheet,
        onProjects: () => _openProjectTile(projectTile?.targetId),
      ),
    ];
  }

  /// Le programme tant qu'il reste un bloc ; ensuite, ou sans programme, ce qui a été fait aujourd'hui.
  ProgramTile _programNow(DateTime now) {
    final st = widget.logic.state;
    final byId = {for (final a in st.activities) a.id: a};
    final nowMin = widget.logic.livedNowMinNow;
    final planned = programTile(_liveBlocks, nowMin, activities: byId) ??
        const ProgramTile(value: 'Rien de prévu', sub: 'touche pour voir le programme et ajouter un bloc', strip: []);
    if (_showTomorrow || programStillRuns(_liveBlocks, nowMin, activities: byId)) return planned;
    final from = livedDayStart(now, widget.logic.dayStartMin);
    final ids = {for (final s in st.sessions) if (!s.deleted && (s.endAt ?? now).isAfter(from)) s.activityId};
    return programDoneTile([
      for (final id in ids)
        if (byId[id] case final a? when !isSleepName(a.name)) (a.name, livedMinutesOn(id, st.sessions, now, dayStartMin: widget.logic.dayStartMin)),
    ], otherwise: planned);
  }

  void _openBadges() {
    final bc = widget.badges;
    if (bc != null) showBadgeGallerySheet(context, logic: widget.logic, sync: bc.sync, center: bc);
  }

  // Les cartes de routine ne sont recomptées que si une coche, un réglage ou le jour vécu change.
  String? _weldKey;
  List<WeldCard> _weldCards = const [];

  /// La tuile Badges = la carte de routine qui se soude (2027-01-01) ; null sans routine quotidienne.
  Widget? _weldTile(DashTile badges, DateTime now) {
    final cards = _weldNow(now);
    if (!cards.any((c) => c.daily)) return null;
    final open = _weldRunning();
    final running = open == null ? null : widget.logic.state.activities.where((a) => a.id == open.id).firstOrNull;
    final note = badges.warn ? '${badges.value} à sauver' : (badges.sub.startsWith('ce soir') ? '${badges.value} ce soir' : badges.value);
    return WeldCardTile(
      cards: cards,
      runningId: open?.id,
      runningSince: open?.since,
      note: note,
      warn: badges.warn,
      skip: widget.logic.nowDoneSet(widget.logic.livedYmdNow),
      later: laterCards(widget.logic),
      activity: running == null ? null : activityCardOf(running, widget.logic.state.sessions),
      onActivity: (c) => showActivityCard(context, c, onAll: () => _openWorkshop(note)),
      onAll: () => _openWorkshop(note),
      onTap: (c) => _openCard(c, onAll: () => _openWorkshop(note)),
    );
  }

  /// La page d'une carte (2027-01-01) : ma semaine, la carte, commencer ou repousser sans quitter la page.
  void _openCard(WeldCard c, {VoidCallback? onAll}) => showCardPage(
        context,
        logic: widget.logic,
        cardId: c.id,
        cards: () => _weldNow(DateTime.now()),
        running: _weldRunning,
        onTimed: (a, min) => widget.onStartTimed?.call(a, min),
        onStop: () => (widget.onStopQuiet ?? widget.logic.stopActive)(),
        endsAt: () => widget.countdownEndsAt,
        hours: _on(AppModule.analysis) ? () => _hoursNow(DateTime.now(), note: false) : null,
        onPlan: openPlan,
        onAll: onAll,
      );

  ({String id, DateTime since})? _weldRunning() {
    final s = widget.logic.state.sessions.where((s) => s.endAt == null && !s.deleted).firstOrNull;
    return s == null ? null : (id: s.activityId, since: s.startAt);
  }

  List<WeldCard> _weldNow(DateTime now) {
    final logic = widget.logic, st = logic.state;
    final routines = st.activeActivities.where((a) => a.isHabit).toList();
    final key = '${logic.livedTodayYmd}|${st.habitHits.length}|${[logic.hardDays, logic.freezes, logic.restPeriods, logic.restDomains, logic.minimumPeriods, logic.embers].map(identityHashCode).join(',')}|'
        '${[for (final a in routines) '${a.id}${a.name}${a.habitFreq}${a.habitTarget}${a.rolling}${a.catchUp}${a.linkedActivityId}${a.onceMin}${a.catalogId}'].join(',')}';
    if (key != _weldKey) {
      _weldKey = key;
      _weldCards = weldCards(routines, st.habitHits, now, dayStartMin: logic.dayStartMin, artOf: CatalogArt.drawingFor, bridgedOf: (a) => logic.bridgedOf(a.id), frozenOf: (a) => logic.frozenOf(a.id));
    }
    return _weldCards;
  }

  /// L'atelier (2027-01-01, retour user : « je retrouve pas les autres images ») : toutes ses cartes, puis les badges.
  void _openWorkshop(String note) {
    final sync = widget.sync ?? widget.badges?.sync;
    showWorkshop(
      context,
      listenable: widget.logic.listenable,
      cards: () => _weldNow(DateTime.now()),
      activities: () => activityCards(widget.logic.state.activeActivities, widget.logic.state.sessions, DateTime.now()),
      badgesNote: note,
      running: _weldRunning,
      onCard: _openCard,
      story: !kRankStoryEnabled || !_on(AppModule.analysis) ? null : () => RankStoryRow(story: _storyNow(), onTap: _openStory),
      udarnik: !_on(AppModule.analysis)
          ? null
          : () {
              final r = hoursRankNow(widget.logic, weekHoursNow(widget.logic, DateTime.now()));
              return UdarnikRow(rank: r.rank, top: r.top, frozen: r.frozen);
            },
      onBadges: widget.badges == null ? null : _openBadges,
      onCatalog: sync == null ? null : () => showRoutineCatalog(context, logic: widget.logic, sync: sync),
    );
  }

  // Revue du dimanche : carte d'entrée (samedi 18 h → lundi midi) et rappel
  // du cap de la semaine (posé le dimanche d'avant). « Plus tard » / ✕ sont
  // mémorisés par semaine.
  String? _reviewHidden;
  String? _intentionHidden;
  bool _reviewPrefsLoaded = false;

  bool _reviewPrefsReady = false;

  List<Widget> _weekReviewCards() {
    if (!_reviewPrefsLoaded) {
      _reviewPrefsLoaded = true;
      SharedPreferences.getInstance().then((p) {
        if (!mounted) return;
        setState(() {
          _reviewHidden = p.getString('week_review_later');
          _intentionHidden = p.getString('week_intention_hidden');
          _reviewPrefsReady = true;
        });
      }).catchError((_) {});
    }
    final logic = widget.logic;
    // Rien tant que les revues faites (doc meta) et « Plus tard » ne sont pas
    // lus : sinon la carte apparaît au démarrage puis disparaît (bug 2026-11-01).
    if (!_reviewPrefsReady || !logic.metaLoaded) return const [];
    final now = DateTime.now();
    final out = <Widget>[];
    final monday = reviewedMonday(now, logic.dayStartMin);
    if (reviewWindowOpen(now, logic.dayStartMin) && !logic.weekReviews.containsKey(monday) && _reviewHidden != monday) {
      out.addAll([
        const SizedBox(height: 12),
        WeekReviewCard(
          onOpen: _openWeekReview,
          onLater: () {
            setState(() => _reviewHidden = monday);
            SharedPreferences.getInstance().then((p) => p.setString('week_review_later', monday)).catchError((_) => false);
          },
        ),
      ]);
    }
    final intention = weekIntention(logic.weekReviews, now, logic.dayStartMin);
    final d = livedDate(now, logic.dayStartMin);
    final thisMonday = ymdOf(DateTime(d.year, d.month, d.day - (d.weekday - 1)));
    if (intention != null && _intentionHidden != thisMonday) {
      out.addAll([
        const SizedBox(height: 12),
        WeekIntentionCard(
          intention: intention,
          onDismiss: () {
            setState(() => _intentionHidden = thisMonday);
            SharedPreferences.getInstance().then((p) => p.setString('week_intention_hidden', thisMonday)).catchError((_) => false);
          },
        ),
      ]);
    }
    return out;
  }

  Future<void> _openWeekReview() async {
    await showWeekReviewScreen(context, widget.logic, badges: widget.badges);
    if (mounted) setState(() {});
  }

  /// Feuille de la tuile JOURNÉE PARFAITE : ce qui manque (routines à
  /// atteindre avec +1, blocs à faire) et les braises en réserve.
  void _openPerfectDaySheet() {
    final bc = widget.badges;
    if (bc == null) return;
    if (widget.logic.minimumNow == null && widget.logic.climbNow != null) {
      showFiche<void>(context, builder: (ctx, scroll) => StatefulBuilder(
            builder: (ctx, setLocal) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 14, 16, 32), children: [
              ClimbCard(
                logic: widget.logic,
                badges: () => widget.badges?.deck?.badges ?? const [],
                onChanged: () {
                  if (widget.logic.climbNow == null && ctx.mounted) Navigator.pop(ctx);
                  if (ctx.mounted) setLocal(() {});
                  _onEmbersChanged();
                },
              ),
            ]),
          ));
      return;
    }
    if (widget.logic.minimumNow != null) {
      showFiche<void>(context, builder: (ctx, scroll) => StatefulBuilder(
            builder: (ctx, setLocal) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 14, 16, 32), children: [
              MinimumCard(logic: widget.logic, onChanged: () {
                if (widget.logic.minimumNow == null && ctx.mounted) Navigator.pop(ctx);
                if (ctx.mounted) setLocal(() {});
                _onEmbersChanged();
              }),
            ]),
          ));
      return;
    }
    showFiche<void>(context, builder: (ctx, scroll) {
      return StatefulBuilder(builder: (ctx, setLocal) {
        final facts = bc.todayFacts();
        final routines = [for (final r in facts.routines) if (!r.reached) r];
        final blocks = facts.pendingBlocks..sort((a, b) => a.startTime.compareTo(b.startTime));
        final missing = routines.length + blocks.length;
        final total = facts.routines.length + facts.countedBlocks.length;
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: [
            FicheHeader(
              title: 'Journée parfaite',
              info: const InfoDot(kRulePerfectDay),
              chip: total == 0 ? 'rien à tenir' : (missing == 0 ? 'parfaite' : 'il manque $missing'),
              chipColor: missing == 0 && total > 0 ? kPalierGreen : kPalierAmber,
              kpi: 'routines ${facts.routinesReached} / ${facts.routines.length} · blocs ${facts.blocksDone} / ${facts.countedBlocks.length}',
            ),
            if (total > 0) ...[
              const SizedBox(height: 4),
              _perfectCells(ctx, [for (final r in facts.routines) r.reached], [for (final b in facts.countedBlocks) b.status == 'done']),
            ],
            if (routines.isNotEmpty) ...[
              const SizedBox(height: 4),
              // Même logique que la fiche Routines, en lignes courtes avec − / +
              // (maquette validée 2026-11-03 « Journée parfaite, revue »).
              RoutinesDayView(
                logic: widget.logic,
                onlyMissing: true,
                onChain: (_) => showRoutineChainScreen(context, logic: widget.logic),
                onStartTimed: widget.onStartTimed,
                onPlan: () => showPlanScreen(context, widget.logic, badges: widget.badges, onOpenProgram: _openProgramSheet),
                onChanged: () {
                  if (ctx.mounted) setLocal(() {});
                },
              ),
            ],
            if (blocks.isNotEmpty) ...[
              FicheTitle('BLOCS À FAIRE · ${blocks.length}'),
              _perfectBlocks(ctx, blocks),
            ],
            if (total > 0 && missing == 0) const FicheNote('Tout est tenu.'),
            const SizedBox(height: 14),
            TextButton(
              key: const ValueKey('perfect-to-minimum'),
              onPressed: () async {
                final ok = await showMinimumSheet(ctx, logic: widget.logic);
                if (ok == true && ctx.mounted) Navigator.pop(ctx);
                if (ok == true) _onEmbersChanged();
              },
              style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: .7)),
              child: const Text('Pas en forme en ce moment ? Passer au minimum', style: TextStyle(decoration: TextDecoration.underline)),
            ),
          ],
        );
      });
    }).then((_) {
      if (mounted) setState(() {});
    });
  }

  /// Une case par chose à tenir : routines pleines, blocs en contour ;
  /// vert = tenu.
  Widget _perfectCells(BuildContext ctx, List<bool> routines, List<bool> blocks) {
    final track = Theme.of(ctx).colorScheme.onSurface.withValues(alpha: .12);
    Widget cell(bool on, {bool block = false}) => Container(
          width: 15,
          height: 13,
          decoration: BoxDecoration(
            color: on ? kPalierGreen : (block ? null : track),
            borderRadius: BorderRadius.circular(4),
            border: block ? Border.all(color: on ? kPalierGreen : track, width: 2) : null,
          ),
        );
    return Wrap(spacing: 4, runSpacing: 4, children: [
      for (final r in routines) cell(r),
      for (final b in blocks) cell(b, block: true),
    ]);
  }

  /// Les blocs qui manquent, dans la grammaire des lignes de routine :
  /// heure, titre, durée, ▶ quand il y a quelque chose à lancer.
  Widget _perfectBlocks(BuildContext ctx, List<ScheduleBlock> blocks) {
    final cs = Theme.of(ctx).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .55);
    final launch = widget.onNowLaunch ?? widget.onLaunch;
    String dur(int m) => m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}');
    Color colorOf(ScheduleBlock b) {
      final act = widget.logic.state.activities.where((a) => a.id == b.activityId).firstOrNull;
      return domainColor(act?.domainId, widget.logic.state.domains) ?? kRoutineAccent;
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: .3), borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        for (var i = 0; i < blocks.length; i++)
          () {
            final b = blocks[i];
            final c = colorOf(b);
            final hasSource = b.activityId != null || b.projectId != null || b.taskId != null || b.timeBlock != null;
            final mode = switch (b.timeBlock) { 'deep' => ' · offensive', 'small' => ' · guérilla', 'morning' => ' · sniper', 'leisure' => ' · détente', _ => '' };
            return InkWell(
              onTap: hasSource && widget.onOpenSource != null
                  ? () {
                      Navigator.of(ctx).pop();
                      widget.onOpenSource!(b);
                    }
                  : null,
              child: Container(
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: cs.onSurface.withValues(alpha: .06)))),
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(children: [
                  SizedBox(
                    width: 48,
                    child: Text(b.startTime, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: mute, fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      Text('${dur(b.durationMin)}$mode', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: mute)),
                    ]),
                  ),
                  if (hasSource && launch != null)
                    SizedBox(
                      width: 38,
                      height: 38,
                      child: Material(
                        color: c.withValues(alpha: .18),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            launch(b);
                          },
                          child: Icon(Icons.play_arrow_rounded, size: 20, color: c),
                        ),
                      ),
                    ),
                ]),
              ),
            );
          }(),
      ]),
    );
  }

  /// Tuile ACTIONS (2026-10-30, retour user) : une feuille des actions visées
  /// aujourd'hui au lieu de l'onglet Actions. Tap = page focus de l'action,
  /// appui long = viser demain / retirer le jour visé.
  /// La parole du jour vécu (Parole tenue) : gelée, sinon les candidates.
  ParoleDay? _paroleToday() {
    final l = widget.logic;
    final d = paroleOfDay(l.paroles, paroleIndex(l.currentProjects, l.state.activeActivities), l.livedTodayYmd, l.dayStartMin);
    return d == null || d.ids.length < kParoleMin ? null : d;
  }

  /// Une action visée aujourd'hui, ou une création libre (projet, action sans jour).
  Future<bool> _addFocusedAction() async {
    final sync = widget.sync;
    if (sync == null) return false;
    void redraw() {
      if (mounted) setState(() {});
    }
    final created = await showNewFocusedAction(context,
        logic: widget.logic, sync: sync, onOther: () => showCreateActionOrProjectSheet(context, logic: widget.logic, sync: sync, onCreated: redraw));
    if (created) redraw();
    return created;
  }

  void _openFocusedActionsSheet() {
    showFiche<void>(context, builder: (ctx, scroll) {
      return StatefulBuilder(builder: (ctx, setLocal) {
        final today = focusToday();
        bool focusedToday(TaskAction a) {
          final f = a.focusDate;
          return isFocusedOn(a, today) || (a.done && f != null && f.year == today.year && f.month == today.month && f.day == today.day);
        }

        final items = <_FocusedItem>[
          for (final p in widget.logic.currentProjects)
            if (p.status == 'active' && !p.paused)
              for (final t in p.tasks)
                if (t.status != 'skipped')
                  for (final a in t.actions)
                    if (focusedToday(a)) _FocusedItem(a, project: p, task: t),
          for (final act in widget.logic.state.activeActivities)
            for (final a in act.ownActions)
              if (focusedToday(a)) _FocusedItem(a, owner: act),
        ];
        final parole = _paroleToday();
        final pIds = parole?.ids.toSet() ?? const <String>{};
        if (parole != null) {
          // Une action de la parole visée ensuite ailleurs y reste.
          final idx = paroleIndex(widget.logic.currentProjects, widget.logic.state.activeActivities);
          for (final id in parole.ids) {
            if (items.any((e) => e.action.id == id)) continue;
            final x = idx[id];
            if (x != null) items.add(_FocusedItem(x.action, project: x.project, task: x.task, owner: x.activity));
          }
        }
        final open = items.where((e) => !e.action.done && !pIds.contains(e.action.id)).toList();
        final paroleOpen = items.where((e) => !e.action.done && pIds.contains(e.action.id)).toList();
        final paroleDone = items.where((e) => e.action.done && pIds.contains(e.action.id)).length;
        final done = items.where((e) => e.action.done).toList();
        String detail(_FocusedItem e) => [
              if (e.project != null) '${e.project!.title}${e.task != null && e.task!.id != kFlowTaskId ? ' › ${e.task!.title}' : ''}',
              if (e.owner != null) e.owner!.name,
              if (e.action.estimatedMin != null) '≈ ${fmtMin(e.action.estimatedMin!)}',
            ].join(' · ');
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: [
            if (parole == null)
              FicheHeader(
                title: 'Visées aujourd\'hui',
                chip: '${done.length} / ${items.length} faite${done.length > 1 ? 's' : ''}',
                chipColor: open.isEmpty && items.isNotEmpty ? kPalierGreen : kPalierAmber,
                kpi: 'touche une action pour l\'ouvrir en focus · ⋯ ou appui long pour la gérer',
                info: const InfoDot(kRuleParole),
              )
            else
              FicheHeader(
                title: 'Ta parole aujourd\'hui',
                chip: '$paroleDone / ${parole.ids.length} tenue',
                chipColor: paroleOpen.isEmpty ? kPalierGreen : kPalierAmber,
                kpi: [
                  if (parole.givenAt != null) 'donnée ${_givenLabel(parole.givenAt!)}',
                  paroleOpen.isEmpty ? 'parole tenue' : (paroleOpen.length == 1 ? 'plus qu\'une pour tenir' : 'encore ${paroleOpen.length} pour tenir'),
                ].join(' · '),
                info: const InfoDot(kRuleParole),
              ),
            if (widget.sync != null)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    final created = await _addFocusedAction();
                    if (created && ctx.mounted) setLocal(() {});
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Ajouter une action visée'),
                ),
              ),
            if (items.isEmpty) const FicheNote('Rien n\'est visé aujourd\'hui.'),
            if (paroleOpen.isNotEmpty) ...[
              FicheTitle('TA PAROLE · ${paroleOpen.length} À FAIRE'),
              for (final e in paroleOpen)
                FicheStep(
                  title: e.action.title,
                  detail: detail(e),
                  onTap: () async {
                    await _openFocusedItem(e);
                    if (ctx.mounted) setLocal(() {});
                  },
                  onLongPress: () async {
                    await _refocusItem(e);
                    if (ctx.mounted) setLocal(() {});
                  },
                ),
            ],
            if (open.isNotEmpty) ...[
              FicheTitle(parole == null ? 'À FAIRE · ${open.length}' : 'AJOUTÉES AUJOURD\'HUI · HORS PAROLE · ${open.length}'),
              for (final e in open)
                FicheStep(
                  title: e.action.title,
                  detail: detail(e),
                  onTap: () async {
                    await _openFocusedItem(e);
                    if (ctx.mounted) setLocal(() {});
                  },
                  onLongPress: () async {
                    await _refocusItem(e);
                    if (ctx.mounted) setLocal(() {});
                  },
                  trailing: IconButton(
                    tooltip: 'Gérer',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.more_horiz_rounded, size: 20),
                    onPressed: () async {
                      await _refocusItem(e);
                      if (ctx.mounted) setLocal(() {});
                    },
                  ),
                ),
            ],
            if (done.isNotEmpty) ...[
              FicheTitle('FAITES · ${done.length}'),
              for (final e in done) FicheStep(title: e.action.title, detail: detail(e), done: true),
            ],
            if (widget.onOpenActions != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    widget.onOpenActions!();
                  },
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const Text('Ouvrir l\'onglet Actions'),
                ),
              ),
          ],
        );
      });
    }).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _openFocusedItem(_FocusedItem e) {
    final acts = widget.logic.state.activities;
    final chronoId = e.action.linkedActivityId ?? e.project?.linkedActivityId ?? e.owner?.id;
    return showActionFocusScreen(context,
        logic: widget.logic,
        action: e.action,
        project: e.project,
        task: e.task,
        ownerActivity: e.owner,
        chronoActivity: acts.where((a) => a.id == chronoId).firstOrNull,
        sync: widget.sync);
  }

  Future<void> _refocusItem(_FocusedItem e) async {
    final sync = widget.sync;
    if (sync == null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(e.action.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
          ListTile(leading: const Icon(Icons.wb_sunny_outlined), title: const Text('Viser demain'), onTap: () => Navigator.pop(c, 'tomorrow')),
          ListTile(leading: const Icon(Icons.event_busy_outlined), title: const Text('Ne plus viser'), subtitle: const Text('l\'action reste dans son projet ou son activité'), onTap: () => Navigator.pop(c, 'clear')),
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Renommer'), onTap: () => Navigator.pop(c, 'rename')),
          ListTile(
              leading: Icon(Icons.delete_outline, color: Theme.of(c).colorScheme.error),
              title: Text('Supprimer l\'action', style: TextStyle(color: Theme.of(c).colorScheme.error)),
              onTap: () => Navigator.pop(c, 'delete')),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'rename') {
      final ctrl = TextEditingController(text: e.action.title);
      final name = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Renommer'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (v) => Navigator.pop(d, v),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(d, ctrl.text), child: const Text('Enregistrer')),
          ],
        ),
      );
      ctrl.dispose();
      final t = name?.trim() ?? '';
      if (t.isEmpty || t == e.action.title) return;
      e.action.title = t;
      await _saveFocusedItem(sync, e);
      return;
    }
    if (choice == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Supprimer l\'action ?'),
          content: Text('« ${e.action.title} » sera supprimée${e.project != null ? ' du projet ${e.project!.title}' : ''}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Supprimer')),
          ],
        ),
      );
      if (ok != true) return;
      if (e.project != null && e.task != null) {
        e.task!.actions.removeWhere((a) => a.id == e.action.id);
        await sync.saveProjectTasks(e.project!.id, e.project!.tasks);
      } else if (e.owner != null) {
        e.owner!.ownActions.removeWhere((a) => a.id == e.action.id);
        await sync.updateOwnActions(e.owner!.id, e.owner!.ownActions);
      }
      widget.logic.onChange();
      return;
    }
    e.action.focusDate = choice == 'tomorrow' ? focusToday().add(const Duration(days: 1)) : null;
    await _saveFocusedItem(sync, e);
  }

  Future<void> _saveFocusedItem(FirestoreSync sync, _FocusedItem e) async {
    if (e.project != null) {
      await sync.patchActionOf(e.project!, e.action);
    } else if (e.owner != null) {
      await sync.updateOwnActions(e.owner!.id, e.owner!.ownActions);
    }
    widget.logic.onChange();
  }

  void _openObjectivesFiche() {
    final sync = widget.sync;
    if (sync == null) return;
    showFiche<void>(context, builder: (ctx, scroll) {
      return ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: [
          ObjectivesDayView(
            logic: widget.logic,
            sync: sync,
            blocks: _liveBlocks,
            onLaunch: widget.onNowLaunch ?? widget.onLaunch,
            onOpenSource: widget.onOpenSource,
            onOpenTask: widget.onOpenTask,
            badges: widget.badges,
            onChain: widget.onStopTimer == null
                ? null
                : () => showChainScreen(
                      context,
                      logic: widget.logic,
                      sync: sync,
                      date: _schedDate,
                      onLaunch: widget.onNowLaunch ?? widget.onLaunch ?? (_) {},
                      onStopTimer: widget.onStopTimer!,
                    ),
            onChainObjective: widget.onStopTimer == null
                ? null
                : (o) => showChainScreen(
                      context,
                      logic: widget.logic,
                      sync: sync,
                      date: _schedDate,
                      onLaunch: widget.onNowLaunch ?? widget.onLaunch ?? (_) {},
                      onStopTimer: widget.onStopTimer!,
                      onOpenSource: widget.onOpenSource,
                      objective: o,
                    ),
          ),
        ],
      );
    }).then((_) async {
      // La fiche peut avoir créé / archivé un objectif : la ligne relit la
      // même liste que la carte du moment.
      try {
        final all = await sync.fetchStrategicObjectives();
        if (mounted) setState(() => _objectives = all);
      } catch (_) {
        if (mounted) setState(() {});
      }
    });
  }

  /// Le tableau du jour (« Aujourd'hui en enjeux », lot 2) : recalculé à
  /// chaque build depuis le deck chargé et l'état local ; null sans deck.
  StakeBoard? _stakeBoard() {
    final bc = widget.badges;
    if (bc == null) return null;
    try {
      return buildStakeBoard(
        deck: bc.deck,
        facts: bc.todayFacts(),
        hunts: widget.logic.badgeHunts,
        projects: widget.logic.currentProjects,
        activities: widget.logic.state.activeActivities,
        dayStartMin: widget.logic.dayStartMin,
        parole: _paroleToday(),
      );
    } catch (_) {
      return null;
    }
  }

  String _givenLabel(DateTime at) {
    final hm = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final d = DateTime(at.year, at.month, at.day);
    final t = widget.logic.livedToday;
    final diff = DateTime(t.year, t.month, t.day).difference(d).inDays;
    return diff == 1 ? 'hier à $hm' : diff == 0 ? 'à $hm' : 'le ${at.day}/${at.month} à $hm';
  }

  /// Un rallumage armé ou annulé, un +1 qui le rend effectif : le deck se
  /// recalcule (séries comblées, enjeux).
  void _onEmbersChanged() {
    widget.badges?.load();
    if (mounted) setState(() {});
  }

  /// Les enjeux du jour dans une feuille (tap sur « Ta journée » / « Ce soir »,
  /// retour user 2026-10-30) : le tableau (ou le bilan complet du soir) puis la
  /// liste EN JEU. Un +1 garde la feuille ouverte ; un chrono ou la page focus
  /// la ferment.
  /// Ligne courte « n séries cassées hier · décider › » quand le compteur PERDUS HIER n'est pas affiché.
  Widget _lostYesterdayLink(int n) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: InkWell(
        key: const ValueKey('lost-yesterday-link'),
        borderRadius: BorderRadius.circular(10),
        onTap: _openStakesSheet,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(children: [
            const Icon(Icons.local_fire_department_outlined, size: 16, color: kStakeLose),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                n == 1 ? '1 série cassée hier · décider' : '$n séries cassées hier · décider',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kStakeLose),
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: kStakeLose),
          ]),
        ),
      ),
    );
  }

  void _openStakesSheet() {
    WatchKeepStore.load();
    showFiche<void>(context, builder: (ctx, scroll) {
      return StatefulBuilder(builder: (ctx, setLocal) {
        final game = _on(AppModule.game);
        final board = (game ? _stakeBoard() : null) ?? StakeBoard.empty;
        final evening = isEvening(widget.logic.livedNowMinNow);
        final ledger = evening ? _eveningLedger(board) : null;
        final stakes = StakesList(
          board: board,
          evening: evening,
          watchBlocking: board.watchOutOfReach > 0 ? watchBlockersOf(widget.logic).length : 0,
          onWatchSettings: () async {
            await showWatchMinimumsSheet(ctx, widget.logic);
            setLocal(() {});
          },
          onOpenBadges: () {
            Navigator.of(ctx).pop();
            _openBadgeGallery();
          },
          onRun: (s) {
            if (s.gesture.kind == StakeGestureKind.routine) {
              _runStake(s);
              setLocal(() {});
            } else {
              Navigator.of(ctx).pop();
              _runStake(s);
            }
          },
        );
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: [
            // Sans le module Jeu et badges (2026-11-16) : la feuille ne garde que les séries d'hier.
            if (!game)
              const FicheHeader(title: 'Hier')
            else
              FicheHeader(
                title: evening ? 'Ce soir' : 'Ta journée',
                info: const InfoDot(kRuleStakes),
                chip: board.inPlay == 0 ? 'rien en jeu' : '${board.inPlay} en jeu',
                chipColor: kStakeHunt,
              ),
            const SizedBox(height: 12),
            // Le soir, ENCORE POSSIBLE CE SOIR passe en tête (retour user 2026-10-30) : le bilan après.
            if (game && evening) ...[stakes, const SizedBox(height: 12)],
            if (!game)
              const SizedBox.shrink()
            else if (ledger != null && !ledger.isEmpty)
              EveningLedgerCard(ledger: ledger)
            else if (!evening)
              StakeScoreboard(board: board, elapsed: dayElapsed(widget.logic.livedNowMinNow), lostYesterday: widget.logic.lostSeriesYesterday().length),
            LostYesterdaySection(
              logic: widget.logic,
              all: true,
              onMinimum: () => showMinimumSheet(context, logic: widget.logic, fromYesterday: true),
              onChanged: () {
                _onEmbersChanged();
                setLocal(() {});
              },
            ),
            if (game && !evening) stakes,
          ],
        );
      });
    }).then((_) {
      if (mounted) setState(() {});
    });
  }

  EveningLedger _eveningLedger(StakeBoard board) {
    final bc = widget.badges;
    final now = DateTime.now();
    final st = widget.logic.state;
    final facts = bc?.todayFacts();
    return buildEveningLedger(
      board: board,
      deck: bc?.deck,
      projects: widget.logic.currentProjects,
      activities: st.activeActivities,
      sessions: st.sessions,
      objectiveDays: facts?.objectiveDays ?? const [],
      dayStart: livedDayStart(now, widget.logic.dayStartMin),
      now: now,
      perfectToday: widget.logic.minimumNow == null && facts != null && isPerfectSoFar(facts),
      excusedToday: widget.logic.excusedRoutinesToday(),
    );
  }

  void _openBadgeGallery() {
    final bc = widget.badges;
    if (bc == null) return;
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => BadgeGalleryScreen(logic: widget.logic, sync: bc.sync, center: bc, showSamples: false)))
        .then((_) {
      if (mounted) setState(() {});
    });
  }

  /// Fait le geste d'un enjeu : +1, chrono, bloc, page focus.
  Future<void> _saveNowPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kNowSnooze, jsonEncode(_nowSnooze));
      await p.setString(_kNowPostpones, jsonEncode(_nowPostpones));
      await p.setString(_kNowPostponedAt, jsonEncode(_nowPostponedAt));
    } catch (_) {}
  }

  /// Compteurs de reports remis à zéro quand la chose est faite ou qu'on s'y
  /// est vraiment mis (`postponesCleared`).
  void _clearPostpones() {
    if (_nowPostpones.isEmpty) return;
    final st = widget.logic.state;
    final done = <String>{
      for (final p in widget.logic.currentProjects)
        for (final t in p.tasks)
          for (final a in t.actions)
            if (a.done) a.id,
      for (final act in st.activities)
        for (final a in act.ownActions)
          if (a.done) a.id,
    };
    final cleared = postponesCleared(_nowPostpones.keys,
        lastAt: _nowPostponedAt, sessions: st.sessions, hits: st.habitHits, doneActionIds: done);
    if (cleared.isEmpty) return;
    for (final k in cleared) {
      _nowPostpones.remove(k);
      _nowPostponedAt.remove(k);
    }
    unawaited(_saveNowPrefs());
  }

  /// « Pas maintenant » sur ce que montre MAINTENANT. Pour ne pas inviter à la
  /// procrastination : repoussée déjà [kNowPostponeWarn] fois, la feuille
  /// propose d'abord d'en faire 5 minutes ; une action de ta parole le dit.
  Future<void> _postponeStake(Stake s) async {
    final g = s.gesture;
    final key = g.key;
    _clearPostpones();
    final count = _nowPostpones[key] ?? 0;
    final isAction = g.kind == StakeGestureKind.action && g.action != null;
    final inParole = s.gains.any((x) => x.label.startsWith('Parole tenue'));
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text('Pas maintenant ?', style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(g.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          if (count >= kNowPostponeWarn)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0x33F2C46B), borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Déjà repoussée $count fois. Et si tu en faisais juste 5 minutes ?',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                FilledButton(onPressed: () => Navigator.pop(c, 'five'), child: const Text('5 minutes, maintenant')),
              ]),
            ),
          if (inParole)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Text('Elle fait partie de ta parole : la repousser à demain fait perdre Parole tenue aujourd’hui.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFFF2C46B))),
            ),
          ListTile(
              key: const ValueKey('postpone-later'),
              leading: const Icon(Icons.schedule),
              title: const Text('Plus tard aujourd’hui'),
              subtitle: const Text('elle revient dans 2 h'),
              onTap: () => Navigator.pop(c, 'later')),
          if (isAction)
            ListTile(
                key: const ValueKey('postpone-tomorrow'),
                leading: const Icon(Icons.wb_sunny_outlined),
                title: const Text('Viser demain'),
                subtitle: const Text('elle sera sous la main demain'),
                onTap: () => Navigator.pop(c, 'tomorrow')),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'five') {
      _runStake(s);
      return;
    }
    setState(() {
      _nowPostpones[key] = count + 1;
      _nowPostponedAt[key] = DateTime.now().millisecondsSinceEpoch;
      if (choice == 'later') {
        _nowSnooze[key] = DateTime.now().add(const Duration(minutes: kNowSnoozeMin)).millisecondsSinceEpoch;
      }
    });
    unawaited(_saveNowPrefs());
    if (choice == 'tomorrow' && isAction) {
      final sync = widget.sync ?? FirestoreSync();
      final a = g.action!;
      a.focusDate = focusToday().add(const Duration(days: 1));
      if (g.project != null) {
        await sync.patchActionOf(g.project!, a);
      } else if (g.owner != null) {
        await sync.updateOwnActions(g.owner!.id, g.owner!.ownActions);
      }
      widget.logic.onChange();
      widget.badges?.load(refresh: true);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
        content: Text(choice == 'later' ? '« ${g.title} » revient dans 2 h' : '« ${g.title} » visée demain')));
  }

  void _runStake(Stake s) {
    final g = s.gesture;
    final logic = widget.logic;
    switch (g.kind) {
      case StakeGestureKind.routine:
        if (g.activity != null) routinePlusWithUndo(context, logic, g.activity!);
      case StakeGestureKind.activity:
        if (g.activity != null) logic.start(g.activity!.id);
      case StakeGestureKind.block:
        if (g.block != null) (widget.onNowLaunch ?? widget.onLaunch)?.call(g.block!);
      case StakeGestureKind.action:
        final a = g.action;
        if (a == null) break;
        final acts = logic.state.activeActivities;
        Activity? byId(String? id) => id == null ? null : acts.where((x) => x.id == id).firstOrNull;
        final chrono = byId(a.linkedActivityId) ?? byId(g.project?.linkedActivityId) ?? g.owner;
        showActionFocusScreen(context,
                logic: logic, action: a, project: g.project, task: g.task, ownerActivity: g.owner, chronoActivity: chrono, sync: widget.sync ?? FirestoreSync())
            .then((_) {
          if (mounted) setState(() {});
        });
        return;
      case StakeGestureKind.reading:
        final o = g.objective;
        if (o == null) break;
        noteReadingQuick(context, sync: widget.sync ?? FirestoreSync(), objective: o).then((ok) async {
          if (ok) await widget.badges?.load(refresh: true);
          if (mounted) setState(() {});
        });
        return;
    }
    if (mounted) setState(() {});
  }

  /// Déblocages à signaler : calculés à l'ouverture de l'onglet, marqués vus
  /// aussitôt (le signal ne revient jamais), affichés jusqu'au « × » / « Voir ».
  Future<void> _loadBadgeSignals() async {
    final bc = widget.badges;
    if (bc == null) return;
    try {
      final d = await bc.load();
      final s = await bc.takeSignals(d);
      // Le tableau des enjeux attend le deck : on redessine même sans signal.
      if (mounted) setState(() => _badgeSignals = s.isNotEmpty ? s : _badgeSignals);
    } catch (_) {}
  }


  /// Ligne « PROGRAMME DU JOUR » (§ 3.3) : liens Demain / Modifier + outils
  /// (sync agenda, liste ⇄ frise, reprogrammer) — plus de boutons épinglés.
  bool _programOpen = false;

  /// Le programme du jour dans une feuille (tuile PROGRAMME, jauge).
  void _openProgramSheet() {
    if (_programOpen || !mounted) return;
    _programOpen = true;
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final link = dark ? kBPrimary : cs.primary;
    final text3 = dark ? kBText3 : cs.onSurface.withOpacity(.55);
    // « Demain » bascule DANS la feuille (retour user 2026-10-30) : la page ne bouge pas.
    var tomorrow = false;
    // Une réserve de blocs par jour affiché, sous la liste comme sous la frise.
    final trays = <String, BlockTrayController>{};
    showFiche<void>(context, builder: (ctx, scroll) {
      return StatefulBuilder(builder: (ctx, setLocal) {
        final date = tomorrow ? _ymd(widget.logic.livedToday.add(const Duration(days: 1))) : widget.logic.livedTodayYmd;
        final tray = trays.putIfAbsent(date, BlockTrayController.new);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // En-tête et bascule Liste / Frise fixes : seul le programme défile dessous.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _programTop(cs, link, text3,
                tomorrow: tomorrow,
                onToggleDay: () => setLocal(() => tomorrow = !tomorrow),
                refresh: () {
                  setLocal(() {});
                  if (mounted) setState(() {});
                })),
          ),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 40),
              children: [_programBody(date, tomorrow: tomorrow, tray: tray)],
            ),
          ),
          BlockTray(key: ValueKey('tray-$date'), controller: tray, logic: widget.logic, date: date),
        ]);
      });
    }).whenComplete(() {
      _programOpen = false;
      for (final t in trays.values) {
        t.dispose();
      }
      if (mounted) setState(() {});
    });
  }

  /// En-tête et bascule liste ⇄ frise. Sans [onToggleDay], c'est la page qui change de jour ;
  /// la feuille, elle, bascule toute seule entre aujourd'hui et demain.
  List<Widget> _programTop(ColorScheme cs, Color link, Color text3,
      {required bool tomorrow, VoidCallback? onToggleDay, required VoidCallback refresh}) {
    return [
      _programHeader(cs, link, text3, tomorrow: tomorrow, onToggleDay: onToggleDay),
      const SizedBox(height: 4),
      // Liste ⇄ frise, persistée. En tête depuis que la frise se manipule (2026-12-30).
      SegmentedButton<bool>(
        key: const ValueKey('program-view'),
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact, textStyle: TextStyle(fontFamily: kAppFont, fontSize: 13, fontWeight: FontWeight.w700)),
        segments: const [
          ButtonSegment(value: false, icon: Icon(Icons.view_list_outlined, size: 16), label: Text('Liste')),
          ButtonSegment(value: true, icon: Icon(Icons.calendar_view_day_outlined, size: 16), label: Text('Frise')),
        ],
        selected: {_timeline},
        onSelectionChanged: (v) {
          _timeline = v.first;
          refresh();
          SharedPreferences.getInstance().then((p) => p.setBool(_timelinePrefKey, _timeline));
        },
      ),
    ];
  }

  /// Le programme lui-même, en liste ou en frise. La clé par date force un nouveau state
  /// (nouveau stream Firestore) quand on bascule aujourd'hui ↔ demain.
  Widget _programBody(String date, {required bool tomorrow, BlockTrayController? tray}) {
    if (_timeline) {
      return DayTimelineView(
        key: ValueKey('tl-$date'),
        date: date,
        logic: widget.logic,
        visible: widget.visible,
        tray: tray,
        // ▶ n'a de sens que pour le jour même (chrono maintenant).
        onLaunch: tomorrow ? null : widget.onLaunch,
        onOpenSource: widget.onOpenSource,
      );
    }
    return DailyScheduleView(
      key: ValueKey(date),
      date: date,
      logic: widget.logic,
      visible: widget.visible,
      onLaunch: tomorrow ? null : widget.onLaunch,
      onLaunchTimed: tomorrow ? null : widget.onNowLaunchTimed,
      onStop: tomorrow ? null : widget.onStopTimer,
      onOpenSource: widget.onOpenSource,
      onRegisterScrollToMinute: (fn) => _listScrollToMinute = fn,
      tray: tray,
      title: '',
      emptyText: tomorrow
          ? 'Rien de prévu pour demain.\nTouche pour ajouter un bloc, ou demande à Claude/ORION de planifier ta journée.'
          : _domainsPlaceholder(),
    );
  }

  Widget _programHeader(ColorScheme cs, Color link, Color text3, {required bool tomorrow, VoidCallback? onToggleDay}) {
    Widget tlink(String label, VoidCallback onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text(label,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: link)),
          ),
        );
    return Row(children: [
      Expanded(
        child: Text(tomorrow ? 'PROGRAMME DE DEMAIN' : 'PROGRAMME DU JOUR',
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.3, color: text3)),
      ),
      tlink(tomorrow ? 'Aujourd\'hui' : 'Demain', onToggleDay ?? () => setState(() => _showTomorrow = !_showTomorrow)),
      tlink('Modifier', () {
        final n = DateTime.now();
        _openPlan(tomorrow ? _ymd(n.add(const Duration(days: 1))) : _ymd(n));
      }),
      IconButton(
        tooltip: 'Synchroniser Google Agenda',
        visualDensity: VisualDensity.compact,
        icon: _syncing
            ? const SizedBox(
                width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(Icons.sync_rounded, size: 18, color: text3),
        onPressed: _syncing ? null : _forceSync,
      ),
      if (!tomorrow)
        IconButton(
          tooltip: 'Reprogrammer la journée',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.delete_sweep_outlined, size: 18, color: cs.error.withOpacity(.85)),
          onPressed: _replanToday,
        ),
    ]);
  }

}

/// Action visée aujourd'hui, avec son porteur (projet › tâche ou activité).
class _FocusedItem {
  final TaskAction action;
  final Project? project;
  final ProjectTask? task;
  final Activity? owner;
  const _FocusedItem(this.action, {this.project, this.task, this.owner});
}

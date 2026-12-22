import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'package:productivitwo_v1/utils/elan_logic.dart' show dedupeMoodMarks;
import 'package:productivitwo_v1/utils/elan_view.dart' show todayElanValues;
import 'package:productivitwo_v1/utils/mode.dart';
import 'package:productivitwo_v1/web/mode_web.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/life_natures.dart' show DomainNature, leisureIdsOf, parseNatures;
import 'package:productivitwo_v1/utils/minimum.dart' show MinimumPeriod, parseMinimumPeriods, minimumOn;
import 'package:productivitwo_v1/utils/rank_plan.dart' show RankGoal, chosenEfforts, dayRule, planYmd;
import 'package:productivitwo_v1/utils/week_capacity.dart' show DayLimits;
import 'package:productivitwo_v1/utils/actions_logic.dart' show focusDayStartMin, overdueActionCount;
import 'package:productivitwo_v1/web/help_sheet.dart';
import 'package:productivitwo_v1/web/assistant_engine.dart';
import 'package:productivitwo_v1/web/assistant_widget.dart';
import 'package:productivitwo_v1/web/coach_console_screen.dart';
import 'package:productivitwo_v1/web/views/actions_view.dart';
import 'package:productivitwo_v1/web/coaching_screen.dart';
import 'package:productivitwo_v1/widgets/coach_space_sheet.dart';
import 'package:productivitwo_v1/web/views/today_view.dart';
import 'package:productivitwo_v1/web/views/week_view.dart';
import 'package:productivitwo_v1/web/views/projects_view.dart';
import 'package:productivitwo_v1/web/views/project_plan_view.dart';
import 'package:productivitwo_v1/web/vision_dialog.dart';
import 'package:productivitwo_v1/web/views/library_view.dart';
import 'package:productivitwo_v1/web/views/archives_view.dart';
import 'package:productivitwo_v1/web/chrono_launcher.dart';
import 'package:productivitwo_v1/web/focus_pill.dart';
import 'package:productivitwo_v1/web/views/documents_view.dart';
import 'package:productivitwo_v1/web/views/orion_view.dart';
import 'package:productivitwo_v1/web/tokens_panel.dart';
import 'package:productivitwo_v1/web/web_shell.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/web/ui_scale.dart';
import 'package:productivitwo_v1/web/desktop_dialog.dart';
import 'package:productivitwo_v1/web/assistant_history_sheet.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/storage.dart';
import 'package:productivitwo_v1/widgets/onboarding_screen.dart';

class WebHomeScreen extends StatefulWidget {
  final bool isDemo;
  const WebHomeScreen({super.key, this.isDemo = false});

  @override
  State<WebHomeScreen> createState() => _WebHomeScreenState();
}

class _WebHomeScreenState extends State<WebHomeScreen> {
  final _sync = FirestoreSync();
  List<Project> _projects = [];
  List<Domain> _domains = [];
  List<StrategicObjective> _objectives = [];
  List<Activity> _activities = [];
  List<Session> _recentSessions = [];
  List<HabitHit> _recentHits = [];
  Map<String, List<Map<String, dynamic>>> _documentsByProject = {};
  bool _loading = true;
  // Refonte web 2026-09 : barre d'onglets en haut (`WebTab`), Aujourd'hui
  // est la vue d'arrivée.
  WebTab _tab = WebTab.today;
  // Fiche projet (Plan d'action · Gantt · Document) hébergée DANS le shell :
  // recouvre la vue courante, la barre reste utilisable — null = aucun projet
  // ouvert.
  ({Project project, String? taskId})? _shellProject;
  // Bibliothèque filtrée sur un projet (« Tout voir » de la fiche projet).
  String? _libraryProjectId;
  // Focus : la vue Aujourd'hui porte l'état (chrono, cible) ; la pastille de
  // la barre et le tiroir le lisent par cette clé.
  final _todayKey = GlobalKey<TodayViewState>();
  bool _focusDrawerOpen = false;

  /// Pastille Focus : sur Aujourd'hui la bande est déjà à l'écran (on y
  /// revient si la fiche projet la recouvre) ; ailleurs → tiroir.
  void _onFocusPill() {
    if (_tab == WebTab.today) {
      setState(() => _shellProject = null);
      return;
    }
    setState(() => _focusDrawerOpen = !_focusDrawerOpen);
  }

  void _openLibraryFor(String projectId) => setState(() {
        _libraryProjectId = projectId;
        _tab = WebTab.library;
        _shellProject = null;
      });

  void _openProjectInShell(Project project, {String? taskId}) =>
      setState(() => _shellProject = (project: project, taskId: taskId));
  List<AssistantMessageData> _assistantMessages = [];
  StreamSubscription<List<Project>>? _projectsSub;
  StreamSubscription<bool>? _autoPlanSub;
  // Journée vécue (`data/meta.dayStartMin`, défaut 5 h) : les vues basculent
  // à cette heure, pas à minuit — comme le mobile.
  StreamSubscription<Map<String, dynamic>>? _metaSub;
  int _dayStartMin = kDefaultDayStartMin;

  /// Mémoire « titre de rendez-vous → activité » (`data/meta.mirrorActivities`).
  Map<String, String> _mirrorActivities = const {};
  // « Monter de rang » (bandeau de Cette semaine) : stratégie, natures de domaine et périodes au minimum du compte.
  RankGoal? _rankGoal;
  DayLimits _limits = const DayLimits();
  Map<String, DomainNature> _natures = const {};
  List<MinimumPeriod> _minimum = const [];
  bool _metaReady = false;
  bool? _autoPlan;
  // Mode du jour (Modes et coups lot 5) = dernier pointage d'élan de la journée vécue.
  StreamSubscription<List<MoodMark>>? _moodSub;
  List<MoodMark> _moodMarks = const [];
  DayMode get _mode => modeOf(_moodMarks, DateTime.now(), _dayStartMin);
  // Console coaching : bouton 🎓 visible seulement si le compte est coach
  // (sonde coachApi — 403 pour tout le monde d'autre).
  bool _isCoach = false;
  // Onboarding auto-ouvert UNE fois par session quand le compte est vide.
  bool _onboardingPrompted = false;
  StreamSubscription<User?>? _authSub;

  @override
  void initState() {
    super.initState();
    _load();
    // Sonde coach accrochée à l'ÉTAT D'AUTH (pas one-shot) : au chargement,
    // Firebase restaure la session APRÈS initState — une sonde immédiate
    // répondait « non connecté » et le bouton 🎓 n'apparaissait jamais.
    _authSub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (u == null) {
        if (mounted) setState(() => _isCoach = false);
        return;
      }
      probeCoachAccess().then((ok) {
        if (mounted) setState(() => _isCoach = ok);
      });
    });
    // Sync temps réel des projets : les tâches/actions validées (ici, sur un
    // autre appareil, ou par Claude/MCP) se reflètent sans recharger la page.
    _projectsSub = _sync.streamProjects().listen((projects) {
      if (mounted) setState(() => _projects = projects);
    });
    _metaSub = _sync.streamMetaDoc().listen((m) {
      final v = parseDayStartMin(m['dayStartMin']);
      focusDayStartMin = v;
      if (v != _dayStartMin && mounted) setState(() => _dayStartMin = v);
      final raw = m['mirrorActivities'];
      final memory = raw is Map ? {for (final e in raw.entries) e.key.toString(): e.value.toString()} : const <String, String>{};
      if (mounted && !mapEquals(memory, _mirrorActivities)) setState(() => _mirrorActivities = memory);
      if (!mounted) return;
      setState(() {
        _rankGoal = RankGoal.from(m['rankGoal']);
        _limits = DayLimits.from(m['dayLimits'], m['dayWindow']);
        final natures = m['lifeNatures'];
        _natures = natures is Map ? parseNatures(Map<String, dynamic>.from(natures)) : const {};
        _minimum = parseMinimumPeriods(m['minimumPeriods']);
        _metaReady = true;
        _refreshLeisure();
      });
    });
    _autoPlanSub = _sync.streamAutoPlan().listen((v) {
      if (mounted) setState(() => _autoPlan = v);
    });
    _moodSub = _sync.streamMoodMarks().listen((m) {
      if (mounted) setState(() => _moodMarks = dedupeMoodMarks(m));
    });
  }

  @override
  void dispose() {
    _projectsSub?.cancel();
    _autoPlanSub?.cancel();
    _moodSub?.cancel();
    _metaSub?.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  /// L'effort visé de chaque jour (rang choisi pour ce dimanche) et ce qui est déjà fait aujourd'hui.
  ({Map<String, int> efforts, int done}) _dayEfforts() {
    if (_rankGoal == null) return (efforts: const {}, done: 0);
    // Le niveau ne sert qu'au rang proposé par défaut : ici, le rang est choisi.
    final rule = dayRule(sessions: _recentSessions, activities: _activities, now: DateTime.now(), level: 0, leisureIds: leisureActivityIds, dayStartMin: _dayStartMin);
    if (minimumOn(_minimum, planYmd(rule.today)) != null) return (efforts: const {}, done: 0);
    return (efforts: chosenEfforts(rule, _rankGoal, limits: _limits), done: rule.done);
  }

  void _refreshLeisure() => leisureActivityIds = leisureIdsOf(_domains, _activities, _natures);

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _sync.fetchProjects(),
        _sync.fetchStrategicObjectives(),
        _sync.fetchApiTokens(),
        _sync.fetchDomains(),
        _sync.fetchDocuments(),
        _sync.fetchActivities(),
        _sync.fetchRecentSessions(7),
        _sync.fetchRecentHabitHits(7),
      ]);
      if (!mounted) return;
      final allDocs = results[4] as List<Map<String, dynamic>>;
      // Group documents by projectId. Les playbooks (ancien « Document de
      // pilotage » Markdown, onglet retiré en 2026-10 au profit des Checklists)
      // ne sont pas des HTML : on ne les montre pas dans le viewer.
      final byProject = <String, List<Map<String, dynamic>>>{};
      for (final doc in allDocs) {
        if ((doc['category'] as String?) == 'playbook') continue;
        final pid = doc['projectId'] as String?;
        if (pid != null && pid.isNotEmpty) {
          byProject.putIfAbsent(pid, () => []).add(doc);
        }
      }
      final loadedProjects = results[0] as List<Project>;
      final loadedDomains = results[3] as List<Domain>;

      setState(() {
        _projects = loadedProjects;
        _domains = loadedDomains;
        _objectives = (results[1] as List<StrategicObjective>)
            .where((o) => o.status == 'active')
            .toList();
        _activities = results[5] as List<Activity>;
        _refreshLeisure();
        _recentSessions = results[6] as List<Session>;
        _recentHits = results[7] as List<HabitHit>;
        _documentsByProject = byProject;
        _loading = false;
      });

      // Onboarding déterministe (catalogue domaines/activités/routines) :
      // un compte VIDE — créé directement sur le web, ex. un coaché invité —
      // démarre ici sans avoir besoin de l'app mobile. Même écran que le
      // mobile ; la persistance passe par un AppLogic dédié (save local web
      // + pushAll Firestore), et le mobile récupérera tout à la synchro.
      if (!_onboardingPrompted &&
          loadedDomains.isEmpty &&
          (results[5] as List<Activity>).isEmpty) {
        _onboardingPrompted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final store = FileStore();
          final st = AppState(
            domains: [],
            activities: [],
            sessions: [],
            habitProgress: [],
          );
          late final AppLogic onboardingLogic;
          onboardingLogic = AppLogic(st, () {
            store.save(onboardingLogic.state);
            _sync.pushAll(onboardingLogic.state);
          })
            ..sync = _sync;
          Navigator.of(context).push(MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => OnboardingScreen(
              logic: onboardingLogic,
              sync: _sync,
              onDone: () {
                Navigator.of(context).pop();
                _load();
              },
            ),
          ));
        });
      }

      // Évaluation de l'assistant après chargement
      final messages = await AssistantEngine.evaluate(
        projects: loadedProjects,
        domains: loadedDomains,
      );
      if (mounted && messages.isNotEmpty) {
        assistantActionHandler = _handleAssistantAction;
        assistantMessagesNotifier.value = messages;
        setState(() => _assistantMessages = messages);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void _showTokensPanel(BuildContext context) {
    // Dialog desktop centrée (lot 1b) — plus de bottom sheet sur le web.
    showDesktopDialog(context, builder: (_) => TokensPanel(sync: _sync));
  }

  void _go(WebTab tab) => setState(() {
        _tab = tab;
        _focusDrawerOpen = false;
        // Aujourd'hui : la frise se recentre sur l'heure courante.
        if (tab == WebTab.today) _todayKey.currentState?.scrollToNow();
        // Naviguer ferme aussi la fiche projet hébergée — sinon l'overlay
        // masquait la vue choisie.
        _shellProject = null;
      });

  // Agent ORION : plus un onglet, une route plein écran derrière le menu ⋯.
  void _openOrion() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: kBBg,
          appBar: AppBar(
            backgroundColor: kBBar,
            surfaceTintColor: Colors.transparent,
            title: const Text('Agent ORION'),
          ),
          body: OrionView(sync: _sync),
        ),
      ));

  /// Programmation automatique : la routine Claude du matin lit ce réglage
  /// (plan_day) avant d'écrire le programme ; off = fonctionnement manuel.
  Future<void> _toggleAutoPlan() async {
    final next = !(_autoPlan ?? false);
    await _sync.setAutoPlan(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
      content: Text(next
          ? 'Programmation automatique activée : Claude complète ton programme chaque matin vers 6 h.'
          : 'Programmation automatique désactivée : retour au mode manuel.'),
      duration: const Duration(seconds: 4),
    ));
  }

  /// Poser un mode = pointer l'élan (2 / 3 / 4) sur le créneau courant — même
  /// donnée que le mobile, le flux `mood_marks` met la barre à jour.
  Future<void> _pickMode() async {
    final m = await showWebModeDialog(context, _mode);
    if (m == null || !mounted) return;
    final mark = moodMarkForMode(m, dayStartMin: _dayStartMin);
    setState(() => _moodMarks = dedupeMoodMarks([..._moodMarks, mark]));
    await _sync.saveMoodMark(mark);
  }

  void _onMenu(WebMenuItem item) {
    switch (item) {
      case WebMenuItem.mode:
        _pickMode();
      case WebMenuItem.orion:
        _openOrion();
      case WebMenuItem.messages:
        AssistantHistorySheet.show(context);
      case WebMenuItem.coachConsole:
        Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const CoachConsoleScreen()));
      case WebMenuItem.vision:
        showVisionDialog(context);
      case WebMenuItem.claude:
        _showTokensPanel(context);
      case WebMenuItem.autoPlan:
        _toggleAutoPlan();
      case WebMenuItem.uiScale:
        showUiScaleDialog(context);
      case WebMenuItem.help:
        showHelpSheet(context);
      case WebMenuItem.logout:
        FirebaseAuth.instance.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {}

    return Scaffold(
      backgroundColor: kBBg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WebTopBar(
            selected: _tab,
            onSelect: _go,
            sync: _sync,
            signedIn: user != null,
            userName: user?.displayName ?? user?.email ?? '',
            isCoach: _isCoach,
            isDemo: widget.isDemo,
            hasAssistantMessages: _assistantMessages.isNotEmpty,
            autoPlan: _autoPlan,
            mode: _mode,
            elanTrail: todayElanValues(_moodMarks, DateTime.now(), _dayStartMin).values,
            elanCurrent: todayElanValues(_moodMarks, DateTime.now(), _dayStartMin).current,
            overdueCount: overdueActionCount(_projects, DateTime.now()),
            onMyCoach: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CoachSpaceScreen())),
            onMenu: _onMenu,
            chrono: FocusPill(
              todayKey: _todayKey,
              fallback: ChronoLauncher(sync: _sync),
              onTap: _onFocusPill,
            ),
          ),
          if (widget.isDemo) const DemoBanner(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _viewsStack(),
          ),
        ],
      ),
    );
  }

  // Vues du shell — un enfant par `WebTab`, dans l'ordre de l'enum.
  // IndexedStack garde l'état (scroll, filtres) de chaque vue.
  Widget _viewsStack() {
    final activeProjects =
        _projects.where((p) => p.status != 'archived').toList();
    return Stack(
      children: [
        IndexedStack(
          index: _tab.index,
          children: [
            TodayView(
              key: _todayKey,
              projects: activeProjects,
              domains: _domains,
              activities: _activities,
              sync: _sync,
              objectives: _objectives,
              documentsByProject: _documentsByProject,
              onOpenProject: _openProjectInShell,
              onOpenProjects: () => _go(WebTab.projects),
              onOpenWeek: () => _go(WebTab.week),
              onOpenActions: () => _go(WebTab.actions),
              dayStartMin: _dayStartMin,
              mode: _mode,
              mirrorActivities: _mirrorActivities,
            ),
            WeekView(
              projects: _projects,
              domains: _domains,
              sync: _sync,
              onOpenProject: _openProjectInShell,
              dayStartMin: _dayStartMin,
              activities: _activities,
              objectives: _objectives,
              mirrorActivities: _mirrorActivities,
              rankReady: _metaReady && _activities.isNotEmpty,
              rankGoal: _rankGoal,
              minimumPeriods: _minimum,
              onRankGoal: (g) {
                setState(() => _rankGoal = g);
                _sync.replaceMetaField('rankGoal', g.toJson());
              },
              limits: _limits,
              onLimits: (l) {
                final old = _limits;
                setState(() => _limits = l);
                if (l.window != old.window) _sync.saveDayWindow(l.window);
                // Remplacé en entier : une fusion garderait un jour redevenu libre.
                if (!mapEquals(l.perDay, old.perDay)) _sync.replaceMetaField('dayLimits', l.perDay);
              },
            ),
            ProjectsView(
              projects: _projects,
              domains: _domains,
              activities: _activities,
              objectives: _objectives,
              recentSessions: _recentSessions,
              recentHits: _recentHits,
              sync: _sync,
              onRefresh: _load,
              onOpenProject: _openProjectInShell,
              dayStartMin: _dayStartMin,
            ),
            ActionsView(
              projects: _projects,
              domains: _domains,
              activities: _activities,
              sync: _sync,
              onRefresh: _load,
              onOpenProject: _openProjectInShell,
              dayStartMin: _dayStartMin,
            ),
            LibraryView(
              key: ValueKey('library/${_libraryProjectId ?? ''}'),
              documents: DocumentsView(
                projects: _projects,
                domains: _domains,
                documentsByProject: _documentsByProject,
                sync: _sync,
                onChanged: _load,
                projectId: _libraryProjectId,
                onClearFilter: () => setState(() => _libraryProjectId = null),
              ),
              organisation: ArchivesView(sync: _sync),
            ),
          ],
        ),
        // Fiche projet DANS le shell (Plan d'action · Gantt · Document) :
        // recouvre la vue active, la barre reste utilisable.
        if (_shellProject != null)
          Positioned.fill(
            child: ProjectPlanView(
              key:
                  ValueKey('${_shellProject!.project.id}/${_shellProject!.taskId}'),
              project: _shellProject!.project,
              projects: _projects,
              targetTaskId: _shellProject!.taskId,
              domains: _domains,
              activities: _activities,
              recentSessions: _recentSessions,
              documents:
                  _documentsByProject[_shellProject!.project.id] ?? const [],
              sync: _sync,
              onClose: () {
                setState(() => _shellProject = null);
                _load();
              },
              onChanged: _load,
              onOpenLibrary: _openLibraryFor,
              limits: _limits,
              efforts: _dayEfforts().efforts,
              doneToday: _dayEfforts().done,
            ),
          ),
        // Tiroir Focus (pastille de la barre, hors Aujourd'hui) : par-dessus
        // tout, fiche projet comprise.
        if (_focusDrawerOpen)
          Positioned.fill(
            child: FocusDrawer(
              todayKey: _todayKey,
              onClose: () {
                if (_focusDrawerOpen) setState(() => _focusDrawerOpen = false);
              },
            ),
          ),
      ],
    );
  }

  void _handleAssistantAction(AssistantActionData action) {
    switch (action.type) {
      case 'open_day_plan':
        _go(WebTab.today);
      case 'open_project':
        final projectId = action.payload?['projectId'] as String?;
        if (projectId == null) return;
        final p = _projects.where((p) => p.id == projectId).firstOrNull;
        if (p == null) return;
        _openProjectInShell(p);
      case 'open_gantt_task':
        final projectId = action.payload?['projectId'] as String?;
        final taskId = action.payload?['taskId'] as String?;
        if (projectId == null) return;
        final p = _projects.where((p) => p.id == projectId).firstOrNull;
        if (p == null) return;
        _openProjectInShell(p, taskId: taskId);
      case 'open_activity':
        _go(WebTab.today);
    }
  }
}

import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/block_colors.dart';
import 'package:productivitwo_v1/utils/project_placing.dart';
import 'package:productivitwo_v1/widgets/project_placing_sheet.dart';
import 'package:productivitwo_v1/widgets/remove_block_sheet.dart';
import 'package:productivitwo_v1/utils/actions_logic.dart' show flowTaskOf, focusToday, isFolderProject, clientRoots, inClient, rootProjectOf, kFlowTaskId;
import 'package:productivitwo_v1/utils/domain_colors.dart';
import 'package:productivitwo_v1/utils/palier_colors.dart';
import 'package:productivitwo_v1/utils/coups.dart' show coupProjectIds;
import 'package:productivitwo_v1/utils/mode.dart';
import 'package:productivitwo_v1/utils/progress_bricks.dart';
import 'package:productivitwo_v1/utils/project_moment.dart';
import 'package:productivitwo_v1/widgets/moment_item.dart';
import 'package:productivitwo_v1/widgets/new_project_sheet.dart';
import 'package:productivitwo_v1/widgets/project_fiche_sheet.dart';
import 'package:productivitwo_v1/widgets/project_sheet.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart' show kBSurface, kBLine;
import 'package:productivitwo_v1/widgets/status_row.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:productivitwo_v1/utils/projects_today.dart';
import 'package:productivitwo_v1/utils/checklist_logic.dart' show setActionDone;
import 'package:productivitwo_v1/widgets/confirm_done.dart' show confirmDone;
import 'package:productivitwo_v1/widgets/action_focus_screen.dart' show showActionFocusScreen;
import 'package:productivitwo_v1/widgets/capture_triage_sheet.dart' show showCaptureTriageSheet;
import 'package:productivitwo_v1/widgets/actions_view.dart' show ActionsView;
import 'package:productivitwo_v1/run_session_store.dart' show RunSessionStore;
import 'package:productivitwo_v1/utils/modules.dart' show AppModule;
import 'package:productivitwo_v1/utils/offensive.dart' show kOffensiveKind, kPressingFront, kTodayFront;
import 'package:productivitwo_v1/utils/work_split.dart';
import 'package:productivitwo_v1/widgets/work_sessions_section.dart';
import 'package:productivitwo_v1/widgets/mode_glyph.dart' show ModeGlyph;
import 'package:productivitwo_v1/widgets/offensive_screen.dart' show kOffensiveAccent, showOffensiveScreen;
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/utils/default_estimate.dart' show defaultEstimateFor;
import 'package:productivitwo_v1/utils/lived_day.dart' show kDefaultDayStartMin, ymdDashOf;
import 'package:productivitwo_v1/utils/project_health.dart' show ganttOrder;
import 'package:productivitwo_v1/utils/project_progress.dart';
import 'package:productivitwo_v1/widgets/next_actions_section.dart' show showCreateActionOrProjectSheet;
import 'package:productivitwo_v1/widgets/project_progress_view.dart';
import 'package:productivitwo_v1/utils/interventions.dart' show Intervention;
import 'package:productivitwo_v1/utils/projects_in_progress.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/widgets/projects_in_progress_view.dart';

/// Onglet Projets « une carte, une fiche » (2026-10, handoff
/// `docs/specs/une-carte-une-fiche-2026-10/README.md`, lot 1) : en haut la
/// carte PROJET DU MOMENT (séance la plus proche, sinon le plus en retard sur
/// son plan — `rankProjectMoments`), puis une ligne par projet (tâches faites
/// avec le repère « attendu aujourd'hui », état en couleur), et des sections
/// repliées À venir / Terminés / En veille. Tap = fiche projet
/// (`showProjectFiche`) ; le plan détaillé reste `showProjectSheet`.
/// **Mur des projets** (2026-10) : chaque ligne porte la rangée de briques du
/// projet (`projectBricks`, une brique par tâche remplie par ses actions, trait
/// « attendu aujourd'hui ») ; tap sur une brique = la fiche de cette tâche.
class GoalsView extends StatefulWidget {
  final List<Domain> domains;
  final List<Activity> activities;
  final List<Session> sessions;
  final void Function(Activity activity, Project project, ProjectTask task)? onStartTimer;
  final void Function(int doneCount)? onBadgeCheck;
  final Widget? header;
  /// Onglet affiché : à chaque retour sur Projets, tous les projets se replient.
  final bool visible;
  /// État des chronos pour la fiche de tâche (chip « chrono en cours », temps passé, Arrêter).
  final AppLogic? logic;
  /// Projets fournis, sans Firestore (tests seulement).
  @visibleForTesting
  final List<Project>? preview;
  /// Le programme des jours, sans Firestore (tests seulement).
  @visibleForTesting
  final PlacingIo? placingIo;

  const GoalsView({
    this.preview,
    this.placingIo,
    this.visible = true,
    super.key,
    required this.domains,
    this.activities = const [],
    this.sessions = const [],
    this.onStartTimer,
    this.onBadgeCheck,
    this.header,
    this.logic,
  });

  @override
  State<GoalsView> createState() => _GoalsViewState();
}

class _GoalsViewState extends State<GoalsView> {
  static const _kFoldedKey = 'projects_sections_folded';
  List<Project> _projects = [];
  final _sync = FirestoreSync();
  StreamSubscription<List<Project>>? _projectsSub;
  /// « Une liste, un seul bloc ouvert » : l'item ouvert (le premier par défaut).
  final _open = OpenItem();
  final _scroll = ScrollController();
  /// Coups en cours (Modes et coups) : en mode En forme, leurs projets passent en tête.
  Set<String> _coupProjectIds = const {};
  Set<String> _folded = {'upcoming', 'done', 'archived', 'loose'};
  /// Filtres Domaine / Pour (2026-10), persistés comme dans Actions.
  static const _kDomainKey = 'projects_domain_filter';
  static const _kClientKey = 'projects_client_filter';
  Set<String> _domainFilter = {};
  String? _clientFilter;
  /// Actions faites par projet sur 7 jours (le mur de la semaine), recalculé à chaque dessin.
  Map<String, int> _doneWeek = const {};
  // 3 onglets (2026-11-01) : les actions vivent ici.
  StreamSubscription<List<CaptureItem>>? _captureSub;
  List<CaptureItem> _pendingCaptures = const [];
  bool _todayAll = false;
  static const _kTodayMax = 5;
  /// Mes projets | Mon travail (2026-12-09, `utils/work_split.dart`) : le côté affiché, gardé sur l'appareil.
  static const _kSideKey = 'projects_side';
  ProjectSide _side = ProjectSide.own;

  Map<String, String> get _sides => widget.logic?.projectSides ?? const {};
  /// Le côté de chaque projet, recalculé à chaque dessin (`_readSides`).
  Map<String, ProjectSide> _sideMap = const {};
  ProjectSide _sideOf(Project p) => _sideMap[p.id] ?? ProjectSide.own;

  /// La bascule n'existe que s'il y a du travail à séparer : sans projet à séances, l'onglet reste entier.
  bool _split = false;

  void _readSides() {
    _sideMap = sidesOf(_projects, overrides: _sides);
    _split = _projects.any((p) => p.status == 'active' && !isFolderProject(p, _projects) && _sideOf(p) == ProjectSide.work);
  }

  Future<void> _setSide(ProjectSide side) async {
    if (side == _side) return;
    setState(() {
      _side = side;
      _todayAll = false;
    });
    _open.reset();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSideKey, side == ProjectSide.work ? kSideWork : kSideOwn);
  }

  List<Domain> get domains => widget.domains;

  @override
  void initState() {
    super.initState();
    _loadPlaced();
    if (widget.preview != null) {
      _projects = widget.preview!;
      return;
    }
    _subscribeProjects();
    _captureSub = _sync.streamCaptures().listen((items) {
      if (mounted) setState(() => _pendingCaptures = items.where((i) => i.status == 'pending').toList());
    }, onError: (_) {});
    _sync.fetchStrategicObjectives().then((all) {
      if (mounted) setState(() => _coupProjectIds = coupProjectIds(all, DateTime.now()));
    }).catchError((_) {});
    SharedPreferences.getInstance().then((prefs) {
      final v = prefs.getStringList(_kFoldedKey);
      final d = prefs.getStringList(_kDomainKey);
      final c = prefs.getString(_kClientKey);
      if (!mounted) return;
      setState(() {
        if (v != null) _folded = v.toSet();
        if (d != null) _domainFilter = d.toSet();
        _clientFilter = c;
        if (prefs.getString(_kSideKey) == kSideWork) _side = ProjectSide.work;
      });
    });
  }

  @override
  void didUpdateWidget(covariant GoalsView old) {
    super.didUpdateWidget(old);
    if (widget.visible && !old.visible) {
      _open.reset();
      _loadPlaced();
    }
  }

  Future<void> _toggleDomain(String id) async {
    setState(() => _domainFilter.contains(id) ? _domainFilter.remove(id) : _domainFilter.add(id));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kDomainKey, _domainFilter.toList());
  }

  Future<void> _setClient(String? id) async {
    setState(() => _clientFilter = id);
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_kClientKey);
    } else {
      await prefs.setString(_kClientKey, id);
    }
  }

  /// Domaine effectif d'un projet : le sien, sinon celui de sa racine.
  String? _domainOf(Project p) => p.domainId ?? rootProjectOf(p, _projects).domainId;

  bool _passes(Project p) =>
      (_domainFilter.isEmpty || _domainFilter.contains(_domainOf(p))) && inClient(_clientFilter, p, _projects) && _onSide(p);

  /// Le projet est-il du côté affiché ? Toujours vrai tant qu'il n'y a rien à séparer.
  bool _onSide(Project p) => !_split || _sideOf(p) == _side;

  /// Abonnement au stream projets AVEC réabonnement sur erreur : un stream
  /// Firestore tué (ex. bascule d'auth) figeait la liste.
  void _subscribeProjects() {
    _projectsSub?.cancel();
    _projectsSub = _sync.streamProjects().listen(
      (projects) {
        if (mounted) setState(() => _projects = projects);
      },
      onError: (_) {
        if (!mounted) return;
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) _subscribeProjects();
        });
      },
    );
  }

  @override
  void dispose() {
    _projectsSub?.cancel();
    _captureSub?.cancel();
    _scroll.dispose();
    super.dispose();
  }


  Future<void> _toggle(String key) async {
    setState(() => _folded.contains(key) ? _folded.remove(key) : _folded.add(key));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kFoldedKey, _folded.toList());
  }

  Future<void> _openFiche(Project p) async {
    await showProjectFiche(context,
        project: p,
        allProjects: _projects,
        domains: domains,
        activities: widget.activities,
        sessions: widget.sessions,
        sync: _sync,
        logic: widget.logic,
        onStartTimer: widget.onStartTimer);
    if (mounted) setState(() {});
  }

  void _openPlan(Project p, {String? taskId}) =>
      showProjectSheet(context,
          project: p,
          domains: domains,
          targetTaskId: taskId,
          activities: widget.activities,
          sessions: widget.sessions,
          logic: widget.logic,
          onStartTimer: widget.onStartTimer);


  void _newProject() => showNewProjectSheet(context, domains: domains, onCreated: () {}, sync: _sync, activities: widget.activities);

  /// « Ajouter » : une action ou un projet (la même feuille que dans Organisation).
  void _add() {
    final logic = widget.logic;
    if (logic == null) return _newProject();
    showCreateActionOrProjectSheet(context, logic: logic, sync: _sync, onCreated: () {
      if (mounted) setState(() {});
    });
  }

  /// Le mur de la semaine du côté affiché, filtres compris ; les actions sans projet restent côté Mes projets.
  List<WallDay> _weekWall(DateTime now) => weekWall(
        _projects.where(_passes),
        _clientFilter == null && (!_split || _side == ProjectSide.own)
            ? widget.activities.where((a) => _domainFilter.isEmpty || _domainFilter.contains(a.domainId))
            : const <Activity>[],
        now,
        dayStartMin: widget.logic?.dayStartMin ?? kDefaultDayStartMin,
      );

  // ── UI ──────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    _readSides();
    // Domaines qui portent au moins un projet (hors veille) et racines « Pour ».
    final usedDomainIds = {for (final p in _projects) if (p.status != 'archived') _domainOf(p)};
    final filterDomains = domains.where((d) => usedDomainIds.contains(d.id)).toList();
    final roots = clientRoots(_projects);
    if (_clientFilter != null && !roots.any((r) => r.id == _clientFilter)) _clientFilter = null;
    final hasFilters = filterDomains.length > 1 || roots.length > 1;
    final allRanked = rankProjectMoments(_projects, widget.sessions, now,
        priorityIds: AppLogic.modeNotifier.value == DayMode.high ? _coupProjectIds : const {});
    final ranked = allRanked.where((m) => _passes(m.project)).toList();
    final hidden = allRanked.length - ranked.length;
    final live = ranked.where((m) => !m.upcoming).toList();
    final upcoming = ranked.where((m) => m.upcoming).toList();
    final done = _projects.where((p) => p.status == 'done' && _passes(p)).toList()..sort((a, b) => a.title.compareTo(b.title));
    final archived = _projects.where((p) => p.status == 'archived' && _passes(p)).toList()..sort((a, b) => a.title.compareTo(b.title));
    final paused = _projects.where((p) => p.status == 'active' && p.paused && !isFolderProject(p, _projects) && _passes(p)).toList();
    final nothingAtAll = _projects.isEmpty;
    final split = _split;
    final work = split && _side == ProjectSide.work;
    final sessions = split ? workSessions(_projects, now, overrides: _sides) : const <WorkSession>[];
    final empty = ranked.isEmpty && done.isEmpty && archived.isEmpty && paused.isEmpty;
    final running = runningTargets(widget.sessions);
    _readPlaced();
    BrickRow rowOf(Project p) => projectBricks(p, now, runningTaskIds: running.taskIds, runningActionIds: running.actionIds);
    final liveRows = {for (final m in live) m.project.id: rowOf(m.project)};
    final wall = _weekWall(now);
    _doneWeek = doneByProject(wall);
    final own = splitOwn(allRanked, _focusPick, _sides, all: _projects, doneWeek: _doneWeek);
    _current = own.current;
    _waiting = {for (final m in own.waiting) m.project.id};
    final shownCurrent = work ? const <ProjectMoment>[] : own.current.where((m) => _passes(m.project)).toList();
    final currentIds = {for (final m in own.current) m.project.id};
    final waiting = work ? live : live.where((m) => !currentIds.contains(m.project.id)).toList();
    final later = upcoming.where((m) => work || !currentIds.contains(m.project.id)).toList();
    final main = shownCurrent.firstOrNull;
    final starters = main == null ? const <OpenAction>[] : starterActions(main.project, focusToday(now), running: running.actionIds, placed: _placed.keys.toSet());
    final starter = starters.isEmpty ? null : starters[(_turn[main!.project.id] ?? 0) % starters.length];
    final wallCard = WeekWallCard(
      key: ValueKey('wall-${_side.name}'),
      wall: wall,
      domains: domains,
      domainOf: _domainOf,
      spent: _spent(wall.first.day, now, work: work),
      onTap: () => showWeekDone(context, wall, domains, domainOf: _domainOf),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Projets'),
        centerTitle: false,
        actions: [
          Center(
            child: Text(
              '${live.length} actif${live.length > 1 ? 's' : ''}${upcoming.isNotEmpty ? ' · ${upcoming.length} à venir' : ''}'
              '${hidden > 0 ? ' · $hidden masqué${hidden > 1 ? 's' : ''}' : ''}',
              style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .55)),
            ),
          ),
          if (hasFilters) _filterButton(cs, filterDomains, roots),
          IconButton(
            key: const ValueKey('projects-add'),
            tooltip: 'Ajouter une action ou un projet',
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: nothingAtAll && looseActions(widget.activities).isEmpty
          ? _emptyState(cs)
          : ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              children: [
                if (widget.header != null) widget.header!,
                if (split)
                  ProjectSideSwitch(
                    side: _side,
                    ownCount: _projects.where((p) => p.status == 'active' && !p.paused && !isFolderProject(p, _projects) && _sideOf(p) == ProjectSide.own).length,
                    sessionCount: sessions.length,
                    onChanged: _setSide,
                  ),
                if (work) wallCard else ..._resumeBanner(now),
                ..._captures(),
                if (main != null) ..._currentTop(cs, main, shownCurrent.skip(1).toList(), starters, starter, rowOf(main.project), now, running.actionIds),
                ..._actionsTop(cs, now, running.actionIds, lead: work ? sessions.isEmpty : main == null, hide: starter?.action.id, main: main?.project.id),
                if (work) ..._workTop(cs, now, sessions),
                if (empty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Text('Aucun projet ne passe les filtres.',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .5))),
                  ),
                if (work && live.isNotEmpty) ...[
                  _deepHeader('PROJETS DU TRAVAIL · ${live.length}', 'Du plus pressant', kPressingFront, 'projects-deep-pressing'),
                  for (final m in live) _item(m, liveRows[m.project.id]!, now, defaultId: null, moment: m == live.first),
                ],
                if (!work && waiting.isNotEmpty) ...[
                  ListSectionTitle('PROCHAINS PROJETS · ${waiting.length}'),
                  if (own.current.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Text('Lequel démarres-tu ?', style: TextStyle(fontSize: 13.5, color: cs.onSurface.withValues(alpha: .7))),
                    ),
                  for (final m in waiting) _waitingRow(m),
                ],
                if (!work) ...[const ListSectionTitle('CETTE SEMAINE'), wallCard],
                if (later.isNotEmpty) ..._section('upcoming', 'À VENIR · ${later.length}', [
                  for (final m in later) _item(m, rowOf(m.project), now, defaultId: null),
                ]),
                if (paused.isNotEmpty) ..._section('paused', 'EN PAUSE · ${paused.length}', [
                  for (final p in paused) _plainRow(p, 'en pause'),
                ]),
                if (done.isNotEmpty) ..._section('done', 'TERMINÉS · ${done.length}', [
                  for (final p in done) _plainRow(p, 'terminé', muted: true),
                ]),
                if (archived.isNotEmpty) ..._section('archived', 'EN VEILLE · ${archived.length}', [
                  for (final p in archived) _plainRow(p, 'en veille'),
                ]),
                if (!work) ..._looseSection(cs, now),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: _openAllActions,
                    icon: const Icon(Icons.checklist_rtl_rounded, size: 18),
                    label: const Text('Toutes les actions ›'),
                  ),
                ),
              ],
            ),
    );
  }

  /// Bouton « Filtrer » de la barre (retour user 2026-10-30 : pas de filtres
  /// dans la page) : pastille du nombre de filtres actifs, tap = feuille.
  Widget _filterButton(ColorScheme cs, List<Domain> filterDomains, List<Project> roots) {
    final n = _domainFilter.length + (_clientFilter == null ? 0 : 1);
    return IconButton(
      tooltip: 'Filtrer',
      onPressed: () => _openFilters(filterDomains, roots),
      icon: Badge(
        isLabelVisible: n > 0,
        label: Text('$n'),
        backgroundColor: cs.primary,
        textColor: cs.onPrimary,
        child: Icon(Icons.tune_rounded, color: n > 0 ? cs.primary : null),
      ),
    );
  }

  Future<void> _openFilters(List<Domain> filterDomains, List<Project> roots) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final cs = Theme.of(ctx).colorScheme;
        final n = _domainFilter.length + (_clientFilter == null ? 0 : 1);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('Filtrer les projets', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                if (n > 0)
                  TextButton(
                    onPressed: () async {
                      for (final id in _domainFilter.toList()) {
                        await _toggleDomain(id);
                      }
                      await _setClient(null);
                      setLocal(() {});
                    },
                    child: const Text('Tout effacer'),
                  ),
              ]),
              const SizedBox(height: 10),
              _filtersBar(cs, filterDomains, roots, onChanged: () => setLocal(() {})),
            ]),
          ),
        );
      }),
    );
  }

  Widget _filtersBar(ColorScheme cs, List<Domain> filterDomains, List<Project> roots, {VoidCallback? onChanged}) {
    Widget chip(String label, bool on, VoidCallback onTap, {Color? color}) => ChoiceChip(
          selected: on,
          onSelected: (_) => onTap(),
          showCheckmark: false,
          label: Text(label),
          labelStyle: TextStyle(
            fontSize: 12.5,
            fontWeight: on ? FontWeight.w600 : FontWeight.w500,
            color: on ? (color ?? cs.primary) : cs.onSurface.withValues(alpha: .65),
          ),
          selectedColor: (color ?? cs.primary).withValues(alpha: .14),
          backgroundColor: cs.surfaceContainerHighest.withValues(alpha: .35),
          side: BorderSide(color: on ? (color ?? cs.primary).withValues(alpha: .5) : Colors.transparent),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        );
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Text(t,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: cs.onSurface.withValues(alpha: .45))),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (filterDomains.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            label('DOMAINE'),
            for (final d in filterDomains) ...[
              chip(d.name, _domainFilter.contains(d.id), () async {
                await _toggleDomain(d.id);
                onChanged?.call();
              }, color: domainColor(d.id, domains)),
              const SizedBox(width: 6),
            ],
          ]),
        ),
      if (roots.length > 1) ...[
        if (filterDomains.length > 1) const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            label('POUR'),
            for (final r in roots) ...[
              chip(r.title, _clientFilter == r.id, () async {
                await _setClient(_clientFilter == r.id ? null : r.id);
                onChanged?.call();
              }, color: domainColor(r.domainId, domains)),
              const SizedBox(width: 6),
            ],
          ]),
        ),
      ],
      const SizedBox(height: 4),
    ]);
  }

  List<Widget> _section(String key, String title, List<Widget> rows) {
    final open = !_folded.contains(key);
    return [
      ListSectionTitle(title, onAction: () => _toggle(key), expanded: open),
      if (open) ...rows,
    ];
  }


  /// Ligne du mur : nom · k / n · état, la rangée de briques, puis la prochaine action.
  /// Un projet = un item à deux états : la ligne du mur (repliée) ou la carte
  /// du moment (ouverte), à sa place dans la liste.
  Widget _item(ProjectMoment m, BrickRow row, DateTime now, {required String? defaultId, bool moment = false}) {
    final id = m.project.id;
    // Tap = le projet déplié (retour user 2026-10-30) ; appui long = la fiche
    // du projet (prochaine action en page focus, décisions, actions).
    return MomentItem(
      key: _open.keyFor(id),
      open: false,
      collapsed: _wallRow(m, row, now),
      expanded: const SizedBox.shrink(),
      onToggle: () => _openPlan(m.project),
      onLongPress: () => _openFiche(m.project),
    );
  }

  Widget _wallRow(ProjectMoment m, BrickRow row, DateTime now) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final p = m.project;
    final s = m.session;
    final st = palierColor(m.pctInt);
    final text3 = cs.onSurface.withValues(alpha: .55);
    final String foot;
    final IconData? footIcon;
    if (row.hasRunning) {
      foot = m.next == null ? 'chrono en cours' : '${m.next!.action.title} · chrono en cours';
      footIcon = Icons.timer_outlined;
    } else if (m.upcoming) {
      foot = 'démarre le ${_date(_firstStart(p))}';
      footIcon = Icons.schedule_rounded;
    } else if (m.next != null) {
      final n = m.next!;
      final steps = n.action.checklist.isEmpty ? '' : ' · ${n.action.checklist.where((c) => c.done).length} / ${n.action.checklist.length} étapes';
      foot = '${n.action.title}$steps';
      footIcon = Icons.play_arrow_rounded;
    } else {
      foot = '';
      footIcon = null;
    }
    final allDone = !m.upcoming && row.total > 0 && row.done == row.total && m.next == null;
    final state = projectStateChip(doneThisWeek: _doneWeek[p.id] ?? 0, planDelta: m.plan.delta);
    final ticked = m.upcoming ? const <ProjectTask>[] : fullyTickedTasks(p);
    return Material(
        color: dark ? kBSurface : cs.surface,
        borderRadius: BorderRadius.circular(14),
        child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: dark ? kBLine : cs.outlineVariant.withValues(alpha: .4)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Projet dans un dossier (retour user 2026-10-30) : « Chérubins › »
              // en petit sur la ligne du compteur, le nom du projet seul dessous,
              // sur toute la largeur.
              Row(crossAxisAlignment: m.rootTitle == null ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
                Expanded(
                  child: m.rootTitle == null
                      ? Text(p.title,
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: cs.onSurface))
                      : Row(children: [
                          Icon(Icons.folder_outlined, size: 13, color: text3),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text('${m.rootTitle} ›',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: text3)),
                          ),
                        ]),
                ),
                const SizedBox(width: 8),
                Text('${row.done} / ${row.total}',
                    style: TextStyle(fontSize: 12, color: text3, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 8),
                StateChip(m.upcoming ? 'à venir' : state.label, color: m.upcoming ? kPalierMuted : (state.late ? st : kPalierGreen)),
              ]),
              if (m.rootTitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(p.title,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: cs.onSurface)),
                ),
              const SizedBox(height: 2),
              // Retour user 2026-10 : la ligne entière ouvre le bloc, les briques ne
              // sont plus un geste à part (elles le restent dans le bloc ouvert).
              const SizedBox(height: 6),
              LiveBricks(row: row),
              const SizedBox(height: 6),
              // Des tâches entièrement cochées restent ouvertes : un geste les passe en faites.
              if (ticked.isNotEmpty)
                _rowButton(Icons.done_all_rounded, ticked.length == 1 ? 'Clôturer « ${shortTaskTitle(ticked.first)} »' : 'Clôturer ${ticked.length} tâches toutes cochées',
                    () => _closeTicked(p, ticked)),
              if (m.next != null && !m.upcoming && !row.hasRunning && widget.logic != null && !_inToday.contains(m.next!.action.id))
                _nextActionRow(cs, m)
              else if (allDone)
                _rowButton(Icons.check_rounded, 'Terminer le projet', () => _finishProject(p), filled: true)
              else if (m.next == null && !m.upcoming && !row.hasRunning && ticked.isEmpty)
                _rowButton(Icons.add_rounded, 'Définir la prochaine action', () => _defineNext(p))
              else
              Row(children: [
                Icon(footIcon, size: 14, color: s != null && m.sessionSoon ? cs.primary : text3),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    s != null ? '$foot · ${sessionLabel(s, now)}' : foot,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: text3, fontWeight: m.next != null ? FontWeight.w600 : null),
                  ),
                ),
              ]),
            ]),
        ),
    );
  }


  // ── Les actions dans Projets (3 onglets, 2026-11-01) ──────────────────────

  Set<String> _inToday = const {};

  Activity? _activityById(String? id) => id == null ? null : widget.activities.where((a) => a.id == id && !a.deleted).firstOrNull;

  Future<void> _done(TaskAction a, {Project? project, Activity? owner, bool confirm = true}) async {
    if (confirm && !await confirmDone(context, title: a.title)) return;
    if (!confirm) UiSounds.play(UiSound.check);
    setActionDone(a, true);
    final task = project == null ? null : taskOfAction(project, a);
    // Dernière action cochée = la tâche est finie (2027-01) ; « Annuler » rend les deux.
    final before = task?.status;
    final finished = task != null && isFullyTicked(task);
    if (finished) task.status = 'done';
    Future<void> save() async {
      if (project != null) {
        await _sync.patchActionOf(project, a);
        if (finished) await _sync.patchTaskFields(project.id, task, const ['status']);
      } else if (owner != null) {
        await _sync.updateOwnActions(owner.id, owner.ownActions);
      }
    }

    unawaited(save());
    widget.logic?.onChange();
    if (!mounted) return;
    setState(() {});
    _say(advanceLine(a, project: project, task: task, finished: finished), () {
      setActionDone(a, false);
      if (finished) task.status = before!;
      unawaited(save());
      widget.logic?.onChange();
    });
  }

  void _say(String text, VoidCallback undo) => ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
        content: Text(text),
        action: SnackBarAction(
          label: 'Annuler',
          onPressed: () {
            undo();
            if (mounted) setState(() {});
          },
        ),
      ));

  /// Un geste direct au pied d'un projet, à la place d'une phrase qui n'en était pas un.
  Widget _rowButton(IconData icon, String label, VoidCallback onTap, {bool filled = false}) {
    final child = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final style = ButtonStyle(
      visualDensity: VisualDensity.compact,
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(38)),
      textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: kAppFont, fontSize: 13, fontWeight: FontWeight.w700)),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 2),
      child: filled
          ? FilledButton.icon(onPressed: onTap, style: style, icon: Icon(icon, size: 18), label: child)
          : OutlinedButton.icon(onPressed: onTap, style: style, icon: Icon(icon, size: 18), label: child),
    );
  }

  Future<void> _closeTicked(Project p, List<ProjectTask> tasks) async {
    final before = {for (final t in tasks) t.id: t.status};
    Future<void> save() async {
      for (final t in tasks) {
        await _sync.patchTaskFields(p.id, t, const ['status']);
      }
    }

    UiSounds.play(UiSound.check);
    setState(() {
      for (final t in tasks) {
        t.status = 'done';
      }
    });
    unawaited(save());
    _say(tasks.length == 1 ? 'Tâche finie : ${shortTaskTitle(tasks.first)}' : '${tasks.length} tâches finies', () {
      for (final t in tasks) {
        t.status = before[t.id]!;
      }
      unawaited(save());
    });
  }

  Future<void> _finishProject(Project p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terminer le projet ?'),
        content: Text('« ${p.title} » : tout est fait. Il passe dans Terminés.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Terminer')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    UiSounds.play(UiSound.check);
    setState(() => p.status = 'done');
    unawaited(_sync.saveProject(p));
    _say('« ${p.title} » terminé', () {
      p.status = 'active';
      unawaited(_sync.saveProject(p));
    });
  }

  /// La prochaine action en une ligne, posée dans la première tâche ouverte du plan (sinon « Au fil de l'eau »).
  Future<void> _defineNext(Project p) async {
    final task = ganttOrder(p).where((t) => t.id != kFlowTaskId && t.status != 'done' && t.status != 'skipped').firstOrNull;
    final title = await showDialog<String>(context: context, builder: (_) => _NextActionDialog(taskTitle: task == null ? null : shortTaskTitle(task)));
    if (title == null || title.trim().isEmpty || !mounted) return;
    final a = TaskAction(title: title.trim(), estimatedMin: defaultEstimateFor(title.trim()));
    final target = task ?? flowTaskOf(p);
    setState(() => target.actions.add(a));
    unawaited(_sync.saveProjectTasks(p.id, p.tasks));
    _say('Prochaine action posée', () {
      target.actions.removeWhere((x) => x.id == a.id);
      unawaited(_sync.saveProjectTasks(p.id, p.tasks));
    });
  }

  Future<void> _aimTomorrow(TaskAction a, {Project? project, Activity? owner}) async {
    final prev = a.focusDate;
    a.focusDate = focusToday().add(const Duration(days: 1));
    Future<void> save() async {
      if (project != null) {
        await _sync.patchActionOf(project, a);
      } else if (owner != null) {
        await _sync.updateOwnActions(owner.id, owner.ownActions);
      }
    }

    unawaited(save());
    widget.logic?.onChange();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
      content: Text('« ${a.title} » visée demain'),
      action: SnackBarAction(
        label: 'Annuler',
        onPressed: () {
          a.focusDate = prev;
          unawaited(save());
          widget.logic?.onChange();
          if (mounted) setState(() {});
        },
      ),
    ));
  }

  Future<void> _focus(TaskAction a, {Project? project, ProjectTask? task, Activity? owner}) async {
    final logic = widget.logic;
    if (logic == null) return;
    final chrono = _activityById(a.linkedActivityId) ?? _activityById(project?.linkedActivityId) ?? owner;
    await showActionFocusScreen(context, logic: logic, action: a, project: project, task: task, ownerActivity: owner, chronoActivity: chrono, sync: _sync);
    if (!mounted) return;
    setState(() {});
    if (project != null && task != null && isFullyTicked(task)) await _closeTicked(project, [task]);
  }

  void _openAllActions() {
    final logic = widget.logic;
    if (logic == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(appBar: AppBar(title: const Text('Toutes les actions')), body: ActionsView(logic: logic)),
    ));
  }

  String _reasonLabel(TodayReason r) => switch (r) {
        TodayReason.parole => 'parole',
        TodayReason.program => 'au programme',
        TodayReason.focus => '☀ visée',
        TodayReason.late => 'en retard',
      };

  Color _reasonColor(TodayReason r) => switch (r) {
        TodayReason.parole => const Color(0xFFC5A8FF),
        TodayReason.program => const Color(0xFF6FC3FF),
        TodayReason.focus => const Color(0xFFF2C14E),
        TodayReason.late => const Color(0xFFE5675B),
      };

  /// Une ligne d'action : rond = fait (confirmation), tap = page focus,
  /// glisser à droite = fait (annulable), à gauche = viser demain.
  Widget _actionLine(ColorScheme cs, TaskAction a, String sub, {Project? project, ProjectTask? task, Activity? owner, String? chip, Color? chipColor, bool lead = false, bool running = false}) {
    final dark = cs.brightness == Brightness.dark;
    final text3 = cs.onSurface.withValues(alpha: .55);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Dismissible(
        key: ValueKey('act-${a.id}'),
        confirmDismiss: (dir) async {
          if (dir == DismissDirection.startToEnd) {
            await _done(a, project: project, owner: owner, confirm: false);
          } else {
            await _aimTomorrow(a, project: project, owner: owner);
          }
          return false;
        },
        background: Container(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.only(left: 16),
          decoration: BoxDecoration(color: const Color(0xFF16281F), borderRadius: BorderRadius.circular(12)),
          child: const Text('✓ Fait', style: TextStyle(color: Color(0xFF4CBF75), fontWeight: FontWeight.w800)),
        ),
        secondaryBackground: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 16),
          decoration: BoxDecoration(color: const Color(0xFF3A321B), borderRadius: BorderRadius.circular(12)),
          child: const Text('☀ Viser demain', style: TextStyle(color: Color(0xFFF2C14E), fontWeight: FontWeight.w800)),
        ),
        child: lead
            ? LeadActionCard(
                title: a.title,
                sub: sub,
                chip: chip,
                chipColor: chipColor,
                running: running,
                onStart: () => _focus(a, project: project, task: task, owner: owner),
                onDone: () => _done(a, project: project, owner: owner),
              )
            : Material(
          color: dark ? kBSurface : cs.surface,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _focus(a, project: project, task: task, owner: owner),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
              child: Row(children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Fait',
                  icon: Icon(Icons.radio_button_unchecked, color: text3),
                  onPressed: () => _done(a, project: project, owner: owner),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: sub),
                        if (chip != null) TextSpan(text: '  $chip', style: TextStyle(color: chipColor, fontWeight: FontWeight.w700)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: text3),
                    ),
                  ]),
                ),
                Icon(Icons.play_arrow_rounded, color: cs.primary, size: 22),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// Projets décide, le Deep work exécute (maquette validée 2026-11-22) : un titre de section avec, à droite,
  /// le Deep work qui enchaîne exactement cette liste.
  Widget _deepHeader(String title, String label, String front, String key, {String? projectId}) {
    final logic = widget.logic;
    if (logic == null || !logic.moduleOn(AppModule.modes)) return ListSectionTitle(title);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: ListSectionTitle(title)),
      Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: TextButton.icon(
          key: ValueKey(key),
          onPressed: () => _deepWork(front, projectId: projectId),
          icon: const ModeGlyph(kind: kOffensiveKind, size: 16, color: kOffensiveAccent),
          label: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kOffensiveAccent)),
        ),
      ),
    ]);
  }

  /// Lance le Deep work sur une liste de Projets, sans écran de réglage ; une offensive en route reprend.
  Future<void> _deepWork(String front, {String? projectId}) async {
    final logic = widget.logic;
    if (logic == null) return;
    final p = RunSessionStore.current;
    final pending = p != null && p.kind == kOffensiveKind && p.isLive(DateTime.now(), logic.livedTodayYmd) ? p : null;
    if (pending != null) {
      await showOffensiveScreen(context, logic, resume: pending);
    } else {
      await showOffensiveScreen(context, logic,
          front: projectId == null ? front : null,
          projectId: projectId,
          deepWork: true,
          autoStart: true,
          onlyProjectIds: _split ? {for (final p in _projects) if (_sideOf(p) == _side) p.id} : null,
          withLoose: !_split || _side == ProjectSide.own);
    }
    if (mounted) setState(() {});
  }

  /// Bandeau des captures à trier.
  List<Widget> _captures() {
    final logic = widget.logic;
    if (logic == null) return const [];
    final n = _pendingCaptures.length;
    return [
      if (n > 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Material(
            color: const Color(0xFF1D2742),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showCaptureTriageSheet(context, logic: logic, sync: _sync, items: _pendingCaptures, onChanged: () {
                if (mounted) setState(() {});
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  const Icon(Icons.inbox_outlined, size: 17, color: Color(0xFFBCD0FF)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('$n capture${n > 1 ? 's' : ''} à trier en action${n > 1 ? 's' : ''}', style: const TextStyle(fontSize: 13, color: Color(0xFFBCD0FF), fontWeight: FontWeight.w600))),
                  const Icon(Icons.chevron_right_rounded, color: Color(0xFFBCD0FF)),
                ]),
              ),
            ),
          ),
        ),
    ];
  }

  /// POUR AUJOURD'HUI (5 au plus), sans l'action déjà en grand ([hide]), ni celles du projet [main] déjà écrites sur sa
  /// carte avec leur heure, ni celles placées un autre jour.
  List<Widget> _actionsTop(ColorScheme cs, DateTime now, Set<String> runningActions, {required bool lead, String? hide, String? main}) {
    final logic = widget.logic;
    if (logic == null) return const [];
    final today = focusToday(now);
    final parole = logic.paroles[logic.livedTodayYmd]?.ids.toSet() ?? const <String>{};
    final program = {for (final b in logic.todayBlocks) if (b.status == 'pending') ...b.targetActionIds};
    final all = todayActions(projects: _projects, activities: widget.activities, today: today, paroleIds: parole, programActionIds: program, noLateFrom: _waiting);
    // Les actions sans projet restent du côté de « Mes projets ».
    bool elsewhere(TodayAction x) {
      final at = _placed[x.action.id];
      return at != null && ((main != null && x.project?.id == main) || (at.at.day.isAfter(today) && x.reason != TodayReason.parole));
    }

    final list = [
      for (final x in all)
        if (x.action.id != hide && !elsewhere(x) && (!_split || (x.project == null ? _side == ProjectSide.own : _sideOf(x.project!) == _side))) x,
    ];
    _inToday = {for (final x in list) x.action.id, if (hide != null) hide};
    final shown = _todayAll ? list : list.take(_kTodayMax).toList();
    return [
      if (list.isNotEmpty) ...[
        _deepHeader('POUR AUJOURD\'HUI · ${list.length}', 'Deep work', kTodayFront, 'projects-deep-today'),
        for (final x in shown)
          _actionLine(
            cs,
            x.action,
            x.project != null ? '${x.project!.title}${x.task != null && x.task!.id != kFlowTaskId ? ' › ${x.task!.title}' : ''}' : (x.owner?.name ?? ''),
            project: x.project,
            task: x.task,
            owner: x.owner,
            chip: _reasonLabel(x.reason),
            chipColor: _reasonColor(x.reason),
            lead: lead && x == shown.first,
            running: runningActions.contains(x.action.id),
          ),
        if (list.length > _kTodayMax)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _todayAll = !_todayAll),
              child: Text(_todayAll ? 'Réduire' : '+ ${list.length - _kTodayMax} autre${list.length - _kTodayMax > 1 ? 's' : ''}'),
            ),
          ),
      ],
    ];
  }

  /// « Mon travail » : les séances à venir par client avec l'état de leur préparation (`WorkSessionsSection`),
  /// puis le travail au fil de l'eau.
  List<Widget> _workTop(ColorScheme cs, DateTime now, List<WorkSession> sessions) {
    final flow = flowWork(_projects, now, overrides: _sides).where((x) => !_inToday.contains(x.action.id)).toList();
    _inToday = {..._inToday, for (final x in flow) x.action.id};
    return [
      WorkSessionsSection(
        sessions: sessions,
        past: pastWorkSessions(_projects, now, overrides: _sides),
        until: workWindow(now).to,
        onClose: () => _resume(const [], sessionsToClose(_workProjects, now)),
        onOpen: (s) => _openPlan(s.project, taskId: s.taskToOpen.id),
      ),
      if (flow.isNotEmpty) ...[
        ListSectionTitle('AU FIL DE L\'EAU · ${flow.length}'),
        for (final x in flow) _actionLine(cs, x.action, '${x.project.title} › ${x.task.title}', project: x.project, task: x.task),
      ],
    ];
  }

  /// La prochaine action d'un projet, cochable et lançable sur sa ligne.
  Widget _nextActionRow(ColorScheme cs, ProjectMoment m) {
    final n = m.next!;
    final text3 = cs.onSurface.withValues(alpha: .55);
    return Container(
      padding: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.onSurface.withValues(alpha: .07)))),
      child: Row(children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          tooltip: 'Fait',
          icon: Icon(Icons.radio_button_unchecked, size: 20, color: text3),
          onPressed: () => _done(n.action, project: m.project),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: InkWell(
            onTap: () => _focus(n.action, project: m.project, task: n.task),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('PROCHAINE ACTION', style: TextStyle(fontSize: 10, letterSpacing: .5, fontWeight: FontWeight.w800, color: text3)),
              Text(n.action.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Page focus',
          icon: Icon(Icons.play_arrow_rounded, color: cs.primary),
          onPressed: () => _focus(n.action, project: m.project, task: n.task),
        ),
      ]),
    );
  }

  // ── Un projet en cours à la fois (2027-01-01) ─────────────────────────────

  ProjectFocus get _focusPick => widget.logic?.projectFocus ?? const ProjectFocus();
  List<ProjectMoment> _current = const [];
  Set<String> _waiting = const {};
  /// « Une autre » : la petite action affichée, par projet.
  final Map<String, int> _turn = {};

  List<String> get _currentIds => [for (final m in _current) m.project.id];
  Iterable<Project> get _workProjects => _projects.where((p) => _sideOf(p) == ProjectSide.work);

  void _setFocus(ProjectFocus f) => unawaited(widget.logic?.setProjectFocus(f) ?? Future<void>.value());

  /// « 9 h 30 de Rénovation » : le chrono de la semaine, du côté affiché.
  String? _spent(DateTime firstDay, DateTime now, {required bool work}) {
    final ids = {
      for (final p in _workProjects) ...[
        p.linkedActivityId,
        for (final t in p.tasks) for (final a in t.actions) a.linkedActivityId,
      ],
    };
    final from = DateTime(firstDay.year, firstDay.month, firstDay.day, 0, widget.logic?.dayStartMin ?? kDefaultDayStartMin);
    final list = projectTime([
      for (final a in widget.activities)
        if ((!_split || ids.contains(a.id) == work) && (_domainFilter.isEmpty || _domainFilter.contains(a.domainId))) a,
    ], widget.sessions, from, now);
    if (list.isEmpty || _clientFilter != null) return null;
    final total = list.fold(0, (s, x) => s + x.min);
    final top = list.first;
    return list.length == 1 ? '${spanExact(total)} de ${top.activity.name}' : '${spanExact(total)} au chrono, dont ${spanExact(top.min)} de ${top.activity.name}';
  }

  List<Widget> _currentTop(ColorScheme cs, ProjectMoment m, List<ProjectMoment> also, List<OpenAction> starters, OpenAction? starter, BrickRow row,
      DateTime now, Set<String> running) {
    final p = m.project;
    final next = starters.where((x) => x.action.id != starter?.action.id).firstOrNull;
    final end = p.endDate;
    final ticked = fullyTickedTasks(p);
    final week = _doneWeek[p.id] ?? 0;
    final modes = widget.logic?.moduleOn(AppModule.modes) ?? false;
    final placedHere = _placed.values.any((x) => x.project?.id == p.id);
    return [
      if (modes && starter != null) _deepHeader('EN COURS', 'Deep work', kPressingFront, 'projects-deep-current', projectId: p.id) else const ListSectionTitle('EN COURS'),
      CurrentProjectCard(
        title: p.title,
        sub: [
          if (end != null && !end.isBefore(DateTime(now.year, now.month, now.day))) 'Objectif : le ${dayMonth(end)}',
          '${row.done} / ${row.total} tâche${row.total > 1 ? 's' : ''}',
          if (week > 0) '+$week en 7 jours',
        ].join(' · '),
        bricks: LiveBricks(row: row),
        starter: starter?.action.title,
        minutes: starter == null ? 0 : actionMinutes(starter.action),
        running: starter != null && running.contains(starter.action.id),
        next: next == null ? (starter == null && placedHere ? 'Toutes ses actions ont leur place.' : null) : 'Ensuite : ${next.action.title} · ${spanExact(actionMinutes(next.action))}',
        onStart: starter == null ? null : () => _focus(starter.action, project: p, task: starter.task),
        onDone: starter == null ? null : () => _done(starter.action, project: p),
        onOther: starters.length < 2 ? null : () => setState(() => _turn[p.id] = (_turn[p.id] ?? 0) + 1),
        onOpen: () => _openPlan(p),
        onLongPress: () => _openFiche(p),
        onLater: () => _later(p),
        placing: _placingLines(p, starter),
        footer: ticked.isNotEmpty
            ? _rowButton(Icons.done_all_rounded, ticked.length == 1 ? 'Clôturer « ${shortTaskTitle(ticked.first)} »' : 'Clôturer ${ticked.length} tâches toutes cochées',
                () => _closeTicked(p, ticked))
            : starter != null
                ? null
                : row.total > 0 && row.done == row.total
                    ? _rowButton(Icons.check_rounded, 'Terminer le projet', () => _finishProject(p), filled: true)
                    : _rowButton(Icons.add_rounded, placedHere ? 'Ajouter une action' : 'Définir la prochaine action', () => _defineNext(p), filled: !placedHere),
      ),
      if (also.isNotEmpty) ...[
        const ListSectionTitle('AUSSI EN COURS · 3 AU PLUS'),
        for (final x in also) _alsoRow(x, now),
      ],
    ];
  }

  // ── Placer le projet en cours dans une journée (2027-01-02) ─────────────────
  late final PlacingIo? _placing = widget.placingIo ?? (widget.preview == null ? PlacingIo.of(_sync) : null);
  DateTime get _livedToday => widget.logic?.livedToday ?? DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

  /// Les actions déjà au programme, par id : elles quittent la grande carte tant qu'elles y sont.
  Map<String, PlacedAction> _placed = const {};

  void _readPlaced() {
    final logic = widget.logic;
    _placed = logic == null
        ? const {}
        : {for (final x in placedActions(_projects, widget.activities, placedDays(logic), _livedToday, logic.livedNowMinNow)) x.action.id: x};
  }

  /// Les jours à venir, relus à chaque retour sur l'onglet ; aujourd'hui vient du programme en direct.
  Future<void> _loadPlaced() async {
    final io = _placing, logic = widget.logic;
    if (io == null || logic == null) return;
    await loadAhead(logic, io);
    if (mounted) setState(() {});
  }

  /// Quand faire l'action affichée, puis ce qui est déjà placé (3 au plus).
  Widget? _placingLines(Project p, OpenAction? starter) {
    final logic = widget.logic;
    if (_placing == null || logic == null) return null;
    final today = _livedToday, nowMin = logic.livedNowMinNow;
    final days = placedDays(logic);
    final blocks = placedFor(p.id, days, today, nowMin);
    final lines = [
      if (starter != null && !_placed.containsKey(starter.action.id))
        PlacingLine(text: 'Pas encore placée', action: 'Placer', onTap: () => _place(p, null, target: starter))
      else if (starter == null && blocks.isEmpty)
        PlacingLine(text: doneOn(p.id, days[today] ?? const []) ? 'Déjà fait aujourd\'hui' : 'Pas encore placé', action: 'Placer', onTap: () => _place(p, null)),
      for (final at in blocks.take(3)) _placedLine(p, at, today, nowMin),
    ];
    if (lines.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, x) in lines.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 8), child: x),
      if (blocks.length > 3)
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 4),
          child: Text('+ ${blocks.length - 3} au programme', style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .62))),
        ),
    ]);
  }

  Widget _placedLine(Project p, PlacedBlock at, DateTime today, int nowMin) {
    final mine = [for (final x in _placed.values) if (x.at.block.id == at.block.id && x.project?.id == p.id) x];
    final now = isRunningNow(at, today, nowMin) ? mine.firstOrNull : null;
    final free = canReplace(at, p, today, nowMin);
    return PlacingLine(
      text: placedLabel(at, today, nowMin),
      sub: mine.isEmpty ? null : mine.map((x) => x.action.title).join(' · '),
      placed: true,
      action: now != null ? 'Commencer' : (free ? 'Changer' : null),
      onTap: now != null ? () => _focus(now.action, project: p, task: now.task) : (free ? () => _place(p, at) : null),
    );
  }

  /// Montre le changement tout de suite, l'écriture suit (elle attend le réseau toute seule).
  void _showBlocks(DateTime day, List<ScheduleBlock> Function(List<ScheduleBlock>) change) {
    final logic = widget.logic!;
    final blocks = change([...?placedDays(logic)[day]]);
    logic.aheadBlocks = {...logic.aheadBlocks, day: blocks};
    if (day == _livedToday) logic.todayBlocks = blocks;
  }

  void _write(Future<void> Function() f) => unawaited(f().catchError((Object e) {
        debugPrint('bloc du projet non enregistré : $e');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showClosingSnackBar(const SnackBar(content: Text('Le programme n\'a pas été enregistré. Réessaie.')));
        _loadPlaced();
      }));

  Future<void> _place(Project p, PlacedBlock? from, {OpenAction? target}) async {
    final io = _placing!, logic = widget.logic!;
    final pick = await showPlacingSheet(context, title: target?.action.title ?? from?.block.title ?? p.title, today: _livedToday, nowMin: logic.livedNowMinNow, io: io,
        current: from, dur: target == null ? 45 : placingDuration(actionMinutes(target.action)),
        colorOf: (b) => blockDomainColor(b, activities: widget.activities, projects: _projects, domains: domains));
    if (pick == null || !mounted) return;
    if (pick.removed) return _unplace(from!);
    final to = ymdDashOf(pick.day), old = from?.block;
    final start = clockOf(pick.start);
    void retime(ScheduleBlock b, String s, int d) {
      _showBlocks(pick.day, (l) => [for (final x in l) x.id == b.id ? (ScheduleBlock.from({...x.toJson(), 'startTime': s, 'durationMin': d})) : x]);
      _write(() => io.retime(to, b.id, s, d));
    }

    VoidCallback undo;
    if (old != null && pick.day == from!.day) {
      final s = old.startTime, d = old.durationMin;
      if (s == start && d == pick.dur) return;
      retime(old, start, pick.dur);
      undo = () => retime(old, s, d);
    } else {
      final b = old == null ? projectBlock(p, pick.start, pick.dur, widget.activities, target: target) : movedCopy(old, pick.start, pick.dur);
      _showBlocks(pick.day, (l) => [...l, b]);
      if (old != null) _showBlocks(from!.day, (l) => [for (final x in l) if (x.id != old.id) x]);
      _write(() async {
        await io.add(to, b);
        if (old != null) await io.status(ymdDashOf(from!.day), old.id, 'skipped', moved: true);
      });
      undo = () {
        _showBlocks(pick.day, (l) => [for (final x in l) if (x.id != b.id) x]);
        if (old != null) _showBlocks(from!.day, (l) => [...l, old]);
        _write(() async {
          await io.status(to, b.id, 'deleted');
          if (old != null) await io.status(ymdDashOf(from!.day), old.id, 'pending');
        });
      };
    }
    // « Une autre » repart du début : l'action placée n'est plus dans la liste.
    setState(() => _turn.remove(p.id));
    final word = dayWord(pick.day, _livedToday);
    _say('${target == null ? 'Placé' : 'Placée'} $word à $start', undo);
  }

  /// Retire le bloc : ses actions reviennent sur la carte. Un bloc d'aujourd'hui demande pourquoi, comme au programme.
  Future<void> _unplace(PlacedBlock at) async {
    final io = _placing!, b = at.block, ymd = ymdDashOf(at.day);
    var why = RemoveBlockChoice.mistake;
    if (at.day == _livedToday) {
      final c = await showRemoveBlockSheet(context, b);
      if (c == null || !mounted) return;
      if (c == RemoveBlockChoice.move) {
        final p = _projects.where((p) => p.id == b.projectId).firstOrNull;
        if (p != null) await _place(p, at);
        return;
      }
      why = c;
    }
    _showBlocks(at.day, (l) => [for (final x in l) if (x.id != b.id) x]);
    _write(() => io.drop(ymd, b.id, why, true));
    setState(() {});
    _say('Retiré du programme', () {
      _showBlocks(at.day, (l) => [...l, b]);
      _write(() => io.drop(ymd, b.id, why, false));
    });
  }

  Widget _alsoRow(ProjectMoment m, DateTime now) {
    final p = m.project;
    final s = starterActions(p, focusToday(now), running: runningTargets(widget.sessions).actionIds, placed: _placed.keys.toSet()).firstOrNull;
    return ProjectLineCard(
      key: ValueKey('also-${p.id}'),
      title: p.title,
      sub: s?.action.title ?? (_placed.values.any((x) => x.project?.id == p.id) ? 'Tout est placé au programme' : 'Pas encore d\'action'),
      icon: s == null ? null : Icons.play_arrow_rounded,
      label: s == null ? 'Ajouter' : spanExact(actionMinutes(s.action)),
      onLabel: s == null
          ? () => _defineNext(p)
          : () {
              // Celui qu'on lance passe en grand.
              _setFocus(_focusPick.started(p.id, _currentIds));
              unawaited(_focus(s.action, project: p, task: s.task));
            },
      onTap: () => _openPlan(p),
      onLongPress: () => _openFiche(p),
    );
  }

  Widget _waitingRow(ProjectMoment m) {
    final p = m.project;
    final n = openActionCount(p);
    return ProjectLineCard(
      key: ValueKey('waiting-${p.id}'),
      title: m.rootTitle == null ? p.title : '${m.rootTitle} › ${p.title}',
      sub: n == 0 ? 'Pas encore d\'action' : '$n action${n > 1 ? 's' : ''}',
      label: 'Démarrer',
      onLabel: () => _start(p),
      onTap: () => _openPlan(p),
      onLongPress: () => _openFiche(p),
    );
  }

  /// Le projet passe en grand et ses dates dépassées repartent d'aujourd'hui.
  void _start(Project p) {
    final before = _focusPick, shown = _currentIds;
    final next = before.started(p.id, shown);
    final out = shown.where((id) => !next.current!.contains(id)).firstOrNull;
    final outTitle = _projects.where((x) => x.id == out).firstOrNull?.title;
    final undo = _restart(p);
    _setFocus(next);
    setState(() {});
    if (_scroll.hasClients) unawaited(_scroll.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOut));
    _say(outTitle == null ? '« ${p.title} » est en cours' : '« ${p.title} » est en cours, « $outTitle » attend', () {
      undo();
      _setFocus(before);
    });
  }

  void _save(Project p) {
    if (widget.preview == null) unawaited(_sync.saveProject(p));
  }

  /// Décale les dates dépassées et l'écrit ; rend l'annulation.
  VoidCallback _restart(Project p) {
    if (oldestLate(p, DateTime.now()) == null) return () {};
    final undo = restartDates(p, DateTime.now());
    _save(p);
    return () {
      undo();
      _save(p);
    };
  }

  void _later(Project p) {
    final before = _focusPick;
    _setFocus(before.postponed(p.id, _currentIds));
    setState(() {});
    _say('« ${p.title} » attend dans Prochains projets', () => _setFocus(before));
  }

  List<Project> _toResume(DateTime now) => projectsToResume(_projects.where((p) => _sideOf(p) == ProjectSide.own), _projects, _focusPick, now);

  List<Widget> _resumeBanner(DateTime now) {
    final n = widget.logic == null ? 0 : _toResume(now).length;
    if (n == 0) return const [];
    return [
      ResumeBanner(
        count: n,
        onTap: () => _resume(_toResume(now), sessionsToClose(_workProjects, now)),
      ),
    ];
  }

  Future<void> _resume(List<Project> projects, List<Intervention> sessions) async {
    if (projects.isEmpty && sessions.isEmpty) return;
    final now = DateTime.now();
    await Navigator.of(context).push<void>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ResumeProjectsScreen(
        projects: projects,
        sessions: sessions,
        today: now,
        onResume: (p) {
          final before = _focusPick;
          final undo = _restart(p);
          _setFocus(before.resumed(p.id, _currentIdsNow()));
          return () {
            undo();
            _setFocus(before);
          };
        },
        onLater: (p) {
          final before = _focusPick;
          _setFocus(before.postponed(p.id, _currentIdsNow()));
          return () => _setFocus(before);
        },
        onDone: (p) {
          UiSounds.play(UiSound.check);
          p.status = 'done';
          _save(p);
          return () {
            p.status = 'active';
            _save(p);
          };
        },
        onClose: (list) {
          final touched = {for (final i in list) i.project};
          final undos = [for (final i in list) closeSession(i)];
          void save() {
            for (final p in touched) {
              _save(p);
            }
          }

          UiSounds.play(UiSound.check);
          save();
          return () {
            for (final u in undos) {
              u();
            }
            save();
          };
        },
      ),
    ));
    if (mounted) setState(() {});
  }

  /// Les projets en cours relus tout de suite : l'écran « Reprendre » en change plusieurs à la suite.
  List<String> _currentIdsNow() => [
        for (final m in splitOwn(rankProjectMoments(_projects, widget.sessions, DateTime.now()), _focusPick, _sides, all: _projects, doneWeek: _doneWeek).current)
          m.project.id,
      ];

  List<Widget> _looseSection(ColorScheme cs, DateTime now) {
    final loose = looseActions(widget.activities).where((x) => !_inToday.contains(x.$2.id)).toList();
    if (loose.isEmpty) return const [];
    return _section('loose', 'SANS PROJET · ${loose.length}', [
      for (final (act, a) in loose) _actionLine(cs, a, act.name, owner: act),
    ]);
  }

  Widget _plainRow(Project p, String chip, {bool muted = false}) {
    final plan = projectPlan(p, DateTime.now());
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: StatusRow(
        leading: Icon(muted ? Icons.check_rounded : Icons.inventory_2_outlined),
        title: p.title,
        sub: '${plan.done} / ${plan.total} tâche${plan.total > 1 ? 's' : ''}',
        pct: 100,
        muted: muted,
        trailing: StateChip(chip, color: kPalierMuted),
        onTap: () => _openPlan(p),
        onLongPress: () => _openFiche(p),
      ),
    );
  }

  DateTime _firstStart(Project p) {
    final open = p.tasks.where((t) => t.status != 'done' && t.status != 'skipped').map((t) => t.startDate).toList()..sort();
    return open.isEmpty ? p.startDate : open.first;
  }

  String _date(DateTime d) {
    const months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
    return '${d.day} ${months[d.month - 1]}';
  }

  Widget _emptyState(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.account_tree_outlined, size: 48, color: cs.onSurface.withValues(alpha: .2)),
          const SizedBox(height: 16),
          Text('Aucun projet actif', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: cs.onSurface.withValues(alpha: .5))),
          const SizedBox(height: 8),
          Text('Décris tes idées et ORION structure le projet pour toi.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: cs.onSurface.withValues(alpha: .35))),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _newProject,
            icon: const Icon(Icons.auto_awesome, size: 18),
            label: const Text('Nouveau projet'),
            style: FilledButton.styleFrom(backgroundColor: Colors.deepPurple.shade500),
          ),
        ]),
      ),
    );
  }
}

class _NextActionDialog extends StatefulWidget {
  final String? taskTitle;
  const _NextActionDialog({this.taskTitle});
  @override
  State<_NextActionDialog> createState() => _NextActionDialogState();
}

class _NextActionDialogState extends State<_NextActionDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('La prochaine action ?'),
        content: TextField(
          controller: _ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: 'Un verbe, une chose', helperText: widget.taskTitle == null ? null : 'dans « ${widget.taskTitle} »', helperMaxLines: 2),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, _ctrl.text), child: const Text('Ajouter')),
        ],
      );
}

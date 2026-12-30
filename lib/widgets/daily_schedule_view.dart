import 'dart:async';
import 'dart:math' show min;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:productivitwo_v1/utils/planning.dart'
    show kTimeBlockLabels, kTimeBlockColors, deepWorkTitle, timeBlockCategory, timeBlockDefaultMin;
import 'package:productivitwo_v1/utils/block_colors.dart';
import 'package:productivitwo_v1/utils/offensive.dart' show offensiveFronts, frontLine;
import 'package:productivitwo_v1/widgets/activity_picker.dart';
import 'package:productivitwo_v1/utils/domain_colors.dart';
import 'package:productivitwo_v1/widgets/mode_sheet.dart' show modeChipFor;
import 'package:flutter/services.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/widgets/remove_block_sheet.dart';
import 'package:productivitwo_v1/widgets/guerilla_screen.dart' show showGuerillaScreen;
import 'package:productivitwo_v1/widgets/routines_day_view.dart' show routineTodayCount;
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart' show countsForBadges;
import 'package:productivitwo_v1/utils/challenge_reminders.dart';
import 'package:productivitwo_v1/utils/routine_match.dart';
import 'package:productivitwo_v1/notifications.dart';
import 'package:productivitwo_v1/utils/duration_fmt.dart';
import 'package:productivitwo_v1/utils/interventions.dart' show linkMirrorsToSessions;
import 'package:productivitwo_v1/utils/block_edit.dart';
import 'package:productivitwo_v1/utils/today_logic.dart';
import 'package:productivitwo_v1/utils/week_planner.dart' show carryMessage;
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/domain_naming_sheet.dart';
import 'package:productivitwo_v1/widgets/gcal_settings_sheet.dart';
import 'package:productivitwo_v1/widgets/domain_session_screen.dart';
import 'package:productivitwo_v1/widgets/move_block_sheet.dart';
import 'package:productivitwo_v1/utils/elan_logic.dart';
import 'package:productivitwo_v1/widgets/elan_rows.dart';
import 'package:productivitwo_v1/utils/block_work.dart' show blockWork;
import 'package:productivitwo_v1/utils/checklist_logic.dart' show nextChecklistItem;
import 'package:productivitwo_v1/utils/palier_colors.dart' show kPalierGreen;
import 'package:productivitwo_v1/widgets/moment_card.dart';
import 'package:productivitwo_v1/widgets/moment_item.dart';
import 'package:productivitwo_v1/widgets/progress_bricks.dart' show StepDots;
import 'package:productivitwo_v1/widgets/undo_snack.dart';
import 'package:productivitwo_v1/widgets/block_tray.dart' show BlockTrayController;
import 'package:productivitwo_v1/widgets/day_timeline_view.dart' show DayTimelineIo;
import 'package:productivitwo_v1/widgets/program_list_drag.dart';
import 'package:productivitwo_v1/utils/mode.dart' show DayMode;
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedBlock, isSleepBlock, isSleepName;

class DailyScheduleView extends StatefulWidget {
  final String date; // YYYY-MM-DD
  final AppLogic logic;
  // Lancer un bloc (▶) : démarre le chrono de la tâche/activité liée + focus.
  final void Function(ScheduleBlock block)? onLaunch;
  /// En Flemme : « 10 min, malgré tout » (lancer le bloc avec un minuteur).
  final void Function(ScheduleBlock block, int minutes)? onLaunchTimed;
  // Tap sur un bloc issu d'une source (tâche/routine/activité) → ouvre SA fiche
  // (au lieu du sheet de renommage du bloc).
  final void Function(ScheduleBlock block)? onOpenSource;
  // Titre de section et texte d'état vide — surchargés par la vue « Demain ».
  final String title;
  final String? emptyText;
  // Minimap (jauge d'Aujourd'hui) : la vue expose son « scroll vers HH:mm »
  // au parent via ce registre — les offsets d'une liste de blocs ne sont pas
  // linéaires en temps, seul la vue sait où vit chaque bloc.
  final void Function(void Function(int minute) scrollToMinute)?
      onRegisterScrollToMinute;
  // Onglet réellement affiché ? (IndexedStack : le build hors écran ne doit
  // pas consumer l'auto-scroll « maintenant », qui est un one-shot.)
  final bool visible;
  /// Journée parfaite : seulement les blocs qui comptent et restent à faire
  /// (ni faits, ni miroirs d'agenda), sans résumé, « Plus tôt » ni ajout.
  final bool onlyToDo;
  /// Arrêter le chrono depuis le bloc en cours (la carte MAINTENANT n'est plus sur la page).
  final VoidCallback? onStop;
  /// Tests d'écran : ce programme, sans rien lire ni écrire dans Firestore.
  @visibleForTesting
  final DailySchedule? preview;
  /// La réserve de blocs sous la liste : avec elle, les blocs se glissent (`program_list_drag.dart`).
  final BlockTrayController? tray;
  @visibleForTesting
  final DayTimelineIo? io;

  const DailyScheduleView(
      {super.key,
      required this.date,
      required this.logic,
      this.onLaunch,
      this.onLaunchTimed,
      this.onOpenSource,
      this.title = 'Programme du jour',
      this.emptyText,
      this.onRegisterScrollToMinute,
      this.visible = true,
      this.onlyToDo = false,
      this.onStop,
      this.preview,
      this.tray,
      this.io});

  @override
  State<DailyScheduleView> createState() => _DailyScheduleViewState();
}

class _DailyScheduleViewState extends State<DailyScheduleView> with ProgramListDrag {
  // ── Glisser (`ProgramListDrag`) ──
  @override
  late final DayTimelineIo dragIo = widget.io ?? DayTimelineIo.of(_sync);
  @override
  List<ScheduleBlock> get dragBlocks => _schedule?.blocks ?? const [];
  @override
  GlobalKey rowKey(String id) => _keyFor(id);
  @override
  Color dragColorOf(ScheduleBlock b, ColorScheme cs) => _colorOf(b, cs);
  @override
  void addDragged(ScheduleBlock b) => (_dayDoc ??= DailySchedule(date: widget.date, generatedBy: 'user')).blocks.add(b);
  @override
  void redrawDay() => _recompose();
  @override
  void openRow(ScheduleBlock b) => _openItem.settle(b.id, () => setState(() => _openItem.toggle(b.id, null)));
  @override
  Future<void> askRemove(ScheduleBlock b) => _removeBlock(b);

  late final _sync = FirestoreSync();
  DailySchedule? _schedule;
  // Journée vécue : le doc du lendemain apporte les blocs de la nuit (avant la
  // bascule) ; `_schedule` est la fusion des deux (`mergeLivedDay`).
  DailySchedule? _dayDoc, _nextDoc;
  StreamSubscription<DailySchedule?>? _nextSub;

  /// Doc Firestore qui porte vraiment [b] (bloc de la nuit = doc du lendemain).
  String _docOf(ScheduleBlock b) => b.docDate ?? widget.date;

  void _recompose() {
    final merged = mergeLivedDay(widget.date, _dayDoc, _nextDoc, widget.logic.dayStartMin);
    if (merged != null) {
      final day = DateTime.tryParse(widget.date);
      if (day != null) linkMirrorsToSessions(merged.blocks, widget.logic.currentProjects, day);
      applyMirrorMemory(merged.blocks, _mirrorMemory);
    }
    setState(() => _schedule = merged);
    if (_isToday) widget.logic.todayBlocks = merged?.blocks ?? [];
    tellTray();
  }
  StreamSubscription<DailySchedule?>? _sub;
  StreamSubscription<Map<String, dynamic>>? _metaSub;
  /// Mémoire « titre de rendez-vous → activité » (`data/meta.mirrorActivities`).
  Map<String, String> _mirrorMemory = const {};
  // Défis déjà comptés (tap OU auto) — évite tout double comptage par bloc.
  final Set<String> _won = {};
  // Blocs d'activité / de tâche dont le temps de chrono a atteint le seuil :
  // on PROPOSE « Marquer fait ? » (un tap), on ne coche plus tout seul — le
  // temps passé n'est pas une preuve que la chose a été faite (deux blocs
  // voisins sur la même source, un seul chrono…). Valeur = minutes faites.
  final Map<String, int> _suggested = {};
  // Blocs ayant déjà validé leur routine liée — évite de re-incrémenter au
  // re-cochage (binding bidirectionnel défi ↔ routine).
  final Set<String> _routineHit = {};
  // Blocs « projet » déjà auto-cochés (tâche terminée ailleurs) — évite les
  // écritures répétées avant le retour du stream.
  final Set<String> _projectSynced = {};
  // Auto-scroll vers le trait « maintenant » à la première ouverture du jour
  // (même comportement que la timeline horaire).
  final _nowKey = GlobalKey();
  bool _scrolledToNow = false;
  // Blocs passés repliés (« Plus tôt ») : dépliés à la demande, le temps de
  // la session d'écran.
  bool _showEarlier = false;
  // Clés par bloc (id) — cibles du saut minimap « scroll vers HH:mm ».
  final Map<String, GlobalKey> _blockKeys = {};

  GlobalKey _keyFor(String id) =>
      _blockKeys.putIfAbsent(id, () => GlobalKey());

  /// Saut minimap : scrolle vers le premier bloc qui commence à/at après
  /// [minute] (sinon le dernier). Enregistré auprès du parent (jauge).
  void _scrollToMinute(int minute) {
    final blocks =
        (_schedule?.blocks.where((b) => b.status != 'deleted').toList() ?? [])
          ..sort((a, b) => blockStartMin(a).compareTo(blockStartMin(b)));
    if (blocks.isEmpty) return;
    final target = blocks.firstWhere(
      (b) => blockStartMin(b) >= minute,
      orElse: () => blocks.last,
    );
    final ctx = _blockKeys[target.id]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          alignment: .2, duration: const Duration(milliseconds: 250));
    }
  }

  /// La vue peut afficher une autre date (planif de demain) : les effets de
  /// bord « jour courant » (todayBlocks, auto-coche) ne valent qu'aujourd'hui.
  /// Journée vécue : jusqu'à la bascule (5 h par défaut), « aujourd'hui » est
  /// le programme de la veille.
  bool get _isToday => widget.logic.isLivedToday(widget.date);

  Timer? _nowTick;

  @override
  void initState() {
    super.initState();
    // Expose « scroll vers HH:mm » au parent (saut minimap de la jauge).
    widget.onRegisterScrollToMinute?.call(_scrollToMinute);
    if (widget.preview != null) {
      _schedule = _dayDoc = widget.preview;
      tellTray();
    } else {
      _listen();
    }
    attachDrag();
    // Un chrono lancé / arrêté redessine aussitôt le bloc en cours (bug user
    // 2026-11-02 : dans la feuille Programme, rien ne bougeait avant la minute).
    widget.logic.addListener(_onLogic);
    // Le trait « maintenant » suit la minute (affichage seul, zéro écriture).
    if (_isToday) {
      _nowTick = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _listen() {
    _sub = dragIo.stream(widget.date).listen((s) {
      if (!mounted) return;
      whenDropped(() {
        _dayDoc = s;
        _recompose();
      });
    });
    _nextSub = dragIo.stream(nextYmd(widget.date)).listen((s) {
      if (!mounted) return;
      whenDropped(() {
        _nextDoc = s;
        _recompose();
      });
    });
    if (widget.io != null) return;
    _metaSub = _sync.streamMetaDoc().listen((m) {
      final raw = m['mirrorActivities'];
      if (raw is! Map || !mounted) return;
      _mirrorMemory = {for (final e in raw.entries) e.key.toString(): e.value.toString()};
      final s = _schedule;
      if (s != null && applyMirrorMemory(s.blocks, _mirrorMemory) > 0) setState(() {});
    });
  }

  void _onLogic() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(DailyScheduleView old) {
    super.didUpdateWidget(old);
    swapTray(old.tray);
  }

  @override
  void dispose() {
    detachDrag();
    widget.logic.removeListener(_onLogic);
    _nowTick?.cancel();
    _sub?.cancel();
    _nextSub?.cancel();
    _metaSub?.cancel();
    super.dispose();
  }

  // ── Actions ─────────────────────────────────────────────────────────────────

  /// Retrouve (projet, tâche) d'un bloc « projet » dans le snapshot logique.
  (Project, ProjectTask)? _taskOf(ScheduleBlock b) {
    if (b.projectId == null || b.taskId == null) return null;
    for (final p in widget.logic.currentProjects) {
      if (p.id != b.projectId) continue;
      for (final t in p.tasks) {
        if (t.id == b.taskId) return (p, t);
      }
    }
    return null;
  }

  Future<void> _toggleDone(ScheduleBlock block) async {
    // Cocher un bloc « projet » → on demande où en est la tâche (sheet), au lieu
    // de cocher sec (binding bidirectionnel bloc ↔ tâche).
    if (block.status != 'done') {
      final pt = _taskOf(block);
      if (pt != null) {
        await _openTaskProgressSheet(block, pt.$1, pt.$2);
        return;
      }
    }
    final newStatus = block.status == 'done' ? 'pending' : 'done';
    if (newStatus == 'done') {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    // Geste manuel : décocher interdit à l'automatisme de recocher ce bloc
    // (sinon il revenait « fait » à la prochaine ouverture, temps loggué aidant).
    if (newStatus == 'pending') block.noAutoWin = true;
    await _sync.updateBlockStatus(_docOf(block), block.id, newStatus, manual: true);
    // Défi coché → plus rien à rappeler.
    if (newStatus == 'done') await cancelChallengeNotifications(block);
    if (block.challenge && newStatus == 'done' && !_won.contains(block.id)) {
      _won.add(block.id);
      widget.logic.recordChallengeAccepted(widget.date.replaceAll('-', ''));
    }
    // Binding défi/bloc → routine : cocher un bloc lié à une routine valide la
    // routine du jour (le chemin minuteur le fait déjà via _onAlarmRing).
    if (newStatus == 'done') _completeLinkedRoutine(block);
  }

  /// Bloc « projet » coché → sheet où l'user coche les actions faites de la
  /// tâche, puis VALIDE la tâche (→ tâche done + bloc coché) ou SORT (on laisse
  /// comme ça : les coches d'actions sont déjà sauvées, le bloc reste tel quel).
  Future<void> _openTaskProgressSheet(
      ScheduleBlock block, Project project, ProjectTask task) async {
    final validated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _TaskProgressSheet(
        task: task,
        onToggleAction: (a, v) async {
          a.done = v;
          a.doneAt = v ? DateTime.now() : null;
          await _sync.saveProjectTasks(project.id, project.tasks);
        },
      ),
    );
    if (validated == true) {
      task.status = 'done';
      await _sync.saveProjectTasks(project.id, project.tasks);
      await _sync.updateBlockStatus(_docOf(block), block.id, 'done');
    }
  }

  /// Sens inverse du binding bloc ↔ tâche : une tâche terminée ailleurs coche
  /// automatiquement son bloc « projet » dans le programme. Appelé en post-frame.
  /// Jamais un bloc décoché à la main (`noAutoWin`), ni un bloc d'aujourd'hui
  /// pas encore commencé : une séance en deux blocs validée le matin ne coche
  /// pas le bloc de l'après-midi.
  void _maybeSyncProjectBlocks() {
    if (!mounted) return;
    final now = DateTime.now();
    final nowMin = livedNowMin(now, widget.logic.dayStartMin);
    for (final b in _schedule?.blocks ?? const <ScheduleBlock>[]) {
      if (b.status != 'pending' ||
          b.projectId == null ||
          b.taskId == null ||
          b.noAutoWin ||
          (_isToday && blockStartMin(b) > nowMin) ||
          _projectSynced.contains(b.id)) {
        continue;
      }
      final pt = _taskOf(b);
      if (pt != null && pt.$2.status == 'done') {
        _projectSynced.add(b.id); // garde : 1 seule écriture avant le retour stream
        _sync.updateBlockStatus(_docOf(b), b.id, 'done');
      }
    }
  }

  /// Parse "YYYY-MM-DD" (date du programme) en DateTime local minuit.
  DateTime _blockDay() {
    final p = widget.date.split('-');
    return DateTime(
        int.parse(p[0]), int.parse(p.elementAtOrNull(1) ?? '1'),
        int.parse(p.elementAtOrNull(2) ?? '1'));
  }

  Activity? _activityById(String id) {
    for (final a in widget.logic.state.activities) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Valide la routine liée à un bloc (si activité de type habit), 1 incrément,
  /// sans dépasser la cible ni recompter pour un même bloc.
  void _completeLinkedRoutine(ScheduleBlock block) {
    if (_routineHit.contains(block.id)) return;
    Activity? act =
        block.activityId != null ? _activityById(block.activityId!) : null;
    // Bloc sans lien (proposition LLM qui a omis l'activityId) : la routine
    // du même nom est validée quand même — correspondance UNIQUE par titre.
    act ??= routineForBlockTitle(block.title, widget.logic.state.activities);
    if (act == null || !act.isHabit) return;
    final id = act.id;
    final day = _blockDay();
    final tgt = widget.logic.activeHabitTarget(act);
    if (tgt > 0 && widget.logic.habitValueOn(id, day) >= tgt) {
      _routineHit.add(block.id); // déjà atteinte → on marque, sans incrémenter
      return;
    }
    _routineHit.add(block.id);
    widget.logic.incHabit(id, 1, day);
    if (mounted) {
      ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
        content: Text('✅ Routine validée : ${act.name}'),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  /// Retirer un bloc (2026-11-01, maquette « Lâcher un bloc ») : un bloc à
  /// faire hors agenda passe par « Pourquoi ? » — déplacer, lâcher (compte
  /// comme non fait), empêché (ne compte pas), posé par erreur (effacé).
  Future<void> _removeBlock(ScheduleBlock block) async {
    if (block.status != 'pending' || block.isPrep) {
      await _deleteBlock(block);
      return;
    }
    final choice = await showRemoveBlockSheet(context, block,
        flemme: widget.logic.mode == DayMode.low && widget.onLaunchTimed != null);
    if (!mounted || choice == null) return;
    switch (choice) {
      case RemoveBlockChoice.tenMin:
        widget.onLaunchTimed?.call(block, 10);
      case RemoveBlockChoice.move:
        await showMoveBlockSheet(context, logic: widget.logic, block: block, date: _docOf(block));
      case RemoveBlockChoice.prevented:
        await _cancelBlock(block);
      case RemoveBlockChoice.mistake:
        await _deleteBlock(block);
      case RemoveBlockChoice.letGo:
        await _letGo(block);
    }
  }

  Future<void> _letGo(ScheduleBlock block) async {
    await _sync.setBlockLetGo(_docOf(block), block.id, true);
    if (block.challenge) await cancelChallengeNotifications(block);
    if (!mounted) return;
    final now = widget.logic.livedNowMinNow;
    final all = _schedule?.blocks ?? const <ScheduleBlock>[];
    final next = all
        .where((b) => b.id != block.id && b.status == 'pending' && b.gcalEventId == null && blockStartMin(b) + b.durationMin > now)
        .toList()
      ..sort((a, b) => blockStartMin(a).compareTo(blockStartMin(b)));
    var routinesLeft = 0;
    for (final a in widget.logic.state.activeActivities) {
      if (!a.isHabit || a.habitFreq != HabitFreq.daily) continue;
      if (routineTodayCount(widget.logic, a) < widget.logic.routineAskedToday(a)) routinesLeft++;
    }
    String? capLine;
    final sch = _schedule;
    if (sch != null && sch.generatedBy == 'plan' && !sch.plannedSameDay) {
      final counted = all.where((b) => b.gcalEventId == null && (b.status == 'pending' || b.status == 'done' || b.id == block.id)).toList();
      final doneN = counted.where((b) => b.status == 'done').length;
      final need = (counted.length * 0.7).ceil();
      final open = counted.where((b) => b.status == 'pending' && b.id != block.id).length;
      capLine = doneN + open >= need ? '$doneN sur ${counted.length} faits · encore jouable' : 'hors de portée aujourd’hui';
    }
    await showLetGoDoneSheet(
      context,
      block: block,
      next: next,
      routinesLeft: routinesLeft,
      capLine: capLine,
      onGuerilla: () => showGuerillaScreen(context, widget.logic),
    );
  }

  Future<void> _deleteBlock(ScheduleBlock block) async {
    // Miroir agenda (WYSIWYG, test) : choix explicite — supprimer le vrai
    // rendez-vous ou seulement le masquer ici.
    if (block.gcalEventId != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('« ${block.title} »'),
          content: const Text(
              'Ce bloc vient de Google Agenda. Supprimer aussi le rendez-vous, '
              'ou seulement le masquer ici ?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Annuler')),
            TextButton(
                onPressed: () => Navigator.pop(d, 'hide'),
                child: const Text('Masquer ici')),
            FilledButton(
                onPressed: () => Navigator.pop(d, 'both'),
                child: const Text('Supprimer partout')),
          ],
        ),
      );
      if (choice == null) {
        if (mounted) setState(() {}); // ré-affiche le bloc swipé
        return;
      }
      await _sync.updateBlockStatus(_docOf(block), block.id, 'deleted');
      if (choice == 'both') await gcalDeleteEvent(_sync, block.gcalEventId!);
      return;
    }
    await _sync.updateBlockStatus(_docOf(block), block.id, 'deleted');
    if (block.challenge) {
      NotificationService.cancelChallengeAll(block.id);
    }
    // Retire aussi le todayFlag de la source liée (étoile routine / tâche).
    if (block.activityId != null) {
      widget.logic.setActivityTodayFlag(block.activityId!, false);
      await _sync.toggleActivityTodayFlag(block.activityId!, false);
    } else if (block.taskId != null && block.projectId != null) {
      await _sync.toggleTaskTodayFlag(block.projectId!, block.taskId!, false);
    }
    // Filet : un glisser sur une ligne de 48 px part vite — « Annuler » 5 s
    // remet le bloc (et son étoile) tel quel.
    if (!mounted) return;
    // Un seul message à la fois (plusieurs glissers = pas de file de 5 s
    // chacun) et fermeture forcée au bout de 5 s quoi qu'il arrive.
    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    final ctrl = messenger.showClosingSnackBar(SnackBar(
        content: Text('« ${block.title} » supprimé'),
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        dismissDirection: DismissDirection.horizontal,
        action: SnackBarAction(
          label: 'Annuler',
          onPressed: () async {
            await _sync.updateBlockStatus(_docOf(block), block.id, 'pending');
            if (block.activityId != null) {
              widget.logic.setActivityTodayFlag(block.activityId!, true);
              await _sync.toggleActivityTodayFlag(block.activityId!, true);
            } else if (block.taskId != null && block.projectId != null) {
              await _sync.toggleTaskTodayFlag(block.projectId!, block.taskId!, true);
            }
          },
        ),
      ));
    Future<void>.delayed(const Duration(seconds: 5), () => ctrl.close());
  }

  /// Défi programmé gagné automatiquement si du temps a été loggué sur
  /// l'activité le jour cible (≥ 60 % de la durée prévue, plancher 10 min).
  /// Appelé en post-frame depuis build (FocusView rebuild quand on logge).
  void _maybeAutoWin() {
    if (!mounted) return;
    if (!_isToday) return;
    final now = DateTime.now();
    final dayStart = livedDayStart(now, widget.logic.dayStartMin);
    final nowMin = livedNowMin(now, widget.logic.dayStartMin);
    for (final b in _schedule?.blocks ?? <ScheduleBlock>[]) {
      if (b.status != 'pending' ||
          (b.activityId == null && b.timeBlock == null) ||
          b.noAutoWin ||
          _won.contains(b.id)) {
        continue;
      }
      // Un bloc qui n'a pas commencé ne se coche pas tout seul : un programme
      // réécrit (schedule_day) ne doit pas « hériter » du fait d'un ancien
      // bloc de même source (B2, brief 2026-10).
      if (blockStartMin(b) > nowMin) continue;
      // Sens inverse du binding : une source validée ailleurs (routine faite,
      // temps loggué) coche son bloc — qu'il soit défi ou bloc routine/activité.
      final act = b.activityId == null ? null : _activityById(b.activityId!);
      final bool reached;
      if (act != null && act.isHabit) {
        // Routine validée (FAB, donjon, minuteur…) → atteinte de la cible.
        // Geste explicite de l'utilisateur : l'automatisme reste fiable.
        final tgt = widget.logic.activeHabitTarget(act);
        reached =
            tgt > 0 && widget.logic.habitValueOn(b.activityId!, dayStart) >= tgt;
      } else {
        // Temps attribuable À CE BLOC (action → tâche → activité) et DANS SON
        // CRÉNEAU : du temps loggué le matin ne concerne pas un bloc de
        // l'après-midi. Seuil atteint ⇒ PROPOSITION « Marquer fait ? », jamais
        // de coche silencieuse (décision 2026-10).
        final blockStart = dayStart.add(Duration(minutes: blockStartMin(b)));
        final blockEnd = dayStart.add(Duration(minutes: blockEndMin(b)));
        final loggedMin = loggedMinForBlock(b, widget.logic.state.sessions, blockStart,
            blockEnd.isAfter(now) ? now : blockEnd);
        final threshold = (b.durationMin * 0.6).round();
        if (loggedMin >= (threshold < 10 ? 10 : threshold)) {
          if (_suggested[b.id] != loggedMin) {
            _suggested[b.id] = loggedMin;
            if (mounted) setState(() {});
          }
        } else if (_suggested.remove(b.id) != null && mounted) {
          setState(() {});
        }
        reached = false;
      }
      if (reached) {
        _won.add(b.id);
        _routineHit.add(b.id); // source déjà validée → pas de ré-incrément
        _sync.updateBlockStatus(widget.date, b.id, 'done');
        cancelChallengeNotifications(b);
        // Comptage défi + feedback UNIQUEMENT pour les blocs « défi » 🔥 ;
        // un bloc routine/activité simple se coche sans fanfare.
        if (b.challenge) {
          widget.logic.recordChallengeAccepted(widget.date.replaceAll('-', ''));
          if (mounted) {
            final name = b.title.replaceFirst('🔥 Défi : ', '');
            ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
              content: Text(
                  '🔥 Défi relevé : $name ! Série : ${widget.logic.state.challengeStreak} 🔥'),
              duration: const Duration(seconds: 4),
            ));
          }
        }
        if (mounted) setState(() {});
      }
    }
  }


  /// Temps loggué AUJOURD'HUI sur la source du bloc (activité-temps directe,
  /// ou tâche Gantt via `Session.taskId`), borné à la fenêtre du bloc
  /// (`blockLogWindow` : la journée, partagée si d'autres blocs ont la même source). Le réel mesuré
  /// à côté du prévu — la timeline a sa couche « réalisé », la liste a ce badge.
  /// Réel attribuable au bloc (action → tâche → activité, cf. loggedMinForBlock).
  /// Bloc routine (activité habit) sans tâche : pas de temps, c'est un compteur.
  int _loggedMinFor(ScheduleBlock b, DateTime dayStart, DateTime dayEnd) {
    if (b.timeBlock != null) {
      // Bloc de temps : tout chrono, mais seulement dans SON créneau.
      final base = livedDayStart(DateTime.now(), widget.logic.dayStartMin).subtract(Duration(minutes: widget.logic.dayStartMin));
      final s0 = base.add(Duration(minutes: blockStartMin(b)));
      final e0 = base.add(Duration(minutes: blockEndMin(b)));
      return loggedMinForBlock(b, widget.logic.state.sessions, s0, e0);
    }
    if (b.actionId == null && b.taskId == null && b.activityId != null) {
      final act = _activityById(b.activityId!);
      if (act == null || act.isHabit) return 0;
    }
    return loggedMinForBlock(b, widget.logic.state.sessions, dayStart, dayEnd);
  }

  Future<void> _saveBlock(ScheduleBlock updated) async {
    // Rendez-vous d'agenda : l'app fait foi tant que Google n'a pas suivi.
    if (updated.gcalEventId != null) updated.gcalDirty = true;
    await _writeBlock(updated);
    await _pushMirror(updated);
  }

  /// Un rendez-vous d'agenda retouché ici (heure, durée, titre) suit dans Google
  /// Agenda, comme dans la frise. Si l'envoi échoue, le bloc reste marqué
  /// (`gcalDirty`) et la prochaine synchro pousse vers l'agenda au lieu de
  /// remettre son heure.
  Future<void> _pushMirror(ScheduleBlock b) async {
    final eventId = b.gcalEventId;
    if (eventId == null) return;
    final ok = await gcalUpdateEvent(_sync,
        eventId: eventId, date: _docOf(b), startTime: b.startTime, durationMin: b.durationMin, title: b.title);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showClosingSnackBar(const SnackBar(
          content: Text('Modifié ici — Google Agenda suivra à la prochaine synchro.')));
    }
  }

  Future<void> _writeBlock(ScheduleBlock updated) async {
    // Bloc de la nuit (doc du lendemain) : écriture ciblée sur SON doc.
    if (updated.docDate != null) {
      await _sync.upsertScheduleBlock(updated.docDate!, updated);
      return;
    }
    final schedule = _dayDoc;
    if (schedule == null) return;
    final blocks = schedule.blocks.map((b) => b.id == updated.id ? updated : b).toList();
    // Préserver les faits du doc (dayReason, planifié quand, mode soirée) —
    // éditer un bloc ne doit rien effacer d'autre.
    await _sync.saveDailySchedule(DailySchedule(
      date: schedule.date,
      generatedBy: schedule.generatedBy,
      generatedAt: schedule.generatedAt,
      blocks: blocks,
      dayReason: schedule.dayReason,
      plannedAt: schedule.plannedAt,
      plannedSameDay: schedule.plannedSameDay,
      dayMode: schedule.dayMode,
      dayModeActivatedAt: schedule.dayModeActivatedAt,
      unavailableUntil: schedule.unavailableUntil,
      unavailableReason: schedule.unavailableReason,
      reviewedAt: schedule.reviewedAt,
      energyState: schedule.energyState,
      recoverySequence: schedule.recoverySequence,
    ));
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Tri chronologique : les défis (ajoutés en fin de tableau) se placent à
    // leur heure dans le programme, pas en bas de liste.
    // B12 : sautés / déplacés hors de la vue, tracés par un compteur en pied.
    final aside = asideBlocks(_schedule?.blocks ?? const []);
    final visible = (_schedule?.blocks
                .where((b) => widget.onlyToDo
                    ? countsForBadges(b) && b.status == 'pending'
                    : b.status != 'deleted' && b.status != 'skipped')
                .toList() ??
            [])
      ..sort((a, b) => blockStartMin(a).compareTo(blockStartMin(b)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isToday) return;
      _maybeAutoWin();
      _maybeSyncProjectBlocks();
    });

    // Auto-scroll vers « maintenant » à la première ouverture VISIBLE du
    // jour — même comportement que la timeline horaire (mode agenda).
    if (widget.visible &&
        _isToday &&
        !_scrolledToNow &&
        _schedule != null &&
        visible.isNotEmpty) {
      _scrolledToNow = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _nowKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(ctx,
              alignment: .35, duration: const Duration(milliseconds: 300));
        }
      });
    }

    // Liste 48 px (handoff iOS 2026-09 § 3.3) : sans titre de section, la
    // rangée « Ajouter un bloc » remplace le « + » de l'en-tête.
    final bare = widget.title.isEmpty;
    if (visible.isEmpty) dragRows = const [];
    return dragArea(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!bare)
          Row(
            children: [
              Text(
                widget.title,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface),
              ),
              IconButton(
                tooltip: 'Ajouter un bloc',
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.only(left: 10),
                constraints: const BoxConstraints(),
                icon: Icon(Icons.add_circle_outline,
                    size: 20, color: cs.primary),
                onPressed: () => _addManualBlock(context),
              ),
            ],
          ),
        // Résumé prévu / fait : la visibilité globale de la journée en une
        // ligne, même en vue liste (le loggué inclut le chrono en cours).
        if (visible.isNotEmpty && !widget.onlyToDo) _daySummary(cs, visible),
        SizedBox(height: bare ? 8 : 12),
        if (visible.isEmpty && widget.onlyToDo)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Tous les blocs sont faits.', style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .6))),
          )
        else if (visible.isEmpty)
          _buildEmptyState(cs)
        else
          Builder(builder: (context) {
            // Trait « maintenant » (comme Calendar) : inséré à sa position
            // chronologique — on voit d'un coup d'œil ce qui est derrière et
            // ce qui vient. Aujourd'hui uniquement (demain n'a pas de présent).
            final now = DateTime.now();
            final nowMin = livedNowMin(now, widget.logic.dayStartMin);
            // Aujourd'hui : les blocs finis depuis un moment sont repliés en
            // une ligne « Plus tôt » — l'écran reste sur ce qui vient, le
            // passé reste dans le programme (rattachement après coup, bilan).
            final fold = _isToday && !_showEarlier && !widget.onlyToDo
                ? foldEarlierBlocks(visible, nowMin)
                : (folded: const <ScheduleBlock>[], shown: visible);
            final rows = fold.shown;
            // F1 : s'il y a un bloc en cours, le trait vit DANS sa carte ;
            // sinon (trou), il se dessine entre les blocs.
            final nowBlock = _isToday ? nowLineBlock(rows, nowMin) : null;
            var nowIndex = _isToday && nowBlock == null
                ? rows.indexWhere((b) => blockStartMin(b) > nowMin)
                : -1;
            final nowAtEnd = _isToday && nowBlock == null && nowIndex == -1;
            if (nowAtEnd) nowIndex = rows.length;
            final free = widget.onlyToDo ? const <String, ({int start, int end})>{} : freeSlots(visible, nowMin: _isToday ? nowMin : null);
            dragRows = [
              for (final b in rows) ...[
                if (free[b.id] case final slot?) (id: b.id, gap: slot),
                (id: b.id, gap: null),
              ],
            ];
            return Column(children: [
              if (fold.folded.isNotEmpty) _earlierRow(cs, fold.folded),
              if (_isToday && _showEarlier && foldEarlierBlocks(visible, nowMin).folded.isNotEmpty)
                _earlierRow(cs, const [], expanded: true),
              for (var i = 0; i < rows.length; i++) ...[
                if (i == nowIndex)
                  KeyedSubtree(key: _nowKey, child: _nowLine(now)),
                if (free[rows[i].id] case final slot?) dragGap(rows[i].id, slot, _freeRow(cs, slot)),
                // GlobalKey par bloc : cible du saut minimap (jauge) ; le
                // bloc qui porte le trait est aussi la cible de l'auto-scroll.
                if (nowBlock != null && rows[i].id == nowBlock.id)
                  KeyedSubtree(
                    key: _nowKey,
                    child: KeyedSubtree(
                      key: _keyFor(rows[i].id),
                      child: _buildBlock(context, cs, rows[i],
                          key: ValueKey(rows[i].id), nowInside: true),
                    ),
                  )
                else
                  KeyedSubtree(
                    key: _keyFor(rows[i].id),
                    child: _buildBlock(context, cs, rows[i],
                        key: ValueKey(rows[i].id)),
                  ),
              ],
              if (nowAtEnd) KeyedSubtree(key: _nowKey, child: _nowLine(now)),
            ]);
          }),
        if (_isToday && !widget.onlyToDo)
          if (blocksToCarry(visible, widget.logic.livedNowMinNow) case final carry
              when showCarryCard(carry, widget.logic.livedNowMinNow))
            _carryCard(cs, carry),
        if (_isToday && !widget.onlyToDo)
          if (_moodRow(cs) case final mood?) mood,
        if (asideLabel(aside) != null && !widget.onlyToDo) _asideRow(cs, aside),
        if (bare && !widget.onlyToDo) _addRow(cs),
      ],
    ));
  }

  /// « 1 h 05 fait · Marquer fait ? » : le temps de chrono a atteint le seuil
  /// du bloc ; un tap confirme (bloc de tâche → feuille « où en est la
  /// tâche »), ✕ écarte la proposition pour ce bloc (persisté : `noAutoWin`).
  Widget _suggestRow(ColorScheme cs, ScheduleBlock block, int loggedMin) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [
        Expanded(
          child: InkWell(
            onTap: () => _toggleDone(block),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: cs.primary.withOpacity(.10),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: cs.primary.withOpacity(.35)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.check_circle_outline, size: 16, color: cs.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text('${fmtMin(loggedMin)} fait · Marquer fait ?',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.primary)),
                ),
              ]),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Non, pas fait',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.close, size: 16, color: cs.onSurface.withOpacity(.45)),
          onPressed: () async {
            setState(() {
              block.noAutoWin = true;
              _suggested.remove(block.id);
            });
            await _sync.updateBlockStatus(_docOf(block), block.id, 'pending', manual: true);
          },
        ),
      ]),
    );
  }

  /// « Ton humeur aujourd'hui ? » (lot 2) : à partir de 18 h vécues, une fois
  /// par jour, disparaît dès la réponse. Pas de rappel, pas de relance.
  Widget? _moodRow(ColorScheme cs) {
    final logic = widget.logic;
    if (logic.livedNowMinNow < 18 * 60) return null;
    final ymd = livedProgramYmd(DateTime.now(), logic.dayStartMin);
    if (moodOfDay(logic.state.moodMarks, ymd) != null || logic.elanSkipped.contains('$ymd:mood')) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: ChipRow(
        question: 'Ton humeur aujourd\u2019hui ?',
        labels: kMoodLabels,
        value: -1,
        onPick: (v) => setState(() => logic.logMood(kMoodMood, v)),
        text: cs.onSurface,
        text2: cs.onSurface.withValues(alpha: .8),
        text3: cs.onSurface.withValues(alpha: .55),
        surface: cs.surfaceContainerHighest.withValues(alpha: .35),
        raised: cs.surfaceContainerHighest,
        accent: cs.primary,
      ),
    );
  }

  /// Encart du soir « Caser les n demain » : reporte d'un geste les blocs
  /// passés non faits (même report que l'appui long, trace « reporté »).
  /// « Annuler » 6 s remet tout en place.
  Widget _carryCard(ColorScheme cs, List<ScheduleBlock> carry) {
    final total = carry.fold<int>(0, (s, b) => s + b.durationMin);
    final amber = Colors.amber.shade600;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: amber.withOpacity(.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: amber.withOpacity(.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${carry.length} blocs non faits aujourd\'hui · ${fmtMin(total)}',
            style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(.7))),
        const SizedBox(height: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: amber, foregroundColor: Colors.black87),
          onPressed: () => _carryAll(carry),
          icon: const Icon(Icons.redo_rounded, size: 18),
          label: Text('Caser les ${carry.length} demain'),
        ),
      ]),
    );
  }

  Future<void> _carryAll(List<ScheduleBlock> carry) async {
    final placed = <({String startTime, bool conflict})?>[];
    for (final b in carry) {
      placed.add(await _sync.reportBlockToTomorrow(_docOf(b), b));
      await _sync.updateBlockStatus(_docOf(b), b.id, 'skipped');
      await _sync.updateBlockSkipReason(_docOf(b), b.id, 'reporte');
      if (b.challenge) await cancelChallengeNotifications(b);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showClosingSnackBar(SnackBar(
        content: Text(carryMessage(placed)),
        duration: const Duration(seconds: 6),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Annuler',
          onPressed: () async {
            for (final b in carry) {
              await _sync.undoReportToTomorrow(_docOf(b), b.id);
            }
          },
        ),
      ));
  }

  /// Pied « 2 blocs déplacés · 1 sauté » : tap = liste repliée (heure prévue,
  /// titre, destination ou cause). Zéro espace quand il n'y a rien.
  Widget _asideRow(ColorScheme cs, AsideBlocks a) {
    return InkWell(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text('Hors du programme',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ),
            for (final b in [...a.moved, ...a.cancelled, ...a.letGo, ...a.skipped]
              ..sort((x, y) => blockStartMin(x).compareTo(blockStartMin(y))))
              ListTile(
                dense: true,
                leading: Icon(
                    b.movedTo != null || b.skipReason == 'reporte'
                        ? Icons.redo_rounded
                        : isCancelledBlock(b)
                            ? Icons.event_busy_rounded
                            : isLetGoBlock(b)
                                ? Icons.pan_tool_outlined
                                : Icons.skip_next_rounded,
                    color: cs.onSurface.withOpacity(.5)),
                title: Text('${b.startTime} · ${b.title}', maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(asideDetail(b)),
                trailing: isCancelledBlock(b) || isLetGoBlock(b)
                    ? TextButton(
                        onPressed: () async {
                          Navigator.of(context).pop();
                          if (isLetGoBlock(b)) {
                            await _sync.setBlockLetGo(_docOf(b), b.id, false);
                          } else {
                            await _sync.setBlockCancelled(_docOf(b), b.id, false);
                          }
                        },
                        child: const Text('Rétablir'),
                      )
                    : null,
              ),
          ]),
        ),
      ),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          const SizedBox(width: 62),
          Expanded(
            child: Text(asideLabel(a)!,
                style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(.45))),
          ),
          Icon(Icons.chevron_right, size: 16, color: cs.onSurface.withOpacity(.35)),
        ]),
      ),
    );
  }

  /// Ligne « Plus tôt · n blocs · k faits · durée » (repliée) ou « Masquer les
  /// blocs passés » (dépliée) : les blocs finis depuis un moment ne chargent
  /// pas la liste, mais restent à portée de main.
  Widget _earlierRow(ColorScheme cs, List<ScheduleBlock> folded, {bool expanded = false}) {
    final done = folded.where((b) => b.status == 'done').length;
    final min = folded.fold<int>(0, (s, b) => s + b.durationMin);
    final label = expanded
        ? 'Masquer les blocs passés'
        : 'Plus tôt · ${folded.length} bloc${folded.length > 1 ? 's' : ''}'
            '${done > 0 ? ' · $done fait${done > 1 ? 's' : ''}' : ''} · ${fmtMin(min)}';
    return InkWell(
      onTap: () => setState(() => _showEarlier = !expanded),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 40),
            child: Icon(expanded ? Icons.expand_less : Icons.history_rounded,
                size: 18, color: cs.onSurface.withOpacity(.5)),
          ),
          const SizedBox(width: 22),
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface.withOpacity(.55))),
          ),
          if (!expanded) Icon(Icons.expand_more, size: 18, color: cs.onSurface.withOpacity(.4)),
        ]),
      ),
    );
  }

  /// Rangée « + Ajouter un bloc » (44 px) en fin de liste.
  /// Un trou entre deux blocs : « 1h30 libre », toucher = poser un bloc là.
  Widget _freeRow(ColorScheme cs, ({int start, int end}) slot) {
    final c = cs.onSurface.withValues(alpha: .5);
    return InkWell(
      key: ValueKey('free-${slot.start}'),
      onTap: () => _addManualBlock(context, slot: slot),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          SizedBox(width: 24, child: Icon(Icons.add, size: 16, color: c)),
          const SizedBox(width: 10),
          Text('${fmtMin(slot.end - slot.start)} libre', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c)),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 1, color: cs.onSurface.withValues(alpha: .1))),
        ]),
      ),
    );
  }

  Widget _addRow(ColorScheme cs) => InkWell(
        onTap: () => _addManualBlock(context),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40),
              child: Icon(Icons.add, size: 18, color: cs.primary),
            ),
            const SizedBox(width: 22),
            Text('Ajouter un bloc',
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600, color: cs.primary)),
          ]),
        ),
      );

  /// « Xh prévu · Yh fait · n/m ✓ » sous le titre — ce qu'on doit faire et ce
  /// qu'on a fait, d'un coup d'œil. Le « fait » (temps loggué du jour, toutes
  /// sessions) n'apparaît que pour aujourd'hui — demain n'a pas de réel.
  Widget _daySummary(ColorScheme cs, List<ScheduleBlock> visible) {
    // La nuit ne compte pas : elle gonflait les heures prévues et ne se règle que le lendemain.
    final acts = {for (final a in widget.logic.state.activities) a.id: a};
    final real = visible.where((b) => !b.isPrep && !isSleepBlock(b, acts)).toList();
    if (real.isEmpty) return const SizedBox.shrink();
    final plannedMin = real.fold<int>(0, (s, b) => s + b.durationMin);
    final doneCount = real.where((b) => b.status == 'done').length;
    final parts = <InlineSpan>[
      TextSpan(text: '${fmtMin(plannedMin)} prévu'),
    ];
    if (_isToday) {
      final now = DateTime.now();
      final dayStart = livedDayStart(now, widget.logic.dayStartMin);
      final loggedMin = widget.logic.state.sessions.where((s) => !s.deleted && !isSleepName(acts[s.activityId]?.name)).fold<Duration>(Duration.zero, (sum, s) {
        final from = s.startAt.isBefore(dayStart) ? dayStart : s.startAt;
        final to = s.endAt ?? now;
        return to.isAfter(from) ? sum + to.difference(from) : sum;
      }).inMinutes;
      parts.add(TextSpan(text: '  ·  '));
      parts.add(TextSpan(
        text: '${fmtMin(loggedMin)} fait',
        style: TextStyle(
            color: cs.primary.withOpacity(.9), fontWeight: FontWeight.w700),
      ));
    }
    parts.add(TextSpan(text: '  ·  $doneCount/${real.length} ✓'));
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text.rich(
        TextSpan(children: parts),
        style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: cs.onSurface.withOpacity(.5)),
      ),
    );
  }

  /// Le trait rouge « maintenant » — pastille heure + ligne, comme Calendar.
  Widget _nowLine(DateTime now) {
    const red = Color(0xFFE53935);
    final hm =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 2),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: red,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(hm,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800)),
        ),
        Expanded(
          child: Container(
            height: 2,
            margin: const EdgeInsets.only(left: 6),
            decoration: BoxDecoration(
              color: red,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildBlock(BuildContext context, ColorScheme cs, ScheduleBlock block,
      {required Key key, bool nowInside = false}) {
    if (block.isPrep) return _buildPrepBlock(context, cs, block, key: key);
    return Dismissible(
      key: key,
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 2),
        decoration: BoxDecoration(
          color: cs.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete_outline, color: cs.onErrorContainer, size: 20),
      ),
      confirmDismiss: (_) async {
        await _removeBlock(block);
        return false;
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        // « Une liste, un seul bloc ouvert » (2026-10) : tap = le bloc s'ouvre à
        // sa place en carte (MAINTENANT reste la ligne ouverte par défaut en
        // tête) ; la fiche de la source passe en lien « Détail ». Appui long :
        // ajuster le bloc — heure et durée se changent SANS pénalité.
        child: block.kind == 'session'
            ? GestureDetector(onTap: () => _openSessionBlock(context, block), child: _blockLine(context, cs, block, nowInside: nowInside))
            : dragRow(block, open: _openItem.isOpen(block.id, null), MomentItem(
                key: _openItem.keyFor(block.id),
                padding: EdgeInsets.zero,
                open: _openItem.isOpen(block.id, null),
                collapsed: _blockLine(context, cs, block, nowInside: nowInside),
                expanded: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: _blockCard(context, cs, block)),
                onToggle: () => openRow(block),
                // Avec la réserve, l'appui long tient le bloc : l'ajustement est dans le bloc ouvert.
                onLongPress: !canDrag && block.status == 'pending' && !block.isPrep ? () => _showAdjustSheet(context, block) : null,
              )),
      ),
    );
  }

  final _openItem = OpenItem();

  /// Bloc session de définition (onboarding 18b) → lance la session ; bloc
  /// « nommer mes domaines » (21a) → sheet de nommage in-place.
  void _openSessionBlock(BuildContext context, ScheduleBlock block) {
    if (block.domainId != null) {
      Domain? d;
      for (final x in widget.logic.state.domains) {
        if (x.id == block.domainId && !x.deleted) d = x;
      }
      if (d != null) {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => DomainSessionScreen(logic: widget.logic, domainName: d!.name),
        ));
      }
    } else {
      showDomainNamingSheet(context, logic: widget.logic);
    }
  }

  /// Fiche de la source (tâche / activité), sinon la feuille du bloc.
  void _openDetail(BuildContext context, ColorScheme cs, ScheduleBlock block) {
    final hasSource = block.projectId != null || block.activityId != null || block.timeBlock != null;
    if (hasSource && widget.onOpenSource != null) {
      widget.onOpenSource!(block);
    } else {
      _showEditSheet(context, cs, block);
    }
  }

  static String _launchLabel(ScheduleBlock b, bool current) => switch (b.timeBlock) {
        'deep' => 'Lancer l’offensive',
        'small' => 'Lancer la guérilla',
        'morning' => 'Lancer le Sniper',
        'leisure' => 'Me détendre',
        _ => current ? 'Lancer' : 'Commencer',
      };

  bool _smallStep(ScheduleBlock b) =>
      b.timeBlock == null &&
      widget.onLaunchTimed != null &&
      widget.logic.mode == DayMode.low &&
      !isBasicNeedBlock(b, {for (final a in widget.logic.state.activities) a.id: a});

  /// Le bouton du bloc en cours, sans l'ouvrir : le lancer, ou arrêter SON chrono.
  /// (Bloc de temps : tout chrono y compte, le bouton lance toujours son mode.)
  Widget _currentButton(ScheduleBlock block, Color color) {
    final run = widget.logic.state.sessions.where((s) => s.endAt == null && !s.deleted).lastOrNull;
    final stop = run != null && widget.onStop != null && block.timeBlock == null && widget.logic.sessionOnBlock(run, block);
    final small = !stop && _smallStep(block);
    final bg = stop ? const Color(0xFFE5484D) : color;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: SizedBox(
        width: double.infinity,
        height: 44,
        child: FilledButton.icon(
          key: ValueKey(stop ? 'block-stop' : 'block-launch'),
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: ThemeData.estimateBrightnessForColor(bg) == Brightness.dark ? Colors.white : const Color(0xFF10201A),
            textStyle: TextStyle(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w700),
          ),
          icon: Icon(stop ? Icons.stop_rounded : (small ? Icons.timer_outlined : Icons.play_arrow_rounded), size: 20),
          label: Text(stop
              ? 'Arrêter · ${fmtMin(DateTime.now().difference(run.startAt).inMinutes)}'
              : (small ? '10 min, malgré tout' : _launchLabel(block, true))),
          onPressed: () {
            HapticFeedback.lightImpact();
            if (stop) {
              widget.onStop!();
            } else if (small) {
              widget.onLaunchTimed!(block, 10);
            } else {
              widget.onLaunch!(block);
            }
          },
        ),
      ),
    );
  }

  /// Bloc ouvert = carte du bloc (grammaire de Projets) : créneau, « Projet ›
  /// Tâche », l'action visée et ses étapes, UN bouton (Lancer / Fait /
  /// Rouvrir), liens Détail · Autres (modifier, ajuster, pas disponible, supprimer).
  Widget _blockCard(BuildContext context, ColorScheme cs, ScheduleBlock block) {
    final isDone = block.status == 'done';
    final now = DateTime.now();
    final nowMin = livedNowMin(now, widget.logic.dayStartMin);
    final startMin = blockStartMin(block);
    final endMin = startMin + block.durationMin;
    String clock(int m) => '${((m ~/ 60) % 24).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    final current = _isToday && block.status == 'pending' && startMin <= nowMin && nowMin < endMin;
    final past = _isToday && endMin <= nowMin;
    final pt = _taskOf(block);
    final focusAction = pt == null ? null : blockWork(pt.$2, block.actionId).focus;
    final activity = block.activityId == null ? null : widget.logic.state.activities.where((a) => a.id == block.activityId).firstOrNull;
    final ctx = pt != null
        ? '${pt.$1.title} › ${pt.$2.title}'
        : activity?.name;
    final title = focusAction?.title ?? block.title;
    final nextStep = focusAction == null ? null : nextChecklistItem(focusAction);
    final steps = focusAction != null && focusAction.checklist.isNotEmpty;
    final launchable = widget.onLaunch != null && !isDone && (block.projectId != null || block.activityId != null || block.timeBlock != null);
    // Flemme (maquette « Malgré tout ») : le petit pas d'abord, « Tout le bloc » à côté.
    // Les deux comptent : c'est démarrer, 10 min, qui fait la victoire.
    final smallStep = launchable && _smallStep(block);
    final accent = isDone ? kPalierGreen : (_colorOf(block, cs));
    final pill = isDone
        ? 'fait'
        : current
            ? 'en cours · reste ${endMin - nowMin} min'
            : past
                ? 'passé'
                : 'à ${clock(startMin)}';
    return MomentCard(
      accent: accent,
      eyebrow: isDone ? 'BLOC FAIT' : (current ? 'BLOC EN COURS' : 'BLOC'),
      pill: pill,
      ring: isDone ? 1 : (current ? ((nowMin - startMin) / block.durationMin).clamp(0.0, 1.0) : 0),
      ringColor: accent,
      ringBig: fmtMin(block.durationMin),
      ringSmall: isDone ? 'FAIT' : 'PRÉVU',
      context_: ctx,
      contextIcon: pt != null ? Icons.account_tree_outlined : (activity != null ? Icons.bolt_outlined : null),
      title: title,
      sub: '${clock(startMin)} → ${clock(endMin)}${nextStep != null ? ' · étape : ${nextStep.title}' : (focusAction != null && title != block.title ? ' · ${block.title}' : '')}',
      visual: steps
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              StepDots(done: focusAction.checklist.where((c) => c.done).length, total: focusAction.checklist.length, allDone: focusAction.done, size: 12),
              MomentLegend(nextStep == null ? 'Toutes les étapes sont faites' : 'Étape en cours : ${nextStep.title}',
                  right: '${focusAction.checklist.where((c) => c.done).length} / ${focusAction.checklist.length}'),
            ])
          : null,
      primaryLabel: isDone
          ? 'Rouvrir'
          : (smallStep
              ? '10 min, malgré tout'
              : (launchable ? _launchLabel(block, current) : 'Fait')),
      primaryIcon: isDone ? Icons.undo_rounded : (smallStep ? Icons.timer_outlined : (launchable ? Icons.play_arrow_rounded : Icons.check_rounded)),
      chainLabel: smallStep ? 'Tout le bloc · ${fmtMin(block.durationMin)}' : null,
      chainIcon: smallStep ? Icons.play_arrow_rounded : null,
      onChain: smallStep
          ? () {
              HapticFeedback.lightImpact();
              widget.onLaunch!(block);
            }
          : null,
      onPrimary: isDone
          ? () => _toggleDone(block)
          : smallStep
              ? () {
                  HapticFeedback.lightImpact();
                  widget.onLaunchTimed!(block, 10);
                }
          : launchable
              ? () {
                  HapticFeedback.lightImpact();
                  widget.onLaunch!(block);
                }
              : () => _toggleDone(block),
      ficheLabel: 'Détail',
      ficheIcon: Icons.description_outlined,
      onFiche: () => _openDetail(context, cs, block),
      moreTitle: block.title,
      moreActions: [
        if (!isDone && launchable) MomentAction('Fait', icon: Icons.check_circle_outline, hint: 'marquer le bloc fait', onTap: () => _toggleDone(block)),
        MomentAction('Modifier le bloc', icon: Icons.edit_outlined, onTap: () => _showEditSheet(context, cs, block)),
        if (block.status == 'pending' && !block.isPrep)
          MomentAction('Ajuster l\'heure ou la durée', icon: Icons.schedule_rounded, onTap: () => _showAdjustSheet(context, block)),
        MomentAction('Retirer', icon: Icons.remove_circle_outline, hint: 'déplacer, lâcher ou empêché', destructive: true, onTap: () => _removeBlock(block)),
      ],
    );
  }

  Widget _blockLine(BuildContext context, ColorScheme cs, ScheduleBlock block, {bool nowInside = false}) {
    final isDone = block.status == 'done';
    final dark = cs.brightness == Brightness.dark;
    final color = _colorOf(block, cs);
    final primary = dark ? kBPrimary : cs.primary;
    final muted = dark ? kBText3 : cs.onSurface.withOpacity(.6);
    final hourColor = dark ? kBText4 : cs.onSurface.withOpacity(.45);
    final now = DateTime.now();
    final nowMin = livedNowMin(now, widget.logic.dayStartMin);
    final startMin = blockStartMin(block);
    final current = _isToday && block.status == 'pending' && startMin <= nowMin && nowMin < startMin + block.durationMin;
    final int loggedMin;
    if (_isToday) {
      final dayStart = livedDayStart(now, widget.logic.dayStartMin);
      final w = blockLogWindow(block, _schedule?.blocks ?? const []);
      loggedMin = _loggedMinFor(block, dayStart.add(Duration(minutes: w.start)), dayStart.add(Duration(minutes: w.end)));
    } else {
      loggedMin = 0;
    }
    final canLaunch = widget.onLaunch != null && !isDone && (block.projectId != null || block.activityId != null || block.timeBlock != null);
    final launchable = canLaunch && !current;
    final blockCtx = widget.logic.contextOfBlock(block);
    return Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: BoxDecoration(
              color: current ? (dark ? kBActive : cs.primaryContainer.withOpacity(.35)) : null,
              borderRadius: BorderRadius.circular(12),
              // F1 : bordure rouge sombre quand le trait « maintenant » est dedans.
              border: nowInside
                  ? Border.all(color: const Color(0xFF7A3A36))
                  : current
                      ? Border.all(color: primary.withOpacity(.35))
                      : null,
            ),
            // Disposition « B » (choix user 2026-10-01) : ligne 1 = début → fin
            // (+ en cours) à gauche, méta (durée · fait · contexte) à droite ;
            // ligne 2 = coche, pastille, titre sur TOUTE la largeur, ▶.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                  Text(
                    '${hourChanged(block) ? _clockOfMin(startShown(block)) : block.startTime} → ${_clockOfMin(startShown(block) + durShown(block))}'
                    '${nowInside && block.durationMin < 10 ? ' · reste ${startMin + block.durationMin - nowMin} min' : current ? ' · en cours' : ''}',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: hourChanged(block) ? (dark ? kChangedHour : const Color(0xFF9A6A00)) : current ? primary : hourColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: fmtMin(durShown(block))),
                        // Réel attribuable au bloc (action → tâche → activité).
                        if (loggedMin > 0)
                          TextSpan(
                              text: ' · ${fmtMin(loggedMin)} fait',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: primary.withOpacity(isDone ? .5 : .9))),
                        // Contexte GTD de l'action visée (@ordinateur…).
                        if (blockCtx != null)
                          TextSpan(
                              text: ' · $blockCtx',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: isDone ? muted : primary.withOpacity(.75))),
                        if (block.carriedFromDate != null && !isDone)
                          TextSpan(
                              text: ' · reporté d\'hier',
                              style: TextStyle(
                                  fontStyle: FontStyle.italic,
                                  color: cs.tertiary.withOpacity(.9))),
                      ]),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: muted,
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 4),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Coche 24 px. Le bloc en cours garde une vraie coche (cerclée
                  // de la couleur primaire) : un point seul ne se lisait pas
                  // comme « à cocher » et cachait la feuille de la tâche.
                  ownFinger(GestureDetector(
                    onTap: () => _toggleDone(block),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: Center(
                          child: current && !isDone
                              ? Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: primary.withOpacity(.12),
                                    border: Border.all(color: primary, width: 2),
                                  ))
                              : AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isDone ? color : Colors.transparent,
                                    border: isDone
                                        ? null
                                        : Border.all(
                                            color: cs.onSurface.withOpacity(.25), width: 1.5),
                                  ),
                                  child: isDone
                                      ? Icon(Icons.check, size: 14, color: cs.surface)
                                      : null,
                                ),
                        ),
                      ),
                    ),
                  )),
                  // Pastille catégorie 8 px
                  Padding(
                    padding: const EdgeInsets.only(top: 8, right: 10),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                          color: isDone ? color.withOpacity(.35) : color,
                          borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  // Titre : toute la largeur restante, 2 lignes ; un bloc fait
                  // porte le chip « malgré tout » / « à fond » du mode d'alors.
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Flexible(
                          child: Text(
                            block.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: current ? FontWeight.w600 : FontWeight.w500,
                              height: 1.3,
                              color: isDone ? muted : cs.onSurface,
                              decoration: isDone ? TextDecoration.lineThrough : null,
                              decorationColor: muted,
                            ),
                          ),
                        ),
                        if (isDone && modeChipFor(context, widget.logic, block.doneAt) != null) ...[
                          const SizedBox(width: 6),
                          Padding(padding: const EdgeInsets.only(top: 2), child: modeChipFor(context, widget.logic, block.doneAt)!),
                        ],
                      ]),
                    ),
                  ),
                  // ▶ lancer (chrono + focus tâche) — le bloc en cours a son
                  // grand bouton dessous (`_currentButton`).
                  if (launchable)
                    ownFinger(GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        widget.onLaunch!(block);
                      },
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Icon(Icons.play_circle_outline, size: 20, color: color),
                      ),
                    )),
                ]),
                if (block.status == 'pending' && !block.noAutoWin && _suggested.containsKey(block.id))
                  ownFinger(_suggestRow(cs, block, _suggested[block.id]!)),
                if (canLaunch && current) ownFinger(_currentButton(block, color)),
                if (nowInside) _nowZone(context, cs, block, now, startMin),
              ],
            ),
          );
  }

  /// F1 — zone du trait « maintenant » DANS le bloc en cours (~30 px sous le
  /// texte, 16 px si le bloc fait moins de 10 min). Le trait (pastille HH:mm
  /// + ligne 3 px) descend de 0 à 100 % du créneau ; sous lui, « ce qui
  /// reste » en rouge très léger ; à sa droite, le badge « reste N min ».
  /// Position animée sur 300 ms (0 si « réduire les animations »).
  Widget _nowZone(BuildContext context, ColorScheme cs, ScheduleBlock block, DateTime now,
      int startMin) {
    const red = Color(0xFFE53935);
    const redSoft = Color(0x1FE53935);
    final total = block.durationMin;
    final nowMin = livedNowMin(now, widget.logic.dayStartMin);
    final elapsed = (nowMin - startMin).clamp(0, total);
    final frac = total <= 0 ? 0.0 : elapsed / total;
    final remaining = total - elapsed;
    final short = total < 10;
    final zoneH = short ? 16.0 : 30.0;
    const lineH = 3.0;
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final dur = reduce ? Duration.zero : const Duration(milliseconds: 300);
    final hm =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final y = frac * (zoneH - lineH);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: SizedBox(
        height: zoneH,
        child: Stack(clipBehavior: Clip.none, children: [
          // Ce qui reste : du trait au bas de la zone.
          AnimatedPositioned(
            duration: dur,
            curve: Curves.easeOut,
            left: -4,
            right: -4,
            top: y,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: redSoft,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
              ),
            ),
          ),
          // Le trait : pastille calée au bord gauche, ligne, badge « reste ».
          AnimatedPositioned(
            duration: dur,
            curve: Curves.easeOut,
            left: 0,
            right: 0,
            top: y - 9 + lineH / 2,
            height: 18,
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: red, borderRadius: BorderRadius.circular(999)),
                child: Text(hm,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
              Expanded(
                child: Container(
                  height: lineH,
                  margin: const EdgeInsets.only(left: 6, right: 6),
                  decoration:
                      BoxDecoration(color: red, borderRadius: BorderRadius.circular(1.5)),
                ),
              ),
              if (!short)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: red.withOpacity(.7)),
                  ),
                  child: Text('reste ${fmtMin(remaining)}',
                      style: const TextStyle(
                          color: red, fontSize: 10.5, fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  String _clockOfMin(int min) {
    final m = min % (24 * 60); // un bloc qui passe minuit finit à 06:00, pas à 23:59
    return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  }

  /// Bloc de préparation la veille (kind:"prep") : rangée compacte, icône sac,
  /// libellé + « pour demain », checkbox en un tap. Swipe = supprimer (comme les
  /// autres blocs). « Demain se gagne ce soir. »
  Widget _buildPrepBlock(BuildContext context, ColorScheme cs, ScheduleBlock block,
      {required Key key}) {
    final isDone = block.status == 'done';
    final color = cs.tertiary;
    return Dismissible(
      key: key,
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: cs.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete_outline, color: cs.onErrorContainer, size: 20),
      ),
      confirmDismiss: (_) async {
        await _removeBlock(block);
        return false;
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: GestureDetector(
          onTap: () => _showEditSheet(context, cs, block),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: color.withOpacity(.06),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color.withOpacity(.18)),
            ),
            child: Row(
              children: [
                Icon(Icons.backpack_outlined,
                    size: 16,
                    color: isDone ? color.withOpacity(.35) : color.withOpacity(.85)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        block.title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDone ? cs.onSurface.withOpacity(.35) : cs.onSurface,
                          decoration: isDone ? TextDecoration.lineThrough : null,
                          decorationColor: cs.onSurface.withOpacity(.3),
                        ),
                      ),
                      Text(
                        '${block.startTime} · ${_prepForLabel(block)}',
                        style: TextStyle(
                            fontSize: 10.5,
                            color: cs.onSurface.withOpacity(isDone ? .3 : .45)),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => _toggleDone(block),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 4, 2, 4),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDone ? color : Colors.transparent,
                        border: isDone
                            ? null
                            : Border.all(
                                color: cs.onSurface.withOpacity(.2), width: 1.5),
                      ),
                      child: isDone
                          ? Icon(Icons.check, size: 14, color: cs.surface)
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// « pour demain » si prepForDate = lendemain de la date du programme, sinon
  /// « pour le JJ/MM ».
  String _prepForLabel(ScheduleBlock block) {
    final pd = block.prepForDate;
    if (pd == null || pd.length < 10) return 'pour demain';
    final base = _blockDay();
    final tomorrow = base.add(const Duration(days: 1));
    final tStr =
        '${tomorrow.year}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';
    if (pd == tStr) return 'pour demain';
    return 'pour le ${pd.substring(8, 10)}/${pd.substring(5, 7)}';
  }

  Widget _buildEmptyState(ColorScheme cs) {
    // Sans compte Firebase, le flux est vide (pas « pas de programme ») : le
    // programme ne vit que dans le cloud — dire la vraie cause (constaté :
    // session Apple expirée, l'utilisateur a cherché un bug d'affichage).
    final offline = widget.io == null && _sync.uid == null;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: offline ? null : () => _addManualBlock(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withOpacity(.4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: offline ? cs.error.withOpacity(.35) : cs.outline.withOpacity(.12)),
        ),
        child: Row(
          children: [
            Icon(offline ? Icons.cloud_off_outlined : Icons.today_outlined,
                size: 20,
                color: offline ? cs.error.withOpacity(.8) : cs.onSurface.withOpacity(.3)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                offline
                    ? 'Non connecté — ton programme vit dans le cloud.\nReconnecte-toi (menu ⋯ → Paramètres) pour le retrouver.'
                    : widget.emptyText ??
                        'Pas de programme pour aujourd\'hui.\nTouche pour ajouter un bloc, ou dis à Claude ce que tu veux faire.',
                style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurface.withOpacity(.4),
                    height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Appui long : ajuster le bloc. Heure et durée = flexibilité libre, rien
  /// n'est compté ; reporter au lendemain = la date change, c'est un report
  /// (assumé, tracké — le bloc revient reproposé dans la proposition).
  void _showAdjustSheet(BuildContext context, ScheduleBlock block) {
    final cs = Theme.of(context).colorScheme;
    Widget row(IconData icon, String title, String sub, VoidCallback onTap,
            {Color? color}) =>
        ListTile(
          leading: Icon(icon, size: 20, color: color ?? cs.primary),
          title: Text(title,
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
          subtitle: Text(sub,
              style: TextStyle(
                  fontSize: 12, color: cs.onSurface.withOpacity(.55))),
          onTap: onTap,
        );
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sctx) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('« ${block.title} » — ${block.startTime.replaceFirst(':', ' h ')} · ${block.durationMin} min',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
            ),
            row(Icons.schedule, 'Changer l\'heure',
                'créneau libre réel — sans pénalité, rien n\'est compté', () {
              Navigator.pop(sctx);
              showMoveBlockSheet(context,
                  logic: widget.logic, block: block, date: _docOf(block));
            }),
            row(Icons.timelapse, 'Changer la durée',
                '${block.durationMin} min actuellement — sans pénalité', () {
              Navigator.pop(sctx);
              _askDuration(context, block);
            }),
            if (canCancelBlock(block))
              row(Icons.remove_circle_outline, 'Retirer le bloc',
                  'le déplacer, le lâcher, ou empêché', () async {
                Navigator.pop(sctx);
                await _removeBlock(block);
              }, color: cs.error),
            row(Icons.redo_rounded, 'Reporter au lendemain',
                'le bloc est posé demain, à la même heure si elle est libre',
                () async {
              Navigator.pop(sctx);
              // Report EFFECTIF : copie dans le doc de demain (décision
              // explicite ≠ simple oubli), puis annotation sur l'original.
              final placed = await _sync.reportBlockToTomorrow(_docOf(block), block);
              await _sync.updateBlockStatus(_docOf(block), block.id, 'skipped');
              await _sync.updateBlockSkipReason(_docOf(block), block.id, 'reporte');
              // Défi reporté → l'alarme du jour n'a plus lieu d'être.
              await cancelChallengeNotifications(block);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
                  content: Text(carryMessage([placed])),
                  duration: const Duration(seconds: 3),
                  behavior: SnackBarBehavior.floating,
                ));
              }
            }, color: cs.tertiary),
          ],
        ),
      ),
    );
  }

  /// « Pas disponible » : le bloc sort du programme (compteur de pied « 1 annulé »),
  /// sans report ni déplacement. « Annuler » 5 s le remet tel quel.
  Future<void> _cancelBlock(ScheduleBlock block) async {
    await _sync.setBlockCancelled(_docOf(block), block.id, true);
    if (block.challenge) await cancelChallengeNotifications(block);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showClosingSnackBar(SnackBar(
        content: Text('« ${block.title} » empêché · ne compte pas'),
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Annuler',
          onPressed: () => _sync.setBlockCancelled(_docOf(block), block.id, false),
        ),
      ));
  }

  /// Durées proposées en un tap — la modification est libre, aucun fait de
  /// report n'est posé.
  void _askDuration(BuildContext context, ScheduleBlock block) {
    const durations = [1, 2, 5, 10, 15, 25, 30, 45, 60, 90, 120];
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sctx) {
        final cs = Theme.of(sctx).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Durée de « ${block.title} »',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final d in durations)
                    ChoiceChip(
                      label: Text('$d min'),
                      selected: block.durationMin == d,
                      labelStyle: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: block.durationMin == d ? cs.surface : null),
                      selectedColor: cs.primary,
                      onSelected: (_) async {
                        Navigator.pop(sctx);
                        block.durationMin = d;
                        await _saveBlock(block);
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _showEditSheet(BuildContext context, ColorScheme cs, ScheduleBlock block) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _BlockEditSheet(
          block: block,
          onSave: _saveBlock,
          activities: widget.logic.state.activeActivities.where((a) => !a.isHabit && a.role != ActivityRole.shopping).toList(),
          projects: widget.logic.currentProjects,
          domains: widget.logic.state.activeDomains),
    );
  }

  /// Suggestions d'association à la frappe (titre du bloc) : routines,
  /// activités-temps, actions propres, actions de tâches Gantt — un tap
  /// associe le bloc à la bonne source (chrono ciblé, coche liée).
  List<BlockSuggestion> _buildSuggestions() {
    final logic = widget.logic;
    final out = <BlockSuggestion>[];
    for (final a in logic.state.activeActivities) {
      if (a.isHabit) {
        out.add(BlockSuggestion(
            title: a.name,
            kindLabel: 'routine',
            category: 'routine',
            activityId: a.id));
      } else {
        if (a.role != ActivityRole.shopping) {
          out.add(BlockSuggestion(
              title: a.name,
              kindLabel: 'activité',
              category: 'personal',
              activityId: a.id));
        }
        for (final act in a.ownActions.where((x) => !x.done)) {
          out.add(BlockSuggestion(
              title: act.title,
              kindLabel: 'action · ${a.name}',
              category: 'personal',
              activityId: a.id,
              actionId: act.id));
        }
      }
    }
    for (final p in logic.currentProjects) {
      if (p.status != 'active') continue;
      for (final t in p.tasks) {
        if (t.status == 'done' || t.status == 'skipped') continue;
        for (final act in t.actions.where((x) => !x.done)) {
          out.add(BlockSuggestion(
              title: act.title,
              kindLabel: 'action · ${p.title}',
              category: 'project',
              activityId: act.linkedActivityId,
              projectId: p.id,
              taskId: t.id,
              actionId: act.id));
        }
      }
    }
    return out;
  }

  /// Ajout manuel d'un bloc perso : ouvre la sheet d'édition vierge, puis
  /// pose le bloc dans le programme du jour (crée le doc au besoin).
  /// [slot] = un trou de la liste : le bloc commence au début du trou et y tient.
  void _addManualBlock(BuildContext context, {({int start, int end})? slot}) {
    final now = TimeOfDay.now();
    final draft = ScheduleBlock(
      startTime: slot != null
          ? _clockOfMin(slot.start)
          : '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      durationMin: slot != null ? (slot.end - slot.start).clamp(5, 60) : 30,
      title: '',
      category: 'personal',
    );
    // Activités-temps triées par usage sur 14 jours : les premières chips
    // sont celles qu'on bloque vraiment, le reste derrière « Toutes ».
    final since = DateTime.now().subtract(const Duration(days: 14));
    final usage = <String, int>{};
    for (final se in widget.logic.state.sessions) {
      if (se.deleted || se.startAt.isBefore(since)) continue;
      usage[se.activityId] = (usage[se.activityId] ?? 0) + se.duration.inMinutes;
    }
    final acts = widget.logic.state.activeActivities
        .where((a) => !a.isHabit && a.role != ActivityRole.shopping)
        .toList()
      ..sort((a, b) {
        final d = (usage[b.id] ?? 0).compareTo(usage[a.id] ?? 0);
        return d != 0 ? d : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _BlockEditSheet(
        block: draft,
        isNew: true,
        slotMin: slot == null ? null : slot.end - slot.start,
        activities: acts,
        projects: widget.logic.currentProjects,
        domains: widget.logic.state.activeDomains,
        suggestions: _buildSuggestions(),
        onSave: (b) => _sync.addScheduleBlock(
            slot != null
                ? (slot.start >= 24 * 60 ? nextYmd(widget.date) : widget.date)
                : docForNewBlock(widget.date, DateTime.now(), widget.logic.dayStartMin),
            b),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  /// Couleur du domaine, comme partout ailleurs ; sans domaine, la catégorie.
  Color _colorOf(ScheduleBlock b, ColorScheme cs) => b.challenge
      ? const Color(0xFFB8860B)
      : blockDomainColor(b, activities: widget.logic.state.activities, projects: widget.logic.currentProjects, domains: widget.logic.state.activeDomains) ??
          _categoryColor(b.category, cs);

  Color _categoryColor(String category, ColorScheme cs) => switch (category) {
        'project' => cs.primary,
        'routine' => const Color(0xFF1a9e6e),
        'personal' => cs.secondary,
        'break' => cs.outline,
        _ => cs.tertiary,
      };

}

// ── Suggestion d'association d'un bloc ────────────────────────────────────────

/// Source associable à un bloc (routine, activité-temps, action propre,
/// action de tâche Gantt) — proposée à la frappe du titre, un tap = lié.
class BlockSuggestion {
  final String title;
  final String kindLabel; // 'routine' | 'activité' | 'action · <porteur>'
  final String category;
  final String? activityId;
  final String? projectId;
  final String? taskId;
  final String? actionId;

  const BlockSuggestion({
    required this.title,
    required this.kindLabel,
    required this.category,
    this.activityId,
    this.projectId,
    this.taskId,
    this.actionId,
  });
}

// ── Sheet d'édition d'un bloc ─────────────────────────────────────────────────

class _BlockEditSheet extends StatefulWidget {
  final ScheduleBlock block;
  final Future<void> Function(ScheduleBlock) onSave;
  final bool isNew;
  /// Création dans un trou : la durée par défaut n'en déborde pas.
  final int? slotMin;
  // Activités « temps » proposables pour lier le bloc (création seulement).
  final List<Activity> activities;
  // Suggestions à la frappe (routines, activités, actions) — un tap associe.
  final List<BlockSuggestion> suggestions;
  final List<Domain> domains;
  /// Projets pour viser un Deep work (« Deep work sur… », 2026-11-03).
  final List<Project> projects;

  const _BlockEditSheet(
      {required this.block,
      required this.onSave,
      this.isNew = false,
      this.slotMin,
      this.activities = const [],
      this.suggestions = const [],
      this.domains = const [],
      this.projects = const []});

  @override
  State<_BlockEditSheet> createState() => _BlockEditSheetState();
}

class _BlockEditSheetState extends State<_BlockEditSheet> {
  late final TextEditingController _titleCtrl;
  late String _startTime;
  late int _durationMin;
  late String _category;
  late String? _activityId;
  // Association posée par une suggestion (action Gantt/propre) — un tap.
  String? _projectId;
  String? _taskId;
  String? _actionId;
  String? _linkedLabel; // libellé de la source liée (chip), null = pas de lien
  bool _saving = false;
  bool _allActivities = false;
  // Activité posée par une chip : le titre est libre, la frappe ne délie pas
  // (contrairement à une suggestion, dont le texte EST le lien).
  bool _activityPicked = false;
  /// Bloc de TEMPS choisi (deep · small · buffer), sinon null.
  late String? _timeBlock = widget.block.timeBlock;
  static const _kActivityChips = 8;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.block.title);
    _startTime = widget.block.startTime;
    _durationMin = widget.block.durationMin;
    _category = widget.block.category;
    _activityId = widget.block.activityId;
    _projectId = widget.block.projectId;
    _taskId = widget.block.taskId;
    _actionId = widget.block.actionId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _applySuggestion(BlockSuggestion s) {
    setState(() {
      _titleCtrl.text = s.title;
      _category = s.category;
      _activityId = s.activityId;
      _projectId = s.projectId;
      _taskId = s.taskId;
      _actionId = s.actionId;
      _linkedLabel = s.kindLabel;
      _activityPicked = false;
      _timeBlock = null;
    });
  }

  void _pickActivity(Activity a) {
    setState(() {
      _titleCtrl.text = a.name;
      _category = 'personal';
      _activityId = a.id;
      _projectId = null;
      _taskId = null;
      _actionId = null;
      _linkedLabel = 'activité · ${a.name}';
      _activityPicked = true;
      _timeBlock = null;
    });
  }

  /// Bloc de temps en un tap : titre, durée par défaut, aucune source.
  void _pickTimeBlock(String kind) {
    setState(() {
      _timeBlock = kind;
      _titleCtrl.text = kTimeBlockLabels[kind]!;
      _category = timeBlockCategory(kind);
      if (widget.isNew) _durationMin = min(timeBlockDefaultMin(kind), widget.slotMin ?? 24 * 60);
      _activityId = null;
      _projectId = null;
      _taskId = null;
      _actionId = null;
      _linkedLabel = null;
      _activityPicked = false;
    });
  }

  /// Deep work VISÉ (2026-11-03, décision user) : le type reste Deep work
  /// (Offensive au ▶, tout chrono du créneau compte), la cible dit sur quoi.
  bool get _deepTargeted => _timeBlock == 'deep' && (_projectId != null || _activityId != null);

  void _setDeepTarget({Project? project, Activity? activity}) {
    setState(() {
      _projectId = project?.id;
      _activityId = project == null ? activity?.id : null;
      _taskId = null;
      _actionId = null;
      _linkedLabel = null;
      _activityPicked = false;
      final name = project?.title ?? activity?.name;
      _titleCtrl.text = name == null ? kTimeBlockLabels['deep']! : deepWorkTitle(name);
    });
  }

  Future<void> _pickDeepProject() async {
    final fronts = offensiveFronts(widget.projects, DateTime.now());
    final picked = await showModalBottomSheet<Project>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .7),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Deep work sur quel projet ?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            if (fronts.isEmpty) const Text('Aucun projet n’a d’action prête.'),
            for (final f in fronts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(f.project.title, maxLines: 2),
                subtitle: Text(frontLine(f)),
                trailing: f.project.id == _projectId ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, f.project),
              ),
          ]),
        ),
      ),
    );
    if (picked != null) _setDeepTarget(project: picked);
  }

  Future<void> _pickDeepActivity() async {
    final id = await showActivityPicker(context,
        activities: widget.activities, domains: widget.domains, title: 'Deep work sur quelle activité ?', selectedId: _activityId);
    final a = widget.activities.where((x) => x.id == id).firstOrNull;
    if (a != null) _setDeepTarget(activity: a);
  }

  Widget _deepTargetRow(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface.withOpacity(.55);
    final project = widget.projects.where((p) => p.id == _projectId).firstOrNull;
    final activity = widget.activities.where((a) => a.id == _activityId).firstOrNull;
    final name = project?.title ?? activity?.name;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Sur :', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: muted)),
        if (name != null)
          InputChip(
            label: Text(name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            avatar: Icon(project != null ? Icons.rocket_launch_outlined : Icons.timer_outlined, size: 15),
            visualDensity: VisualDensity.compact,
            onDeleted: () => _setDeepTarget(),
          )
        else
          Text('n’importe quoi', style: TextStyle(fontSize: 12.5, color: muted)),
        ActionChip(label: const Text('Un projet…', style: TextStyle(fontSize: 12.5)), visualDensity: VisualDensity.compact, onPressed: _pickDeepProject),
        if (widget.activities.isNotEmpty)
          ActionChip(label: const Text('Une activité…', style: TextStyle(fontSize: 12.5)), visualDensity: VisualDensity.compact, onPressed: _pickDeepActivity),
      ]),
    );
  }

  void _clearLink() {
    setState(() {
      _timeBlock = null;
      _activityPicked = false;
      _linkedLabel = null;
      _activityId = null;
      _projectId = null;
      _taskId = null;
      _actionId = null;
    });
  }

  List<BlockSuggestion> get _matches {
    if (!widget.isNew || _linkedLabel != null || _deepTargeted) return const [];
    final q = foldName(_titleCtrl.text.trim());
    if (q.length < 2) return const [];
    return widget.suggestions
        .where((s) => foldName(s.title).contains(q))
        .take(5)
        .toList();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    setState(() => _saving = true);
    await widget.onSave(editedBlock(
      widget.block,
      startTime: _startTime,
      durationMin: _durationMin,
      title: title,
      category: _category,
      projectId: _projectId,
      taskId: _taskId,
      activityId: _activityId,
      actionId: _actionId,
      timeBlock: _timeBlock == 'deep' || (_timeBlock != null && _activityId == null && _projectId == null) ? _timeBlock : null,
    ));
    if (mounted) Navigator.pop(context);
  }

  Widget _activityChip(Activity a) => ChoiceChip(
        avatar: Icon(Icons.circle, size: 9, color: domainColor(a.domainId, widget.domains)),
        label: Text(a.name, style: const TextStyle(fontSize: 12.5)),
        selected: _activityId == a.id && _projectId == null && _actionId == null,
        visualDensity: VisualDensity.compact,
        onSelected: (v) => v ? _pickActivity(a) : _clearLink(),
      );

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final canSave = !_saving && _titleCtrl.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * .9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.isNew ? 'Nouveau bloc' : 'Modifier le bloc',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
          // ── Bloc d'ACTIVITÉ en un tap (2026-10) : l'activité d'abord, le
          // titre libre ensuite. Au ▶, l'app proposera la prochaine action de
          // chaque projet lié ; le bloc ne retient que le temps.
          // ── Bloc de TEMPS (2026-10-31) : du temps réservé, on choisit quoi
          // faire au moment de le lancer.
          if (widget.isNew || widget.block.timeBlock != null) ...[
            Text('BLOC DE TEMPS',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(.55))),
            const SizedBox(height: 4),
            Text('Deep work lance une Offensive, Petites choses une Guérilla. Miracle morning : le Sniper déroule tes routines du réveil, dans ton ordre. Détente : tu choisis de quoi souffler, et le bloc ne pèse sur rien.',
                style: TextStyle(fontSize: 11.5, height: 1.3, color: Theme.of(context).colorScheme.onSurface.withOpacity(.55))),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in ['deep', 'small', 'morning', 'leisure', if (widget.block.timeBlock == 'buffer') 'buffer'])
                ChoiceChip(
                  avatar: Icon(Icons.circle, size: 9, color: kTimeBlockColors[k]),
                  label: Text(kTimeBlockLabels[k]!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  selected: _timeBlock == k,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => v ? _pickTimeBlock(k) : _clearLink(),
                ),
            ]),
            if (_timeBlock == 'deep') _deepTargetRow(context),
            const SizedBox(height: 14),
          ],
          if (widget.isNew && widget.activities.isNotEmpty && _timeBlock != 'deep') ...[
            Text('BLOC D\'ACTIVITÉ',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(.55))),
            const SizedBox(height: 4),
            Text('Au ▶, l\'app propose la prochaine action de chaque projet lié ; le bloc ne retient que le temps.',
                style: TextStyle(fontSize: 11.5, height: 1.3, color: Theme.of(context).colorScheme.onSurface.withOpacity(.55))),
            const SizedBox(height: 8),
            if (_allActivities)
              // Toutes : rangées par domaine, couleur du domaine.
              for (final g in groupActivitiesByDomain(widget.activities, widget.domains)) ...[
                ActivityDomainHeader(name: g.name, color: g.color, padding: const EdgeInsets.only(top: 6, bottom: 4)),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final a in g.activities) _activityChip(a),
                ]),
              ]
            else
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final a in widget.activities.take(_kActivityChips)) _activityChip(a),
                if (widget.activities.length > _kActivityChips)
                  ActionChip(
                    label: Text('Toutes · ${widget.activities.length}', style: const TextStyle(fontSize: 12.5)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _allActivities = true),
                  ),
              ]),
            const SizedBox(height: 14),
            Text('OU UN BLOC LIBRE',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(.55))),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
                labelText: 'Titre',
                border: OutlineInputBorder(),
                isDense: true),
            autofocus: !widget.isNew || widget.activities.isEmpty,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) {
              // La frappe invalide un lien posé par suggestion (le titre ne
              // correspond plus) et rafraîchit les suggestions.
              if (_linkedLabel != null && !_activityPicked) {
                _clearLink();
              } else {
                setState(() {});
              }
            },
          ),
          // ── Suggestions à la frappe : un tap = titre + association ────────
          if (_matches.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withOpacity(.4),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  for (final s in _matches)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: Icon(
                        s.projectId != null
                            ? Icons.rocket_launch_outlined
                            : s.actionId != null
                                ? Icons.bolt
                                : s.category == 'routine'
                                    ? Icons.loop
                                    : Icons.timer_outlined,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5)),
                      subtitle: Text(s.kindLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withOpacity(.5))),
                      onTap: () => _applySuggestion(s),
                    ),
                ],
              ),
            ),
          if (_linkedLabel != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Icon(Icons.link,
                    size: 14, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _activityPicked
                        ? 'Lié : $_linkedLabel — titre libre, ▶ propose les prochaines actions'
                        : 'Lié : $_linkedLabel — ▶ chrono ciblé, coche synchronisée',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary),
                  ),
                ),
                InkWell(
                  onTap: _clearLink,
                  child: Icon(Icons.close,
                      size: 16,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withOpacity(.5)),
                ),
              ]),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _TimePickerField(
                  label: 'Début',
                  value: _startTime,
                  onChanged: (v) => setState(() => _startTime = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _DurationField(
                  value: _durationMin,
                  onChanged: (v) => setState(() => _durationMin = v),
                ),
              ),
            ],
          ),
          if (widget.isNew) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final m in const [30, 45, 60, 90, 120])
                ChoiceChip(
                  label: Text(fmtMin(m), style: const TextStyle(fontSize: 12)),
                  selected: _durationMin == m,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _durationMin = m),
                ),
            ]),
          ],
          const SizedBox(height: 12),
          _CategorySelector(
            value: _category,
            onChanged: (v) => setState(() => _category = v),
          ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: canSave ? _save : null,
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  child: Text(_saving
                      ? 'Enregistrement…'
                      : (widget.isNew ? 'Ajouter le bloc' : 'Enregistrer')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Champ sélecteur d'heure ───────────────────────────────────────────────────

class _TimePickerField extends StatelessWidget {
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  const _TimePickerField(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        final parts = value.split(':');
        final initial = TimeOfDay(
          hour: int.tryParse(parts.elementAtOrNull(0) ?? '') ?? 9,
          minute: int.tryParse(parts.elementAtOrNull(1) ?? '') ?? 0,
        );
        final picked =
            await showTimePicker(context: context, initialTime: initial);
        if (picked != null) {
          onChanged(
              '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            isDense: true),
        child: Text(value, style: const TextStyle(fontSize: 14)),
      ),
    );
  }
}

// ── Champ durée ───────────────────────────────────────────────────────────────

class _DurationField extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _DurationField({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        final picked =
            await pickDurationMin(context, initial: value, title: 'Durée');
        if (picked != null && picked > 0) onChanged(picked);
      },
      child: InputDecorator(
        decoration: const InputDecoration(
            labelText: 'Durée',
            border: OutlineInputBorder(),
            isDense: true),
        child: Text(fmtMin(value), style: const TextStyle(fontSize: 14)),
      ),
    );
  }
}

// ── Sélecteur de catégorie ────────────────────────────────────────────────────

class _CategorySelector extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const _CategorySelector(
      {required this.value, required this.onChanged});

  static const _cats = [
    ('project', 'Projet', Icons.rocket_launch_outlined),
    ('routine', 'Routine', Icons.loop),
    ('personal', 'Perso', Icons.home_outlined),
    ('break', 'Pause', Icons.coffee_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _cats.map((c) {
        final selected = value == c.$1;
        return ChoiceChip(
          avatar: Icon(c.$3, size: 14),
          label: Text(c.$2, style: const TextStyle(fontSize: 13)),
          selected: selected,
          onSelected: (_) => onChanged(c.$1),
          selectedColor: cs.primaryContainer,
          labelStyle: TextStyle(
              color: selected ? cs.onPrimaryContainer : cs.onSurface),
        );
      }).toList(),
    );
  }
}

// ── Sheet de progression d'une tâche (bloc « projet » coché) ──────────────────

/// Liste les actions de la tâche à cocher ; l'user peut « Valider la tâche »
/// (→ true) ou simplement fermer (→ on laisse comme ça). Chaque coche d'action
/// est persistée immédiatement via [onToggleAction].
class _TaskProgressSheet extends StatefulWidget {
  final ProjectTask task;
  final Future<void> Function(TaskAction action, bool value) onToggleAction;

  const _TaskProgressSheet({required this.task, required this.onToggleAction});

  @override
  State<_TaskProgressSheet> createState() => _TaskProgressSheetState();
}

class _TaskProgressSheetState extends State<_TaskProgressSheet> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final actions = widget.task.actions;
    final done = actions.where((a) => a.done).length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(widget.task.title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.pop(context)),
            ],
          ),
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 6),
              child: Text('$done / ${actions.length} actions faites',
                  style: TextStyle(
                      fontSize: 12.5, color: cs.onSurface.withOpacity(.55))),
            ),
          if (actions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('Cette tâche n\'a pas de sous-actions.',
                  style: TextStyle(
                      fontSize: 13, color: cs.onSurface.withOpacity(.6))),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final a in actions)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: a.done,
                      activeColor: Colors.green,
                      title: Text(a.title,
                          style: TextStyle(
                            fontSize: 14,
                            color: a.done
                                ? cs.onSurface.withOpacity(.4)
                                : cs.onSurface,
                            decoration:
                                a.done ? TextDecoration.lineThrough : null,
                          )),
                      onChanged: (v) async {
                        setState(() {}); // reflète l'état avant l'await
                        await widget.onToggleAction(a, v ?? false);
                        if (mounted) setState(() {});
                      },
                    ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.check_rounded, size: 18),
            style: FilledButton.styleFrom(
                backgroundColor: Colors.green.shade600),
            label: const Text('Valider la tâche'),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Laisser comme ça'),
          ),
        ],
      ),
    );
  }
}

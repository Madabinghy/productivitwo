import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:productivitwo_v1/widgets/activity_picker.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/utils/block_push.dart';
import 'package:productivitwo_v1/utils/block_stack.dart';
import 'package:productivitwo_v1/utils/challenge_reminders.dart';
import 'package:productivitwo_v1/utils/interventions.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isSleepBlock;
import 'package:productivitwo_v1/utils/week_capacity.dart' show DayWindow, kDefaultDayWindow;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/widgets/block_tray.dart';
import 'package:productivitwo_v1/utils/block_colors.dart';
import 'package:productivitwo_v1/utils/domain_colors.dart';
import 'package:productivitwo_v1/utils/routine_match.dart';
import 'package:productivitwo_v1/utils/schedule_suggest.dart';
import 'package:productivitwo_v1/utils/today_logic.dart' show applyMirrorMemory, mirrorKey;
import 'package:productivitwo_v1/widgets/gcal_settings_sheet.dart';
import 'package:productivitwo_v1/widgets/plan_day_screen.dart';
import 'package:productivitwo_v1/widgets/remove_block_sheet.dart';
import 'package:productivitwo_v1/widgets/move_block_sheet.dart';
import 'package:productivitwo_v1/widgets/renegotiate_sheet.dart';

// ─── TIMELINE 24 H ÉDITABLE (façon Calendar) ─────────────────────────────────
//
// Le programme du jour comme un agenda : journée complète 00-24 h, trait rouge
// « maintenant », blocs positionnés à leur heure. Gestes :
//   · appui long dans le VIDE  → ajouter un bloc à ce créneau (snap 15 min) ;
//   · maintenir un BLOC le décolle : il suit le doigt, les autres se poussent
//     (`utils/block_push.dart`), la réserve du bas l'enlève (2026-12-30) ;
//   · tirer son bord bas → sa durée ;
//   · tap sur un BLOC → barre d'actions (heure exacte · ✓ · ▶ · fiche ·
//     renégocier · 🗑) ;
//   · tap ailleurs → désélection. Heure/durée = LIBRES (jamais un report).
// Les MIROIRS Google Agenda ne se glissent pas (un rendez-vous reste fixe) mais
// leur heure se change dans la barre d'actions : chaque modif est poussée sur le vrai rendez-vous via gcalApi
// updateEvent ; la suppression demande « partout ou masquer ici ? ». Les blocs
// faits sont grisés. Les écritures des blocs Productivitwo passent par les
// chemins existants → la sync agenda suit via le trigger. La proposition
// (« ✨ Étoffer ») reste le moteur pour remplir une journée creuse.

/// Lectures et écritures de la frise (remplacées dans les tests).
class DayTimelineIo {
  final Stream<DailySchedule?> Function(String ymd) stream;
  final Future<void> Function(String ymd, Map<String, (String, int)> times, {ScheduleBlock? add}) place;
  final Future<void> Function(String ymd, String id, String status) setStatus;
  final Future<DayWindow> Function() window;
  final Future<List<SessionTemplate>> Function() templates;
  final DateTime Function() now;

  /// Écrit l'activité d'un bloc ; celle d'un rendez-vous est retenue pour ses prochaines occurrences.
  final Future<void> Function(String ymd, ScheduleBlock b) link;

  /// Oublie l'activité retenue pour les rendez-vous de ce titre.
  final Future<void> Function(String title) forget;

  /// Mémoire « titre de rendez-vous → activité ».
  final Stream<Map<String, String>> Function() memory;
  const DayTimelineIo(
      {required this.stream,
      required this.place,
      required this.setStatus,
      required this.window,
      required this.templates,
      this.now = DateTime.now,
      this.link = _noLink,
      this.forget = _noForget,
      this.memory = _noMemory});

  static Future<void> _noLink(String _, ScheduleBlock __) async {}
  static Future<void> _noForget(String _) async {}
  static Stream<Map<String, String>> _noMemory() => const Stream.empty();

  factory DayTimelineIo.of(FirestoreSync sync) => DayTimelineIo(
        stream: sync.streamDailySchedule,
        place: sync.placeScheduleBlocks,
        setStatus: (ymd, id, status) => sync.updateBlockStatus(ymd, id, status),
        window: sync.fetchDayWindow,
        templates: sync.fetchSessionTemplates,
        link: sync.upsertScheduleBlock,
        forget: sync.forgetMirrorActivity,
        memory: () => sync.streamMetaDoc().map((m) {
          final raw = m['mirrorActivities'];
          return {if (raw is Map) for (final e in raw.entries) e.key.toString(): e.value.toString()};
        }),
      );
}

class DayTimelineView extends StatefulWidget {
  final String date; // YYYY-MM-DD
  final AppLogic logic;
  final void Function(ScheduleBlock block)? onLaunch;
  final void Function(ScheduleBlock block)? onOpenSource;
  // Onglet réellement affiché ? L'IndexedStack construit la vue dès le
  // lancement : sans ce flag, l'auto-scroll « maintenant » (one-shot) se
  // consumait hors écran et l'ouverture de l'onglet n'y arrivait plus jamais.
  final bool visible;
  /// Planifier une journée : un simple toucher dans le vide pose un bloc à cette heure (minute au quart d'heure ;
  /// `writeTitle` ouvre la saisie habituelle, titre ou tâche). Null = l'appui long seulement.
  final void Function(int minute, Future<void> Function() writeTitle)? onEmptyTap;

  /// La réserve de blocs affichée sous la frise ; null = pas de réserve.
  final BlockTrayController? tray;
  final DayTimelineIo? io;

  const DayTimelineView({
    super.key,
    required this.date,
    required this.logic,
    this.onLaunch,
    this.onOpenSource,
    this.visible = true,
    this.onEmptyTap,
    this.tray,
    this.io,
  });

  @override
  State<DayTimelineView> createState() => _DayTimelineViewState();
}

class _DayTimelineViewState extends State<DayTimelineView> implements DayDropTarget {
  // 1 h = 100 px : plus de profondeur = plus de précision d'affichage (un bloc
  // de 10 min reste distinct du suivant), quitte à scroller davantage.
  static const double _hourH = 100;
  static const double _leftGutter = 46; // colonne des heures
  // Hauteur plancher d'un bloc (lisibilité du titre). Le layout en tient
  // compte : deux blocs proches dans le temps mais dont les RENDUS se
  // chevaucheraient passent en colonnes au lieu de se repeindre l'un l'autre.
  static const double _minBlockH = 24;
  static const int _snapMin = 15;
  static const _red = Color(0xFFE53935);

  late final _sync = FirestoreSync();
  late final DayTimelineIo _io = widget.io ?? DayTimelineIo.of(_sync);
  DateTime get _now => _io.now();
  DailySchedule? _schedule;
  StreamSubscription<DailySchedule?>? _sub;
  Timer? _nowTick;
  final _nowKey = GlobalKey();
  bool _scrolledToNow = false;

  String? _selectedId;
  // ── Bloc tenu ──────────────────────────────────────────────────────────────
  ScheduleBlock? _held;
  bool _heldNew = false, _stretching = false, _overTray = false, _moved = false;
  int _heldDur = 0; // durée du bloc tenu (celle qu'on étire)
  double _grabDy = 0; // du haut du bloc au doigt
  Offset _from = Offset.zero, _ptr = Offset.zero;
  ScheduleBlock? _onto; // rendez-vous qui recevrait l'activité tenue
  Map<String, String> _memory = const {};
  StreamSubscription<Map<String, String>>? _memorySub;
  PushPlan? _plan; // null = pas de place, ou au-dessus de la réserve
  OverlayEntry? _ghost;
  Timer? _scroller;
  bool _armed = false; // défilement au bord : pas avant d'avoir bougé vers lui
  DailySchedule? _queued; // reçu pendant le geste, appliqué après
  final _laneKey = GlobalKey();
  DayWindow _window = kDefaultDayWindow;
  final _fresh = <String>{}; // posés ici à l'instant : s'enlèvent sans question
  Future<void> _writes = Future.value();
  String? _shakeId;
  int _shakeN = 0;
  DateTime _lastTick = DateTime(2000);
  // Séances réutilisables — proposées par le picker d'ajout (« Séance · X »).
  List<SessionTemplate> _templates = const [];

  /// Journée vécue (voir `AppLogic.livedToday`).
  bool get _isToday => widget.date == livedProgramYmd(_now, widget.logic.dayStartMin);

  @override
  void initState() {
    super.initState();
    widget.tray?.target = this;
    _sub = _io.stream(widget.date).listen((s) {
      if (!mounted) return;
      if (_held != null) {
        _queued = s;
      } else {
        _take(s);
      }
    });
    _memorySub = _io.memory().listen((m) {
      _memory = m;
      if (mounted && applyMirrorMemory(_schedule?.blocks ?? const [], m) > 0) setState(() {});
    }, onError: (_) {});
    _io.window().then((w) => _window = w, onError: (_) => _window);
    // Un chrono lancé / arrêté redessine aussitôt le bloc en cours (bug user
    // 2026-11-02 : dans la feuille Programme, rien ne bougeait avant la minute).
    widget.logic.addListener(_onLogic);
    if (_isToday) {
      _nowTick = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
    _io.templates().then((t) {
      if (mounted) setState(() => _templates = t);
    });
  }

  @override
  void didUpdateWidget(DayTimelineView old) {
    super.didUpdateWidget(old);
    if (old.tray != widget.tray) {
      if (old.tray?.target == this) old.tray!.target = null;
      widget.tray?.target = this;
      _tellTray();
    }
  }

  bool _opened = false;

  void _take(DailySchedule? s) {
    applyMirrorMemory(s?.blocks ?? const [], _memory);
    setState(() => _schedule = s);
    // Un jour à venir s'ouvre sur le début de la journée, pas sur minuit.
    if (!_opened && !_isToday && widget.tray != null) WidgetsBinding.instance.addPostFrameCallback((_) => _show(_window.startMin, at: .1));
    _opened = true;
    if (_isToday) widget.logic.todayBlocks = s?.blocks ?? [];
    _tellTray();
  }

  void _tellTray() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.tray?.setBlocks([...?_schedule?.blocks]);
      });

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
  void dispose() {
    widget.logic.removeListener(_onLogic);
    _nowTick?.cancel();
    _sub?.cancel();
    _memorySub?.cancel();
    _scroller?.cancel();
    _ghost?.remove();
    final tray = widget.tray;
    if (tray != null && tray.target == this) {
      tray.target = null;
      if (_held != null) WidgetsBinding.instance.addPostFrameCallback((_) => tray.setRemoving(false));
    }
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  int _toMin(String hm) =>
      (int.tryParse(hm.substring(0, 2)) ?? 0) * 60 +
      (int.tryParse(hm.substring(3, 5)) ?? 0);

  String _toHm(int min) {
    final m = min.clamp(0, 24 * 60 - 1);
    return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  }

  int _snap(int min) =>
      ((min / _snapMin).round() * _snapMin).clamp(0, 24 * 60 - _snapMin);

  Color _categoryColor(String category, ColorScheme cs) => switch (category) {
        'project' => cs.primary,
        'routine' => Colors.teal,
        'break' => Colors.orange,
        _ => cs.tertiary,
      };

  // WYSIWYG bidirectionnel (test) : les MIROIRS Google Agenda s'éditent ici
  // aussi — chaque modif est poussée sur le vrai événement (_pushMirror).
  bool _editable(ScheduleBlock b) => b.status != 'done' && !b.isPrep;

  /// Pousse l'état courant d'un miroir modifié vers son événement Google.
  /// L'app fait foi : en cas d'échec réseau, le bloc reste marqué (`gcalDirty`)
  /// et la prochaine synchro pousse vers l'agenda (app → agenda).
  Future<void> _pushMirror(ScheduleBlock b, {String? title}) async {
    if (b.gcalEventId == null) return;
    final ok = await gcalUpdateEvent(
      _sync,
      eventId: b.gcalEventId!,
      date: widget.date,
      startTime: b.startTime,
      durationMin: b.durationMin,
      title: title,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showClosingSnackBar(const SnackBar(
          content: Text(
              'Modifié ici — Google Agenda suivra à la prochaine synchro.')));
    }
  }

  ScheduleBlock? get _selected {
    if (_selectedId == null) return null;
    for (final b in _schedule?.blocks ?? const <ScheduleBlock>[]) {
      if (b.id == _selectedId) return b;
    }
    return null;
  }

  /// Heure/durée AFFICHÉES : pendant un geste, celles qu'aurait la journée si on lâchait là.
  int _startOf(ScheduleBlock b) {
    final p = _plan;
    if (p == null) return _toMin(b.startTime);
    return b.id == _held?.id ? p.start : (p.moved[b.id] ?? _toMin(b.startTime));
  }

  int _durOf(ScheduleBlock b) => b.id == _held?.id && _plan != null ? _plan!.dur : b.durationMin;

  // ── Tenir un bloc, le poser, l'étirer, l'enlever ───────────────────────────

  Map<String, Activity> get _byId => {for (final a in widget.logic.state.activities) a.id: a};

  bool _isSession(ScheduleBlock b) {
    if (b.taskId == null) return false;
    for (final p in widget.logic.currentProjects) {
      for (final t in p.tasks) {
        if (t.id == b.taskId) return isMilestoneTask(t);
      }
    }
    return false;
  }

  /// Ce qui ne se glisse pas : fait, rendez-vous d'agenda, séance, nuit, préparation, bloc qui passe minuit.
  bool _pinned(ScheduleBlock b, Map<String, Activity> byId) =>
      b.status == 'done' ||
      b.gcalEventId != null ||
      b.kind != 'normal' ||
      _toMin(b.startTime) + b.durationMin > 24 * 60 ||
      isSleepBlock(b, byId) ||
      _isSession(b);

  /// Aujourd'hui, rien ne se pose dans le passé.
  int get _floorMin => _isToday ? snapUp(livedNowMin(_now, widget.logic.dayStartMin)) : 0;

  List<PushSpan> _others(String? heldId) {
    final byId = _byId;
    final now = _isToday ? livedNowMin(_now, widget.logic.dayStartMin) : 0;
    return [
      for (final b in _schedule?.blocks ?? const <ScheduleBlock>[])
        if (b.id != heldId && b.status != 'deleted' && b.status != 'skipped')
          // Un bloc commencé ou passé reste où il est.
          PushSpan(b.id, _toMin(b.startTime), b.durationMin, fixed: _toMin(b.startTime) < now || _pinned(b, byId)),
    ];
  }

  Color _colorOf(ScheduleBlock b, ColorScheme cs) => b.challenge
      ? const Color(0xFFB8860B)
      : blockDomainColor(b, activities: widget.logic.state.activities, projects: widget.logic.currentProjects, domains: widget.logic.state.activeDomains) ??
          (b.gcalEventId != null ? Colors.blueGrey : _categoryColor(b.category, cs));

  // ── Associer une activité à un bloc déjà posé ──────────────────────────────

  /// Peut changer d'activité : à faire, ni nuit, ni pause, ni routine (son activité EST la routine).
  bool _linkable(ScheduleBlock b) => canStackOn(b) && !isSleepBlock(b, _byId) && !(_byId[b.activityId]?.isHabit ?? false);

  /// Le rendez-vous sous le doigt (fixe, donc rien à pousser) qui prendrait l'activité de la carte tenue.
  ScheduleBlock? _ontoAt(Offset inLane, double laneW) {
    final add = BlockLayers.of(_held!);
    if (!add.activityOnly) return null;
    final shown = [...?_schedule?.blocks].where((b) => b.status != 'deleted' && b.status != 'skipped').toList();
    for (final e in _layout(shown)) {
      final b = e.b, top = _toMin(b.startTime) / 60 * _hourH;
      final h = math.max(_minBlockH, b.durationMin / 60 * _hourH), w = laneW / e.cols, x = inLane.dx - _leftGutter - 2;
      if (inLane.dy < top || inLane.dy > top + h || (e.cols > 1 && (x < e.col * w || x > (e.col + 1) * w))) continue;
      if ((b.gcalEventId != null || _isSession(b)) && _linkable(b)) return b;
    }
    return null;
  }

  /// Le titre que l'app donne à un bloc d'après ce qu'il porte.
  String _autoTitle(BlockLayers l) => layersTitle(timeBlock: l.timeBlock, activity: _byId[l.activityId]?.name, targets: [
        for (final t in l.targets)
          () {
            final p = widget.logic.currentProjects.where((p) => p.id == t.projectId).firstOrNull;
            return (project: p?.title, task: p?.tasks.where((x) => x.id == t.taskId).firstOrNull?.title);
          }(),
      ]);

  /// Le bloc garde sa place, sa durée et ce qu'il visait ; seule son activité change ([activityId] null = aucune).
  /// Les rendez-vous du même nom de la journée suivent.
  void _link(String id, String? activityId) {
    final b = _schedule?.blocks.where((x) => x.id == id).firstOrNull;
    if (b == null) return;
    final before = BlockLayers.of(b);
    if (activityId == before.activityId) {
      if (activityId != null) _say('${b.title} compte déjà pour ${_byId[activityId]?.name}');
      return;
    }
    final after = activityId == null ? before.withoutActivity() : stackLayers(before, BlockLayers(activityId: activityId));
    final agenda = b.gcalEventId != null;
    final remembered = agenda && b.taskId == null;
    final all = [
      b,
      if (remembered)
        for (final x in _schedule!.blocks)
          if (x.id != id &&
              x.gcalEventId != null &&
              x.projectId == null &&
              x.status == 'pending' &&
              x.activityId == before.activityId &&
              mirrorKey(x.title) == mirrorKey(b.title))
            x,
    ];
    final was = {for (final x in all) x.id: (BlockLayers.of(x), x.title)};
    final title = b.title;
    if (remembered && activityId == null) _memory = {..._memory}..remove(mirrorKey(title));
    for (final x in all) {
      (x == b ? after : stackLayers(BlockLayers.of(x), BlockLayers(activityId: activityId))).applyTo(x);
      if (activityId == null) x.activityId = null;
    }
    if (!agenda) b.title = retitled(title, _autoTitle(before), _autoTitle(after));
    _writeLinks(was.keys.toSet(), forget: remembered && activityId == null ? title : null);
    HapticFeedback.mediumImpact();
    UiSounds.play(UiSound.blockDrop);
    _say(
        activityId == null
            ? '$title ne compte plus pour ${_byId[before.activityId]?.name ?? 'une activité'}'
            : '$title compte pour ${_byId[activityId]?.name}${all.length > 1 ? ' · et ${all.length - 1} autre${all.length > 2 ? 's' : ''} du même nom' : ''}',
        undo: () {
      if (remembered && before.activityId == null) _memory = {..._memory}..remove(mirrorKey(title));
      for (final x in _schedule?.blocks ?? const <ScheduleBlock>[]) {
        final w = was[x.id];
        if (w == null) continue;
        w.$1.applyTo(x);
        x.title = w.$2;
      }
      _writeLinks(was.keys.toSet(), forget: remembered && before.activityId == null ? title : null);
    });
  }

  void _writeLinks(Set<String> ids, {String? forget}) {
    final date = widget.date, io = _io;
    final copies = [
      for (final x in _schedule?.blocks ?? const <ScheduleBlock>[])
        if (ids.contains(x.id)) ScheduleBlock.from(x.toJson()),
    ];
    if (mounted) _take(_schedule);
    _save(() async {
      for (final x in copies) {
        await io.link(date, x);
      }
      if (forget != null) await io.forget(forget);
    });
  }

  Future<void> _pickActivity(ScheduleBlock b) async {
    const none = '~none';
    setState(() => _selectedId = null);
    final picked = await showActivityPicker(context,
        activities: widget.logic.state.activities.where((a) => !a.isHabit && !a.deleted).toList(),
        domains: widget.logic.state.activeDomains,
        title: '« ${b.title} » compte pour quelle activité ?',
        selectedId: b.activityId,
        extras: [if (b.activityId != null) const ActivityPickerExtra(none, 'Aucune activité')]);
    if (picked != null && mounted) _link(b.id, picked == none ? null : picked);
  }

  void _say(String text, {VoidCallback? undo}) {
    final tray = widget.tray;
    if (tray != null) {
      tray.say(text, undo: undo);
    } else if (mounted) {
      ScaffoldMessenger.of(context)
          .showClosingSnackBar(SnackBar(content: Text(text), action: undo == null ? null : SnackBarAction(label: 'Annuler', onPressed: undo)));
    }
  }

  void _shake(ScheduleBlock b) {
    HapticFeedback.lightImpact();
    setState(() {
      _shakeId = b.id;
      _shakeN++;
    });
    _say(b.status == 'done'
        ? 'Déjà fait : il reste où il est'
        : b.gcalEventId != null || _isSession(b)
            ? 'Un rendez-vous ne bouge pas, les blocs le contournent'
            : 'Touche-le pour changer son heure');
  }

  void _grab(ScheduleBlock b, Offset global, {required bool isNew, bool stretch = false, double grabDy = 0}) {
    if (_held != null) return;
    _held = b;
    _heldNew = isNew;
    _stretching = stretch;
    _heldDur = b.durationMin;
    _grabDy = grabDy;
    _from = _ptr = global;
    _moved = _armed = _overTray = false;
    _plan = null;
    _onto = null;
    _selectedId = null;
    HapticFeedback.mediumImpact();
    if (!stretch) {
      _ghost = OverlayEntry(builder: _ghostWidget);
      Overlay.of(context, rootOverlay: true).insert(_ghost!);
      if (!isNew) widget.tray?.setRemoving(true);
    }
    _scroller = Timer.periodic(const Duration(milliseconds: 16), (_) => _edgeScroll());
    _replan(first: true);
  }

  void _dragHeld(Offset global) {
    if (_held == null) return;
    _ptr = global;
    if ((_ptr - _from).distance > 6) _moved = true;
    _replan();
  }

  void _replan({bool first = false}) {
    final b = _held;
    final box = _laneKey.currentContext?.findRenderObject();
    if (b == null || box is! RenderBox) return;
    final y = box.globalToLocal(_ptr).dy - 6;
    final PushPlan? plan;
    ScheduleBlock? onto;
    var over = false;
    if (_stretching) {
      final start = _toMin(b.startTime);
      final end = snapDrag((y + _grabDy) / _hourH * 60);
      _heldDur = math.max(kDragSnapMin, end - start);
      plan = pushDay(_others(b.id), PushSpan(b.id, start, _moved ? _heldDur : b.durationMin), stretch: true) ?? _plan;
    } else {
      over = widget.tray?.contains(_ptr) ?? false;
      final start = !_moved && !_heldNew ? _toMin(b.startTime) : snapDrag((y - _grabDy) / _hourH * 60);
      if (_heldNew && _moved && !over) onto = _ontoAt(box.globalToLocal(_ptr) - const Offset(0, 6), box.size.width - _leftGutter - 6);
      plan = over || onto != null ? null : pushDay(_others(b.id), PushSpan(b.id, start, _heldDur), from: !_moved && !_heldNew ? 0 : _floorMin);
      if (!_heldNew) widget.tray?.setRemoving(true, over: over);
    }
    final changed = plan?.start != _plan?.start || plan?.dur != _plan?.dur || over != _overTray || onto?.id != _onto?.id;
    if (changed && !first) {
      HapticFeedback.selectionClick();
      final t = DateTime.now();
      if ((plan != null || onto != null) && t.difference(_lastTick).inMilliseconds > 45) {
        _lastTick = t;
        UiSounds.play(UiSound.blockTick);
      }
    }
    if (changed || first) {
      setState(() {
        _plan = plan;
        _onto = onto;
        _overTray = over;
      });
    }
    _ghost?.markNeedsBuild();
  }

  /// Près du haut ou du bas de l'écran, la journée défile toute seule.
  void _edgeScroll() {
    final sc = Scrollable.maybeOf(context);
    final box = sc?.context.findRenderObject();
    if (sc == null || box is! RenderBox || _held == null || !_moved || _overTray) return;
    final top = box.localToGlobal(Offset.zero).dy, bottom = top + box.size.height;
    const band = 64.0;
    final up = _ptr.dy < top + band, down = _ptr.dy > bottom - band && _ptr.dy < bottom + 4;
    if (!up && !down) {
      _armed = true;
      return;
    }
    if (!_armed && !(up && _ptr.dy < _from.dy - 20) && !(down && _ptr.dy > _from.dy + 20)) return;
    final depth = ((up ? top + band - _ptr.dy : _ptr.dy - bottom + band) / band).clamp(0.0, 1.0);
    final pos = sc.position;
    final to = (pos.pixels + (up ? -1 : 1) * (2 + 10 * depth)).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (to == pos.pixels) return;
    pos.jumpTo(to);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _replan();
    });
  }

  void _letGo({bool cancel = false}) {
    final b = _held;
    if (b == null) return;
    final plan = _plan, onto = _onto, over = _overTray, isNew = _heldNew, moved = _moved, stretch = _stretching;
    _scroller?.cancel();
    _ghost?.remove();
    _ghost = null;
    _held = null;
    _plan = null;
    _onto = null;
    _overTray = false;
    widget.tray?.setRemoving(false);
    final queued = _queued;
    _queued = null;
    final still = !isNew && plan != null && plan.start == _toMin(b.startTime) && plan.dur == b.durationMin && plan.moved.isEmpty;
    final commit = !cancel && moved && plan != null && !still;
    if (commit) {
      _commit(b, plan, isNew: isNew);
    } else if (queued != null) {
      _take(queued);
    } else {
      setState(() {});
    }
    if (cancel || commit) return;
    if (onto != null) return _link(onto.id, b.activityId);
    if (over && !isNew) {
      _remove(b);
    } else if (!moved && !isNew && !stretch) {
      setState(() => _selectedId = b.id);
    } else if (moved && plan == null && !over) {
      _say('Pas de place à cet endroit : rien n\'a bougé');
    }
  }

  @override
  void dragNew(ScheduleBlock block, Offset global) {
    final h = block.durationMin / 60 * _hourH;
    _grab(block, global, isNew: true, grabDy: math.min(h / 2, 36));
  }

  @override
  void dragTo(Offset global) => _dragHeld(global);
  @override
  void drop() => _letGo();
  @override
  void cancelDrag() => _letGo(cancel: true);

  @override
  void placeFirstFree(ScheduleBlock block) {
    final spans = _others(null);
    final at = firstFree(spans, block.durationMin, from: _floorMin, open: _window.startMin, close: _window.endMin);
    if (at == null) {
      HapticFeedback.lightImpact();
      _say('Plus de créneau de ${spanExact(block.durationMin)} libre ce jour-là');
      return;
    }
    _commit(block, PushPlan(at, block.durationMin, const {}), isNew: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(at));
  }

  /// Amène [min] dans la partie visible.
  void _show(int min, {double at = .35}) {
    final sc = mounted ? Scrollable.maybeOf(context) : null;
    final view = sc?.context.findRenderObject(), lane = _laneKey.currentContext?.findRenderObject();
    if (sc == null || view is! RenderBox || lane is! RenderBox) return;
    final y = lane.localToGlobal(Offset(0, min / 60 * _hourH)).dy - view.localToGlobal(Offset.zero).dy;
    if (y > 40 && y < view.size.height - 100) return;
    final pos = sc.position;
    pos.animateTo((pos.pixels + y - view.size.height * at).clamp(pos.minScrollExtent, pos.maxScrollExtent),
        duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  Future<void> _save(Future<void> Function() write) {
    final next = _writes.then((_) => write());
    _writes = next.catchError((_) {});
    return next.catchError((_) {
      if (mounted) _say('Pas enregistré : vérifie ta connexion');
    });
  }

  void _commit(ScheduleBlock b, PushPlan plan, {required bool isNew}) {
    final list = (_schedule ??= DailySchedule(date: widget.date, generatedBy: 'user')).blocks;
    final before = <String, (String, int)>{}, after = <String, (String, int)>{};
    final pushed = <ScheduleBlock>[];
    void set(ScheduleBlock x, int start, int dur) {
      before[x.id] = (x.startTime, x.durationMin);
      x.startTime = _toHm(start);
      x.durationMin = dur;
      after[x.id] = (x.startTime, dur);
      cancelChallengeNotifications(x);
    }

    for (final x in list) {
      final to = plan.moved[x.id];
      if (to != null) {
        set(x, to, x.durationMin);
        pushed.add(x);
      }
    }
    if (isNew) {
      b.startTime = _toHm(plan.start);
      b.durationMin = plan.dur;
      list.add(b);
      _fresh.add(b.id);
    } else {
      set(b, plan.start, plan.dur);
    }
    // Aussitôt à l'écran ; le flux confirme.
    _take(_schedule);
    HapticFeedback.mediumImpact();
    UiSounds.play(UiSound.blockDrop);
    final date = widget.date, io = _io;
    final add = isNew ? ScheduleBlock.from(b.toJson()) : null;
    _save(() => io.place(date, after, add: add));
    _say(
        switch (pushed.length) {
          0 => '${b.title} · ${b.startTime} → ${_toHm((plan.start + plan.dur) % 1440)}',
          1 => '${pushed.first.title} passe à ${pushed.first.startTime}',
          final n => '$n blocs se sont poussés',
        },
        undo: () {
          for (final x in _schedule?.blocks ?? const <ScheduleBlock>[]) {
            final t = before[x.id];
            if (t == null) continue;
            x.startTime = t.$1;
            x.durationMin = t.$2;
          }
          if (isNew) _schedule?.blocks.removeWhere((x) => x.id == b.id);
          if (mounted) _take(_schedule);
          if (before.isNotEmpty) _save(() => io.place(date, before));
          if (isNew) _save(() => io.setStatus(date, b.id, 'deleted'));
        });
  }

  /// Enlever un bloc : posé à l'instant, ou un jour à venir → tout de suite, annulable ; un bloc d'aujourd'hui passe
  /// par « Pourquoi ? » (le lâcher compte, être empêché non).
  Future<void> _remove(ScheduleBlock b) async {
    final date = widget.date, io = _io;
    final future = date.compareTo(livedProgramYmd(_now, widget.logic.dayStartMin)) > 0;
    var choice = RemoveBlockChoice.mistake;
    if (b.status == 'pending' && !future && !_fresh.contains(b.id)) {
      final c = await showRemoveBlockSheet(context, b);
      if (c == null || !mounted) return;
      choice = c;
    }
    if (choice == RemoveBlockChoice.move) {
      await showMoveBlockSheet(context, logic: widget.logic, block: b, date: date);
      return;
    }
    final was = b.status;
    b.status = switch (choice) { RemoveBlockChoice.letGo || RemoveBlockChoice.prevented => 'skipped', _ => 'deleted' };
    _take(_schedule);
    HapticFeedback.lightImpact();
    cancelChallengeNotifications(b);
    _save(() => switch (choice) {
          RemoveBlockChoice.letGo => _sync.setBlockLetGo(date, b.id, true),
          RemoveBlockChoice.prevented => _sync.setBlockCancelled(date, b.id, true),
          _ => io.setStatus(date, b.id, 'deleted'),
        });
    _say('${b.title} : ${choice == RemoveBlockChoice.letGo ? 'lâché' : 'enlevé'}', undo: () {
      for (final x in _schedule?.blocks ?? const <ScheduleBlock>[]) {
        if (x.id == b.id) x.status = was;
      }
      if (mounted) _take(_schedule);
      _save(() => switch (choice) {
            RemoveBlockChoice.letGo => _sync.setBlockLetGo(date, b.id, false),
            RemoveBlockChoice.prevented => _sync.setBlockCancelled(date, b.id, false),
            _ => io.setStatus(date, b.id, was),
          });
    });
  }

  /// Le bloc décollé, sous le doigt, avec ses heures en direct.
  Widget _ghostWidget(BuildContext _) {
    final b = _held;
    final lane = mounted ? _laneKey.currentContext?.findRenderObject() : null;
    if (b == null || lane is! RenderBox) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = _overTray ? cs.error : _colorOf(b, cs);
    final left = lane.localToGlobal(Offset.zero).dx + _leftGutter + 2;
    final onto = _onto;
    // Au-dessus d'un rendez-vous : petit et plus haut que le doigt, on voit ce qui va le recevoir.
    final h = onto != null ? 44.0 : (_heldDur / 60 * _hourH).clamp(44.0, 170.0);
    final dx = (_ptr.dx - _from.dx) * .25;
    final p = _plan;
    final line = _overTray
        ? (_heldNew ? 'Glisse-le vers ta journée' : 'Lâche pour l\'enlever')
        : onto != null
            ? 'Associer à « ${onto.title} »'
        : p == null
            ? 'Pas de place ici'
            : '${_toHm(p.start)} → ${_toHm((p.start + p.dur) % 1440)}';
    return Positioned(
      left: left + dx,
      top: onto != null ? _ptr.dy - h - 22 : _ptr.dy - math.min(_grabDy, h - 8),
      width: lane.size.width - _leftGutter - 10,
      height: h,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: -.012,
          child: Material(
            elevation: 14,
            color: Color.alphaBlend(color.withValues(alpha: .5), cs.surface),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: color, width: 2)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: DefaultTextStyle(
                style: (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(color: cs.onSurface),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(line, key: const ValueKey('ghost-line'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    Text(b.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
  Future<void> _toggleDone(ScheduleBlock b) async {
    final to = b.status == 'done' ? 'pending' : 'done';
    b.status = to;
    b.noAutoWin = to == 'pending';
    setState(() => _selectedId = null);
    await _sync.updateBlockStatus(widget.date, b.id, to, manual: true);
    // Défi coché → plus rien à rappeler.
    if (to == 'done') await cancelChallengeNotifications(b);
  }

  Future<void> _deleteSelected(ScheduleBlock b) async {
    // Miroir agenda : supprimer un VRAI rendez-vous mérite un choix explicite
    // — partout (WYSIWYG) ou juste masqué ici (l'agenda le garde).
    if (b.gcalEventId != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('« ${b.title} »'),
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
      if (choice == null) return;
      setState(() => _selectedId = null);
      await _sync.updateBlockStatus(widget.date, b.id, 'deleted');
      if (choice == 'both') {
        final ok = await gcalDeleteEvent(_sync, b.gcalEventId!);
        if (mounted) {
          ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
              content: Text(ok
                  ? '« ${b.title} » supprimé — ici et dans Google Agenda.'
                  : 'Masqué ici — la suppression dans l\'agenda a échoué.')));
        }
      }
      return;
    }
    setState(() => _selectedId = null);
    await _remove(b);
  }

  Future<void> _rename(ScheduleBlock b) async {
    final ctrl = TextEditingController(text: b.title);
    ctrl.selection =
        TextSelection(baseOffset: 0, extentOffset: b.title.length);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Renommer le bloc'),
        content: TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => Navigator.pop(d, ctrl.text.trim())),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(d, ctrl.text.trim()),
              child: const Text('OK')),
        ],
      ),
    );
    if (v == null || v.isEmpty) return;
    b.title = v;
    setState(() {});
    await _sync.updateBlockTitle(widget.date, b.id, v);
    // Miroir agenda : le titre du vrai rendez-vous suit (WYSIWYG).
    await _pushMirror(b, title: v);
  }

  // ── Édition précise heure + durée (tap sur « HH:mm · X min ») ────────────────
  //
  // Les poignées snappent à 15 min — impossible d'obtenir 20 ou 25 min au
  // doigt. Le label de la barre d'actions ouvre l'édition EXACTE : heure
  // libre (time picker) + durée fine (chips + pas de 5 min).
  Future<void> _editTime(ScheduleBlock b) async {
    var startMin = _startOf(b);
    var dur = _durOf(b);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        final cs = Theme.of(ctx).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Heure et durée — ${b.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Row(children: [
                Text('Début',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(.7))),
                const Spacer(),
                FilledButton.tonal(
                  onPressed: () async {
                    final t = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay(
                            hour: startMin ~/ 60, minute: startMin % 60));
                    if (t != null) {
                      setSheet(() => startMin = t.hour * 60 + t.minute);
                    }
                  },
                  child: Text(_toHm(startMin),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Text('Durée',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(.7))),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: dur > 5
                      ? () => setSheet(() => dur = dur - 5)
                      : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 68,
                  child: Text('$dur min',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setSheet(() => dur = dur + 5),
                  icon: const Icon(Icons.add_rounded),
                ),
              ]),
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in const [5, 10, 15, 20, 25, 30, 45, 60, 90])
                  ChoiceChip(
                    label: Text('$m'),
                    visualDensity: VisualDensity.compact,
                    selected: dur == m,
                    onSelected: (_) => setSheet(() => dur = m),
                  ),
              ]),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Valider'),
                ),
              ),
            ],
          ),
        );
      }),
    );
    if (ok != true) return;
    final newStart = _toHm(startMin.clamp(0, 24 * 60 - 1));
    if (newStart == b.startTime && dur == b.durationMin) return;
    final oldStart = b.startTime;
    b.startTime = newStart;
    b.durationMin = dur;
    setState(() {});
    try {
      await _sync.updateScheduleBlockTime(widget.date, b.id,
          startTime: newStart, durationMin: dur);
      // Bloc-défi : l'alarme et les rappels suivent la nouvelle heure/durée.
      await rescheduleChallengeNotifications(
          block: b,
          date: widget.date,
          oldStartTime: oldStart,
          alarmSoundKey: widget.logic.state.alarmSound);
      // Miroir agenda : le vrai rendez-vous suit (WYSIWYG).
      await _pushMirror(b);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showClosingSnackBar(const SnackBar(
            content: Text('Échec réseau — le bloc reprendra sa place.')));
      }
    }
  }

  // ── Ajout au créneau (appui long dans le vide) ───────────────────────────────

  Future<void> _addAt(int minute) async {
    final startMin = _snap(minute);
    final ctrl = TextEditingController();
    var duration = 30;
    // Suggestion choisie au tap → le bloc naît LIÉ (activité/routine/tâche/
    // action Gantt) ; retaper dans le champ délie.
    ScheduleSuggestion? picked;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        final cs = Theme.of(ctx).colorScheme;
        final suggestions = picked == null
            ? scheduleSuggestions(ctrl.text,
                activities: widget.logic.state.activities,
                projects: widget.logic.currentProjects,
                templates: _templates,
                max: 5)
            : const <ScheduleSuggestion>[];
        IconData iconOf(String kind) => switch (kind) {
              'routine' => Icons.repeat_rounded,
              'activity' => Icons.av_timer_rounded,
              'task' => Icons.rocket_launch_outlined,
              'template' => Icons.playlist_play_rounded,
              _ => Icons.check_circle_outline,
            };
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              left: 20,
              right: 20,
              top: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nouveau bloc à ${_toHm(startMin)}',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    hintText: 'Titre (tape pour lier une routine, tâche…)'),
                onChanged: (v) => setSheet(() {
                  if (picked != null && v.trim() != picked!.title) {
                    picked = null; // retaper = délier
                  }
                }),
                onSubmitted: (_) => Navigator.pop(ctx, true),
              ),
              // Ce qui existe déjà et correspond à la saisie — un tap = lié.
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final s in suggestions)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setSheet(() {
                      picked = s;
                      ctrl.text = s.title;
                      ctrl.selection = TextSelection.collapsed(
                          offset: s.title.length);
                      if (s.durationMin != null) duration = s.durationMin!;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 7),
                      child: Row(children: [
                        Icon(iconOf(s.kind),
                            size: 16, color: cs.primary.withOpacity(.8)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 8),
                        Text(s.sublabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurface.withOpacity(.5))),
                      ]),
                    ),
                  ),
              ],
              // Créer une ACTION PROPRE depuis la saisie : « Étirer le dos »
              // devient une action de Musculation, et le bloc naît ciblé
              // (activityId + actionId → chrono ciblé au ▶).
              if (picked == null && ctrl.text.trim().length >= 2)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final t = ctrl.text.trim();
                    final acts = widget.logic.state.activities
                        .where((a) => !a.isHabit && !a.deleted)
                        .toList()
                      ..sort((a, b) => a.name.compareTo(b.name));
                    if (acts.isEmpty) return;
                    final chosenId = await showActivityPicker(ctx,
                        activities: acts,
                        domains: widget.logic.state.activeDomains,
                        title: '« $t » — action de quelle activité ?');
                    final chosen = acts.where((a) => a.id == chosenId).firstOrNull;
                    if (chosen == null) return;
                    final action = widget.logic.addOwnAction(chosen.id, t);
                    if (action == null) return;
                    setSheet(() {
                      picked = ScheduleSuggestion(
                        title: t,
                        sublabel: 'Action · ${chosen.name}',
                        kind: 'action',
                        category: 'personal',
                        activityId: chosen.id,
                        actionId: action.id,
                      );
                    });
                  },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: Row(children: [
                      Icon(Icons.add_task_rounded,
                          size: 16, color: cs.tertiary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            'Créer « ${ctrl.text.trim()} » comme action d\'une activité…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: cs.tertiary)),
                      ),
                    ]),
                  ),
                ),
              if (picked != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Icon(Icons.link_rounded, size: 15, color: cs.tertiary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Lié — ${picked!.sublabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.tertiary)),
                    ),
                    InkWell(
                      onTap: () => setSheet(() => picked = null),
                      child: Icon(Icons.close_rounded,
                          size: 16, color: cs.onSurface.withOpacity(.5)),
                    ),
                  ]),
                ),
              const SizedBox(height: 12),
              Text('Durée',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withOpacity(.7))),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in const [5, 10, 15, 20, 25, 30, 45, 60, 90, 120])
                  ChoiceChip(
                    label: Text('$m min'),
                    selected: duration == m,
                    onSelected: (_) => setSheet(() => duration = m),
                  ),
              ]),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Ajouter'),
                ),
              ),
            ],
          ),
        );
      }),
    );
    final title = ctrl.text.trim();
    if (ok != true || title.isEmpty) return;
    if (picked != null && title == picked!.title) {
      // Suggestion choisie → lien EXPLICITE vers l'objet existant.
      await _sync.addScheduleBlock(
          widget.date,
          ScheduleBlock(
            startTime: _toHm(startMin),
            durationMin: duration,
            title: title,
            category: picked!.category,
            activityId: picked!.activityId,
            projectId: picked!.projectId,
            taskId: picked!.taskId,
            actionId: picked!.actionId,
            sessionTemplateId: picked!.sessionTemplateId,
          ));
      return;
    }
    // Lien routine par titre — même règle déterministe que partout : match
    // UNIQUE, sinon pas de lien deviné.
    final matched = routineForBlockTitle(title, widget.logic.state.activities);
    await _sync.addScheduleBlock(
        widget.date,
        ScheduleBlock(
          startTime: _toHm(startMin),
          durationMin: duration,
          title: title,
          category: matched != null ? 'routine' : 'personal',
          activityId: matched?.id,
        ));
  }

  // ── Couche « réalisé » : sessions loggées du jour ────────────────────────────

  /// Sessions du jour affiché (terminées + chrono en cours), bornées à la
  /// journée. Le réel MESURÉ, jamais estimé — une session sur une activité
  /// supprimée disparaît avec elle.
  List<({int start, int end, String title, Color color, bool running})>
      _daySessions(DateTime now) {
    final p = widget.date.split('-');
    final y = int.tryParse(p[0]);
    final mo = p.length > 1 ? int.tryParse(p[1]) : null;
    final da = p.length > 2 ? int.tryParse(p[2]) : null;
    if (y == null || mo == null || da == null) return const [];
    final day = DateTime(y, mo, da);
    final dayEnd = day.add(const Duration(days: 1));

    final out =
        <({int start, int end, String title, Color color, bool running})>[];
    for (final s in widget.logic.state.sessions) {
      final running = s.endAt == null;
      final end = s.endAt ?? now;
      if (running && !_isToday) continue;
      if (!end.isAfter(day) || !s.startAt.isBefore(dayEnd)) continue;
      Activity? a;
      for (final x in widget.logic.state.activities) {
        if (x.id == s.activityId) { a = x; break; }
      }
      if (a == null || a.deleted) continue;
      final startMin =
          s.startAt.isBefore(day) ? 0 : s.startAt.difference(day).inMinutes;
      final endMin =
          end.isAfter(dayEnd) ? 1440 : end.difference(day).inMinutes;
      if (endMin - startMin < 1) continue;
      out.add((
        start: startMin,
        end: endMin,
        title: a.name,
        color: domainColor(a.domainId, widget.logic.state.activeDomains) ??
            Colors.teal,
        running: running,
      ));
    }
    return out;
  }

  Widget _sessionWidget(
    ColorScheme cs,
    ({int start, int end, String title, Color color, bool running}) s,
  ) {
    final top = s.start / 60 * _hourH + 6;
    final height =
        ((s.end - s.start) / 60 * _hourH).clamp(3.0, 24 * _hourH);
    return Positioned(
      top: top,
      left: _leftGutter + 2,
      right: 2,
      height: height,
      child: IgnorePointer(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: s.color.withOpacity(.6),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: Container(
                alignment: Alignment.topRight,
                padding: const EdgeInsets.only(right: 6, top: 1),
                decoration: BoxDecoration(
                  color: s.color.withOpacity(.09),
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(6),
                    bottomRight: Radius.circular(6),
                  ),
                ),
                child: height >= 15
                    ? Text(
                        '⏱ ${s.title}${s.running ? ' · en cours' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withOpacity(.45),
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Layout : clusters de blocs qui se chevauchent → colonnes ─────────────────

  /// Durée d'ENCOMBREMENT visuel : un bloc court est dessiné à la hauteur
  /// plancher (_minBlockH) — pour le layout il « occupe » donc au moins ces
  /// minutes-là, sinon il repeindrait le bloc suivant (Hygiène 20:00-20:10
  /// par-dessus Lecture 20:15).
  int _footprintOf(ScheduleBlock b) {
    final minMin = (_minBlockH / _hourH * 60).ceil();
    final d = _durOf(b);
    return d < minMin ? minMin : d;
  }

  List<({ScheduleBlock b, int col, int cols})> _layout(
      List<ScheduleBlock> blocks) {
    final sorted = [...blocks]
      ..sort((a, b) => _startOf(a).compareTo(_startOf(b)));
    final out = <({ScheduleBlock b, int col, int cols})>[];
    var i = 0;
    while (i < sorted.length) {
      final cluster = <ScheduleBlock>[sorted[i]];
      var clusterEnd = _startOf(sorted[i]) + _footprintOf(sorted[i]);
      var j = i + 1;
      while (j < sorted.length && _startOf(sorted[j]) < clusterEnd) {
        cluster.add(sorted[j]);
        final e = _startOf(sorted[j]) + _footprintOf(sorted[j]);
        if (e > clusterEnd) clusterEnd = e;
        j++;
      }
      final colEnds = <int>[];
      final cols = <ScheduleBlock, int>{};
      for (final b in cluster) {
        var placed = false;
        for (var c = 0; c < colEnds.length; c++) {
          if (_startOf(b) >= colEnds[c]) {
            cols[b] = c;
            colEnds[c] = _startOf(b) + _footprintOf(b);
            placed = true;
            break;
          }
        }
        if (!placed) {
          cols[b] = colEnds.length;
          colEnds.add(_startOf(b) + _footprintOf(b));
        }
      }
      for (final b in cluster) {
        out.add((b: b, col: cols[b]!, cols: colEnds.length));
      }
      i = j;
    }
    return out;
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final blocks = (_schedule?.blocks ?? const <ScheduleBlock>[])
        .where((b) => b.status != 'deleted' && b.status != 'skipped')
        .toList();
    // Un bloc neuf tenu au-dessus de la journée y prend déjà sa place.
    if (_heldNew && _held != null && _plan != null) blocks.add(_held!);
    final now = _now;
    // Minute vécue : après minuit, au-delà de 24 h (le trait sort de la frise,
    // on ne le dessine plus).
    final nowMin = livedNowMin(now, widget.logic.dayStartMin);

    // Auto-scroll vers « maintenant » à la première ouverture VISIBLE du
    // jour (le build hors écran de l'IndexedStack ne compte pas).
    if (widget.visible && _isToday && !_scrolledToNow && _schedule != null) {
      _scrolledToNow = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _nowKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(ctx,
              alignment: .35, duration: const Duration(milliseconds: 300));
        }
      });
    }

    final laid = _layout(blocks);
    final selected = _selected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (blocks.length < 3 && widget.onEmptyTap == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ActionChip(
              avatar: const Icon(Icons.auto_awesome, size: 16),
              label: Text(blocks.isEmpty
                  ? '✨ Proposer un programme'
                  : '✨ Étoffer ma journée'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => PlanDayScreen(
                      logic: widget.logic,
                      targetDate: widget.date,
                      rattrapage: _isToday,
                      onLaunchBlock: widget.onLaunch))),
            ),
          ),
        Text(
          widget.onEmptyTap != null
              ? 'Touche une heure pour y poser un bloc. Maintiens un bloc pour le déplacer, tire son bord bas pour l\'allonger.'
              : 'Maintiens un bloc pour le déplacer, tire son bord bas pour l\'allonger, touche-le pour le reste.',
          style: TextStyle(
              fontSize: 11, color: cs.onSurface.withOpacity(.4)),
        ),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (context, constraints) {
          final laneW = constraints.maxWidth - _leftGutter - 6;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              // Un bloc en cours de réglage : le toucher referme d'abord ses poignées.
              if (_selectedId != null || widget.onEmptyTap == null) {
                setState(() => _selectedId = null);
                return;
              }
              final min = _snap(((d.localPosition.dy - 6) / _hourH * 60).round());
              widget.onEmptyTap!(min, () => _addAt(min));
            },
            onLongPressStart: (d) {
              final min = ((d.localPosition.dy - 6) / _hourH * 60).round();
              _addAt(min.clamp(0, 24 * 60 - _snapMin));
            },
            child: SizedBox(
              key: _laneKey,
              height: 24 * _hourH + 12,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Grille des heures.
                  for (var h = 0; h < 24; h++) ...[
                    Positioned(
                      top: h * _hourH,
                      left: 0,
                      child: SizedBox(
                        width: _leftGutter - 8,
                        child: Text('${h.toString().padLeft(2, '0')}:00',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                                fontSize: 10.5,
                                color: cs.onSurface.withOpacity(.35))),
                      ),
                    ),
                    Positioned(
                      top: h * _hourH + 6,
                      left: _leftGutter,
                      right: 0,
                      child: Container(
                          height: 1, color: cs.onSurface.withOpacity(.08)),
                    ),
                  ],
                  // ── Couche « réalisé » : les sessions LOGGUÉES du jour
                  // (dont le chrono en cours) en sous-couche translucide —
                  // le prévu se compare au réel d'un coup d'œil, même quand
                  // rien n'était programmé. Lecture seule, sous les blocs.
                  for (final s in _daySessions(now)) _sessionWidget(cs, s),
                  // Blocs (le sélectionné en dernier = au-dessus).
                  for (final e in laid.where((e) => e.b.id != _selectedId))
                    _blockWidget(cs, e, laneW),
                  for (final e in laid.where((e) => e.b.id == _selectedId))
                    _blockWidget(cs, e, laneW),
                  // Trait « maintenant ».
                  if (_isToday && nowMin < 24 * 60)
                    Positioned(
                      key: _nowKey,
                      top: nowMin / 60 * _hourH + 5,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                                color: _red,
                                borderRadius: BorderRadius.circular(999)),
                            child: Text(_toHm(nowMin),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800)),
                          ),
                          Expanded(
                              child: Container(height: 2, color: _red)),
                        ]),
                      ),
                    ),
                  // Barre d'actions du bloc sélectionné — au niveau timeline
                  // (hors des limites du bloc, sinon intouchable).
                  if (selected != null && _held == null) _actionBarPositioned(cs, selected),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _blockWidget(
      ColorScheme cs, ({ScheduleBlock b, int col, int cols}) e, double laneW) {
    final b = e.b;
    final isSel = b.id == _selectedId;
    final isHeld = b.id == _held?.id;
    final start = _startOf(b);
    final dur = _durOf(b);
    final isDone = b.status == 'done';
    final color = _colorOf(b, cs);
    final free = !_pinned(b, _byId);
    final aimed = b.id == _onto?.id;
    // Son activité, quand le titre ne la dit pas déjà ; pendant le geste, celle qu'il prendrait.
    final name = aimed ? '+ ${_held!.title}' : _byId[b.activityId]?.name;
    final activity = name == null || (!aimed && b.title.toLowerCase().contains(name.toLowerCase())) ? null : name;

    final top = start / 60 * _hourH + 6;
    // Un bloc qui passe minuit (Sommeil 22:00 → 05:00) s'arrête au bord de
    // la frise. Sa vraie fin est rappelée dans le libellé.
    final cut = start + dur > 24 * 60;
    final shownDur = cut ? 24 * 60 - start : dur;
    final height = (shownDur / 60 * _hourH).clamp(_minBlockH, 24 * _hourH);
    final colW = laneW / e.cols;
    final left = _leftGutter + 2 + e.col * colW;
    // Tenu : sa place en pointillés, le bloc lui-même est sous le doigt.
    final slot = isHeld && !_stretching;
    final gripH = (height * .36).clamp(9.0, 24.0);

    final face = slot
        ? CustomPaint(painter: _SlotPainter(color, filled: _plan != null), child: const SizedBox.expand())
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: color.withOpacity(isDone
                  ? .10
                  : isSel || isHeld || aimed
                      ? .38
                      : .20),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: aimed ? _colorOf(_held!, cs) : color.withOpacity(isSel || isHeld ? 1 : .5),
                  width: aimed ? 3 : isSel || isHeld ? 1.6 : 1),
            ),
            child: Align(
              alignment: Alignment.topLeft,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: '${isDone ? '✓ ' : ''}${b.challenge ? '🔥 ' : ''}${b.title}'
                          '${b.gcalEventId != null ? ' · Agenda' : ''}'
                          '${cut ? ' · → ${_toHm((start + dur) % (24 * 60))}' : ''}'
                          '${activity != null && height < 48 ? ' · $activity' : ''}'),
                  // L'heure en direct pendant qu'on étire ou que les autres poussent.
                  if (height >= 48 || isHeld)
                    TextSpan(
                        text: '${height >= 48 ? '\n' : ' · '}${_toHm(start)} · ${spanExact(dur)}${activity != null && height >= 48 ? ' · $activity' : ''}',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.onSurface.withOpacity(isDone ? .4 : .65))),
                ]),
                maxLines: height > 40 ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  decoration: isDone ? TextDecoration.lineThrough : null,
                  color: cs.onSurface.withOpacity(isDone ? .45 : .95),
                ),
              ),
            ),
          );

    // Le geste en cours vit dans ce sous-arbre : il garde la même forme, tenu ou pas.
    return AnimatedPositioned(
      key: ValueKey('tl-block-${b.id}'),
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      top: top,
      left: left,
      width: colW - 4,
      height: height,
      child: Stack(children: [
        Positioned.fill(
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  TapGestureRecognizer.new, (r) => r.onTap = () => setState(() => _selectedId = isSel ? null : b.id)),
              LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                  () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 190)),
                  (r) => r
                    ..onLongPressStart = ((d) => free ? _grab(b, d.globalPosition, isNew: false, grabDy: d.localPosition.dy) : _shake(b))
                    ..onLongPressMoveUpdate = ((d) => _dragHeld(d.globalPosition))
                    ..onLongPressEnd = ((_) => _letGo())),
            },
            child: TweenAnimationBuilder<double>(
              key: ValueKey(_shakeId == b.id ? _shakeN : 0),
              tween: Tween(begin: _shakeId == b.id ? 0 : 1, end: 1),
              duration: const Duration(milliseconds: 380),
              builder: (_, t, child) => Transform.translate(offset: Offset(math.sin(t * math.pi * 6) * 6 * (1 - t), 0), child: child),
              child: face,
            ),
          ),
        ),
        if (free)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: gripH,
            child: Center(
              child: Semantics(
                label: 'Allonger ${b.title}',
                child: GestureDetector(
                  key: ValueKey('tl-grip-${b.id}'),
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onVerticalDragStart: (d) => _grab(b, d.globalPosition, isNew: false, stretch: true, grabDy: gripH - d.localPosition.dy),
                  onVerticalDragUpdate: (d) => _dragHeld(d.globalPosition),
                  onVerticalDragEnd: (_) => _letGo(),
                  child: SizedBox(
                    width: math.min(110, colW * .6),
                    height: gripH,
                    child: Align(
                      alignment: const Alignment(0, .55),
                      child: Opacity(
                        opacity: slot ? 0 : 1,
                        child: Container(width: 30, height: 4, decoration: BoxDecoration(color: color.withOpacity(.9), borderRadius: BorderRadius.circular(2))),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  /// Barre d'actions du bloc sélectionné, posée SOUS lui au niveau timeline
  /// (au-dessus si le bloc touche le bas de la journée).
  Widget _actionBarPositioned(ColorScheme cs, ScheduleBlock b) {
    final start = _startOf(b);
    final dur = _durOf(b);
    final blockH = (dur / 60 * _hourH).clamp(_minBlockH, 24 * _hourH);
    final below = start / 60 * _hourH + 6 + blockH + 16;
    final link = _linkable(b);
    final fitsBelow = below < 24 * _hourH - (link ? 84 : 44);
    final top = fitsBelow ? below : start / 60 * _hourH + 6 - (link ? 92 : 52);

    Widget btn(IconData icon, String tip, VoidCallback? onTap) => IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(),
          padding: const EdgeInsets.all(6),
          iconSize: 18,
          onPressed: onTap,
          icon: Icon(icon),
        );

    return Positioned(
      top: top,
      left: _leftGutter,
      right: 0,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Material(
          color: cs.surfaceContainerHighest,
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            // WYSIWYG (test) : les miroirs ont la barre complète — leurs
            // modifs sont poussées sur le vrai rendez-vous (_pushMirror).
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                    // Tap sur le label → édition EXACTE heure + durée (les
                    // poignées snappent à 15 min, ici tout est libre).
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: _editable(b) ? () => _editTime(b) : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('${_toHm(start)} · $dur min',
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800)),
                          if (_editable(b)) ...[
                            const SizedBox(width: 3),
                            Icon(Icons.edit_outlined,
                                size: 12,
                                color: cs.onSurface.withOpacity(.55)),
                          ],
                        ]),
                      ),
                    ),
                    btn(
                        b.status == 'done'
                            ? Icons.check_circle
                            : Icons.check_circle_outline,
                        'Fait',
                        () => _toggleDone(b)),
                    if (_isToday &&
                        widget.onLaunch != null &&
                        (b.activityId != null || b.projectId != null))
                      btn(Icons.play_arrow_rounded, 'Lancer', () {
                        setState(() => _selectedId = null);
                        widget.onLaunch!(b);
                      }),
                    if (widget.onOpenSource != null &&
                        (b.activityId != null || b.projectId != null))
                      btn(Icons.open_in_new_rounded, 'Fiche',
                          () => widget.onOpenSource!(b)),
                    btn(Icons.edit_outlined, 'Renommer', () => _rename(b)),
                    if (_isToday)
                      btn(Icons.tune_rounded, 'Renégocier', () {
                        setState(() => _selectedId = null);
                        showRenegotiateSheet(context,
                            logic: widget.logic,
                            block: b,
                            date: widget.date,
                            onLaunch: widget.onLaunch);
                      }),
                    btn(Icons.delete_outline, 'Retirer',
                        () => _deleteSelected(b)),
                  ]),
              if (link)
                InkWell(
                  key: const ValueKey('tl-link-activity'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _pickActivity(b),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 10, 10),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.bolt_rounded, size: 17, color: cs.primary),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(_byId[b.activityId] == null ? 'Associer une activité' : 'Activité : ${_byId[b.activityId]!.name}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// La place où le bloc tenu se posera.
class _SlotPainter extends CustomPainter {
  final Color color;
  final bool filled;
  const _SlotPainter(this.color, {required this.filled});

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(1), const Radius.circular(8));
    if (filled) canvas.drawRRect(r, Paint()..color = color.withValues(alpha: .16));
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color.withValues(alpha: filled ? .9 : .3);
    for (final m in (Path()..addRRect(r)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, math.min(d + 6, m.length)), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_SlotPainter old) => old.color != color || old.filled != filled;
}

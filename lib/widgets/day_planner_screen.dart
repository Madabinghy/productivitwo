import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/planning.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/today_logic.dart' show blockEndMin, blockStartMin;
import 'package:productivitwo_v1/utils/week_capacity.dart' show DayWindow, kDefaultDayWindow;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/widgets/activity_picker.dart';
import 'package:productivitwo_v1/widgets/block_tray.dart';
import 'package:productivitwo_v1/widgets/day_timeline_view.dart';
import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show kHoursActive, kHoursLoss;

/// Planifier une journée depuis « Monter de rang » (maquette validée 2026-12-22) : en tête l'effort visé et ce qu'il
/// manque, dessous la frise du programme où un toucher pose un bloc à l'heure voulue.

/// Le bleu du temps posé au programme (le T de la stratégie, la barre de la journée).
const kPostedBlue = Color(0xFF8FD0FF);
const _onBlue = Color(0xFF06202F);

/// Un jour et l'effort qu'on y vise, en minutes actives.
class DayTarget {
  final DateTime day;
  final int min;
  const DayTarget(this.day, this.min);
}

/// Les lectures et écritures de l'écran (remplacées dans les tests).
class DayPlannerIo {
  final Stream<DailySchedule?> Function(String ymd) stream;
  final Future<void> Function(String ymd, ScheduleBlock block) add;
  final Future<void> Function(String ymd, String blockId) remove;
  final Future<DayWindow> Function() window;

  /// La frise d'un jour ; null = la vraie (`DayTimelineView`).
  final Widget Function(String ymd, void Function(int minute, Future<void> Function() writeTitle) onEmptyTap)? timeline;
  const DayPlannerIo({required this.stream, required this.add, required this.remove, required this.window, this.timeline});

  factory DayPlannerIo.of(FirestoreSync sync) => DayPlannerIo(
        stream: sync.streamDailySchedule,
        add: sync.addScheduleBlock,
        remove: (ymd, id) => sync.updateBlockStatus(ymd, id, 'deleted'),
        window: sync.fetchDayWindow,
      );
}

/// [days] commence à aujourd'hui ; [done] = déjà actif aujourd'hui.
Future<void> showDayPlanner(BuildContext context, AppLogic logic, {required List<DayTarget> days, required int index, required int done, DayPlannerIo? io}) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => DayPlannerScreen(logic: logic, days: days, index: index, done: done, io: io ?? DayPlannerIo.of(FirestoreSync())),
    ));

class DayPlannerScreen extends StatefulWidget {
  final AppLogic logic;
  final List<DayTarget> days;
  final int index, done;
  final DayPlannerIo io;

  /// Tests : l'heure à la place de l'horloge.
  final DateTime? now;
  const DayPlannerScreen({super.key, required this.logic, required this.days, required this.index, required this.done, required this.io, this.now});

  @override
  State<DayPlannerScreen> createState() => _DayPlannerScreenState();
}

class _DayPlannerScreenState extends State<DayPlannerScreen> {
  late int _i = widget.index;
  DayWindow _window = kDefaultDayWindow;
  DailySchedule? _schedule;
  bool _loaded = false, _busy = false;
  StreamSubscription<DailySchedule?>? _sub;
  final _scroll = ScrollController();
  BlockTrayController _tray = BlockTrayController();

  DayTarget get _day => widget.days[_i];
  String get _ymd => planYmd(_day.day);
  bool get _today => _i == 0;
  DateTime get _now => widget.now ?? DateTime.now();

  /// Aujourd'hui, ce qui est passé ne se programme plus.
  int get _fromMin => _today ? _now.difference(_day.day).inMinutes : 0;
  Map<String, Activity> get _byId => {for (final a in widget.logic.state.activities) a.id: a};

  @override
  void initState() {
    super.initState();
    widget.io.window().then((w) {
      if (mounted) setState(() => _window = w);
    }, onError: (_) {});
    _listen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _scroll.dispose();
    _tray.dispose();
    super.dispose();
  }

  void _listen() {
    _sub?.cancel();
    _schedule = null;
    _loaded = false;
    _sub = widget.io.stream(_ymd).listen((s) {
      if (mounted) {
        final was = _loaded ? _covered : null;
        setState(() {
          _schedule = s;
          _loaded = true;
        });
        _tray.setBlocks([...?s?.blocks]);
        // L'effort du jour vient d'être couvert : un petit signe, une fois.
        if (was != null && was < _day.min && _covered >= _day.min) {
          HapticFeedback.heavyImpact();
          UiSounds.play(UiSound.plus);
        }
      }
    });
    // La frise va de minuit à minuit : on ouvre sur 7 h (aujourd'hui, elle va d'elle-même à maintenant).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_today && _scroll.hasClients) _scroll.jumpTo(math.min(700, _scroll.position.maxScrollExtent));
    });
  }

  void _go(int by) => setState(() {
        _i += by;
        final old = _tray;
        _tray = BlockTrayController();
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
        _listen();
      });

  List<ScheduleBlock> get _blocks => [
        for (final b in _schedule?.blocks ?? const <ScheduleBlock>[])
          if (b.status == 'pending' || b.status == 'done') b,
      ];

  int get _covered => (_schedule == null ? 0 : postedActiveMin(_schedule!, _byId, fromMin: _fromMin)) + (_today ? widget.done : 0);

  Future<void> _write(List<ScheduleBlock> blocks, String label) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ymd = _ymd;
    final posted = <String>[];
    final messenger = ScaffoldMessenger.of(context);
    try {
      for (final b in blocks) {
        await widget.io.add(ymd, b);
        posted.add(b.id);
      }
      messenger.showClosingSnackBar(SnackBar(
        content: Text(label),
        action: SnackBarAction(
          label: 'Annuler',
          onPressed: () async {
            for (final id in posted) {
              await widget.io.remove(ymd, id);
            }
          },
        ),
      ));
    } catch (_) {
      messenger.showClosingSnackBar(const SnackBar(content: Text('Pas enregistré : vérifie ta connexion et réessaie.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(int minute, Future<void> Function() writeTitle) async {
    final block = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlockPicker(
          activities: widget.logic.state.activities,
          domains: widget.logic.state.activeDomains,
          sessions: widget.logic.state.sessions,
          day: _day.day,
          minute: minute,
          blocks: _blocks,
          now: _now),
    );
    if (!mounted) return;
    if (block is ScheduleBlock) {
      await _write([block], '${block.title} · ${block.startTime}');
    } else if (block == BlockPicker.kTitle) {
      await writeTitle();
    }
  }

  Future<void> _propose() async {
    final blocks = proposeEffort(blocks: _blocks, window: _window, byId: _byId, target: _day.min, covered: _covered, fromMin: _fromMin);
    if (blocks.isEmpty) {
      ScaffoldMessenger.of(context).showClosingSnackBar(const SnackBar(content: Text('Plus de créneau libre assez long ce jour-là.')));
      return;
    }
    await _write(blocks, '${blocks.length} bloc${blocks.length > 1 ? 's' : ''} posé${blocks.length > 1 ? 's' : ''} · ${spanExact(blocks.fold(0, (a, b) => a + b.durationMin))}');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final name = planDayName(_day.day);
    final target = _day.min, covered = _covered, missing = target - covered;
    final enough = covered >= (target * kProposeRatio).round() - 29;
    final timeline = widget.io.timeline;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(key: const ValueKey('planner-close'), tooltip: 'Fermer', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
        titleSpacing: 0,
        title: Row(children: [
          IconButton(key: const ValueKey('planner-prev'), tooltip: 'Jour précédent', onPressed: _i > 0 && !_busy ? () => _go(-1) : null, icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_today ? 'Aujourd\'hui' : '${name[0].toUpperCase()}${name.substring(1)} ${_day.day.day}',
                  key: const ValueKey('planner-day'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
          ),
          IconButton(key: const ValueKey('planner-next'), tooltip: 'Jour suivant', onPressed: _i < widget.days.length - 1 && !_busy ? () => _go(1) : null, icon: const Icon(Icons.chevron_right_rounded)),
          const SizedBox(width: 48),
        ]),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                    value: target <= 0 ? 1 : (covered / target).clamp(0.0, 1.0), minHeight: 12, color: kPostedBlue, backgroundColor: cs.onSurface.withValues(alpha: .1)),
              ),
              const SizedBox(height: 6),
              Text('${spanExact(covered)} ${_today ? 'faites et posées ' : ''}sur ${spanExact(target)} visées', key: const ValueKey('planner-covered'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              Text(!_loaded ? ' ' : (missing > 0 ? 'il manque ${spanExact(missing)}' : 'effort couvert'),
                  key: const ValueKey('planner-missing'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: missing > 0 ? kHoursLoss : kHoursActive)),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: timeline != null
                  ? timeline(_ymd, _pick)
                  : DayTimelineView(key: ValueKey('planner-$_ymd'), date: _ymd, logic: widget.logic, onEmptyTap: _pick, tray: _tray),
            ),
          ),
          // « Propose-moi » est court et au-dessus de la réserve : le bas de l'écran est au pouce.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FilledButton.icon(
                key: const ValueKey('planner-propose'),
                style: FilledButton.styleFrom(backgroundColor: kPostedBlue, foregroundColor: _onBlue, minimumSize: const Size.fromHeight(42)),
                onPressed: !_loaded || _busy || enough ? null : _propose,
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text('Propose-moi la journée', style: TextStyle(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 3),
              Text(enough && _loaded ? 'Assez posé : garde de l\'air pour le reste.' : 'S\'arrête à 80 % de l\'effort visé, pour garder de l\'air.',
                  key: const ValueKey('planner-hint'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: mute)),
            ]),
          ),
          BlockTray(key: ValueKey('planner-tray-$_ymd'), controller: _tray, logic: widget.logic, date: _ymd, now: widget.now),
        ]),
      ),
    );
  }
}

/// « Mardi à 17:00, tu poses quoi ? » : heure et durée réglables, Deep work, Petites choses, tes activités les plus
/// chronométrées, toutes les autres, ou un titre libre. Renvoie le bloc, ou [kTitle].
class BlockPicker extends StatefulWidget {
  static const kTitle = 'title';
  final List<Activity> activities;
  final List<Domain> domains;
  final List<Session> sessions;
  final DateTime day, now;
  final int minute;
  final List<ScheduleBlock> blocks;

  /// Web : « Composer le bloc » rend un bloc sans titre (heure et durée choisies), à remplir dans la fenêtre complète.
  final bool compose;
  const BlockPicker({super.key, this.compose = false, required this.activities, required this.domains, required this.sessions, required this.day, required this.minute, required this.blocks, required this.now});

  @override
  State<BlockPicker> createState() => _BlockPickerState();
}

class _BlockPickerState extends State<BlockPicker> {
  late int _start = widget.minute.clamp(0, 24 * 60 - 15);

  /// Null = la durée habituelle de ce qu'on pose.
  int? _length;

  /// La durée habituelle s'arrête au bloc suivant ; une durée choisie est gardée telle quelle.
  int _lengthFor(int usual) {
    if (_length != null) return _length!;
    var room = 24 * 60 - _start;
    for (final b in widget.blocks) {
      final s = blockStartMin(b);
      if (s > _start && blockEndMin(b) > s) room = math.min(room, s - _start);
    }
    return math.max(15, math.min(usual, room));
  }

  void _time(String kind) => Navigator.pop(
      context,
      ScheduleBlock(
          startTime: hmOf(_start), durationMin: _lengthFor(timeBlockDefaultMin(kind)), title: kTimeBlockLabels[kind]!, category: timeBlockCategory(kind), timeBlock: kind));

  void _activity(Activity a) =>
      Navigator.pop(context, ScheduleBlock(startTime: hmOf(_start), durationMin: _lengthFor(60), title: a.name, category: 'personal', activityId: a.id));

  Future<void> _all() async {
    final acts = [for (final a in widget.activities) if (!a.isHabit && !a.deleted) a];
    final id = await showActivityPicker(context, activities: acts, domains: widget.domains, title: 'Quelle activité à ${hmOf(_start)} ?');
    final a = acts.where((x) => x.id == id).firstOrNull;
    if (a != null && mounted) _activity(a);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = planDayName(widget.day);
    final often = frequentActivities(widget.sessions, widget.activities, widget.now);
    Widget choice(String key, String label, VoidCallback go, {Color? color}) => Material(
          color: (color ?? cs.onSurface).withValues(alpha: color == null ? .07 : .2),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: ValueKey(key),
            borderRadius: BorderRadius.circular(12),
            onTap: go,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Align(alignment: Alignment.centerLeft, child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
              ),
            ),
          ),
        );
    final choices = [
      choice('pick-deep', kTimeBlockLabels['deep']!, () => _time('deep'), color: kTimeBlockColors['deep']),
      choice('pick-small', kTimeBlockLabels['small']!, () => _time('small'), color: kTimeBlockColors['small']),
      for (final a in often) choice('pick-${a.id}', a.name, () => _activity(a)),
    ];
    Widget step(String key, String tip, IconData icon, int by) =>
        IconButton.filledTonal(key: ValueKey(key), tooltip: tip, onPressed: () => setState(() => _start = (_start + by).clamp(0, 24 * 60 - 15)), icon: Icon(icon));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child: Text('${name[0].toUpperCase()}${name.substring(1)} à ${hmOf(_start)}', key: const ValueKey('pick-title'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          step('pick-earlier', '15 min plus tôt', Icons.remove_rounded, -15),
          step('pick-later', '15 min plus tard', Icons.add_rounded, 15),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 2, children: [
          for (final m in const [null, 30, 45, 60, 90, 120, 180])
            ChoiceChip(
                key: ValueKey('pick-len-${m ?? 0}'),
                showCheckmark: false,
                label: Text(m == null ? 'Durée habituelle' : spanExact(m)),
                selected: _length == m,
                onSelected: (_) => setState(() => _length = m)),
        ]),
        const SizedBox(height: 10),
        for (var i = 0; i < choices.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(child: choices[i]),
              const SizedBox(width: 8),
              Expanded(child: i + 1 < choices.length ? choices[i + 1] : const SizedBox()),
            ]),
          ),
        if (widget.compose)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: OutlinedButton.icon(
              key: const ValueKey('pick-compose'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), alignment: Alignment.centerLeft),
              onPressed: () => Navigator.pop(context, ScheduleBlock(startTime: hmOf(_start), durationMin: _lengthFor(60), title: '')),
              icon: const Icon(Icons.layers_outlined, size: 18),
              label: const Text('Composer : mode, activité, projet, titre'),
            ),
          ),
        Wrap(children: [
          TextButton(key: const ValueKey('pick-all'), onPressed: _all, child: const Text('Toutes les activités ›')),
          if (!widget.compose) TextButton(key: const ValueKey('pick-write'), onPressed: () => Navigator.pop(context, BlockPicker.kTitle), child: const Text('Écrire un titre, une tâche ›')),
        ]),
      ]),
    );
  }
}

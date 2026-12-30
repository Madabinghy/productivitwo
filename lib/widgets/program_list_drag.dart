import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/utils/block_push.dart';
import 'package:productivitwo_v1/utils/challenge_reminders.dart';
import 'package:productivitwo_v1/utils/duration_fmt.dart';
import 'package:productivitwo_v1/utils/interventions.dart' show isMilestoneTask;
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isSleepBlock;
import 'package:productivitwo_v1/utils/today_logic.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/widgets/block_tray.dart';
import 'package:productivitwo_v1/widgets/daily_schedule_view.dart';
import 'package:productivitwo_v1/widgets/day_timeline_view.dart' show DayTimelineIo;

/// Glisser dans la LISTE du programme (maquette validée 2026-12-30) : maintenir un bloc le décolle ; lâché sur un
/// « 45 min libre » il remplit ce trou, entre deux lignes il s'y insère et les autres changent d'heure, sur la réserve
/// du bas il s'enlève. Mêmes gestes, mêmes règles et mêmes écritures que la frise (`day_timeline_view.dart`).

const kChangedHour = Color(0xFFFFD479);

/// Une ligne de la liste, dans l'ordre affiché : un bloc, ou le trou qui le précède.
typedef ListRow = ({String id, ({int start, int end})? gap});

/// L'appui maintenu d'une ligne, qui laisse la coche et les boutons à leur propre doigt.
class _Hold extends LongPressGestureRecognizer {
  _Hold(this.skipped) : super(duration: const Duration(milliseconds: 190));
  final bool Function(int pointer) skipped;
  @override
  bool isPointerAllowed(PointerDownEvent event) => !skipped(event.pointer) && super.isPointerAllowed(event);
}

/// Le bloc tenu flotte au-dessus du doigt.
const kGhostLift = 48.0;

mixin ProgramListDrag on State<DailyScheduleView> implements DayDropTarget {
  // ── Fourni par la liste ──
  DayTimelineIo get dragIo;
  List<ScheduleBlock> get dragBlocks;
  GlobalKey rowKey(String id);
  Color dragColorOf(ScheduleBlock b, ColorScheme cs);
  void addDragged(ScheduleBlock b);
  void redrawDay();

  /// Toucher sans glisser : la ligne s'ouvre.
  void openRow(ScheduleBlock b);

  /// « Pourquoi ? » d'un bloc d'aujourd'hui.
  Future<void> askRemove(ScheduleBlock b);

  /// Lignes affichées, posées à chaque dessin.
  List<ListRow> dragRows = const [];

  ScheduleBlock? _held;
  bool _heldNew = false, _moved = false, _over = false, _armed = false;
  Offset _from = Offset.zero, _ptr = Offset.zero;
  double _grabDy = 0;
  PushPlan? _plan;
  ListRow? _aim;
  bool _after = false;
  OverlayEntry? _ghost;
  Timer? _scroller;
  int? _skip;
  String? _shakeId;
  int _shakeN = 0;
  DateTime _lastTick = DateTime(0);
  DayWindow _window = kDefaultDayWindow;
  final _fresh = <String>{};
  final _gapKeys = <String, GlobalKey>{};
  final _areaKey = GlobalKey();
  final _late = <VoidCallback>[];
  Future<void> _writes = Future.value();

  bool get canDrag => widget.tray != null && !widget.onlyToDo;
  bool get dragging => _held != null;
  bool isHeld(ScheduleBlock b) => _held?.id == b.id;

  void attachDrag() {
    if (!canDrag) return;
    widget.tray!.target = this;
    dragIo.window().then((w) => _window = w, onError: (_) => _window);
  }

  void swapTray(BlockTrayController? old) {
    if (old == widget.tray) return;
    if (old?.target == this) old!.target = null;
    if (canDrag) widget.tray!.target = this;
    tellTray();
  }

  void detachDrag() {
    _scroller?.cancel();
    _ghost?.remove();
    _ghost = null;
    final tray = widget.tray;
    if (tray == null || tray.target != this) return;
    tray.target = null;
    if (_held != null) WidgetsBinding.instance.addPostFrameCallback((_) => tray.setRemoving(false));
  }

  void tellTray() {
    if (!canDrag) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.tray?.setBlocks([...dragBlocks]);
    });
  }

  /// Une lecture arrivée pendant un geste attend que le bloc soit posé.
  void whenDropped(VoidCallback take) => _held == null ? take() : _late.add(take);

  // ── Ce que la liste montre pendant le geste ──

  /// Début affiché : celui qu'aurait la journée si on lâchait là.
  int startShown(ScheduleBlock b) {
    final p = _plan;
    if (p == null) return blockStartMin(b);
    return isHeld(b) ? p.start : (p.moved[b.id] ?? blockStartMin(b));
  }

  int durShown(ScheduleBlock b) => _plan != null && isHeld(b) ? _plan!.dur : b.durationMin;
  bool hourChanged(ScheduleBlock b) => _plan != null && (startShown(b) != blockStartMin(b) || durShown(b) != b.durationMin);

  // ── Règles du jour ──

  bool get _today => widget.logic.isLivedToday(widget.date);
  int get _floor {
    final open = widget.logic.dayStartMin;
    return _today ? math.max(open, (livedNowMin(DateTime.now(), open) + 4) ~/ 5 * 5) : open;
  }

  bool _isSession(ScheduleBlock b) =>
      b.taskId != null && widget.logic.currentProjects.any((p) => p.tasks.any((t) => t.id == b.taskId && isMilestoneTask(t)));

  bool isFixed(ScheduleBlock b) {
    final start = blockStartMin(b);
    return b.status == 'done' ||
        b.gcalEventId != null ||
        b.kind != 'normal' ||
        b.isPrep ||
        b.dayOffset > 0 ||
        start + b.durationMin > 24 * 60 ||
        (_today && start < livedNowMin(DateTime.now(), widget.logic.dayStartMin)) ||
        isSleepBlock(b, {for (final a in widget.logic.state.activities) a.id: a}) ||
        _isSession(b);
  }

  List<PushSpan> get _spans => [
        for (final b in dragBlocks)
          if (b.status != 'deleted' && b.status != 'skipped') PushSpan(b.id, blockStartMin(b), b.durationMin, fixed: isFixed(b)),
      ];

  // ── Le geste ──

  void _shake(ScheduleBlock b) {
    HapticFeedback.lightImpact();
    setState(() {
      _shakeId = b.id;
      _shakeN++;
    });
    widget.tray?.say(b.status == 'done'
        ? 'Déjà fait : il reste où il est'
        : b.gcalEventId != null || _isSession(b)
            ? 'Un rendez-vous ne bouge pas, les blocs le contournent'
            : 'Il ne se glisse pas : touche-le pour changer son heure');
  }

  void _grab(ScheduleBlock b, Offset global, {required bool isNew, double grabDy = 28}) {
    if (_held != null) return;
    _held = b;
    _heldNew = isNew;
    _from = _ptr = global;
    _grabDy = grabDy.clamp(0, 56);
    _moved = _armed = _over = false;
    _plan = null;
    _aim = null;
    HapticFeedback.mediumImpact();
    _ghost = OverlayEntry(builder: _ghostWidget);
    Overlay.of(context, rootOverlay: true).insert(_ghost!);
    if (!isNew) widget.tray?.setRemoving(true);
    _scroller = Timer.periodic(const Duration(milliseconds: 16), (_) => _edgeScroll());
    setState(() {});
    _replan();
  }

  void _dragHeld(Offset global) {
    if (_held == null) return;
    _ptr = global;
    if ((_ptr - _from).distance > 6) _moved = true;
    _replan();
  }

  Rect? _rectOf(ListRow r) {
    final box = (r.gap == null ? rowKey(r.id) : _gapKeys[r.id])?.currentContext?.findRenderObject();
    return box is RenderBox && box.attached ? box.localToGlobal(Offset.zero) & box.size : null;
  }

  /// La ligne sous le doigt (la plus proche en dehors), et ce qu'y lâcher donnerait.
  (PushPlan?, ListRow?, bool) _target(ScheduleBlock b) {
    final y = _ptr.dy, spans = _spans, from = _floor;
    final others = [for (final s in spans) if (s.id != b.id) s];
    if (dragRows.isEmpty) {
      final at = firstFree(others, b.durationMin, from: from, open: _window.startMin, close: _window.endMin);
      return (at == null ? null : PushPlan(at, b.durationMin, const {}), null, false);
    }
    var best = -1;
    var far = double.infinity;
    Rect? rect;
    for (var i = 0; i < dragRows.length; i++) {
      final r = _rectOf(dragRows[i]);
      if (r == null) continue;
      final d = y < r.top ? r.top - y : math.max(0.0, y - r.bottom);
      if (d < far) (best, far, rect) = (i, d, r);
    }
    if (best < 0 || rect == null) return (null, null, false);
    (PushPlan?, ListRow?, bool) inGap(ListRow g) => (dropInGap(others, g.gap!, b.durationMin, from: from), g, false);
    final row = dragRows[best];
    if (row.gap != null) return inGap(row);
    if (row.id == b.id) return (null, null, false);
    final after = y > rect.center.dy;
    final n = after ? best + 1 : best - 1;
    final near = n >= 0 && n < dragRows.length ? dragRows[n] : null;
    // Toujours à sa place : juste au-dessus ou juste en dessous de lui-même.
    if (near != null && near.gap == null && near.id == b.id) return (null, null, false);
    final span = spans.where((s) => s.id == row.id).firstOrNull;
    if (span != null && span.fixed && near?.gap != null) return inGap(near!);
    final plan = dropBeside(spans, PushSpan(b.id, blockStartMin(b), b.durationMin), row.id, after: after, from: from);
    if (plan == null && near?.gap != null) return inGap(near!);
    return (plan, row, after);
  }

  void _replan() {
    final b = _held;
    if (b == null || !mounted) return;
    final over = widget.tray?.contains(_ptr) ?? false;
    final (plan, aim, after) = over || !_moved ? (null, null, false) : _target(b);
    if (!_heldNew) widget.tray?.setRemoving(true, over: over);
    final changed = plan?.start != _plan?.start || plan?.dur != _plan?.dur || over != _over || aim != _aim || after != _after;
    if (changed) {
      HapticFeedback.selectionClick();
      final t = DateTime.now();
      if (plan != null && t.difference(_lastTick).inMilliseconds > 45) {
        _lastTick = t;
        UiSounds.play(UiSound.blockTick);
      }
      setState(() {
        _plan = plan;
        _aim = aim;
        _after = after;
        _over = over;
      });
    }
    _ghost?.markNeedsBuild();
  }

  /// Près du haut ou du bas de l'écran, la liste défile toute seule.
  void _edgeScroll() {
    final sc = mounted ? Scrollable.maybeOf(context) : null;
    final box = sc?.context.findRenderObject();
    if (sc == null || box is! RenderBox || _held == null || !_moved || _over) return;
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _replan());
  }

  void _letGo({bool cancel = false}) {
    final b = _held;
    if (b == null) return;
    final plan = _plan, over = _over, isNew = _heldNew, moved = _moved, aimed = _aim != null || dragRows.isEmpty;
    _scroller?.cancel();
    _ghost?.remove();
    _ghost = null;
    _held = null;
    _plan = null;
    _aim = null;
    _over = false;
    widget.tray?.setRemoving(false);
    final late = [..._late];
    _late.clear();
    for (final f in late) {
      f();
    }
    setState(() {});
    if (cancel) return;
    // Une lecture vient peut-être de remplacer les blocs : on repart de celui d'aujourd'hui.
    final now = isNew ? b : dragBlocks.where((x) => x.id == b.id).firstOrNull;
    if (now == null) return;
    if (over) {
      if (!isNew) _remove(now);
    } else if (!moved) {
      if (!isNew) openRow(now);
    } else if (plan != null) {
      final still = !isNew && plan.moved.isEmpty && plan.start == blockStartMin(now) && plan.dur == now.durationMin;
      if (!still) _commit(now, plan, isNew: isNew);
    } else if (aimed) {
      HapticFeedback.lightImpact();
      widget.tray?.say('Pas de place ici : rien n\'a bougé');
    }
  }

  @override
  void dragNew(ScheduleBlock block, Offset global) => _grab(block, global, isNew: true);
  @override
  void dragTo(Offset global) => _dragHeld(global);
  @override
  void drop() => _letGo();
  @override
  void cancelDrag() => _letGo(cancel: true);

  @override
  void placeFirstFree(ScheduleBlock block) {
    final at = firstFree(_spans, block.durationMin, from: _floor, open: _window.startMin, close: _window.endMin);
    if (at == null) {
      HapticFeedback.lightImpact();
      widget.tray?.say('Plus de créneau de ${spanExact(block.durationMin)} libre ce jour-là');
      return;
    }
    _commit(block, PushPlan(at, block.durationMin, const {}), isNew: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = mounted ? rowKey(block.id).currentContext : null;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: .4, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    });
  }

  Future<void> _save(Future<void> Function() write) {
    final next = _writes.then((_) => write());
    _writes = next.catchError((_) {});
    return next.catchError((_) {
      if (mounted) widget.tray?.say('Pas enregistré : vérifie ta connexion');
    });
  }

  static String _hm(int min) => '${(min ~/ 60 % 24).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}';

  void _commit(ScheduleBlock b, PushPlan plan, {required bool isNew}) {
    final before = <String, (String, int)>{}, after = <String, (String, int)>{};
    void set(ScheduleBlock x, int start, int dur) {
      before[x.id] = (x.startTime, x.durationMin);
      x.startTime = _hm(start);
      x.durationMin = dur;
      after[x.id] = (x.startTime, dur);
      cancelChallengeNotifications(x);
    }

    final wanted = b.durationMin;
    for (final x in dragBlocks) {
      final to = plan.moved[x.id];
      if (to != null) set(x, to, x.durationMin);
    }
    if (isNew) {
      b.startTime = _hm(plan.start);
      b.durationMin = plan.dur;
      addDragged(b);
      _fresh.add(b.id);
    } else {
      set(b, plan.start, plan.dur);
    }
    redrawDay();
    HapticFeedback.mediumImpact();
    UiSounds.play(UiSound.blockDrop);
    final date = widget.date, io = dragIo;
    final add = isNew ? ScheduleBlock.from(b.toJson()) : null;
    _save(() => io.place(date, after, add: add));
    final n = plan.moved.length;
    widget.tray?.say(
        [
          '${b.title} à ${b.startTime}',
          if (plan.dur < wanted) 'ajusté au trou : ${fmtMin(plan.dur)}',
          if (n > 0) n == 1 ? '1 bloc a changé d\'heure' : '$n blocs ont changé d\'heure',
        ].join(' · '),
        undo: () {
          for (final x in dragBlocks) {
            final t = before[x.id];
            if (t == null) continue;
            x.startTime = t.$1;
            x.durationMin = t.$2;
          }
          if (isNew) _statusOf(b.id, 'deleted');
          if (mounted) redrawDay();
          if (before.isNotEmpty) _save(() => io.place(date, before));
          if (isNew) _save(() => io.setStatus(date, b.id, 'deleted'));
        });
  }

  void _statusOf(String id, String status) {
    for (final x in dragBlocks) {
      if (x.id == id) x.status = status;
    }
  }

  /// Posé à l'instant, ou un jour à venir : enlevé tout de suite, annulable. Un bloc d'aujourd'hui passe par
  /// « Pourquoi ? ».
  Future<void> _remove(ScheduleBlock b) async {
    final future = widget.date.compareTo(widget.logic.livedTodayYmd) > 0;
    if (!future && !_fresh.contains(b.id)) return askRemove(b);
    final was = b.status, date = widget.date, io = dragIo;
    b.status = 'deleted';
    redrawDay();
    HapticFeedback.lightImpact();
    cancelChallengeNotifications(b);
    _save(() => io.setStatus(date, b.id, 'deleted'));
    widget.tray?.say('${b.title} : enlevé', undo: () {
      _statusOf(b.id, was);
      if (mounted) redrawDay();
      _save(() => io.setStatus(date, b.id, was));
    });
  }

  // ── Dessin ──

  /// Toute la liste : la largeur du bloc décollé.
  Widget dragArea(Widget child) => KeyedSubtree(key: _areaKey, child: child);

  /// Coche, ▶ et grands boutons gardent leur doigt, même appuyé longtemps.
  Widget ownFinger(Widget child) => canDrag ? Listener(onPointerDown: (e) => _skip = e.pointer, child: child) : child;

  /// Une ligne de bloc : l'appui maintenu, la place laissée vide, le trait d'insertion.
  Widget dragRow(ScheduleBlock b, Widget child, {required bool open}) {
    if (!canDrag) return child;
    final cs = Theme.of(context).colorScheme;
    final aimed = _aim != null && _aim!.gap == null && _aim!.id == b.id;
    final body = RawGestureDetector(
      gestures: {
        if (!open)
          _Hold: GestureRecognizerFactoryWithHandlers<_Hold>(
              () => _Hold((p) => p == _skip),
              (r) => r
                ..onLongPressStart = ((d) => isFixed(b) ? _shake(b) : _grab(b, d.globalPosition, isNew: false, grabDy: d.localPosition.dy))
                ..onLongPressMoveUpdate = ((d) => _dragHeld(d.globalPosition))
                ..onLongPressEnd = ((_) => _letGo())),
      },
      child: TweenAnimationBuilder<double>(
        key: ValueKey(_shakeId == b.id ? _shakeN : 0),
        tween: Tween(begin: _shakeId == b.id ? 0 : 1, end: 1),
        duration: const Duration(milliseconds: 380),
        builder: (_, t, child) => Transform.translate(offset: Offset(math.sin(t * math.pi * 6) * 6 * (1 - t), 0), child: child),
        child: AnimatedOpacity(opacity: isHeld(b) ? .25 : 1, duration: const Duration(milliseconds: 120), child: child),
      ),
    );
    return Stack(clipBehavior: Clip.none, children: [
      // Un appel ou une alerte du téléphone coupe le geste : rien ne reste en l'air.
      Listener(onPointerCancel: (_) => _letGo(cancel: true), child: body),
      if (aimed)
        Positioned(
          left: 0,
          right: 0,
          top: _after ? null : -12,
          bottom: _after ? -12 : null,
          height: 24,
          child: IgnorePointer(child: _insertLine(cs)),
        ),
    ]);
  }

  Widget _insertLine(ColorScheme cs) {
    final p = _plan;
    final color = p == null ? cs.error : dragColorOf(_held!, cs);
    return Row(key: const ValueKey('drop-line'), children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
        child: Text(p == null ? 'pas de place ici' : _hm(p.start),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _on(color))),
      ),
      Expanded(child: Container(height: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)))),
    ]);
  }

  static Color _on(Color c) => ThemeData.estimateBrightnessForColor(c) == Brightness.dark ? Colors.white : const Color(0xFF10201A);

  /// Un trou de la liste : pendant un geste, il montre qu'il peut recevoir le bloc.
  Widget dragGap(String nextId, ({int start, int end}) gap, Widget idle) {
    if (!canDrag) return idle;
    final key = _gapKeys.putIfAbsent(nextId, GlobalKey.new);
    final b = _held;
    if (b == null) return KeyedSubtree(key: key, child: idle);
    final cs = Theme.of(context).colorScheme;
    final color = dragColorOf(b, cs);
    final aimed = _aim?.gap != null && _aim!.id == nextId, p = _plan;
    final on = aimed && p != null;
    return KeyedSubtree(
      key: key,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: color.withValues(alpha: on ? .9 : .08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: on ? 1 : .55), width: 1.5),
        ),
        child: Text(
          on
              ? '${_hm(p.start)} → ${_hm(p.start + p.dur)}${p.dur < b.durationMin ? ' · raccourci à ${fmtMin(p.dur)}' : ''}'
              : '${fmtMin(gap.end - gap.start)} libre',
          key: on ? const ValueKey('drop-gap') : null,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? _on(color) : cs.onSurface.withValues(alpha: .7)),
        ),
      ),
    );
  }

  /// Le bloc décollé, sous le doigt, avec ses heures en direct.
  Widget _ghostWidget(BuildContext _) {
    final b = _held;
    final area = mounted ? _areaKey.currentContext?.findRenderObject() : null;
    if (b == null || area is! RenderBox) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = _over ? cs.error : dragColorOf(b, cs);
    final p = _plan;
    final line = _over
        ? (_heldNew ? 'Glisse-le vers ta journée' : 'Lâche pour l\'enlever')
        : p != null
            ? '${_hm(p.start)} → ${_hm(p.start + p.dur)}'
            : _aim != null
                ? 'Pas de place ici'
                : _heldNew
                    ? spanExact(b.durationMin)
                    : '${b.startTime} → ${_hm(blockEndMin(b))}';
    return Positioned(
      left: area.localToGlobal(Offset.zero).dx + 24 + (_ptr.dx - _from.dx) * .25,
      // Au-dessus du doigt : le trait d'insertion et le trou visé restent visibles dessous.
      top: _ptr.dy - _grabDy - kGhostLift,
      width: math.max(120, area.size.width - 48),
      height: 56,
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
                  alignment: Alignment.centerLeft,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(b.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(line, key: const ValueKey('ghost-line'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

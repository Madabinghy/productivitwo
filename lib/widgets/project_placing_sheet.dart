import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/utils/lived_day.dart' show ymdDashOf;
import 'package:productivitwo_v1/utils/planning.dart' show PlanGap;
import 'package:productivitwo_v1/utils/project_placing.dart';
import 'package:productivitwo_v1/utils/today_logic.dart' show blockEndMin, blockStartMin, overlapColumns;
import 'package:productivitwo_v1/utils/week_capacity.dart' show DayWindow, kDefaultDayWindow;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/widgets/remove_block_sheet.dart' show RemoveBlockChoice;

/// Le bleu du temps posé au programme.
const _blue = Color(0xFF8FD0FF);
const _onBlue = Color(0xFF06202F);

/// Les lectures et écritures (remplacées dans les tests).
class PlacingIo {
  final Future<List<DailySchedule>> Function(String from, String to) range;
  final Stream<DailySchedule?> Function(String ymd) day;
  final Future<DayWindow> Function() window;
  final Future<void> Function(String ymd, ScheduleBlock block) add;
  final Future<void> Function(String ymd, String id, String start, int dur) retime;

  /// [moved] : le bloc quitte ce jour pour un autre (il ne compte pas comme raté).
  final Future<void> Function(String ymd, String id, String status, {bool moved}) status;

  /// Enlève un bloc pour cette raison, ou le remet ([on] = false).
  final Future<void> Function(String ymd, String id, RemoveBlockChoice why, bool on) drop;
  const PlacingIo(
      {required this.range, required this.day, required this.window, required this.add, required this.retime, required this.status, required this.drop});

  factory PlacingIo.of(FirestoreSync s) => PlacingIo(
        range: s.fetchDailySchedulesRange,
        day: s.streamDailySchedule,
        window: s.fetchDayWindow,
        add: (ymd, b) => s.placeScheduleBlocks(ymd, const {}, add: b),
        retime: (ymd, id, start, dur) => s.placeScheduleBlocks(ymd, {id: (start, dur)}),
        status: (ymd, id, status, {bool moved = false}) async {
          await s.updateBlockStatus(ymd, id, status);
          if (moved) await s.updateBlockSkipReason(ymd, id, 'reporte');
        },
        drop: (ymd, id, why, on) => switch (why) {
          RemoveBlockChoice.letGo => s.setBlockLetGo(ymd, id, on),
          RemoveBlockChoice.prevented => s.setBlockCancelled(ymd, id, on),
          _ => s.updateBlockStatus(ymd, id, on ? 'deleted' : 'pending'),
        },
      );
}

/// Le programme d'aujourd'hui en direct, et celui des jours à venir.
Map<DateTime, List<ScheduleBlock>> placedDays(AppLogic logic) =>
    {...logic.aheadBlocks, if (logic.todayBlocks.isNotEmpty) logic.livedToday: logic.todayBlocks};

/// Relit les 60 jours à venir.
Future<void> loadAhead(AppLogic logic, PlacingIo io) async {
  final today = logic.livedToday;
  try {
    final list = await io.range(ymdDashOf(today), ymdDashOf(today.add(const Duration(days: 60))));
    logic.aheadBlocks = {for (final d in list) DateTime.parse(d.date): d.blocks};
  } catch (e) {
    debugPrint('programme des jours illisible : $e');
  }
}

/// Ce qui a été choisi.
class Placing {
  final DateTime day;
  final int start, dur;

  /// « Retirer du programme ».
  final bool removed;
  const Placing(this.day, this.start, this.dur, {this.removed = false});
}

/// La ligne du projet en cours : quand l'action est prévue, et le geste pour la placer.
class PlacingLine extends StatelessWidget {
  final String text;

  /// L'action placée là.
  final String? sub;
  final bool placed;
  final String? action;
  final VoidCallback? onTap;
  const PlacingLine({super.key, required this.text, this.sub, this.placed = false, this.action, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = placed ? cs.primary : (cs.brightness == Brightness.dark ? _blue : const Color(0xFF1F6FA8));
    return Material(
      key: ValueKey(placed ? 'project-placed' : 'project-placing'),
      color: c.withValues(alpha: .08),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.withValues(alpha: .35))),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              Icon(Icons.schedule_rounded, size: 20, color: c),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                  if (sub != null)
                    Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.3, color: cs.onSurface.withValues(alpha: .7))),
                ]),
              ),
              if (action != null) ...[
                const SizedBox(width: 8),
                Text(action!, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// « Quand ? » : un jour, une durée, et la journée où poser le bloc. Null = refermé sans rien changer.
Future<Placing?> showPlacingSheet(BuildContext context,
        {required String title, required DateTime today, required int nowMin, required PlacingIo io, PlacedBlock? current, int dur = 45, Color? Function(ScheduleBlock)? colorOf}) =>
    showModalBottomSheet<Placing>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _PlacingSheet(title: title, today: today, nowMin: nowMin, io: io, current: current, dur: dur, colorOf: colorOf),
    );

class _PlacingSheet extends StatefulWidget {
  final String title;
  final DateTime today;
  final int nowMin;
  final PlacingIo io;
  final PlacedBlock? current;
  final int dur;
  final Color? Function(ScheduleBlock)? colorOf;
  const _PlacingSheet({required this.dur, required this.title, required this.today, required this.nowMin, required this.io, this.current, this.colorOf});

  @override
  State<_PlacingSheet> createState() => _PlacingSheetState();
}

class _PlacingSheetState extends State<_PlacingSheet> {
  late DateTime _day = widget.current?.day ?? widget.today;
  late int _dur = widget.current?.block.durationMin ?? widget.dur;
  DayWindow? _window;
  List<ScheduleBlock>? _blocks;
  bool _failed = false;
  int? _start;

  /// L'heure choisie était prise : on dit où le bloc est allé.
  String? _note;

  final _scroll = ScrollController();
  final _viewKey = GlobalKey(), _dayKey = GlobalKey();

  /// Pendant le glisser : où le doigt tient le bloc, et où il est.
  double? _grab;
  Offset _finger = Offset.zero;
  Timer? _edge;

  /// À l'ouverture, aujourd'hui plein = on passe tout seul à demain, une fois.
  late bool _mayJump = widget.current == null;
  StreamSubscription<DailySchedule?>? _sub;

  DateTime _plus(int n) => DateTime(widget.today.year, widget.today.month, widget.today.day + n);
  String? get _moving => widget.current?.day == _day ? widget.current?.block.id : null;
  List<PlanGap> get _gaps =>
      placingGaps(_blocks ?? const [], _window ?? kDefaultDayWindow, fromMin: _day == widget.today ? widget.nowMin : 0, moving: _moving);

  @override
  void initState() {
    super.initState();
    widget.io.window().catchError((_) => kDefaultDayWindow).then((w) {
      if (!mounted) return;
      setState(() => _window = w);
      _settle();
    });
    _listen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _edge?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _listen() {
    _sub?.cancel();
    _blocks = null;
    _start = null;
    _note = null;
    _failed = false;
    _sub = widget.io.day(ymdDashOf(_day)).listen((s) {
      if (!mounted) return;
      setState(() => _blocks = [
            for (final b in s?.blocks ?? const <ScheduleBlock>[])
              if (b.status == 'pending' || b.status == 'done') b,
          ]..sort((a, b) => blockStartMin(a).compareTo(blockStartMin(b))));
      _settle();
    }, onError: (_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  /// Garde l'heure choisie tant qu'elle tient, sinon la plus proche ; sans choix, une heure raisonnable.
  void _settle() {
    if (_blocks == null || _window == null) return;
    final b = _moving == null ? null : widget.current!.block;
    final keep = _start ?? (b == null ? null : blockStartMin(b));
    final start = keep != null ? nearestStart(_gaps, _dur, keep) : firstStart(_gaps, _dur, _window!);
    final full = start == null || start + _dur > _window!.endMin;
    if (_mayJump && full && _day == widget.today) {
      _mayJump = false;
      _setDay(_plus(1));
      return;
    }
    _mayJump = false;
    final first = _start == null;
    setState(() => _start = start);
    if (first) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(jump: true));
  }

  // ── La journée ──────────────────────────────────────────────────────────────
  static const _hour = 46.0;
  int get _top => (_day == widget.today ? widget.nowMin.clamp(placingDayStart(_window!), 23 * 60) : placingDayStart(_window!)) ~/ 60 * 60;
  double _y(int min) => 10 + (min - _top) * _hour / 60;
  int _minAt(double y) => _top + ((y - 10) * 60 / _hour).round();

  /// Amène le bloc au tiers de la journée visible.
  void _reveal({bool jump = false}) {
    final s = _start;
    if (!mounted || s == null || !_scroll.hasClients) return;
    final pos = _scroll.position;
    final y = _y(s), h = pos.viewportDimension;
    if (!jump && y > pos.pixels + 8 && y + _dur * _hour / 60 < pos.pixels + h - 8) return;
    final to = (y - h / 3).clamp(0.0, pos.maxScrollExtent);
    jump ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  void _moveTo(int wanted) {
    final s = nearestStart(_gaps, _dur, wanted);
    if (s == null || s == _start) return;
    HapticFeedback.selectionClick();
    UiSounds.play(UiSound.blockTick);
    setState(() {
      _start = s;
      _note = null;
    });
  }

  void _follow() {
    final box = _dayKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || _grab == null) return;
    _moveTo((_minAt(box.globalToLocal(_finger).dy - _grab!) / 15).round() * 15);
  }

  /// Le doigt près d'un bord : la journée défile sous lui.
  void _scrollAtEdge() {
    final view = _viewKey.currentContext?.findRenderObject() as RenderBox?;
    if (view == null || !_scroll.hasClients) return;
    final y = view.globalToLocal(_finger).dy;
    final by = y < 36 ? -6.0 : (y > view.size.height - 36 ? 6.0 : 0.0);
    final to = (_scroll.offset + by).clamp(0.0, _scroll.position.maxScrollExtent);
    if (by == 0 || to == _scroll.offset) return;
    _scroll.jumpTo(to);
    _follow();
  }

  void _dragEnd() {
    _edge?.cancel();
    setState(() => _grab = null);
  }

  Future<void> _pickTime() async {
    final s = _start ?? kPlacingFromMin;
    final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: s ~/ 60 % 24, minute: s % 60),
        helpText: 'À quelle heure ?',
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!));
    if (t == null || !mounted) return;
    final wanted = t.hour * 60 + t.minute;
    final got = nearestStart(_gaps, _dur, wanted);
    if (got == null) return;
    setState(() {
      _start = got;
      _note = got == wanted ? null : '${clockOf(wanted)} n\'est pas libre : ${clockOf(got)} est au plus près.';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _setDay(DateTime d) {
    if (d == _day) return;
    setState(() {
      _day = d;
      _listen();
    });
  }

  void _setDur(int m) {
    setState(() => _dur = m);
    _settle();
  }

  Future<void> _otherDay() async {
    final d = await showDatePicker(
        context: context, initialDate: _day, firstDate: widget.today, lastDate: _plus(60), locale: const Locale('fr'));
    if (d != null && mounted) _setDay(DateTime(d.year, d.month, d.day));
  }

  Widget _chip(String key, String label, bool on, VoidCallback onTap) => ChoiceChip(
        key: ValueKey(key),
        label: Text(label),
        selected: on,
        showCheckmark: false,
        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        labelStyle: TextStyle(fontFamily: kAppFont, fontSize: 14, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? _onBlue : null),
        selectedColor: _blue,
        onSelected: (_) => onTap(),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text3 = cs.onSurface.withValues(alpha: .62);
    final monday = _plus(8 - widget.today.weekday);
    final quick = {widget.today: 'Aujourd\'hui', _plus(1): 'Demain', if (monday != _plus(1)) monday: 'Lundi'};
    final durations = {...kPlacingDurations, _dur}.toList()..sort();
    final ready = _blocks != null && _window != null;
    final start = _start;
    final word = dayWord(_day, widget.today);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Quand ?', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: text3)),
          const SizedBox(height: 10),
          Wrap(spacing: 6, children: [
            for (final e in quick.entries) _chip('placing-day-${e.value}', e.value, _day == e.key, () => _setDay(e.key)),
            _chip('placing-other', quick.containsKey(_day) ? 'Date…' : word[0].toUpperCase() + word.substring(1), !quick.containsKey(_day), _otherDay),
          ]),
          Wrap(spacing: 6, children: [
            for (final m in durations) _chip('placing-dur-$m', spanExact(m), _dur == m, () => _setDur(m)),
          ]),
          const SizedBox(height: 4),
          _timeRow(cs, text3, ready),
          const SizedBox(height: 8),
          Expanded(
            child: !ready
                ? Center(child: _failed ? Text('Programme illisible pour l\'instant. Réessaie.', style: TextStyle(color: text3)) : const CircularProgressIndicator())
                : ClipRRect(key: _viewKey, borderRadius: BorderRadius.circular(14), child: _dayView(cs, text3)),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('placing-go'),
            onPressed: !ready || start == null ? null : () => Navigator.pop(context, Placing(_day, start, _dur)),
            style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: _onBlue,
                minimumSize: const Size(0, 50),
                textStyle: TextStyle(fontFamily: kAppFont, fontSize: 16, fontWeight: FontWeight.w800)),
            child: FittedBox(
                child: Text(start == null
                    ? (ready ? 'Plus de trou de ${spanExact(_dur)} $word' : 'Placer')
                    : 'Placer $word à ${clockOf(start)}')),
          ),
          if (widget.current != null)
            TextButton(
              key: const ValueKey('placing-remove'),
              onPressed: () => Navigator.pop(context, Placing(_day, 0, 0, removed: true)),
              style: TextButton.styleFrom(foregroundColor: text3, minimumSize: const Size(0, 44)),
              child: const Text('Retirer du programme'),
            ),
        ]),
      ),
    );
  }

  /// L'heure, à toucher pour la choisir directement.
  Widget _timeRow(ColorScheme cs, Color text3, bool ready) {
    final s = _start;
    final dark = cs.brightness == Brightness.dark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Material(
        key: const ValueKey('placing-time'),
        color: _blue.withValues(alpha: dark ? .1 : .25),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: ready && s != null ? _pickTime : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: [
              Icon(Icons.schedule_rounded, size: 20, color: dark ? _blue : const Color(0xFF1F6FA8)),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(s == null ? (ready ? 'Pas de place' : '…') : '${clockOf(s)} → ${clockOf(s + _dur)}',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              if (s != null) Text('Choisir l\'heure', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: dark ? _blue : const Color(0xFF1F6FA8))),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(_note ?? 'Ou glisse le bloc, ou touche une heure libre.',
            style: TextStyle(fontSize: 13, color: _note == null ? text3 : cs.onSurface, fontWeight: _note == null ? null : FontWeight.w700)),
      ),
    ]);
  }

  /// Toute la journée, heure par heure : ce qui est posé, et le bloc du projet à glisser.
  Widget _dayView(ColorScheme cs, Color text3) {
    final blocks = [for (final b in _blocks!) if (b.id != _moving && blockEndMin(b) > _top && blockStartMin(b) < 24 * 60) b];
    final lanes = overlapColumns(blocks);
    final s = _start;
    const left = 52.0;
    return ColoredBox(
      color: cs.onSurface.withValues(alpha: .035),
      child: SingleChildScrollView(
        controller: _scroll,
        child: LayoutBuilder(builder: (_, box) {
          final w = box.maxWidth - left - 8;
          Widget at(int from, int to, {required Widget child, int col = 0, int cols = 1, Key? key}) {
            final a = from < _top ? _top : from, z = to > 24 * 60 ? 24 * 60 : to;
            final h = (z - a) * _hour / 60 - 2;
            return Positioned(
                key: key, left: left + w * col / cols, width: w / cols - (cols > 1 ? 3 : 0), top: _y(a) + 1, height: h < 14 ? 14 : h, child: child);
          }

          Widget label(String t, int min, TextStyle style) => Align(
              alignment: min >= 60 ? Alignment.topLeft : Alignment.centerLeft,
              child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: min >= 60 ? 6 : 0),
                  child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: TextScaler.noScaling, style: style.copyWith(fontSize: min < 30 ? 10.5 : 13.5))));

          return GestureDetector(
            key: const ValueKey('placing-day'),
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _moveTo(_minAt(d.localPosition.dy) ~/ 15 * 15),
            child: SizedBox(
              key: _dayKey,
              height: _y(24 * 60) + 10,
              child: Stack(children: [
                for (var m = _top; m <= 24 * 60; m += 60) ...[
                  Positioned(
                      left: 0,
                      width: left - 8,
                      top: _y(m) - 8,
                      child: Text(m == 24 * 60 ? '24:00' : clockOf(m),
                          textAlign: TextAlign.right, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 12, height: 1.3, color: text3))),
                  Positioned(left: left, right: 8, top: _y(m), child: Container(height: 1, color: cs.onSurface.withValues(alpha: .09))),
                ],
                for (final b in blocks)
                  at(blockStartMin(b), blockEndMin(b),
                      col: lanes[b.id]?.col ?? 0,
                      cols: lanes[b.id]?.cols ?? 1,
                      child: GestureDetector(
                        onTap: () {}, // déjà pris : rien ne bouge
                        child: Container(
                          clipBehavior: Clip.hardEdge,
                          decoration: BoxDecoration(
                              color: Color.alphaBlend((widget.colorOf?.call(b) ?? cs.onSurface).withValues(alpha: .2), cs.surface), borderRadius: BorderRadius.circular(8)),
                          child: label('${b.title} · ${clockOf(blockStartMin(b))}', b.durationMin, TextStyle(color: cs.onSurface.withValues(alpha: .85))),
                        ),
                      )),
                if (_day == widget.today && widget.nowMin >= _top)
                  Positioned(left: left - 4, right: 8, top: _y(widget.nowMin), child: Container(height: 2, color: const Color(0xFFFF6B5E))),
                if (s != null)
                  at(s, s + _dur,
                      key: const ValueKey('placing-block'),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        onVerticalDragStart: (d) {
                          _finger = d.globalPosition;
                          setState(() => _grab = d.localPosition.dy);
                          _edge = Timer.periodic(const Duration(milliseconds: 16), (_) => _scrollAtEdge());
                        },
                        onVerticalDragUpdate: (d) {
                          _finger = d.globalPosition;
                          _follow();
                        },
                        onVerticalDragEnd: (_) => _dragEnd(),
                        onVerticalDragCancel: _dragEnd,
                        child: Container(
                          clipBehavior: Clip.hardEdge,
                          decoration: BoxDecoration(
                              color: _blue,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [if (_grab != null) const BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 5))]),
                          child: Row(children: [
                            Expanded(child: label(widget.title, _dur, const TextStyle(color: _onBlue, fontWeight: FontWeight.w800))),
                            const Icon(Icons.drag_handle_rounded, size: 20, color: _onBlue),
                            const SizedBox(width: 8),
                          ]),
                        ),
                      )),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

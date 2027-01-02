import 'dart:async';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/lived_day.dart' show ymdDashOf;
import 'package:productivitwo_v1/utils/planning.dart' show PlanGap;
import 'package:productivitwo_v1/utils/project_placing.dart';
import 'package:productivitwo_v1/utils/today_logic.dart' show blockEndMin, blockStartMin;
import 'package:productivitwo_v1/utils/week_capacity.dart' show DayWindow, kDefaultDayWindow;
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;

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
  const PlacingIo({required this.range, required this.day, required this.window, required this.add, required this.retime, required this.status});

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
      );
}

/// Ce qui a été choisi.
class Placing {
  final DateTime day;
  final int start, dur;
  const Placing(this.day, this.start, this.dur);
}

/// La ligne du projet en cours : quand il est prévu, et le geste pour le placer.
class PlacingLine extends StatelessWidget {
  final String text;
  final bool placed;
  final String? action;
  final VoidCallback? onTap;
  const PlacingLine({super.key, required this.text, this.placed = false, this.action, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = placed ? cs.primary : (cs.brightness == Brightness.dark ? _blue : const Color(0xFF1F6FA8));
    return Material(
      key: const ValueKey('project-placing'),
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
              Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700))),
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

/// « Quand ? » : un jour, une durée, et la journée avec ses trous. Null = refermé sans rien changer.
Future<Placing?> showPlacingSheet(BuildContext context,
        {required String title, required DateTime today, required int nowMin, required PlacingIo io, PlacedBlock? current}) =>
    showModalBottomSheet<Placing>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _PlacingSheet(title: title, today: today, nowMin: nowMin, io: io, current: current),
    );

class _PlacingSheet extends StatefulWidget {
  final String title;
  final DateTime today;
  final int nowMin;
  final PlacingIo io;
  final PlacedBlock? current;
  const _PlacingSheet({required this.title, required this.today, required this.nowMin, required this.io, this.current});

  @override
  State<_PlacingSheet> createState() => _PlacingSheetState();
}

class _PlacingSheetState extends State<_PlacingSheet> {
  late DateTime _day = widget.current?.day ?? widget.today;
  late int _dur = widget.current?.block.durationMin ?? 45;
  DayWindow? _window;
  List<ScheduleBlock>? _blocks;
  bool _failed = false;
  int? _start;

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
    super.dispose();
  }

  void _listen() {
    _sub?.cancel();
    _blocks = null;
    _start = null;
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

  bool _fits(int start) => _gaps.any((g) => g.startMin <= start && start + _dur <= g.endMin);

  /// Garde l'heure choisie tant qu'elle tient, sinon propose le premier trou.
  void _settle() {
    if (_blocks == null || _window == null) return;
    final b = _moving == null ? null : widget.current!.block;
    final keep = _start ?? (b == null ? null : blockStartMin(b));
    final start = keep != null && _fits(keep) ? keep : firstStart(_gaps, _dur, _window!);
    final full = start == null || start + _dur > _window!.endMin;
    if (_mayJump && full && _day == widget.today) {
      _mayJump = false;
      _setDay(_plus(1));
      return;
    }
    _mayJump = false;
    setState(() => _start = start);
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
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .88),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
          const SizedBox(height: 8),
          Flexible(
            child: !ready
                ? SizedBox(
                    height: 120,
                    child: Center(child: _failed ? Text('Programme illisible pour l\'instant. Réessaie.', style: TextStyle(color: text3)) : const CircularProgressIndicator()))
                : ListView(shrinkWrap: true, children: _rows(cs, text3)),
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
        ]),
      ),
    );
  }

  /// La journée dans l'ordre : les blocs posés, les trous, et le projet à sa place.
  List<Widget> _rows(ColorScheme cs, Color text3) {
    final from = _day == widget.today ? widget.nowMin : 0;
    final items = <(int, Widget)>[
      for (final b in _blocks!)
        if (b.id != _moving && blockEndMin(b) > from)
          (
            blockStartMin(b),
            _row(text3, blockStartMin(b),
                box: cs.onSurface.withValues(alpha: .06),
                child: Text('${b.title} · ${spanExact(b.durationMin)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: text3))),
          ),
    ];
    for (final g in _gaps) {
      final s = _start;
      if (s == null || s < g.startMin || s >= g.endMin) {
        final ok = g.minutes >= _dur;
        final free = '${spanExact(g.minutes)} libre${g.minutes >= 120 ? 's' : ''}';
        items.add((
          g.startMin,
          _row(text3, g.startMin,
              key: 'placing-gap-${g.startMin}',
              line: cs.onSurface.withValues(alpha: .22),
              onTap: ok ? () => setState(() => _start = g.startMin) : null,
              child: Text(ok ? free : '$free, trop court',
                  style: TextStyle(fontSize: 14, color: ok ? cs.onSurface.withValues(alpha: .85) : text3))),
        ));
        continue;
      }
      items.add((
        s,
        _row(text3, s,
            line: _blue,
            box: _blue.withValues(alpha: .12),
            child: Row(children: [
              Expanded(child: Text('Jusqu\'à ${clockOf(s + _dur)}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800))),
              IconButton(
                  key: const ValueKey('placing-earlier'),
                  tooltip: '15 min plus tôt',
                  visualDensity: VisualDensity.compact,
                  onPressed: s - 15 < g.startMin ? null : () => setState(() => _start = s - 15),
                  icon: const Icon(Icons.remove_rounded)),
              IconButton(
                  key: const ValueKey('placing-later'),
                  tooltip: '15 min plus tard',
                  visualDensity: VisualDensity.compact,
                  onPressed: s + 15 + _dur > g.endMin ? null : () => setState(() => _start = s + 15),
                  icon: const Icon(Icons.add_rounded)),
            ])),
      ));
    }
    items.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final i in items) i.$2];
  }

  Widget _row(Color text3, int at, {required Widget child, Color? line, Color? box, VoidCallback? onTap, String? key}) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          SizedBox(width: 50, child: Text(clockOf(at), style: TextStyle(fontSize: 13, color: text3))),
          Expanded(
            child: Material(
              key: key == null ? null : ValueKey(key),
              color: box ?? Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: line == null ? BorderSide.none : BorderSide(color: line)),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onTap,
                child: Container(
                    alignment: Alignment.centerLeft, constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 12), child: child),
              ),
            ),
          ),
        ]),
      );
}

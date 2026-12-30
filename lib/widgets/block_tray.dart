import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/domain_colors.dart';
import 'package:productivitwo_v1/utils/half_days.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/utils/planning.dart' show kTimeBlockColors;
import 'package:productivitwo_v1/utils/tray_items.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/widgets/activity_picker.dart' show ActivityGroup, groupActivitiesByDomain;

/// La réserve de blocs sous la frise d'une journée (maquette validée 2026-12-30) : une carte se glisse vers la
/// journée, ou se touche pour se poser au premier trou ; un bloc de la journée ramené ici s'enlève. Sous les cartes,
/// « Suggérés » puis un onglet par domaine : toutes ses activités deviennent des cartes.

/// La frise, vue par la réserve.
abstract class DayDropTarget {
  void dragNew(ScheduleBlock block, Offset global);
  void dragTo(Offset global);
  void drop();
  void cancelDrag();
  void placeFirstFree(ScheduleBlock block);
}

/// Le lien entre une frise et sa réserve.
class BlockTrayController extends ChangeNotifier {
  DayDropTarget? target;
  final trayKey = GlobalKey();

  /// Les blocs du jour, pour savoir ce qu'il reste à poser.
  List<ScheduleBlock> blocks = const [];

  /// Un bloc déjà posé est tenu (la réserve devient la zone « enlever »), et il est au-dessus.
  bool removing = false, over = false;

  String? message;
  VoidCallback? undo;
  Timer? _hide;
  bool _gone = false;

  bool contains(Offset global) {
    final box = trayKey.currentContext?.findRenderObject();
    return box is RenderBox && box.attached && (box.localToGlobal(Offset.zero) & box.size).contains(global);
  }

  void setBlocks(List<ScheduleBlock> l) {
    blocks = l;
    _notify();
  }

  void setRemoving(bool r, {bool over = false}) {
    if (removing == r && this.over == over) return;
    removing = r;
    this.over = over;
    _notify();
  }

  void say(String text, {VoidCallback? undo}) {
    message = text;
    this.undo = undo;
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 6), clear);
    _notify();
  }

  void clear() {
    _hide?.cancel();
    message = null;
    undo = null;
    _notify();
  }

  void _notify() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _hide?.cancel();
    super.dispose();
  }
}

class BlockTray extends StatefulWidget {
  final BlockTrayController controller;
  final AppLogic logic;

  /// YYYY-MM-DD du jour affiché.
  final String date;
  final DateTime? now;
  const BlockTray({super.key, required this.controller, required this.logic, required this.date, this.now});

  @override
  State<BlockTray> createState() => _BlockTrayState();
}

class _BlockTrayState extends State<BlockTray> {
  static const _suggested = '~suggested', _noDomain = '~none';
  final _cards = ScrollController();
  String _tab = _suggested;

  BlockTrayController get controller => widget.controller;
  AppLogic get logic => widget.logic;
  String get date => widget.date;
  DateTime? get now => widget.now;

  @override
  void dispose() {
    _cards.dispose();
    super.dispose();
  }

  List<ActivityGroup> _groups() =>
      groupActivitiesByDomain([for (final a in logic.state.activities) if (!a.isHabit && !a.deleted) a], logic.state.activeDomains);

  void _open(String tab) {
    setState(() => _tab = tab);
    if (_cards.hasClients) _cards.jumpTo(0);
  }

  List<TrayItem> _items(List<Activity>? only) {
    final n = now ?? DateTime.now();
    final st = logic.state;
    final today = livedDate(n, logic.dayStartMin);
    final day = DateTime.tryParse(date) ?? today;
    final ahead = (day.difference(DateTime(today.year, today.month, today.day)).inHours / 24).round();
    final resting = {for (final d in st.activeDomains) if (logic.isDomainResting(d.id)) d.id};
    return trayItems(
      activities: st.activities,
      sessions: st.sessions,
      pace: paceOn(today,
          activities: [for (final a in st.activities) if (!resting.contains(a.domainId)) a],
          minutes: minutesByActivityDay(st.sessions, n),
          frozenOf: (a) => logic.frozenOf(a.id)),
      blocks: controller.blocks,
      now: n,
      daysAhead: ahead,
      only: only,
      fromMin: ahead == 0 ? livedNowMin(n, logic.dayStartMin) : 0,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final cs = Theme.of(context).colorScheme;
          final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
          final c = controller;
          final msg = c.message;
          final groups = _groups();
          final group = groups.where((g) => (g.domainId ?? _noDomain) == _tab).firstOrNull;
          final items = _items(group?.activities);
          return Container(
            key: c.trayKey,
            decoration: BoxDecoration(
              color: c.over ? Color.alphaBlend(cs.error.withValues(alpha: .28), cs.surfaceContainerHigh) : cs.surfaceContainerHigh,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 10),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    height: 32,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(children: [
                        Expanded(
                          child: Text(
                              c.removing ? 'Lâche ici pour l\'enlever' : (msg ?? 'Fais glisser un bloc vers ta journée, ou touche-le'),
                              key: const ValueKey('tray-line'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: c.removing || msg != null ? FontWeight.w700 : FontWeight.w500,
                                  color: cs.onSurface.withValues(alpha: c.removing || msg != null ? .95 : .6))),
                        ),
                        if (!c.removing && c.undo != null)
                          TextButton(
                            key: const ValueKey('tray-undo'),
                            style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                textStyle: TextStyle(fontFamily: kAppFont, fontSize: 13, fontWeight: FontWeight.w800)),
                            onPressed: () {
                              final u = c.undo;
                              c.clear();
                              u?.call();
                            },
                            child: const Text('Annuler'),
                          ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Les cartes restent dans l'arbre pendant la zone « enlever » : le geste en cours vit dedans.
                  Stack(alignment: Alignment.center, children: [
                    IgnorePointer(
                      ignoring: c.removing,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 120),
                        opacity: c.removing ? .12 : 1,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          SizedBox(
                            height: 62 * scale,
                            child: ListView(
                              controller: _cards,
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              children: [for (final it in items) _tile(cs, it)],
                            ),
                          ),
                          if (groups.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: SizedBox(
                                height: 40 * scale,
                                child: ListView(
                                  key: const ValueKey('tray-domains'),
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  children: [
                                    _domainTab(cs, _suggested, 'Suggérés', null, group == null),
                                    for (final g in groups) _domainTab(cs, g.domainId ?? _noDomain, g.name, g.color, g == group),
                                  ],
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                    if (c.removing) Icon(Icons.delete_outline_rounded, size: 30, color: c.over ? cs.onSurface : cs.onSurface.withValues(alpha: .6)),
                  ]),
                ]),
              ),
            ),
          );
        },
      );

  Color colorOf(TrayItem it, ColorScheme cs) => it.timeBlock != null
      ? kTimeBlockColors[it.timeBlock]!
      : domainColor(it.activity?.domainId, logic.state.activeDomains) ?? cs.tertiary;

  Widget _domainTab(ColorScheme cs, String tab, String name, Color? color, bool on) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            key: ValueKey('tray-domain-$tab'),
            borderRadius: BorderRadius.circular(20),
            onTap: () => _open(tab),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: on ? (color ?? cs.onSurface).withValues(alpha: .24) : cs.onSurface.withValues(alpha: .06),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? (color ?? cs.onSurface).withValues(alpha: .8) : Colors.transparent, width: 1.4),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (color != null) ...[
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  const SizedBox(width: 7),
                ],
                Text(name,
                    maxLines: 1,
                    style: TextStyle(fontSize: 13.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: cs.onSurface.withValues(alpha: on ? 1 : .75))),
              ]),
            ),
          ),
        ),
      );

  Widget _tile(ColorScheme cs, TrayItem it) {
    final color = colorOf(it, cs);
    void start(Offset g) => controller.target?.dragNew(it.build(), g);
    void move(Offset g) => controller.target?.dragTo(g);
    void end() => controller.target?.drop();
    return Padding(
      key: ValueKey('tray-${it.key}'),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Semantics(
        button: true,
        label: 'Poser ${it.title}, ${spanExact(it.dur)}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTap: () => controller.target?.placeFirstFree(it.build()),
          onVerticalDragStart: (d) => start(d.globalPosition),
          onVerticalDragUpdate: (d) => move(d.globalPosition),
          onVerticalDragEnd: (_) => end(),
          onLongPressStart: (d) => start(d.globalPosition),
          onLongPressMoveUpdate: (d) => move(d.globalPosition),
          onLongPressEnd: (_) => end(),
          child: Opacity(
            opacity: it.covered ? .5 : 1,
            child: Container(
              constraints: const BoxConstraints(minWidth: 96, maxWidth: 170),
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              decoration: BoxDecoration(
                color: Color.alphaBlend(color.withValues(alpha: .22), cs.surface),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: .7), width: 1.4),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: cs.onSurface)),
                const SizedBox(height: 2),
                Text(it.note ?? spanExact(it.dur),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: .65))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

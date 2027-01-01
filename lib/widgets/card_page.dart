import 'dart:async';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/active_sides.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart' show routineReachedDays;
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/leisure.dart';
import 'package:productivitwo_v1/utils/linked_routines.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/utils/recharge.dart';
import 'package:productivitwo_v1/utils/routine_moments.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/routine_cover.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/active_sides_view.dart';
import 'package:productivitwo_v1/widgets/pull_down_to_close.dart';
import 'package:productivitwo_v1/widgets/rank_plan_sheet.dart' show dayRuleStatus;
import 'package:productivitwo_v1/widgets/routines_day_view.dart' show routineMinus;
import 'package:productivitwo_v1/widgets/week_hours_card.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

const _cBg = Color(0xFF07100C), _cWeld = Color(0xFFFFB45C), _cInk = Color(0xFF241203), _cSoft = Color(0xFF16261E), _cSoftLine = Color(0xFF2B4A3C);

/// La journée des routines telle que l'app la juge : écartées, repoussées, moments à venir.
RoutineDay routineDayNow(AppLogic logic) {
  final ymd = logic.livedYmdNow;
  return buildRoutineDay(
    activities: logic.state.activeActivities,
    hits: logic.state.habitHits,
    now: DateTime.now(),
    pushed: logic.routinePushed(ymd),
    deferred: logic.state.nowSkippedByYmd[ymd] ?? const [],
    dismissed: logic.nowDoneSet(ymd),
    dayStartMin: logic.dayStartMin,
    moments: logic.moments,
  );
}

/// Les cartes que la personne a repoussées aujourd'hui : elles passent après les autres.
Set<String> laterCards(AppLogic logic) {
  final ymd = logic.livedYmdNow;
  final later = {...?logic.state.nowSkippedByYmd[ymd]}, pushed = logic.routinePushed(ymd);
  if (pushed.isEmpty) return later;
  final day = routineDayNow(logic), ahead = {for (final m in day.laterMoments) m.key};
  return later..addAll([for (final s in day.slots) if (pushed.containsKey(s.id) && ahead.contains(s.moment)) s.id]);
}

/// Combien ajouter d'un geste à une routine qui se fait en plusieurs fois : les pompes par 10, les verres d'eau un par un.
int cardStep(int target, int left) => left <= 1 ? left : (target >= 20 && left >= 10 ? 10 : (target >= 10 && left >= 5 ? 5 : 1));

/// La page d'une carte (maquette validée 2027-01-01, retour user : « une sorte de page d'accueil mais centrée sur la routine ») :
/// où j'en suis dans ma semaine, la carte et ses chiffres, et trois gestes. Commencer ne ferme rien : l'aiguille bouge et la pièce
/// se soude sous les yeux.
Future<void> showCardPage(
  BuildContext context, {
  required AppLogic logic,
  required String cardId,
  required List<WeldCard> Function() cards,
  required ({String id, DateTime since})? Function() running,
  required void Function(Activity routine, int minutes) onTimed,
  required VoidCallback onStop,
  DateTime? Function()? endsAt,
  WeekHours Function()? hours,
  VoidCallback? onPlan,
  VoidCallback? onAll,
}) =>
    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => PullDownToClose(
        child: CardPage(
            logic: logic, cardId: cardId, cards: cards, running: running, onTimed: onTimed, onStop: onStop, endsAt: endsAt, hours: hours, onPlan: onPlan, onAll: onAll),
      ),
      transitionsBuilder: (_, a, __, child) =>
          SlideTransition(position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
    ));

class CardPage extends StatefulWidget {
  final AppLogic logic;
  final String cardId;
  final List<WeldCard> Function() cards;
  final ({String id, DateTime since})? Function() running;

  /// Chrono et minuteur d'une routine, sans quitter la page ; [onStop] arrête les deux sans rien demander.
  final void Function(Activity routine, int minutes) onTimed;
  final VoidCallback onStop;
  final DateTime? Function()? endsAt;

  /// La jauge des 7 jours, null quand le module Analyse est éteint.
  final WeekHours Function()? hours;
  final VoidCallback? onPlan, onAll;
  const CardPage(
      {super.key, required this.logic, required this.cardId, required this.cards, required this.running, required this.onTimed, required this.onStop, this.endsAt, this.hours, this.onPlan, this.onAll});

  @override
  State<CardPage> createState() => _CardPageState();
}

class _CardPageState extends State<CardPage> {
  late String _id = widget.cardId;
  late final _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  /// Ce qui vient d'être fait, et de quoi revenir dessus.
  (String, VoidCallback)? _undo;

  AppLogic get logic => widget.logic;

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Activity? get _routine => logic.state.activities.where((a) => a.id == _id && !a.deleted).firstOrNull;
  Activity? _linked(Activity a) => logic.state.activities.where((x) => x.id == a.linkedActivityId && !x.deleted).firstOrNull;

  /// Ce qui est fait et ce qui est demandé, sur le jour (ou 7 jours, ou 30).
  (int, int) _count(Activity a) => a.habitFreq == HabitFreq.daily
      ? (_today(a), logic.routineCoverOf(a)?.dayTarget ?? a.habitTarget ?? 1)
      : (logic.activeHabitDone(a), logic.activeHabitTarget(a));

  int _today(Activity a) {
    final from = livedDayStart(DateTime.now(), logic.dayStartMin);
    return logic.state.habitHits.where((h) => h.habitId == a.id && !h.ts.isBefore(from)).length;
  }

  void _add(Activity a, int n) {
    if (n <= 0) return;
    logic.incHabit(a.id, n, livedDate(DateTime.now(), logic.dayStartMin));
    setState(() => _undo = (
          '${a.name} +$n',
          () {
            for (var i = 0; i < n; i++) {
              routineMinus(logic, a);
            }
          }
        ));
  }

  void _start(Activity a) {
    _undo = null;
    final min = a.onceMin, linked = _linked(a);
    if (min != null) {
      widget.onTimed(a, min);
    } else if (linked != null) {
      logic.start(linked.id);
    }
    setState(() {});
  }

  /// « C'est fait » complète ce qui manque. Le chrono s'arrête d'abord : il a pu cocher lui-même.
  void _done(Activity a, bool running) {
    if (running) widget.onStop();
    final (done, target) = _count(a);
    final card = widget.cards().where((c) => c.id == a.id).firstOrNull;
    if (card?.today != true) _add(a, a.habitFreq == HabitFreq.daily ? (target - done).clamp(1, 999) : 1);
    setState(() {});
  }

  WeldCard? _next() => pickWeldCard([for (final c in widget.cards()) if (c.id != _id) c], skip: logic.nowDoneSet(logic.livedYmdNow), later: laterCards(logic));

  void _go(String id) => setState(() {
        _undo = null;
        _id = id;
      });

  Future<void> _postpone(Activity a) async {
    final day = routineDayNow(logic), ymd = logic.livedYmdNow, slot = day.slots.where((s) => s.id == a.id).firstOrNull;
    final card = widget.cards().where((c) => c.id == a.id).firstOrNull;
    final series = a.habitFreq == HabitFreq.daily ? logic.currentSeriesOf(a) : 0, redraw = card != null && card.daily && !card.complete && card.run > 0;
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF14231C),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        Widget row(String key, IconData icon, String title, [String? sub]) => ListTile(
              key: ValueKey('card-postpone-$key'),
              leading: Icon(icon, color: key == 'no' ? kBText3 : _cWeld),
              title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kBText)),
              subtitle: sub == null ? null : Text(sub, style: const TextStyle(fontSize: 13, height: 1.3, color: kBText3)),
              onTap: () => Navigator.pop(ctx, key),
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(8, 18, 8, 10),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 6), child: Text('Repousser à quand ?', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: kBText))),
              row('later', Icons.schedule_rounded, 'Plus tard ${day.current.thisOne}', 'Elle revient après les autres'),
              for (final m in day.laterMoments) row(m.key, Icons.east_rounded, _cap(m.thisOne), m.window),
              row('no', Icons.block_rounded, 'Pas aujourd’hui',
                  _cap([if (series > 0) series == 1 ? 'Le jour d’affilée s’arrête' : 'Les $series jours d’affilée s’arrêtent', if (redraw) 'le dessin repasse en pointillés'].join(', '))),
              TextButton(
                  onPressed: () => Navigator.pop(ctx), child: Text('Annuler', style: TextStyle(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w700, color: kBText2))),
            ]),
          ),
        );
      },
    );
    if (pick == null || !mounted) return;
    final String said;
    final VoidCallback undo;
    final skipped = [...?logic.state.nowSkippedByYmd[ymd]], pushed = {...logic.routinePushed(ymd)};
    void order(List<String> l) {
      logic.setNowSkipped(ymd, l.toSet());
      logic.state.nowSkippedByYmd[ymd] = l;
    }

    void unpush() => pushed.containsKey(a.id) ? logic.setRoutinePushed(ymd, {...logic.routinePushed(ymd), a.id: pushed[a.id]!}) : logic.clearRoutinePushed(ymd, a.id);
    if (pick == 'no') {
      logic.setNowDone(ymd, logic.nowDoneSet(ymd)..add(a.id));
      said = '${a.name} : pas aujourd’hui';
      undo = () => logic.setNowDone(ymd, logic.nowDoneSet(ymd)..remove(a.id));
    } else if (pick == 'later') {
      order([...skipped.where((x) => x != a.id), a.id]);
      // Restée d'un moment passé, ou prévue plus tard : elle rejoint le moment en cours.
      final move = slot != null && momentOf(slot.moment).timed && slot.moment != day.current.key;
      if (move) logic.setRoutinePushed(ymd, {...pushed, a.id: day.current.key});
      said = '${a.name} : plus tard ${day.current.thisOne}';
      undo = () {
        order(skipped);
        if (move) unpush();
      };
    } else {
      logic.setRoutinePushed(ymd, {...pushed, a.id: pick});
      said = '${a.name} : ${day.laterMoments.firstWhere((m) => m.key == pick).thisOne}';
      undo = unpush;
    }
    final next = _next();
    if (next == null) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      _id = next.id;
      _undo = (
        said,
        () {
          undo();
          _id = a.id;
        }
      );
    });
  }

  static String _cap(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

  static String _clock(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds, two = (int n) => n.toString().padLeft(2, '0');
    return s >= 3600 ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
  }

  @override
  Widget build(BuildContext context) => Material(
        color: _cBg,
        key: const Key('card-page'),
        child: SafeArea(
          child: ListenableBuilder(
            listenable: logic.listenable,
            builder: (context, _) {
              final card = widget.cards().where((c) => c.id == _id).firstOrNull, a = _routine;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  IconButton(
                      key: const Key('card-close'), tooltip: 'Fermer', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30, color: kBText2)),
                  const Spacer(),
                  if (widget.onAll != null)
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onAll!();
                      },
                      child: Text('Toutes mes cartes', style: TextStyle(fontFamily: kAppFont, fontSize: 14, fontWeight: FontWeight.w700, color: kBText2)),
                    ),
                  const SizedBox(width: 6),
                ]),
                if (widget.hours != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _week(widget.hours!())),
                Expanded(
                  child: card == null || a == null
                      ? const SizedBox()
                      : ClipRect(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 320),
                            transitionBuilder: (child, t) => SlideTransition(
                                position: Tween(begin: Offset(child.key == ValueKey('card-$_id') ? 1 : -1, 0), end: Offset.zero).animate(CurvedAnimation(parent: t, curve: Curves.easeOut)), child: child),
                            child: KeyedSubtree(key: ValueKey('card-$_id'), child: _middle(card, a)),
                          ),
                        ),
                ),
                if (card != null && a != null) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: _buttons(card, a)),
              ]);
            },
          ),
        ),
      );

  /// Ma semaine en petit : l'aiguille, le rang de ce soir, les deux barres.
  Widget _week(WeekHours h) {
    final rn = hoursRankNow(logic, h), rule = rn.frozen ? null : dayRuleNow(logic, h);
    final (status, color) = rule == null ? ('figé pendant Le minimum', kBText3) : dayRuleStatus(rule);
    final goal = weekPriorityNow(logic, h);
    return Container(
      key: const Key('card-week'),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      decoration: BoxDecoration(color: const Color(0xFF0F1B16), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF22382E))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          SizedBox(
            width: 112,
            height: 102,
            child: Stack(alignment: Alignment.center, children: [
              WeekHoursGauge(h: h, size: 112),
              Positioned(
                bottom: 2,
                child: Text(spanLabel(h.trackedMin), textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kBText, height: 1)),
              ),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Rang ${rn.rank.level}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kBText2)),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(rn.rank.name, maxLines: 1, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kBText))),
              const SizedBox(height: 2),
              Text(status, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.25, fontWeight: FontWeight.w700, color: color)),
            ]),
          ),
        ]),
        const SizedBox(height: 4),
        ActiveSidesBar(h: h, level: rn.rank.level, goalMin: goal?.sleep, best: logic.hoursRankTop, compact: true),
        const SizedBox(height: 6),
        RestBar(h: h, reserve: goal?.priority.reserve ?? 0),
      ]),
    );
  }

  Widget _middle(WeldCard card, Activity a) {
    // Seulement quand la série est retombée : un trou plus vieux que le record ne rendrait rien.
    final r = widget.running(), fix = card.record > 0 && card.run <= card.record ? _catchUp(a) : null;
    return LayoutBuilder(builder: (context, box) {
      // La carte prend la place qui reste sous ses chiffres ; sur un petit écran, tout défile.
      final texts = MediaQuery.textScalerOf(context).scale(fix == null ? 150 : 192);
      final w = ((box.maxHeight - texts - 24) / 1.4).clamp(112.0, 204.0);
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight, minWidth: box.maxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              LiveWeldCard(card: card, runningId: r?.id, runningSince: r?.since, width: w, onTap: () => _zoom(card.id)),
              const SizedBox(height: 12),
              _numbers(a),
              const SizedBox(height: 8),
              Text(_lastLine(a), key: const Key('card-last'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, height: 1.3, color: kBText3)),
              if (fix != null) fix,
            ]),
          ),
        ),
      );
    });
  }

  /// La carte sur tout l'écran : la soudure y continue, deux doigts pour s'approcher, toucher pour revenir.
  void _zoom(String id) => Navigator.of(context).push(PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 240),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child)),
        pageBuilder: (ctx, _, __) => Material(
          key: const Key('card-zoom'),
          color: _cBg,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(ctx).pop(),
            child: Stack(children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: SafeArea(
                    child: LayoutBuilder(builder: (ctx, box) {
                      final texts = MediaQuery.textScalerOf(ctx).scale(84) + 24;
                      return Center(
                        child: ListenableBuilder(
                          listenable: logic.listenable,
                          builder: (_, __) {
                            final card = widget.cards().where((c) => c.id == id).firstOrNull, r = widget.running();
                            if (card == null) return const SizedBox();
                            return LiveWeldCard(
                                card: card, runningId: r?.id, runningSince: r?.since, width: ((box.maxHeight - texts) / 1.4).clamp(112.0, box.maxWidth - 24));
                          },
                        ),
                      );
                    }),
                  ),
                ),
              ),
              SafeArea(
                child: IconButton(tooltip: 'Fermer', onPressed: () => Navigator.of(ctx).pop(), icon: const Icon(Icons.close_rounded, size: 28, color: kBText2)),
              ),
            ]),
          ),
        ),
      ));

  /// Routine rattrapable : un jour raté des sept derniers se rattrape en en faisant plus aujourd'hui, et rend son dessin à la carte.
  Widget? _catchUp(Activity a) {
    final c = a.habitFreq == HabitFreq.daily ? logic.routineCoverOf(a) : null, hole = c?.nextHole;
    if (c == null || hole == null) return null;
    final n = c.toNextHole, per = chronoHitMin(a, logic.state.activities), day = holeDayLabel(c.today, hole.day);
    final more = per != null ? '${n * per} min' : '+$n';
    const style = TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w700, color: _cWeld);
    return c.held
        ? TextButton(
            key: const Key('card-catch-up'),
            onPressed: () => _add(a, n),
            child: Text('Rattraper $day · $more', textAlign: TextAlign.center, style: style.copyWith(fontFamily: kAppFont)))
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('$more aujourd’hui en tout = $day rattrapé', key: const Key('card-catch-up-line'), textAlign: TextAlign.center, style: style));
  }

  Widget _numbers(Activity a) {
    final daily = a.habitFreq == HabitFreq.daily, now = DateTime.now();
    final (done, target) = _count(a);
    final mine = logic.state.habitHits.where((h) => h.habitId == a.id).toList();
    final String week;
    if (daily) {
      final d = livedDate(now, logic.dayStartMin), last = {for (var i = 0; i < 7; i++) ymdOf(DateTime(d.year, d.month, d.day - i))};
      week = '${routineReachedDays(a, mine, dayStartMin: logic.dayStartMin, now: now).where(last.contains).length} / 7';
    } else {
      week = '$done / $target';
    }
    final series = daily ? logic.currentSeriesOf(a) : mine.length;
    Widget box(String v, String l) => Expanded(
          child: Column(children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(v, maxLines: 1, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kBText))),
            Text(l, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11.5, height: 1.2, color: kBText3)),
          ]),
        );
    return Row(key: const Key('card-numbers'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Couvert par l'avance : rien n'est demandé, on ne montre pas « 0 / 0 ».
      box(daily && target > 0 ? '$done / $target' : '${_today(a)}', 'aujourd’hui'),
      box('$series', daily ? (series > 1 ? 'jours d’affilée' : 'jour d’affilée') : 'fois en tout'),
      box(week, a.habitFreq == HabitFreq.monthly ? 'ces 30 jours' : 'ces 7 jours'),
    ]);
  }

  /// « Dernière fois hier, 25 min · compte dans Projets ».
  String _lastLine(Activity a) {
    final start = logic.dayStartMin, today = livedDate(DateTime.now(), start), linked = _linked(a);
    DateTime? last;
    for (final h in logic.state.habitHits) {
      if (h.habitId == a.id && (last == null || h.ts.isAfter(last))) last = h.ts;
    }
    final parts = <String>[];
    if (last == null) {
      parts.add('Jamais faite encore');
    } else {
      final d = livedDate(last, start), days = DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
      var min = 0;
      for (final s in logic.state.sessions) {
        if (!s.deleted && s.endAt != null && (s.activityId == linked?.id || s.activityId == a.id) && ymdOf(livedDate(s.startAt, start)) == ymdOf(d)) min += s.endAt!.difference(s.startAt).inMinutes;
      }
      parts.add('Dernière fois ${days <= 0 ? 'aujourd’hui' : days == 1 ? 'hier' : 'il y a $days jours'}${min > 0 ? ', ${spanLabel(min)}' : ''}');
    }
    if (linked != null && !isSleepName(linked.name)) parts.add('compte dans ${isLeisureId(linked.id) ? 'Détente' : wellActivityIds.contains(linked.id) ? 'Bien-être' : 'Projets'}');
    return parts.join(' · ');
  }

  Widget _buttons(WeldCard card, Activity a) {
    final r = widget.running(), on = r != null && card.weldedBy(r.id), now = DateTime.now();
    final (done, target) = _count(a);
    final left = target - done;
    final plan = widget.onPlan != null && isPlanRoutine(a), timed = a.onceMin != null || _linked(a) != null;
    final step = card.daily ? cardStep(target, left) : left;
    final next = card.today && !on ? _next() : null;
    final end = widget.endsAt?.call();
    // Chaque état a UN grand geste.
    final String label;
    IconData? icon = Icons.check_rounded;
    VoidCallback? tap;
    if (on) {
      label = 'Arrêter · ${end != null && end.isAfter(now) ? 'encore ${_clock(end.difference(now))}' : _clock(now.difference(r.since))}';
      icon = Icons.stop_rounded;
      tap = () {
        widget.onStop();
        setState(() {});
      };
    } else if (card.today) {
      label = next == null ? allWeldedLine(widget.cards()) : 'Suivante : ${next.name}';
      icon = next == null ? null : Icons.east_rounded;
      tap = next == null ? null : () => _go(next.id);
    } else if (plan) {
      label = 'Planifier maintenant';
      icon = Icons.explore_rounded;
      tap = widget.onPlan;
    } else if (timed) {
      label = 'Commencer${a.onceMin == null ? '' : ' · ${spanLabel(a.onceMin!)}'}';
      icon = Icons.play_arrow_rounded;
      tap = () => _start(a);
    } else {
      label = step < left ? '+$step' : 'C’est fait';
      tap = step < left ? () => _add(a, step) : () => _done(a, false);
    }
    final doneApart = !card.today && (on || plan || timed || step < left);
    Widget small(Key key, IconData icon, String text, VoidCallback f) => Expanded(
          child: SizedBox(
            height: 46,
            child: TextButton.icon(
              key: key,
              onPressed: f,
              style: TextButton.styleFrom(
                  backgroundColor: _cSoft,
                  foregroundColor: kBText,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: _cSoftLine)),
                  textStyle: TextStyle(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w700)),
              icon: Icon(icon, size: 19),
              label: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1)),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // La ligne garde sa place : les boutons ne bougent pas quand elle apparaît.
      SizedBox(
        height: 34,
        child: _undo == null
            ? null
            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: Text(_undo!.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: kBText2))),
                TextButton(
                  key: const Key('card-undo'),
                  onPressed: () {
                    final f = _undo!.$2;
                    setState(() {
                      _undo = null;
                      f();
                    });
                  },
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(44, 34), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  child: Text('Annuler', style: TextStyle(fontFamily: kAppFont, fontSize: 13, fontWeight: FontWeight.w800, color: _cWeld)),
                ),
              ]),
      ),
      SizedBox(
        height: 56,
        child: TextButton(
          key: const Key('card-main'),
          onPressed: tap,
          style: TextButton.styleFrom(
            backgroundColor: on ? const Color(0xFF2A1C0D) : _cWeld,
            foregroundColor: on ? _cWeld : _cInk,
            disabledBackgroundColor: _cSoft,
            disabledForegroundColor: kBText2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17), side: on ? const BorderSide(color: _cWeld, width: 2) : BorderSide.none),
            textStyle: TextStyle(fontFamily: kAppFont, fontSize: 18, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, size: 24), const SizedBox(width: 7)],
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      // Hauteur gardée une fois la pièce posée : la carte ne change pas de taille.
      SizedBox(
        height: 46,
        child: Row(children: [
          if (doneApart) small(const Key('card-done'), Icons.check_rounded, 'C’est fait', () => _done(a, on)),
          if (doneApart && !on) const SizedBox(width: 10),
          if (!on && !card.today) small(const Key('card-postpone'), Icons.schedule_rounded, 'Repousser', () => _postpone(a)),
        ]),
      ),
    ]);
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/utils/rank_band.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/day_planner_screen.dart' show kPostedBlue;
import 'package:productivitwo_v1/widgets/rank_plan_sheet.dart' show PostedT, RankDashes;
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show kHoursActive, kHoursLoss, kRankGold;

const _tab = [FontFeature.tabularFigures()];

/// « Rang visé » entre les jours et la grille de Cette semaine (web). Numéros de rang seulement : les noms se
/// découvrent sur le téléphone.
class RankBand extends StatelessWidget {
  final RankBandData data;
  final double gutter;
  final bool folded, busy;
  final DateTime? picked;
  final VoidCallback onFold, onEven;
  final void Function(DateTime) onPick;
  final void Function(int) onGoal;
  final void Function(BandDay, int) onStep;
  final void Function(BandDay) onPropose;
  const RankBand({
    super.key,
    required this.data,
    required this.gutter,
    required this.folded,
    required this.busy,
    required this.picked,
    required this.onFold,
    required this.onEven,
    required this.onPick,
    required this.onGoal,
    required this.onStep,
    required this.onPropose,
  });

  static const _barH = 66.0;

  @override
  Widget build(BuildContext context) {
    final sel = picked == null ? null : data.dayOf(picked!);
    return Container(
      key: const ValueKey('week-rank-band'),
      color: const Color(0xFF0E2118),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _head(),
        if (data.days.isNotEmpty) _bars(),
        if (data.outOfReach && data.planned.isNotEmpty) _outOfReach(),
        if (sel != null) _dayStrip(sel),
        Container(height: 1, color: kBLine),
      ]),
    );
  }

  Widget _head() {
    final line = const TextStyle(fontSize: 13, color: kBText2, fontFeatures: _tab);
    final (posted, toDo) = data.postedOver;
    final ok = data.endLevel >= data.goal;
    final Widget content;
    if (data.frozen) {
      content = Text('Ton rang est figé pendant Le minimum : rien à viser. La stratégie reprend après.', key: const ValueKey('week-rank-frozen'), style: line);
    } else if (data.planned.isEmpty) {
      content = Text(
          data.dates.last.isBefore(data.today)
              ? 'Tes rangs de cette semaine-là'
              : 'La stratégie va jusqu’au dimanche ${data.sunday.day}. La suivante s’ouvre dès le vendredi.',
          key: const ValueKey('week-rank-out'),
          style: line);
    } else {
      content = Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Rang visé dimanche ${data.sunday.day}', style: line.copyWith(fontWeight: FontWeight.w700, color: kRankGold)),
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (final g in data.choices)
            Padding(
              padding: const EdgeInsets.only(right: 5),
              child: Semantics(
                selected: g == data.goal,
                button: true,
                label: 'Viser le rang $g',
                excludeSemantics: true,
                child: Material(
                  color: g == data.goal ? kRankGold : kBRaised,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    key: ValueKey('week-rank-goal-$g'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onGoal(g),
                    child: SizedBox(
                      width: 40,
                      height: 30,
                      child: Center(child: Text('$g', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: g == data.goal ? const Color(0xFF1C1503) : kBText))),
                    ),
                  ),
                ),
              ),
            ),
        ]),
        Text(!ok ? 'dimanche : rang ${data.endLevel}' : (data.edits.isNotEmpty ? 'objectif tenu' : '${data.planned.any((d) => d.rest || d.limited) ? 'jusqu’à ' : ''}${spanExact(data.evenMin)} par jour'),
            key: const ValueKey('week-rank-end'), style: line.copyWith(fontWeight: FontWeight.w700, color: ok ? kHoursActive : kHoursLoss)),
        Text('${spanExact(posted)} au programme sur ${spanExact(toDo)}', key: const ValueKey('week-rank-ratio'), style: line.copyWith(fontWeight: FontWeight.w600, color: kPostedBlue)),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 4),
      child: Row(children: [
        Expanded(child: content),
        if (data.days.isNotEmpty)
          TextButton(
            key: const ValueKey('week-rank-fold'),
            onPressed: onFold,
            style: TextButton.styleFrom(foregroundColor: kBText3, visualDensity: VisualDensity.compact),
            child: Text(folded ? 'Déplier' : 'Replier'),
          ),
      ]),
    );
  }

  /// Les limites rendent le rang visé hors d'atteinte : dire jusqu'où la semaine monte, et le proposer.
  Widget _outOfReach() => Container(
        key: const ValueKey('week-rank-out-of-reach'),
        color: const Color(0xFF3A2C10),
        padding: const EdgeInsets.fromLTRB(12, 5, 8, 5),
        child: Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Avec tes limites, la semaine monte au rang ${data.bestLevel}, pas au ${data.goal}.', style: const TextStyle(fontSize: 13, color: Color(0xFFFFE2AD))),
          if (data.bestLevel > 0)
            FilledButton(
              key: const ValueKey('week-rank-best'),
              style: FilledButton.styleFrom(backgroundColor: kHoursLoss, foregroundColor: const Color(0xFF241700), visualDensity: VisualDensity.compact),
              onPressed: () => onGoal(data.bestLevel),
              child: Text('Viser le rang ${data.bestLevel}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
        ]),
      );

  Widget _bars() {
    final top = data.days.values.fold(8 * 60, (m, d) => [m, d.min, d.lastWeek, d.covered].reduce(math.max));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        width: gutter,
        child: const Padding(
          padding: EdgeInsets.only(top: 5, right: 4),
          child: Text('rang\ndu soir', textAlign: TextAlign.right, style: TextStyle(fontSize: 10, height: 1.15, color: kBText3)),
        ),
      ),
      for (final d in data.dates) Expanded(child: _column(d, data.dayOf(d), top)),
    ]);
  }

  Widget _column(DateTime date, BandDay? d, int top) {
    final open = picked == date;
    if (d == null) return const SizedBox();
    final col = d.climbs ? kHoursActive : kHoursLoss;
    double h(int m) => _barH * m / top;
    final today = date == data.today;
    Widget fit(Widget t) => FittedBox(fit: BoxFit.scaleDown, child: t);
    const small = TextStyle(fontSize: 12, height: 1.25, color: kBText2, fontFeatures: _tab);
    return Semantics(
      button: true,
      label: '${planDayName(date)} ${date.day}, rang ${d.level} le soir, ${d.rest ? 'repos' : '${spanExact(d.min)} ${d.planned ? 'visées' : 'faites'}${d.limited ? ' (limite)' : ''}'}, '
          '${lastWeekLabel(date, d.lastWeek, planned: d.lastWeekPlanned)}${d.planned ? ', ${spanExact(d.covered)} ${today ? 'faites et posées' : 'posées'}' : ''}',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('week-rank-day-${planYmd(date)}'),
        onTap: () => onPick(date),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 3, 4, 6),
          decoration: BoxDecoration(color: open ? const Color(0x17FFFFFF) : null, border: const Border(left: BorderSide(color: kBLine))),
          child: Opacity(
            opacity: d.planned ? 1 : .6,
            child: Column(children: [
              Text('${d.level}', key: ValueKey('week-rank-level-${planYmd(date)}'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kRankGold, fontFeatures: _tab)),
              if (!folded) ...[
                const SizedBox(height: 3),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 66),
                  child: SizedBox(
                    height: _barH + 2,
                    child: Stack(alignment: Alignment.bottomCenter, children: [
                      Positioned(
                        left: 6,
                        right: 6,
                        bottom: 0,
                        height: h(d.min),
                        child: DecoratedBox(
                            decoration: BoxDecoration(color: col.withValues(alpha: today ? .45 : 1), borderRadius: const BorderRadius.vertical(top: Radius.circular(5)))),
                      ),
                      if (today) Positioned(left: 6, right: 6, bottom: 0, height: h(math.min(d.done, d.min)), child: ColoredBox(color: col)),
                      if (d.posted > 0)
                        Positioned(
                          key: ValueKey('week-rank-t-${planYmd(date)}'),
                          left: 0,
                          right: 0,
                          bottom: h(d.done),
                          height: math.max(5, h(d.posted)),
                          child: const CustomPaint(painter: PostedT()),
                        ),
                      Positioned(left: 0, right: 0, bottom: h(d.lastWeek), height: 2, child: CustomPaint(painter: RankDashes(Colors.white))),
                    ]),
                  ),
                ),
                const SizedBox(height: 3),
              ],
              if (!d.rest || d.covered > 0) fit(d.planned
                  ? Text(spanExact(d.covered), key: ValueKey('week-rank-covered-${planYmd(date)}'), style: small.copyWith(fontWeight: FontWeight.w700, color: kPostedBlue))
                  : const Text('fait', style: small)),
              fit(Text(d.rest ? 'repos' : '${d.planned ? 'sur ' : ''}${spanExact(d.min)}',
                  key: ValueKey('week-rank-min-${planYmd(date)}'), style: d.rest ? small.copyWith(fontWeight: FontWeight.w700, color: kBText) : small)),
              if (d.limited) fit(Text('limite', key: ValueKey('week-rank-limited-${planYmd(date)}'), style: small.copyWith(color: kBText3))),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _dayStrip(BandDay d) {
    const line = TextStyle(fontSize: 13, color: kBText2, fontFeatures: _tab);
    final name = planDayName(d.day);
    final missing = d.min - d.covered;
    final enough = d.covered >= (d.min * kProposeRatio).round() - 29;
    Widget step(int by, IconData icon, String tip) => IconButton(
          key: ValueKey(by > 0 ? 'week-rank-more' : 'week-rank-less'),
          tooltip: tip,
          onPressed: () => onStep(d, by),
          icon: Icon(icon, size: 17),
          color: kBText,
          style: IconButton.styleFrom(backgroundColor: kBSurface, minimumSize: const Size(32, 32), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        );
    return Container(
      key: const ValueKey('week-rank-strip'),
      padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
      decoration: const BoxDecoration(color: Color(0xFF173023), border: Border(top: BorderSide(color: Color(0x22FFFFFF)))),
      child: Row(children: [
        Expanded(
          child: Wrap(spacing: 16, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${name[0].toUpperCase()}${name.substring(1)} ${d.day.day}', style: line.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: kBText)),
            if (d.planned)
              Row(mainAxisSize: MainAxisSize.min, children: [
                step(-1, Icons.remove_rounded, '30 min de moins'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  child: Text(spanExact(d.min), key: const ValueKey('week-rank-effort'), style: line.copyWith(fontSize: 14, fontWeight: FontWeight.w800, color: kBText)),
                ),
                step(1, Icons.add_rounded, '30 min de plus'),
              ])
            else
              Text('${spanExact(d.min)} faites', style: line),
            Text(lastWeekLabel(d.day, d.lastWeek, planned: d.lastWeekPlanned), style: line),
            if (d.planned)
              Text(d.rest ? 'jour de repos' : (missing > 0 ? 'encore ${spanExact(missing)} à poser' : 'effort couvert'),
                  key: const ValueKey('week-rank-missing'), style: line.copyWith(fontWeight: FontWeight.w600, color: missing > 0 ? kHoursLoss : kHoursActive)),
            if (d.planned && !enough)
              Tooltip(
                message: 'Pose des blocs jusqu’à 80 % de l’effort visé, pour garder de l’air',
                child: FilledButton(
                  key: const ValueKey('week-rank-propose'),
                  style: FilledButton.styleFrom(backgroundColor: kPostedBlue, foregroundColor: const Color(0xFF06202F), visualDensity: VisualDensity.compact),
                  onPressed: busy ? null : () => onPropose(d),
                  child: const Text('Propose-moi la journée', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
              ),
            if (d.planned && data.edits.isNotEmpty)
              TextButton(
                key: const ValueKey('week-rank-even'),
                style: TextButton.styleFrom(foregroundColor: kPostedBlue, visualDensity: VisualDensity.compact),
                onPressed: onEven,
                child: const Text('Tout remettre à parts égales'),
              ),
          ]),
        ),
        IconButton(
          key: const ValueKey('week-rank-strip-close'),
          tooltip: 'Fermer',
          visualDensity: VisualDensity.compact,
          onPressed: () => onPick(d.day),
          icon: const Icon(Icons.close_rounded, size: 17, color: kBText3),
        ),
      ]),
    );
  }
}

/// « Mes limites » (maquette « Capacité et cible réunies ») : une limite facultative par jour de semaine, sous sa
/// colonne, et la journée active. Elles reviennent chaque semaine, sur l'iPhone et pour Claude aussi.
class DayLimitsPanel extends StatelessWidget {
  final DayLimits limits;
  final List<DateTime> dates;
  final double gutter;
  final void Function(DateTime day, int by) onStep;
  final void Function(DayWindow) onWindow;
  final VoidCallback onClose;
  const DayLimitsPanel({
    super.key,
    required this.limits,
    required this.dates,
    required this.gutter,
    required this.onStep,
    required this.onWindow,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    const line = TextStyle(fontSize: 13, color: kBText2, fontFeatures: _tab);
    Widget btn(String key, IconData icon, String tip, VoidCallback? onTap) => IconButton(
          key: ValueKey(key),
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, size: 16),
          color: kBText,
          style: IconButton.styleFrom(
              backgroundColor: kBSurface, minimumSize: const Size(30, 30), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        );
    final w = limits.window;
    String hm(int m) => '${m ~/ 60}:${'${m % 60}'.padLeft(2, '0')}';
    Widget edge(String key, int at, DayWindow Function(int) to, String less, String more) {
      VoidCallback? go(int by) {
        final n = to(at + by);
        return isValidDayWindow(n.startMin, n.endMin) ? () => onWindow(n) : null;
      }

      return Row(mainAxisSize: MainAxisSize.min, children: [
        btn('$key-less', Icons.remove_rounded, less, go(-30)),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 7), child: Text(hm(at), key: ValueKey(key), style: line.copyWith(fontWeight: FontWeight.w700, color: kBText))),
        btn('$key-more', Icons.add_rounded, more, go(30)),
      ]);
    }

    return Container(
      key: const ValueKey('week-limits'),
      decoration: const BoxDecoration(color: Color(0xFF10261A), border: Border(bottom: BorderSide(color: kBLine))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 6, 0),
          child: Row(children: [
            Expanded(
              child: Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Mes limites, chaque semaine', style: line.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: kBText)),
                const Text('Journée active de', style: line),
                edge('week-window-start', w.startMin, (m) => DayWindow(m, w.endMin), 'Commencer plus tôt', 'Commencer plus tard'),
                const Text('à', style: line),
                edge('week-window-end', w.endMin, (m) => DayWindow(w.startMin, m), 'Finir plus tôt', 'Finir plus tard'),
              ]),
            ),
            IconButton(
              key: const ValueKey('week-limits-close'),
              tooltip: 'Fermer',
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded, size: 17, color: kBText3),
            ),
          ]),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: gutter,
            child: const Padding(
              padding: EdgeInsets.only(top: 9, right: 4),
              child: Text('au plus', textAlign: TextAlign.right, style: TextStyle(fontSize: 10, color: kBText3)),
            ),
          ),
          for (final d in dates)
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
                decoration: const BoxDecoration(border: Border(left: BorderSide(color: kBLine))),
                child: Builder(builder: (_) {
                  final l = limits.of(d), k = weekDayKey(d), name = planDayName(d);
                  return Column(children: [
                    Text(l == null ? 'libre' : (l == 0 ? 'repos' : spanExact(l)),
                        key: ValueKey('week-limit-$k'), style: line.copyWith(fontWeight: FontWeight.w700, color: l == null ? kBText3 : kBText)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 4, runSpacing: 4, children: [
                      btn('week-limit-less-$k', Icons.remove_rounded, l == null ? 'Limiter le $name' : 'Une heure de moins le $name', l == 0 ? null : () => onStep(d, -1)),
                      btn('week-limit-more-$k', Icons.add_rounded, 'Une heure de plus le $name', l == null ? null : () => onStep(d, 1)),
                    ]),
                  ]);
                }),
              ),
            ),
        ]),
      ]),
    );
  }
}

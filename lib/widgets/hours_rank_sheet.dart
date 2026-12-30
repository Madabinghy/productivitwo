import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/utils/game_rules.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show showFiche, FicheHeader, FicheTitle;
import 'package:productivitwo_v1/widgets/info_dot.dart';
import 'package:productivitwo_v1/widgets/rank_history.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show kHoursActive, kHoursLoss, kRankGold;

/// Les rangs de la jauge des 7 jours (maquette validée 2026-12-09) : la liste des 25 rangs,
/// l'échelle complète (les noms pas encore atteints sont cachés) et la carte du sommet.

const _masked = '? ? ?';

/// L'échelle : du sommet au plancher, avec la semaine et le calendrier. [progressOnly] : la semaine et le calendrier
/// seuls (l'onglet « Les 25 rangs » de la feuille des 7 jours porte déjà la liste).
Future<void> showHoursRankSheet(BuildContext context, AppLogic logic, WeekHours h, {bool progressOnly = false}) {
  return showFiche<void>(context, builder: (ctx, scroll) => _RankLadder(logic: logic, h: h, scroll: scroll, progressOnly: progressOnly));
}

/// Combien de rangs sont découverts : le meilleur atteint, celui du moment compris.
int ranksFound(int level, int? top) => (top == null || level > top ? level : top).clamp(0, kRankMax);

class _RankLadder extends StatelessWidget {
  final AppLogic logic;
  final WeekHours h;
  final ScrollController scroll;
  final bool progressOnly;
  const _RankLadder({required this.logic, required this.h, required this.scroll, this.progressOnly = false});

  @override
  Widget build(BuildContext context) {
    final mute = Theme.of(context).colorScheme.onSurface.withValues(alpha: .6);
    final known = ranksFound(hoursRankNow(logic, h).rank.level, logic.hoursRankTop);
    return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
      FicheHeader(title: progressOnly ? 'Ma progression' : 'Les rangs', chip: 'un rang toutes les 4 h', chipColor: kRankGold, info: const InfoDot(kRuleHoursRank)),
      const SizedBox(height: 6),
      Text('Tes heures actives des 7 derniers jours : ${spanExact(h.activeMin)}.${progressOnly ? '' : ' Un nom se découvre en atteignant son rang.'}',
          style: TextStyle(fontSize: 13, color: mute)),
      const SizedBox(height: 4),
      Text('$known ${known > 1 ? 'rangs découverts' : 'rang découvert'} sur $kRankMax', key: const ValueKey('rank-known'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kRankGold)),
      const SizedBox(height: 14),
      RankWeekStrip(logic: logic, h: h),
      RankHistory(logic: logic, h: h),
      if (!progressOnly) ...[
        const SizedBox(height: 18),
        const FicheTitle('TOUS LES RANGS'),
        const SizedBox(height: 4),
        RankRows(logic: logic, h: h),
      ],
    ]);
  }
}

/// Les 25 rangs, du sommet au plancher : le sien en doré, celui de demain si rien en ambre, les noms pas encore atteints
/// cachés. [meKey] se pose sur la ligne du rang du moment, pour y amener la liste.
class RankRows extends StatelessWidget {
  final AppLogic logic;
  final WeekHours h;
  final Key? meKey;
  const RankRows({super.key, required this.logic, required this.h, this.meKey});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final now = hoursRankNow(logic, h);
    final me = now.rank.level;
    final fall = now.frozen ? me : rankTomorrow(h).level;
    Widget row(int level) {
      final open = rankUnlocked(level, now.top) || level == me;
      final mine = level == me;
      final falls = level == fall && fall < me;
      final summit = level == kRankMax;
      final color = mine ? cs.onSurface : (open ? cs.onSurface.withValues(alpha: .85) : cs.onSurface.withValues(alpha: .4));
      return Padding(
        key: mine ? meKey : null,
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: mine ? kRankGold.withValues(alpha: .16) : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            key: ValueKey('rank-row-$level'),
            borderRadius: BorderRadius.circular(11),
            onTap: summit ? () => showSummitCard(context, logic, h) : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                border: mine
                    ? Border.all(color: kRankGold.withValues(alpha: .55))
                    : (falls ? Border.all(color: kHoursLoss.withValues(alpha: .6)) : null),
              ),
              child: Row(children: [
                SizedBox(width: 30, child: Text('$level', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: summit ? kRankGold : color))),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: open ? rankName(level) : _masked),
                      if (summit) const TextSpan(text: '  ★', style: TextStyle(color: kRankGold)),
                      if (mine) TextSpan(text: now.frozen ? '  · toi ❄' : '  · toi', style: const TextStyle(color: kRankGold)),
                    ]),
                    key: ValueKey('rank-name-$level'),
                    style: TextStyle(fontSize: 14.5, fontWeight: mine ? FontWeight.w800 : FontWeight.w600, color: summit && open ? kRankGold : color),
                  ),
                ),
                if (!open) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(Icons.lock_outline_rounded, size: 14, color: cs.onSurface.withValues(alpha: .35))),
                Text(falls ? 'demain si rien' : spanExact(rankFloorMin(level)),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: falls ? kHoursLoss : (mine ? cs.onSurface : mute))),
              ]),
            ),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var l = kRankMax; l >= 0; l--) row(l)]);
  }
}

/// Ta semaine, rang par rang (demande user 2026-12-16) : une colonne par jour vécu, du plus ancien à aujourd'hui, à la
/// hauteur de son rang de fin de journée ; ▲ / ▼ quand il a changé depuis la veille ; toucher un jour = son détail.
class RankWeekStrip extends StatefulWidget {
  final AppLogic logic;
  final WeekHours h;

  /// Tests : l'heure à la place de l'horloge.
  final DateTime? now;
  const RankWeekStrip({super.key, required this.logic, required this.h, this.now});

  @override
  State<RankWeekStrip> createState() => _RankWeekStripState();
}

const _frozenBlue = Color(0xFF7FB6FF);

class _RankWeekStripState extends State<RankWeekStrip> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final week = rankWeekNow(widget.logic, widget.h, widget.now ?? DateTime.now());
    if (week.isEmpty) return const SizedBox.shrink();
    final top = widget.logic.hoursRankTop;
    final picked = (_picked ?? week.length - 1).clamp(0, week.length - 1);
    var lo = week.first.level, hi = week.first.level;
    for (final d in week) {
      if (d.level < lo) lo = d.level;
      if (d.level > hi) hi = d.level;
    }
    // Le plus bas rang de la semaine garde une marche visible ; une semaine plate reste à mi-hauteur.
    final base = lo > 0 ? lo - 1 : 0;
    double frac(int level) => hi == lo ? .6 : (level - base) / (hi - base);
    final delta = week.last.level - week.first.level;
    const barMax = 58.0;

    Widget column(int i) {
      final d = week[i];
      final diff = i == 0 ? 0 : d.level - week[i - 1].level;
      final on = i == picked;
      final color = d.frozen ? _frozenBlue : kRankGold;
      return Expanded(
        child: InkWell(
          key: ValueKey('rank-day-$i'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _picked = i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                height: 12,
                child: diff == 0
                    ? null
                    : Text(diff > 0 ? '▲' : '▼',
                        key: ValueKey('rank-day-move-$i'), style: TextStyle(fontSize: 9, height: 1.2, color: diff > 0 ? kHoursActive : kHoursLoss)),
              ),
              Text('${d.level}',
                  key: ValueKey('rank-day-level-$i'),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: d.today ? color : cs.onSurface.withValues(alpha: .85))),
              const SizedBox(height: 4),
              SizedBox(
                height: barMax,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: 22,
                    height: 8 + (barMax - 8) * frac(d.level).clamp(0.0, 1.0),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: d.today ? 1 : .42),
                      borderRadius: BorderRadius.circular(6),
                      border: on ? Border.all(color: cs.onSurface, width: 1.5) : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(rankDayShort(d),
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(fontSize: 11.5, fontWeight: on ? FontWeight.w800 : FontWeight.w500, color: on ? cs.onSurface : mute)),
            ]),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('rank-week'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.onSurface.withValues(alpha: .1)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('TA SEMAINE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: kRankGold)),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(rankWeekLine(week),
                    key: const ValueKey('rank-week-line'),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: delta > 0 ? kHoursActive : (delta < 0 ? kHoursLoss : mute))),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [for (var i = 0; i < week.length; i++) column(i)]),
        const SizedBox(height: 8),
        Text(rankDayLine(week[picked], top), key: const ValueKey('rank-day-line'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text('Le rang de chaque fin de journée. Touche un jour pour le détail.', style: TextStyle(fontSize: 12, color: mute)),
      ]),
    );
  }
}

/// La carte du sommet : son nom et son histoire une fois atteint, la distinction dans tous les cas.
Future<void> showSummitCard(BuildContext context, AppLogic logic, WeekHours h) {
  return showFiche<void>(context, builder: (ctx, scroll) => _SummitCard(logic: logic, h: h, scroll: scroll));
}

const _months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

class _SummitCard extends StatelessWidget {
  final AppLogic logic;
  final WeekHours h;
  final ScrollController scroll;
  const _SummitCard({required this.logic, required this.h, required this.scroll});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final top = logic.hoursRankTop;
    final got = rankUnlocked(kRankMax, top);
    final (best, bestAt) = bestActiveWindow(sessions: logic.state.sessions, activities: logic.state.activities, leisureIds: leisureActivityIds, now: DateTime.now());
    final bestLevel = rankLevelOf(best);
    final missing = rankFloorMin(kRankMax) - h.activeMin;
    Widget line(String label, String value, {Color? color, String? key}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(fontSize: 13.5, color: mute))),
            Flexible(
                child: Text(value,
                    key: key == null ? null : ValueKey(key), textAlign: TextAlign.right, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: color ?? cs.onSurface))),
          ]),
        );
    return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
      const FicheHeader(title: 'Rang 25', chip: 'le sommet', chipColor: kRankGold),
      const SizedBox(height: 14),
      Container(
        key: const ValueKey('summit-card'),
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: kRankGold.withValues(alpha: .5)),
          gradient: const RadialGradient(center: Alignment(0, -1), radius: 1.25, colors: [Color(0xFF8A161B), Color(0xFF3E0C11), Color(0xFF1C090C)], stops: [0, .58, 1]),
        ),
        child: Column(children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF5C0F14), border: Border.all(color: kRankGold, width: 2.5)),
            child: Icon(got ? Icons.star_rounded : Icons.lock_outline_rounded, size: got ? 72 : 44, color: kRankGold),
          ),
          const SizedBox(height: 14),
          const Text('LE SOMMET · 100 HEURES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: kRankGold)),
          const SizedBox(height: 6),
          Text(got ? kRankSummitName.toUpperCase() : '? ? ? ? ? ? ?',
              key: const ValueKey('summit-name'),
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: kAppFont, fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: 2.5, color: Colors.white, height: 1.05)),
          const SizedBox(height: 10),
          Text(
              got
                  ? 'En URSS, un oudarnik était un « travailleur de choc » : celui qui dépassait la norme et qu\'on donnait en exemple à tout l\'atelier.'
                  : 'Son nom se découvre en l\'atteignant.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, height: 1.45, color: Color(0xFFF4DAD3))),
        ]),
      ),
      const SizedBox(height: 18),
      const FicheTitle('LA DISTINCTION'),
      line('Ce qu\'il faut', '100 h actives en 7 jours'),
      line('Autrement dit', '14 h 20 par jour, 7 jours de suite'),
      line(
          'Ton record',
          best <= 0
              ? 'rien encore'
              : '${spanExact(best)} · ${rankLabel(bestLevel, top)}${bestAt == null ? '' : ' · ${bestAt.day} ${_months[bestAt.month - 1]}'}',
          key: 'summit-record'),
      line('Obtenu', got ? 'oui' : 'pas encore', color: got ? kHoursActive : kHoursLoss, key: 'summit-got'),
      if (missing > 0)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('Aujourd\'hui, il te manque ${spanExact(missing)}.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: mute)),
        ),
    ]);
  }
}

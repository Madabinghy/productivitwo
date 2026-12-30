import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/utils/game_rules.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show showFiche, FicheHeader;
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart' show showSummitCard;
import 'package:productivitwo_v1/widgets/info_dot.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show kRankGold;

/// La grille des 25 rangs (demande user 2026-12-30) : rien d'autre que les rangs, une ligne par famille, le sommet en
/// bas. La semaine et le calendrier restent dans l'échelle (`showHoursRankSheet`).
Future<void> showRankGridSheet(BuildContext context, AppLogic logic, WeekHours h) =>
    showFiche<void>(context, builder: (ctx, scroll) => _RankGrid(logic: logic, h: h, scroll: scroll));

/// Combien de rangs sont découverts : le meilleur atteint, celui du moment compris.
int ranksFound(int level, int? top) => math.max(level, top ?? 0).clamp(0, kRankMax);

class _RankGrid extends StatelessWidget {
  final AppLogic logic;
  final WeekHours h;
  final ScrollController scroll;
  const _RankGrid({required this.logic, required this.h, required this.scroll});

  @override
  Widget build(BuildContext context) {
    final now = hoursRankNow(logic, h);
    final me = now.rank.level;
    final found = ranksFound(me, now.top);
    Widget tile(int level) => _RankTile(
          level: level,
          open: level <= found,
          mine: level == me,
          next: level == found + 1,
          onTap: level == kRankMax ? () => showSummitCard(context, logic, h) : null,
        );
    return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
      FicheHeader(title: 'Les 25 rangs', chip: '$found ${found > 1 ? 'découverts' : 'découvert'}', chipColor: kRankGold, info: const InfoDot(kRuleHoursRank)),
      const SizedBox(height: 14),
      for (var first = 1; first < kRankMax; first += 3)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: tile(first + i))],
            ]),
          ),
        ),
      tile(kRankMax),
    ]);
  }
}

/// Un rang : plein une fois découvert, doré quand c'est le tien, cerclé de doré quand c'est le prochain à débloquer.
class _RankTile extends StatelessWidget {
  final int level;
  final bool open, mine, next;
  final VoidCallback? onTap;
  const _RankTile({required this.level, required this.open, required this.mine, required this.next, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = open ? cs.onSurface : cs.onSurface.withValues(alpha: .5);
    final gold = mine || next || (open && level == kRankMax);
    final state = mine ? 'ton rang' : (next ? 'le prochain' : null);
    return Semantics(
      button: onTap != null,
      label: 'Rang $level, ${open ? rankName(level) : 'à découvrir'}, ${spanExact(rankFloorMin(level))}${state == null ? '' : ', $state'}',
      child: Material(
        color: mine ? kRankGold.withValues(alpha: .2) : cs.onSurface.withValues(alpha: open ? .09 : .03),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: gold ? BorderSide(color: kRankGold.withValues(alpha: mine ? 1 : .6), width: mine ? 1.6 : 1.2) : BorderSide(color: cs.onSurface.withValues(alpha: .08)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('rank-grid-$level'),
          onTap: onTap,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('$level', style: TextStyle(fontSize: 19, height: 1.15, fontWeight: FontWeight.w800, color: open || next ? kRankGold : ink)),
                  const Spacer(),
                  if (!open)
                    Icon(Icons.lock_outline_rounded, size: 14, color: next ? kRankGold : ink)
                  else if (level == kRankMax)
                    const Icon(Icons.star_rounded, size: 18, color: kRankGold),
                ]),
                const SizedBox(height: 3),
                // La famille, puis l'adjectif dessous : un mot long se réduit, il n'est jamais coupé en deux.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(open ? rankName(level).replaceFirst(' ', '\n') : '? ? ?',
                      key: ValueKey('rank-grid-name-$level'), softWrap: false, style: TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w700, color: ink)),
                ),
                const SizedBox(height: 3),
                Text(state ?? spanExact(rankFloorMin(level)),
                    style: TextStyle(fontSize: 12, height: 1.2, fontWeight: state == null ? FontWeight.w500 : FontWeight.w700, color: state == null ? cs.onSurface.withValues(alpha: .6) : kRankGold)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

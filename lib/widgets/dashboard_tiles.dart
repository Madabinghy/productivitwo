import 'package:flutter/material.dart';
import 'package:productivitwo_v1/widgets/badge_card.dart';
import 'package:productivitwo_v1/utils/badge_cards.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart' show BadgeState;
import 'package:productivitwo_v1/utils/dashboard_tiles.dart';
import 'package:productivitwo_v1/utils/stakes.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show FicheHeader;
import 'package:productivitwo_v1/widgets/stakes_section.dart' show kStakeLose, kStakeTier, kStakeHunt, StakeGauge;

/// « TON TABLEAU DE BORD » (lot 3) : une tuile par vue, son état en une ligne,
/// tap = la vue complète.
class DashboardTiles extends StatelessWidget {
  final ProgramTile? program;
  final DashTile? routines;
  final DashTile? objectives;
  final DashTile? badges;
  final DashTile? perfect;
  /// Journée parfaite sur toute la largeur, sous Programme (mobile, 2026-11-03 :
  /// la tuile Routines a disparu, doublon de Journée parfaite et du lanceur).
  final bool perfectWide;
  /// Le mode du moment en tuile carrée, à droite de Journée parfaite (mobile, 2026-11-03).
  final Widget? modeTile;
  /// La jauge des 7 jours, seule, en tuile carrée à droite de Programme (mobile).
  final Widget? hoursTile;
  /// Le rang de la jauge, en tuile : sous Objectifs, à droite de Collection (mobile, demande user 2026-12-11).
  final Widget? rankTile;
  final DashTile? actions;
  final DashTile? projects;
  final VoidCallback? onProgram;
  final VoidCallback? onRoutines;
  final VoidCallback? onObjectives;
  final VoidCallback? onBadges;
  /// Le compteur « 9 / 72 » de la tuile Badges : la galerie complète (2026-10-30).
  final VoidCallback? onBadgesGallery;
  final VoidCallback? onPerfect;
  final VoidCallback? onActions;
  final VoidCallback? onProjects;
  /// Web large : toutes les tuiles sur une rangée (Programme et Projets
  /// deux fois plus larges), sans titre de section.
  final bool row;
  const DashboardTiles({
    super.key,
    this.row = false,
    this.program,
    this.routines,
    this.objectives,
    this.badges,
    this.perfect,
    this.actions,
    this.projects,
    this.onProgram,
    this.onRoutines,
    this.onObjectives,
    this.onBadges,
    this.onBadgesGallery,
    this.onPerfect,
    this.perfectWide = false,
    this.modeTile,
    this.hoursTile,
    this.rankTile,
    this.onActions,
    this.onProjects,
  });

  @override
  Widget build(BuildContext context) {
    final small = <(DashTile, VoidCallback?)>[
      // Journée parfaite à côté de Routines, Objectifs en dessous près de
      // Badges (retour user 2026-10-30).
      if (routines != null) (routines!, onRoutines),
      if (perfect != null && !(perfectWide && !row)) (perfect!, onPerfect),
      if (badges != null) (badges!, onBadges),
      if (objectives != null) (objectives!, onObjectives),
      if (actions != null) (actions!, onActions),
    ];
    if (row) {
      final all = <(DashTile, VoidCallback?, int)>[
        if (program != null) (program!, onProgram, 2),
        for (final t in small) (t.$1, t.$2, 1),
        if (projects != null) (projects!, onProjects, 2),
      ];
      if (all.isEmpty) return const SizedBox.shrink();
      return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, t) in all.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(flex: t.$3, child: _Tile(tile: t.$1, onTap: t.$2, onBadgeTap: identical(t.$1, badges) ? onBadgesGallery : null)),
          ],
        ]),
      );
    }
    final rows = <Widget>[
      if (program != null)
        hoursTile == null
            ? _Tile(tile: program!, onTap: onProgram)
            // La bande de Programme mesure sa largeur : pas de hauteur intrinsèque possible, la tuile carrée
            // s'étire donc sur la hauteur de Programme (104 au moins).
            : Stack(children: [
                Padding(
                  padding: const EdgeInsets.only(right: 112),
                  child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 104), child: _Tile(tile: program!, onTap: onProgram)),
                ),
                Positioned(right: 0, top: 0, bottom: 0, width: 104, child: hoursTile!),
              ]),
      if (perfectWide && perfect != null)
        modeTile == null
            ? _Tile(tile: perfect!, onTap: onPerfect)
            : IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _Tile(tile: perfect!, onTap: onPerfect)),
                  const SizedBox(width: 8),
                  ConstrainedBox(constraints: const BoxConstraints(minHeight: 104), child: SizedBox(width: 104, child: modeTile)),
                ]),
              ),
      ..._smallRows(small),
      if (projects != null) _Tile(tile: projects!, onTap: onProjects),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
        child: Text('TON TABLEAU DE BORD', style: TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w800, color: kBText3)),
      ),
      for (final r in rows) Padding(padding: const EdgeInsets.only(bottom: 8), child: r),
    ]);
  }
}

extension on DashboardTiles {
  /// Les petites tuiles deux par deux. Sur mobile (`perfectWide`), Collection
  /// prend la gauche et les deux suivantes (Objectifs, puis le rang ou
  /// Actions…) s'empilent à droite, à sa hauteur (retour user 2026-11-03) ;
  /// une tuile seule restante prend toute la largeur. Le rang se place juste
  /// sous Objectifs (demande user 2026-12-11).
  List<Widget> _smallRows(List<(DashTile, VoidCallback?)> small) {
    final rows = <Widget>[];
    final cells = <Widget>[];
    Widget? left, objCell;
    final rank = perfectWide ? rankTile : null;
    for (final t in small) {
      final w = _tile(t);
      cells.add(w);
      if (identical(t.$1, badges)) left = w;
      if (identical(t.$1, objectives)) {
        objCell = w;
        if (rank != null) cells.add(rank);
      }
    }
    if (rank != null && objCell == null) cells.add(rank);
    var rest = cells;
    if (perfectWide && left != null && cells.length >= 3) {
      final others = [for (final c in cells) if (!identical(c, left)) c];
      final right = <Widget>[if (objCell != null) objCell];
      for (final c in others) {
        if (right.length >= 2) break;
        if (!right.any((r) => identical(r, c))) right.add(c);
      }
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: left),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: right[0]),
              const SizedBox(height: 8),
              Expanded(child: right[1]),
            ]),
          ),
        ]),
      ));
      rest = [for (final c in others) if (!right.any((r) => identical(r, c))) c];
    }
    for (var k = 0; k < rest.length; k += 2) {
      rows.add(k + 1 < rest.length
          ? IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: rest[k]),
                const SizedBox(width: 8),
                Expanded(child: rest[k + 1]),
              ]),
            )
          : (perfectWide ? rest[k] : IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: rest[k]),
                const SizedBox(width: 8),
                const Expanded(child: SizedBox()),
              ]),
            )));
    }
    return rows;
  }

  Widget _tile((DashTile, VoidCallback?) t) => _Tile(tile: t.$1, onTap: t.$2, onBadgeTap: identical(t.$1, badges) ? onBadgesGallery : null);
}

Color _markColor(TileMark m) => switch (m) {
      TileMark.on => kBPrimary,
      TileMark.warn => kStakeHunt,
      TileMark.current => kStakeTier,
      TileMark.off => kBRaised,
    };

class _Tile extends StatelessWidget {
  final DashTile tile;
  final VoidCallback? onTap;
  /// Le coin de la tuile (« 9 / 72 ») devient un lien à part (galerie des badges).
  final VoidCallback? onBadgeTap;
  const _Tile({required this.tile, this.onTap, this.onBadgeTap});

  @override
  Widget build(BuildContext context) {
    final t = tile;
    return Material(
      color: kBSurface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBLine)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(t.label, style: const TextStyle(fontSize: 10.5, letterSpacing: .9, fontWeight: FontWeight.w800, color: kBText3)),
              const Spacer(),
              if (t.badge != null && onBadgeTap != null)
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onBadgeTap,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 30),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(color: kBRaised, borderRadius: BorderRadius.circular(999)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: Text(t.badge!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kBText2, fontWeight: FontWeight.w700))),
                        const Icon(Icons.chevron_right_rounded, size: 15, color: kBText3),
                      ]),
                    ),
                  ),
                )
              else if (t.badge != null)
                Flexible(child: Text(t.badge!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: kBText4, fontWeight: FontWeight.w600))),
            ]),
            const SizedBox(height: 6),
            if (t is! ProgramTile && t.fan.isNotEmpty) ...[
              // Collection : l'éventail en grand, qui donne envie d'ouvrir l'album.
              Center(child: CardFan(cards: t.fan, width: 44)),
              const SizedBox(height: 8),
              Text(t.value, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kBText, height: 1.15)),
            ]
            else if (t is! ProgramTile)
              Text(t.value, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kBText, height: 1.15)),
            if (t is ProgramTile) ...[
              Text(t.value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kBText)),
              const SizedBox(height: 6),
              LayoutBuilder(builder: (context, box) => Stack(clipBehavior: Clip.none, children: [
              Row(children: [
                for (final (i, p) in t.strip.indexed)
                  Expanded(
                    flex: stripWeight(p.durationMin),
                    child: Container(
                      height: 10,
                      margin: EdgeInsets.only(right: i == t.strip.length - 1 ? 0 : 2),
                      decoration: BoxDecoration(
                        color: p.mark == TileMark.current ? kStakeTier.withValues(alpha: .25) : _markColor(p.mark),
                        borderRadius: BorderRadius.circular(3),
                        border: p.mark == TileMark.current ? Border.all(color: kStakeTier, width: 1.5) : null,
                      ),
                    ),
                  ),
              ]),
              // Trait rouge « maintenant » (2026-11-02, retour user).
              if (t.nowAt case final at?)
                Positioned(
                  left: (box.maxWidth * at - 1).clamp(0.0, box.maxWidth - 2),
                  top: -3,
                  bottom: -3,
                  child: Container(width: 2, decoration: BoxDecoration(color: const Color(0xFFE5484D), borderRadius: BorderRadius.circular(1))),
                ),
            ])),
            ] else if (t.stairs && t.mini.isNotEmpty) ...[
              // L'escalier de la remontée : une marche par série, ravivées en braise, la prochaine cerclée.
              const SizedBox(height: 8),
              SizedBox(
                height: 40,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final (i, m) in t.mini.indexed)
                    Expanded(
                      child: Container(
                        key: ValueKey('tile-step-$i'),
                        height: 6 + 34 * (i + 1) / t.mini.length,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          color: m == TileMark.on ? const Color(0xFFFF8A3D) : const Color(0xFF1F2A24),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                          border: m == TileMark.current ? Border.all(color: const Color(0xFFFFC27A), width: 1.4) : null,
                        ),
                      ),
                    ),
                ]),
              ),
            ] else if (t.mini.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(children: [
                for (final (i, m) in t.mini.indexed)
                  Expanded(
                    child: Container(
                      height: 6,
                      margin: EdgeInsets.only(right: i == t.mini.length - 1 ? 0 : 3),
                      decoration: BoxDecoration(color: _markColor(m), borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
              ]),
            ],
            const SizedBox(height: 6),
            Text(t.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kBText3, height: 1.3)),
          ]),
        ),
      ),
    );
  }
}

/// Écran « Badges en jeu » : tout ce qui bouge aujourd'hui, trié comme la
/// liste EN JEU (se perd ce soir, palier ce soir, chasses), puis les plus
/// proches. Bouton = le geste ; « Tous les badges » = la galerie.
class BadgesInPlayScreen extends StatelessWidget {
  final BadgesInPlay data;
  final void Function(Stake s)? onRun;
  final VoidCallback? onAll;
  /// Feuille (`showFiche`, Aujourd'hui mobile) : liste sans Scaffold, sur le
  /// défilement de la feuille, avec l'en-tête des fiches.
  final ScrollController? sheetScroll;
  const BadgesInPlayScreen({super.key, required this.data, this.onRun, this.onAll, this.sheetScroll});

  @override
  Widget build(BuildContext context) {
    Widget fam(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
          child: Text(t, style: const TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w800, color: kBText3)),
        );
    Widget stakeRow((Stake, StakeGain) e, Color c, String pill, {BadgeState? card}) {
      final (s, g) = e;
      return _BadgeLine(
        color: c,
        card: card,
        title: s.gesture.title,
        sub: [g.label, if (s.gesture.progress != null) s.gesture.progress!].join(' · '),
        pill: pill,
        gauge: g.gauge,
        action: onRun == null
            ? null
            : () {
                onRun!(s);
                Navigator.of(context).maybePop();
              },
        actionLabel: switch (s.gesture.kind) {
          StakeGestureKind.routine => '+1',
          StakeGestureKind.activity => 'Chrono',
          StakeGestureKind.block => 'Lancer',
          StakeGestureKind.action => 'Focus',
          StakeGestureKind.reading => 'Noter',
        },
      );
    }

    final sheet = sheetScroll != null;
    final list = ListView(
        controller: sheetScroll,
        padding: sheet ? const EdgeInsets.fromLTRB(20, 14, 20, 32) : const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (sheet) FicheHeader(title: 'Badges en jeu', chip: '${data.today} aujourd’hui', chipColor: kStakeHunt),
          if (data.today == 0)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: Text('Rien ne se joue ce soir côté badges.', style: TextStyle(color: kBText3, fontSize: 14)),
            ),
          if (data.losing.isNotEmpty) ...[fam('SE PERD CE SOIR'), for (final e in data.losing) stakeRow(e, kStakeLose, 'ce soir')],
          if (data.tiers.isNotEmpty) ...[
            fam('CARTE CE SOIR'),
            for (final e in data.tiers)
              if (data.tierCards[e.$2.sourceId] case final c?)
                stakeRow(e, kStakeTier, 'carte ${rarityLabel(rarityOf(c)).toLowerCase()}', card: c)
              else
                stakeRow(e, kStakeTier, '+1 palier'),
          ],
          if (data.hunts.isNotEmpty) ...[fam('CHASSES'), for (final e in data.hunts) stakeRow(e, kStakeHunt, 'chasse')],
          if (data.near.isNotEmpty) ...[
            fam('PROCHES'),
            for (final b in data.near)
              _BadgeLine(
                color: kBText3,
                card: b,
                title: b.def.name,
                sub: '${b.value.toInt()} / ${b.nextTarget} ${b.def.unit}'.trim(),
                pill: '${(b.value / b.nextTarget! * 100).round()} %',
                gauge: (done: b.value.toInt(), after: b.value.toInt(), total: b.nextTarget!),
              ),
          ],
          if (onAll != null) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onAll,
              icon: const Icon(Icons.workspace_premium_outlined),
              label: const Text('Tous les badges'),
              style: OutlinedButton.styleFrom(foregroundColor: kBText2, minimumSize: const Size.fromHeight(44)),
            ),
          ],
        ],
      );
    if (sheet) return list;
    return Scaffold(
      backgroundColor: kBBg,
      appBar: AppBar(
        backgroundColor: kBBg,
        foregroundColor: kBText,
        title: Text('Badges en jeu · ${data.today}'),
      ),
      body: list,
    );
  }
}

class _BadgeLine extends StatelessWidget {
  final Color color;
  final String title;
  final String sub;
  final String pill;
  final ({int done, int after, int total})? gauge;
  final VoidCallback? action;
  final String? actionLabel;
  /// La carte en jeu (à la place du trait de couleur).
  final BadgeState? card;
  const _BadgeLine({this.card, required this.color, required this.title, required this.sub, required this.pill, this.gauge, this.action, this.actionLabel});

  @override
  Widget build(BuildContext context) {
    final g = gauge;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(color: kBSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBLine)),
      child: Row(children: [
        if (card != null) BadgeCardView(state: card!, width: 34) else Container(width: 6, height: 36, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kBText))),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: color.withValues(alpha: .14), borderRadius: BorderRadius.circular(6)),
                child: Text(pill, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
              ),
            ]),
            const SizedBox(height: 3),
            Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kBText3)),
            if (g != null && g.total > 0) ...[
              const SizedBox(height: 6),
              StakeGauge(done: g.done, after: g.after, total: g.total, color: color),
            ],
          ]),
        ),
        if (action != null) ...[
          const SizedBox(width: 8),
          FilledButton.tonal(
            style: FilledButton.styleFrom(backgroundColor: color.withValues(alpha: .16), foregroundColor: color, padding: const EdgeInsets.symmetric(horizontal: 12)),
            onPressed: action,
            child: Text(actionLabel ?? 'Faire', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ]),
    );
  }
}


/// Trois cartes en éventail (tuile Badges).
class CardFan extends StatelessWidget {
  final List<BadgeState> cards;
  final double width;
  const CardFan({super.key, required this.cards, this.width = 30});

  @override
  Widget build(BuildContext context) {
    final n = cards.length.clamp(0, 3);
    final step = width * .55;
    return SizedBox(
      width: width + (n - 1) * step,
      height: width * 7 / 5 + 6,
      child: Stack(clipBehavior: Clip.none, children: [
        for (var i = n - 1; i >= 0; i--)
          Positioned(
            left: (n - 1 - i) * step,
            top: 3,
            child: Transform.rotate(angle: (i - (n - 1) / 2) * -.14, child: BadgeCardView(state: cards[i], width: width)),
          ),
      ]),
    );
  }
}

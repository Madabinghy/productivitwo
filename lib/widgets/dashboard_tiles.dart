import 'package:flutter/material.dart';
import 'package:productivitwo_v1/widgets/badge_card.dart';
import 'package:productivitwo_v1/utils/badge_cards.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart' show BadgeState;
import 'package:productivitwo_v1/utils/dashboard_tiles.dart';
import 'package:productivitwo_v1/utils/stakes.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/fiche.dart' show FicheHeader;
import 'package:productivitwo_v1/widgets/stakes_section.dart' show kStakeLose, kStakeTier, kStakeHunt, StakeGauge;

/// Le tableau de bord d'Aujourd'hui. Sur mobile (proposition B validée le 2026-12-12, « la jauge en tête ») : la
/// carte des 7 jours et du rang en tête ([hero]), puis une grille de tuiles ÉGALES, deux par rangée — Programme,
/// Discipline, Parole ou Actions, Objectifs, Badges, le mode du moment — pour que tout tienne sur un écran.
/// Une tuile donne son état en une ligne ; tap = la vue complète.
class DashboardTiles extends StatelessWidget {
  final ProgramTile? program;
  final DashTile? routines;
  final DashTile? objectives;
  final DashTile? badges;
  final DashTile? perfect;
  /// La jauge des 7 jours et le rang, en une carte, au-dessus de la grille (mobile).
  final Widget? hero;
  /// Le mode du moment : la dernière tuile de la grille (mobile).
  final Widget? modeTile;
  /// La carte de routine qui se soude, à la place de la tuile Badges (mobile) : avec le mode, juste sous [hero].
  final Widget? weld;
  /// « Ma journée », sur toute la largeur, à la place de la tuile Programme (mobile).
  final Widget? day;
  final DashTile? actions;
  final DashTile? projects;
  final VoidCallback? onProgram;
  final VoidCallback? onRoutines;
  final VoidCallback? onObjectives;
  final VoidCallback? onBadges;
  final VoidCallback? onPerfect;
  final VoidCallback? onActions;
  final VoidCallback? onProjects;
  /// Web large : toutes les tuiles sur une rangée (Programme et Projets
  /// deux fois plus larges).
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
    this.onPerfect,
    this.hero,
    this.modeTile,
    this.weld,
    this.day,
    this.onActions,
    this.onProjects,
  });

  /// Hauteur d'une rangée de la grille (elle grandit si un texte agrandi le demande).
  static const kRowHeight = 100.0;

  @override
  Widget build(BuildContext context) {
    final tiles = <(DashTile, VoidCallback?)>[
      if (program != null) (program!, onProgram),
      if (routines != null) (routines!, onRoutines),
      if (perfect != null) (perfect!, onPerfect),
      if (actions != null) (actions!, onActions),
      if (objectives != null) (objectives!, onObjectives),
      if (badges != null && weld == null) (badges!, onBadges),
    ];
    if (row) {
      final all = <(DashTile, VoidCallback?, int)>[
        for (final t in tiles) (t.$1, t.$2, identical(t.$1, program) ? 2 : 1),
        if (projects != null) (projects!, onProjects, 2),
      ];
      if (all.isEmpty) return const SizedBox.shrink();
      return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, t) in all.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(flex: t.$3, child: _Tile(tile: t.$1, onTap: t.$2)),
          ],
        ]),
      );
    }
    final head = weld != null && modeTile != null;
    final cells = <Widget>[
      if (weld != null && !head) weld!,
      for (final t in tiles) _Tile(tile: t.$1, onTap: t.$2),
      if (weld == null && modeTile != null) modeTile!,
    ];
    Widget pair(Widget a, Widget b) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kRowHeight),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]),
          ),
        );
    final rows = <Widget>[
      if (hero != null) hero!,
      if (head) pair(weld!, modeTile!),
      if (day != null) day!,
      for (var k = 0; k < cells.length; k += 2)
        // Une tuile seule en fin de grille prend toute la largeur.
        k + 1 < cells.length ? pair(cells[k], cells[k + 1]) : cells[k],
      if (projects != null) _Tile(tile: projects!, onTap: onProjects, wide: true),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, r) in rows.indexed) Padding(padding: EdgeInsets.only(bottom: i == rows.length - 1 ? 0 : 8), child: r),
    ]);
  }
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
  /// Tuile sur toute la largeur (Projets) : le titre et la sous-ligne ont deux lignes.
  final bool wide;
  const _Tile({required this.tile, this.onTap, this.wide = false});

  @override
  Widget build(BuildContext context) {
    final t = tile;
    final bars = t is ProgramTile ? t.strip.isNotEmpty : t.mini.isNotEmpty;
    return Material(
      color: kBSurface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBLine)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(t.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, height: 1.2, letterSpacing: .9, fontWeight: FontWeight.w800, color: kBText3))),
              if (t.badge != null)
                Text(t.badge!, maxLines: 1, style: const TextStyle(fontSize: 11, height: 1.15, color: kBText4, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 6),
            if (t is ProgramTile)
              // Le bloc en cours : son titre peut être long, il est coupé plutôt que réduit.
              Text(t.value, maxLines: wide ? 2 : 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kBText, height: 1.5))
            else if (wide)
              Text(t.value, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kBText, height: 1.15))
            else
              // Une valeur courte (« Il manque 6 », « 2 / 3 au rythme ») : jamais coupée, réduite si la tuile est étroite.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(t.value, maxLines: 1, softWrap: false, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.warn ? kBAttention : kBText, height: 1.15)),
              ),
            if (t is ProgramTile && t.strip.isNotEmpty) ...[
              const SizedBox(height: 6),
              Stack(clipBehavior: Clip.none, children: [
                Row(children: [
                  for (final (i, p) in t.strip.indexed)
                    Expanded(
                      flex: stripWeight(p.durationMin),
                      child: Container(
                        height: 8,
                        margin: EdgeInsets.only(right: i == t.strip.length - 1 ? 0 : 2),
                        decoration: BoxDecoration(
                          color: p.mark == TileMark.current ? kStakeTier.withValues(alpha: .25) : _markColor(p.mark),
                          borderRadius: BorderRadius.circular(3),
                          border: p.mark == TileMark.current ? Border.all(color: kStakeTier, width: 1.5) : null,
                        ),
                      ),
                    ),
                ]),
                // Trait rouge « maintenant » (2026-11-02, retour user). Placé par alignement, sans mesurer la
                // largeur : la tuile vit dans une rangée à hauteur commune.
                if (t.nowAt case final at?)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: -3,
                    bottom: -3,
                    child: Align(
                      alignment: Alignment(at.clamp(0.0, 1.0) * 2 - 1, 0),
                      child: Container(key: const Key('program-now'), width: 2, decoration: BoxDecoration(color: const Color(0xFFE5484D), borderRadius: BorderRadius.circular(1))),
                    ),
                  ),
              ]),
            ] else if (t is! ProgramTile && t.stairs && t.mini.isNotEmpty) ...[
              // L'escalier de la remontée : une marche par série, ravivées en braise, la prochaine cerclée.
              const SizedBox(height: 6),
              SizedBox(
                height: 24,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final (i, m) in t.mini.indexed)
                    Expanded(
                      child: Container(
                        key: ValueKey('tile-step-$i'),
                        height: 5 + 19 * (i + 1) / t.mini.length,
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
            ] else if (t is! ProgramTile && t.mini.isNotEmpty) ...[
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
            // Avec une bande ou des cases, une ligne ; sinon deux (les noms des séries à sauver).
            Text(t.sub, maxLines: bars && !wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kBText3, height: 1.3)),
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

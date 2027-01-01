import 'package:flutter/material.dart';
import 'package:productivitwo_v1/utils/activity_cards.dart';
import 'package:productivitwo_v1/widgets/activity_card_view.dart';
import 'package:flutter/rendering.dart' show SliverConstraints, SliverGridLayout, SliverGridRegularTileLayout;
import 'package:productivitwo_v1/catalog/catalog_art.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/widgets/fiche.dart';
import 'package:productivitwo_v1/widgets/udarnik_view.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

const _copper = Color(0xFFFFB45C);

/// L'atelier (2027-01-01) : toutes les cartes de routine. Les dessins du catalogue sans routine n'en montrent que la première pièce, en pointillé. Toucher une carte = la voir en grand.
Future<void> showWorkshop(BuildContext context,
    {required Listenable listenable, required List<WeldCard> Function() cards, List<ActivityCard> Function()? activities, required String badgesNote, Widget? Function()? story, Widget? Function()? udarnik, ({String id, DateTime since})? Function()? running, void Function(WeldCard card)? onCard, VoidCallback? onBadges, VoidCallback? onCatalog}) {
  return showFiche<void>(context,
      builder: (ctx, scroll) => ListenableBuilder(
            listenable: listenable,
            builder: (ctx, _) => WorkshopView(
                cards: cards(),
                activities: activities?.call() ?? const [],
                badgesNote: badgesNote,
                story: story?.call(),
                udarnik: udarnik?.call(),
                runningId: running?.call()?.id,
                onCard: onCard,
                onBadges: onBadges,
                onCatalog: onCatalog,
                scroll: scroll),
          ));
}

class WorkshopView extends StatelessWidget {
  final List<WeldCard> cards;
  final String badgesNote;

  /// L'Udarnik des rangs ([UdarnikRow]), null sans la jauge des 7 jours.
  final Widget? udarnik;

  /// L'histoire des rangs (`RankStoryRow`), au-dessus.
  final Widget? story;

  /// Une carte en cours ouvre sa page ; une carte finie se regarde en grand.
  final String? runningId;
  final void Function(WeldCard card)? onCard;
  final VoidCallback? onBadges, onCatalog;
  final ScrollController? scroll;

  /// Une carte par activité, soudée par ses heures de chrono.
  final List<ActivityCard> activities;
  const WorkshopView({super.key, required this.cards, this.activities = const [], required this.badgesNote, this.story, this.udarnik, this.runningId, this.onCard, this.onBadges, this.onCatalog, this.scroll});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final w = weldWorkshop(cards, CatalogArt.all);
    Widget title(String t) => SliverToBoxAdapter(child: FicheTitle(t));
    Widget grid(List<Widget> items) => SliverGrid(
          gridDelegate: _CardGrid(MediaQuery.textScalerOf(context).scale(1)),
          delegate: SliverChildListDelegate(items),
        );
    Widget own(WeldCard c) => _Card(
          key: ValueKey('workshop-${c.id}'),
          card: c,
          line: weldCount(c),
          onTap: () => onCard != null && (!c.complete || weldIsLive(c, runningId))
              ? onCard!(c)
              : showBigCard(context, _face(c, 270), c.name, c.complete ? '${weldCount(c)} d’affilée · carte complète' : weldCount(c)),
        );
    return CustomScrollView(controller: scroll, slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        sliver: SliverMainAxisGroup(slivers: [
          SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FicheHeader(title: 'L’atelier', kpi: 'Des jours d’affilée soudent la carte : ${kWeldStages[0]}, ${kWeldStages[1]}, ${kWeldStages[2]}, puis la scène entière à ${kWeldStages[3]}.'),
              if (story != null) Padding(padding: const EdgeInsets.only(top: 12), child: story),
              if (udarnik != null) Padding(padding: const EdgeInsets.only(top: 12), child: udarnik),
              if (onBadges != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Material(
                    color: cs.onSurface.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(12),
                    child: ListTile(
                      key: const Key('workshop-badges'),
                      dense: true,
                      title: const Text('Mes badges et mes séries', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      subtitle: Text(badgesNote),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      onTap: onBadges,
                    ),
                  ),
                ),
            ]),
          ),
          if (activities.isNotEmpty) ...[
            title('MES ACTIVITÉS · ${activities.length}'),
            const SliverToBoxAdapter(child: FicheNote('Les heures de chrono soudent ces cartes : 10, 25, puis 50 h. Rien ne se perd.')),
            const SliverToBoxAdapter(child: SizedBox(height: 10)),
            grid([for (final c in activities) _activity(context, c)]),
          ],
          if (w.finished.isNotEmpty) ...[title('CARTES COMPLÈTES · ${w.finished.length}'), grid([for (final c in w.finished) own(c)])],
          if (w.building.isNotEmpty) ...[title('EN COURS · ${w.building.length}'), grid([for (final c in w.building) own(c)])],
          if (onCatalog != null && w.toFind.isNotEmpty) ...[
            title('À DÉCOUVRIR DANS LE CATALOGUE · ${w.toFind.length}'),
            grid([
              for (final r in w.toFind)
                _Card(key: ValueKey('workshop-find-${r.id}'), card: WeldCard(id: r.id, name: r.name, art: r, run: 0, today: false), line: r.cadence, onTap: onCatalog!),
            ]),
          ],
        ]),
      ),
    ]);
  }
}

Widget _face(WeldCard c, double width) => RepaintBoundary(
      child: CustomPaint(size: Size(width, width * 1.4), painter: WeldCardPainter(card: c, at: () => c.weldedDays, arc: () => 0)),
    );

Widget _activity(BuildContext context, ActivityCard c) {
  final h = c.hoursAt(DateTime.now());
  return _CardTile(
    key: ValueKey('workshop-act-${c.id}'),
    face: (w) => ActivityCardView(card: c, width: w),
    name: c.name,
    line: activityCount(h),
    complete: activityStagesWon(h) == kActivityStages.length,
    onTap: () => showActivityCard(context, c),
  );
}

class _Card extends StatelessWidget {
  final WeldCard card;
  final String line;
  final VoidCallback onTap;
  const _Card({super.key, required this.card, required this.line, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _CardTile(face: (w) => _face(card, w), name: card.name, line: line, complete: card.complete, onTap: onTap);
  }
}

class _CardTile extends StatelessWidget {
  final Widget Function(double width) face;
  final String name, line;
  final bool complete;
  final VoidCallback onTap;
  const _CardTile({super.key, required this.face, required this.name, required this.line, required this.complete, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: '${name}, $line',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: LayoutBuilder(
          builder: (_, box) => Column(children: [
            face(box.maxWidth),
            const SizedBox(height: 5),
            Text(name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.15, fontWeight: FontWeight.w700, color: cs.onSurface)),
            Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, height: 1.25, color: complete ? _copper : cs.onSurface.withValues(alpha: .6))),
          ]),
        ),
      ),
    );
  }
}

/// Trois cartes par rangée, leur légende dessous.
class _CardGrid extends SliverGridDelegate {
  final double text;
  const _CardGrid(this.text);

  @override
  SliverGridLayout getLayout(SliverConstraints c) {
    const gap = 12.0;
    final w = (c.crossAxisExtent - gap * 2) / 3, h = w * 1.4 + 8 + 44 * text;
    return SliverGridRegularTileLayout(
        crossAxisCount: 3, mainAxisStride: h + gap, crossAxisStride: w + gap, childMainAxisExtent: h, childCrossAxisExtent: w, reverseCrossAxis: false);
  }

  @override
  bool shouldRelayout(_CardGrid o) => o.text != text;
}

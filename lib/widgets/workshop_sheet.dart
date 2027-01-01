import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SliverConstraints, SliverGridLayout, SliverGridRegularTileLayout;
import 'package:productivitwo_v1/catalog/catalog_art.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/widgets/fiche.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

const _copper = Color(0xFFFFB45C);

/// L'atelier (2027-01-01) : toutes les cartes de routine. Une carte finie une fois y reste entière, même si la suivante a
/// commencé ; les dessins du catalogue sans routine attendent en pointillé. Toucher une carte = la voir en grand.
Future<void> showWorkshop(BuildContext context,
    {required Listenable listenable, required List<WeldCard> Function() cards, required String badgesNote, VoidCallback? onBadges, VoidCallback? onCatalog}) {
  return showFiche<void>(context,
      builder: (ctx, scroll) => ListenableBuilder(
            listenable: listenable,
            builder: (ctx, _) => WorkshopView(cards: cards(), badgesNote: badgesNote, onBadges: onBadges, onCatalog: onCatalog, scroll: scroll),
          ));
}

class WorkshopView extends StatelessWidget {
  final List<WeldCard> cards;
  final String badgesNote;
  final VoidCallback? onBadges, onCatalog;
  final ScrollController? scroll;
  const WorkshopView({super.key, required this.cards, required this.badgesNote, this.onBadges, this.onCatalog, this.scroll});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final w = weldWorkshop(cards, CatalogArt.all);
    String times(int n) => n == 1 ? 'finie 1 fois' : 'finie $n fois';
    Widget title(String t) => SliverToBoxAdapter(child: FicheTitle(t));
    Widget grid(List<Widget> items) => SliverGrid(
          gridDelegate: _CardGrid(MediaQuery.textScalerOf(context).scale(1)),
          delegate: SliverChildListDelegate(items),
        );
    Widget own(WeldCard c, {required bool whole}) => _Card(
          key: ValueKey('workshop-${c.id}'),
          card: c,
          whole: whole,
          line: whole ? times(c.rounds) : '${c.done} sur $kWeldStrokes',
          onTap: () => _enlarge(context, c, whole: whole, line: whole ? '${times(c.rounds)}${c.finished ? '' : ' · la suivante : ${c.done} sur $kWeldStrokes'}' : '${c.done} pièces sur $kWeldStrokes'),
        );
    return CustomScrollView(controller: scroll, slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        sliver: SliverMainAxisGroup(slivers: [
          SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const FicheHeader(title: 'L’atelier', kpi: 'Un jour tenu = une pièce. Sept pièces = une carte finie.'),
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
          if (w.finished.isNotEmpty) ...[title('CARTES FINIES · ${w.finished.length}'), grid([for (final c in w.finished) own(c, whole: true)])],
          if (w.building.isNotEmpty) ...[title('EN COURS · ${w.building.length}'), grid([for (final c in w.building) own(c, whole: false)])],
          if (onCatalog != null && w.toFind.isNotEmpty) ...[
            title('À DÉCOUVRIR DANS LE CATALOGUE · ${w.toFind.length}'),
            grid([
              for (final r in w.toFind)
                _Card(key: ValueKey('workshop-find-${r.id}'), card: WeldCard(id: r.id, name: r.name, art: r, heldDays: 0, today: false), line: r.cadence, onTap: onCatalog!),
            ]),
          ],
        ]),
      ),
    ]);
  }

  void _enlarge(BuildContext context, WeldCard c, {required bool whole, required String line}) => showDialog<void>(
        context: context,
        barrierColor: const Color(0xDD060B09),
        builder: (ctx) => GestureDetector(
          key: const Key('workshop-big'),
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(ctx).pop(),
          child: Center(
            child: Material(
              color: Colors.transparent,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _face(c, whole, 270),
                  const SizedBox(height: 16),
                  SizedBox(width: 300, child: Text(c.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white))),
                  const SizedBox(height: 4),
                  Text(line, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _copper)),
                ]),
              ),
            ),
          ),
        ),
      );
}

Widget _face(WeldCard c, bool whole, double width) => RepaintBoundary(
      child: CustomPaint(size: Size(width, width * 1.4), painter: WeldCardPainter(card: c, at: () => whole ? 1 : c.done / kWeldStrokes, arc: () => 0)),
    );

class _Card extends StatelessWidget {
  final WeldCard card;
  final bool whole;
  final String line;
  final VoidCallback onTap;
  const _Card({super.key, required this.card, this.whole = false, required this.line, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: '${card.name}, $line',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: LayoutBuilder(
          builder: (_, box) => Column(children: [
            _face(card, whole, box.maxWidth),
            const SizedBox(height: 5),
            Text(card.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.15, fontWeight: FontWeight.w700, color: cs.onSurface)),
            Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, height: 1.25, color: whole ? _copper : cs.onSurface.withValues(alpha: .6))),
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

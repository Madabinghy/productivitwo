import 'package:productivitwo_v1/gamification_flags.dart';
import 'package:productivitwo_v1/utils/long_haul.dart' show isLongHaulId;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:productivitwo_v1/utils/image_share.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/badge_center.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart';
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/minimum_view.dart' show showStrugglesSheet;
import 'package:productivitwo_v1/widgets/badge_painter.dart';
import 'package:productivitwo_v1/widgets/badge_card.dart';
import 'package:productivitwo_v1/widgets/card_pile_view.dart';
import 'package:productivitwo_v1/utils/badge_cards.dart';
import 'package:productivitwo_v1/utils/card_quests.dart';
import 'package:productivitwo_v1/utils/duration_fmt.dart' show fmtMin;
import 'package:productivitwo_v1/widgets/sniper_screen.dart' show showSniperScreen, kSniperAccent;
import 'package:productivitwo_v1/widgets/guerilla_screen.dart' show showGuerillaScreen;
import 'package:productivitwo_v1/widgets/offensive_screen.dart' show showOffensiveScreen;
import 'package:productivitwo_v1/card_seen_store.dart';
import 'package:productivitwo_v1/utils/collection_badges.dart';
import 'package:productivitwo_v1/widgets/collection_badge_view.dart';
import 'package:productivitwo_v1/widgets/badge_track_view.dart';
import 'package:productivitwo_v1/widgets/watch_pace_view.dart';
import 'package:productivitwo_v1/widgets/mode_sheet.dart' show showModeSheet;
import 'package:productivitwo_v1/widgets/routines_day_view.dart' show routinePlusWithUndo;
import 'package:productivitwo_v1/utils/badge_hunt.dart';
import 'package:productivitwo_v1/utils/badge_today.dart';

/// Aperçu des badges (lot 1) : le gabarit aux trois tailles, puis le deck
/// calculé sur les VRAIES données de la personne (routines, programmes des
/// 400 derniers jours, projets, objectifs, sessions). Ouvert depuis
/// Paramètres ; pas d'onglet, pas de signal : le deck de l'onglet Objectifs
/// viendra au lot 3.
/// Tous les badges en feuille (2026-10-30 : bouton Badges d'Aujourd'hui, tuile
/// Badges d'Objectifs) ; tirer vers le bas ferme.
Future<void> showBadgeGallerySheet(BuildContext context, {required AppLogic logic, required FirestoreSync sync, BadgeCenter? center}) {
  // Feuille glissante comme les autres (2026-11-02, retour user) : tirer vers le bas la réduit puis la ferme.
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: .94,
      minChildSize: .5,
      maxChildSize: .96,
      expand: false,
      builder: (ctx, scroll) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: BadgeGalleryScreen(logic: logic, sync: sync, center: center, showSamples: false, sheetScroll: scroll),
      ),
    ),
  );
}

class BadgeGalleryScreen extends StatefulWidget {
  final AppLogic logic;
  final FirestoreSync sync;
  /// Deck partagé (lot 3) : évite de relire 400 programmes à chaque ouverture.
  final BadgeCenter? center;
  /// Aperçu du gabarit et des niveaux en tête (Paramètres) ; faux = le deck seul.
  final bool showSamples;
  /// Contrôleur de la feuille glissante : la liste le suit, plus de barre d'app.
  final ScrollController? sheetScroll;
  const BadgeGalleryScreen({super.key, required this.logic, required this.sync, this.center, this.showSamples = true, this.sheetScroll});

  @override
  State<BadgeGalleryScreen> createState() => _BadgeGalleryScreenState();
}

class _BadgeGalleryScreenState extends State<BadgeGalleryScreen> {
  BadgeDeck? _deck;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.logic.addListener(_onLogic);
    _load();
  }

  /// Un +1 posé depuis une fiche ouverte au-dessus redessine l'album (faits du jour) — bug user 2026-11-04 :
  /// la routine validée n'apparaissait qu'après avoir quitté l'app.
  void _onLogic() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.logic.removeListener(_onLogic);
    super.dispose();
  }

  Future<void> _load() async {
    final c = widget.center;
    if (c != null) {
      try {
        final d = await c.load();
        if (mounted) setState(() => _deck = d);
      } catch (e) {
        if (mounted) setState(() => _error = '$e');
      }
      return;
    }
    try {
      final now = DateTime.now();
      final from = ymdOf(now.subtract(const Duration(days: 400)));
      final results = await Future.wait([
        widget.sync.fetchDailySchedulesRange(from, ymdOf(now)),
        widget.sync.fetchProjects(),
        widget.sync.fetchStrategicObjectives(),
      ]);
      final st = widget.logic.state;
      final deck = computeBadges(
        activities: st.activities,
        habitHits: st.habitHits,
        schedules: results[0] as List<DailySchedule>,
        projects: results[1] as List<Project>,
        objectives: results[2] as List<StrategicObjective>,
        sessions: st.sessions,
        moodMarks: st.moodMarks,
        chainRuns: st.chainRuns,
        now: now,
        dayStartMin: widget.logic.dayStartMin,
        emberSpends: widget.logic.emberSpends,
        restPeriods: widget.logic.restPeriods,
        freezes: widget.logic.freezes,
        hardDays: widget.logic.hardDays,
        minimumPeriods: widget.logic.minimumPeriods,
        restDomains: widget.logic.restDomains,
        seasons: widget.logic.seasons,
        acquired: widget.logic.acquired,
        paroles: widget.logic.paroles,
        freedoms: widget.logic.freedoms,
        freedomHidden: widget.logic.freedomCardsHidden,
      );
      if (mounted) setState(() => _deck = deck);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  TodayFacts? _facts;

  @override
  Widget build(BuildContext context) {
    final deck = _deck;
    _facts = widget.center?.todayFacts();
    return Scaffold(
      backgroundColor: kBBg,
      appBar: widget.sheetScroll != null
          ? null
          : AppBar(
              backgroundColor: kBBar,
              foregroundColor: kBText,
              title: Text(widget.showSamples ? 'Badges · aperçu' : 'Badges'),
            ),
      body: ListView(
        controller: widget.sheetScroll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
        children: [
          if (widget.sheetScroll != null) ...[
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: kBText.withValues(alpha: .25), borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 10),
            Text(kCollectionMetaEnabled ? 'Collection' : 'Badges', style: TextStyle(color: kBText, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
          ],
          if (widget.showSamples) ...[
            _kicker('LE GABARIT · 150 / 72 / 40 PX'),
            _sampleRow(),
            const SizedBox(height: 20),
            _kicker('LES NIVEAUX'),
            _levelsRow(),
            const SizedBox(height: 28),
          ],
          if (_error != null)
            Text('Impossible de lire les données : $_error', style: const TextStyle(color: kBAlert))
          else if (deck == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(color: kBPrimary)),
            )
          else ...[
            _deckHeader(deck),
            // Aussi juste au-dessus de « À aller chercher » (2026-11-04, retour user) : la tuile Collection
            // annonce les séries à sauver, on y accède dès l'ouverture ; le même bouton reste plus bas.
            if (_facts case final f?) _inPlayButton(deck, f, atTop: true),
            // Les cartes à aller chercher (2026-11-03, maquette validée).
            if (kCollectionMetaEnabled) _questsSection(deck),
            // Séries de routine et compteurs juste au-dessus de « Mes badges » (2026-11-05, retour user).
            _piles(deck),
            if (kCollectionMetaEnabled) _shelf(deck),
            // En jeu aujourd'hui et à portée : un bouton compact, le détail en feuille (2026-11-01).
            if (_facts case final f?) _inPlayButton(deck, f),
            // Les badges d'abord ; séries de routine et compteurs en piles, une par cadre (2026-11-03).
            for (final f in BadgeFamily.values)
              if (f != BadgeFamily.routines) _family(deck, f),
            if (widget.logic.freedomCardsHidden && widget.logic.freedoms.isNotEmpty) _freedomHiddenLine(),
            const SizedBox(height: 16),
            const Text('Un badge est un fait : il reste acquis. Ton coach les voit en lecture seule.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: kBText4)),
          ],
        ],
      ),
    );
  }

  Widget _kicker(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: kBText3)),
      );

  BadgeState _sample(String id, String name, String symbol, List<int> tiers, int level, num value, {String? label}) =>
      BadgeState(def: BadgeDef(id: id, family: BadgeFamily.routines, name: name, symbol: symbol, tiers: tiers, label: label), level: level, value: value);

  Widget _sampleRow() {
    final samples = [
      _sample('a', 'Méditation', 'flame', kRoutineTiers, 3, 34),
      _sample('b', 'Première cible', 'target', const [1], 1, 1, label: '1re'),
      _sample('c', 'Journée parfaite', 'sun', const [1], 1, 1, label: 'Parfaite'),
      _sample('d', 'Enchaîneur', 'chain', const [10], 0, 7, label: '×10'),
      _sample('e', 'Actions', 'check', kActionTiers, 3, 142),
      _sample('f', 'Temps investi', 'hourglass', kTimeTiersHours, 0, 62),
    ];
    return Column(
      children: [
        for (final size in const [150.0, 72.0, 40.0])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [for (final s in samples) Padding(padding: const EdgeInsets.only(right: 12), child: BadgeView(state: s, size: size))],
              ),
            ),
          ),
      ],
    );
  }

  Widget _levelsRow() => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var lv = 0; lv <= 5; lv++)
            BadgeView(
                state: BadgeState(
                    def: const BadgeDef(id: 'lv', family: BadgeFamily.routines, name: 'Série', symbol: 'flame', tiers: kRoutineTiers),
                    level: lv,
                    value: lv == 0 ? 0 : kRoutineTiers[lv - 1]),
                size: 52),
        ],
      );

  Widget _deckHeader(BadgeDeck deck) {
    final album = cardAlbum(deck);
    final gold = album.byRarity[CardRarity.or] ?? 0;
    final legend = album.byRarity[CardRarity.legend] ?? 0;
    final next = nextCollectionBadge(collectionBadges(deck));
    final parts = [
      if (kCollectionMetaEnabled) '${collectionPoints(deck)} pts',
      if (gold > 0) '$gold or',
      if (legend > 0) '$legend légendaire${legend > 1 ? 's' : ''}',
      '${deck.acquired} / ${deck.total} paliers',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: kBSurface, borderRadius: BorderRadius.circular(14), border: Border.all(color: kBLine)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: '${album.won}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: kBadgeBrass, height: 1)),
              TextSpan(text: ' / ${album.total} cartes', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kBText3)),
            ])),
          ]),
          const SizedBox(height: 4),
          Text(parts.join(' · '), style: const TextStyle(fontSize: 12.5, color: kBText3)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(value: album.ratio, minHeight: 8, backgroundColor: kBadgeGaugeTrack, color: kBadgeBrass),
          ),
          // Lesquelles (retour user 2026-11-03 : « 7 / 30 cartes », mais c'est quoi les 7, c'est quoi les 30 ?).
          ..._cardStrips(deck),
          if (kCollectionMetaEnabled && next != null && next.next != null) ...[
            const SizedBox(height: 8),
            Text('Prochain badge : ${next.name}${next.ribbon == null ? ' ${roman(next.level + 1)}' : ''} · ${next.value} / ${next.next} ${next.unit}',
                style: const TextStyle(fontSize: 12.5, color: kBText2)),
          ],
        ]),
      ),
    );
  }

  /// Sous le compte de l'album : les cartes gagnées, puis celles qui restent à gagner (les plus
  /// avancées d'abord), en mini cartes nommées ; tap = fiche de la carte.
  List<Widget> _cardStrips(BadgeDeck deck) {
    final ordered = albumOrder(deck.counted);
    final won = [for (final b in ordered) if (faceOf(b) == CardFace.won) b];
    final left = [for (final b in ordered) if (faceOf(b) != CardFace.won) b];
    final piles = cardPiles(deck);
    final wonPiles = [for (final p in piles) if (p.won) p];
    final leftPiles = [for (final p in piles) if (!p.won) p];
    Widget pileMini(CardPile p) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _openPile(p),
            child: SizedBox(
              width: 58,
              child: Column(children: [
                CardPileView(kind: p.kind, rarity: p.rarity, count: p.cards.length, width: 50),
                const SizedBox(height: 4),
                Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10, height: 1.15, color: kBText2)),
              ]),
            ),
          ),
        );
    Widget strip(String label, List<BadgeState> cards, List<CardPile> extra) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: kBText3)),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final b in cards)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _showFacts(b),
                      child: SizedBox(
                        width: 58,
                        child: Column(children: [
                          BadgeCardView(state: b, width: 58),
                          const SizedBox(height: 4),
                          Text(b.def.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 10, height: 1.15, color: kBText2)),
                        ]),
                      ),
                    ),
                  ),
                for (final p in extra) pileMini(p),
              ]),
            ),
          ]),
        );
    final nWon = won.length + wonPiles.length;
    final nLeft = left.length + leftPiles.length;
    return [
      if (nWon > 0) strip('TES $nWon CARTE${nWon > 1 ? 'S' : ''}', won, wonPiles),
      if (nLeft > 0) strip('À GAGNER · $nLeft', left, leftPiles),
    ];
  }

  bool _allQuests = false;

  /// « À ALLER CHERCHER » : les cartes que la journée peut faire avancer, ce
  /// qui tombe le plus vite d'abord ; tap = la carte et sa stratégie.
  Widget _questsSection(BadgeDeck deck) {
    final all = cardQuests(deck, activities: widget.logic.state.activities, facts: _facts);
    if (all.isEmpty) return const SizedBox.shrink();
    final shown = _allQuests ? all : all.take(3).toList();
    final today = all.where((q) => q.days == 1).length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBLine))),
          child: Row(children: [
            const Text('À ALLER CHERCHER', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1, color: kBadgeBrass)),
            const Spacer(),
            Text(today > 0 ? '$today à portée aujourd’hui' : '${all.length} en route', style: const TextStyle(fontSize: 12.5, color: kBText4)),
          ]),
        ),
        const SizedBox(height: 10),
        for (final q in shown) _questRow(q),
        if (all.length > 3)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _allQuests = !_allQuests),
              child: Text(_allQuests ? 'Voir moins' : 'Voir les ${all.length - 3} autres ›', style: const TextStyle(color: kBText2)),
            ),
          ),
      ]),
    );
  }

  String _questTitleLine(CardQuest q) {
    final b = q.badge;
    final unit = b.def.unit.isEmpty ? '' : ' ${b.def.unit}';
    return 'carte ${rarityLabel(q.nextRarity).toLowerCase()} · ${_num(b.value)} / ${fmtInt(b.nextTarget!)}$unit';
  }

  Widget _questRow(CardQuest q) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: kBSurface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _openQuest(q),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBLine)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                BadgeCardView(state: q.badge, width: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(q.badge.def.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kBText)),
                    Text(_questTitleLine(q), style: const TextStyle(fontSize: 12.5, color: kBText3)),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: q.badge.progress ?? 0, minHeight: 5, backgroundColor: kBadgeGaugeTrack, color: rarityInk(q.nextRarity)),
                    ),
                    const SizedBox(height: 6),
                    Text(q.need, style: const TextStyle(fontSize: 13, height: 1.3, color: kBText2)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );

  void _openQuest(CardQuest q) {
    final b = q.badge;
    final pts = cardPoints(q.nextRarity) - cardPoints(rarityOf(b));
    final next = nextCollectionBadge(collectionBadges(_deck!));
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kBSurface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: .8,
        minChildSize: .4,
        maxChildSize: .95,
        expand: false,
        builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Center(child: GestureDetector(onTap: () => _showFacts(b), child: BadgeCardView(state: b, width: 120))),
          const SizedBox(height: 10),
          Text('${b.def.name} · ${rarityLabel(q.nextRarity).toLowerCase()}',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: kBText)),
          Text(_questTitleLine(q).replaceFirst(RegExp(r'^carte \S+ · '), ''), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: kBText3)),
          const SizedBox(height: 18),
          const Text('LA STRATÉGIE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: kBText3)),
          const SizedBox(height: 8),
          for (final s in q.strategy) _questLine(s),
          if (q.steps.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('LES TIRS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: kBText3)),
            const SizedBox(height: 8),
            for (final st in q.steps) _questLine(st.activity.name, lead: st.label),
          ],
          const SizedBox(height: 10),
          const Text('CE QU’ELLE RAPPORTE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: kBText3)),
          const SizedBox(height: 8),
          _questLine(next == null || next.next == null
              ? '+$pts pt${pts > 1 ? 's' : ''} de collection'
              : '+$pts pt${pts > 1 ? 's' : ''} de collection · ${next.name}${next.ribbon == null ? ' ${roman(next.level + 1)}' : ''} ${next.value + pts} / ${next.next}'),
          const SizedBox(height: 14),
          if (q.sniperable)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: kSniperAccent, foregroundColor: const Color(0xFF1F0E06), padding: const EdgeInsets.symmetric(vertical: 14)),
              icon: const Icon(Icons.gps_fixed),
              label: Text('Sniper sur cette carte · ≈ ${fmtMin(q.stepsMin)}', style: const TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () {
                Navigator.of(ctx).pop();
                showSniperScreen(context, widget.logic, badges: widget.center, focus: q);
              },
            )
          else if (q.modeKind case final m?)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kBPrimary, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () {
                Navigator.of(ctx).pop();
                switch (m) {
                  case 'guerilla':
                    showGuerillaScreen(context, widget.logic);
                  case 'offensive':
                    showOffensiveScreen(context, widget.logic);
                  default:
                    showSniperScreen(context, widget.logic, badges: widget.center);
                }
              },
              child: Text(switch (m) { 'guerilla' => 'Lancer une guérilla', 'offensive' => 'Lancer une offensive', _ => 'Lancer le Sniper' },
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          TextButton(onPressed: () => _showFacts(b), child: const Text('Fiche de la carte', style: TextStyle(color: kBText2))),
        ]),
      ),
    );
  }

  Widget _questLine(String text, {String? lead}) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: kBRaised, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          if (lead != null) ...[
            SizedBox(width: 56, child: Text(lead, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: kBadgeBrass))),
          ],
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14, height: 1.3, color: kBText))),
        ]),
      );

  /// « MES BADGES » : les badges de collection, écusson sur plaque, deux par rangée.
  Widget _shelf(BadgeDeck deck) {
    final all = shelfOrder(collectionBadges(deck));
    final got = all.where((b) => b.acquired).length;
    final w = (MediaQuery.sizeOf(context).width - 32 - 10) / 2;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBLine))),
          child: Row(children: [
            const Text('MES BADGES', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1, color: kBadgeBrass)),
            const Spacer(),
            Text('$got / ${all.length}', style: const TextStyle(fontSize: 13, color: kBText4)),
          ]),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final b in all) CollectionPlaque(badge: b, width: w, onTap: () => _openCollection(deck, b)),
        ]),
        const SizedBox(height: 6),
        const Text('Les cartes se récoltent, les badges se méritent : chaque carte rapporte des points selon son cadre.',
            style: TextStyle(fontSize: 12, color: kBText4)),
      ]),
    );
  }

  /// « EN JEU AUJOURD'HUI » (2026-10) : les suites en cours qui se perdent si
  /// la journée n'est pas tenue, puis « À PORTÉE » : ce qui peut tomber
  /// aujourd'hui. Pastille = ce qu'il manque ; tap = la fiche et ses gestes.
  /// Le bouton « En jeu aujourd'hui » : mini cartes, compte, ce qui manque ;
  /// tap = la feuille EN JEU AUJOURD'HUI + À PORTÉE.
  Widget _inPlayButton(BadgeDeck deck, TodayFacts facts, {bool atTop = false}) {
    final inPlay = badgesInPlay(deck, facts);
    final reachable = [
      for (final b in deck.badges)
        if (b.def.family != BadgeFamily.routines && !b.complete && badgeToday(b, facts).stake == TodayStake.reachable && badgeToday(b, facts).items.isNotEmpty) b,
    ];
    if (inPlay.isEmpty && reachable.isEmpty) return const SizedBox.shrink();
    final missing = inPlay.fold(0, (s, e) => s + e.$2.missing);
    final cards = [...inPlay.map((e) => e.$1), ...reachable].take(3).toList();
    return Padding(
      key: atTop ? const ValueKey('in-play-top') : null,
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: kBSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: kBAttention.withValues(alpha: .45))),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: kBSurface,
            showDragHandle: true,
            builder: (ctx) => DraggableScrollableSheet(
              expand: false,
              initialChildSize: .8,
              maxChildSize: .95,
              builder: (ctx, scroll) => ListenableBuilder(
                listenable: widget.logic.listenable,
                builder: (ctx, _) => ListView(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    children: [_todaySection(deck, widget.center?.todayFacts() ?? facts)]),
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(children: [
              SizedBox(
                width: 30.0 + (cards.length - 1) * 14,
                height: 46,
                child: Stack(clipBehavior: Clip.none, children: [
                  for (var i = cards.length - 1; i >= 0; i--)
                    Positioned(left: i * 14.0, top: 2, child: Transform.rotate(angle: (i - (cards.length - 1) / 2) * .14, child: BadgeCardView(state: cards[i], width: 30))),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('EN JEU AUJOURD’HUI · ${inPlay.length + reachable.length}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: kBAttention)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (inPlay.isNotEmpty) '${inPlay.length} à tenir${missing > 0 ? ' · il manque ${missing == 1 ? '1 chose' : '$missing choses'}' : ''}',
                      if (reachable.isNotEmpty) '${reachable.length} à portée',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 13, color: kBText2),
                  ),
                ]),
              ),
              const Icon(Icons.chevron_right, color: kBText3),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _todaySection(BadgeDeck deck, TodayFacts facts) {
    final inPlay = badgesInPlay(deck, facts);
    final reachable = <(BadgeState, BadgeToday)>[];
    for (final b in deck.badges) {
      if (b.def.family == BadgeFamily.routines || b.complete) continue;
      final t = badgeToday(b, facts);
      if (t.stake == TodayStake.reachable && t.items.isNotEmpty) reachable.add((b, t));
    }
    if (inPlay.isEmpty && reachable.isEmpty) return const SizedBox.shrink();
    final missing = inPlay.fold(0, (s, e) => s + e.$2.missing);
    Widget header(String title, String right, Color color, IconData icon) => Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBLine))),
          child: Row(children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1, color: color)),
            const Spacer(),
            Text(right, style: const TextStyle(fontSize: 12.5, color: kBText4)),
          ]),
        );
    Widget row(BadgeState b, BadgeToday t) {
      final color = todayStakeColor(t.stake);
      return InkWell(
        onTap: () => _showFacts(b),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            BadgeCardView(state: b, width: 40, tonight: !b.acquired),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.def.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kBText)),
                Text(_todaySub(b, t), style: const TextStyle(fontSize: 12, color: kBText3)),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(10)),
                    child: Text(_pill(t), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
                  ),
                ),
                if (t.dayRatio case final r?) ...[
                  const SizedBox(height: 5),
                  Row(children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(value: r, minHeight: 4, backgroundColor: kBadgeGaugeTrack, valueColor: AlwaysStoppedAnimation<Color>(r >= 1 ? kBPrimary : kBadgeGaugeToday)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(_dayLabel(t), style: const TextStyle(fontSize: 10.5, color: kBText4, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                ],
              ]),
            ),
            const Icon(Icons.chevron_right, color: kBText4),
          ]),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (inPlay.isNotEmpty) ...[
          header('EN JEU AUJOURD\u2019HUI · ${inPlay.length}', missing > 0 ? 'il manque ${missing == 1 ? '1 chose' : '$missing choses'}' : '', kBAttention, Icons.local_fire_department_rounded),
          for (final (b, t) in inPlay) row(b, t),
        ],
        if (reachable.isNotEmpty) ...[
          if (inPlay.isNotEmpty) const SizedBox(height: 8),
          header('À PORTÉE · ${reachable.length}', '', kBPrimary, Icons.flag_outlined),
          for (final (b, t) in reachable.take(5)) row(b, t),
        ],
      ]),
    );
  }

  /// Sous-titre d'une ligne du jour : la mesure en cours, sans répéter le nom,
  /// et ce que la journée ajoutera (« +1 ce soir ») quand le compteur ne voit
  /// que les jours clos.
  String _todaySub(BadgeState b, BadgeToday t) {
    if (b.def.family == BadgeFamily.routines) return 'série ${_num(b.value)} j${b.nextTarget == null ? '' : ' · palier ${fmtInt(b.nextTarget!)} j'}';
    if (b.showGauge) return '${_num(b.value)} / ${fmtInt(b.nextTarget!)} ${b.def.unit}${todayGainLabel(t)}';
    return b.acquired ? 'déjà obtenu' : 'jamais obtenu';
  }

  /// « 3 / 5 du faisable » ou « 25 / 60 min ».
  String _dayLabel(BadgeToday t) {
    final unit = t.items.any((i) => i.kind == GapKind.time) || t.gauges.any((g) => g.label == 'Rythme du jour') ? ' min' : '';
    return '${t.dayDone} / ${t.dayTotal}$unit';
  }

  /// Pastille courte : le premier geste quand il y en a un, sinon le chip.
  String _pill(BadgeToday t) {
    if (t.items.isEmpty) return t.chip;
    final kinds = t.items.map((i) => i.kind).toSet();
    final routines = t.items.where((i) => i.kind == GapKind.routine).length;
    final blocks = t.items.where((i) => i.kind == GapKind.block).length;
    if (kinds.length == 1 && t.items.length == 1) {
      final i = t.items.single;
      return switch (i.kind) {
        GapKind.routine => 'coche ${i.title}',
        GapKind.block => 'bloc ${i.block?.startTime ?? ''}'.trim(),
        GapKind.elan => 'pointe ton élan',
        GapKind.time => i.title.toLowerCase(),
        GapKind.chain => 'enchaîner',
        GapKind.reading => 'relevé à noter',
        _ => t.chip,
      };
    }
    final parts = <String>[
      if (routines > 0) '$routines routine${routines > 1 ? 's' : ''}',
      if (blocks > 0) '$blocks bloc${blocks > 1 ? 's' : ''}',
    ];
    return parts.isEmpty ? t.chip : parts.join(', ');
  }

  /// Une famille de cartes, rangée en pochettes (récolte, 2026-11-01) : en
  /// tête, son badge « au complet » (l'écusson et ce qu'il faut remplir), puis
  /// les cartes numérotées, les pochettes vides en pointillés.
  Widget _family(BadgeDeck deck, BadgeFamily f) {
    // Les compteurs (heures, coches au total) ont leur section : le « k / n » de la famille reste celui de son écusson.
    final badges = deck.ofFamily(f).where((b) => !isLongHaulId(b.def.id)).toList();
    if (badges.isEmpty) return const SizedBox.shrink();
    final ordered = albumOrder(badges);
    final fam = f == BadgeFamily.routines || !kCollectionMetaEnabled ? null : collectionBadges(deck).where((b) => b.id == 'family-${f.name}').firstOrNull;
    final won = badges.where((b) => b.acquired).length;
    Widget head;
    if (fam == null) {
      head = Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBLine))),
        child: Row(children: [
          Text(badgeFamilyLabel(f).toUpperCase(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1, color: kBText3)),
          const Spacer(),
          Text(f == BadgeFamily.routines ? '${deck.seriesRunning} en cours' : '$won / ${badges.length}', style: const TextStyle(fontSize: 13, color: kBText4)),
        ]),
      );
    } else {
      final n = fam.tiers.first;
      final goal = switch (fam.level) {
        0 => 'remplis les $n pochettes → écusson argent',
        1 => 'toutes en or → écusson or',
        _ => 'au complet, tout en or',
      };
      head = InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openCollection(deck, fam),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          decoration: BoxDecoration(color: kBSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBLine)),
          child: Row(children: [
            CollectionShield(badge: fam, size: 46),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(fam.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: kBText))),
                  Text('$won / $n', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kBText2)),
                ]),
                Text(goal, style: const TextStyle(fontSize: 12, color: kBText3)),
                if (!fam.complete) ...[
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: fam.progress, minHeight: 5, backgroundColor: kBadgeGaugeTrack, color: kBadgeBrass),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        head,
        if (f == BadgeFamily.freedom) _freedomPrivacy(),
        if (f == BadgeFamily.struggles)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('open-struggles'),
              onPressed: () => showStrugglesSheet(context, logic: widget.logic, badges: deck.badges),
              style: TextButton.styleFrom(foregroundColor: kBText3, padding: EdgeInsets.zero),
              child: const Text('Tes luttes ›', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 12,
          children: [for (final (i, b) in ordered.indexed) _card(b, pocket: i + 1)],
        ),
      ]),
    );
  }

  /// Liberté (2026-11-04) : privée, jamais montrée au coach ; masquable de l'album (sort du total et de Collectionneur).
  Widget _freedomPrivacy() => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          const Icon(Icons.lock_outline, size: 14, color: kBText3),
          const SizedBox(width: 6),
          const Expanded(child: Text('Privé · ton coach ne voit pas ces cartes', style: TextStyle(fontSize: 12, color: kBText3))),
          TextButton(key: const ValueKey('freedom-cards-hide'), onPressed: () => _setFreedomHidden(true), child: const Text('Masquer')),
        ]),
      );

  Widget _freedomHiddenLine() => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: BoxDecoration(color: kBSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBLine)),
          child: Row(children: [
            const Icon(Icons.lock_outline, size: 16, color: kBText3),
            const SizedBox(width: 8),
            const Expanded(child: Text('LIBERTÉ · cartes masquées', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1, color: kBText3))),
            TextButton(key: const ValueKey('freedom-cards-show'), onPressed: () => _setFreedomHidden(false), child: const Text('Montrer')),
          ]),
        ),
      );

  Future<void> _setFreedomHidden(bool hidden) async {
    await widget.logic.setFreedomCardsHidden(hidden);
    final c = widget.center;
    if (c != null) {
      final d = await c.load(refresh: true);
      if (mounted) setState(() => _deck = d);
    } else {
      await _load();
    }
  }

  /// Séries de routine et compteurs (2026-11-03, retour user : ils prenaient la
  /// place des badges et s'y mélangeaient) : une pile par cadre, qui compte comme
  /// une carte de l'album dès qu'elle en contient une ; tap = les cartes dedans.
  /// « En route » = commencées sans cadre (ne compte pas).
  Widget _piles(BadgeDeck deck) {
    final piles = cardPiles(deck);
    final w = ((MediaQuery.sizeOf(context).width - 32 - 4 * 8) / 5 - 8).clamp(40, 90).toDouble();
    Widget row(PileKind k, String title, String right) {
      final started = pileStarted(deck, k);
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBLine))),
            child: Row(children: [
              Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1, color: kBText3)),
              const Spacer(),
              Flexible(child: Text(right, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: kBText4))),
            ]),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 10, children: [
            for (final p in piles)
              if (p.kind == k)
                GestureDetector(onTap: () => _openPile(p), child: CardPileView(kind: k, rarity: p.rarity, count: p.cards.length, width: w)),
            GestureDetector(
              onTap: () => showCardPileSheet(context,
                  title: '${k == PileKind.series ? 'Séries' : 'Compteurs'} en route',
                  subtitle: 'Commencées, pas encore de cadre : elles entrent dans la pile bronze à leur premier palier.',
                  cards: albumOrder(started),
                  onCard: _showFacts),
              child: CardPileView(kind: k, rarity: null, count: started.length, width: w),
            ),
          ]),
        ]),
      );
    }

    final series = deck.series;
    final counters = deck.badges.where((b) => isLongHaulId(b.def.id)).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (series.isNotEmpty) row(PileKind.series, 'SÉRIES DE ROUTINE', '${series.length} · ${deck.seriesRunning} en cours'),
      if (counters > 0) row(PileKind.counters, 'TES COMPTEURS', '$counters · tout s’additionne'),
    ]);
  }

  void _openPile(CardPile p) => showCardPileSheet(context,
      title: '${p.name} · ${p.cards.length}',
      subtitle: p.kind == PileKind.series
          ? 'Les séries de routine au cadre ${rarityLabel(p.rarity).toLowerCase()}. La pile compte comme une carte dès qu’elle en contient une.'
          : 'Les compteurs (heures, nombre de fois) au cadre ${rarityLabel(p.rarity).toLowerCase()}. La pile compte comme une carte dès qu’elle en contient une.',
      cards: p.cards,
      onCard: _showFacts);

  Widget _card(BadgeState b, {int? pocket}) {
    final width = (MediaQuery.sizeOf(context).width - 32 - 2 * 10) / 3;
    final t = _facts == null ? null : badgeToday(b, _facts!);
    final tonight = t != null && (t.gain > 0 || t.stake == TodayStake.reachable || t.stake == TodayStake.atRisk);
    return GestureDetector(
      onTap: () => _showFacts(b),
      child: BadgeCardView(
        state: b,
        width: width,
        tonight: tonight && !b.acquired,
        isNew: CardSeenStore.isNew(b),
        pocket: pocket,
        footer: tonight && !b.acquired && !b.showGauge ? 'ce soir ?' : cardFooter(b, date: _shortDate),
      ),
    );
  }

  String _num(num v) => _numOf(v);

  String _shortDate(DateTime d) => _shortDateOf(d);

  void _openCollection(BadgeDeck deck, CollectionBadge b) =>
      showCollectionBadgeSheet(context, b, cards: cardsOfCollection(b, deck), onCard: _showFacts);

  void _showFacts(BadgeState b) => showBadgeSheet(
        context,
        b,
        deck: _deck,
        logic: widget.logic,
        facts: widget.center?.todayFacts(),
        factsOf: widget.center == null ? null : () => widget.center!.todayFacts(),
        actions: BadgeTodayActions(
          routinePlus: (id) {
            final a = widget.logic.state.activities.where((x) => x.id == id).firstOrNull;
            if (a != null) routinePlusWithUndo(context, widget.logic, a);
          },
          pointElan: !kMoodModesEnabled ? null : () => showModeSheet(context, widget.logic, badges: widget.center),
        ),
      );
}

String _numOf(num v) => v is int || v == v.roundToDouble() ? fmtInt(v) : v.toStringAsFixed(1).replaceAll('.', ',');

String _shortDateOf(DateTime d) {
  const m = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  return '${d.day == 1 ? '1er' : d.day} ${m[d.month - 1]}';
}

/// La fiche d'un badge : badge, mesure, « à quoi ça correspond », paliers,
/// « Où j'en suis », « Comment l'obtenir », faits. Ouverte depuis le deck, la
/// rangée d'Objectifs et les routines d'Aujourd'hui.
/// Gestes de la section AUJOURD'HUI (facultatifs : sans eux, les lignes se lisent).
class BadgeTodayActions {
  final void Function(String activityId)? routinePlus;
  final VoidCallback? pointElan;
  final void Function(ScheduleBlock block)? openBlock;
  final void Function(String activityId, int minutes)? startChrono;
  final VoidCallback? openChain;
  const BadgeTodayActions({this.routinePlus, this.pointElan, this.openBlock, this.startChrono, this.openChain});
}

/// La carte en image (PNG) dans la feuille de partage (badges en cartes, lot 3).
Future<void> _shareCard(BuildContext context, GlobalKey key, BadgeState b) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  try {
    final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final img = await boundary.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;
    await shareImage(data.buffer.asUint8List(), 'carte-${b.def.id}.png',
        text: 'Carte ${rarityLabel(rarityOf(b)).toLowerCase()} · ${b.def.name}', origin: origin);
  } catch (_) {}
}

/// [factsOf] = faits du jour relus à chaque dessin (bug user 2026-11-03 : un +1 de la section AUJOURD'HUI
/// incrémentait sans mettre la fiche à jour) ; à défaut, [facts] reste l'instantané de l'ouverture.
Future<void> showBadgeSheet(BuildContext context, BadgeState b,
    {HuntStore? logic, TodayFacts? facts, TodayFacts Function()? factsOf, BadgeTodayActions? actions, BadgeDeck? deck}) {
  final cardKey = GlobalKey();
  final live = logic is AppLogic ? logic.listenable : logic is Listenable ? logic as Listenable : Listenable.merge(const []);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: kBSurface,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .9,
      maxChildSize: .95,
      builder: (ctx, scroll) => ListenableBuilder(listenable: live, builder: (ctx, _) => StatefulBuilder(builder: (ctx, setSheet) {
        final facts0 = factsOf?.call() ?? facts;
        final today = facts0 == null ? null : badgeToday(b, facts0);
        return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        Center(child: RepaintBoundary(key: cardKey, child: BadgeCardView(state: b, width: 170, footer: cardFooter(b, date: _shortDateOf)))),
        if (b.acquired && kCollectionMetaEnabled)
          Center(
            child: TextButton.icon(
              onPressed: () => _shareCard(ctx, cardKey, b),
              icon: const Icon(Icons.ios_share_rounded, size: 18),
              label: const Text('Partager la carte'),
              style: TextButton.styleFrom(foregroundColor: kBText2),
            ),
          ),
        if (b.def.tiers.length >= 2) ...[
          const SizedBox(height: 12),
          _CardLadder(state: b),
        ],
        if (kCollectionMetaEnabled && deck != null && cardFeeds(b, deck).isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('ELLE COMPTE POUR', style: TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w700, color: kBText3)),
          const SizedBox(height: 4),
          for (final (cb, note) in cardFeeds(b, deck))
            InkWell(
              onTap: () => showCollectionBadgeSheet(context, cb,
                  cards: cardsOfCollection(cb, deck), onCard: (c) => showBadgeSheet(context, c, logic: logic, facts: facts, factsOf: factsOf, actions: actions, deck: deck)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  CollectionShield(badge: cb, size: 34),
                  const SizedBox(width: 10),
                  Expanded(child: Text(cb.ribbon == null && cb.acquired ? '${cb.name} ${roman(cb.level)}' : cb.name, style: const TextStyle(fontSize: 14, color: kBText))),
                  Text(note, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: note.startsWith('+') ? kBadgeBrass : kBText3)),
                ]),
              ),
            ),
        ],
        const SizedBox(height: 12),
        Text(badgeFamilyLabel(b.def.family).toUpperCase(),
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, letterSpacing: 1, color: kBText3)),
        Text(b.def.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: kBText)),
        const SizedBox(height: 6),
        Text(
          b.showGauge
              ? '${_numOf(b.value)} / ${fmtInt(b.nextTarget!)} ${b.def.unitLong}'
              : (b.acquired && b.obtained != null ? 'Obtenu le ${_shortDateOf(b.obtained!)} ${b.obtained!.year}' : 'Pas encore obtenu'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: kBText),
        ),
        if (today != null && !b.showGauge && !b.complete && today.dayRatio != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              today.dayRatio! >= 1 ? 'Faisable du jour fait · ${today.dayDone} / ${today.dayTotal}' : 'Faisable du jour · ${today.dayDone} / ${today.dayTotal}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: today.dayRatio! >= 1 ? kBPrimary : kBadgeGaugeToday),
            ),
          ),
        if (today != null && today.gain > 0 && b.showGauge)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              today.gainSecured
                  ? '+${_numOf(today.gain)} ce soir · la journée tient pour l\u2019instant'
                  : '+${_numOf(today.gain)} ce soir si la journée tient',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: today.gainSecured ? kBadgeGaugeToday : kBText3),
            ),
          ),
        if (b.def.what.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(b.def.what, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14.5, height: 1.35, color: kBText2)),
        ],
        if (today != null) _todayBlock(ctx, b, today, actions, () => setSheet(() {})),
        if (facts0 != null && b.def.id == 'montre-suisse' && facts0.pace.isNotEmpty)
          WatchPaceView(pace: facts0.pace, onChrono: actions?.startChrono, logic: logic is AppLogic ? logic : null),
        if (logic != null && !b.complete && b.def.measured) _huntBlock(ctx, logic, b, () => setSheet(() {})),
        if (b.def.tiers.length > 1) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, children: [
            for (var i = 0; i < b.def.tiers.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: i < b.level ? kBRaised : null,
                  border: Border.all(color: i < b.level ? kBadgeBrassDark : (i == b.level ? kBPrimary : kBadgeLockedRim)),
                ),
                child: Text('${fmtInt(b.def.tiers[i])}${i < b.level ? ' ✓' : ''}',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: i < b.level ? kBadgeBrass : (i == b.level ? kBPrimary : kBText4))),
              ),
          ]),
        ],
        if (b.track case final t?) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(color: kBBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBLine)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('OÙ J\u2019EN SUIS', style: TextStyle(fontSize: 11, letterSpacing: .8, color: kBText4)),
              const SizedBox(height: 8),
              BadgeTrackView(track: t, text3: kBText3),
            ]),
          ),
        ],
        if (b.def.how.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(color: kBBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBLine)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('COMMENT L\u2019OBTENIR', style: TextStyle(fontSize: 11, letterSpacing: .8, color: kBText4)),
              const SizedBox(height: 6),
              Text(b.def.how, style: const TextStyle(fontSize: 13.5, height: 1.4, color: kBText2)),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          decoration: BoxDecoration(color: kBBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBLine)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('SUR TES DONNÉES', style: TextStyle(fontSize: 11, letterSpacing: .8, color: kBText4)),
            for (final (k, v) in b.facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(child: Text(k, style: const TextStyle(fontSize: 14, color: kBText3))),
                  Text(v, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: kBText)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        const Text('Visible par ton coach · lecture seule', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: kBText4)),
      ],
      );
      })),
    ),
  );
}

/// « · +1 ce soir » / « · +1 ce soir ✓ » après la mesure, quand la journée
/// ajoute à un compteur qui ne voit que les jours clos.
String todayGainLabel(BadgeToday t) {
  if (t.gain <= 0) return '';
  final g = t.gain == t.gain.roundToDouble() ? '${t.gain.round()}' : t.gain.toStringAsFixed(1).replaceAll('.', ',');
  return t.gainSecured ? ' · +$g ce soir ✓' : ' · +$g ce soir ?';
}

Color todayStakeColor(TodayStake s) => switch (s) {
      TodayStake.atRisk => kBAttention,
      TodayStake.reachable => kBPrimary,
      TodayStake.saved => kBPrimaryDark,
      TodayStake.lostToday => kBAlert,
      TodayStake.none => kBText4,
    };

IconData _gapIcon(GapKind k) => switch (k) {
      GapKind.routine => Icons.loop_rounded,
      GapKind.block => Icons.play_arrow_rounded,
      GapKind.elan => Icons.bolt_rounded,
      GapKind.time => Icons.timer_outlined,
      GapKind.chain => Icons.link_rounded,
      GapKind.reading => Icons.edit_note_rounded,
      GapKind.deepwork => Icons.center_focus_strong_rounded,
      GapKind.action => Icons.check_rounded,
    };

/// AUJOURD'HUI : l'enjeu du jour (chip), les jauges fait / suffisant, puis
/// chaque chose qui manque avec son geste. Rien n'y juge la journée : elle
/// est comptée demain, une fois close.
Widget _todayBlock(BuildContext ctx, BadgeState b, BadgeToday t, BadgeTodayActions? actions, VoidCallback refresh) {
  if (t.stake == TodayStake.none && t.items.isEmpty && t.notes.isEmpty) return const SizedBox.shrink();
  final color = todayStakeColor(t.stake);
  Widget? gesture(GapItem i) {
    final a = actions;
    if (a == null) return null;
    (String, VoidCallback)? g;
    switch (i.kind) {
      case GapKind.routine:
        if (a.routinePlus != null && i.activityId != null) g = ('+1', () => a.routinePlus!(i.activityId!));
      case GapKind.elan:
        if (a.pointElan != null) g = ('Pointer', a.pointElan!);
      case GapKind.block:
        if (a.openBlock != null && i.block != null) g = ('Ouvrir', () => a.openBlock!(i.block!));
      case GapKind.time:
        if (a.startChrono != null && i.activityId != null) g = ('Chrono', () => a.startChrono!(i.activityId!, i.minutes ?? 25));
      case GapKind.chain:
        if (a.openChain != null) g = ('Enchaîner', a.openChain!);
      default:
        g = null;
    }
    if (g == null) return null;
    final (label, onTap) = g;
    final primary = i.kind == GapKind.routine || i.kind == GapKind.elan;
    return SizedBox(
      height: 30,
      child: FilledButton(
        onPressed: () {
          onTap();
          refresh();
        },
        style: FilledButton.styleFrom(
          backgroundColor: primary ? kBPrimary : kBRaised,
          foregroundColor: primary ? kBBg : kBText,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          visualDensity: VisualDensity.compact,
          textStyle: TextStyle(fontFamily: kAppFont, fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
        child: Text(label),
      ),
    );
  }

  return Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    decoration: BoxDecoration(color: kBBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: .45))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('AUJOURD\u2019HUI', style: TextStyle(fontSize: 11, letterSpacing: .8, color: kBText4)),
      if (t.chip.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(10)),
            child: Text(t.chip, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
          ),
        ),
      for (final g in t.gauges) ...[
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Text(g.label, style: const TextStyle(fontSize: 12.5, color: kBText2))),
          Text(
            g.need == g.total ? '${g.done} / ${g.total}' : '${g.done} / ${g.total} · ${g.need} suffisent',
            style: const TextStyle(fontSize: 12, color: kBText3, fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ]),
        const SizedBox(height: 4),
        LayoutBuilder(builder: (_, c) {
          final w = c.maxWidth;
          final total = g.total <= 0 ? 1 : g.total;
          final ok = g.done >= g.need;
          return SizedBox(
            height: 10,
            child: Stack(children: [
              Container(decoration: BoxDecoration(color: kBadgeGaugeTrack, borderRadius: BorderRadius.circular(5))),
              Container(
                width: w * (g.done / total).clamp(0.0, 1.0),
                decoration: BoxDecoration(color: ok ? kBPrimary : kBAttention, borderRadius: BorderRadius.circular(5)),
              ),
              if (g.need < g.total && g.need > 0)
                Positioned(left: (w * g.need / total).clamp(0.0, w - 2), top: -1, bottom: -1, child: Container(width: 2, color: kBText)),
            ]),
          );
        }),
      ],
      if (t.items.isNotEmpty) const SizedBox(height: 6),
      for (final i in t.items)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: kBRaised, shape: BoxShape.circle),
              child: Icon(_gapIcon(i.kind), size: 15, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kBText)),
                if (i.detail.isNotEmpty) Text(i.detail, style: const TextStyle(fontSize: 11.5, color: kBText3)),
              ]),
            ),
            if (gesture(i) case final w?) ...[const SizedBox(width: 8), w],
          ]),
        ),
      for (final n in t.notes)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(n, style: const TextStyle(fontSize: 12.5, height: 1.35, color: kBText2)),
        ),
    ]),
  );
}

/// La chasse : « Viser ce palier » (palier et date facultative), ou l'état de
/// la chasse en cours avec « Ne plus viser ». Trois chasses au plus.
Widget _huntBlock(BuildContext ctx, HuntStore logic, BadgeState b, VoidCallback refresh) {
  final hunt = logic.hunts.where((h) => h.badgeId == b.def.id).firstOrNull;
  final now = DateTime.now();
  if (hunt != null) {
    final v = HuntView(hunt: hunt, badge: b, tierValue: b.def.tiers[(hunt.tier - 1).clamp(0, b.def.tiers.length - 1)]);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        decoration: BoxDecoration(color: kBRaised, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBadgeBrassDark.withValues(alpha: .6))),
        child: Row(children: [
          const Icon(Icons.gps_fixed, size: 18, color: kBadgeBrass),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Visé · palier ${fmtInt(v.tierValue)}${b.def.unit.isEmpty ? '' : ' ${b.def.unit}'}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kBText)),
              Text(v.paceLabel(now), style: const TextStyle(fontSize: 12.5, color: kBText3)),
            ]),
          ),
          TextButton(
            onPressed: () async {
              await logic.stop([b.def.id]);
              refresh();
            },
            child: const Text('Ne plus viser', style: TextStyle(color: kBText3)),
          ),
        ]),
      ),
    );
  }
  final full = logic.hunts.length >= kMaxBadgeHunts;
  return Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(children: [
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: kBadgeBrass, side: const BorderSide(color: kBadgeBrassDark), minimumSize: const Size.fromHeight(44)),
        onPressed: full ? null : () async {
          final picked = await _pickHunt(ctx, b);
          if (picked == null) return;
          await logic.hunt(newHunt(b, picked.tier, now, targetDate: picked.date));
          refresh();
        },
        icon: const Icon(Icons.gps_fixed, size: 18),
        label: Text(b.def.tiers.length > 1 ? 'Viser le palier ${fmtInt(b.nextTarget ?? b.def.tiers.last)}' : 'Viser ce badge'),
      ),
      if (full) const Padding(padding: EdgeInsets.only(top: 6), child: Text('Trois chasses au plus : termine ou retire-en une.', style: TextStyle(fontSize: 12, color: kBText4))),
    ]),
  );
}

Future<({int tier, DateTime? date})?> _pickHunt(BuildContext ctx, BadgeState b) {
  var tier = b.level + 1;
  DateTime? date;
  return showModalBottomSheet<({int tier, DateTime? date})>(
    context: ctx,
    backgroundColor: kBSurface,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(builder: (c, setS) {
      final choices = [for (var i = b.level; i < b.def.tiers.length; i++) i + 1];
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Viser « ${b.def.name} »', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kBText)),
          const SizedBox(height: 4),
          const Text('Une intention, pas une obligation : rien ne se perd si la date passe.', style: TextStyle(fontSize: 12.5, color: kBText3)),
          if (choices.length > 1) ...[
            const SizedBox(height: 14),
            const Text('PALIER', style: TextStyle(fontSize: 11, letterSpacing: .8, color: kBText4)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [
              for (final t in choices)
                ChoiceChip(
                  label: Text('${fmtInt(b.def.tiers[t - 1])}${b.def.unit.isEmpty ? '' : ' ${b.def.unit}'}'),
                  selected: tier == t,
                  onSelected: (_) => setS(() => tier = t),
                ),
            ]),
          ],
          const SizedBox(height: 14),
          const Text('D\u2019ICI', style: TextStyle(fontSize: 11, letterSpacing: .8, color: kBText4)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            ChoiceChip(label: const Text('Sans date'), selected: date == null, onSelected: (_) => setS(() => date = null)),
            for (final (l, d) in [('2 semaines', 14), ('1 mois', 30), ('3 mois', 90)])
              ChoiceChip(
                label: Text(l),
                selected: date != null && date!.difference(DateTime.now()).inDays == d - 1 || (date != null && date!.difference(DateTime.now()).inDays == d),
                onSelected: (_) => setS(() => date = DateTime.now().add(Duration(days: d))),
              ),
            ActionChip(
              label: Text(date == null ? 'Choisir…' : ymdOf(date!)),
              onPressed: () async {
                final p = await showDatePicker(context: c, initialDate: date ?? DateTime.now().add(const Duration(days: 14)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                if (p != null) setS(() => date = p);
              },
            ),
          ]),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kBadgeBrass, foregroundColor: kBadgeRibbonInk, minimumSize: const Size.fromHeight(46)),
            onPressed: () => Navigator.of(c).pop((tier: tier, date: date)),
            child: const Text('Viser', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      );
    }),
  );
}


/// « Les paliers = les cadres » : chaque palier et la rareté qu'il donne.
/// Palier court pour tenir dans sa case sans « … » : 1 000 → 1k, 2 500 → 2,5k.
String _shortTier(int t) {
  if (t < 1000) return fmtInt(t);
  final k = t / 1000;
  return '${k == k.roundToDouble() ? k.round() : k.toStringAsFixed(1).replaceAll('.', ',')}k';
}

class _CardLadder extends StatelessWidget {
  final BadgeState state;
  const _CardLadder({required this.state});

  @override
  Widget build(BuildContext context) {
    final d = state.def;
    final ladder = rarityLadder(d);
    final unit = d.unit.isEmpty ? '' : ' ${d.unit}';
    return Row(children: [
      for (var i = 0; i < ladder.length; i++) ...[
        if (i > 0) const SizedBox(width: 5),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            decoration: BoxDecoration(
              color: i < state.level ? rarityFrame(ladder[i])[1].withValues(alpha: .55) : kBadgeGaugeTrack,
              borderRadius: BorderRadius.circular(8),
              border: i == state.level - 1 ? Border.all(color: rarityInk(ladder[i]), width: 2) : null,
            ),
            child: Column(children: [
              FittedBox(fit: BoxFit.scaleDown, child: Text('${_shortTier(d.tiers[i])}$unit', maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: i < state.level ? Colors.white : kBText3))),
              FittedBox(fit: BoxFit.scaleDown, child: Text(rarityLabel(ladder[i]).toLowerCase(), maxLines: 1, style: TextStyle(fontSize: 10, color: i < state.level ? rarityInk(ladder[i]) : kBText4))),
            ]),
          ),
        ),
      ],
    ]);
  }
}

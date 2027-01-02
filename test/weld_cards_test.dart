import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/catalog/catalog_art.dart';
import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:productivitwo_v1/catalog/routine_scenes.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/sniper.dart';
import 'package:productivitwo_v1/utils/activity_cards.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/widgets/dashboard_tiles.dart';
import 'package:productivitwo_v1/utils/dashboard_tiles.dart';
import 'package:productivitwo_v1/widgets/sniper_scope.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

void main() {
  final now = DateTime(2027, 1, 1, 20);
  Activity routine(String id, String name) => Activity(id: id, domainId: 'd', name: name, type: 'habit', habitFreq: HabitFreq.daily, habitTarget: 1);
  List<HabitHit> held(String id, Iterable<int> daysAgo) =>
      [for (final d in daysAgo) HabitHit(id: '$id$d', habitId: id, ts: now.subtract(Duration(days: d)))];
  CatalogRoutine art(String id) => kRoutineCatalogSeed.firstWhere((c) => c.id == id);

  test('quatre paliers de jours d\'affilée ; un jour manqué remet la série à zéro, le palier atteint reste', () {
    WeldCard one(Iterable<int> days, {Set<String> frozen = const {}, Set<String> fixed = const {}}) =>
        weldCards([routine('l', 'Lecture')], held('l', days), now, artOf: CatalogArt.drawingFor, frozenOf: (_) => frozen, bridgedOf: (_) => fixed).single;
    WeldCard n(int run, {int? record, bool today = false}) => WeldCard(id: 'l', name: 'Lecture', run: run, record: record, today: today);
    expect((one([]).stage, one([]).goal, one([]).frames, one([]).art?.id), (0, 3, 0, 'lecture'));
    // Trois jours tenus puis un quatrième : quatre pièces sur sept.
    expect((one([0, 1, 2, 3]).run, one([0, 1, 2, 3]).record, one([0, 1, 2, 3]).goal), (4, 3, 7));
    // Un jour manqué (hier) : la série repart, le palier et le record restent.
    final back = one([0, 2, 3, 4, 5]);
    expect((back.run, back.record, back.goal, back.frames), (1, 4, 7, 1));
    expect((one([2, 3, 4, 5]).run, one([2, 3, 4, 5]).drawn), (0, 0));
    // Un jour rattrapé rend toute la série, un jour gelé ne casse rien.
    expect(one([0, 2, 3, 4, 5], fixed: {'2026-12-31'}).run, 6);
    expect(one([0, 2, 3, 4, 5], frozen: {'2026-12-31'}).run, 5);
    // Le palier atteint aujourd'hui reste affiché, le suivant commence demain.
    expect((n(3, today: true).stage, n(3, today: true).frames, n(3).stage), (0, 1, 1));
    expect((n(21, today: true).goal, n(21).goal), (21, 66));
    // Une carte complète le reste.
    expect((n(66, today: true).complete, n(65).complete, n(2, record: 66).complete, n(2, record: 66).drawn), (true, false, true, 66));
    expect((weldEnds.length, weldEnds[6], weldEnds[13], weldEnds.last), (23, 7, 21, 66));
    expect((n(21).pieceLeft, n(25).pieceLeft, n(26, today: true).pieceLeft), (5, 1, 0));
    expect((weldPiecesAt(4), weldPiecesAt(26)), (4, 15));
    expect(weldPiecesAt(23), closeTo(14 + 2 / 5 * kPieceTrace, 1e-9));
    var last = -1.0;
    for (var d = 0.0; d <= 67; d += .05) {
      final v = weldPiecesAt(d);
      expect(v, greaterThanOrEqualTo(last), reason: '$d');
      last = v;
    }
    expect(last, 23);
  });

  test('la carte montrée : le chrono, puis la pièce gagnée, puis la plus près de son palier', () {
    WeldCard c(String id, int n, {bool today = false, String? link, bool drawn = true}) =>
        WeldCard(id: id, name: id, art: drawn ? art('lecture') : null, run: n, today: today, linkedId: link);
    final l = [c('a', 5), c('b', 20), c('c', 2, today: true), c('d', 30, link: 'lire'), c('e', 20, drawn: false), c('z', 80)];
    expect(pickWeldCard(l)!.id, 'b');
    expect(pickWeldCard(l, heldId: 'c')!.id, 'c');
    expect(pickWeldCard(l, heldId: 'c', runningId: 'lire')!.id, 'd');
    expect(pickWeldCard(const []), isNull);
    // Le jour est fait partout : plus de carte.
    expect(pickWeldCard([c('c', 6, today: true), c('f', 2, today: true)]), isNull);
    // Son chrono repart alors que son jour est tenu : elle reste la carte montrée.
    expect(pickWeldCard([...l, c('m', 4, today: true, link: 'motiv')], runningId: 'motiv')!.id, 'm');
    expect(pickWeldCard(l, runningId: 'rien')!.id, 'b');
  });

  test('chaque coche soude sa part de la pièce du jour', () {
    WeldCard eau(int today) => weldCards([
          Activity(id: 'e', domainId: 'd', name: "Boire de l'eau", type: 'habit', habitFreq: HabitFreq.daily, habitTarget: 5)
        ], [
          for (var d = 1; d <= 3; d++)
            for (var k = 0; k < 5; k++) HabitHit(id: '$d-$k', habitId: 'e', ts: now.subtract(Duration(days: d, minutes: k))),
          for (var k = 0; k < today; k++) HabitHit(id: 't$k', habitId: 'e', ts: now.subtract(Duration(minutes: k))),
        ], now).single;
    expect((eau(0).run, eau(0).part, eau(0).weldedDays), (3, 0, 3));
    expect((eau(4).run, eau(4).need, eau(4).part), (3, 5, .8));
    expect(eau(4).weldedDays, closeTo(3 + .8 * kPieceTrace, 1e-9));
    expect((eau(5).run, eau(5).today, eau(5).part, eau(5).weldedDays), (4, true, 0, 4));
  });

  test('chaque routine du catalogue a son dessin simple et sa scène de 23 pièces, chacune avec un contour dans la carte', () {
    expect(kRoutineCatalogSeed, hasLength(23));
    expect(kRoutineScenes.keys.toSet(), {for (final r in kRoutineCatalogSeed) r.id, 'feu'});
    for (final r in kRoutineCatalogSeed) {
      expect(weldShapes(kRoutineSketches[r.id]), isNotEmpty, reason: r.id);
    }
    for (final MapEntry(:key, :value) in kRoutineScenes.entries) {
      final w = WeldPieces.of(value)!;
      expect((w.count, w.height), (weldEnds.length, 140), reason: key);
      expect(w.base, isNotNull, reason: key);
      for (var n = 1; n <= w.count; n++) {
        expect(w.contours(n), isNotEmpty, reason: '$key pièce $n');
        final box = w.contours(n).map((p) => p.getBounds()).reduce((a, b) => a.expandToInclude(b));
        expect(const Rect.fromLTRB(0, 0, 100, 140).overlaps(box), isTrue, reason: '$key pièce $n');
      }
      expect(w.svgUpTo(w.count), value, reason: key);
    }
    // La flamme d'une routine sans dessin se soude trait par trait.
    expect(WeldPieces.of(null), isNull);
    expect(weldShapes(null), hasLength(2));
  });

  testWidgets('planche de toutes les cartes', (t) async {
    t.view.physicalSize = const Size(1740, 810);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Platform.environment['SHOT_DIR'], key = GlobalKey(), ids = kRoutineScenes.keys.toList();
    for (var from = 0; from < (dir == null ? 6 : ids.length); from += 6) {
      await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final id in ids.skip(from).take(6))
              for (final (d, record, today) in const [(1, 1, false), (3, 2, true), (4, 4, false), (7, 6, true), (2, 15, false), (21, 20, true), (5, 40, false), (66, 65, true)])
                CustomPaint(
                    size: const Size(138, 193),
                    painter: WeldCardPainter(
                        card: WeldCard(id: id, name: id, art: kRoutineCatalogSeed.where((c) => c.id == id).firstOrNull, run: d, record: record, today: today), at: () => d.toDouble(), arc: () => 0)),
          ]),
        ),
      ));
      if (dir != null) {
        for (var i = 0; i < 6; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
          await t.pump();
        }
        await t.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1.15);
          File('$dir/planche$from.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
      }
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('sous la carte des 7 jours : la carte de routine et le Sniper ; une pièce gagnée se soude, le chrono aussi', (t) async {
    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) {
      final f = FontLoader('Inter');
      for (final w in ['Regular', 'Bold', 'ExtraBold']) {
        final file = File('assets/fonts/Inter-$w.ttf');
        if (file.existsSync()) f.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      }
      await f.load();
    }
    t.view.physicalSize = const Size(1170, 1600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    Future<void> show(List<WeldCard> cards, {String? running, double scale = 1, bool still = false, ActivityCard? activity}) => t.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale), disableAnimations: still),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: RepaintBoundary(
                  key: key,
                  child: SizedBox(
                    width: 366,
                    child: DashboardTiles(
                      program: const ProgramTile(value: 'Rien de prévu', sub: 'touche pour voir', strip: []),
                      perfect: const DashTile(label: 'DISCIPLINE', value: 'Il manque 3', sub: 'routines'),
                      badges: const DashTile(label: 'BADGES', value: '2 séries', sub: '', warn: true),
                      weld: WeldCardTile(
                          cards: cards, activity: activity, runningId: running, runningSince: running == null ? null : DateTime.now().subtract(const Duration(minutes: 9)), note: '2 séries à sauver', warn: true),
                      modeTile: SniperModeTile(plan: const SniperPlan(aimed: [], outOfReach: [], budgetMin: 52), freeMin: 52, label: 'Sniper', wide: true, onTap: () {}),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ));
    Future<void> shot(String name) async {
      if (dir == null) return;
      for (var i = 0; i < 3; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        await t.pump();
      }
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 3);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    WeldCard lecture(int n, {bool today = false}) => WeldCard(id: 'l', name: 'Lecture', art: art('lecture'), run: n, today: today, linkedId: 'lire', onceMin: 20);
    final other = WeldCard(id: 'b', name: 'Planifier ma journée', art: art('planifier-journee'), run: 8, today: false);
    await show([lecture(12), other]);
    expect(find.text('12 jours sur 21'), findsOneWidget);
    expect(find.text('BADGES'), findsNothing);
    final tile = t.getRect(find.byKey(const Key('weld-tile')));
    expect(tile.bottom, lessThan(t.getRect(find.text('MA JOURNÉE')).top));
    expect(tile.top, closeTo(t.getRect(find.byKey(const Key('mode-tile'))).top, 1));
    await shot('a');

    // Le jour tenu : la carte reste en vue et sa pièce se soude, puis tout s'arrête.
    await show([lecture(13, today: true), other]);
    expect(find.text('13 jours sur 21'), findsOneWidget);
    expect(t.hasRunningAnimations, isTrue);
    await t.pump();
    await t.pump(const Duration(milliseconds: 1300));
    await shot('b');
    await t.pump(const Duration(milliseconds: 3000));
    expect(find.textContaining('pièce'), findsOneWidget);
    // Une fois vue, elle laisse sa place à la prochaine carte à tenir.
    await t.pumpAndSettle();
    expect(find.text('Lecture'), findsNothing);
    expect(find.text('8 jours sur 21'), findsOneWidget);
    expect(t.hasRunningAnimations, isFalse);

    // Le chrono de l'activité liée : le point avance sur la pièce du jour, tant qu'il tourne.
    await show([lecture(13), other], running: 'lire');
    expect(find.text('la pièce se soude'), findsOneWidget);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 90));
    }
    expect(t.hasRunningAnimations, isTrue);
    await shot('c');
    await show([lecture(13), other]);
    await t.pumpAndSettle();

    // La dernière du jour finit sa carte, puis il n'y a plus de carte à montrer.
    await show([lecture(20)]);
    await show([lecture(21, today: true)]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 3500));
    expect(find.text('cadre argent gagné'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('weld-tile')), findsNothing);
    expect(find.text('Tout est soudé aujourd’hui'), findsOneWidget);
    await shot('d');

    // Une fois sur cinq cochée, sans chrono : sa part se soude sous les yeux, puis la carte la plus proche revient.
    WeldCard eau(int n) => WeldCard(id: 'e', name: 'Boire de l’eau', art: art('boire-eau'), run: 3, record: 7, today: false, need: 5, hits: [for (var i = 0; i < n; i++) DateTime(2027)]);
    await show([eau(3), other]);
    expect(find.text('Planifier ma journée'), findsOneWidget);
    await show([eau(4), other]);
    expect(find.text('encore 1 aujourd’hui'), findsOneWidget);
    expect(t.hasRunningAnimations, isTrue);
    await t.pump();
    await t.pump(const Duration(milliseconds: 1600));
    await shot('e');
    await t.pumpAndSettle();
    expect(find.text('Planifier ma journée'), findsOneWidget);
    await show([eau(4)]);
    await shot('f');

    // Motivation déjà tenue aujourd'hui, son chrono relancé : la carte de l'activité en cours, jamais une autre routine.
    final motiv = ActivityCard(id: 'motiv', name: 'Motivation', drawing: 'motivation', closed: const Duration(hours: 12), since: DateTime.now().subtract(const Duration(minutes: 9)));
    final tenue = WeldCard(id: 'm', name: 'Me motiver', run: 4, today: true, linkedId: 'motiv');
    await show([tenue, other], running: 'motiv', activity: motiv);
    expect(find.text('Motivation'), findsOneWidget);
    expect(find.text('12 h sur 25'), findsOneWidget);
    expect(find.text('Planifier ma journée'), findsNothing);
    await t.pump(const Duration(milliseconds: 300));
    expect(t.hasRunningAnimations, isTrue);
    await shot('g');
    // Une routine à tenir que ce chrono soude garde la place ; sans dessin d'activité, la routine tenue reste là.
    await show([lecture(13), other], running: 'lire', activity: motiv);
    expect(find.text('Lecture'), findsOneWidget);
    await show([tenue, other], running: 'motiv');
    expect(find.text('Me motiver'), findsOneWidget);
    await show([tenue, other]);
    await t.pumpAndSettle();
    expect(find.text('Planifier ma journée'), findsOneWidget);

    // Animations coupées, très grand texte : rien ne bouge, rien ne déborde.
    await show([other], scale: 1.6, still: true);
    await show([other, lecture(12)], running: 'lire', scale: 1.6, still: true);
    expect(t.hasRunningAnimations, isFalse);
    expect(t.takeException(), isNull);
  });
}

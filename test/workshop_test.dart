import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/catalog/catalog_art.dart';
import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/catalog/udarnik_drawing.dart';
import 'package:productivitwo_v1/widgets/udarnik_view.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';
import 'package:productivitwo_v1/widgets/workshop_sheet.dart';

void main() {
  CatalogRoutine art(String id) => kRoutineCatalogSeed.firstWhere((c) => c.id == id);

  test('l’atelier : finies, en cours, à découvrir ; un vrai dessin passe devant une flamme', () {
    final w = weldWorkshop([
      WeldCard(id: 'a', name: 'A', art: art('lecture'), heldDays: 9, today: false),
      const WeldCard(id: 'b', name: 'B', heldDays: 40, today: false),
      WeldCard(id: 'c', name: 'C', art: art('pompes'), heldDays: 2, today: false),
      const WeldCard(id: 'd', name: 'D', heldDays: 6, today: false),
    ], kRoutineCatalogSeed);
    expect(w.finished.map((c) => c.id), ['a', 'b']);
    expect(w.finished.map((c) => c.rounds), [1, 5]);
    expect(w.building.map((c) => c.id), ['c', 'd']);
    expect(w.toFind, hasLength(21));
  });

  test('une routine de la semaine a sa carte, mais la tuile ne la propose pas d’elle-même', () {
    final now = DateTime(2027, 1, 1, 20);
    Activity r(String id, HabitFreq f) => Activity(id: id, domainId: 'd', name: id, type: 'habit', habitFreq: f, habitTarget: 3);
    HabitHit h(String id, int d, int k) => HabitHit(id: '$id$d$k', habitId: id, ts: now.subtract(Duration(days: d)));
    final cards = weldCards([r('j', HabitFreq.daily), r('s', HabitFreq.weekly)], [h('s', 1, 0), h('s', 1, 1), h('s', 4, 0), h('j', 2, 0)], now);
    expect(cards.map((c) => (c.id, c.heldDays, c.daily)), [('j', 0, true), ('s', 2, false)]);
    expect(pickWeldCard(cards)!.id, 'j');
  });

  testWidgets('toucher une carte l’agrandit ; les badges et le catalogue restent à portée', (t) async {
    if (Platform.environment['SHOT_DIR'] != null) {
      for (final (fam, files) in [('Inter', ['Regular', 'Bold', 'ExtraBold'])]) {
        final f = FontLoader(fam);
        for (final w in files) {
          final file = File('assets/fonts/Inter-$w.ttf');
          if (file.existsSync()) f.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
        }
        await f.load();
      }
    }
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    CatalogArt.setCatalog(const []);
    final key = GlobalKey();
    final opened = <String>[];
    final ids = ['lecture', 'pompes', 'boire-eau', 'planifier-journee'];
    final cards = [
      for (final (i, id) in ids.indexed) WeldCard(id: id, name: art(id).name, art: art(id), heldDays: [23, 9, 4, 1][i], today: false),
      const WeldCard(id: 'x', name: 'Ranger le bureau avant de partir', heldDays: 5, today: true),
    ];
    Future<void> show(double scale) => t.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter', scaffoldBackgroundColor: const Color(0xFF101A15)),
          home: MediaQuery(
              data: MediaQueryData(size: const Size(390, 844), textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: WorkshopView(cards: cards, badgesNote: '3 séries à sauver', udarnik: UdarnikRow(rank: rankOf(14 * 240 + 40), top: 16), onBadges: () => opened.add('badges'), onCatalog: () => opened.add('catalogue')),
              ),
            ),
          ),
        ));
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    await show(1);
    await settle();
    expect(find.text('CARTES FINIES · 2'), findsOneWidget);
    expect(find.text('finie 3 fois'), findsOneWidget);
    expect(find.text('EN COURS · 3'), findsOneWidget);
    expect(find.text('Qui est-ce ?'), findsOneWidget);
    expect(find.text('14 pièces sur 25'), findsOneWidget);
    expect(find.textContaining('Encore 3 h 20 actives pour la pièce 15'), findsOneWidget);
    await shot('atelier');
    await t.tap(find.byKey(const ValueKey('workshop-lecture')));
    await settle();
    expect(find.textContaining('la suivante : 2 sur 7'), findsOneWidget);
    await shot('atelier-grand');
    await t.tap(find.byKey(const Key('workshop-big')));
    await settle();
    expect(find.byKey(const Key('workshop-big')), findsNothing);
    await t.tap(find.byKey(const Key('workshop-badges')));
    await t.scrollUntilVisible(find.byKey(ValueKey('workshop-find-${kRoutineCatalogSeed.firstWhere((r) => !ids.contains(r.id)).id}')), 300, scrollable: find.byType(Scrollable).first);
    await settle();
    await shot('atelier-bas');
    await t.tap(find.byKey(ValueKey('workshop-find-${kRoutineCatalogSeed.firstWhere((r) => !ids.contains(r.id)).id}')));
    expect(opened, ['badges', 'catalogue']);
    await show(1.5);
    await settle();
    expect(t.takeException(), isNull);
  });

  testWidgets('la carte du chrono s’ouvre en grand, continue de se souder, puis mène à l’atelier', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final key = GlobalKey(), change = ValueNotifier(0);
    var held = 2, today = false, all = 0;
    final run = (id: 'act', since: DateTime.now().subtract(const Duration(minutes: 5)));
    WeldCard card() => WeldCard(id: 'cafe', name: 'Café', art: art('lecture'), heldDays: held, today: today, linkedId: 'act', onceMin: 10);
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 180,
              height: 112,
              child: Builder(
                builder: (ctx) => WeldCardTile(
                  cards: [card()],
                  runningId: 'act',
                  runningSince: run.since,
                  note: '5 cartes',
                  onTap: (c) => showLiveCard(ctx, listenable: change, card: c, cards: () => [card()], running: () => run, onAll: () => all++),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    Future<void> settle([int n = 12]) async {
      for (var i = 0; i < n; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    await t.tap(find.byKey(const Key('weld-tile')));
    await settle(22);
    expect(find.text('2 sur 7 · la 3e se soude'), findsOneWidget);
    await shot('carte-direct');
    held = 3;
    today = true;
    change.value++;
    await settle(40);
    expect(find.text('3 sur 7 · pièce posée'), findsOneWidget);
    await shot('carte-posee');
    await t.tap(find.text('Toutes mes cartes'));
    await settle();
    expect(all, 1);
    expect(find.byKey(const Key('weld-big')), findsNothing);
    expect(t.takeException(), isNull);
  });

  test('l’Udarnik a vingt-cinq pièces, chacune avec un contour', () {
    final w = WeldPieces.of(kUdarnikDrawing)!;
    expect((w.count, w.height), (25, 128));
    for (final (i, l) in w.contours.indexed) {
      expect(l, isNotEmpty, reason: 'pièce ${i + 1}');
    }
    expect(udarnikTitle(24), 'Qui est-ce ?');
    expect(udarnikTitle(25), 'L’Udarnik');
  });

  testWidgets('un rang gagné soude sa pièce', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
        home: Builder(
          builder: (ctx) => TextButton(onPressed: () => showRankPiece(ctx, from: 16, to: 17, line: 'Promu : Forgeron déterminé', onSee: () {}), child: const Text('go')),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    final dir = Platform.environment['SHOT_DIR'];
    Future<void> shot(String name) async {
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Rang 17 · 17 pièces sur 25'), findsOneWidget);
    await shot('rang-soude');
    for (var i = 0; i < 25; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 100));
    }
    await shot('rang-fini');
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('rank-change')), findsNothing);
    expect(t.takeException(), isNull);
  });
}

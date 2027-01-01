import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/catalog/catalog_art.dart';
import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/sniper.dart';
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

  test('un jour tenu = une pièce, un jour manqué n\'enlève rien, sept = carte finie jusqu\'à demain', () {
    WeldCard one(Iterable<int> days) => weldCards([routine('l', 'Lecture')], held('l', days), now, artOf: CatalogArt.drawingFor).single;
    expect(one([]).done, 0);
    expect(one([1, 2, 9, 20]).done, 4);
    expect(one([1, 2, 9, 20]).art?.id, 'lecture');
    final full = one([0, 1, 2, 3, 4, 5, 6]);
    expect((full.done, full.finished), (7, true));
    // Le lendemain, la suivante commence.
    expect(one([1, 2, 3, 4, 5, 6, 7]).done, 0);
    expect(one([0, 1, 2, 3, 4, 5, 6, 7]).done, 1);
  });

  test('la carte montrée : le chrono, puis la pièce gagnée, puis la plus avancée encore à tenir', () {
    WeldCard c(String id, int n, {bool today = false, String? link, bool drawn = true}) =>
        WeldCard(id: id, name: id, art: drawn ? art('lecture') : null, heldDays: n, today: today, linkedId: link);
    final l = [c('a', 3), c('b', 5), c('c', 6, today: true), c('d', 1, link: 'lire'), c('e', 6, drawn: false)];
    expect(pickWeldCard(l)!.id, 'b');
    expect(pickWeldCard(l, heldId: 'c')!.id, 'c');
    expect(pickWeldCard(l, heldId: 'c', runningId: 'lire')!.id, 'd');
    expect(pickWeldCard(const []), isNull);
    // Le jour est fait partout : plus de carte.
    expect(pickWeldCard([c('c', 6, today: true), c('f', 2, today: true)]), isNull);
  });

  test('tous les dessins du catalogue ont sept pièces, chacune avec un contour à souder dans la carte', () {
    expect(kRoutineCatalogSeed, hasLength(23));
    for (final r in kRoutineCatalogSeed) {
      final w = WeldPieces.of(r.svg)!;
      expect(w.contours, hasLength(kWeldStrokes), reason: r.id);
      for (final (i, l) in w.contours.indexed) {
        expect(l, isNotEmpty, reason: '${r.id} pièce ${i + 1}');
        for (final p in l) {
          expect(const Rect.fromLTRB(-4, -4, 104, 104).contains(p.getBounds().center), isTrue, reason: '${r.id} pièce ${i + 1}');
        }
      }
      expect(w.svgUpTo(7), r.svg, reason: r.id);
      expect(w.svgUpTo(3).length, lessThan(r.svg.length), reason: r.id);
    }
    // La flamme d'une routine sans dessin se soude trait par trait.
    expect(WeldPieces.of(null), isNull);
    expect(weldShapes(null), hasLength(2));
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
    Future<void> show(List<WeldCard> cards, {String? running, double scale = 1, bool still = false}) => t.pumpWidget(MaterialApp(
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
                          cards: cards, runningId: running, runningSince: running == null ? null : DateTime.now().subtract(const Duration(minutes: 9)), note: '2 séries à sauver', warn: true),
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

    WeldCard lecture(int n, {bool today = false}) => WeldCard(id: 'l', name: 'Lecture', art: art('lecture'), heldDays: n, today: today, linkedId: 'lire', onceMin: 20);
    final other = WeldCard(id: 'b', name: 'Planifier ma journée', art: art('planifier-journee'), heldDays: 3, today: false);
    await show([lecture(4), other]);
    expect(find.text('4 sur 7'), findsOneWidget);
    expect(find.text('BADGES'), findsNothing);
    final tile = t.getRect(find.byKey(const Key('weld-tile')));
    expect(tile.bottom, lessThan(t.getRect(find.text('PROGRAMME')).top));
    expect(tile.top, closeTo(t.getRect(find.byKey(const Key('mode-tile'))).top, 1));
    await shot('a');

    // Le jour tenu : la carte reste en vue et sa pièce se soude, puis tout s'arrête.
    await show([lecture(5, today: true), other]);
    expect(find.text('5 sur 7'), findsOneWidget);
    expect(t.hasRunningAnimations, isTrue);
    await t.pump();
    await t.pump(const Duration(milliseconds: 1300));
    await shot('b');
    await t.pump(const Duration(milliseconds: 3000));
    expect(find.text('pièce posée'), findsOneWidget);
    // Une fois vue, elle laisse sa place à la prochaine carte à tenir.
    await t.pumpAndSettle();
    expect(find.text('Lecture'), findsNothing);
    expect(find.text('3 sur 7'), findsOneWidget);
    expect(t.hasRunningAnimations, isFalse);

    // Le chrono de l'activité liée : le point avance sur la pièce du jour, tant qu'il tourne.
    await show([lecture(5), other], running: 'lire');
    expect(find.text('la 6e se soude'), findsOneWidget);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 90));
    }
    expect(t.hasRunningAnimations, isTrue);
    await shot('c');
    await show([lecture(5), other]);
    await t.pumpAndSettle();

    // La dernière du jour finit sa carte, puis il n'y a plus de carte à montrer.
    await show([lecture(6)]);
    await show([lecture(7, today: true)]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 3500));
    expect(find.text('carte finie'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('weld-tile')), findsNothing);
    expect(find.text('Tout est soudé aujourd’hui'), findsOneWidget);
    await shot('d');

    // Animations coupées, très grand texte : rien ne bouge, rien ne déborde.
    await show([other], scale: 1.6, still: true);
    await show([other, lecture(4)], running: 'lire', scale: 1.6, still: true);
    expect(t.hasRunningAnimations, isFalse);
    expect(t.takeException(), isNull);
  });
}

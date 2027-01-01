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

  test('trois étapes, 3, 21 et 66 jours : chaque jour tenu compte, un jour manqué n\'enlève rien', () {
    WeldCard one(Iterable<int> days) => weldCards([routine('l', 'Lecture')], held('l', days), now, artOf: CatalogArt.drawingFor).single;
    WeldCard n(int held, {bool today = false}) => WeldCard(id: 'l', name: 'Lecture', heldDays: held, today: today);
    expect((one([]).stage, one([]).goal, one([]).frames), (0, 3, 0));
    expect(one([1, 9, 20]).art?.id, 'lecture');
    // L'étape finie aujourd'hui reste affichée, la suivante commence demain.
    expect((n(3, today: true).stage, n(3, today: true).frames, n(3).stage, n(3).goal), (0, 1, 1, 21));
    expect((n(21, today: true).stage, n(21).stage, n(21).goal), (1, 2, 66));
    expect((n(66, today: true).complete, n(65).complete, n(90).stage, n(90).left), (true, false, 2, 0));
    expect((weldEnds.length, weldEnds[2], weldEnds[16], weldEnds.last), (26, 3, 21, 66));
    expect([for (var i = 1; i < weldEnds.length; i++) weldEnds[i] > weldEnds[i - 1]], everyElement(isTrue));
    // Une pièce de cinq jours : son contour avance chaque jour, elle est posée au cinquième.
    expect((n(21).pieceLeft, n(25).pieceLeft, n(26, today: true).pieceLeft), (5, 1, 0));
    expect(weldPiecesAt(26), 18);
    expect(weldPiecesAt(23), closeTo(17 + 2 / 5 * kPieceTrace, 1e-9));
    var last = -1.0;
    for (var d = 0.0; d <= 67; d += .05) {
      final v = weldPiecesAt(d);
      expect(v, greaterThanOrEqualTo(last), reason: '$d');
      last = v;
    }
    expect(last, 26);
  });

  test('la carte montrée : le chrono, puis la pièce gagnée, puis la plus près de finir son étape', () {
    WeldCard c(String id, int n, {bool today = false, String? link, bool drawn = true}) =>
        WeldCard(id: id, name: id, art: drawn ? art('lecture') : null, heldDays: n, today: today, linkedId: link);
    final l = [c('a', 5), c('b', 20), c('c', 2, today: true), c('d', 30, link: 'lire'), c('e', 20, drawn: false), c('z', 80)];
    expect(pickWeldCard(l)!.id, 'b');
    expect(pickWeldCard(l, heldId: 'c')!.id, 'c');
    expect(pickWeldCard(l, heldId: 'c', runningId: 'lire')!.id, 'd');
    expect(pickWeldCard(const []), isNull);
    // Le jour est fait partout : plus de carte.
    expect(pickWeldCard([c('c', 6, today: true), c('f', 2, today: true)]), isNull);
  });

  test('chaque routine du catalogue a son dessin simple et sa scène de 23 pièces, chacune avec un contour dans la carte', () {
    expect(kRoutineCatalogSeed, hasLength(23));
    expect(kRoutineScenes.keys.toSet(), {for (final r in kRoutineCatalogSeed) r.id, 'feu'});
    for (final r in kRoutineCatalogSeed) {
      expect(weldShapes(kRoutineSketches[r.id]), isNotEmpty, reason: r.id);
    }
    for (final MapEntry(:key, :value) in kRoutineScenes.entries) {
      final w = WeldPieces.of(value)!;
      expect((w.count, w.height), (kStagePieces[1] + kStagePieces[2], 140), reason: key);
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
    t.view.physicalSize = const Size(1740, 420);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Platform.environment['SHOT_DIR'], key = GlobalKey(), ids = kRoutineScenes.keys.toList();
    for (var from = 0; from < (dir == null ? 4 : ids.length); from += 4) {
      await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final id in ids.skip(from).take(4))
              for (final (d, today) in const [(2, false), (3, true), (6, false), (21, true), (38, false), (66, true)])
                CustomPaint(
                    size: const Size(138, 193),
                    painter: WeldCardPainter(
                        card: WeldCard(id: id, name: id, art: kRoutineCatalogSeed.where((c) => c.id == id).firstOrNull, heldDays: d, today: today), at: () => d.toDouble(), arc: () => 0)),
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
    final other = WeldCard(id: 'b', name: 'Planifier ma journée', art: art('planifier-journee'), heldDays: 4, today: false);
    await show([lecture(12), other]);
    expect(find.text('12 jours sur 21'), findsOneWidget);
    expect(find.text('BADGES'), findsNothing);
    final tile = t.getRect(find.byKey(const Key('weld-tile')));
    expect(tile.bottom, lessThan(t.getRect(find.text('PROGRAMME')).top));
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
    expect(find.text('4 jours sur 21'), findsOneWidget);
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

    // Animations coupées, très grand texte : rien ne bouge, rien ne déborde.
    await show([other], scale: 1.6, still: true);
    await show([other, lecture(12)], running: 'lire', scale: 1.6, still: true);
    expect(t.hasRunningAnimations, isFalse);
    expect(t.takeException(), isNull);
  });
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/catalog/activity_scenes.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/activity_cards.dart';
import 'package:productivitwo_v1/widgets/activity_card_view.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';
import 'package:productivitwo_v1/widgets/workshop_sheet.dart';

Activity _act(String id, String name, {String type = 'time'}) =>
    Activity(id: id, domainId: 'd', name: name, role: ActivityRole.generic, type: type, goalMin: 0, habitFreq: HabitFreq.daily, habitTarget: 1, createdAt: DateTime(2026, 1, 1));

void main() {
  final now = DateTime(2027, 1, 1, 12);
  Session s(String id, double hours) => Session(activityId: id, startAt: DateTime(2026, 9, 1), endAt: DateTime(2026, 9, 1).add(Duration(minutes: (hours * 60).round())));

  test('le dessin se trouve par les mots du nom', () {
    expect(activityDrawingOf('Courir'), 'courir');
    expect(activityDrawingOf('Course à pied'), 'courir');
    expect(activityDrawingOf('Interventions'), 'interventions');
    expect(activityDrawingOf('Louanges'), 'louanges');
    expect(activityDrawingOf('Courses'), 'courses');
    expect(activityDrawingOf('Bain de mer'), 'bain-de-mer');
    expect(activityDrawingOf('Musculation'), 'musculation');
    expect(activityDrawingOf('Échecs'), 'echecs');
    expect(activityDrawingOf('Stratégie'), 'strategie');
    expect(activityDrawingOf('Relentless'), 'relentless');
    expect(activityDrawingOf('Planification'), 'planification');
    expect(activityDrawingOf('Lessive'), 'lessive');
    expect(activityDrawingOf('Voiture'), 'voiture');
    expect(activityDrawingOf('Budget'), 'budget');
    expect(activityDrawingOf('Guitare'), isNull);
    expect(activityDrawingOf('Préparation'), 'preparation');
    expect(activityDrawingOf('Obligations'), 'obligations');
    expect(activityDrawingOf('Études'), 'etudes');
    expect(activityDrawingOf('Soins'), 'soins');
    expect(activityDrawingOf('Cuisiner'), 'cuisiner');
    expect(activityDrawingOf('Réseau'), 'reseau');
    expect(activityDrawingOf('Mangas'), 'mangas');
    expect(activityDrawingOf('Sorties'), 'sorties');
    expect(activityDrawingOf('Extérieur'), 'exterieur');
    expect(activityDrawingOf('Vaisselle'), 'vaisselle');
    expect(activityDrawingOf('GDS'), 'gds');
    expect(activityDrawingOf('Nettoyer'), 'nettoyer');
    expect(activityDrawingOf('Lecture'), 'lecture');
    expect(activityDrawingOf('Gestion'), 'gestion');
    expect(activityDrawingOf('Rangement'), 'rangement');
    expect(activityDrawingOf('Rénovation maison'), 'renovation');
    expect(activityDrawingOf('Productivitwo'), 'productivitwo');
    expect(kActivityScenes.keys.toSet(), {'courir', 'renovation', 'productivitwo', 'interventions', 'kingdom', 'motivation', 'louanges', 'contenu', 'preparation', 'obligations', 'etudes', 'soins', 'cuisiner', 'reseau', 'mangas', 'sorties', 'exterieur', 'vaisselle', 'gds', 'nettoyer', 'lecture', 'gestion', 'rangement', 'courses', 'bain-de-mer', 'musculation', 'echecs', 'strategie', 'relentless', 'planification', 'lessive', 'voiture', 'budget'});
  });

  test('paliers : 7 pièces à 10 h, 14 à 25, 23 à 50, puis plus rien', () {
    expect([for (final h in [0.0, 5.0, 10.0, 17.5, 25.0, 50.0, 185.0]) activityPiecesAt(h)], [0, 3.5, 7, 10.5, 14, 23, 23]);
    expect(activityCount(13.4), '13 h sur 25');
    expect(activityNext(13.4), 'Cadre argent dans 12 h');
    expect(activityNext(24.5), 'Cadre argent dans 30 min');
    expect(activityCount(185), '185 h');
    expect(activityNext(185), 'Carte complète');
  });

  test('les heures : chronos supprimés exclus, chrono en cours compté, ni routine ni repas', () {
    final run = Session(activityId: 'c', startAt: now.subtract(const Duration(hours: 2)));
    final c = activityCardOf(_act('c', 'Courir'), [s('c', 9), s('c', 5)..deleted = true, s('x', 4), run])!;
    expect(c.hoursAt(now), 11);
    expect(activityCardOf(_act('h', 'Courir', type: 'habit'), [s('h', 9)]), isNull);
    expect(activityCardOf(_act('r', 'Repas'), [s('r', 9)]), isNull);
    final all = activityCards([_act('c', 'Courir'), _act('p', 'Productivitwo'), _act('r', 'Rénovation')], [s('c', 13), s('p', 185)], now);
    expect([for (final c in all) c.id], ['p', 'c']);
  });

  test('chaque scène a 23 pièces, chacune avec un contour dans la carte', () {
    for (final MapEntry(:key, :value) in kActivityScenes.entries) {
      final w = WeldPieces.of(value)!;
      expect((w.count, w.height), (23, 140), reason: key);
      expect(w.base, isNotNull, reason: key);
      for (var n = 1; n <= 23; n++) {
        expect(w.contours(n), isNotEmpty, reason: '$key pièce $n');
      }
    }
  });

  Future<void> shot(WidgetTester t, GlobalKey key, String name) async {
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await t.pump(const Duration(milliseconds: 100));
    }
    final dir = Platform.environment['SHOT_DIR'];
    if (dir == null) return;
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
      File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  testWidgets('atelier : mes activités, et la carte en grand au toucher', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    final acts = [_act('c', 'Courir'), _act('p', 'Productivitwo'), _act('r', 'Rénovation')];
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(body: WorkshopView(cards: const [], badgesNote: '', activities: activityCards(acts, [s('c', 6.4), s('p', 185), s('r', 36)], now))),
      ),
    ));
    await shot(t, key, 'atelier');
    expect(find.text('MES ACTIVITÉS · 3'), findsOneWidget);
    expect(find.text('36 h sur 50'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('workshop-act-r')));
    await t.pump();
    await shot(t, key, 'grand');
    expect(find.text('36 h sur 50 · cadre or dans 14 h'), findsOneWidget);
    await t.tap(find.byKey(const Key('activity-card-big')));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  });

  testWidgets('fiche : la carte se soude pendant le chrono', (t) async {
    final key = GlobalKey();
    final since = DateTime.now().subtract(const Duration(minutes: 20));
    final c = activityCardOf(_act('c', 'Courir'), [s('c', 13.1), Session(activityId: 'c', startAt: since)])!;
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(theme: ThemeData(brightness: Brightness.dark), home: Scaffold(body: Center(child: SizedBox(width: 340, child: ActivityCardRow(card: c))))),
    ));
    await shot(t, key, 'fiche');
    expect(find.text('13 h sur 25'), findsOneWidget);
    expect(find.text('Ton chrono la soude en ce moment.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}

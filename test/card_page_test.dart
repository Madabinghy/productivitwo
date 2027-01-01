import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/widgets/card_page.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

void main() {
  final shots = Platform.environment['SHOT_DIR'];
  final key = GlobalKey();

  Activity routine(String id, String name, {int target = 1, String? linked, int? min}) =>
      Activity(id: id, domainId: 'd', name: name, type: 'habit', habitFreq: HabitFreq.daily, habitTarget: target, linkedActivityId: linked, timerMin: min, timeContext: 'free');

  /// Lecture (25 min, liée) six jours tenus, Pompes (30 par jour), et la page ouverte sur Lecture.
  late AppLogic logic;
  DateTime? endsAt;
  var all = 0;
  String? broken;
  List<WeldCard> cards() => [
        for (final a in logic.state.activities.where((a) => a.type == 'habit'))
          () {
            final now = DateTime.now(), from = DateTime(now.year, now.month, now.day);
            final hits = logic.state.habitHits.where((h) => h.habitId == a.id);
            final today = hits.where((h) => !h.ts.isBefore(from)).length >= a.habitTarget!;
            return WeldCard(
                id: a.id,
                name: a.name,
                art: kRoutineCatalogSeed.where((r) => r.id == a.id).firstOrNull,
                run: broken == a.id ? 1 : (a.id == 'lecture' ? 20 : 7) + (today ? 1 : 0),
                record: broken == a.id ? 4 : null,
                today: today,
                linkedId: a.linkedActivityId,
                onceMin: a.onceMin,
                need: a.habitTarget!,
                hits: [if (!today) for (final h in hits) if (!h.ts.isBefore(from)) h.ts]);
          }()
      ];
  ({String id, DateTime since})? running() {
    final s = logic.state.sessions.where((s) => s.endAt == null).firstOrNull;
    return s == null ? null : (id: s.activityId, since: s.startAt);
  }

  Future<void> settle(WidgetTester t, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      File('$shots/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  Future<void> open(WidgetTester t, String id, {Size size = const Size(390, 844), double scale = 1, String? name}) async {
    await t.runAsync(() async {
      for (final fam in ['Inter', if (shots != null) 'MaterialIcons']) {
        final f = FontLoader(fam);
        for (final p in fam == 'Inter'
            ? [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) 'assets/fonts/Inter-$w.ttf']
            : ['/root/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']) {
          if (File(p).existsSync()) f.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
        }
        await f.load();
      }
    });
    t.view.physicalSize = size * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    endsAt = null;
    all = 0;
    final now = DateTime.now(), noon = DateTime(now.year, now.month, now.day, 12);
    DateTime ago(int d, [int h = 0]) => noon.subtract(Duration(days: d, hours: h));
    logic = AppLogic(
        AppState(domains: [], activities: [
          Activity(id: 'lire', domainId: 'd', name: 'Lire', type: 'time'),
          routine('lecture', name ?? 'Lecture', linked: 'lire', min: 25),
          routine('pompes', 'Pompes', target: 30),
        ], sessions: [
          for (var d = 1; d < 7; d++) Session(id: 's$d', activityId: 'lire', startAt: ago(d), endAt: ago(d, -6)),
        ], habitProgress: [], habitHits: [
          for (var d = 1; d < 7; d++) HabitHit(id: 'h$d', habitId: 'lecture', ts: ago(d)),
        ]),
        () {})
      ..dayStartMin = 0;
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showCardPage(ctx,
                  logic: logic,
                  cardId: id,
                  cards: cards,
                  running: running,
                  endsAt: () => endsAt,
                  hours: () => weekHoursNow(logic, DateTime.now()),
                  onTimed: (a, min) {
                    logic.start(a.linkedActivityId ?? a.id);
                    endsAt = DateTime.now().add(Duration(minutes: min));
                  },
                  onStop: () {
                    endsAt = null;
                    logic.stopActive(notify: false);
                  },
                  onAll: () => all++),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('ouvrir'));
    await settle(t, 14);
  }

  int hits(String id) => logic.state.habitHits.where((h) => h.habitId == id).length;

  testWidgets('commencer ne ferme rien, arrêter ne demande rien, c’est fait mène à la suivante', (t) async {
    await open(t, 'lecture');
    expect(find.text('20 jours sur 21 · une pièce t’attend'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);
    expect(find.text('6 / 7'), findsOneWidget);
    expect(find.textContaining('Dernière fois hier, 6 h · compte dans Projets'), findsOneWidget);
    await shot(t, 'page-repos');
    await t.tap(find.text('Commencer · 25 min'));
    await settle(t);
    expect(find.byKey(const Key('card-page')), findsOneWidget);
    expect(find.text('20 jours sur 21 · la pièce se soude'), findsOneWidget);
    expect(find.textContaining('Arrêter · encore 2'), findsOneWidget);
    expect(find.byKey(const Key('card-postpone')), findsNothing);
    await shot(t, 'page-chrono');
    // Toucher le dessin : la même soudure sur tout l'écran, et le chrono continue.
    final small = t.getSize(find.byKey(const Key('weld-big-art'))).width;
    await t.tap(find.byKey(const Key('weld-big-art')));
    await settle(t, 30);
    final big = find.descendant(of: find.byKey(const Key('card-zoom')), matching: find.byKey(const Key('weld-big-art')));
    expect(t.getSize(big).width, greaterThan(small * 1.6));
    expect(find.textContaining('la pièce se soude'), findsOneWidget);
    await shot(t, 'page-zoom');
    await t.tap(big);
    await settle(t);
    expect(find.byKey(const Key('card-zoom')), findsNothing);
    expect(running(), isNotNull);
    await t.tap(find.byKey(const Key('card-done')));
    await settle(t, 40);
    expect(running(), isNull);
    expect(hits('lecture'), 7);
    expect(find.text('Lecture +1'), findsOneWidget);
    expect(find.text('Suivante : Pompes'), findsOneWidget);
    await shot(t, 'page-fait');
    await t.tap(find.byKey(const Key('card-undo')));
    await settle(t);
    expect(hits('lecture'), 6);
    await t.tap(find.byKey(const Key('card-done')));
    await settle(t);
    await t.tap(find.text('Suivante : Pompes'));
    await settle(t);
    expect(find.text('0 / 30'), findsOneWidget);
    await t.tap(find.text('+10'));
    await settle(t);
    expect(find.text('10 / 30'), findsOneWidget);
    // Sans chrono ni cible atteinte, ce qui vient d'être coché se soude sous les yeux.
    expect((t.widgetList<CustomPaint>(find.byType(CustomPaint)).map((p) => p.painter).whereType<WeldCardPainter>().single).arc(), 1);
    await shot(t, 'page-pompes');
    await t.tap(find.byKey(const Key('card-done')));
    await settle(t);
    expect(hits('pompes'), 30);
    expect(find.text('Tout est soudé aujourd’hui'), findsOneWidget);
    await t.tap(find.text('Toutes mes cartes'));
    await settle(t);
    expect(all, 1);
    expect(find.byKey(const Key('card-page')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('repousser : la suivante arrive, annuler revient, pas aujourd’hui dit ce que ça coûte', (t) async {
    await open(t, 'lecture');
    final ymd = logic.livedYmdNow;
    await t.tap(find.byKey(const Key('card-postpone')));
    await settle(t);
    await shot(t, 'page-repousser');
    await t.tap(find.byKey(const ValueKey('card-postpone-later')));
    await settle(t);
    expect(find.text('Pompes'), findsOneWidget);
    expect(laterCards(logic), {'lecture'});
    expect(pickWeldCard(cards(), later: laterCards(logic))!.id, 'pompes');
    await t.tap(find.byKey(const Key('card-undo')));
    await settle(t);
    expect(find.text('Lecture'), findsOneWidget);
    expect(laterCards(logic), isEmpty);
    await t.tap(find.byKey(const Key('card-postpone')));
    await settle(t);
    expect(find.textContaining('Les 6 jours d’affilée s’arrêtent, le dessin repasse en pointillés'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('card-postpone-no')));
    await settle(t);
    expect(logic.nowDoneSet(ymd), {'lecture'});
    await t.tap(find.byKey(const Key('card-postpone')));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('card-postpone-no')));
    await settle(t);
    // Plus rien à proposer : la page se ferme.
    expect(find.byKey(const Key('card-page')), findsNothing);
    expect(pickWeldCard(cards(), skip: logic.nowDoneSet(ymd)), isNull);
    expect(allWeldedLine(cards()), 'Plus rien à souder aujourd’hui');
    expect(t.takeException(), isNull);
  });

  testWidgets('petit écran, nom long et grand texte : rien ne déborde', (t) async {
    await open(t, 'lecture', size: const Size(360, 640), name: 'Ranger le bureau et préparer les affaires de demain');
    await shot(t, 'page-petit');
    await t.tap(find.byKey(const Key('weld-big-art')));
    await settle(t);
    expect(t.takeException(), isNull);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await open(t, 'pompes', size: const Size(360, 640), scale: 1.4);
    await shot(t, 'page-grand-texte');
    expect(t.takeException(), isNull);
  });

  test('un geste ajoute un pas qui a du sens', () {
    expect([cardStep(30, 30), cardStep(30, 8), cardStep(10, 10), cardStep(8, 8), cardStep(1, 1), cardStep(20, 3)], [10, 5, 5, 1, 1, 1]);
  });

  testWidgets('une routine rattrapable : en faire plus aujourd’hui rattrape hier', (t) async {
    await open(t, 'pompes');
    final a = logic.state.activities.firstWhere((a) => a.id == 'pompes')..catchUp = true;
    broken = a.id;
    addTearDown(() => broken = null);
    final now = DateTime.now();
    logic.state.habitHits.removeWhere((h) => h.habitId == 'pompes');
    for (var i = 0; i < a.habitTarget!; i++) {
      logic.state.habitHits.add(HabitHit(id: 'av$i', habitId: 'pompes', ts: now.subtract(const Duration(days: 2))));
      logic.state.habitHits.add(HabitHit(id: 'auj$i', habitId: 'pompes', ts: now));
    }
    expect(logic.currentSeriesOf(a), 1);
    logic.onChange();
    await settle(t);
    await shot(t, 'page-rattraper');
    await t.tap(find.byKey(const Key('card-catch-up')));
    await settle(t);
    expect(logic.currentSeriesOf(a), 3);
  });
}

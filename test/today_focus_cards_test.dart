import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/sniper.dart';
import 'package:productivitwo_v1/utils/stakes.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/weld_cards.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/sniper_scope.dart';
import 'package:productivitwo_v1/widgets/today_focus_cards.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await inter.load();
  });

  final now = DateTime(2026, 12, 23, 10, 30);
  final acts = [Activity(id: 'a', domainId: 'd', name: 'Coder')];
  final sessions = [
    for (final (i, min) in const [750, 98, 347, 830, 948, 474, 430, 500, 420].indexed)
      Session(id: 's$i', activityId: 'a', startAt: DateTime(2026, 12, 14 + i, 6), endAt: DateTime(2026, 12, 14 + i, 6, min)),
  ];
  Stake timed(String name, int min) {
    final a = Activity(id: name, domainId: 'd', name: name, goalMin: 30);
    return Stake(StakeGesture(key: 'activity:$name', kind: StakeGestureKind.activity, title: name, costMin: min, activity: a),
        const [StakeGain(kind: StakeGainKind.halfDay, label: 'Montre suisse', weight: 10)]);
  }

  Future<GlobalKey> page(WidgetTester t, Widget card, {double scale = 1, Size size = const Size(390, 651)}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final shot = GlobalKey();
    final logic = AppLogic(AppState(domains: [], activities: acts, sessions: sessions, habitProgress: []), () {})
      ..metaLoaded = true
      ..dayStartMin = 300
      ..hoursRankTop = 18;
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Inter', scaffoldBackgroundColor: kBBg),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Stack(children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  card,
                  const SizedBox(height: 8),
                  const TodayFiguresCard(done: 130, left: 45, ahead: 160, actions: 4, routinesLeft: 12),
                  const SizedBox(height: 8),
                  WeekHoursHero(logic: logic, hours: weekHours(sessions: sessions, activities: acts, now: now), now: now, compact: true),
                ]),
              ),
              Positioned(
                right: 16,
                bottom: 16,
                child: SizedBox.square(
                  dimension: 76,
                  child: SniperModeTile(plan: planSniper(stakes: [timed('Lecture', 12), timed('Kingdom', 20)], budgetMin: 52), freeMin: 52, label: 'Sniper', fab: true, onTap: () {}),
                ),
              ),
            ]),
          ),
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 100));
    return shot;
  }

  Widget face() => WeldCardTile(
      faceOnly: true,
      note: '',
      cards: [WeldCard(id: 'lecture', name: 'Lecture', art: kRoutineCatalogSeed.where((c) => c.id == 'lecture').firstOrNull, run: 5, record: 5, today: false)]);

  testWidgets('la page tient sur un écran : une chose à faire, la journée, les 7 jours, le Sniper', (t) async {
    var main = 0, other = 0, next = 0;
    final shot = await page(
        t,
        NowBigCard(
          when: 'jusqu’à 11:15',
          title: 'Écrire la page de présentation',
          span: '45 min',
          detail: 'Site de Léa',
          card: face(),
          onMain: () => main++,
          onOther: () => other++,
          onNext: () => next++,
          next: (at: '14:00', title: 'Sport', min: 60),
        ));
    expect(t.takeException(), isNull);
    expect(t.getRect(find.byType(WeekHoursHero)).bottom, lessThanOrEqualTo(651));
    // Les jours s'arrêtent avant le bouton du Sniper.
    expect(t.getRect(find.byKey(const ValueKey('hero-day-6'))).right, lessThan(t.getRect(find.byType(SniperModeTile)).left));
    await t.tap(find.byKey(const ValueKey('now-round')));
    await t.tap(find.byKey(const ValueKey('now-other')));
    await t.tap(find.byKey(const ValueKey('now-next')));
    expect((main, other, next), (1, 1, 1));
    if (Platform.environment['SHOT_DIR'] case final dir?) {
      for (var i = 0; i < 5; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
        await t.pump();
      }
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/page.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
  });

  testWidgets('chrono en cours, petit écran et texte agrandi : rien ne déborde', (t) async {
    for (final w in [320.0, 390.0]) {
      await page(
          t,
          NowBigCard(running: true, when: 'depuis 10:30', title: 'Préparer la séance du mardi matin', span: 'encore 33 min', detail: 'Un projet au nom assez long', card: face(), onMain: () {}, onOther: () {}),
          scale: 1.3,
          size: Size(w, 651));
      expect(t.takeException(), isNull, reason: '$w');
      expect(find.text('EN COURS DEPUIS 10:30'), findsOneWidget);
    }
  });

  testWidgets('rien à lancer et aucune carte : « Choisir quoi faire » et « Mes cartes »', (t) async {
    var other = 0, cards = 0;
    await page(t, NowBigCard(title: 'Tout est couvert', card: WeldDoor(label: 'Mes cartes', onTap: () => cards++), onOther: () => other++));
    await t.tap(find.text('Choisir quoi faire'));
    await t.tap(find.text('Mes cartes'));
    expect((other, cards), (1, 1));
    expect(t.takeException(), isNull);
  });
}

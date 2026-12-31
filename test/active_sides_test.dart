import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/active_sides.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/active_sides_view.dart';
import 'package:productivitwo_v1/hours_rank_now.dart' show weekHoursNow;
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show WeekHoursHero, hoursKindColor, hoursKindInk, kHoursActive, kHoursFree, kHoursLeisure;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 29, 15);
  Domain d(String id, String name, int color) => Domain(id: id, name: name, colorValue: color);
  final domains = [
    d('b', 'Business', 0xFF4FA3F7),
    d('sp', 'Spiritualité', 0xFFF2B84B),
    d('m', 'Musculation', 0xFFE5604D),
    d('f', 'Finances', 0xFF3DDC84),
    d('c', 'Chill', 0xFFF08BC0),
    d('n', 'Sommeil', 0xFF5B5BD6),
  ];
  final acts = [
    Activity(id: 'kingdom', domainId: 'b', name: 'Kingdom'),
    Activity(id: 'manger', domainId: 'b', name: 'Manger'),
    Activity(id: 'prier', domainId: 'sp', name: 'Prier'),
    Activity(id: 'muscu', domainId: 'm', name: 'Muscu'),
    Activity(id: 'jeux', domainId: 'c', name: 'Jeux vidéo'),
    Activity(id: 'dodo', domainId: 'n', name: 'Sommeil'),
    Activity(id: 'sieste', domainId: 'm', name: 'Sieste'),
  ];
  Session s(String a, int day, int hour, int min) =>
      Session(id: '$a$day$hour', activityId: a, startAt: DateTime(2026, 12, day, hour), endAt: DateTime(2026, 12, day, hour).add(Duration(minutes: min)));
  List<Session> sessions() => [for (var i = 23; i < 29; i++) s('kingdom', i, 6, 290), for (var i = 23; i < 29; i++) s('prier', i, 4, 100), s('muscu', 28, 18, 90), s('manger', 28, 12, 30), s('sieste', 28, 15, 30)];

  Future<void> inter() async {
    final f = FontLoader('Inter');
    for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      f.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await f.load();
    final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }

  tearDown(() => wellActivityIds = {});

  test('rangement d\'office par nature, le choix à la main gagne, détente et nuit à part', () {
    expect(sidedDomains(domains, acts, const {}).map((x) => x.id), ['b', 'sp', 'm', 'f']);
    expect([for (final x in sidedDomains(domains, acts, const {})) isWellDomain(x, acts, natures: const {}, sides: const {})], [false, true, true, false]);
    expect(wellIdsOf(domains, acts, natures: const {}, sides: const {}), containsAll(['prier', 'muscu']));
    final sides = parseActiveSides({'b': 'well', 'sp': 'project', 'x': 'autre'});
    expect(sides, {'b': 'well', 'sp': 'project'});
    final ids = wellIdsOf(domains, acts, natures: const {}, sides: sides);
    expect(ids.contains('kingdom'), isTrue);
    expect(ids.contains('prier'), isFalse);
  });

  test('le total ne dépend pas du rangement ; repas en bien-être, sieste avec le sommeil', () {
    WeekHours h(Set<String> well) => weekHours(sessions: sessions(), activities: acts, now: now, wellIds: well);
    final a = h({'prier', 'muscu'}), b = h({'kingdom'});
    expect(a.projectMin, 1740);
    expect(a.wellMin, 600 + 90 + 30);
    expect(a.sleepMin, 30);
    expect(b.activeMin, a.activeMin);
    expect(b.wellMin, 1740 + 30);
  });

  test('chaque partie prend la couleur du domaine qui y pèse le plus', () {
    WeekHours h(List<Session> l, Map<String, int> colors) =>
        weekHours(sessions: l, activities: acts, now: now, wellIds: {'prier', 'muscu'}, leisureIds: {'jeux'}, domainColors: colors);
    final colors = {for (final x in domains) x.id: x.colorValue!};
    final a = h(sessions(), colors);
    // 600 min de Spiritualité contre 90 de Musculation ; la sieste de Musculation est tout le sommeil.
    expect(a.topDomain, {HoursKind.active: 'b', HoursKind.well: 'sp', HoursKind.sleep: 'm'});
    expect(hoursKindColor(HoursKind.active, a), const Color(0xFF4FA3F7));
    expect(hoursKindColor(HoursKind.well, a), const Color(0xFFF2B84B));
    // Plus de Musculation que de Spiritualité : la couleur suit.
    final b = h([...sessions(), for (var i = 23; i < 29; i++) s('muscu', i, 18, 120)], colors);
    expect(b.topDomain[HoursKind.well], 'm');
    // Rien de tracé, ou pas de couleur : la couleur d'origine ; le temps libre garde toujours la sienne.
    expect(hoursKindColor(HoursKind.leisure, a), kHoursLeisure);
    expect(hoursKindColor(HoursKind.active, h(sessions(), const {})), kHoursActive);
    expect(hoursKindColor(HoursKind.free, a), kHoursFree);
    // Un bleu nuit reste lisible en texte.
    expect(hoursKindInk(HoursKind.active, h(sessions(), {'b': 0xFF1A237E})).computeLuminance(), greaterThanOrEqualTo(.24));
  });

  testWidgets('la carte et la feuille des 7 jours montrent les deux côtés', (t) async {
    SharedPreferences.setMockInitialValues({});
    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) await inter();
    t.view.physicalSize = const Size(390, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final n = DateTime.now();
    final mine = [
      for (var i = 0; i < 7; i++) ...[
        Session(id: 'k$i', activityId: 'kingdom', startAt: n.subtract(Duration(hours: 24 * i + 6)), endAt: n.subtract(Duration(hours: 24 * i + 2))),
        Session(id: 'p$i', activityId: 'prier', startAt: n.subtract(Duration(hours: 24 * i + 9)), endAt: n.subtract(Duration(hours: 24 * i + 7))),
        Session(id: 'd$i', activityId: 'dodo', startAt: n.subtract(Duration(hours: 24 * i + 18)), endAt: n.subtract(Duration(hours: 24 * i + 11))),
        Session(id: 'j$i', activityId: 'jeux', startAt: n.subtract(Duration(hours: 24 * i + 10)), endAt: n.subtract(Duration(hours: 24 * i + 9))),
      ],
    ];
    final logic = AppLogic(AppState(domains: domains, activities: acts, sessions: mine, habitProgress: []), () {})..metaLoaded = true;
    logic.refreshLeisure();
    final shot = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
        home: Scaffold(body: SafeArea(child: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(12), child: WeekHoursHero(logic: logic, hours: weekHoursNow(logic, n)))))),
      ),
    ));
    await t.pump();
    Future<void> save(String name) async {
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    // La carte ne garde que les deux barres : le détail des parties est dans la feuille.
    expect(find.text('Heures actives 42 h', findRichText: true), findsOneWidget);
    expect(find.text('Sommeil et détente 56 h', findRichText: true), findsOneWidget);
    expect(find.byKey(const ValueKey('active-sides-project')), findsNothing);
    await save('carte');
    await t.tap(find.byKey(const Key('hours-tile')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    String part(String k) => t.widgetList<Text>(find.descendant(of: find.byKey(ValueKey('week-part-$k')), matching: find.byType(Text))).map((w) => w.data).join(' | ');
    expect(part('project'), 'Projets | surtout Business | 28 h');
    expect(part('sleep'), 'Sommeil | tes nuits | 49 h');
    expect(part('free'), 'Libre | pas encore tracé | 70 h');
    // L'explication attend qu'on la demande.
    expect(find.byKey(const ValueKey('week-hours-reading')), findsNothing);
    await t.ensureVisible(find.byKey(const ValueKey('week-hours-help')));
    await t.tap(find.byKey(const ValueKey('week-hours-help')));
    await t.pump();
    expect(find.byKey(const ValueKey('week-hours-reading')), findsOneWidget);
    await save('feuille');
    await t.ensureVisible(find.byKey(const ValueKey('week-hours-sort')));
    await t.tap(find.byKey(const ValueKey('week-hours-sort')));
    await t.pumpAndSettle();
    expect(find.text('Ce qui compte pour toi'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('la barre à l\'écran : 25 rangs, même échelle que le sommeil, grand texte', (t) async {
    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) await inter();
    WeekHours hours(int project, int well) =>
        WeekHours(activeMin: project + well, wellMin: well, sleepMin: 49 * 60, leisureMin: 0, prevActiveMin: 0, leavingMin: 0, dayActive: const [], days: const [], nowKind: HoursKind.free);
    final shot = GlobalKey();
    Future<void> show(double scale) => t.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
                body: SingleChildScrollView(
                    child: RepaintBoundary(
                        key: shot,
                        child: SizedBox(
                          width: 320,
                          child: Column(children: [
                            ActiveSidesBar(h: hours(1980, 1020), level: 12, best: 17, goalMin: 49 * 60),
                            RestBar(h: hours(1980, 1020)),
                            const SizedBox(height: 24),
                            ActiveSidesBar(h: hours(2790, 1410), level: 17, best: 16, goalMin: 49 * 60),
                            const SizedBox(height: 24),
                            ActiveSidesBar(h: hours(330, 240), level: 1, goalMin: 49 * 60),
                          ]),
                        )))),
          ),
        ));
    await show(1);
    expect(find.text('rang 12 / 25', findRichText: true), findsOneWidget);
    expect(find.text('rang 17 / 25', findRichText: true), findsOneWidget);
    // Une heure prend la même largeur partout : 100 h en haut, 68 h en dessous.
    final active = t.getSize(find.byKey(const ValueKey('active-sides-bar')).first).width, rest = t.getSize(find.byKey(const ValueKey('rest-bar'))).width;
    expect(rest / active, closeTo(.68, .001));
    // La coupe, au-dessus de la case du meilleur rang ; un rang battu la déplace aussitôt ; sans record, pas de coupe.
    final cups = find.byKey(const ValueKey('active-sides-best'));
    expect(cups, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      expect(t.getCenter(cups.at(i)).dx - t.getTopLeft(find.byKey(const ValueKey('active-sides-bar')).at(i)).dx, closeTo(active * 16.5 / 25, .5));
    }
    if (dir != null) {
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/record.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
    await show(1.3);
    expect(t.takeException(), isNull);
  });

  testWidgets('l\'onglet des 25 rangs : ouvert depuis le titre, sur le rang du moment, noms cachés au-delà du meilleur', (t) async {
    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) await inter();
    t.view.physicalSize = const Size(780, 1960);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final logic = AppLogic(
        AppState(domains: [], activities: acts, sessions: [
          // 44 h 20 en 7 jours : rang 11.
          for (var i = 0; i < 7; i++)
            Session(id: 'k$i', activityId: 'kingdom', startAt: DateTime.now().subtract(Duration(hours: 24 * i + 10)), endAt: DateTime.now().subtract(Duration(hours: 24 * i + 3, minutes: 40))),
        ], habitProgress: []),
        () {})
      ..metaLoaded = true
      ..hoursRankTop = 17;
    const h = WeekHours(activeMin: 44 * 60 + 10, wellMin: 0, sleepMin: 0, prevActiveMin: 0, leavingMin: 0, dayActive: [], days: []);
    final shot = GlobalKey();
    Future<void> open(double scale) async {
      await t.pumpWidget(RepaintBoundary(
          key: shot,
          child: MaterialApp(
              theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
              builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
              home: Scaffold(body: SingleChildScrollView(child: Center(child: SizedBox(width: 344, child: WeekHoursHero(logic: logic, hours: h))))))));
      await t.pump();
    }

    await open(1);
    expect(find.text('rang 11 / 25', findRichText: true), findsOneWidget);
    Future<void> save(String name) => t.runAsync(() async {
          final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
          File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
    if (dir != null) await save('carte-rang');
    await t.tap(find.byKey(const ValueKey('rank-tile-name')));
    await t.pumpAndSettle();
    String name(int l) => t.widget<Text>(find.byKey(ValueKey('rank-name-$l'))).textSpan!.toPlainText();
    // La liste s'ouvre sur le rang du moment.
    final me = t.getRect(find.byKey(const ValueKey('rank-row-11')));
    expect(me.top > 150 && me.bottom < 980, isTrue);
    // Du sommet au plancher, une ligne par rang.
    expect(name(25), '? ? ?  ★');
    expect(name(18), '? ? ?');
    expect(name(17), 'Forgeron déterminé');
    // Ni semaine ni calendrier.
    expect(find.byKey(const ValueKey('rank-week')), findsNothing);
    expect(find.byKey(const ValueKey('rank-history')), findsNothing);
    if (dir != null) await save('liste');
    expect(name(11), 'Bosseur appliqué  · toi');
    // L'autre onglet repart du haut ; revenir retrouve son rang.
    await t.tap(find.byKey(const ValueKey('week-hours-tab-week')));
    await t.pumpAndSettle();
    expect(find.text('OÙ VA TON TEMPS'), findsOneWidget);
    expect(find.byKey(const ValueKey('rank-row-11')), findsNothing);
    await t.tap(find.byKey(const ValueKey('week-hours-tab-ranks')));
    await t.pumpAndSettle();
    expect(t.getRect(find.byKey(const ValueKey('rank-row-11'))).top, closeTo(me.top, 1));
    await t.drag(find.byKey(const ValueKey('rank-row-11')), const Offset(0, 1500));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const ValueKey('rank-known'))).data, '17 rangs découverts · ton record : 68 h');
    await t.tap(find.byKey(const ValueKey('week-hours-progress')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('rank-week')), findsOneWidget);
    expect(find.byKey(const ValueKey('rank-history')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('la barre et le rangement : toucher un côté déplace les heures, pas le rang', (t) async {
    SharedPreferences.setMockInitialValues({});
    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) await inter();
    t.view.physicalSize = const Size(390, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final logic = AppLogic(AppState(domains: domains, activities: acts, sessions: sessions(), habitProgress: []), () {});
    final shot = GlobalKey();
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
      home: RepaintBoundary(key: shot, child: Scaffold(body: ActiveSidesSheet(logic: logic, scroll: ScrollController(), now: now))),
    ));
    String part(String k) => t.widget<Text>(find.byKey(ValueKey(k))).textSpan!.toPlainText();
    expect(part('active-sides-project'), 'Projets 29 h');
    expect(part('active-sides-well'), 'Bien-être 12 h');
    expect(find.text('Heures actives 41 h', findRichText: true), findsOneWidget);
    expect(find.text('Chill'), findsNothing);
    expect(t.getSize(find.byKey(const ValueKey('side-b-well'))).height, greaterThanOrEqualTo(44));
    expect(t.takeException(), isNull);
    if (dir != null) {
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/rangement.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
    await t.tap(find.byKey(const ValueKey('side-sp-project')));
    await t.pump();
    expect(logic.activeSides, {'sp': 'project'});
    expect(part('active-sides-project'), 'Projets 39 h');
    expect(part('active-sides-well'), 'Bien-être 2 h');
    expect(find.text('Heures actives 41 h', findRichText: true), findsOneWidget);
  });

  testWidgets('le reflet : seule la barre du chrono en cours bouge, rien sans chrono ni animations coupées', (t) async {
    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) await inter();
    WeekHours hours(HoursKind now) =>
        WeekHours(activeMin: 42 * 60, wellMin: 14 * 60, sleepMin: 49 * 60, leisureMin: 7 * 60, prevActiveMin: 0, leavingMin: 0, dayActive: const [], days: const [], nowKind: now);
    final shot = GlobalKey();
    Future<void> show(HoursKind now, {bool still = false}) => t.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: Scaffold(
                body: Center(
                    child: RepaintBoundary(
                        key: shot,
                        child: SizedBox(width: 340, child: Column(mainAxisSize: MainAxisSize.min, children: [ActiveSidesBar(h: hours(now), level: 10), RestBar(h: hours(now))]))))),
          ),
        ));
    dynamic painter(String key) => t.widget<CustomPaint>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(CustomPaint))).painter;
    await show(HoursKind.free);
    await t.pump();
    expect(t.binding.hasScheduledFrame, isFalse);
    expect([painter('active-sides-bar').t, painter('rest-bar').t], [null, null]);

    await show(HoursKind.active);
    await t.pump(const Duration(milliseconds: 700));
    expect(t.binding.hasScheduledFrame, isTrue);
    expect(painter('active-sides-bar').t.value, greaterThan(0));
    expect(painter('rest-bar').t, isNull);
    if (dir != null) {
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/reflet.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    // Du projet au sommeil : l'autre barre prend le relais.
    await show(HoursKind.sleep);
    await t.pump(const Duration(milliseconds: 300));
    expect(painter('active-sides-bar').t, isNull);
    expect(painter('rest-bar').t, isNotNull);

    // Animations coupées sur l'appareil : la partie est plus claire, rien ne tourne.
    await show(HoursKind.well, still: true);
    await t.pump();
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(painter('active-sides-bar').t, isNull);
    expect(painter('active-sides-bar').running, HoursKind.well);

    // Le chrono s'arrête : plus rien ne bouge.
    await show(HoursKind.active);
    await show(HoursKind.free);
    await t.pump();
    expect(t.binding.hasScheduledFrame, isFalse);
  });
}

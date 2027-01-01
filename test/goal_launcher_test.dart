import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/active_sides.dart';
import 'package:productivitwo_v1/utils/leisure.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart' show rankLevelOf;
import 'package:productivitwo_v1/utils/rank_plan.dart' show DayRule;
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/week_priority.dart';
import 'package:productivitwo_v1/widgets/activity_launcher_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final old = DateTime.now().subtract(const Duration(days: 60));
  Activity act(String id, String name, String d, int goal) =>
      Activity(id: id, name: name, domainId: d, goalMin: goal, createdAt: old);
  final domains = [
    Domain(id: 'biz', name: 'Business', colorValue: 0xFF38C172),
    Domain(id: 'mind', name: 'Mindset', colorValue: 0xFF9B7BE8),
    Domain(id: 'chill', name: 'Chill', colorValue: 0xFFF08BC0),
  ];
  final acts = [
    act('kingdom', 'Kingdom', 'biz', 60),
    act('compta', 'Comptabilité', 'biz', 20),
    act('cours', 'Interventions', 'biz', 0),
    act('veille', 'Prospection', 'biz', 0),
    act('lire', 'Lecture', 'mind', 30),
    act('manger', 'Manger', 'mind', 30),
    act('jeux', 'Jeux vidéo', 'chill', 0),
  ];
  final hours = WeekHours(
      activeMin: 2586, wellMin: 569, sleepMin: 3078, leisureMin: 108, prevActiveMin: 0, leavingMin: 0, dayActive: const [], days: const []);

  AppLogic logicOf() {
    final n = DateTime.now();
    final logic = AppLogic(
        AppState(domains: domains, activities: acts, habitProgress: [], sessions: [
          Session(id: 's1', activityId: 'cours', startAt: n.subtract(const Duration(days: 3, hours: 3)), endAt: n.subtract(const Duration(days: 3))),
          Session(id: 's2', activityId: 'veille', startAt: n.subtract(const Duration(days: 3, hours: 5)), endAt: n.subtract(const Duration(days: 3, hours: 4))),
          Session(id: 's3', activityId: 'kingdom', startAt: n.subtract(const Duration(days: 2, hours: 3)), endAt: n.subtract(const Duration(days: 2))),
        ]),
        () {})
      ..metaLoaded = true;
    leisureActivityIds = {'jeux'};
    wellActivityIds = {'lire', 'manger'};
    return logic;
  }

  tearDown(() {
    leisureActivityIds = const {};
    wellActivityIds = const {};
  });

  List<String> ids(AppLogic l, HoursKind k, {Map<String, String> startOf = const {}, String? running}) =>
      [for (final r in goalRows(launcherRows(l, DateTime.now()), WeekPriority(k, 60), watch: const {}, startOf: startOf, monthMin: const {'cours': 180, 'veille': 60}, runningId: running)) r.a.id];

  test('projets et bien-être pour des heures actives, sinon le seul côté de l\'objectif, sans les besoins de base', () {
    final l = logicOf();
    expect(ids(l, HoursKind.active).toSet(), {'kingdom', 'compta', 'cours', 'veille', 'lire'});
    expect(ids(l, HoursKind.well), ['lire']);
    expect(ids(l, HoursKind.leisure), ['jeux']);
  });

  test('au programme d\'abord, puis les plus chronométrées ; jamais celle qui tourne', () {
    final l = logicOf();
    expect(ids(l, HoursKind.active, startOf: {'compta': '18:00'}).take(3), ['compta', 'cours', 'veille']);
    expect(ids(l, HoursKind.active, running: 'cours'), isNot(contains('cours')));
  });

  testWidgets('la feuille de l\'objectif : ses activités, ▶ lance, « Toutes les activités »', (t) async {
    SharedPreferences.setMockInitialValues({});
    final dir = Platform.environment['SHOT_DIR'];
    Future<void> load(String n, List<String> files) async {
      final f = FontLoader(n);
      for (final x in files) {
        f.addFont(Future.value(ByteData.sublistView(File(x).readAsBytesSync())));
      }
      await f.load();
    }

    // La vraie police : celle des tests, bien plus large, fait déborder la bascule « Focus | Tout ».
    await load('Inter', [for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) 'assets/fonts/Inter-$w.ttf']);
    if (dir != null) {
      await load('MaterialIcons', ['${Platform.environment['FLUTTER_ROOT'] ?? '/opt/fl/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    }
    t.view.physicalSize = const Size(780, 1240);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final started = <String>[];
    final shot = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ActivityLauncher(
              logic: logicOf(),
              goal: (hours: hours, priority: weekPriority(hours, day: DayRule(today: DateTime(2026, 12, 31), past: [hours.activeMin, hours.activeMin], done: 0, leftMin: 900, level: rankLevelOf(hours.activeMin)), nightTargetMin: 450)),
              onStart: (a) => started.add(a.id),
              onStartTimed: (_, __) {},
              onDeepWork: (_) {},
              onOpenFiche: (_) async {},
              onStop: () async {},
              onNew: () {},
            ),
          ),
        ),
      ),
    ));
    await t.pump();
    expect(find.text('Objectif : 8 h 12 actives'), findsOneWidget);
    expect(find.text('Kingdom'), findsOneWidget);
    expect(find.text('Lecture'), findsOneWidget);
    expect(find.text('Jeux vidéo'), findsNothing);
    if (dir != null) {
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/objectif-activites.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await t.tap(find.descendant(of: find.byKey(const ValueKey('goal-row-kingdom')), matching: find.byIcon(Icons.play_arrow_rounded)));
    expect(started, ['kingdom']);
    await t.tap(find.byKey(const ValueKey('goal-all')));
    await t.pump();
    expect(find.text('Lecture'), findsOneWidget);
    expect(find.text('Chercher une activité…'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('appui long : cachée jusqu\'à lundi, gelée d\'autant, puis remise', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1000, 1800);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final logic = logicOf()..dayStartMin = 0;
    final shot = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
        key: shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
          home: Scaffold(
            body: ActivityLauncher(
              logic: logic,
              goal: (hours: hours, priority: weekPriority(hours, day: DayRule(today: DateTime(2026, 12, 31), past: [hours.activeMin, hours.activeMin], done: 0, leftMin: 900, level: rankLevelOf(hours.activeMin)), nightTargetMin: 450)),
              onStart: (_) {},
              onStartTimed: (_, __) {},
              onDeepWork: (_) {},
              onOpenFiche: (_) async {},
              onStop: () async {},
              onNew: () {},
            ),
          ),
        )));
    await t.pump();
    Future<void> snap(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    final now = logic.livedToday;
    final monday = DateTime(now.year, now.month, now.day + 8 - now.weekday);
    await t.longPress(find.text('Interventions'));
    await t.pumpAndSettle();
    await snap('cacher-choix');
    await t.tap(find.text(now.weekday == DateTime.sunday ? 'Demain' : 'Lundi ${monday.day}'));
    await t.pumpAndSettle();
    await snap('cacher-fait');
    expect(find.text('Interventions'), findsNothing);
    expect(find.text('Interventions revient ${backDayLabel(monday)}.'), findsOneWidget);
    expect(logic.isActivitySnoozed('cours', monday.subtract(const Duration(minutes: 1))), isTrue);
    expect(logic.isActivitySnoozed('cours', monday), isFalse);
    expect(logic.freezeOf('cours'), isNotNull);

    await t.tap(find.byKey(const ValueKey('goal-all')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const ValueKey('launcher-hidden')), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const ValueKey('launcher-hidden')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const ValueKey('launcher-show-cours')), 200, scrollable: find.byType(Scrollable).first);
    await snap('cacher-liste');
    await t.tap(find.byKey(const ValueKey('launcher-show-cours')));
    await t.pumpAndSettle();
    expect(logic.isActivitySnoozed('cours', DateTime.now()), isFalse);
    expect(logic.freezeOf('cours'), isNull);
    expect(t.takeException(), isNull);
  });
}

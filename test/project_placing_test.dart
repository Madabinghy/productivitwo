import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/utils/lived_day.dart' show ymdDashOf;
import 'package:productivitwo_v1/utils/project_placing.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart' show DayWindow;
import 'package:productivitwo_v1/widgets/goals_view.dart';
import 'package:productivitwo_v1/widgets/project_placing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

final monday = DateTime(2027, 1, 4);
DateTime plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
ScheduleBlock block(String id, String at, int dur, {String? project, String status = 'pending', String? gcal, String? task}) =>
    ScheduleBlock(id: id, startTime: at, durationMin: dur, title: id, projectId: project, taskId: task, status: status, gcalEventId: gcal);
Project proj(String id, {String? activity}) => Project(
    id: id,
    title: id,
    domainId: 'd',
    createdBy: 'test',
    startDate: DateTime(2026, 12, 1),
    linkedActivityId: activity,
    tasks: [
      ProjectTask(id: 't', title: 't', startDate: DateTime(2026, 12, 1), actions: [TaskAction(id: 'a', title: 'Écrire la fiche', estimatedMin: 10)])
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await inter.load();
    final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  });

  test('le prochain bloc du projet, et comment il se lit', () {
    final days = {
      monday: [block('fini', '08:00', 30, project: 'p'), block('fait', '09:00', 30, project: 'p', status: 'done'), block('autre', '11:00', 30, project: 'q')],
      plus(monday, 1): [block('b', '14:00', 60, project: 'p'), block('a', '10:30', 45, project: 'p')],
    };
    final at = nextPlaced('p', days, monday, 600)!;
    expect(at.block.id, 'a');
    expect(placedLabel(at, monday, 600), 'Demain à 10:30 · 45 min');
    expect(doneOn('p', days[monday]!), isTrue);
    expect(nextPlaced('x', days, monday, 600), isNull);
    String say(int n) => placedLabel(PlacedBlock(plus(monday, n), block('a', '10:30', 45)), monday, 600);
    expect(say(0), 'À 10:30 · 45 min');
    expect(say(3), 'Jeudi à 10:30 · 45 min');
    expect(say(8), 'Le 12 janvier à 10:30 · 45 min');
    expect(placedLabel(PlacedBlock(monday, block('a', '10:30', 45)), monday, 640), 'En ce moment · jusqu\'à 11:15');
  });

  test('un rendez-vous, une séance ou un bloc commencé ne se change pas d\'ici', () {
    final p = proj('p')..tasks.add(ProjectTask(id: 's', title: '🎯 Séance', startDate: monday, endDate: monday, isMilestone: true));
    bool can(ScheduleBlock b, [int now = 0]) => canReplace(PlacedBlock(monday, b), p, monday, now);
    expect(can(block('a', '10:00', 30)), isTrue);
    expect(can(block('a', '10:00', 30), 610), isFalse);
    expect(can(block('a', '10:00', 30, gcal: 'g')), isFalse);
    expect(can(block('a', '10:00', 30, project: 'p', task: 's')), isFalse);
  });

  test('le premier trou : pas avant maintenant, la journée active d\'abord', () {
    const w = DayWindow(480, 1320);
    final blocks = [block('a', '10:00', 30), block('b', '12:00', 60)];
    List<(int, int)> gaps(int from, {String? moving}) => [for (final g in placingGaps(blocks, w, fromMin: from, moving: moving)) (g.startMin, g.endMin)];
    expect(gaps(0), [(300, 600), (630, 720), (780, 1440)]);
    expect(gaps(0, moving: 'a'), [(300, 720), (780, 1440)]);
    expect(gaps(604), [(630, 720), (780, 1440)]);
    expect(gaps(1441), isEmpty);
    expect(firstStart(placingGaps(blocks, w, fromMin: 604), 120, w), 780);
    expect(firstStart(placingGaps(blocks, w, fromMin: 1310), 45, w), 1320);
    expect(firstStart(placingGaps(blocks, w, fromMin: 1420), 45, w), isNull);
    // Journée vide qui commence à 4 h 30 : 9 h, pas 4 h 30 ; plus tôt seulement si la suite est pleine.
    const tot = DayWindow(270, 1320);
    expect(firstStart(placingGaps(const [], tot), 45, tot), 540);
    expect(firstStart(placingGaps([block('x', '08:30', 900)], tot), 45, tot), 465);
    // L'heure voulue est prise : la plus proche.
    expect(nearestStart(placingGaps(blocks, w), 45, 610), 630);
    expect(nearestStart(placingGaps(blocks, w), 45, 1000), 1000);
  });

  test('le bloc porte l\'activité de temps du projet, la copie garde tout', () {
    final acts = [Activity(id: 'code', domainId: 'd', name: 'Code')];
    expect(projectBlock(proj('p', activity: 'code'), 630, 45, acts).activityId, 'code');
    expect(projectBlock(proj('p', activity: 'parti'), 630, 45, acts).activityId, isNull);
    final c = movedCopy(block('a', '10:00', 30, project: 'p', task: 't')..timeBlock = 'deep', 840, 60);
    expect((c.id == 'a', c.startTime, c.durationMin, c.projectId, c.taskId, c.timeBlock), (false, '14:00', 60, 'p', 't', 'deep'));
  });

  Future<void> capture(WidgetTester t, GlobalKey key, String name) async {
    final dir = Platform.environment['SHOT_DIR'];
    if (dir == null) return;
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final b = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
    });
  }

  testWidgets('dans l\'onglet : placer demain, changer d\'heure, passer à un autre jour, annuler', (t) async {
    t.view.physicalSize = const Size(750, 1624);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    UiSounds.debugOnPlay = (_) {};
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final key = GlobalKey();
    final state = AppState(habitProgress: [], activities: [], sessions: [], domains: [Domain(id: 'd', name: 'Travail', colorValue: 0xFF5BC98C)]);
    late StateSetter set;
    final logic = AppLogic(state, () {});
    final today = logic.livedToday;
    final tomorrow = plus(today, 1), later = plus(today, 2);
    final log = <String>[];
    final store = {
      ymdDashOf(tomorrow): [block('Louange', '08:00', 30), block('Manger', '12:00', 60), block('Sport', '16:00', 60)],
    };
    final io = PlacingIo(
      range: (_, __) async => [for (final e in store.entries) DailySchedule(date: e.key, generatedBy: 'user', blocks: e.value)],
      day: (ymd) => Stream.value(DailySchedule(date: ymd, generatedBy: 'user', blocks: [...?store[ymd]])),
      window: () async => const DayWindow(480, 1320),
      add: (ymd, b) async {
        (store[ymd] ??= []).add(b);
        log.add('ajoute $ymd ${b.startTime} ${b.durationMin} ${b.projectId}');
      },
      retime: (ymd, id, s, d) async {
        store[ymd] = [for (final b in store[ymd]!) b.id == id ? ScheduleBlock.from({...b.toJson(), 'startTime': s, 'durationMin': d}) : b];
        log.add('déplace $ymd $s $d');
      },
      status: (ymd, id, st, {bool moved = false}) async => log.add('$st $ymd${moved ? ' déplacé' : ''}'),
    );
    await t.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: const Locale('fr'),
            supportedLocales: const [Locale('fr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: ThemeData(
                useMaterial3: true,
                fontFamily: 'Inter',
                scaffoldBackgroundColor: const Color(0xFF0E1512),
                colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5BC98C), brightness: Brightness.dark, primary: const Color(0xFF5BC98C))),
            home: StatefulBuilder(builder: (_, x) {
              set = x;
              return GoalsView(preview: [proj('Publier mon app')], placingIo: io, domains: state.domains, logic: logic);
            }))));
    await t.pumpAndSettle();
    expect(find.text('Pas encore placé'), findsOneWidget);
    await capture(t, key, 'placer-1');

    final line = find.byKey(const ValueKey('project-placing')), go = find.byKey(const ValueKey('placing-go'));
    await t.tap(line);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('placing-day-Demain')));
    await t.pumpAndSettle();
    expect(find.text('Placer demain à 09:00'), findsOneWidget);
    await capture(t, key, 'placer-2');
    // Glisser le bloc : 46 px par heure. Deux heures et demie plus bas, c'est dans « Manger » : juste avant ou après.
    final bloc = find.byKey(const ValueKey('placing-block'));
    Future<void> drag(double hours) async {
      final g = await t.startGesture(t.getCenter(bloc));
      await g.moveBy(const Offset(0, 20));
      for (var i = 0; i < 8; i++) {
        await g.moveBy(Offset(0, hours * 46 / 8));
      }
      await g.up();
      await t.pumpAndSettle();
    }

    await drag(1);
    expect(find.text('Placer demain à 10:00'), findsOneWidget);
    await drag(1.5);
    expect(find.text('Placer demain à 11:15'), findsOneWidget);
    // Toucher une heure libre.
    await t.tapAt(t.getTopLeft(bloc) + const Offset(40, 46 * 2 + 4));
    await t.pumpAndSettle();
    expect(find.text('Placer demain à 13:15'), findsOneWidget);
    // Choisir l'heure directement : 12:20 est pris.
    Future<void> type(String h, String m) async {
      await t.tap(find.byKey(const ValueKey('placing-time')));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.keyboard_outlined));
      await t.pumpAndSettle();
      final f = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
      await t.enterText(f.first, h);
      await t.enterText(f.last, m);
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
    }

    await type('12', '20');
    expect(find.text('12:20 n\'est pas libre : 13:00 est au plus près.'), findsOneWidget);
    await type('13', '15');
    expect(find.text('13:15 → 14:00'), findsOneWidget);
    await capture(t, key, 'placer-2b');
    await t.tap(go);
    await t.pumpAndSettle();
    expect(find.text('Demain à 13:15 · 45 min'), findsOneWidget);
    await t.pump(const Duration(seconds: 7));
    await t.pumpAndSettle();
    await capture(t, key, 'placer-3');

    // Même jour : il change d'heure. L'heure tenue reste proposée, la durée change.
    await t.tap(line);
    await t.pumpAndSettle();
    expect(find.text('Placer demain à 13:15'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('placing-dur-60')));
    await t.pumpAndSettle();
    await t.tap(go);
    await t.pumpAndSettle();
    expect(find.text('Demain à 13:15 · 1 h'), findsOneWidget);
    await t.pump(const Duration(seconds: 7));
    await t.pumpAndSettle();

    // Un autre jour, puis « Annuler » : il revient.
    await t.tap(line);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('placing-other')));
    await t.pumpAndSettle();
    if (later.month != tomorrow.month) {
      await t.tap(find.byTooltip('Mois suivant'));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('${later.day}').last);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(go);
    await t.pumpAndSettle();
    expect(find.textContaining('Demain à'), findsNothing);
    await t.tap(find.text('Annuler'));
    await t.pumpAndSettle();
    expect(find.text('Demain à 13:15 · 1 h'), findsOneWidget);
    final y1 = ymdDashOf(tomorrow), y2 = ymdDashOf(later);
    expect(log, [
      'ajoute $y1 13:15 45 Publier mon app',
      'déplace $y1 13:15 60',
      'ajoute $y2 09:00 60 Publier mon app',
      'skipped $y1 déplacé',
      'deleted $y2',
      'pending $y1',
    ]);
    set(() {});
    await t.pump(const Duration(seconds: 7));
    await t.pumpAndSettle();
    UiSounds.debugOnPlay = null;
    expect(t.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}

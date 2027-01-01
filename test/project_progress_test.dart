import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/actions_logic.dart' show kFlowTaskId;
import 'package:productivitwo_v1/utils/progress_bricks.dart';
import 'package:productivitwo_v1/utils/project_progress.dart';
import 'package:productivitwo_v1/widgets/project_progress_view.dart';

TaskAction act(String t, {DateTime? at}) => TaskAction(id: t, title: t, done: at != null, doneAt: at);
ProjectTask task(String id, String title, List<TaskAction> a, {String status = 'todo'}) => ProjectTask(
    id: id, title: title, status: status, startDate: DateTime(2026, 12, 1), endDate: DateTime(2027, 2, 1), actions: a);
Project proj(String id, String title, List<ProjectTask> t) =>
    Project(id: id, title: title, domainId: 'd', createdBy: 'test', startDate: DateTime(2026, 12, 1), tasks: t);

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
  final now = DateTime(2027, 1, 1, 15);

  test('le mur suit la journée vécue ; les actions d\'activité comptent, pas les anciennes', () {
    final p = proj('p', 'P', [
      task('t', 'T', [act('nuit', at: DateTime(2027, 1, 1, 2)), act('midi', at: DateTime(2027, 1, 1, 12)), act('vieux', at: DateTime(2026, 12, 20)), act('reste')]),
    ]);
    final owner = Activity(id: 'a', domainId: 'd', name: 'Lire', ownActions: [act('libre', at: DateTime(2026, 12, 26, 9))]);
    final wall = weekWall([p], [owner], now, dayStartMin: 300);
    expect(wall.length, 7);
    expect(wall.last.items.map((x) => x.action.id), ['midi']);
    expect(wall[5].items.map((x) => x.action.id), ['nuit']);
    expect(wall.first.items.single.owner, owner);
    expect(doneByProject(wall), {'p': 2});
  });

  test('une tâche se finit avec sa dernière action, jamais « Au fil de l\'eau » ni une séance', () {
    final d = DateTime(2027, 1, 1, 10);
    final t = task('t', '📝 Préparer le cours', [act('a', at: d), act('b', at: d)]);
    final p = proj('p', 'P', [t, task('u', 'Autre', [act('c')])]);
    expect(fullyTickedTasks(p), [t]);
    expect(isFullyTicked(task(kFlowTaskId, 'Au fil de l\'eau', [act('a', at: d)])), isFalse);
    expect(isFullyTicked(task('s', '🎯 Séance', [act('a', at: d)])), isFalse);
    expect(isFullyTicked(task('v', 'Vide', [])), isFalse);
    t.status = 'done';
    expect(advanceLine(t.actions.first, project: p, task: t, finished: true), 'Tâche finie : Préparer le cours · 1 / 2');
    expect(advanceLine(act('x', at: d)), '« x » faite');
    expect(advanceLine(t.actions.first, project: p, task: p.tasks.last), 'Fait · encore 1 dans « Autre »');
  });

  test('l\'état dit d\'abord ce qui avance', () {
    expect(projectStateChip(doneThisWeek: 3, planDelta: -2).label, '+3 en 7 jours');
    expect(projectStateChip(doneThisWeek: 0, planDelta: -2), (label: '2 à rattraper', good: false, late: true));
    expect(projectStateChip(doneThisWeek: 0, planDelta: 0).label, 'à jour');
  });

  testWidgets('la brique gagnée tombe, la carte et la liste sur un petit écran', (t) async {
    t.view.physicalSize = const Size(640, 1400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final shot = GlobalKey();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final real = DateTime.now();
    final days = [2, 0, 3, 1, 4, 2];
    final site = task('m', 'Mettre le site en ligne', [
      for (var i = 0; i < days.length; i++)
        for (var k = 0; k < days[i]; k++) act('a$i$k', at: real.subtract(Duration(days: 6 - i, milliseconds: k))),
      act('Écrire le premier article du site'),
    ]);
    final p = proj('p', 'Site', [site]);
    final garden = Activity(id: 'j', domainId: 'e', name: 'Jardin', ownActions: [for (final i in [1, 3, 4, 6]) act('j$i', at: real.subtract(Duration(days: i)))]);
    var opened = 0, started = 0;
    late StateSetter set;
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Inter'),
      home: Scaffold(
        body: RepaintBoundary(
          key: shot,
          child: ColoredBox(
            color: const Color(0xFF0E1512),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(builder: (ctx, s) {
                set = s;
                final wall = weekWall([p], [garden], real, dayStartMin: 0);
                const domains = [(0xFF5BC98C, 'd'), (0xFFF0B35C, 'e')];
                return Column(mainAxisSize: MainAxisSize.min, children: [
                  WeekWallCard(wall: wall, domains: [for (final d in domains) Domain(id: d.$2, name: d.$2, colorValue: d.$1)], onTap: () => opened++),
                  const SizedBox(height: 10),
                  LeadActionCard(title: 'Écrire le premier article du site', sub: 'Site › Mettre le site en ligne', onStart: () => started++, onDone: () {}),
                  const SizedBox(height: 16),
                  LiveBricks(row: taskBricks(site, real)),
                ]);
              }),
            ),
          ),
        ),
      ),
    ));
    Future<void> capture(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    expect(find.text('16'), findsOneWidget);
    expect(t.hasRunningAnimations, isFalse);
    set(() {
      site.actions.last
        ..done = true
        ..doneAt = real;
    });
    await t.pump();
    expect(t.hasRunningAnimations, isTrue);
    await t.pump(const Duration(milliseconds: 480));
    await capture('brique');
    await t.pumpAndSettle();
    expect(find.text('17'), findsOneWidget);
    expect(find.text('+1 aujourd\'hui'), findsOneWidget);
    await capture('mur');
    await t.tap(find.byKey(const ValueKey('week-wall')));
    await t.tap(find.byKey(const ValueKey('lead-start')));
    expect((opened, started), (1, 1));
    expect(t.takeException(), isNull);

    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Inter'), home: Scaffold(body: WeekDoneList(wall: weekWall([p], [garden], real, dayStartMin: 0), domains: const []))));
    expect(find.text('Écrire le premier article du site'), findsOneWidget);
    expect(t.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}

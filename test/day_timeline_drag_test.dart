import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart';
import 'package:productivitwo_v1/widgets/block_tray.dart';
import 'package:productivitwo_v1/widgets/day_timeline_view.dart';

/// La journée se manipule au doigt : poser, déplacer, pousser, étirer, enlever.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final files = Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf')).toList();
    final inter = FontLoader('Inter');
    for (final f in files) {
      inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await inter.load();
  });

  const day = '2026-12-22';
  final shot = GlobalKey();
  late List<ScheduleBlock> doc;
  late StreamController<DailySchedule?> stream;
  late List<String> log;
  late List<UiSound> sounds;
  late Map<String, String> memory;
  late BlockTrayController tray;

  ScheduleBlock b(String id, String at, int min, {String? gcal, String? activityId, String? time}) =>
      ScheduleBlock(id: id, startTime: at, durationMin: min, title: id, category: 'personal', activityId: activityId, timeBlock: time)..gcalEventId = gcal;
  String times() => (doc.where((x) => x.status == 'pending').toList()..sort((a, b) => a.startTime.compareTo(b.startTime)))
      .map((x) => '${x.title} ${x.startTime} ${x.durationMin}')
      .join(' · ');
  void emit() => stream.add(DailySchedule.from(DailySchedule(date: day, generatedBy: 'user', blocks: doc).toJson()));

  Future<void> pump(WidgetTester t, List<ScheduleBlock> blocks, {DateTime? now}) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    doc = blocks;
    log = [];
    sounds = [];
    memory = {};
    UiSounds.debugOnPlay = sounds.add;
    addTearDown(() => UiSounds.debugOnPlay = null);
    stream = StreamController<DailySchedule?>();
    tray = BlockTrayController();
    addTearDown(tray.dispose);
    final at = now ?? DateTime(2026, 12, 21, 19);
    final logic = AppLogic(
        AppState(domains: [Domain(id: 'd', name: 'Business', colorValue: 0xFF4FC3F7), Domain(id: 's', name: 'Santé', colorValue: 0xFF81C784)], activities: [
          Activity(id: 'k', domainId: 'd', name: 'Kingdom', createdAt: DateTime(2026, 9))..goalMin = 60,
          Activity(id: 'g', domainId: 'd', name: 'Lecture', createdAt: DateTime(2026, 9))..goalMin = 20,
          Activity(id: 'm', domainId: 's', name: 'Marche', createdAt: DateTime(2026, 9)),
          Activity(id: 'c', domainId: 's', name: 'Cuisiner', createdAt: DateTime(2026, 9)),
        ], sessions: [], habitProgress: []),
        () {});
    final io = DayTimelineIo(
      stream: (_) => stream.stream,
      now: () => at,
      window: () async => const DayWindow(8 * 60, 22 * 60),
      templates: () async => [],
      place: (y, moves, {add}) async {
        log.add('place');
        for (final x in doc) {
          final m = moves[x.id];
          if (m != null) {
            x.startTime = m.$1;
            x.durationMin = m.$2;
          }
        }
        if (add != null) doc.add(add);
        emit();
      },
      setStatus: (y, id, s) async {
        log.add('$id $s');
        doc.firstWhere((x) => x.id == id).status = s;
        emit();
      },
      link: (y, x) async {
        log.add('link ${x.id} ${x.activityId}');
        doc[doc.indexWhere((d) => d.id == x.id)] = x;
        if (x.gcalEventId != null && x.activityId != null) memory[x.title.toLowerCase()] = x.activityId!;
        emit();
      },
      forget: (title) async => memory.remove(title.toLowerCase()),
    );
    emit();
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Inter'),
        home: Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: DayTimelineView(date: day, logic: logic, tray: tray, io: io),
                ),
              ),
              BlockTray(controller: tray, logic: logic, date: day, now: at),
            ]),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
  }

  Finder block(String id) => find.byKey(ValueKey('tl-block-$id'));
  Future<void> capture(WidgetTester t, String name) async {
    final dir = Platform.environment['SHOT_DIR'];
    if (dir == null) return;
    await t.runAsync(() async {
      final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<TestGesture> hold(WidgetTester t, Offset at) async {
    final g = await t.startGesture(at);
    await t.pump(const Duration(milliseconds: 250));
    return g;
  }

  // 100 px = une heure.
  List<ScheduleBlock> sample() => [b('Deep', '09:00', 90, time: 'deep'), b('Repas', '11:00', 60, activityId: 'g'), b('Dentiste', '13:00', 60, gcal: 'x'), b('Sport', '15:00', 60)];

  testWidgets('maintenir puis glisser déplace, les autres se poussent, « Annuler » remet tout', (t) async {
    await pump(t, sample());
    await capture(t, 'repos');
    final g = await hold(t, t.getCenter(block('Deep')));
    await g.moveBy(const Offset(0, 60));
    await t.pump();
    await g.moveBy(const Offset(0, 40));
    await t.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate, const Duration(milliseconds: 600)).catchError((_) => 0);
    expect(find.text('10:00 → 11:30'), findsOneWidget);
    expect(find.text('Lâche ici pour l\'enlever'), findsOneWidget);
    await capture(t, 'tenu');
    await g.up();
    await t.pumpAndSettle();
    expect(times(), 'Deep 10:00 90 · Repas 11:30 60 · Dentiste 13:00 60 · Sport 15:00 60');
    expect(find.text('Repas passe à 11:30'), findsOneWidget);
    expect(sounds.last, UiSound.blockDrop);
    expect(sounds, contains(UiSound.blockTick));
    await t.tap(find.byKey(const ValueKey('tray-undo')));
    await t.pumpAndSettle();
    expect(times(), 'Deep 09:00 90 · Repas 11:00 60 · Dentiste 13:00 60 · Sport 15:00 60');
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('tirer le bord bas étire ; le rendez-vous est contourné', (t) async {
    await pump(t, sample());
    final grip = t.getCenter(find.byKey(const ValueKey('tl-grip-Repas')));
    final g = await t.startGesture(grip);
    await g.moveBy(const Offset(0, 30));
    await g.moveBy(const Offset(0, 70));
    await t.pump(const Duration(milliseconds: 200));
    await g.up();
    await t.pumpAndSettle();
    expect(times(), 'Deep 09:00 90 · Repas 11:00 120 · Dentiste 13:00 60 · Sport 15:00 60');
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('un rendez-vous secoue et ne bouge pas ; un bloc touché ouvre ses gestes', (t) async {
    await pump(t, sample());
    await t.ensureVisible(block('Dentiste'));
    await t.pumpAndSettle();
    final g = await hold(t, t.getCenter(block('Dentiste')));
    await g.moveBy(const Offset(0, 80));
    await g.up();
    await t.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.textContaining('Un rendez-vous ne bouge pas'), findsOneWidget);
    await t.ensureVisible(block('Deep'));
    await t.pumpAndSettle();
    await t.tap(block('Deep'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Retirer'), findsWidgets);
    expect(log, isEmpty);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('ramener un bloc en bas l’enlève, « Annuler » le rend', (t) async {
    await pump(t, sample());
    final from = t.getCenter(block('Deep'));
    final g = await hold(t, from);
    final to = t.getCenter(find.byType(BlockTray));
    await g.moveTo(Offset(from.dx, from.dy + 60));
    await g.moveTo(to);
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('Lâche pour l\'enlever'), findsOneWidget);
    await capture(t, 'enlever');
    await g.up();
    await t.pumpAndSettle();
    expect(log, ['Deep deleted']);
    expect(block('Deep'), findsNothing);
    await t.tap(find.byKey(const ValueKey('tray-undo')));
    await t.pumpAndSettle();
    expect(times(), startsWith('Deep 09:00 90'));
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('une carte se glisse vers la journée, ou se touche pour le premier trou', (t) async {
    await pump(t, sample());
    final card = find.byKey(const ValueKey('tray-small'));
    final lane = t.getTopLeft(block('Dentiste'));
    final g = await t.startGesture(t.getCenter(card));
    await g.moveBy(const Offset(0, -30));
    await g.moveTo(Offset(200, lane.dy - 100 + 36));
    await t.pump(const Duration(milliseconds: 200));
    await capture(t, 'nouveau');
    await g.up();
    await t.pumpAndSettle();
    expect(times(), contains('Petites choses 12:00 45'));
    await t.tap(find.byKey(const ValueKey('tray-small')));
    await t.pumpAndSettle();
    expect(times(), startsWith('Petites choses 08:00 45 · Deep 09:00 90'));
    await capture(t, 'pose');
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('toucher un domaine montre toutes ses activités, à glisser aussi', (t) async {
    await pump(t, sample());
    expect(find.byKey(const ValueKey('tray-m')), findsNothing);
    await t.tap(find.byKey(const ValueKey('tray-domain-s')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('tray-m')), findsOneWidget);
    expect(find.byKey(const ValueKey('tray-c')), findsOneWidget);
    expect(find.byKey(const ValueKey('tray-deep')), findsNothing);
    await capture(t, 'domaine');
    final lane = t.getTopLeft(block('Dentiste'));
    final g = await t.startGesture(t.getCenter(find.byKey(const ValueKey('tray-m'))));
    await g.moveBy(const Offset(0, -30));
    await g.moveTo(Offset(200, lane.dy - 100 + 36));
    await t.pump(const Duration(milliseconds: 200));
    await g.up();
    await t.pumpAndSettle();
    expect(times(), contains('Marche 12:00 30'));
    expect(doc.last.activityId, 'm');
    expect(find.byKey(const ValueKey('tray-c')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tray-domain-~suggested')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('tray-deep')), findsOneWidget);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('lâché au-dessus de la réserve sans l’avoir quittée : rien', (t) async {
    await pump(t, sample());
    final g = await t.startGesture(t.getCenter(find.byKey(const ValueKey('tray-deep'))));
    await g.moveBy(const Offset(0, -20));
    await g.up();
    await t.pumpAndSettle();
    expect(log, isEmpty);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('aujourd’hui : rien ne se pose dans le passé', (t) async {
    await pump(t, sample(), now: DateTime(2026, 12, 22, 14, 5));
    await t.tap(find.byKey(const ValueKey('tray-small')));
    await t.pumpAndSettle();
    expect(times(), contains('Petites choses 14:15 45'));
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('une activité lâchée sur un rendez-vous s’y associe : ni heure ni titre ne bougent, « Annuler » la retire', (t) async {
    await pump(t, sample());
    await t.tap(find.byKey(const ValueKey('tray-domain-s')));
    await Scrollable.ensureVisible(t.element(block('Dentiste')), alignment: .5);
    await t.pumpAndSettle();
    final g = await t.startGesture(t.getCenter(find.byKey(const ValueKey('tray-m'))));
    await g.moveBy(const Offset(0, -30));
    await g.moveTo(t.getCenter(block('Dentiste')));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('Associer à « Dentiste »'), findsOneWidget);
    await capture(t, 'associer');
    await g.up();
    await t.pumpAndSettle();
    expect(log, ['link Dentiste m']);
    expect(times(), 'Deep 09:00 90 · Repas 11:00 60 · Dentiste 13:00 60 · Sport 15:00 60');
    expect(memory, {'dentiste': 'm'});
    expect(find.text('Dentiste compte pour Marche'), findsOneWidget);
    await capture(t, 'associe');
    await t.tap(find.byKey(const ValueKey('tray-undo')));
    await t.pumpAndSettle();
    expect(doc.firstWhere((x) => x.id == 'Dentiste').activityId, isNull);
    expect(memory, isEmpty);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('un Deep work ne s’associe pas à un rendez-vous, une activité sur un bloc souple le pousse', (t) async {
    await pump(t, sample());
    await Scrollable.ensureVisible(t.element(block('Dentiste')), alignment: .5);
    await t.pumpAndSettle();
    var g = await t.startGesture(t.getCenter(find.byKey(const ValueKey('tray-small'))));
    await g.moveBy(const Offset(0, -30));
    await g.moveTo(t.getCenter(block('Dentiste')));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Associer'), findsNothing);
    await g.cancel();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('tray-domain-s')));
    await t.pumpAndSettle();
    g = await t.startGesture(t.getCenter(find.byKey(const ValueKey('tray-m'))));
    await g.moveBy(const Offset(0, -30));
    await g.moveTo(t.getCenter(block('Repas')));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Associer'), findsNothing);
    await g.up();
    await t.pumpAndSettle();
    expect(log.where((l) => l.startsWith('link')), isEmpty);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('toucher un bloc : « Associer une activité », puis « Aucune activité »', (t) async {
    await pump(t, [...sample(), b('Dentiste2', '17:00', 60, gcal: 'y')..title = 'Dentiste']);
    await Scrollable.ensureVisible(t.element(block('Dentiste')), alignment: .5);
    await t.pumpAndSettle();
    await t.tap(block('Dentiste'));
    await t.pumpAndSettle();
    await capture(t, 'barre');
    await t.tap(find.text('Associer une activité'));
    await t.pumpAndSettle();
    await t.tap(find.text('Marche').last);
    await t.pumpAndSettle();
    expect(log, ['link Dentiste m', 'link Dentiste2 m']);
    expect(find.text('Dentiste compte pour Marche · et 1 autre du même nom'), findsOneWidget);
    await t.tap(block('Dentiste'));
    await t.pumpAndSettle();
    await t.tap(find.text('Activité : Marche'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aucune activité'));
    await t.pumpAndSettle();
    expect(doc.where((x) => x.title == 'Dentiste').map((x) => x.activityId), [null, null]);
    expect(memory, isEmpty);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('un bloc de temps garde son mode et prend l’activité dans son titre', (t) async {
    await pump(t, [b('Deep work', '09:00', 90, time: 'deep')]);
    await t.tap(block('Deep work'));
    await t.pumpAndSettle();
    await t.tap(find.text('Associer une activité'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kingdom').last);
    await t.pumpAndSettle();
    expect(doc.single.timeBlock, 'deep');
    expect(doc.single.activityId, 'k');
    expect(doc.single.title, 'Deep work · Kingdom');
    expect(times(), 'Deep work · Kingdom 09:00 90');
    await t.pump(const Duration(seconds: 7));
  });
}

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
import 'package:productivitwo_v1/widgets/daily_schedule_view.dart';
import 'package:productivitwo_v1/widgets/day_timeline_view.dart' show DayTimelineIo;

/// La LISTE du programme se manipule au doigt : remplir un trou, s'insérer entre deux blocs, enlever.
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

  const day = '2099-01-06';
  final shot = GlobalKey();
  late List<ScheduleBlock> doc;
  late StreamController<DailySchedule?> stream;
  late List<String> log;
  late List<UiSound> sounds;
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
    await t.pumpWidget(const SizedBox());
    doc = blocks;
    log = [];
    sounds = [];
    UiSounds.debugOnPlay = sounds.add;
    addTearDown(() => UiSounds.debugOnPlay = null);
    stream = StreamController<DailySchedule?>();
    tray = BlockTrayController();
    addTearDown(tray.dispose);
    final at = now ?? DateTime(2099, 1, 5, 19);
    final logic = AppLogic(
        AppState(domains: [Domain(id: 'd', name: 'Business', colorValue: 0xFF4FC3F7), Domain(id: 's', name: 'Santé', colorValue: 0xFF81C784)], activities: [
          Activity(id: 'k', domainId: 'd', name: 'Kingdom', createdAt: DateTime(2026, 9))..goalMin = 60,
          Activity(id: 'g', domainId: 'd', name: 'Lecture', createdAt: DateTime(2026, 9))..goalMin = 20,
          Activity(id: 'm', domainId: 's', name: 'Marche', createdAt: DateTime(2026, 9)),
          Activity(id: 'c', domainId: 's', name: 'Cuisiner', createdAt: DateTime(2026, 9)),
        ], sessions: [], habitProgress: []),
        () {});
    final io = DayTimelineIo(
      stream: (y) => y == day ? stream.stream : const Stream.empty(),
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
                  child: DailyScheduleView(date: day, logic: logic, title: '', tray: tray, io: io),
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

  Finder block(String id) => find.byKey(ValueKey(id)).first;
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

  List<ScheduleBlock> sample() => [b('Deep', '09:00', 90, time: 'deep'), b('Repas', '10:30', 60, activityId: 'g'), b('Dentiste', '13:00', 60, gcal: 'x'), b('Sport', '14:30', 60)];

  /// Une carte de la réserve : on la tire vers le haut, elle se décolle aussitôt.
  Future<TestGesture> card(WidgetTester t, String name) async {
    final f = find.descendant(of: find.byType(BlockTray), matching: find.text(name));
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    final g = await t.startGesture(t.getCenter(f));
    await g.moveBy(const Offset(0, -30));
    await t.pump();
    return g;
  }

  Future<void> to(WidgetTester t, TestGesture g, Offset at) async {
    await g.moveTo(at + const Offset(0, 12));
    await t.pump(const Duration(milliseconds: 30));
    await g.moveTo(at);
    await t.pump(const Duration(milliseconds: 200));
  }

  Future<void> done(WidgetTester t, TestGesture g) async {
    await g.up();
    await t.pumpAndSettle();
  }

  Offset low(WidgetTester t, String id) => t.getBottomLeft(block(id)) + const Offset(150, -8);
  Offset high(WidgetTester t, String id) => t.getTopLeft(block(id)) + const Offset(150, 8);

  testWidgets('une activité glissée sur un trou le remplit, raccourcie s’il le faut ; « Annuler »', (t) async {
    await pump(t, sample());
    await capture(t, 'liste_repos');
    final gap = t.getCenter(find.text('30 min libre'));
    final g = await card(t, 'Kingdom');
    await to(t, g, gap);
    expect(find.text('14:00 → 14:30 · raccourci à 30 min'), findsOneWidget);
    await capture(t, 'liste_trou');
    await done(t, g);
    expect(times(), 'Deep 09:00 90 · Repas 10:30 60 · Dentiste 13:00 60 · Kingdom 14:00 30 · Sport 14:30 60');
    expect(find.textContaining('Kingdom à 14:00 · ajusté au trou'), findsOneWidget);
    expect(sounds.last, UiSound.blockDrop);
    await t.tap(find.byKey(const ValueKey('tray-undo')));
    await t.pumpAndSettle();
    expect(times(), 'Deep 09:00 90 · Repas 10:30 60 · Dentiste 13:00 60 · Sport 14:30 60');
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('glisser un bloc derrière le suivant : ils échangent leur place, heures en direct', (t) async {
    await pump(t, sample());
    final g = await hold(t, t.getCenter(block('Deep')));
    await to(t, g, low(t, 'Repas'));
    expect(find.byKey(const ValueKey('drop-line')), findsOneWidget);
    expect(find.text('09:00 → 10:00'), findsOneWidget); // Repas remonte
    await capture(t, 'liste_insertion');
    await done(t, g);
    expect(times(), 'Repas 09:00 60 · Deep 10:00 90 · Dentiste 13:00 60 · Sport 14:30 60');
    expect(find.text('Deep à 10:00 · 1 bloc a changé d\'heure'), findsOneWidget);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('un nouveau bloc entre deux pousse la suite ; devant un rendez-vous, il prend le trou d’avant, ou rien ne bouge', (t) async {
    await pump(t, sample());
    var g = await card(t, 'Kingdom');
    await to(t, g, high(t, 'Repas'));
    await done(t, g);
    expect(times(), 'Deep 09:00 90 · Kingdom 10:30 90 · Repas 12:00 60 · Dentiste 13:00 60 · Sport 14:30 60');
    g = await hold(t, t.getCenter(block('Sport')));
    await to(t, g, high(t, 'Dentiste'));
    expect(find.text('Pas de place ici'), findsOneWidget);
    await done(t, g);
    expect(times(), endsWith('Repas 12:00 60 · Dentiste 13:00 60 · Sport 14:30 60'));
    expect(find.text('Pas de place ici : rien n\'a bougé'), findsOneWidget);
    await t.pump(const Duration(seconds: 7));
    await pump(t, sample());
    g = await hold(t, t.getCenter(block('Sport')));
    await to(t, g, high(t, 'Dentiste'));
    await done(t, g);
    expect(times(), 'Deep 09:00 90 · Repas 10:30 60 · Sport 11:30 60 · Dentiste 13:00 60');
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('un rendez-vous ne se décolle pas ; ramené en bas, un bloc s’enlève ; reposé, rien ne change', (t) async {
    await pump(t, sample());
    var g = await hold(t, t.getCenter(block('Dentiste')));
    await to(t, g, low(t, 'Sport'));
    await done(t, g);
    expect(find.textContaining('Un rendez-vous ne bouge pas'), findsOneWidget);
    g = await hold(t, t.getCenter(block('Sport')));
    await to(t, g, t.getCenter(block('Sport')) + const Offset(0, 9));
    await done(t, g);
    expect(log, isEmpty);
    g = await hold(t, t.getCenter(block('Sport')));
    await to(t, g, t.getCenter(find.byType(BlockTray)));
    await done(t, g);
    expect(log, ['Sport deleted']);
    expect(find.text('Sport : enlevé'), findsOneWidget);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('toucher ouvre le bloc, appuyer sans glisser aussi ; la coche garde son doigt', (t) async {
    await pump(t, sample());
    await t.tapAt(t.getCenter(find.text('Repas')));
    await t.pumpAndSettle();
    expect(find.text('BLOC'), findsOneWidget);
    await t.tapAt(t.getCenter(find.text('Sport')));
    await t.pumpAndSettle();
    expect(find.text('BLOC'), findsOneWidget);
    await pump(t, sample());
    final g = await hold(t, high(t, 'Deep') + const Offset(-128, 30));
    await to(t, g, low(t, 'Repas'));
    expect(find.byKey(const ValueKey('drop-line')), findsNothing);
    await done(t, g);
    expect(log, isEmpty);
  });

  testWidgets('journée vide : lâcher n’importe où pose au premier trou, toucher une carte aussi', (t) async {
    await pump(t, []);
    final g = await card(t, 'Kingdom');
    await to(t, g, const Offset(200, 120));
    await done(t, g);
    expect(times(), 'Kingdom 08:00 90');
    await t.tap(find.descendant(of: find.byType(BlockTray), matching: find.text('Lecture')));
    await t.pumpAndSettle();
    expect(times(), startsWith('Kingdom 08:00 90 · Lecture 09:30'));
    await t.pump(const Duration(seconds: 7));
  });
}

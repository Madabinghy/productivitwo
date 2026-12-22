import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart';
import 'package:productivitwo_v1/widgets/day_planner_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await inter.load();
  });

  final now = DateTime(2026, 12, 21, 19);
  const w = DayWindow(8 * 60, 22 * 60);
  ScheduleBlock b(String at, int min, String title, {String status = 'pending'}) =>
      ScheduleBlock(id: '$at$title', startTime: at, durationMin: min, title: title, category: 'personal', status: status);
  // Le vrai mardi 22 : deux rendez-vous et la nuit.
  List<ScheduleBlock> tuesday() => [b('08:30', 240, 'Cloud Sécurité'), b('13:30', 120, 'Cloud Sécurité'), b('22:00', 300, 'Sommeil')];

  test('créneaux proposés : de l’air autour des blocs, le déjeuner gardé, rien dans le passé', () {
    List<(int, int)> gaps(List<ScheduleBlock> l, {int from = 0}) => [for (final g in proposeGaps(l, w, const {}, fromMin: from)) (g.startMin, g.endMin)];
    expect(gaps(tuesday()), [(945, 1305)]);
    expect(gaps(const []), [(480, 750), (810, 1320)]);
    // Un repas posé : pas de pause gardée en plus.
    expect(gaps([b('12:00', 60, 'Déjeuner')]), [(480, 705), (795, 1320)]);
    expect(gaps(const [], from: 1140), [(1140, 1320)]);
    expect(gaps(const [], from: 1500), isEmpty);
    // Un bloc supprimé ne prend pas de place.
    expect(gaps([b('09:00', 120, 'X', status: 'deleted')]), [(480, 750), (810, 1320)]);
  });

  test('la proposition s’arrête à 80 % et ne chevauche rien', () {
    final got = proposeEffort(blocks: tuesday(), window: w, byId: const {}, target: 583, covered: 360);
    expect(got.map((x) => (x.startTime, x.durationMin, x.timeBlock)), [('15:45', 90, 'deep')]);
    expect(proposeEffort(blocks: tuesday(), window: w, byId: const {}, target: 583, covered: 450), isEmpty);
    final free = proposeEffort(blocks: const [], window: w, byId: const {}, target: 583, covered: 0);
    final sum = free.fold(0, (a, x) => a + x.durationMin);
    expect(sum, greaterThan(300));
    expect(sum, lessThanOrEqualTo(466));
    final small = proposeEffort(blocks: const [], window: w, byId: const {}, target: 100, covered: 20);
    expect(small.map((x) => (x.timeBlock, x.durationMin)), [('small', 60)]);
  });

  testWidgets('poser à l’heure voulue, toute activité, proposer, annuler, changer de jour', (t) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final acts = [
      Activity(id: 'k', domainId: 'd', name: 'Kingdom'),
      Activity(id: 'g', domainId: 'd', name: 'GDS'),
      Activity(id: 's', domainId: 'd', name: 'Sommeil'),
    ];
    final logic = AppLogic(
        AppState(
          domains: [Domain(id: 'd', name: 'Business')],
          activities: acts,
          sessions: [
            Session(id: '1', activityId: 'k', startAt: DateTime(2026, 12, 20, 9), endAt: DateTime(2026, 12, 20, 11)),
            Session(id: '2', activityId: 's', startAt: DateTime(2026, 12, 20, 22), endAt: DateTime(2026, 12, 21, 6)),
          ],
          habitProgress: [],
        ),
        () {});
    final docs = {'2026-12-22': tuesday(), '2026-12-23': <ScheduleBlock>[]};
    final streams = <String, StreamController<DailySchedule?>>{};
    DailySchedule doc(String y) => DailySchedule(date: y, generatedBy: 'user', blocks: docs[y] ?? []);
    var wrote = 0;
    late void Function(int, Future<void> Function()) tap;
    final io = DayPlannerIo(
      stream: (y) {
        final c = streams[y] = StreamController<DailySchedule?>();
        c.add(doc(y));
        return c.stream;
      },
      add: (y, x) async {
        docs[y]!.add(x);
        streams[y]!.add(doc(y));
      },
      remove: (y, id) async {
        docs[y]!.removeWhere((x) => x.id == id);
        streams[y]!.add(doc(y));
      },
      window: () async => w,
      timeline: (y, onEmptyTap) {
        tap = onEmptyTap;
        return SizedBox(height: 2400, child: Text('frise $y'));
      },
    );
    final shot = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Inter'),
        home: DayPlannerScreen(
            logic: logic, io: io, now: now, index: 1, done: 563, days: [for (var i = 0; i < 3; i++) DayTarget(DateTime(2026, 12, 21 + i), 583)]),
      ),
    ));
    await t.pumpAndSettle();
    String text(String k) => t.widget<Text>(find.byKey(ValueKey(k))).data!;
    Future<void> save(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    expect(text('planner-day'), 'Mardi 22');
    expect(text('planner-covered'), '6 h sur 9 h 43 visées');
    expect(text('planner-missing'), 'il manque 3 h 43');

    // GDS à 19 h, par la liste complète : seule Kingdom est dans les habituelles, jamais Sommeil.
    tap(19 * 60, () async => wrote++);
    await t.pumpAndSettle();
    expect(text('pick-title'), 'Mardi à 19:00');
    expect(find.byKey(const ValueKey('pick-k')), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-g')), findsNothing);
    expect(find.byKey(const ValueKey('pick-s')), findsNothing);
    await save('pick');
    await t.tap(find.byKey(const ValueKey('pick-len-120')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pick-all')));
    await t.pumpAndSettle();
    await t.tap(find.text('GDS'));
    await t.pumpAndSettle();
    final gds = docs['2026-12-22']!.last;
    expect((gds.title, gds.startTime, gds.durationMin, gds.activityId), ('GDS', '19:00', 120, 'g'));
    expect(text('planner-covered'), '8 h sur 9 h 43 visées');
    await t.tap(find.text('Annuler'));
    await t.pumpAndSettle();
    expect(text('planner-covered'), '6 h sur 9 h 43 visées');

    // La durée habituelle s'arrête au bloc suivant.
    tap(13 * 60, () async => wrote++);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pick-deep')));
    await t.pumpAndSettle();
    expect((docs['2026-12-22']!.last.timeBlock, docs['2026-12-22']!.last.durationMin), ('deep', 30));
    await t.tap(find.text('Annuler'));
    await t.pumpAndSettle();

    // Un titre libre passe par la saisie habituelle.
    tap(18 * 60, () async => wrote++);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pick-write')));
    await t.pumpAndSettle();
    expect(wrote, 1);

    await t.tap(find.byKey(const ValueKey('planner-propose')));
    await t.pumpAndSettle();
    expect(text('planner-covered'), '7 h 30 sur 9 h 43 visées');
    expect(text('planner-hint'), 'Assez posé : garde de l\'air pour le reste.');
    expect(t.widget<FilledButton>(find.byKey(const ValueKey('planner-propose'))).onPressed, isNull);
    await save('planner');

    await t.tap(find.byKey(const ValueKey('planner-next')));
    await t.pumpAndSettle();
    expect(text('planner-day'), 'Mercredi 23');
    expect(text('planner-covered'), '0 min sur 9 h 43 visées');
    expect(find.text('frise 2026-12-23'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('planner-prev')));
    await t.tap(find.byKey(const ValueKey('planner-prev')));
    await t.pumpAndSettle();
    expect(text('planner-day'), 'Aujourd\'hui');
    expect(text('planner-covered'), '9 h 23 faites et posées sur 9 h 43 visées');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 6));
  });
}

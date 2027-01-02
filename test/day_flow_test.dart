import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/day_flow.dart';
import 'package:productivitwo_v1/utils/dashboard_tiles.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';
import 'package:productivitwo_v1/widgets/dashboard_tiles.dart';

void main() {
  final day = DateTime(2027, 1, 4);
  DateTime at(int h, [int m = 0]) => DateTime(day.year, day.month, day.day, h, m);
  final acts = [for (final n in ['Louange', 'Code', 'Sport', 'Sommeil']) Activity(id: n, name: n, domainId: 'd')];
  TaskAction a(String id, String title, {DateTime? done}) => TaskAction(id: id, title: title, done: done != null, doneAt: done);
  Project proj() => Project(id: 'p', title: 'Publier mon app', domainId: 'd', createdBy: 't', startDate: day, tasks: [
        ProjectTask(id: 't', title: 'T', startDate: day, actions: [
          a('images', 'Choisir trois images', done: at(9, 35)),
          a('fiche', 'Écrire la fiche de l’app'),
          a('relire', 'Envoyer la fiche à la relecture'),
          a('hier', 'Hier', done: at(9).subtract(const Duration(days: 1))),
        ]),
      ]);
  Session s(String id, DateTime from, DateTime? to, {String? action}) => Session(id: '$id$from', activityId: id, startAt: from, endAt: to, actionId: action);
  ScheduleBlock b(String start, int dur, String title, {String? action, String? activity, String status = 'pending'}) => ScheduleBlock(
      startTime: start, durationMin: dur, title: title, status: status, activityId: activity, projectId: action == null ? null : 'p', taskId: action == null ? null : 't', actionId: action);
  ProgramTile tile({List<Session> sessions = const [], List<ScheduleBlock> blocks = const [], DateTime? now, List<Project>? projects}) =>
      dayTile(projects: projects ?? [proj()], activities: acts, sessions: sessions, blocks: blocks, now: now ?? at(10, 42), dayStartMin: 300);

  final sessions = [
    s('Sommeil', at(0), at(6)),
    s('Louange', at(8, 10), at(8, 30)),
    s('Louange', at(8, 31), at(8, 41)),
    s('Code', at(9, 5), at(9, 20), action: 'images'),
    s('Sport', at(9, 20), at(9, 21)),
    s('Code', at(9, 25), at(9, 35), action: 'images'),
  ];
  final blocks = [
    b('07:00', 30, 'Raté'),
    b('08:10', 30, 'Louange', activity: 'Louange', status: 'done'),
    b('09:40', 20, 'Rendez-vous', status: 'done'),
    b('10:30', 45, 'Bloc', action: 'fiche', activity: 'Code'),
    b('14:00', 30, 'Envoyer', action: 'relire'),
    b('15:00', 30, 'Images', action: 'images'),
    b('16:00', 60, 'Sport', activity: 'Sport'),
    b('22:00', 420, 'Sommeil'),
  ];

  test('le temps fait, puis la prochaine chose ; jamais ce qui est raté', () {
    final t = tile(sessions: sessions, blocks: blocks);
    expect((t.value, t.sub, t.badge), ('1 h 16 de fait', 'puis 14:00 Envoyer la fiche à la relecture', '1 action'));
    expect([for (final p in t.strip) (p.durationMin, p.mark)], [(76, TileMark.on), (33, TileMark.current), (90, TileMark.off)]);
    // Le chrono en cours compte.
    expect(tile(sessions: [s('Code', at(10, 30), null)]).value, '12 min de fait');
  });

  test('rien de fait : ce qui vient ; rien du tout : ajouter', () {
    final t = tile(projects: const [], blocks: [b('16:00', 60, 'Sport')]);
    expect((t.value, t.sub, t.badge), ('Sport', 'à 16:00', null));
    final none = tile(projects: const []);
    expect((none.value, none.sub, none.strip.length), ('Rien de prévu', 'touche pour ajouter un bloc', 0));
    expect(tile(sessions: sessions).sub, 'plus rien de prévu ensuite');
  });

  testWidgets('la tuile garde la taille des autres et ouvre le programme', (t) async {
    final dir = Platform.environment['SHOT_DIR'];
    await t.runAsync(() async {
      final inter = FontLoader('Inter');
      for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
        inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      }
      await inter.load();
      final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
      if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
    });
    t.view.physicalSize = const Size(780, 520);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final shot = GlobalKey();
    var taps = 0;
    Widget host({double scale = 1}) => RepaintBoundary(
        key: shot,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter', scaffoldBackgroundColor: kBBg),
            home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                    body: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: DashboardTiles(
                          program: tile(sessions: sessions, blocks: blocks),
                          onProgram: () => taps++,
                          perfect: const DashTile(label: 'DISCIPLINE', value: 'Il manque 4', sub: '3 routines · 1 bloc', mini: [TileMark.on, TileMark.on, TileMark.off, TileMark.off]),
                          actions: const DashTile(label: 'ACTIONS', value: '+ Ajouter', sub: 'une action à faire aujourd\'hui'),
                          objectives: const DashTile(label: 'OBJECTIFS', value: '2 / 3 au rythme', sub: 'Budget à 40 %'),
                        ))))));
    await t.pumpWidget(host());
    if (dir != null) {
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/ma-journee.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await t.tap(find.text('MA JOURNÉE'));
    expect(taps, 1);
    await t.pumpWidget(host(scale: 1.5));
    expect(t.takeException(), isNull);
  });
}

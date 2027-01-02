import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/now_choice_now.dart';
import 'package:productivitwo_v1/utils/active_sides.dart';
import 'package:productivitwo_v1/utils/leisure.dart';
import 'package:productivitwo_v1/utils/now_choice.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/week_priority.dart';
import 'package:productivitwo_v1/widgets/active_sides_view.dart';
import 'package:productivitwo_v1/widgets/now_choice_line.dart';

void main() {
  final now = DateTime(2027, 1, 1, 10);
  final old = now.subtract(const Duration(days: 60));
  Activity act(String id, String name, int goal) => Activity(id: id, name: name, domainId: 'd', goalMin: goal, createdAt: old);
  ScheduleBlock block(String start, int min, {String title = 'Maths 6e', String? activityId, String? timeBlock, String category = 'personal', String status = 'pending'}) =>
      ScheduleBlock(id: '$title$start', startTime: start, durationMin: min, title: title, category: category, activityId: activityId, status: status)..timeBlock = timeBlock;
  final lire = act('lire', 'Lecture', 30), king = act('king', 'Kingdom', 60);
  NowChoice c(List<ScheduleBlock> blocks, {int at = 600, int gap = 0, int reserve = 240, List<NowCandidate>? well, List<NowCandidate>? behind}) => chooseNow(
      blocks: blocks,
      nowMin: at,
      wellGapMin: gap,
      activities: [lire, king],
      reserveMin: reserve,
      well: well ?? [(activity: lire, missingMin: 23, idleDays: 3)],
      behind: behind ?? [(activity: king, missingMin: 200, idleDays: 1)]);

  test('le programme d\'abord : en cours, ou dans dix minutes', () {
    final x = c([block('09:45', 60)], gap: 30);
    expect((x.kind, x.title, x.minutes, x.why), (NowKind.block, 'Maths 6e', 45, 'à ton programme jusqu’à 10:45'));
    expect(nothingToStart(x), true);
    final y = c([block('10:10', 60, activityId: 'king')]);
    expect((y.minutes, y.why, startsTimed(y)), (60, 'à ton programme à 10:10', true));
    expect(c([block('10:11', 60)]).kind, NowKind.behind);
    for (final skip in [block('09:45', 60, category: 'break'), block('09:45', 60, status: 'done'), block('09:45', 60, status: 'deleted'), block('09:00', 63)]) {
      expect(c([skip]).kind, NowKind.behind);
    }
  });

  test('une action placée arrive à son heure, et laisse la place une fois faite', () {
    final a = TaskAction(id: 'a', title: 'Écrire la fiche');
    final p = Project(id: 'p', title: 'Publier mon app', domainId: 'd', createdBy: 't', startDate: old, tasks: [ProjectTask(id: 't', title: 'T', startDate: old, actions: [a])]);
    NowChoice at(int min) => chooseNow(
        blocks: [ScheduleBlock(startTime: '10:30', durationMin: 45, title: 'Bloc', projectId: 'p', taskId: 't', actionId: 'a', activityId: 'king')],
        nowMin: min,
        wellGapMin: 0,
        activities: [lire, king],
        projects: [p],
        reserveMin: 0,
        well: const [],
        behind: [(activity: lire, missingMin: 23, idleDays: 3)]);
    expect(at(600).title, 'Lecture');
    final x = at(621);
    expect((x.title, x.minutes, x.why, x.action?.task?.id), ('Écrire la fiche', 45, 'à 10:30 · Publier mon app', 't'));
    expect(at(645).why, 'jusqu’à 11:15 · Publier mon app');
    a.done = true;
    expect(at(645).title, 'Lecture');
  });

  test('un bloc de temps, une nuit ou un repas garde son propre lancement', () {
    final deep = c([block('09:45', 60, title: 'Deep work', timeBlock: 'deep')]);
    expect((startsTimed(deep), nothingToStart(deep)), (false, false));
    final sleep = NowChoice(NowKind.block, 'Sommeil', 400, '', activity: act('s', 'Sommeil', 0), block: block('22:00', 420, activityId: 's'));
    expect((startsTimed(sleep), nothingToStart(sleep)), (false, false));
  });

  test('puis le bien-être rattrapé par la détente, puis ce qui manque le plus', () {
    final w = c([], gap: 12);
    expect((w.kind, w.title, w.minutes, w.why), (NowKind.well, 'Lecture', 25, 'le bien-être avant la détente'));
    expect(c([], gap: 12, well: []).kind, NowKind.behind);
    final b = c([]);
    expect((b.title, b.minutes, b.why), ('Kingdom', 60, 'il manque 3 h 20 sur 7 jours'));
    expect(c([], behind: [(activity: lire, missingMin: 23, idleDays: 3)]).why, 'pas touchée depuis 3 jours');
    expect(c([block('10:20', 60)]).minutes, 20); // jusqu'au bloc suivant
  });

  test('tout est couvert : la détente, ou rien à demander', () {
    final f = c([], behind: []);
    expect((f.kind, f.minutes, f.why), (NowKind.free, 240, 'tout est couvert, profite'));
    expect(c([], behind: [], reserve: 0).title, 'Tout est couvert');
  });

  test('avec l\'état de l\'app : jamais sans minimum, ni ce qui est prévu plus tard', () {
    final cours = act('cours', 'Interventions', 0), manger = act('m', 'Manger', 60);
    final logic = AppLogic(
        AppState(domains: [Domain(id: 'd', name: 'D', colorValue: 0xFF38C172)], activities: [lire, king, cours, manger], habitProgress: [], sessions: [
          Session(id: 's', activityId: 'lire', startAt: now.subtract(const Duration(days: 3, hours: 1)), endAt: now.subtract(const Duration(days: 3))),
        ]),
        () {});
    wellActivityIds = {'lire', 'm'};
    addTearDown(() => wellActivityIds = const {});
    leisureActivityIds = const {};
    NowChoice n(WeekPriority g) => nowChoiceNow(logic, g, now: now, nowMin: 600);
    expect(n(const WeekPriority(HoursKind.active, 60)).title, 'Kingdom');
    expect(n(const WeekPriority(HoursKind.well, 20)).title, 'Lecture');
    logic.todayBlocks = [block('18:00', 60, activityId: 'king')];
    final x = n(const WeekPriority(HoursKind.active, 60));
    expect((x.title, x.why), ('Lecture', 'pas touchée depuis 3 jours'));
  });

  testWidgets('la ligne : lancer, arrêter, la suite ; sur un écran étroit, texte agrandi', (t) async {
    final dir = Platform.environment['SHOT_DIR'];
    Future<void> load(String n, List<String> files) async {
      final f = FontLoader(n);
      for (final x in files) {
        f.addFont(Future.value(ByteData.sublistView(File(x).readAsBytesSync())));
      }
      await f.load();
    }

    await load('Inter', [for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) 'assets/fonts/Inter-$w.ttf']);
    if (dir != null) await load('MaterialIcons', ['${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    t.view.physicalSize = const Size(780, 1400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final shot = GlobalKey();
    final taps = <String>[];
    const violet = Color(0xFF9B7BE8), green = Color(0xFF38C172), pink = Color(0xFFF08BC0);
    Widget line(NowChoice? c, Color col, {NowRunning? r, bool start = true}) =>
        NowChoiceLine(choice: c, running: r, color: col, onRound: start ? () => taps.add('rond') : null, onOpen: () => taps.add('suite'));
    final lines = [
      line(NowChoice(NowKind.behind, 'Lecture', 25, 'pas touchée depuis 3 jours', activity: lire), violet),
      line(NowChoice(NowKind.block, 'Maths 6e', 45, 'à ton programme jusqu’à 11:30', block: block('10:30', 60)), green, start: false),
      line(NowChoice(NowKind.well, 'Louange et lecture de la Bible du matin', 60, 'le bien-être avant la détente', activity: lire), violet),
      line(const NowChoice(NowKind.free, 'de détente', 240, 'tout est couvert, profite'), pink, start: false),
      line(null, violet, r: const NowRunning(name: 'Lecture', doneMin: 13, since: '9:47', leftMin: 12, totalMin: 25)),
      line(null, green, r: const NowRunning(name: 'Interventions', doneMin: 83, since: '8:37')),
      line(
          NowChoice(NowKind.block, 'Écrire la fiche de l’app pour les stores', 45, 'jusqu’à 11:15 · Publier mon app',
              action: (action: TaskAction(id: 'a', title: ''), project: null, task: null, owner: null)),
          green),
    ];
    Widget host(double width, double scale) => RepaintBoundary(
        key: shot,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
            home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                    body: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 16), child: SizedBox(width: width, child: l)),
                          RestBar(
                              h: WeekHours(activeMin: 3900, wellMin: 900, sleepMin: 2640, leisureMin: 480, prevActiveMin: 0, leavingMin: 0, dayActive: const [], days: const []),
                              reserve: 261),
                        ]))))));
    await t.pumpWidget(host(250, 1));
    if (dir != null) {
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/quoi-faire.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    expect(find.text('encore 12 min'), findsOneWidget);
    expect(find.text('sur 25 min'), findsOneWidget);
    expect(find.text('en cours depuis 8:37'), findsOneWidget);
    expect(find.byKey(const ValueKey('rest-reserve')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('now-round')).first);
    await t.tap(find.byKey(const ValueKey('now-open')).first);
    await t.tap(find.byKey(const ValueKey('now-round')).at(1)); // rien à lancer : la suite
    expect(taps, ['rond', 'suite', 'suite']);
    await t.pumpWidget(host(190, 1.4));
    expect(t.takeException(), isNull);
  });
}

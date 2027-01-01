import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/domain_move.dart';
import 'package:productivitwo_v1/utils/progress_weeks.dart';
import 'package:productivitwo_v1/widgets/life_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

Activity _a(String id, String name, {String d = 'b', bool habit = false, int goal = 0}) => Activity(
    id: id, domainId: d, name: name, role: ActivityRole.generic, type: habit ? 'habit' : 'time', goalMin: goal, habitFreq: habit ? HabitFreq.daily : null, habitTarget: habit ? 1 : null, createdAt: DateTime(2026));

void main() {
  final now = DateTime(2027, 3, 1, 20);
  Session s(String id, int daysAgo, int min) {
    final t = DateTime(2027, 3, 1 - daysAgo, 9);
    return Session(activityId: id, startAt: t, endAt: t.add(Duration(minutes: min)));
  }

  ProgressWeeks p(List<Session> l, {Set<String> leisure = const {}}) =>
      progressWeeks(sessions: l, activities: [_a('x', 'Guitare'), _a('y', 'Lecture'), _a('z', 'Jeux')], now: now, leisureIds: leisure);

  test('les semaines d’avant le premier chrono ne comptent pas', () {
    final r = p([s('x', 1, 60), s('x', 15, 30), s('x', 20, 30)]);
    expect(r.weeks, [null, null, null, null, null, 60, 0, 60]);
    expect(progressHeadline(p([s('x', 1, 60)])), 'Ta première semaine suivie');
  });

  test('la phrase : la meilleure, mieux que, l’écart, ce qu’il reste', () {
    List<Session> w(List<int> mins) => [for (final (i, m) in mins.indexed) s('x', 7 * (mins.length - 1 - i) + 1, m), s('x', 7 * mins.length - 1, 1)];
    expect(progressHeadline(p(w([10, 20, 30, 40, 50, 60, 70, 200]))), 'Ta meilleure semaine depuis 8 semaines');
    expect(progressHeadline(p(w([300, 20, 30, 40, 50, 60, 70, 200]))), 'Mieux que tes 6 semaines d’avant');
    expect(progressHeadline(p(w([300, 250, 70, 200]))), '+2 h 10 sur la semaine d’avant');
    expect(progressHeadline(p(w([300, 250, 200, 110]))), 'Encore 1 h 30 pour égaler la semaine d’avant');
    expect(progressHeadline(p(w([300, 250, 200, 110])), minimum: true), 'Tu tiens l’essentiel, le reste attend');
  });

  test('ce qui monte : 20 min de plus au moins, jamais la détente', () {
    final r = p([s('x', 1, 90), s('x', 8, 30), s('y', 2, 25), s('y', 9, 10), s('z', 1, 300), s('x', 13, 1)], leisure: {'z'});
    expect([for (final e in r.risers) (e.activity.name, e.gainMin)], [('Guitare', 59)]);
  });

  test('le geste d’un domaine : l’objectif d’abord, puis le plus en manque, puis une routine', () {
    final x = _a('x', 'Guitare'), y = _a('y', 'Lecture'), r = _a('r', 'Ranger', habit: true), q = _a('q', 'Trier', habit: true);
    final all = [x, y, r, q];
    expect(domainMove(activities: all, missing: {'x': 40, 'y': 22})!.label, startsWith('Guitare · '));
    expect(domainMove(activities: all, missing: {'x': 40, 'y': 22}, committed: {'y'})!.label, startsWith('Lecture · '));
    expect(domainMove(activities: all, missing: {}, routines: [r, q])!.label, 'Ranger · +1');
    expect(domainMove(activities: all, missing: {}, routines: [r, q], committed: {'q'})!.label, 'Trier · +1');
    expect(domainMove(activities: all, missing: {}), isNull);
    expect(domainMove(activities: [_a('d', 'Déjeuner')], missing: {'d': 30}), isNull);
  });

  testWidgets('agir depuis la tuile d’un domaine', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) {
      await tester.runAsync(() async {
        final root = Platform.environment['FLUTTER_ROOT'] ?? '/root/flutter';
        await (FontLoader('Inter')..addFont(File('assets/fonts/Inter-Regular.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)))..addFont(File('assets/fonts/Inter-Bold.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)))).load();
        await (FontLoader('MaterialIcons')..addFont(File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytes().then((b) => ByteData.view(b.buffer)))).load();
      });
    }
    tester.view.physicalSize = const Size(780, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final at = DateTime.now();
    Session ago(String id, int days, int min) => Session(activityId: id, startAt: at.subtract(Duration(days: days, minutes: min + 5)), endAt: at.subtract(Duration(days: days, minutes: 5)));
    final st = AppState(
      domains: [Domain(id: 'm', name: 'Musique', colorValue: 0xFF7E57C2), Domain(id: 'i', name: 'Intendance', colorValue: 0xFFF5B041), Domain(id: 'b', name: 'Business', colorValue: 0xFF42A5F5), Domain(id: 'f', name: 'Finances')],
      activities: [_a('g', 'Guitare', d: 'm', goal: 30), _a('r', 'Ranger le bureau', d: 'i', habit: true), _a('c', 'Contenu', goal: 10)],
      sessions: [for (var w = 0; w < 8; w++) for (var d = 1; d < 4; d++) ago('c', w * 7 + d, 190 - w * 12 + (w % 3) * 20), ago('g', 2, 50), ago('g', 9, 20), ago('c', 55, 1)],
      habitProgress: [],
    );
    final logic = AppLogic(st, () {})..dayStartMin = 0;
    final log = <String>[];
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: dir == null ? null : 'Inter', scaffoldBackgroundColor: const Color(0xFF10201A)),
        home: Scaffold(
          body: LifeView(
            logic: logic,
            sync: FirestoreSync(),
            projects: const [],
            onOpenDomain: (d) async => null,
            onOpenSleep: () {},
            onManageDomains: () {},
            onStartTimed: (a, m) {
              log.add('${a.name} $m');
              logic.start(a.id);
            },
            onStop: () {
              log.add('stop');
              logic.stopActive();
            },
          ),
        ),
      ),
    ));
    await tester.pump();
    Finder move(String d, String t) => find.descendant(of: find.byKey(ValueKey('life-move-$d')), matching: find.textContaining(t));
    final box = find.byKey(const ValueKey('life-move-m'));
    expect(move('m', 'Guitare · '), findsOneWidget);
    expect(move('i', 'Ranger le bureau · +1'), findsOneWidget);
    expect(move('f', 'Dépense'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (dir != null) {
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/organisation.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
    await tester.tap(box);
    await tester.pump();
    expect(log.single, startsWith('Guitare '));
    expect(move('m', 'Arrêter Guitare'), findsOneWidget);
    await tester.tap(box);
    await tester.pump();
    expect(log.last, 'stop');
    await tester.ensureVisible(find.byKey(const ValueKey('life-move-i')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('life-move-i')));
    await tester.pump();
    expect(st.habitHits.where((h) => h.habitId == 'r').length, 1);
    expect(move('i', 'À jour'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
  });
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/rank_history.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/rank_history.dart';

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
  final acts = [Activity(id: 'a', domainId: 'd', name: 'Coder'), Activity(id: 's', domainId: 'd', name: 'Sommeil')];
  // Dès le 14 sept. : 9 h de nuit et de 5 à 14 h actives selon le mois ; avant, une heure de temps en temps.
  Session s(String a, DateTime from, int min) => Session(id: '$a$from', activityId: a, startAt: from, endAt: from.add(Duration(minutes: min)));
  final sessions = [
    for (var i = 0; i < 20; i += 3) s('a', DateTime(2026, 8, 20 + i, 10), 60),
    for (var i = 0; i < 99; i++)
      if (DateTime(2026, 9, 14 + i).isBefore(DateTime(2026, 12, 21))) ...[
        s('s', DateTime(2026, 9, 14 + i, 20), 540),
        s('a', DateTime(2026, 9, 14 + i, 5), 420 + (i * 37) % 300 + (i ~/ 30) * 30),
      ],
    s('a', DateTime(2026, 12, 21, 8), 500),
  ];

  RankDay d(DateTime day, int level, {bool today = false}) => RankDay(day: day, activeMin: level * kRankStepMin, today: today);
  RankMonth month(int m, int low, {int from = 1, bool current = false, int n = 28}) =>
      RankMonth(2026, m, [for (var i = 0; i < n; i++) d(DateTime(2026, m, from + i), i == 3 ? low : low + 4, today: current && i == n - 1)]);

  test('le début : première semaine bien tracée ; à défaut 7 jours après le premier chrono', () {
    expect(historyStart(sessions: sessions, now: now, dayStartMin: 300), DateTime(2026, 9, 20));
    final few = [s('a', DateTime(2026, 12, 1, 9), 120), s('a', DateTime(2026, 12, 12, 9), 120)];
    expect(historyStart(sessions: few, now: now, dayStartMin: 300), DateTime(2026, 12, 7));
    expect(historyStart(sessions: const [], now: now), isNull);
    expect(historyStart(sessions: [s('a', DateTime(2026, 12, 20, 9), 120)], now: now), isNull);
  });

  test('le plancher : trois derniers mois comparables', () {
    expect(floorTrend([month(12, 14, current: true, n: 21), month(11, 11), month(10, 8), month(9, 21, from: 20, n: 11)]), ('Ton plancher monte : 8, puis 11, puis 14', 1));
    expect(floorTrend([month(12, 3, current: true, n: 4), month(11, 11), month(10, 13)]), ('Ton plancher baisse : 13, puis 11', -1));
    expect(floorTrend([month(12, 11), month(11, 11)])!.$2, 0);
    expect(floorTrend([month(12, 14, current: true, n: 21)]), isNull);
  });

  testWidgets('le calendrier, un jour, un autre mois, sur un petit écran', (t) async {
    t.view.physicalSize = const Size(750, 2000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final logic = AppLogic(AppState(domains: [], activities: acts, sessions: sessions, habitProgress: []), () {})
      ..metaLoaded = true
      ..dayStartMin = 300
      ..hoursRankTop = 25;
    final h = weekHours(sessions: sessions, activities: acts, now: now);
    final (months, active) = rankHistoryNow(logic, h, now);
    expect(months.map((m) => m.month), [12, 11, 10, 9]);
    // Même rang que la bande de la semaine.
    expect([for (final x in rankWeekNow(logic, h, now)) x.level], [for (final x in months.first.days.sublist(14)) x.level]);
    expect(active[DateTime(2026, 12, 21)], 500);

    final shot = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Inter'),
        home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 20), child: RankHistory(logic: logic, h: h, now: now))),
      ),
    ));
    String text(String k) => t.widget<Text>(find.byKey(ValueKey(k))).data!;
    expect(text('rank-month-title'), 'Décembre 2026');
    expect(text('rank-cal-line'), startsWith('Aujourd\'hui · rang ${months.first.days.last.level}, '));
    expect(text('rank-floor'), startsWith('Ton plancher'));
    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) {
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/history.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
    await t.tap(find.byKey(const ValueKey('rank-month-prev')));
    await t.pump();
    expect(text('rank-month-title'), 'Novembre 2026');
    await t.tap(find.byKey(const ValueKey('rank-cal-3')));
    await t.pump();
    expect(text('rank-cal-line'), startsWith('mar. 3 · rang '));
    await t.tap(find.byKey(const ValueKey('rank-month-3')));
    await t.pump();
    expect(text('rank-month-title'), 'Septembre 2026');
    // Avant l'historique : la case ne s'ouvre pas.
    final before = text('rank-cal-line');
    await t.tap(find.byKey(const ValueKey('rank-cal-5')));
    await t.pump();
    expect(text('rank-cal-line'), before);
    expect(t.takeException(), isNull);
  });

  testWidgets('sans historique, rien', (t) async {
    final logic = AppLogic(AppState(domains: [], activities: acts, sessions: [], habitProgress: []), () {})..metaLoaded = true;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: RankHistory(logic: logic, h: weekHours(sessions: const [], activities: acts, now: now), now: now))));
    expect(find.byKey(const ValueKey('rank-history')), findsNothing);
  });
}

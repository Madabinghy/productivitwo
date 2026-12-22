import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/life_nature_store.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/life_natures.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/rank_plan_sheet.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // La vraie police : les largeurs du test sont celles du téléphone.
    final inter = FontLoader('Inter');
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await inter.load();
  });
  // Lundi 21 décembre 2026, 18 h 56, journée vécue à 5 h.
  final now = DateTime(2026, 12, 21, 18, 56);
  // Les heures actives du lundi 14 au dimanche 20, puis aujourd'hui.
  const past = [750, 98, 347, 830, 948, 474, 430];
  const done = 563;
  final acts = [Activity(id: 'a', domainId: 'd', name: 'Coder')];
  final sessions = [
    for (var i = 0; i < 7; i++) Session(id: 's$i', activityId: 'a', startAt: DateTime(2026, 12, 14 + i, 6), endAt: DateTime(2026, 12, 14 + i, 6, past[i])),
    Session(id: 't', activityId: 'a', startAt: DateTime(2026, 12, 21, 6), endAt: DateTime(2026, 12, 21, 6, done)),
  ];
  final rule = _rule;

  test('la règle du jour : chaque jour vécu, ce qu’il faut pour garder et gagner un rang', () {
    final r = dayRule(sessions: sessions, activities: acts, now: now, level: 15, dayStartMin: 300);
    expect(r.past, past);
    expect(r.done, done);
    expect(r.leftMin, 10 * 60 + 4);
    expect(r.needFor(15), 473);
    expect(r.kept, isTrue);
    expect(r.leftFor(16), 150);
    expect(r.tonight, 15);
    expect(r.marks, [15, 16, 17]);
    expect(dayRuleStatus(r).$1, 'Rang 15 gardé ce soir');
    expect(dayRuleNext(r), 'encore 2 h 30 pour le rang 16');
  });

  test('un chrono après minuit compte pour la veille ; rien après maintenant', () {
    final r = dayRule(
      sessions: [Session(id: 'n', activityId: 'a', startAt: DateTime(2026, 12, 21, 1), endAt: DateTime(2026, 12, 21, 2)), Session(id: 'o', activityId: 'a', startAt: DateTime(2026, 12, 21, 18, 26))],
      activities: acts,
      now: now,
      level: 0,
      dayStartMin: 300,
    );
    expect(r.past.last, 60);
    expect(r.done, 30);
  });

  test('à garder, puis trop tard', () {
    DayRule at(int left) => DayRule(today: DateTime(2026, 12, 21), past: past, done: 400, leftMin: left, level: 15);
    expect(dayRuleStatus(at(600)).$1, 'Encore 1 h 13 pour garder le rang 15');
    expect(dayRuleStatus(at(30)).$1, 'Ce soir, rang 14 si tu t\'arrêtes là');
    expect(dayRuleNext(at(30)), 'le rang 16 se jouera un autre jour');
  });

  test('dimanche visé : celui de la semaine s’il reste 4 jours, sinon le suivant', () {
    expect(planSunday(DateTime(2026, 12, 21)), DateTime(2026, 12, 27));
    expect(planSunday(DateTime(2026, 12, 24)), DateTime(2026, 12, 27));
    expect(planSunday(DateTime(2026, 12, 25)), DateTime(2027, 1, 3));
    expect(planSunday(DateTime(2026, 12, 27)), DateTime(2027, 1, 3));
  });

  test('la répartition égale arrive pile au rang visé, quel que soit le jour', () {
    for (var d = 0; d < 7; d++) {
      for (final goal in [12, 16, 20]) {
        for (final did in [0, 563]) {
          final r = DayRule(today: DateTime(2026, 12, 21 + d), past: past, done: did, leftMin: 600, level: 15);
          final plan = rankPlan(r, goal);
          expect(plan.last.day.weekday, DateTime.sunday);
          if (evenEffort(r, goal) < kPlanDayMax) expect(plan.last.level, goal, reason: 'jour $d, rang $goal, fait $did');
        }
      }
    }
  });

  test('un jour réglé à la main change les soirs suivants ; au-delà de 7 jours, on se compare au prévu', () {
    final plan = rankPlan(rule, 17, edits: {'2026-12-25': 540});
    expect(plan.map((d) => d.lastWeek), past);
    expect(plan[4].min, 540);
    expect(plan[4].delta, 540 - 948);
    expect(plan.last.level, 16);
    final fri = rankPlan(DayRule(today: DateTime(2026, 12, 25), past: past, done: 0, leftMin: 900, level: 15), 16);
    expect(fri, hasLength(10));
    expect(fri[7].lastWeekPlanned, isTrue);
    expect(fri[7].lastWeek, fri[0].min);
  });

  test('caser une tâche : l’effort ne compte que pour un rang choisi', () {
    final r = DayRule(today: DateTime(2026, 12, 21), past: List.filled(7, 480), done: 0, leftMin: 900, level: 14);
    expect(chosenEfforts(r, null), isEmpty);
    expect(chosenEfforts(r, const RankGoal(sunday: '2026-12-20', goal: 14)), isEmpty);
    expect(chosenEfforts(r, const RankGoal(sunday: '2026-12-27', goal: 14))['2026-12-25'], 480);
  });

  test('objectif gardé : aller-retour, texte abîmé ignoré', () {
    final g = RankGoal.from(const RankGoal(sunday: '2026-12-27', goal: 17, edits: {'2026-12-25': 540}).toJson())!;
    expect((g.sunday, g.goal, g.edits['2026-12-25']), ('2026-12-27', 17, 540));
    expect(RankGoal.from('oups'), isNull);
  });

  test('ce qui vivait sur l’appareil passe dans le compte, une fois ; le compte gagne', () async {
    SharedPreferences.setMockInitialValues({'life_natures': '{"a":"leisure","b":"work"}', 'rank_goal': '{"sunday":"2026-12-27","goal":17,"edits":{}}'});
    expect(await LifeNatureStore.adopt(const {'b': DomainNature.leisure}), {'a': 'leisure'});
    expect(LifeNatureStore.overrides, {'a': DomainNature.leisure, 'b': DomainNature.leisure});
    LifeNatureStore.overrides = const {};
    expect(await LifeNatureStore.load(), {'a': DomainNature.leisure, 'b': DomainNature.leisure});
    LifeNatureStore.overrides = const {};
    expect((await RankGoalStore.take())!.goal, 17);
    expect(await RankGoalStore.take(), isNull);
  });

  test('heures posées au programme : sans pause, repas ni détente, le parallèle compté une fois', () {
    ScheduleBlock b(String id, String at, int min, {String cat = 'project', String title = 'Travail', String status = 'pending', String? time}) =>
        ScheduleBlock(id: id, startTime: at, durationMin: min, title: title, category: cat, status: status, timeBlock: time);
    final s = DailySchedule(date: '2026-12-22', generatedBy: 'claude', generatedAt: now, blocks: [
      b('1', '09:00', 120),
      b('2', '10:00', 90),
      b('3', '12:00', 60, title: 'Déjeuner'),
      b('4', '14:00', 15, cat: 'break'),
      b('5', '15:00', 60, status: 'done'),
      b('6', '20:00', 60, time: 'leisure'),
    ]);
    expect(postedActiveMin(s, const {}), 150);
    // Le même jour, à 10 h 30 : seulement ce qui reste à venir.
    expect(postedActiveMin(s, const {}, fromMin: 630), 60);
    expect(postedActiveMin(s, const {}, fromMin: 24 * 60 + 30), 0);
  });

  testWidgets('la carte en milieu de semaine : les jours passés disent ce qui a été fait', (t) async {
    final wed = DateTime(2026, 12, 23, 12);
    final all = [...sessions, Session(id: 'u', activityId: 'a', startAt: DateTime(2026, 12, 22, 6), endAt: DateTime(2026, 12, 22, 10))];
    final logic = AppLogic(AppState(domains: [], activities: acts, sessions: all, habitProgress: []), () {})
      ..metaLoaded = true
      ..dayStartMin = 300;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: WeekHoursHero(logic: logic, hours: weekHours(sessions: all, activities: acts, now: wed), now: wed))));
    String text(String k) => t.widget<Text>(find.byKey(ValueKey(k))).data!;
    expect(find.byType(RankDayColumn), findsNWidgets(7));
    await t.tap(find.byKey(const ValueKey('hero-day-1')));
    await t.pump();
    expect(text('hero-said'), 'mardi : 4 h faites');
    expect(text('hero-level-1'), '${((past.reduce((a, b) => a + b) - past[0] + done) - past[1] + 240) ~/ 240}');
    expect(t.takeException(), isNull);
  });

  testWidgets('la carte puis la stratégie, sur un petit écran', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(780, 2100);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final logic = AppLogic(AppState(domains: [], activities: acts, sessions: sessions, habitProgress: []), () {})
      ..metaLoaded = true
      ..dayStartMin = 300
      ..hoursRankTop = 18;
    final h = weekHours(sessions: sessions, activities: acts, now: now);
    final shot = GlobalKey();
    DailySchedule day(int d, List<(String, int)> blocks) => DailySchedule(date: '2026-12-$d', generatedBy: 'claude', generatedAt: now, blocks: [
          for (final (at, min) in blocks) ScheduleBlock(id: '$d$at', startTime: at, durationMin: min, title: 'Travail', category: 'project', status: 'pending'),
        ]);
    // Lundi : un bloc manqué ce matin (ne compte plus) et 1 h ce soir ; vendredi, rien de posé.
    final programme = [
      day(21, [('09:00', 120), ('20:00', 60)]),
      day(22, [('08:00', 420)]),
      day(23, [('08:00', 240)]),
      day(24, [('07:00', 720)]),
      day(26, [('10:00', 90)]),
    ];
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Inter'),
        home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: Align(alignment: Alignment.topCenter, child: WeekHoursHero(logic: logic, hours: h, now: now, schedules: (from, to) async => programme)))),
      ),
    ));
    await t.pump();
    Future<void> save(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) return;
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    String text(String k) => t.widget<Text>(find.byKey(ValueKey(k))).data!;
    expect(text('rank-tile-status'), 'Rang 15 gardé ce soir');
    expect(text('rank-tile-next'), 'encore 2 h 30 pour le rang 16');
    expect(text('day-rule-mark-15'), '✓ 15');
    expect(text('day-rule-need-16'), '11 h 53');
    // La semaine du lundi au dimanche, entre la jauge et la règle du jour.
    expect([for (var i = 0; i < 7; i++) t.getRect(find.byKey(ValueKey('hero-day-$i'))).width].every((w) => w > 40), isTrue);
    expect(t.getRect(find.byKey(const ValueKey('hero-day-0'))).top, greaterThanOrEqualTo(t.getRect(find.byKey(const Key('hours-tile'))).bottom - 1));
    expect(t.getRect(find.byKey(const ValueKey('day-rule'))).top, greaterThanOrEqualTo(t.getRect(find.byKey(const ValueKey('hero-week'))).bottom - 1));
    expect(text('hero-said'), startsWith('aujourd\'hui : 9 h 23 sur '));
    expect(find.byKey(const ValueKey('hero-t-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('hero-t-4')), findsNothing);
    expect(t.getSize(find.byKey(const Key('hours-hero'))).height, lessThanOrEqualTo(362));
    await save('hero');
    await t.tap(find.byKey(const ValueKey('hero-day-2')));
    await t.pump();
    expect(text('hero-said'), startsWith('mercredi : '));
    expect(t.widget<Text>(find.byKey(const ValueKey('hero-detail'))).textSpan!.toPlainText(), 'semaine passée 5 h 47 · posé 4 h');
    // « Ma semaine › » ouvre la stratégie sur ce jour-là.
    await t.tap(find.byKey(const ValueKey('hero-week')));
    await t.pumpAndSettle();
    expect(text('rank-plan-picked'), startsWith('Mercredi'));
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const ValueKey('day-rule')));
    await t.pumpAndSettle();
    expect(text('rank-plan-sunday'), 'RANG VISÉ LE DIM. 27');
    expect(text('rank-plan-end'), 'Dimanche soir : rang 16 · Forgeron occasionnel');
    await t.tap(find.byKey(const ValueKey('rank-goal-17')));
    await t.pump();
    expect(text('rank-plan-avg'), '9 h 43 actives par jour d\'ici dimanche');
    await t.tap(find.byKey(const ValueKey('rank-plan-day-4')));
    await t.pump();
    expect(text('rank-plan-last'), 'vendredi dernier : 15 h 48');
    expect(text('rank-plan-ratio'), 'au programme : 25 h 30 sur 58 h 38 à faire');
    expect(find.byKey(const ValueKey('rank-plan-t-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('rank-plan-t-4')), findsNothing);
    await save('plan');
    await t.tap(find.byKey(const ValueKey('rank-plan-minus')));
    await t.pump();
    expect(text('rank-plan-picked'), 'Vendredi · 9 h 30');
    expect(text('rank-plan-end'), startsWith('Dimanche soir : rang 16'));
    // Claude ou le web change la stratégie : l'écran ouvert suit, puis on revient à la sienne.
    final mine = logic.rankGoal!;
    expect(mine.edits.keys, ['2026-12-25']);
    final end = text('rank-plan-end');
    logic.saveRankGoal(RankGoal(sunday: mine.sunday, goal: 18, edits: const {'2026-12-25': 60}));
    await t.pump();
    expect(text('rank-plan-end'), isNot(end));
    logic.saveRankGoal(mine);
    await t.pump();
    expect(text('rank-plan-end'), end);
    expect(find.text('Planifier vendredi ›'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('rank-plan-reset')));
    await t.tap(find.byKey(const ValueKey('rank-plan-reset')));
    await t.pump();
    expect(text('rank-plan-end'), startsWith('Dimanche soir : rang 17'));
    expect(t.takeException(), isNull);
    // Rouverte : le rang visé est gardé.
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('rank-tile')));
    await t.pumpAndSettle();
    expect(text('rank-plan-end'), startsWith('Dimanche soir : rang 17'));
    await t.tap(find.byKey(const ValueKey('rank-plan-all')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('rank-history')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

final _rule = DayRule(today: DateTime(2026, 12, 21), past: const [750, 98, 347, 830, 948, 474, 430], done: 563, leftMin: 604, level: 15);

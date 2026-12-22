import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/minimum.dart';
import 'package:productivitwo_v1/utils/rank_band.dart';
import 'package:productivitwo_v1/utils/rank_plan.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart';
import 'package:productivitwo_v1/utils/week_planner.dart' show weekStart;
import 'package:productivitwo_v1/web/views/week_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSync extends FirestoreSync {
  final Map<String, DailySchedule> docs;
  final List<Session> sessions;
  final added = <(String, ScheduleBlock)>[];
  _FakeSync(this.docs, this.sessions);
  @override
  String? get uid => 'u';
  @override
  Stream<DailySchedule?> streamDailySchedule(String date) => Stream.value(docs[date]);
  @override
  Stream<List<Session>> streamSessions() => Stream.value(sessions);
  @override
  Stream<List<HabitHit>> streamHabitHits() => Stream.value(const []);
  @override
  Future<DayWindow> fetchDayWindow() async => const DayWindow(8 * 60, 22 * 60);
  @override
  Future<ApiToken> ensureWidgetToken() async => throw StateError('hors ligne');
  @override
  Future<void> addScheduleBlock(String date, ScheduleBlock block) async => added.add((date, block));
}

final _acts = [Activity(id: 'k', domainId: 'd1', name: 'Kingdom'), Activity(id: 's', domainId: 'd1', name: 'Sommeil')];

/// 8 h de Kingdom (et la nuit) chaque jour, sur [days] jours avant [today]. [steady] : 9 h, mais 4 h le même jour des
/// semaines passées — les 7 derniers jours valent alors 54 à 58 h (rang 13 ou 14) quelle que soit l'heure du test.
List<Session> _past(DateTime today, int days, {bool steady = false}) => [
      for (var k = 1; k <= days; k++) ...[
        Session(id: 'k$k', activityId: 'k', startAt: DateTime(today.year, today.month, today.day - k, 9), endAt: DateTime(today.year, today.month, today.day - k, !steady ? 17 : k % 7 == 0 ? 13 : 18)),
        Session(id: 's$k', activityId: 's', startAt: DateTime(today.year, today.month, today.day - k, 0), endAt: DateTime(today.year, today.month, today.day - k, 6)),
      ],
    ];

void main() {
  setUpAll(() async {
    final font = FontLoader('Inter');
    for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      font.addFont(File('assets/fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await font.load();
  });

  group('le bandeau, en calcul', () {
    final tuesday = DateTime(2026, 12, 22);
    final now = DateTime(2026, 12, 22, 7);
    List<DateTime> week(DateTime monday) => [for (var i = 0; i < 7; i++) DateTime(monday.year, monday.month, monday.day + i)];
    WeekFacts facts(DateTime monday) => weekFacts(sessions: _past(tuesday, 30), activities: _acts, now: now, dates: week(monday));

    test('cette semaine : lundi fait, le reste visé, le dimanche au rang voulu', () {
      final monday = DateTime(2026, 12, 21);
      final b = rankBand(facts: facts(monday), dates: week(monday), saved: null, posted: {'2026-12-23': 120});
      final mon = b.dayOf(monday)!;
      expect(mon.planned, isFalse);
      expect((mon.min, mon.lastWeek, mon.level), (480, 480, 14));
      expect(b.goal, 15, reason: '56 h = rang 14, on vise le suivant');
      expect(b.planned.length, 6);
      expect(b.dayOf(DateTime(2026, 12, 27))!.level, 15);
      expect(b.endLevel, 15);
      expect(b.postedOver.$1, 120);
      // Mêmes efforts que la feuille du téléphone.
      final plan = rankPlan(facts(monday).rule, 15);
      expect([for (final d in b.planned) d.min], [for (final p in plan) p.min]);
    });

    test('un rang visé pour un autre dimanche ne compte plus ; le bon est repris avec ses jours réglés', () {
      final monday = DateTime(2026, 12, 21);
      final old = rankBand(facts: facts(monday), dates: week(monday), saved: const RankGoal(sunday: '2026-12-20', goal: 18), posted: const {});
      expect(old.goal, 15);
      final mine = rankBand(facts: facts(monday), dates: week(monday), saved: const RankGoal(sunday: '2026-12-27', goal: 16, edits: {'2026-12-25': 0}), posted: const {});
      expect(mine.goal, 16);
      expect(mine.dayOf(DateTime(2026, 12, 25))!.min, 0);
    });

    test('la semaine d’après est hors stratégie, la semaine d’avant ne montre que le fait', () {
      final next = rankBand(facts: facts(DateTime(2026, 12, 28)), dates: week(DateTime(2026, 12, 28)), saved: null, posted: const {});
      expect(next.days, isEmpty);
      final prev = rankBand(facts: facts(DateTime(2026, 12, 14)), dates: week(DateTime(2026, 12, 14)), saved: null, posted: const {});
      expect(prev.days.length, 7);
      expect(prev.planned, isEmpty);
      expect(prev.dayOf(DateTime(2026, 12, 14))!.min, 480);
    });

    test('Le minimum : rien à viser, le fait reste', () {
      final monday = DateTime(2026, 12, 21);
      final b = rankBand(facts: facts(monday), dates: week(monday), saved: null, posted: const {}, frozen: true);
      expect(b.planned, isEmpty);
      expect(b.dayOf(monday), isNotNull);
    });
  });

  testWidgets('sur la semaine : choisir le rang, régler un jour, proposer, cliquer dans la grille', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1700, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final today = DateUtils.dateOnly(DateTime.now());
    final sunday = planSunday(today);
    // Le dimanche visé est toujours un jour à venir ; du vendredi au dimanche, il est dans la semaine suivante.
    final next = weekStart(sunday) != weekStart(today);
    final key = ymdOf(sunday);
    final sync = _FakeSync({
      key: DailySchedule(date: key, generatedBy: 'user', blocks: [ScheduleBlock(id: 'b1', startTime: '09:00', durationMin: 120, title: 'GDS', activityId: 'k')]),
    }, _past(today, 30, steady: true));
    RankGoal? saved;
    late StateSetter refresh;
    var minimum = const <MinimumPeriod>[];
    var window = kDefaultDayWindow;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
      home: Scaffold(
        body: StatefulBuilder(builder: (ctx, set) {
          refresh = set;
          return WeekView(
            projects: const [],
            domains: [Domain(id: 'd1', name: 'Travail')],
            sync: sync,
            onOpenProject: (p, {taskId}) {},
            dayStartMin: 0,
            activities: _acts,
            rankReady: true,
            rankGoal: saved,
            minimumPeriods: minimum,
            onRankGoal: (g) => set(() => saved = g),
            window: window,
            onWindow: (w) => set(() => window = w),
          );
        }),
      ),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    if (next) {
      await tester.tap(find.byTooltip('Semaine suivante'));
      await settle();
    }
    String text(String k) => tester.widget<Text>(find.byKey(ValueKey(k))).data!;
    Finder k(String v) => find.byKey(ValueKey(v));
    expect(tester.takeException(), isNull);

    // Le T du dimanche = ses deux heures posées.
    expect(text('week-rank-covered-$key'), '2 h');
    expect(k('week-rank-t-$key'), findsOneWidget);
    final before = text('week-rank-min-$key');

    await tester.tap(k('week-rank-goal-16'));
    await settle();
    expect(saved!.goal, 16);
    expect(saved!.sunday, planYmd(sunday));
    expect(text('week-rank-min-$key'), isNot(before));
    expect(text('week-rank-level-$key'), '16');

    // Régler le dimanche.
    await tester.tap(k('week-rank-day-$key'));
    await settle();
    await tester.tap(k('week-rank-less'));
    await settle();
    expect(saved!.edits.keys, [planYmd(sunday)]);
    expect(saved!.edits.values.single % 30, 0);
    expect(rankFloorMin(16), 64 * 60);
    expect(text('week-rank-end'), 'dimanche : rang 15');

    final dir = Platform.environment['SHOT_DIR'];
    if (dir != null) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/band.png'));
    }

    await tester.tap(k('week-rank-propose'));
    await settle();
    expect(sync.added, isNotEmpty);
    expect(sync.added.every((x) => x.$1 == key), isTrue);
    expect(find.textContaining('posé'), findsWidgets);

    await tester.tap(k('week-rank-even'));
    await settle();
    expect(saved!.edits, isEmpty);

    // La journée active se règle depuis la colonne de droite, par demi-heures.
    await tester.tap(k('week-rank-strip-close'));
    await tester.tap(k('week-window-open'));
    await settle();
    await tester.tap(k('week-window-start-less'));
    await settle();
    expect(window, const DayWindow(7 * 60 + 30, 22 * 60));
    expect(text('week-window-start'), '7:30');
    if (dir != null) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/window.png'));
    }
    await tester.tap(k('week-window-close'));
    await settle();
    expect(k('week-window'), findsNothing);

    // Un clic dans la grille, à droite du bloc posé : le choix s'ouvre à côté.
    sync.added.clear();
    final grid = tester.getRect(k('week-grid'));
    await tester.tapAt(Offset(grid.right - 40, grid.top + 440));
    await settle();
    expect(k('week-pick-block'), findsOneWidget);
    if (dir != null) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/pick.png'));
    }
    await tester.tap(k('pick-k'));
    await settle();
    expect(sync.added.single.$2.activityId, 'k');
    expect(sync.added.single.$1, key);

    // « Composer » : la fenêtre complète, à l'heure et la durée choisies, avec mode et activité.
    sync.added.clear();
    await tester.pump(const Duration(seconds: 8));
    await settle();
    await tester.tapAt(Offset(grid.right - 40, grid.top + 440));
    await settle();
    await tester.tap(k('pick-len-90'));
    await tester.pump();
    await tester.tap(k('pick-compose'));
    await settle();
    expect(k('block-activity'), findsOneWidget);
    expect(k('block-project'), findsOneWidget);
    await tester.tap(k('block-mode-small'));
    await settle();
    if (dir != null) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/compose.png'));
    }
    await tester.ensureVisible(find.text('Ajouter'));
    await tester.tap(find.text('Ajouter'));
    await settle();
    expect((sync.added.single.$1, sync.added.single.$2.timeBlock, sync.added.single.$2.durationMin), (key, 'small', 90));

    // Petit écran d'ordinateur, réglage d'un jour ouvert : tout tient.
    tester.view.physicalSize = const Size(1180, 720);
    await tester.tap(k('week-rank-day-$key'));
    await settle();
    expect(tester.takeException(), isNull);
    if (dir != null) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/small.png'));
    }

    // Replié : les barres partent, les chiffres restent.
    await tester.tap(k('week-rank-fold'));
    await settle();
    expect(k('week-rank-t-$key'), findsNothing);
    expect(text('week-rank-covered-$key'), '2 h');

    // Pendant Le minimum : rien à viser.
    refresh(() => minimum = withMinimumStarted(const [], ymdOf(DateTime.now()), const [], ymdOf(DateTime.now())));
    await settle();
    expect(k('week-rank-frozen'), findsOneWidget);
    expect(k('week-rank-goal-16'), findsNothing);
    expect(tester.takeException(), isNull);

    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

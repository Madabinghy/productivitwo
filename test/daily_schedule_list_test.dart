import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/today_logic.dart';
import 'package:productivitwo_v1/widgets/daily_schedule_view.dart';

ScheduleBlock b(String id, String at, int min, {String? activityId, String? time}) =>
    ScheduleBlock(id: id, startTime: at, durationMin: min, title: id, category: 'personal', activityId: activityId, timeBlock: time);

void main() {
  test('les trous : entre deux blocs, jamais dans le passé, 15 min au moins', () {
    final day = [b('A', '09:00', 60), b('B', '11:30', 30), b('C', '12:10', 60), b('D', '12:00', 180), b('E', '16:00', 30)];
    expect(freeSlots(day), {'B': (start: 600, end: 690), 'E': (start: 900, end: 960)});
    // 10 h 12 : le trou entamé part de 10 h 15 ; à 15 h 50, il reste moins de 15 min.
    expect(freeSlots(day, nowMin: 612)['B'], (start: 615, end: 690));
    expect(freeSlots(day, nowMin: 950), isEmpty);
    // Avant le premier bloc du jour, du temps libre aussi.
    expect(freeSlots(day, nowMin: 480)['A'], (start: 480, end: 540));
  });

  AppLogic logicOf({List<Session>? sessions}) => AppLogic(
      AppState(
          domains: [Domain(id: 'd', name: 'Business', colorValue: 0xFF4FC3F7)],
          activities: [Activity(id: 'k', domainId: 'd', name: 'Kingdom', createdAt: DateTime(2026, 9))],
          sessions: sessions ?? [],
          habitProgress: []),
      () {});

  Future<void> pump(WidgetTester t, AppLogic logic, String date, List<ScheduleBlock> blocks, {void Function(ScheduleBlock)? onLaunch, VoidCallback? onStop}) =>
      t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DailyScheduleView(
                date: date, logic: logic, title: '', onLaunch: onLaunch, onStop: onStop, preview: DailySchedule(date: date, generatedBy: 'user', blocks: blocks)),
          ),
        ),
      ));

  testWidgets('demain : trou visible, nuit jusqu’à sa vraie fin et hors du résumé', (t) async {
    await pump(t, logicOf(), '2099-01-05', [b('Kingdom', '09:00', 60, activityId: 'k'), b('Cours', '11:30', 60), b('Sommeil', '22:00', 480)]);
    expect(find.text('1h30 libre'), findsOneWidget);
    expect(find.text('22:00 → 06:00'), findsOneWidget);
    expect(find.textContaining('2h prévu', findRichText: true), findsOneWidget);
    expect(find.textContaining('0/2 ✓', findRichText: true), findsOneWidget);
    await t.tap(find.text('1h30 libre'));
    await t.pumpAndSettle();
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('Nouveau bloc'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('le bloc en cours se lance, puis s’arrête, sans l’ouvrir', (t) async {
    ScheduleBlock? launched;
    var stopped = 0;
    // 24 h depuis la bascule : en cours quelle que soit l'heure du test.
    final block = b('Avancer', '05:00', 1440, activityId: 'k');
    final idle = logicOf();
    await pump(t, idle, idle.livedTodayYmd, [block], onLaunch: (x) => launched = x, onStop: () => stopped++);
    await t.tap(find.byKey(const ValueKey('block-launch')));
    expect(launched?.id, 'Avancer');
    await t.pumpWidget(const SizedBox());
    final busy = logicOf(sessions: [Session(id: 's', activityId: 'k', startAt: DateTime.now().subtract(const Duration(minutes: 23)))]);
    await pump(t, busy, busy.livedTodayYmd, [block], onLaunch: (x) => launched = x, onStop: () => stopped++);
    expect(find.textContaining('Arrêter · 23 min'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('block-stop')));
    expect(stopped, 1);
    await t.pumpWidget(const SizedBox());
  });
}

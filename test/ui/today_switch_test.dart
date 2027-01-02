import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/launcher_tab_store.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/routines_mode_store.dart';
import 'package:productivitwo_v1/widgets/routine_launcher_sheet.dart';
import 'package:productivitwo_v1/widgets/today_switch.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La bascule « Aujourd'hui | Routines » : la liste prend la place de la page, un chrono n'en fait pas sortir.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LauncherTabStore.resetForTest();
  });

  Activity routine(String id, {int? timer, String? linked}) => Activity(
      id: id,
      domainId: 's',
      name: id,
      role: ActivityRole.generic,
      type: 'habit',
      goalMin: 1,
      habitFreq: HabitFreq.daily,
      habitTarget: 1,
      timerMin: timer,
      linkedActivityId: linked,
      createdAt: DateTime(2026, 1, 1));

  (AppLogic, Widget) app({DateTime? Function()? endsAt}) {
    final st = AppState(
        domains: [Domain(id: 's', name: 'Santé')],
        activities: [
          routine('Lecture', timer: 25),
          routine('Café'),
          for (var i = 0; i < 14; i++) routine('Routine $i'),
        ],
        sessions: [],
        habitProgress: []);
    final logic = AppLogic(st, () {})..dayStartMin = 0;
    var routines = false;
    DateTime? ends;
    final w = MaterialApp(
      home: StatefulBuilder(
        builder: (context, setS) => Scaffold(
          body: TodaySwitch(
            routines: routines,
            onChanged: (v) => setS(() => routines = v),
            count: () => RoutineLauncher.countOf(logic),
            today: const Center(child: Text('la page')),
            routinesPage: RoutineLauncher(
              logic: logic,
              sync: FirestoreSync(),
              bottomPadding: 120,
              countdownEndsAt: ends,
              countdownRoutineId: 'Lecture',
              onNew: () {},
              onChrono: (_) {},
              onTimer: (r) => setS(() {
                logic.start(r.id);
                ends = DateTime.now().add(const Duration(minutes: 25));
              }),
              onStop: () => setS(() {
                logic.stopActive();
                ends = null;
              }),
              onBack: () => setS(() => routines = false),
              onChanged: () => setS(() {}),
            ),
          ),
        ),
      ),
    );
    return (logic, RepaintBoundary(key: const ValueKey('shot'), child: w));
  }

  testWidgets('la liste remplace la page et garde son défilement', (t) async {
    final (_, w) = app();
    await t.pumpWidget(w);
    expect(find.text('la page'), findsOneWidget);
    expect(find.text('Lecture'), findsNothing);
    expect(find.textContaining('16', findRichText: true), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('today-side-routines')));
    await t.pumpAndSettle();
    expect(find.text('la page'), findsNothing);
    expect(find.text('Lecture'), findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(0, -400));
    await t.pumpAndSettle();
    final at = t.state<ScrollableState>(find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first).position.pixels;
    expect(at, greaterThan(100));
    await t.tap(find.byKey(const ValueKey('today-side-today')));
    await t.pumpAndSettle();
    expect(find.text('la page'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('today-side-routines')));
    await t.pumpAndSettle();
    expect(t.state<ScrollableState>(find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first).position.pixels, at);
    expect(t.takeException(), isNull);
  });

  testWidgets('le minuteur se lit sur la ligne, sans quitter la liste', (t) async {
    final (logic, w) = app();
    await t.pumpWidget(w);
    await t.tap(find.byKey(const ValueKey('today-side-routines')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('launcher-timer-Lecture')));
    await t.tap(find.byKey(const ValueKey('launcher-timer-Lecture')));
    await t.pump();
    expect(logic.runningActivity()?.id, 'Lecture');
    expect(find.textContaining('encore 2'), findsOneWidget);
    expect(find.text('la page'), findsNothing);
    await t.tap(find.byKey(const ValueKey('launcher-stop-Lecture')));
    await t.pumpAndSettle();
    expect(logic.runningActivity(), isNull);
    expect(find.byKey(const ValueKey('launcher-timer-Lecture')), findsOneWidget);
  });

  testWidgets('une routine tenue montre son ✓ puis se replie ; tout fait = revenir', (t) async {
    final (logic, w) = app();
    await t.pumpWidget(w);
    await t.tap(find.byKey(const ValueKey('today-side-routines')));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.add_rounded).first);
    await t.pump();
    expect(find.byKey(const ValueKey('launcher-leaving-Café')), findsOneWidget);
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('Café'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('Café'), findsNothing);
    for (final a in logic.state.activities) {
      if (a.id != 'Café') logic.incHabit(a.id, 1, logic.livedToday);
    }
    await t.tap(find.text('Tout'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Focus'));
    await t.pumpAndSettle();
    expect(find.text('16 routines tenues'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('launcher-back')));
    await t.pumpAndSettle();
    expect(find.text('la page'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('le côté choisi est gardé après une relance', () async {
    await RoutinesModeStore.load();
    expect(RoutinesModeStore.on, isFalse);
    await RoutinesModeStore.save(true);
    RoutinesModeStore.on = false; // l'app redémarre
    await RoutinesModeStore.load();
    expect(RoutinesModeStore.on, isTrue);
  });
}

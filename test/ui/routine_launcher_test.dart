import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/widgets/routine_launcher_sheet.dart';
import 'package:productivitwo_v1/widgets/stop_chrono_button.dart';

/// Lanceur de routines (FAB) : l'onglet = à faire par domaine, la feuille = les faites aussi,
/// le + compte une occurrence, la ligne ouvre le compteur.
void main() {
  testWidgets('RoutineLauncher : Focus sans les faites, + = +1, ligne = compteur', (tester) async {
    Activity r(String id, String dom, {int target = 1}) => Activity(
        id: id, domainId: dom, name: id, role: ActivityRole.generic, type: 'habit', goalMin: 1, habitFreq: HabitFreq.daily, habitTarget: target, createdAt: DateTime(2026, 1, 1));
    final st = AppState(
        domains: [Domain(id: 's', name: 'Santé'), Domain(id: 'm', name: 'Musculation')],
        activities: [r('Lecture', 's'), r('Café', 's'), r('Pompes', 'm', target: 20)],
        sessions: [],
        habitProgress: []);
    final logic = AppLogic(st, () {})..dayStartMin = 0;
    logic.incHabit('Café', 1, logic.livedToday);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RoutineLauncher(logic: logic, sync: FirestoreSync(), onNew: () {}, onChrono: (_) {}, onTimer: (_) {}),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Focus'), findsNothing); // plus de choix dans l'onglet
    expect(find.text('Tout'), findsNothing);
    expect(find.text('Café'), findsNothing); // faite : seulement dans la feuille
    expect(find.text('MUSCULATION'), findsOneWidget);
    // Le + des Pompes compte une occurrence tout de suite.
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    expect(logic.state.habitHits.where((h) => h.habitId == 'Pompes').length, 1);
    // Tap sur la ligne = le compteur.
    await tester.tap(find.text('Pompes'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 20'), findsWidgets);
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    expect(find.text('2 / 20'), findsWidgets);
    Navigator.of(tester.element(find.text('2 / 20').last)).pop();
    await tester.pumpAndSettle();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
        floatingActionButton: Builder(
          builder: (context) => AllRoutinesButton(
            onTap: () => showAllRoutines(context,
                logic: logic,
                builder: (_, scroll) => RoutineLauncher(
                    logic: logic, sync: FirestoreSync(), scroll: scroll, everything: true, onNew: () {}, onChrono: (_) {}, onTimer: (_) {})),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fab-all-routines')));
    await tester.pumpAndSettle();
    expect(find.text('Toutes les routines'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget); // la faite, à sa place dans Santé
    // Un changement venu d'ailleurs se lit dans la feuille ouverte.
    logic.incHabit('Pompes', 3, logic.livedToday);
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'5\s/\s20'), findRichText: true), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RoutineLauncher : une routine faite garde − / + sur sa ligne', (tester) async {
    final cafe = Activity(id: 'Café', domainId: 's', name: 'Café', role: ActivityRole.generic, type: 'habit', goalMin: 1, habitFreq: HabitFreq.daily, habitTarget: 1, createdAt: DateTime(2026, 1, 1));
    final st = AppState(domains: [Domain(id: 's', name: 'Santé')], activities: [cafe], sessions: [], habitProgress: []);
    final logic = AppLogic(st, () {})..dayStartMin = 0;
    logic.incHabit('Café', 1, logic.livedToday);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: RoutineLauncher(everything: true, logic: logic, sync: FirestoreSync(), onNew: () {}, onChrono: (_) {}, onTimer: (_) {})),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    expect(logic.state.habitHits.where((h) => h.habitId == 'Café').length, 2);
    await tester.tap(find.byIcon(Icons.remove_rounded).last);
    await tester.pumpAndSettle();
    expect(logic.state.habitHits.where((h) => h.habitId == 'Café').length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RoutineLauncher : − / + sur chaque ligne, appui long = gestes rares', (tester) async {
    final lecture = Activity(id: 'Lecture', domainId: 's', name: 'Lecture', role: ActivityRole.generic, type: 'habit', goalMin: 1, habitFreq: HabitFreq.daily, habitTarget: 3, createdAt: DateTime(2026, 1, 1));
    final st = AppState(domains: [Domain(id: 's', name: 'Santé')], activities: [lecture], sessions: [], habitProgress: []);
    final logic = AppLogic(st, () {})..dayStartMin = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: RoutineLauncher(logic: logic, sync: FirestoreSync(), onNew: () {}, onChrono: (_) {}, onTimer: (_) {})),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    expect(logic.state.habitHits.where((h) => h.habitId == 'Lecture').length, 2);
    await tester.tap(find.byIcon(Icons.remove_rounded).last);
    await tester.pumpAndSettle();
    expect(logic.state.habitHits.where((h) => h.habitId == 'Lecture').length, 1);
    await tester.longPress(find.text('Lecture'));
    await tester.pumpAndSettle();
    expect(find.text('Fiche de la routine'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Pas aujourd\'hui'), 80, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Pas aujourd\'hui'));
    await tester.pumpAndSettle();
    expect(logic.nowDoneSet(logic.livedYmdNow).contains('Lecture'), isTrue);
    await tester.pump(const Duration(seconds: 6));
    expect(tester.takeException(), isNull);
  });
}

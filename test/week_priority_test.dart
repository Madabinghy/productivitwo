import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/week_priority.dart';
import 'package:productivitwo_v1/widgets/active_sides_view.dart';

void main() {
  WeekHours h({required int project, required int well, required int sleep, required int leisure}) => WeekHours(
      activeMin: project + well, wellMin: well, sleepMin: sleep, leisureMin: leisure, prevActiveMin: 0, leavingMin: 0, dayActive: const [], days: const []);
  WeekPriority p(WeekHours x, {int night = 450}) => weekPriority(x, nightTargetMin: night);

  test('actif derrière le sommeil seul : les projets, la détente ne compte pas', () {
    final x = p(h(project: 2017, well: 569, sleep: 3078, leisure: 108));
    expect(x.kind, HoursKind.active);
    expect(x.title, 'Objectif : 8 h 13 sur tes projets');
    expect(x.why, 'Tu passeras alors plus de temps à avancer qu’à dormir.');
  });

  test('bien-être derrière la détente : lui d\'abord, même si l\'actif est aussi en retard', () {
    final x = p(h(project: 2017, well: 569, sleep: 3078, leisure: 720));
    expect(x.kind, HoursKind.well);
    expect(x.title, 'Objectif : 2 h 32 pour toi');
    expect(p(h(project: 4000, well: 60, sleep: 3000, leisure: 60)).minutes, 1);
  });

  test('les deux règles tenues : le temps de détente possible', () {
    final x = p(h(project: 2640, well: 720, sleep: 3078, leisure: 480));
    expect(x.kind, HoursKind.leisure);
    expect(x.title, 'Objectif tenu, profite');
    expect(x.why, 'Tu peux te détendre 4 h sans déséquilibrer ta semaine.');
  });

  test('l\'objectif atteint fait vraiment basculer la règle', () {
    final a = p(h(project: 2017, well: 569, sleep: 3078, leisure: 108));
    expect(p(h(project: 2017 + a.minutes, well: 569, sleep: 3078, leisure: 108)).kind, HoursKind.leisure);
    expect(p(h(project: 2016 + a.minutes, well: 569, sleep: 3078, leisure: 108)).kind, HoursKind.active);
  });

  test('dormir moins ne fait pas gagner', () {
    expect(sleepToBeat(3078, 450), 3078);
    expect(sleepToBeat(1800, 450), 7 * 420);
    expect(p(h(project: 1900, well: 200, sleep: 1800, leisure: 0)).kind, HoursKind.active);
  });

  testWidgets('en haut de la page : le court, et l\'objectif entier au toucher', (t) async {
    final x = h(project: 2017, well: 569, sleep: 3078, leisure: 720);
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: Scaffold(body: SizedBox(width: 190, child: WeekPriorityTitle(h: x, priority: p(x)))))));
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
    expect(find.text('2 h 32 de bien-être', findRichText: true), findsOneWidget);
    await t.tap(find.byType(WeekPriorityTitle));
    await t.pumpAndSettle();
    expect(find.text('Objectif : 2 h 32 pour toi'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('la ligne tient sur un écran étroit, texte agrandi', (t) async {
    final x = h(project: 2017, well: 569, sleep: 3078, leisure: 720);
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: Scaffold(body: SizedBox(width: 290, child: WeekPriorityLine(h: x, priority: p(x)))))));
    expect(find.byKey(const ValueKey('week-priority-title')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

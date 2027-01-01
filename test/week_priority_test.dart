import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart' show rankLevelOf;
import 'package:productivitwo_v1/utils/rank_plan.dart' show DayRule;
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/week_priority.dart';
import 'package:productivitwo_v1/widgets/active_sides_view.dart';

void main() {
  WeekHours h({required int project, required int well, required int sleep, required int leisure, HoursKind now = HoursKind.free, String? name}) => WeekHours(
      activeMin: project + well, wellMin: well, sleepMin: sleep, leisureMin: leisure, prevActiveMin: 0, leavingMin: 0, dayActive: const [], days: const [], nowKind: now, nowName: name);

  // [leaving] = les heures de la semaine passée qui sortent d'ici ce soir ; [left] = ce qu'il reste de la journée.
  DayRule day(WeekHours x, {int leaving = 0, int left = 900}) => DayRule(
      today: DateTime(2026, 12, 31), past: [leaving, x.activeMin - leaving, 0, 0, 0, 0, 0], done: 0, leftMin: left, level: rankLevelOf(x.activeMin));
  WeekPriority p(WeekHours x, {int night = 450, int leaving = 0, int left = 900}) => weekPriority(x, day: day(x, leaving: leaving, left: left), nightTargetMin: night);

  test('actif derrière le sommeil seul : les projets, la détente ne compte pas', () {
    final x = p(h(project: 2017, well: 569, sleep: 3078, leisure: 108));
    expect(x.kind, HoursKind.active);
    expect(x.minutes, 492);
    expect(x.shortTime, '−8 h 12');
    expect(x.why, 'Tu repasseras alors devant ton sommeil.');
  });

  test('bien-être derrière la détente : lui d\'abord, même si l\'actif est aussi en retard', () {
    final x = p(h(project: 2017, well: 569, sleep: 3078, leisure: 720));
    expect(x.kind, HoursKind.well);
    expect(x.title, 'Objectif : 2 h 32 pour toi');
    expect(p(h(project: 4000, well: 60, sleep: 3000, leisure: 60)).minutes, 1);
  });

  test('les deux règles tenues : les projets restent l\'objectif, la détente va en réserve', () {
    final x = p(h(project: 2640, well: 720, sleep: 3078, leisure: 280)); // 56 h actives
    expect((x.kind, x.minutes, x.reserve), (HoursKind.active, 240, 240));
    expect(x.reserveLabel, '4 h de détente en réserve');
    expect(x.why, 'Pour finir la journée au rang 15, en route vers tes 100 h.');
  });

  test('l\'exemple validé : nuits de 7 h, la détente suit le pourcentage de la cible', () {
    WeekPriority e(int hours, {int well = 1200, int leisure = 480}) => p(h(project: hours * 60 - well, well: well, sleep: 49 * 60, leisure: leisure), night: 420);
    expect([for (final x in [45, 50, 65, 80, 100]) e(x).reserve], [0, 90, 261, 432, 660]);
    expect(e(65).reserveWhy, '65 % de ta cible : 12 h 21 gagnées, 8 h déjà prises sur 7 jours.');
    expect(e(45).behind, true);
    expect(leisureEarned(120 * 60, 420), 19 * 60);
    expect(leisureEarned(3900, 600), 0);
  });

  test('jamais plus de détente que de bien-être', () {
    final x = p(h(project: 3300, well: 600, sleep: 49 * 60, leisure: 480), night: 420);
    expect((x.reserve, x.reserveWhy), (120, 'Autant que ton bien-être sur 7 jours (10 h), moins 8 h déjà prises.'));
  });

  test('toute la détente gagnée est prise : plus de réserve, l\'objectif ne bouge pas', () {
    final x = p(h(project: 2375, well: 880, sleep: 3200, leisure: 520));
    expect((x.kind, x.shortTime, x.behind, x.reserve, x.reserveWhy), (HoursKind.active, '−1 h 45', false, 0, ''));
    expect(x.why, 'Pour finir la journée au rang 14, en route vers tes 100 h.');
  });

  test('un seul chiffre pour le rang : celui de ce soir, comme sur la carte', () {
    final x = h(project: 2640, well: 972, sleep: 3000, leisure: 200); // 60 h 12, rang 15
    expect(p(x).shortTime, '−3 h 48');
    final tight = p(x, leaving: 122);
    expect((tight.minutes, tight.why), (110, 'Pour garder le rang 15 ce soir.'));
    final kept = p(x, leaving: 12, left: 60);
    expect((kept.held, kept.title, kept.why), (true, 'Rang 15 gardé ce soir', 'Le rang 16 se jouera un autre jour.'));
    final lost = p(x, leaving: 122, left: 60);
    expect((lost.title, '${lost.shortTime} ${lost.shortPart}', lost.why), ('Rang 14 ce soir', 'Rang 14 ce soir', 'Le rang 15 n’est plus jouable aujourd’hui.'));
    final d = day(x, leaving: 12);
    expect(p(x, leaving: 12).minutes, d.leftFor(16));
  });

  test('à 100 h, la cible est tenue', () {
    final x = p(h(project: 4500, well: 1500, sleep: 3360, leisure: 720));
    expect((x.held, x.title, '${x.shortTime} ${x.shortPart}'), (true, 'Cible tenue', 'Cible tenue'));
  });

  test('l\'objectif atteint fait vraiment basculer la règle', () {
    final a = p(h(project: 2017, well: 569, sleep: 3078, leisure: 108));
    final b = p(h(project: 2017 + a.minutes, well: 569, sleep: 3078, leisure: 108));
    expect((b.behind, b.reserve), (false, 0));
    expect(p(h(project: 2017 + a.minutes + 1, well: 569, sleep: 3078, leisure: 108)).reserve, leisureEarned(3079, 450) - 108);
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
    expect(find.text('−2 h 32 de bien-être', findRichText: true), findsOneWidget);
    await t.tap(find.byType(WeekPriorityTitle));
    await t.pumpAndSettle();
    expect(find.text('Objectif : 2 h 32 pour toi'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('la détente gagnée en petit sous l\'objectif, même sur un écran étroit', (t) async {
    final x = h(project: 2640, well: 720, sleep: 3078, leisure: 280);
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: Scaffold(body: SizedBox(width: 190, child: WeekPriorityTitle(h: x, priority: p(x)))))));
    expect(find.text('−4 h actives', findRichText: true), findsOneWidget);
    expect(find.text('4 h de détente en réserve'), findsOneWidget);
    expect(find.byIcon(Icons.weekend_rounded), findsOneWidget);
    await t.tap(find.byType(WeekPriorityTitle));
    await t.pumpAndSettle();
    expect(find.text('4 h de détente en réserve'), findsNWidgets(2));
    expect(find.text('56 % de ta cible : 8 h 40 gagnées, 4 h 40 déjà prises sur 7 jours.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('le chrono en cours dit s\'il fait baisser l\'objectif', () {
    (String, String)? r(HoursKind k, {int leisure = 108}) => () {
          final x = h(project: 2017, well: 569, sleep: 3078, leisure: leisure, now: k, name: 'Louange');
          return p(x).running(x);
        }();
    expect(r(HoursKind.well), ('Louange', 'compte · bien-être'));
    expect(r(HoursKind.active), ('Louange', 'compte · projets'));
    expect([r(HoursKind.sleep), r(HoursKind.leisure), r(HoursKind.free)], [null, null, null]);
    expect(r(HoursKind.active, leisure: 720), null); // l'objectif est le bien-être
    expect(r(HoursKind.well, leisure: 720), ('Louange', 'compte · bien-être'));
  });

  testWidgets('pendant un chrono : ce qui compte, sous l\'objectif, nom long compris', (t) async {
    final x = h(project: 2640, well: 720, sleep: 3078, leisure: 280, now: HoursKind.well, name: 'Louange et lecture de la Bible du matin');
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: Scaffold(body: SizedBox(width: 300, child: WeekPriorityTitle(h: x, priority: p(x)))))));
    expect(find.byKey(const ValueKey('week-priority-running')), findsOneWidget);
    expect(find.text(' compte · bien-être'), findsOneWidget);
    expect(find.text('4 h de détente en réserve'), findsOneWidget);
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

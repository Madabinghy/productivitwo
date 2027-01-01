import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart' show rankLevelOf;
import 'package:productivitwo_v1/utils/rank_plan.dart' show DayRule;
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/utils/week_priority.dart';
import 'package:productivitwo_v1/widgets/active_sides_view.dart';

void main() {
  WeekHours h({required int project, required int well, required int sleep, required int leisure}) => WeekHours(
      activeMin: project + well, wellMin: well, sleepMin: sleep, leisureMin: leisure, prevActiveMin: 0, leavingMin: 0, dayActive: const [], days: const []);

  // [leaving] = les heures de la semaine passée qui sortent d'ici ce soir ; [left] = ce qu'il reste de la journée.
  DayRule day(WeekHours x, {int leaving = 0, int left = 900}) => DayRule(
      today: DateTime(2026, 12, 31), past: [leaving, x.activeMin - leaving, 0, 0, 0, 0, 0], done: 0, leftMin: left, level: rankLevelOf(x.activeMin));
  WeekPriority p(WeekHours x, {int night = 450, int today = 0, int leaving = 0, int left = 900}) => weekPriority(x, day: day(x, leaving: leaving, left: left), nightTargetMin: night, leisureTodayMin: today);

  test('actif derrière le sommeil seul : les projets, la détente ne compte pas', () {
    final x = p(h(project: 2017, well: 569, sleep: 3078, leisure: 108));
    expect(x.kind, HoursKind.active);
    expect(x.minutes, 492);
    expect(x.shortTime, '−8 h 12');
    expect(x.why, 'Tu repasseras alors devant ton sommeil et ta détente du jour.');
  });

  test('bien-être derrière la détente : lui d\'abord, même si l\'actif est aussi en retard', () {
    final x = p(h(project: 2017, well: 569, sleep: 3078, leisure: 720));
    expect(x.kind, HoursKind.well);
    expect(x.title, 'Objectif : 2 h 32 pour toi');
    expect(p(h(project: 4000, well: 60, sleep: 3000, leisure: 60)).minutes, 1);
  });

  test('les deux règles tenues : les projets restent l\'objectif, la détente va en réserve', () {
    final x = p(h(project: 2640, well: 720, sleep: 3078, leisure: 480));
    expect((x.kind, x.minutes, x.reserve), (HoursKind.active, 240, 240));
    expect(x.reserveLabel, '4 h de détente en réserve');
    expect(x.why, 'Pour finir la journée au rang 15, en route vers tes 100 h.');
  });

  test('le soir du 31 décembre : 25 min, pas 12 h', () {
    final x = p(h(project: 2375, well: 880, sleep: 3200, leisure: 140), today: 30);
    expect((x.kind, x.reserve, x.shortTime, x.shortPart), (HoursKind.active, 25, '−1 h 45', 'de projets'));
  });

  test('la détente du jour prise : les projets jusqu\'au rang suivant, puis le retard s\'il est plus grand', () {
    final x = p(h(project: 2375, well: 880, sleep: 3200, leisure: 170), today: 60);
    expect((x.kind, x.shortTime, x.behind, x.reserve), (HoursKind.active, '−1 h 45', false, 0));
    expect(x.why, 'Pour finir la journée au rang 14, en route vers tes 100 h.');
    final late = p(h(project: 2375, well: 880, sleep: 3200, leisure: 300), today: 190);
    expect((late.minutes, late.behind), (135, true));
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

  test('la détente épargnée s\'ajoute, 4 h au plus par jour', () {
    expect(leisureDayShare(3240, 120 * 6), 120);
    expect(leisureDayShare(3240, 120 * 6 - 50), 170);
    expect(leisureDayShare(3240, 0), 240);
    expect(leisureDayShare(3240, 5000), 120);
    expect(leisureDayShare(4200, 0), 0);
    expect(p(h(project: 3180, well: 1500, sleep: 3240, leisure: 0)).reserve, 240);
  });

  test('jamais au-delà de 68 h de sommeil et détente ; à 100 h, la cible est tenue', () {
    expect(p(h(project: 3180, well: 1500, sleep: 3600, leisure: 450)).reserve, 30);
    expect(p(h(project: 3180, well: 1500, sleep: 3600, leisure: 480)).reserve, 0);
    final x = p(h(project: 4500, well: 1500, sleep: 3360, leisure: 720), today: 60);
    expect((x.held, x.title, '${x.shortTime} ${x.shortPart}'), (true, 'Cible tenue', 'Cible tenue'));
  });

  test('la détente de la journée vécue : une minute comptée une fois, le chrono en cours compris', () {
    final from = DateTime(2026, 12, 31, 5), now = DateTime(2026, 12, 31, 17, 30);
    Session s(String id, DateTime a, DateTime? b) => Session(id: id, activityId: 'jeu', startAt: a, endAt: b);
    final acts = [Activity(id: 'jeu', name: 'Jeux vidéo', domainId: 'd')];
    expect(
        leisureMinSince(from,
            sessions: [s('1', DateTime(2026, 12, 31, 4), DateTime(2026, 12, 31, 5, 20)), s('2', DateTime(2026, 12, 31, 5, 10), DateTime(2026, 12, 31, 5, 30)), s('3', DateTime(2026, 12, 31, 17), null)],
            activities: acts, now: now, leisureIds: {'jeu'}),
        60);
  });

  test('l\'objectif atteint fait vraiment basculer la règle', () {
    final a = p(h(project: 2017, well: 569, sleep: 3078, leisure: 108));
    expect(p(h(project: 2017 + a.minutes, well: 569, sleep: 3078, leisure: 108)).behind, false);
    expect(p(h(project: 2017 + a.minutes + 6, well: 569, sleep: 3078, leisure: 108)).reserve, 6);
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
    final x = h(project: 2640, well: 720, sleep: 3078, leisure: 480);
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: Scaffold(body: SizedBox(width: 190, child: WeekPriorityTitle(h: x, priority: p(x)))))));
    expect(find.text('−4 h de projets', findRichText: true), findsOneWidget);
    expect(find.text('4 h de détente en réserve'), findsOneWidget);
    expect(find.byIcon(Icons.weekend_rounded), findsOneWidget);
    await t.tap(find.byType(WeekPriorityTitle));
    await t.pumpAndSettle();
    expect(find.text('4 h de détente en réserve'), findsNWidgets(2));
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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart';
import 'package:productivitwo_v1/utils/guerilla.dart' show kGuerillaKind;
import 'package:productivitwo_v1/utils/offensive.dart' show kOffensiveKind;
import 'package:productivitwo_v1/widgets/mode_glyph.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/badges_logic.dart';
import 'package:productivitwo_v1/utils/dashboard_tiles.dart';
import 'package:productivitwo_v1/utils/stakes.dart';
import 'package:productivitwo_v1/utils/badge_today.dart' show TodayFacts, RoutineToday;
import 'package:productivitwo_v1/widgets/dashboard_tiles.dart';

ScheduleBlock _b(String id, String start, int dur, {String status = 'pending', String? title}) =>
    ScheduleBlock(id: id, startTime: start, durationMin: dur, title: title ?? id, category: 'project', status: status);

void main() {
  final today = DateTime(2026, 10, 29);

  test('sans programme, ou une fois passé : ce qui a été fait aujourd’hui', () {
    const none = ProgramTile(value: 'Rien de prévu', sub: 'x', strip: []);
    final t = programDoneTile([('Lecture', 25), ('Guitare', 60), ('Café', 0)], otherwise: none);
    expect(t.value, '1h25 aujourd’hui');
    expect(t.sub, 'Guitare, Lecture');
    expect(t.strip.map((p) => p.durationMin), [60, 25]);
    expect(programDoneTile(const [], otherwise: none).value, 'Rien de prévu');
    final blocks = [_b('Cours', '09:00', 60), _b('Sommeil', '22:00', 420)];
    expect(programStillRuns(blocks, 9 * 60 + 30), isTrue);
    expect(programStillRuns(blocks, 11 * 60), isFalse, reason: 'le Sommeil ne retient pas la tuile');
  });

  test('un objectif arrivé à son terme se conclut', () {
    expect(objectivesTile(const [], ended: 0), isNull);
    expect(objectivesTile(const [], ended: 1)!.value, '1 à conclure');
    expect(objectivesTile([('Lire', .9)], ended: 2)!.sub, '2 à conclure · tous au rythme');
  });

  test('PROGRAMME : blocs vivants, faits, en cours et ensuite', () {
    final t = programTile([
      _b('Café', '07:00', 30, status: 'done'),
      _b('Contenu', '14:00', 120),
      _b('Séance CM', '16:30', 60),
      _b('Sauté', '10:00', 30, status: 'skipped'),
    ], 14 * 60 + 20)!;
    // Le bloc en cours en titre, « faits / total » dans le coin, jusqu'à quand et la suite dessous.
    expect(t.value, 'Contenu');
    expect(t.badge, '1 / 3');
    expect(t.strip.map((p) => p.mark), [TileMark.on, TileMark.current, TileMark.off]);
    expect(t.sub, 'fin 16:00 · puis 16:30');
    expect(programTile(const [], 600), isNull);
  });

  test('PROGRAMME : le bloc de la nuit n’est ni compté, ni dessiné, ni annoncé', () {
    final sleep = Activity(id: 'dodo', name: 'Sommeil', domainId: 'd');
    final blocks = [
      _b('Café', '07:00', 30, status: 'done'),
      _b('Contenu', '14:00', 120, status: 'done'),
      _b('Sommeil', '22:00', 420),
    ];
    final t = programTile(blocks, 19 * 60 + 37)!;
    expect(t.value, 'Tout est fait');
    expect(t.badge, '2 / 2');
    expect(t.strip.map((p) => p.mark), [TileMark.on, TileMark.on]);
    expect(t.sub, 'plus rien de prévu aujourd’hui');
    // Reconnu aussi par son activité, quel que soit le titre du bloc ; une sieste reste un bloc comme un autre.
    final byActivity = programTile([
      _b('Café', '07:00', 30, status: 'done'),
      ScheduleBlock(id: 'n', startTime: '22:00', durationMin: 420, title: 'Au lit', category: 'personal', status: 'pending', activityId: 'dodo'),
      _b('Sieste', '13:00', 20),
    ], 12 * 60, activities: {'dodo': sleep})!;
    expect(byActivity.value, 'Sieste');
    expect(byActivity.badge, '1 / 2');
    expect(byActivity.sub, 'prochain bloc à 13:00');
    // Rien d'autre que la nuit : pas de tuile calculée.
    expect(programTile([_b('Sommeil', '22:00', 420)], 600), isNull);
  });

  test('ROUTINES et OBJECTIFS', () {
    final r = routinesTile(done: 9, total: 18, toDoNow: ['Lire la Bible', 'Lecture', 'Pompes'], momentLabel: 'cet après-midi', seriesRunning: 3)!;
    expect(r.value, '9 / 18');
    expect(r.badge, '🔥 3');
    expect(r.sub, '3 à faire cet après-midi · Lire la Bible, Lecture…');
    final o = objectivesTile([('90 kg', .57), ('Bible', 1.0), ('Budget', 0.0), ('Lecture', null)], readingsDue: 1)!;
    expect(o.value, '2 / 4 au rythme');
    expect(o.badge, isNull);
    expect(o.sub, '1 relevé à noter · Budget à 0 %, 90 kg à 57 %');
  });

  test('ACTIONS : visées aujourd’hui, faites, la première ouverte en tête', () {
    final p = Project(id: 'p', title: 'Pro', startDate: DateTime(2026, 9, 1), createdBy: 'u', tasks: [
      ProjectTask(id: 't', title: 'T', startDate: DateTime(2026, 10, 1), actions: [
        TaskAction(id: 'a', title: 'Envoyer le devis', focusDate: today),
        TaskAction(id: 'b', title: 'Relire', focusDate: today, done: true),
        TaskAction(id: 'c', title: 'Plus tard', focusDate: DateTime(2026, 11, 2)),
      ]),
    ]);
    final t = actionsTile(projects: [p], activities: const [], today: today)!;
    expect(t.value, '2 visées');
    expect(t.sub, '1 faite · Envoyer le devis en tête');
  });

  test('BADGES et écran « Badges en jeu » : palier ce soir, série à sauver, proches', () {
    final def = BadgeDef(id: 'serie-L', family: BadgeFamily.routines, name: 'Lecture', symbol: 'flame', tiers: kRoutineTiers, unit: 'j', subjectId: 'L');
    final far = BadgeDef(id: 'actions', family: BadgeFamily.routines, name: 'Actions', symbol: 'x', tiers: const [500], unit: '', subjectId: 'x');
    final deck = BadgeDeck([BadgeState(def: def, level: 0, value: 2), BadgeState(def: far, level: 0, value: 305)]);
    final g = StakeGesture(key: 'routine:L', kind: StakeGestureKind.routine, title: 'Lecture', costMin: 5);
    final g2 = StakeGesture(key: 'routine:B', kind: StakeGestureKind.routine, title: 'Bible', costMin: 5);
    final board = StakeBoard(top: [
      Stake(g, const [StakeGain(kind: StakeGainKind.tierTonight, label: 'palier 3 j ce soir', weight: 50, sourceId: 'serie-L')]),
      Stake(g2, const [StakeGain(kind: StakeGainKind.seriesTonight, label: 'série 2 j → se perd ce soir', losesTonight: true, weight: 32, sourceId: 'serie-B')]),
    ]);
    final t = badgesTile(deck, board)!;
    expect(t.label, 'BADGES');
    expect(t.value, '1 carte');
    expect(t.sub, 'ce soir : Lecture 3 j · 1 série à sauver');
    expect(t.warn, isFalse);
    expect(t.badge, isNull);
    expect(t.fan, isEmpty);
    final d = badgesInPlay(board, deck);
    expect(d.losing.length, 1);
    expect(d.tiers.length, 1);
    expect(d.tierCards['serie-L']?.level, 1);
    expect(d.near.map((b) => b.def.id), ['actions']); // Lecture est déjà en jeu
  });

  test('COLLECTION : les séries à sauver sont nommées', () {
    final a = BadgeDef(id: 'serie-L', family: BadgeFamily.routines, name: 'Lecture', symbol: 'flame', tiers: kRoutineTiers, unit: 'j', subjectId: 'L');
    final b = BadgeDef(id: 'serie-R', family: BadgeFamily.routines, name: 'Ranger', symbol: 'flame', tiers: kRoutineTiers, unit: 'j', subjectId: 'R');
    final deck = BadgeDeck([BadgeState(def: a, level: 2, value: 12), BadgeState(def: b, level: 1, value: 4)]);
    Stake lose(String k, String id) => Stake(StakeGesture(key: k, kind: StakeGestureKind.routine, title: k, costMin: 5),
        [StakeGain(kind: StakeGainKind.seriesTonight, label: 'se perd ce soir', losesTonight: true, weight: 32, sourceId: id)]);
    final t = badgesTile(deck, StakeBoard(top: [lose('routine:L', 'serie-L'), lose('routine:R', 'serie-R')]))!;
    expect(t.value, '2 séries');
    expect(t.sub, 'à sauver ce soir : Lecture 12 j, Ranger 4 j');
    expect(t.warn, isTrue);
  });

  test('COLLECTION : rien en jeu ce soir → les cartes de l’éventail sont nommées', () {
    final a = BadgeDef(id: 'sniper', family: BadgeFamily.discipline, name: 'Sniper', symbol: 'crosshair', tiers: const [1, 5, 15]);
    final b = BadgeDef(id: 'metro', family: BadgeFamily.days, name: 'Métronome', symbol: 'metronome', tiers: const [5, 20, 50, 100]);
    final deck = BadgeDeck([BadgeState(def: a, level: 3, value: 15), BadgeState(def: b, level: 1, value: 6)]);
    final t = badgesTile(deck, const StakeBoard(top: []))!;
    expect(t.value, '2 cartes');
    expect(t.sub, startsWith('Sniper '));
    expect(t.sub, contains('Métronome '));
  });

  Widget host(Widget child, {double width = 344}) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: Center(child: SizedBox(width: width, child: child)))));

  Rect box(WidgetTester t, String l) => t.getRect(find.ancestor(of: find.text(l), matching: find.byType(Material)).first);

  testWidgets('les tuiles s’affichent et ouvrent leur vue ; plus de titre de section', (t) async {
    var opened = '';
    await t.pumpWidget(host(DashboardTiles(
      program: programTile([_b('Contenu', '14:00', 120)], 14 * 60 + 20),
      routines: routinesTile(done: 1, total: 2, toDoNow: const ['Lecture'], momentLabel: 'ce soir'),
      onRoutines: () => opened = 'routines',
    )));
    expect(find.text('TON TABLEAU DE BORD'), findsNothing);
    expect(find.text('PROGRAMME'), findsOneWidget);
    // Le trait « maintenant » de la bande, dans le bloc en cours.
    expect(find.byKey(const Key('program-now')), findsOneWidget);
    await t.tap(find.text('ROUTINES'));
    expect(opened, 'routines');
    expect(t.takeException(), isNull);
  });

  testWidgets('grille : six tuiles égales, deux par rangée, dans l’ordre Programme · Discipline · Parole · Objectifs · Badges · mode', (t) async {
    var opened = '';
    await t.pumpWidget(host(DashboardTiles(
      program: programTile([_b('Deep work Maths 6e, la suite du chapitre', '09:00', 150), _b('Cours', '14:00', 60)], 10 * 60),
      perfect: const DashTile(label: 'DISCIPLINE', value: 'Il manque 6', sub: '4 routines · 2 blocs', mini: [TileMark.on, TileMark.off]),
      actions: const DashTile(label: 'PAROLE', value: '1 / 3 tenue', sub: 'encore 2 · Envoyer le devis à la mairie', mini: [TileMark.on, TileMark.off, TileMark.off]),
      objectives: const DashTile(label: 'OBJECTIFS', value: '2 / 3 au rythme', sub: 'Budget à 40 %', mini: [TileMark.on, TileMark.on, TileMark.warn]),
      badges: const DashTile(label: 'BADGES', value: '3 séries', sub: 'à sauver ce soir : Lecture 12 j, Pompes 7 j +1', warn: true),
      modeTile: Material(key: const Key('mode-tile'), child: InkWell(onTap: () => opened = 'mode', child: const Center(child: ModeGlyph(kind: kGuerillaKind, size: 50, color: Colors.green)))),
      onPerfect: () => opened = 'perfect',
    )));
    await t.pump();
    final labels = ['PROGRAMME', 'DISCIPLINE', 'PAROLE', 'OBJECTIFS', 'BADGES'];
    final boxes = [for (final l in labels) box(t, l), t.getRect(find.byKey(const Key('mode-tile')))];
    for (final b in boxes) {
      expect(b.width, closeTo(168, .5));
      expect(b.height, closeTo(boxes.first.height, .5));
      expect(b.height, greaterThanOrEqualTo(100));
    }
    // Deux par rangée, de gauche à droite puis de haut en bas.
    for (var i = 0; i < 6; i += 2) {
      expect(boxes[i].top, closeTo(boxes[i + 1].top, .5));
      expect(boxes[i + 1].left, greaterThan(boxes[i].right));
      if (i > 0) expect(boxes[i].top, greaterThan(boxes[i - 1].bottom));
    }
    // Tout tient en trois rangées de 100 et deux écarts de 8.
    expect(boxes.last.bottom - boxes.first.top, closeTo(316, 1));
    // La valeur en ambre quand des séries se perdent ce soir.
    expect(t.widget<Text>(find.text('3 séries')).style!.color, const Color(0xFFF2A93B));
    await t.tap(find.text('DISCIPLINE'));
    expect(opened, 'perfect');
    await t.tap(find.byKey(const Key('mode-tile')));
    expect(opened, 'mode');
    expect(t.takeException(), isNull);
  });

  testWidgets('grille : une tuile seule en fin de grille prend toute la largeur ; l’escalier de la remontée tient', (t) async {
    await t.pumpWidget(host(DashboardTiles(
      program: const ProgramTile(value: 'Rien de prévu', sub: 'touche pour voir le programme et ajouter un bloc', strip: []),
      perfect: const DashTile(label: 'REMONTÉE', badge: 'jour 2', value: '1 / 4 ravivées', sub: 'ravive une série aujourd’hui', mini: [TileMark.on, TileMark.current, TileMark.off, TileMark.off], stairs: true),
      objectives: const DashTile(label: 'OBJECTIFS', value: '1 / 1 au rythme', sub: 'tous au rythme'),
    )));
    expect(box(t, 'OBJECTIFS').width, closeTo(344, .5));
    expect(box(t, 'OBJECTIFS').top, greaterThan(box(t, 'PROGRAMME').bottom));
    expect(box(t, 'REMONTÉE').height, closeTo(box(t, 'PROGRAMME').height, .5));
    expect(find.byKey(const ValueKey('tile-step-3')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('carte de la jauge en tête : le rang à gauche (titre = l\'onglet des rangs, dessous = la stratégie), la jauge à droite (tap = les 7 jours)', (t) async {
    t.view.physicalSize = const Size(800, 3200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    logic.metaLoaded = true;
    logic.hoursRankTop = 18;
    // 72 h 11 actives, 52 min sortent d'ici demain : rang 18, 41 min à refaire pour le garder.
    const h = WeekHours(
        activeMin: 72 * 60 + 11, wellMin: 120, sleepMin: 52 * 60, prevActiveMin: 0, leavingMin: 52, dayActive: [], days: [], pastKind: HoursKind.active, pastName: 'Coder');
    await t.pumpWidget(host(DashboardTiles(
      hero: WeekHoursHero(logic: logic, hours: h),
      program: const ProgramTile(value: 'Rien de prévu', sub: 'touche pour voir le programme', strip: []),
      perfect: const DashTile(label: 'DISCIPLINE', value: 'Il manque 3', sub: 'routines'),
    )));
    await t.pump();
    final hero = t.getRect(find.byKey(const Key('hours-hero')));
    expect(hero.width, closeTo(344, .5));
    expect(hero.height, lessThanOrEqualTo(420));
    expect(hero.bottom, lessThan(box(t, 'PROGRAMME').top));
    String text(String k) => t.widget<Text>(find.byKey(ValueKey(k))).data!;
    expect(text('rank-tile-level'), '7 JOURS · RANG 18');
    expect(text('rank-tile-name'), 'Forgeron irrécupérable');
    // Aucun chrono dans ce test : la journée ne peut plus garder le rang.
    expect(text('rank-tile-status'), 'Ce soir, rang 0 si tu t\'arrêtes là');
    expect(text('rank-tile-next'), 'le rang 19 se jouera un autre jour');
    expect(find.byKey(const ValueKey('hours-sides')), findsOneWidget);
    // La jauge à droite du rang, tout le temps tracé et ce qui tournait il y a 7 jours.
    final gauge = find.byKey(const Key('hours-tile'));
    expect(t.getRect(gauge).left, greaterThan(t.getRect(find.byKey(const ValueKey('rank-tile-name'))).right));
    expect(find.descendant(of: gauge, matching: find.byType(WeekHoursGauge)), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('hours-tile-tracked'))).data, '124 h');
    expect(find.descendant(of: find.byKey(const Key('hours-tile-past')), matching: find.text('il y a 7 jours Coder', findRichText: true)), findsOneWidget);
    expect(
        find.byTooltip('Tes 7 derniers jours · 124 h tracées sur 168 h, dont 72 h actives · rang 18, Forgeron irrécupérable · maintenant : aucun chrono'
            ' · demain si rien : 71 h actives · −52 min · demain à fond : 95 h actives · +23 h 08 · il y a 7 jours : Projets · Coder'),
        findsOneWidget);
    // Le titre du rang ouvre la liste des 25 rangs, le reste la stratégie.
    await t.tap(find.byKey(const ValueKey('rank-tile-name')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('rank-row-18')), findsOneWidget);
    expect(find.byKey(const ValueKey('rank-week')), findsNothing);
    expect(find.byKey(const ValueKey('rank-plan-end')), findsNothing);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('rank-tile')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('rank-plan-end')), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await t.tap(gauge);
    await t.pumpAndSettle();
    expect(find.text('OÙ VA TON TEMPS'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('carte de la jauge : rien il y a 7 jours, détente en cours, texte agrandi : rien ne déborde', (t) async {
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    logic.metaLoaded = true;
    const calm = WeekHours(activeMin: 62 * 60, wellMin: 0, sleepMin: 0, prevActiveMin: 0, leavingMin: 0, dayActive: [], days: []);
    await t.pumpWidget(host(WeekHoursHero(logic: logic, hours: calm)));
    await t.pump();
    expect(find.descendant(of: find.byKey(const Key('hours-tile-past')), matching: find.text('il y a 7 jours rien', findRichText: true)), findsOneWidget);
    const chill = WeekHours(
        activeMin: 62 * 60, wellMin: 0, sleepMin: 0, leisureMin: 300, prevActiveMin: 0, leavingMin: 0, dayActive: [], days: [], nowKind: HoursKind.leisure, nowName: 'Jeux vidéo');
    await t.pumpWidget(host(WeekHoursHero(logic: logic, hours: chill)));
    await t.pump();
    expect(find.byTooltip(RegExp('maintenant : Détente')), findsOneWidget);
    // Texte agrandi : la carte grandit, rien ne déborde.
    await t.pumpWidget(MediaQuery(data: const MediaQueryData(textScaler: TextScaler.linear(1.4)), child: host(WeekHoursHero(logic: logic, hours: calm))));
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('ModeGlyph : shuriken, percée, viseur', (t) async {
    await t.pumpWidget(const MaterialApp(home: Row(children: [
      ModeGlyph(kind: kGuerillaKind, size: 24, color: Colors.green),
      ModeGlyph(kind: kOffensiveKind, size: 24, color: Colors.orange),
      ModeGlyph(kind: 'sniper', size: 24, color: Colors.blue),
    ])));
    await t.pump();
    expect(find.byIcon(Icons.gps_fixed), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('« Badges en jeu » en feuille : en-tête des fiches, pas de Scaffold', (t) async {
    final scroll = ScrollController();
    await t.pumpWidget(MaterialApp(
        home: Material(
            child: BadgesInPlayScreen(data: const BadgesInPlay([], [], [], []), sheetScroll: scroll))));
    expect(find.text('Badges en jeu'), findsOneWidget);
    expect(find.text('0 aujourd’hui'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
  });

  test('PROJETS : le projet du moment, puis le suivant quand on le passe', () {
    Project behind(String id, String title, int lateTasks) => Project(id: id, title: title, startDate: DateTime(2026, 9, 1), createdBy: 'u', tasks: [
          for (var i = 0; i < lateTasks; i++)
            ProjectTask(id: '$id-t$i', title: 'T$i', startDate: DateTime(2026, 10, 1), endDate: DateTime(2026, 10, 20), actions: [TaskAction(id: '$id-a$i', title: 'Faire $i')]),
          ProjectTask(id: '$id-ok', title: 'Fait', startDate: DateTime(2026, 10, 1), endDate: DateTime(2026, 10, 20), status: 'done'),
        ]);
    final a = behind('a', 'Alpha', 1), b = behind('b', 'Bravo', 3);
    final first = projectsTile([a, b], today)!;
    final second = projectsTile([a, b], today, skipped: {first.targetId!})!;
    expect(first.targetId, isNotNull);
    expect(second.targetId, isNot(first.targetId));
    expect(second.sub, contains('sur le plan'));
    final none = projectsTile([a, b], today, skipped: {'a', 'b'})!;
    expect(none.targetId, isNull);
    expect(none.sub, 'tous passés pour aujourd’hui');
  });

  test('tuile DISCIPLINE (la journée parfaite) : ce qui manque (plus de braises depuis 2026-11-07)', () {
    Activity r(String id) => Activity(id: id, domainId: 'd', name: id, role: ActivityRole.generic, type: 'habit', goalMin: 1, habitFreq: HabitFreq.daily, habitTarget: 1, createdAt: DateTime(2026, 1, 1));
    final facts = TodayFacts(
      ymd: '2026-10-29',
      now: DateTime(2026, 10, 29, 13),
      routines: [RoutineToday(r('Pompes'), 1, 1), RoutineToday(r('Cuisiner'), 0, 1)],
      blocks: [_b('Café', '07:00', 30, status: 'done'), _b('Contenu', '15:00', 60)],
    );
    final t = perfectDayTile(facts)!;
    expect(t.label, 'DISCIPLINE'); // seul le titre a changé, pas le contenu
    expect(t.value, 'Il manque 2');
    expect(t.sub, 'Cuisiner · 1 bloc');
    expect(t.badge, isNull);
    expect(t.mini, [TileMark.on, TileMark.on, TileMark.off, TileMark.off]);
    final done = TodayFacts(ymd: '2026-10-29', now: DateTime(2026, 10, 29, 20), routines: [RoutineToday(r('Pompes'), 1, 1)]);
    expect(perfectDayTile(done)!.sub, 'tout est tenu');
    expect(perfectDayTile(null), isNull);
  });
}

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
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart';

ScheduleBlock _b(String id, String start, int dur, {String status = 'pending', String? title}) =>
    ScheduleBlock(id: id, startTime: start, durationMin: dur, title: title ?? id, category: 'project', status: status);

void main() {
  final today = DateTime(2026, 10, 29);

  test('PROGRAMME : blocs vivants, faits, en cours et ensuite', () {
    final t = programTile([
      _b('Café', '07:00', 30, status: 'done'),
      _b('Contenu', '14:00', 120),
      _b('Séance CM', '16:30', 60),
      _b('Sauté', '10:00', 30, status: 'skipped'),
    ], 14 * 60 + 20)!;
    expect(t.value, '3 blocs · 1 fait');
    expect(t.strip.map((p) => p.mark), [TileMark.on, TileMark.current, TileMark.off]);
    expect(t.sub, 'en cours : Contenu jusqu’à 16:00 · ensuite : Séance CM 16:30');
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
    expect(t.value, '2 blocs · 2 faits');
    expect(t.strip.map((p) => p.mark), [TileMark.on, TileMark.on]);
    expect(t.sub, 'plus rien de prévu aujourd’hui');
    // Reconnu aussi par son activité, quel que soit le titre du bloc ; une sieste reste un bloc comme un autre.
    final byActivity = programTile([
      _b('Café', '07:00', 30, status: 'done'),
      ScheduleBlock(id: 'n', startTime: '22:00', durationMin: 420, title: 'Au lit', category: 'personal', status: 'pending', activityId: 'dodo'),
      _b('Sieste', '13:00', 20),
    ], 12 * 60, activities: {'dodo': sleep})!;
    expect(byActivity.value, '2 blocs · 1 fait');
    expect(byActivity.sub, 'prochain : Sieste 13:00');
    // Rien d'autre que la nuit : pas de tuile calculée.
    expect(programTile([_b('Sommeil', '22:00', 420)], 600), isNull);
  });

  test('ROUTINES et OBJECTIFS', () {
    final r = routinesTile(done: 9, total: 18, toDoNow: ['Lire la Bible', 'Lecture', 'Pompes'], momentLabel: 'cet après-midi', seriesRunning: 3)!;
    expect(r.value, '9 / 18');
    expect(r.badge, '🔥 3');
    expect(r.sub, '3 à faire cet après-midi · Lire la Bible, Lecture…');
    final o = objectivesTile([('90 kg', .57), ('Bible', 1.0), ('Budget', 0.0), ('Lecture', null)], readingsDue: 1)!;
    expect(o.value, '2 / 4');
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
    expect(t.value, '1 carte ce soir');
    expect(t.sub, 'Lecture 3 j · 1 série à sauver');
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
    expect(t.value, '2 séries à sauver');
    expect(t.sub, 'Lecture 12 j, Ranger 4 j');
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

  testWidgets('les tuiles s’affichent et ouvrent leur vue', (t) async {
    var opened = '';
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardTiles(
      program: programTile([_b('Contenu', '14:00', 120)], 14 * 60 + 20),
      routines: routinesTile(done: 1, total: 2, toDoNow: const ['Lecture'], momentLabel: 'ce soir'),
      onRoutines: () => opened = 'routines',
    )))));
    expect(find.text('TON TABLEAU DE BORD'), findsOneWidget);
    expect(find.text('PROGRAMME'), findsOneWidget);
    await t.tap(find.text('ROUTINES'));
    expect(opened, 'routines');
  });

  testWidgets('mobile : Journée parfaite en pleine largeur, Collection à gauche, Objectifs et Actions empilés', (t) async {
    var opened = '';
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardTiles(
      perfect: const DashTile(label: 'JOURNÉE PARFAITE', value: 'Il manque 3', sub: 'routines'),
      perfectWide: true,
      badges: const DashTile(label: 'COLLECTION', value: 'v', sub: 's\ns\ns\ns'),
      objectives: const DashTile(label: 'OBJECTIFS', value: 'v', sub: 's'),
      actions: const DashTile(label: 'ACTIONS', value: 'v', sub: 's'),
      onPerfect: () => opened = 'perfect',
    )))));
    final perfectBox = t.getSize(find.ancestor(of: find.text('JOURNÉE PARFAITE'), matching: find.byType(Material)).first);
    final smallBox = t.getSize(find.ancestor(of: find.text('OBJECTIFS'), matching: find.byType(Material)).first);
    expect(perfectBox.width, greaterThan(smallBox.width * 1.8));
    Rect box(String l) => t.getRect(find.ancestor(of: find.text(l), matching: find.byType(Material)).first);
    expect(box('OBJECTIFS').left, greaterThan(box('COLLECTION').right));
    expect(box('ACTIONS').top, greaterThan(box('OBJECTIFS').bottom));
    expect(box('ACTIONS').bottom, closeTo(box('COLLECTION').bottom, 1));
    expect(box('OBJECTIFS').top, closeTo(box('COLLECTION').top, 1));
    expect(find.text('RECUL'), findsNothing);
    await t.tap(find.text('JOURNÉE PARFAITE'));
    expect(opened, 'perfect');
  });

  testWidgets('tuile du rang : sous Objectifs, à droite de Collection ; Actions passe dessous ; tap = tous les rangs', (t) async {
    t.view.physicalSize = const Size(800, 3200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    logic.metaLoaded = true;
    logic.hoursRankTop = 18;
    // 72 h 11 actives, 52 min sortent d'ici demain : rang 18, 41 min à refaire pour le garder.
    const h = WeekHours(activeMin: 72 * 60 + 11, basicMin: 0, sleepMin: 0, prevActiveMin: 0, leavingMin: 52, dayActive: [], days: []);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardTiles(
      perfect: const DashTile(label: 'JOURNÉE PARFAITE', value: 'Il manque 3', sub: 'routines'),
      perfectWide: true,
      badges: const DashTile(label: 'BADGES', value: 'v', sub: 's'),
      objectives: const DashTile(label: 'OBJECTIFS', value: 'v', sub: 's'),
      actions: const DashTile(label: 'ACTIONS', value: 'v', sub: 's'),
      rankTile: HoursRankTile(logic: logic, h: h),
    )))));
    Rect box(String l) => t.getRect(find.ancestor(of: find.text(l), matching: find.byType(Material)).first);
    final rank = t.getRect(find.byKey(const ValueKey('rank-tile')));
    expect(box('OBJECTIFS').left, greaterThan(box('BADGES').right));
    expect(rank.left, closeTo(box('OBJECTIFS').left, 1));
    expect(rank.top, greaterThan(box('OBJECTIFS').bottom));
    expect(rank.bottom, closeTo(box('BADGES').bottom, 1));
    // Actions n'a plus de place à droite : pleine largeur, dessous.
    expect(box('ACTIONS').top, greaterThan(box('BADGES').bottom));
    expect(box('ACTIONS').width, greaterThan(rank.width * 1.8));
    String text(String k) => t.widget<Text>(find.byKey(ValueKey(k))).data!;
    expect(text('rank-tile-level'), 'RANG 18 SUR 25');
    expect(text('rank-tile-name'), 'Machine de guerre');
    expect(text('rank-tile-next'), 'encore 3 h 49');
    expect(text('rank-tile-next-level'), 'rang 19');
    expect(text('rank-tile-keep'), '41 min pour le garder');
    await t.tap(find.byKey(const ValueKey('rank-tile')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('rank-row-25')), findsOneWidget);
    expect(find.byKey(const ValueKey('rank-row-18')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('tuile du rang : sans Collection ni Actions, à côté d\'Objectifs ; rang qui tient tout seul', (t) async {
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    logic.metaLoaded = true;
    const h = WeekHours(activeMin: 62 * 60, basicMin: 0, sleepMin: 0, prevActiveMin: 0, leavingMin: 0, dayActive: [], days: []);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardTiles(
      perfectWide: true,
      objectives: const DashTile(label: 'OBJECTIFS', value: 'v', sub: 's'),
      rankTile: HoursRankTile(logic: logic, h: h),
    )))));
    final rank = t.getRect(find.byKey(const ValueKey('rank-tile')));
    final obj = t.getRect(find.ancestor(of: find.text('OBJECTIFS'), matching: find.byType(Material)).first);
    expect(rank.left, greaterThan(obj.right));
    expect(rank.top, closeTo(obj.top, 1));
    expect(t.widget<Text>(find.byKey(const ValueKey('rank-tile-keep'))).data, 'rang gardé demain');
    expect(t.takeException(), isNull);
  });

  testWidgets('tuile de la jauge : carrée, à droite de Programme, la jauge et les heures actives ; tap = la feuille des 7 jours', (t) async {
    t.view.physicalSize = const Size(800, 3200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    const h = WeekHours(
        activeMin: 62 * 60, basicMin: 120, sleepMin: 52 * 60, leisureMin: 5 * 60, prevActiveMin: 0, leavingMin: 0, dayActive: [], days: [],
        nowKind: HoursKind.leisure, nowName: 'Jeux vidéo', pastKind: HoursKind.active, pastName: 'Coder');
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardTiles(
      program: const ProgramTile(value: 'Rien de prévu', sub: 'touche pour voir le programme', strip: []),
      perfect: const DashTile(label: 'JOURNÉE PARFAITE', value: 'Il manque 3', sub: 'routines'),
      perfectWide: true,
      hoursTile: WeekHoursTile(logic: logic, hours: h),
    )))));
    await t.pump();
    final tile = find.byKey(const Key('hours-tile'));
    expect(t.getSize(tile).width, 104);
    expect(t.getSize(tile).height, greaterThanOrEqualTo(104));
    expect(t.getTopLeft(tile).dx, greaterThan(t.getTopLeft(find.text('PROGRAMME')).dx));
    expect(t.getTopLeft(tile).dy, lessThan(t.getTopLeft(find.text('JOURNÉE PARFAITE')).dy));
    // La jauge, en haut ce qui tournait il y a 7 jours et, sous l'aiguille, les heures actives des 7 jours ; le
    // détail est en infobulle.
    expect(find.descendant(of: tile, matching: find.byType(Text)), findsNWidgets(3));
    expect(find.descendant(of: tile, matching: find.text('62 h')), findsOneWidget);
    // Le rang, en pastille dorée dans le coin : un toutes les 4 h actives.
    expect(t.widget<Text>(find.byKey(const Key('hours-tile-rank'))).data, '15');
    expect(find.descendant(of: find.byKey(const Key('hours-tile-past')), matching: find.text('Coder')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.byType(WeekHoursGauge)), findsOneWidget);
    expect(find.byTooltip('Tes 7 derniers jours · 62 h actives · rang 15, Pilier indispensable · maintenant : Détente · Jeux vidéo · il y a 7 jours : Actif · Coder'), findsOneWidget);
    await t.tap(tile);
    await t.pumpAndSettle();
    expect(find.text('Tes 7 derniers jours'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('tuile des 168 h : sans chrono, demain si rien et demain à fond en petit', (t) async {
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    final h = WeekHours(
        activeMin: 79 * 60, basicMin: 120, sleepMin: 52 * 60, prevActiveMin: 0, leavingMin: 9 * 60 + 6, dayActive: const [], days: const []);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardTiles(
      program: const ProgramTile(value: 'Rien de prévu', sub: 'touche pour voir le programme', strip: []),
      hoursTile: WeekHoursTile(logic: logic, hours: h),
    )))));
    await t.pump();
    final tile = find.byKey(const Key('hours-tile'));
    expect(find.descendant(of: tile, matching: find.text('79 h')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('↘70  ·  ↗94', findRichText: true)), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('hours-tile-past')), matching: find.text('rien')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('tuile du mode : carrée, à droite de Journée parfaite, icône seule', (t) async {
    var ran = false;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardTiles(
      perfect: const DashTile(label: 'JOURNÉE PARFAITE', value: 'Il manque 3', sub: 'routines'),
      perfectWide: true,
      modeTile: InkWell(key: const Key('mode-tile'), onTap: () => ran = true, child: const Center(child: ModeGlyph(kind: kGuerillaKind, size: 56, color: Colors.green))),
    )))));
    await t.pump();
    final tile = t.getSize(find.byKey(const Key('mode-tile')));
    expect(tile.width, 104);
    expect(tile.height, greaterThanOrEqualTo(104));
    expect(t.getTopLeft(find.byKey(const Key('mode-tile'))).dx, greaterThan(t.getTopLeft(find.text('JOURNÉE PARFAITE')).dx));
    await t.tap(find.byKey(const Key('mode-tile')));
    expect(ran, isTrue);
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

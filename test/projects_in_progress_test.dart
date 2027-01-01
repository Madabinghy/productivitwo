import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/utils/progress_bricks.dart';
import 'package:productivitwo_v1/utils/project_moment.dart';
import 'package:productivitwo_v1/utils/projects_in_progress.dart';
import 'package:productivitwo_v1/utils/projects_today.dart';
import 'package:productivitwo_v1/widgets/goals_view.dart';
import 'package:productivitwo_v1/widgets/project_progress_view.dart';
import 'package:productivitwo_v1/widgets/projects_in_progress_view.dart';
import 'package:productivitwo_v1/widgets/status_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime(2027, 1, 1, 15);
TaskAction act(String t, {int? min, bool done = false, DateTime? focus}) =>
    TaskAction(id: t, title: t, done: done, doneAt: done ? now : null, estimatedMin: min)..focusDate = focus;
ProjectTask task(String id, List<TaskAction> a, {DateTime? start, DateTime? end}) =>
    ProjectTask(id: id, title: id, startDate: start ?? DateTime(2026, 12, 1), endDate: end, actions: a);
Project proj(String id, List<ProjectTask> t, {DateTime? end}) =>
    Project(id: id, title: id, domainId: 'd', createdBy: 'test', startDate: DateTime(2026, 12, 1), tasks: t)..endDate = end;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await inter.load();
    final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  });

  test('trois projets en cours au plus : démarrer passe en premier, le dernier attend', () {
    const f = ProjectFocus(later: {'d'});
    final s = f.started('d', ['a', 'b', 'c']);
    expect(s.current, ['d', 'a', 'b']);
    expect(s.later, isEmpty);
    expect(f.resumed('e', ['a', 'b', 'c']).current, ['a', 'b', 'c']);
    final p = s.postponed('a', s.current!);
    expect(p.current, ['d', 'b']);
    expect(ProjectFocus.from(p.toJson()).toJson(), p.toJson());
    expect(ProjectFocus.from(null).current, isNull);
  });

  test('sans choix, celui qui a le plus avancé est en cours ; les autres attendent, sans retard réclamé', () {
    final late = DateTime(2026, 12, 20);
    final all = [for (final id in ['a', 'b', 'c']) proj(id, [task('t$id', [act('x$id')], end: late)])];
    final ranked = rankProjectMoments(all, const [], now);
    final own = splitOwn(ranked, const ProjectFocus(), const {}, all: all, doneWeek: {'b': 2});
    expect([for (final m in own.current) m.project.id], ['b']);
    expect({for (final m in own.waiting) m.project.id}, {'a', 'c'});
    final today = todayActions(projects: all, activities: const [], today: now, noLateFrom: {'a', 'c'});
    expect([for (final x in today) x.action.id], ['xb']);
    // Un projet de travail garde son calendrier : ni en cours, ni en attente.
    expect(splitOwn(ranked, const ProjectFocus(), const {'b': 'work'}, all: all).waiting.map((m) => m.project.id), isNot(contains('b')));
    // Rien en cours, c'est permis.
    expect(splitOwn(ranked, const ProjectFocus(current: []), const {}, all: all).current, isEmpty);
  });

  test('pour démarrer : le chrono, la visée, l\'entamée, puis la plus courte', () {
    final p = proj('p', [
      task('t', [act('long', min: 90), act('court', min: 10), act('fait', min: 5, done: true), act('visée', min: 60, focus: now)]),
      task('plus tard', [act('futur', min: 1)], start: DateTime(2027, 2, 1)),
    ]);
    expect([for (final x in starterActions(p, now)) x.action.id], ['visée', 'court', 'long']);
    expect(starterActions(p, now, running: {'long'}).first.action.id, 'long');
    expect(openActionCount(p), 4);
  });

  test('reprendre : les dates repartent d\'aujourd\'hui et s\'annulent', () {
    final p = proj('p', [
      task('t1', [act('a')], start: DateTime(2026, 12, 20), end: DateTime(2026, 12, 23)),
      task('t2', [act('b')], start: DateTime(2026, 12, 24), end: DateTime(2027, 1, 5)),
    ], end: DateTime(2026, 12, 23));
    expect(projectsToResume([p], [p], const ProjectFocus(), now), [p]);
    expect(projectsToResume([p], [p], const ProjectFocus(later: {'p'}), now), isEmpty);
    final undo = restartDates(p, now);
    expect(oldestLate(p, now), isNull);
    expect(p.tasks.first.endDate, DateTime(2027, 1, 4));
    expect(p.tasks[1].startDate, DateTime(2027, 1, 5));
    expect(p.endDate!.isBefore(p.tasks[1].endDate!), isFalse);
    undo();
    expect(p.tasks.first.endDate, DateTime(2026, 12, 23));
    expect(p.endDate, DateTime(2026, 12, 23));
  });

  test('les séances passées se clôturent sans cocher leurs actions', () {
    ProjectTask t(String title, DateTime d, List<TaskAction> a) => ProjectTask(id: title, title: title, startDate: d, endDate: d, groupLabel: 'S1', actions: a);
    final d = DateTime(2026, 12, 9);
    final p = proj('cours', [t('📝 Préparer', d, [act('fiche')]), t('🎯 Séance', d, []), t('✅ Clôturer', d, [])]);
    final list = sessionsToClose([p], now);
    expect(list.length, 1);
    expect(monthsOf(list), 'décembre');
    final undo = closeSession(list.single);
    expect(p.tasks.every((t) => t.status == 'done'), isTrue);
    expect(p.tasks.first.actions.single.done, isFalse);
    expect(sessionsToClose([p], now), isEmpty);
    undo();
    expect(sessionsToClose([p], now).length, 1);
  });

  test('le temps passé, sans la nuit ni les repas', () {
    final acts = [for (final n in ['Rénovation', 'Sommeil', 'Repas', 'Code']) Activity(id: n, domainId: 'd', name: n)];
    Session s(String id, DateTime a, int min) => Session(id: '$id$a', activityId: id, startAt: a, endAt: a.add(Duration(minutes: min)));
    final list = projectTime(acts, [
      s('Rénovation', DateTime(2026, 12, 31, 8), 570),
      s('Code', DateTime(2026, 12, 30, 8), 30),
      s('Sommeil', DateTime(2026, 12, 30, 22), 400),
      s('Repas', DateTime(2026, 12, 30, 12), 40),
      s('Code', DateTime(2026, 12, 1, 8), 300),
    ], DateTime(2026, 12, 26, 5), now);
    expect([for (final x in list) (x.activity.id, x.min)], [('Rénovation', 570), ('Code', 30)]);
  });

  Future<void> capture(WidgetTester t, GlobalKey key, String name) async {
    final dir = Platform.environment['SHOT_DIR'];
    if (dir == null) return;
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final b = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
    });
  }

  Widget app(GlobalKey key, Widget home) => RepaintBoundary(
      key: key,
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
              useMaterial3: true,
              fontFamily: 'Inter',
              scaffoldBackgroundColor: const Color(0xFF0E1512),
              colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5BC98C), brightness: Brightness.dark, primary: const Color(0xFF5BC98C))),
          home: home));

  testWidgets('la grande carte et les lignes sur un petit écran', (t) async {
    t.view.physicalSize = const Size(750, 1624);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final key = GlobalKey();
    final log = <String>[];
    final p = proj('Publier l\'app et commencer à coacher', [
      task('1', [act('a', done: true)])..status = 'done',
      for (final i in [2, 3, 4, 5]) task('$i', [act('$i')]),
    ]);
    await t.pumpWidget(app(
        key,
        Scaffold(
            appBar: AppBar(title: const Text('Projets'), centerTitle: false),
            body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
              ResumeBanner(count: 2, onTap: () => log.add('reprendre')),
              const ListSectionTitle('EN COURS'),
              CurrentProjectCard(
                title: p.title,
                sub: 'Objectif : le 31 janvier · 1 / 5 tâches · +1 en 7 jours',
                bricks: LiveBricks(row: projectBricks(p, now)),
                starter: 'Écrire le message pour trois anciens coachés',
                minutes: 10,
                next: 'Ensuite : Faire les captures de la fiche · 20 min',
                onStart: () => log.add('commencer'),
                onDone: () => log.add('fait'),
                onOther: () => log.add('autre'),
                onOpen: () => log.add('ouvrir'),
                onLongPress: () {},
                onLater: () => log.add('plus tard'),
              ),
              const ListSectionTitle('AUSSI EN COURS · 3 AU PLUS'),
              ProjectLineCard(title: 'Rénovation du salon', sub: 'Poncer le mur du fond', icon: Icons.play_arrow_rounded, label: '1 h', onLabel: () {}, onTap: () {}, onLongPress: () {}),
              const ListSectionTitle('PROCHAINS PROJETS · 2'),
              ProjectLineCard(title: 'Organiser mes quiz', sub: '1 action', label: 'Démarrer', onLabel: () => log.add('démarrer'), onTap: () {}, onLongPress: () {}),
              ProjectLineCard(title: 'Préparer ma demande', sub: '3 actions', label: 'Démarrer', onLabel: () {}, onTap: () {}, onLongPress: () {}),
            ]))));
    await t.pumpAndSettle();
    await capture(t, key, 'en-cours');
    await t.tap(find.byKey(const ValueKey('current-start')));
    await t.tap(find.byKey(const ValueKey('current-other')));
    await t.tap(find.byKey(const ValueKey('current-done')));
    await t.tap(find.byKey(const ValueKey('resume-projects')));
    await t.tap(find.text('Démarrer').first);
    await t.tap(find.byKey(const ValueKey('current-more')));
    await t.pumpAndSettle();
    await t.tap(find.text('Plus tard'));
    await t.pumpAndSettle();
    expect(log, ['commencer', 'autre', 'fait', 'reprendre', 'démarrer', 'plus tard']);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('reprendre : un projet à la fois, puis les séances, avec retour', (t) async {
    t.view.physicalSize = const Size(750, 1400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final key = GlobalKey();
    final log = <String>[];
    final d = DateTime(2026, 11, 20);
    ProjectTask s(String title, String g, DateTime d) => ProjectTask(id: '$title$g', title: title, startDate: d, endDate: d, groupLabel: g, actions: []);
    final work = proj('Cours', [s('🎯 Séance A', 'A', d), s('🎯 Séance B', 'B', DateTime(2026, 12, 9))]);
    VoidCallback say(String x) {
      log.add(x);
      return () => log.add('annule $x');
    }

    await t.pumpWidget(app(
        key,
        ResumeProjectsScreen(
          projects: [
            proj('Organiser mes quiz', [task('q', [act('a')], end: DateTime(2026, 12, 23))], end: DateTime(2026, 12, 23)),
            proj('Préparer ma demande', [task('r', [act('b')], end: DateTime(2026, 12, 24))]),
          ],
          sessions: sessionsToClose([work], now),
          today: now,
          onResume: (p) => say('reprend ${p.id}'),
          onLater: (p) => say('plus tard ${p.id}'),
          onDone: (p) => say('fini ${p.id}'),
          onClose: (l) => say('clôt ${l.length}'),
        )));
    await t.pumpAndSettle();
    expect(find.text('Prévu pour le 23 décembre · 1 action ouverte'), findsOneWidget);
    await capture(t, key, 'reprendre');
    await t.tap(find.byKey(const ValueKey('resume-go')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('resume-back')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('resume-later')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('resume-done')));
    await t.pumpAndSettle();
    expect(find.text('2 séances de novembre et décembre'), findsOneWidget);
    await capture(t, key, 'seances');
    await t.tap(find.byKey(const ValueKey('sessions-choose')));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('sessions-close')));
    await t.pumpAndSettle();
    expect(find.text('C\'est à jour'), findsOneWidget);
    expect(log, ['reprend Organiser mes quiz', 'annule reprend Organiser mes quiz', 'plus tard Organiser mes quiz', 'fini Préparer ma demande', 'clôt 1']);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('l\'onglet entier : un projet en cours, démarrer, reprendre, les deux côtés', (t) async {
    t.view.physicalSize = const Size(750, 3000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    UiSounds.debugOnPlay = (_) {};
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final real = DateTime.now();
    DateTime ago(int d) => real.subtract(Duration(days: d));
    final key = GlobalKey();
    final site = proj('Publier mon app', [task('Textes', [act('Écrire la fiche', min: 10), act('Faire les captures', min: 20)], end: real.add(const Duration(days: 20)))]);
    site.tasks.first.actions.add(TaskAction(id: 'déjà', title: 'déjà', done: true, doneAt: real));
    final quiz = proj('Organiser mes quiz', [task('q', [act('Trier les quiz')], end: ago(9))], end: ago(9));
    ProjectTask s(String title, int d) => ProjectTask(id: title, title: title, startDate: ago(d), endDate: ago(d), groupLabel: 'S', actions: []);
    final work = proj('Cours', [s('📝 Préparer', 31), s('🎯 Séance', 30), s('✅ Clôturer', 30)]);
    final state = AppState(habitProgress: [], activities: [Activity(id: 'r', domainId: 'd', name: 'Rénovation')], sessions: [], domains: [Domain(id: 'd', name: 'Maison', colorValue: 0xFFF0B35C)]);
    state.sessions.add(Session(id: 's', activityId: 'r', startAt: ago(1).subtract(const Duration(minutes: 570)), endAt: ago(1)));
    late StateSetter set;
    var ready = false;
    final logic = AppLogic(state, () {
      if (ready) set(() {});
    });
    final all = [quiz, site, work];
    await t.pumpWidget(app(key, StatefulBuilder(builder: (_, x) {
      set = x;
      return GoalsView(preview: all, domains: state.domains, activities: state.activities, sessions: state.sessions, logic: logic);
    })));
    await t.pumpAndSettle();
    ready = true;
    expect(t.widget<CurrentProjectCard>(find.byType(CurrentProjectCard)).title, 'Publier mon app');
    expect(find.text('Écrire la fiche'), findsOneWidget);
    expect(find.text('9 h 30 de Rénovation'), findsOneWidget);
    expect(find.text('1 projet a des dates dépassées'), findsOneWidget);
    await capture(t, key, 'onglet');
    await t.tap(find.byKey(const ValueKey('current-other')));
    await t.pumpAndSettle();
    expect(t.widget<CurrentProjectCard>(find.byType(CurrentProjectCard)).starter, 'Faire les captures');

    // Démarrer, puis annuler : les dates et la place reviennent.
    await t.tap(find.text('Démarrer'));
    await t.pumpAndSettle();
    expect(t.widget<CurrentProjectCard>(find.byType(CurrentProjectCard)).title, 'Organiser mes quiz');
    expect(find.byKey(const ValueKey('also-Publier mon app')), findsOneWidget);
    expect(oldestLate(quiz, real), isNull);
    await t.tap(find.text('Annuler'));
    await t.pumpAndSettle();
    expect(oldestLate(quiz, real), isNotNull);
    expect(t.widget<CurrentProjectCard>(find.byType(CurrentProjectCard)).title, 'Publier mon app');

    await t.tap(find.byKey(const ValueKey('resume-projects')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('resume-later')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('sessions-close')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('resume-end')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('resume-projects')), findsNothing);
    expect(work.tasks.every((x) => x.status == 'done'), isTrue);
    expect(logic.projectFocus.later, {'Organiser mes quiz'});

    await t.tap(find.byKey(const ValueKey('projects-side-work')));
    await t.pumpAndSettle();
    expect(find.byType(CurrentProjectCard), findsNothing);
    expect(find.byKey(const ValueKey('week-spent')), findsNothing);
    await t.pump(const Duration(seconds: 7));
    await t.pumpAndSettle();
    UiSounds.debugOnPlay = null;
    expect(t.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/work_split.dart';
import 'package:productivitwo_v1/widgets/work_sessions_section.dart';

void main() {
  final today = DateTime(2026, 12, 9);
  ProjectTask task(String title, DateTime day, String iid, String role, List<TaskAction> actions) =>
      ProjectTask(title: title, startDate: day.subtract(const Duration(days: 2)), endDate: day, actions: actions)
        ..interventionId = iid
        ..interventionRole = role;
  Project cours(String title, String session, DateTime day, String time, {String? parent, int prepDone = 0}) => Project(
        title: title,
        startDate: DateTime(2026, 9, 1),
        createdBy: 'u',
        parentProjectId: parent,
        tasks: [
          task('📝 Préparer', day, title, 'prep', [TaskAction(title: 'Écrire le déroulé', done: prepDone > 0), TaskAction(title: 'Relire', done: prepDone > 1)]),
          task('🎯 Séance', day, title, 'session', [TaskAction(title: 'Dérouler')]),
        ],
        interventions: [ProjectIntervention(id: title, title: session, date: day, startTime: time, endTime: '16:00')],
      );

  testWidgets('Mon travail : les séances par client, l\'état de la préparation, la prochaine à préparer', (t) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final cherubins = Project(title: 'Les Chérubins', startDate: DateTime(2026, 9, 1), createdBy: 'u');
    final maths = cours('Maths', 'Mathématiques 6e / 5e', DateTime(2026, 12, 10), '12:45', parent: cherubins.id, prepDone: 2);
    final techno = cours('Techno', 'Technologie 5e', DateTime(2026, 12, 10), '15:00', parent: cherubins.id, prepDone: 1);
    final sof = cours('Sof', 'Outils collaboratifs', DateTime(2026, 12, 15), '08:30');
    final sessions = workSessions([cherubins, maths, techno, sof], today);
    WorkSession? opened;
    ProjectSide? picked;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(padding: const EdgeInsets.all(16), children: [
      ProjectSideSwitch(side: ProjectSide.work, ownCount: 3, sessionCount: sessions.length, onChanged: (s) => picked = s),
      WorkSessionsSection(sessions: sessions, until: workWindow(today).to, onOpen: (s) => opened = s),
    ]))));
    expect(find.text('Mes projets · 3', findRichText: true), findsOneWidget);
    expect(find.text('Mon travail · 3 séances', findRichText: true), findsOneWidget);
    expect(find.text('SÉANCES · 3'), findsOneWidget);
    expect(find.text('2 à préparer'), findsOneWidget);
    expect(find.text('Cette semaine et la suivante · jusqu\'au dim. 20 déc.'), findsOneWidget);
    expect(find.byKey(const ValueKey('work-past')), findsNothing);
    expect(find.text('Les Chérubins'), findsOneWidget);
    expect(find.text('Mathématiques 6e / 5e'), findsOneWidget);
    expect(find.text('jeu. 10'), findsNWidgets(2));
    expect(find.text('prête'), findsOneWidget);
    expect(find.text('1 / 2 préparé'), findsOneWidget);
    expect(find.text('dans 6 j'), findsOneWidget);
    // Le bouton ouvre la préparation de la première séance qui n'est pas prête.
    await t.tap(find.byKey(const ValueKey('work-prepare-next')));
    expect(opened!.session.title, 'Technologie 5e');
    expect(opened!.taskToOpen.title, '📝 Préparer');
    await t.tap(find.text('Mathématiques 6e / 5e'));
    expect(opened!.taskToOpen.title, '🎯 Séance');
    await t.tap(find.byKey(const ValueKey('projects-side-own')));
    expect(picked, ProjectSide.own);
    expect(t.takeException(), isNull);
  });

  testWidgets('aucune séance : la section le dit, pas de bouton', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: WorkSessionsSection(sessions: const [], onOpen: (_) {}))));
    expect(find.text('Aucune séance cette semaine ni la suivante.'), findsOneWidget);
    expect(find.byKey(const ValueKey('work-prepare-next')), findsNothing);
  });

  testWidgets('séances d\'avant la fenêtre : une ligne « à clôturer » qui se déplie', (t) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final vieille = cours('Maths', 'Fractions du 3 déc', DateTime(2026, 12, 3), '12:45');
    final demain = cours('Techno', 'Technologie 5e', DateTime(2026, 12, 10), '15:00');
    final all = [vieille, demain];
    WorkSession? opened;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(padding: const EdgeInsets.all(16), children: [
      WorkSessionsSection(
          sessions: workSessions(all, today), past: pastWorkSessions(all, today), until: workWindow(today).to, onOpen: (s) => opened = s),
    ]))));
    expect(find.text('SÉANCES · 1'), findsOneWidget);
    expect(find.text('1 séance passée à clôturer'), findsOneWidget);
    expect(find.text('Fractions du 3 déc'), findsNothing);
    await t.tap(find.byKey(const ValueKey('work-past')));
    await t.pump();
    expect(find.text('Fractions du 3 déc'), findsOneWidget);
    await t.tap(find.text('Fractions du 3 déc'));
    expect(opened!.session.title, 'Fractions du 3 déc');
    expect(t.takeException(), isNull);
  });
}

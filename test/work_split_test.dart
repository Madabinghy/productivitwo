import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/work_split.dart';

void main() {
  final today = DateTime(2026, 12, 9);
  TaskAction act(String title, {bool done = false}) => TaskAction(title: title, done: done);

  ProjectTask task(String title, DateTime day, {String? iid, String? role, List<TaskAction>? actions, String status = 'pending'}) =>
      ProjectTask(title: title, startDate: day.subtract(const Duration(days: 2)), endDate: day, actions: actions, status: status)
        ..interventionId = iid
        ..interventionRole = role;

  /// Un projet avec une séance native le [day] : préparation (2 actions), séance, clôture.
  Project withSession(String title, DateTime day, {String? parent, int prepDone = 0, String time = '09:00', String id = 's1'}) => Project(
        title: title,
        startDate: DateTime(2026, 9, 1),
        createdBy: 'u',
        parentProjectId: parent,
        tasks: [
          task('📝 Préparer', day, iid: id, role: 'prep', actions: [act('Écrire le déroulé', done: prepDone > 0), act('Imprimer les fiches', done: prepDone > 1)]),
          task('🎯 Séance', day, iid: id, role: 'session', actions: [act('Dérouler')]),
          task('Saisir les notes', DateTime(2026, 12, 11), actions: [act('Saisir les notes du trimestre')]),
        ],
        interventions: [ProjectIntervention(id: id, title: 'Technologie 5e', date: day, startTime: time, endTime: '10:00')],
      );

  Project plain(String title, {String? parent, bool milestone = false}) => Project(
        title: title,
        startDate: DateTime(2026, 9, 1),
        createdBy: 'u',
        parentProjectId: parent,
        tasks: [
          ProjectTask(title: 'Écrire la règle', startDate: DateTime(2026, 12, 1), endDate: DateTime(2026, 12, 12), actions: [act('Écrire')]),
          if (milestone) ProjectTask(title: 'V1 livrée', startDate: DateTime(2026, 12, 20), isMilestone: true),
        ],
      );

  test('un projet à séances est du travail ; un projet à simple jalon reste un projet', () {
    final cours = withSession('Technologie', DateTime(2026, 12, 10));
    final app = plain('Productivitwo', milestone: true);
    final all = [cours, app];
    expect(sideOf(cours, all), ProjectSide.work);
    expect(sideOf(app, all), ProjectSide.own);
    expect(hasSessions(app), isFalse);
  });

  test('un dossier client : tous ses projets suivent, même celui sans séance', () {
    final folder = Project(title: 'Les Chérubins', startDate: DateTime(2026, 9, 1), createdBy: 'u');
    final cours = withSession('Technologie', DateTime(2026, 12, 10), parent: folder.id);
    final admin = plain('Administratif', parent: folder.id);
    final maison = plain('Rénovation');
    final all = [folder, cours, admin, maison];
    expect(sideOf(admin, all), ProjectSide.work);
    expect(sideOf(folder, all), ProjectSide.work);
    expect(sideOf(maison, all), ProjectSide.own);
    // En une passe : les mêmes réponses.
    final map = sidesOf(all);
    expect(map[admin.id], ProjectSide.work);
    expect(map[maison.id], ProjectSide.own);
    expect(sidesOf(all, overrides: {folder.id: kSideOwn})[cours.id], ProjectSide.own);
  });

  test('le choix à la main gagne : pour le projet, sinon pour son dossier', () {
    final folder = Project(title: 'Les Chérubins', startDate: DateTime(2026, 9, 1), createdBy: 'u');
    final cours = withSession('Technologie', DateTime(2026, 12, 10), parent: folder.id);
    final admin = plain('Administratif', parent: folder.id);
    final app = plain('Productivitwo');
    final all = [folder, cours, admin, app];
    expect(sideOf(app, all, overrides: {app.id: kSideWork}), ProjectSide.work);
    expect(sideOf(cours, all, overrides: {folder.id: kSideOwn}), ProjectSide.own);
    expect(sideOf(admin, all, overrides: {folder.id: kSideOwn, admin.id: kSideWork}), ProjectSide.work);
    expect(parseProjectSides({'a': 'work', 'b': 'own', 'c': 'autre', 'd': 3}), {'a': 'work', 'b': 'own'});
    expect(parseProjectSides(null), isEmpty);
  });

  test('les séances à venir : par date puis heure, rangées par client, état de la préparation', () {
    final cherubins = Project(title: 'Les Chérubins', startDate: DateTime(2026, 9, 1), createdBy: 'u');
    final techno = withSession('Technologie', DateTime(2026, 12, 10), parent: cherubins.id, prepDone: 1, time: '15:00', id: 'a');
    final maths = withSession('Mathématiques', DateTime(2026, 12, 10), parent: cherubins.id, prepDone: 2, time: '12:45', id: 'b');
    final sof = withSession('Outils collaboratifs', DateTime(2026, 12, 15), id: 'c');
    final loin = withSession('Dans un mois', DateTime(2027, 1, 20), id: 'd');
    final retard = withSession('Oubliée', DateTime(2026, 12, 7), id: 'e');
    final all = [cherubins, techno, maths, sof, loin, retard, plain('Productivitwo')];
    final list = workSessions(all, today);
    expect([for (final s in list) s.project.title], ['Oubliée', 'Mathématiques', 'Technologie', 'Outils collaboratifs']);
    expect(list[0].late, isTrue);
    expect(list[0].whenLabel, 'en retard');
    expect(list[1].prepared, isTrue);
    expect(list[1].prepLabel, 'prête');
    expect(list[1].whenLabel, 'demain');
    expect(list[2].prepared, isFalse);
    expect(list[2].prepLabel, 'à imprimer');
    expect(list[2].taskToOpen.title, '📝 Préparer');
    expect(list[1].taskToOpen.title, '🎯 Séance');
    expect(list[3].prepLabel, '0 / 2 préparé');
    expect(list[3].whenLabel, 'dans 6 j');
    final by = sessionsByClient(list);
    expect([for (final g in by) g.$1.title], ['Oubliée', 'Les Chérubins', 'Outils collaboratifs']);
    expect(by[1].$2.length, 2);
    expect(nextToPrepare(list)!.project.title, 'Oubliée');
  });

  test('la fenêtre : du lundi de cette semaine au dimanche de la suivante, elle avance le lundi', () {
    expect(workWindow(DateTime(2026, 12, 9)), (from: DateTime(2026, 12, 7), to: DateTime(2026, 12, 20)));
    expect(workWindow(DateTime(2026, 12, 13, 23)), (from: DateTime(2026, 12, 7), to: DateTime(2026, 12, 20)));
    expect(workWindow(DateTime(2026, 12, 14)), (from: DateTime(2026, 12, 14), to: DateTime(2026, 12, 27)));
    // Passage d'un mois et d'une année à l'autre.
    expect(workWindow(DateTime(2026, 12, 30)), (from: DateTime(2026, 12, 28), to: DateTime(2027, 1, 10)));
  });

  test('hors fenêtre : une séance d\'avant ce lundi est « à clôturer », une séance d\'après n\'est pas listée', () {
    final vieille = withSession('Avant ce lundi', DateTime(2026, 12, 4), id: 'a');
    final plusVieille = withSession('Il y a un mois', DateTime(2026, 11, 9), id: 'b');
    final lundi = withSession('Lundi de cette semaine', DateTime(2026, 12, 7), id: 'c');
    final dernier = withSession('Dimanche prochain', DateTime(2026, 12, 20), id: 'd');
    final apres = withSession('Lundi d\'après', DateTime(2026, 12, 21), id: 'e');
    final all = [vieille, plusVieille, lundi, dernier, apres];
    expect([for (final s in workSessions(all, today)) s.project.title], ['Lundi de cette semaine', 'Dimanche prochain']);
    // Les plus récentes d'abord.
    expect([for (final s in pastWorkSessions(all, today)) s.project.title], ['Avant ce lundi', 'Il y a un mois']);
    // Le lundi suivant, la fenêtre avance : la séance du 21 entre, celle du 7 passe « à clôturer ».
    final next = DateTime(2026, 12, 14);
    expect([for (final s in workSessions(all, next)) s.project.title], ['Dimanche prochain', 'Lundi d\'après']);
    expect(pastWorkSessions(all, next).first.project.title, 'Lundi de cette semaine');
  });

  test('au fil de l\'eau : la prochaine action hors séance de chaque projet de travail', () {
    final techno = withSession('Technologie', DateTime(2026, 12, 10));
    final app = plain('Productivitwo');
    final flow = flowWork([techno, app], today);
    expect(flow.length, 1);
    expect(flow.single.action.title, 'Saisir les notes du trimestre');
    expect(flow.single.project.title, 'Technologie');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/claude_link.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart';

void main() {
  automationTests();
  final now = DateTime(2026, 9, 30, 12, 14);
  final blocks = [
    ScheduleBlock(startTime: '08:30', durationMin: 240, title: 'Cléa Numérique', gcalEventId: 'g1'),
    ScheduleBlock(startTime: '12:00', durationMin: 120, title: 'Contenu'),
    ScheduleBlock(startTime: '14:00', durationMin: 45, title: 'Pause', status: 'deleted'),
    ScheduleBlock(startTime: '19:30', durationMin: 75, title: 'Dîner'),
  ];

  test('URL claude.ai/new avec le prompt encodé', () {
    final u = claudeNewUri('Réorganise ma journée');
    expect(u.host, 'claude.ai');
    expect(u.path, '/new');
    expect(u.queryParameters['q'], 'Réorganise ma journée');
  });

  test('prompt après parenthèse : décalage, agenda protégé, fin de journée réelle', () {
    final p = reorganizeAfterAsidePrompt(
        date: '2026-09-30', now: now, block: blocks[1], activityName: 'Vaisselle',
        todayBlocks: blocks, shiftedTo: '12:30');
    expect(p, contains('Il est 12:14'));
    expect(p, contains('décaler « Contenu » (120 min) à 12:30'));
    expect(p, contains('Cléa Numérique 08:30 → 12:30'));
    expect(p, contains('jusqu\'à 20:45'));
    expect(p, isNot(contains('Pause'))); // bloc supprimé ignoré
  });

  test('prompt retards : liste + échéances', () {
    final p = replanOverduePrompt(date: '2026-09-30', now: now, todayBlocks: const [], overdue: [
      (task: 'Réserver la salle', project: 'Séminaire', due: DateTime(2026, 9, 25)),
    ]);
    expect(p, contains('« Réserver la salle » (Séminaire, échéance 25/09)'));
    expect(p, contains('pas de rendez-vous Google Agenda'));
  });
}

void automationTests() {
  test('automatisations : deux tâches, consigne agenda seulement si sync native', () {
    final plain = claudeAutomations(gcalNative: false);
    expect(plain.map((a) => a.id), ['tomorrow', 'sunday']);
    expect(plain.first.prompt, contains('tous les soirs à 21h'));
    expect(plain.first.prompt, contains('plan_day'));
    expect(plain.last.prompt, contains('generate_weekly_report'));
    expect(plain.first.prompt, isNot(contains('syncToCalendar')));
    final native = claudeAutomations(gcalNative: true);
    for (final a in native) {
      expect(a.prompt, contains('syncToCalendar: false'));
    }
    expect(claudeNewUri(native.first.prompt).queryParameters['q'], native.first.prompt);
  });

  test('planWeekPrompt : plan_week daté, effort visé, limites, repos et retards cités', () {
    String prompt({DayLimits limits = const DayLimits(), bool aimed = false}) => planWeekPrompt(
          start: DateTime(2026, 12, 21),
          days: 7,
          overdue: [(task: 'Fiche S3', project: 'BTS SIO', due: DateTime(2026, 12, 1))],
          limits: limits,
          rank: !aimed
              ? null
              : (goal: 17, sunday: DateTime(2026, 12, 27), days: [
                  (day: DateTime(2026, 12, 26), min: 360, rest: false),
                  (day: DateTime(2026, 12, 27), min: 0, rest: true),
                ]),
        );
    final p = prompt(limits: const DayLimits(perDay: {'sat': 360, 'sun': 0}), aimed: true);
    expect(p, contains('plan_week(startDate: "2026-12-21")'));
    expect(p, contains('7 jours'));
    expect(p, contains('rang 17 le dimanche 27/12) : samedi 26/12 6 h ;'));
    expect(p, contains('samedi 6 h au plus'));
    expect(p, contains('Jours de repos : dimanche'));
    expect(p, contains('« Fiche S3 » (BTS SIO, échéance 01/12)'));
    expect(p, contains('schedule_day'));
    expect(p, isNot(contains('capacité')));
    expect(prompt(aimed: true), contains('Repos cette fois : dimanche 27/12'));
    expect(prompt(), isNot(contains('limites')));
  });

  test('planDayPrompt : plan_day sur la date, agenda protégé, blocs posés gardés', () {
    final p = planDayPrompt(date: '2026-10-13', blocks: [
      ScheduleBlock(startTime: '08:00', durationMin: 120, title: 'Cours', gcalEventId: 'g1'),
      ScheduleBlock(startTime: '14:00', durationMin: 60, title: 'Compta'),
      ScheduleBlock(startTime: '16:00', durationMin: 30, title: 'Vieux', status: 'deleted'),
    ]);
    expect(p, contains('plan_day(date: "2026-10-13")'));
    expect(p, contains('Cours 08:00 → 10:00'));
    expect(p, contains('1 bloc : garde-le et'));
    expect(p, isNot(contains('Vieux')));
    expect(planDayPrompt(date: '2026-10-13', blocks: const []),
        contains('Pas de rendez-vous Google Agenda'));
  });
}

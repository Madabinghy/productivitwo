import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/models.dart';

void main() {
  ScheduleBlock block(String id, String start, int dur, String title, {String status = 'pending', String? activityId}) =>
      ScheduleBlock(id: id, startTime: start, durationMin: dur, title: title, category: 'personal', status: status, activityId: activityId);

  test('la nuit retirée de « Demain à fond » : le bloc Sommeil du jour, sinon la cible, à l\'heure supérieure', () {
    final st = AppState(domains: [Domain(id: 'd', name: 'Santé')], activities: [], sessions: [], habitProgress: []);
    final logic = AppLogic(st, () {})..dayStartMin = 0;
    // Rien de connu : la cible par défaut, 7 h 30 → 8 h.
    expect(sleepAheadNow(logic), 480);
    // Une activité Sommeil avec un minimum de 6 h 30 → 7 h.
    st.activities.add(Activity(id: 'dodo', domainId: 'd', name: 'Sommeil', role: ActivityRole.generic, type: 'time', goalMin: 390, createdAt: DateTime(2026)));
    expect(sleepAheadNow(logic), 420);
    // Un bloc Sommeil au programme passe devant la cible : 22:00 → 05:00 = 7 h ; 6 h 15 → 7 h ; un bloc retiré ne compte pas.
    logic.todayBlocks = [block('a', '09:00', 120, 'Travail'), block('n', '22:00', 375, 'Au lit', activityId: 'dodo')];
    expect(sleepAheadNow(logic), 420);
    logic.todayBlocks = [block('n', '23:00', 540, 'Sommeil')];
    expect(sleepAheadNow(logic), 540);
    logic.todayBlocks = [block('n', '23:00', 540, 'Sommeil', status: 'deleted')];
    expect(sleepAheadNow(logic), 420);
    // La jauge de l'app porte cette nuit : à fond = 24 h − 7 h.
    final h = weekHoursNow(logic, DateTime(2026, 12, 12, 10));
    expect((h.sleepAheadMin, h.fullDayMin, h.fullTomorrowActiveMin), (420, 1020, 1020));
  });
}

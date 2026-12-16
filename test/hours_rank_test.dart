import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';

WeekHours hours(int activeMin, {int leavingMin = 0}) =>
    WeekHours(activeMin: activeMin, basicMin: 0, sleepMin: 0, prevActiveMin: 0, leavingMin: leavingMin, dayActive: const [], days: const []);

void main() {
  test('un rang toutes les 4 h, 25 rangs, le sommet à 100 h', () {
    expect(rankLevelOf(0), 0);
    expect(rankLevelOf(239), 0);
    expect(rankLevelOf(240), 1);
    expect(rankLevelOf(62 * 60 + 40), 15);
    expect(rankLevelOf(100 * 60), 25);
    expect(rankLevelOf(140 * 60), 25);
    expect(rankFloorMin(25), 100 * 60);
  });

  test('les noms : huit familles de trois niveaux, le plancher et le sommet', () {
    expect(rankName(0), 'Encéphalogramme plat');
    expect(rankName(1), 'Flemmard assumé');
    expect(rankName(3), 'Flemmard en rémission');
    expect(rankName(10), 'Bosseur honnête');
    expect(rankName(15), 'Pilier indispensable');
    expect(rankName(16), 'Forgeron occasionnel');
    expect(rankName(18), 'Forgeron irrécupérable');
    expect(rankName(19), 'Machine rodée');
    expect(rankName(21), 'Machine de guerre');
    expect(rankName(22), 'Forcené en herbe');
    expect(rankName(24), 'Forcené légendaire');
    expect(rankName(25), 'Udarnik');
    expect({for (var l = 0; l <= kRankMax; l++) rankName(l)}.length, kRankMax + 1);
  });

  test('où on en est jusqu\'au rang suivant', () {
    final r = rankOf(62 * 60 + 40);
    expect(r.floorMin, 60 * 60);
    expect(r.nextMin, 64 * 60);
    expect(r.toNextMin, 80);
    expect(r.progress, closeTo(160 / 240, .001));
    final top = rankOf(101 * 60);
    expect(top.isMax, isTrue);
    expect(top.toNextMin, 0);
    expect(top.progress, 1);
  });

  test('demain si rien, et ce qu\'il faut pour garder son rang', () {
    final h = hours(62 * 60 + 40, leavingMin: 7 * 60 + 30); // demain : 55 h 10
    expect(rankTomorrow(h).level, 13);
    expect(rankKeepNeedMin(h), 4 * 60 + 50);
    // Rien ne sort : le rang tient tout seul.
    expect(rankKeepNeedMin(hours(62 * 60 + 40)), 0);
    expect(rankTomorrow(hours(62 * 60 + 40)).level, 15);
  });

  test('un nom reste caché tant que le rang n\'a pas été atteint', () {
    expect(rankUnlocked(15, 15), isTrue);
    expect(rankUnlocked(3, 15), isTrue);
    expect(rankUnlocked(16, 15), isFalse);
    expect(rankUnlocked(0, null), isFalse);
    expect(rankLabel(16, 15), 'Rang 16');
    expect(rankLabel(16, 17), 'Forgeron occasionnel');
    final r = rankOf(62 * 60 + 40);
    expect(rankNextLine(r, 15), 'Encore 1 h 20 pour découvrir le rang 16.');
    expect(rankNextLine(r, 18), 'Encore 1 h 20 pour passer Forgeron occasionnel.');
    expect(rankNextLine(rankOf(100 * 60), 25), 'Tu es au sommet. Tiens-le.');
  });

  test('promu, rétrogradé', () {
    expect(rankChangeLine(from: 15, to: 16, activeMin: 64 * 60, discovered: true), 'Promu : Forgeron occasionnel · nouveau rang découvert');
    expect(rankChangeLine(from: 15, to: 16, activeMin: 64 * 60), 'Promu : Forgeron occasionnel');
    expect(rankChangeLine(from: 15, to: 14, activeMin: 57 * 60), 'Rétrogradé : Pilier solide · 57 h actives sur 7 jours');
  });

  test('les crans du cadran : un par rang passé dans le vert, le seuil suivant après le vert', () {
    final h = hours(62 * 60 + 40);
    final g = gaugeLayout(h);
    final m = rankMarks(g, h.activeMin);
    expect(m.notches.length, 15);
    for (final a in m.notches) {
      expect(a, greaterThan(g.activeStart));
      expect(a, lessThan(g.activeEnd));
    }
    expect(m.notches, orderedEquals([...m.notches]..sort()));
    expect(m.nextAt, greaterThan(g.activeEnd));
    expect(m.nextAt, lessThanOrEqualTo(g.end));
    // Au sommet : plus de seuil suivant. Pile sur un seuil : pas de cran au bout du vert.
    expect(rankMarks(gaugeLayout(hours(100 * 60)), 100 * 60).nextAt, isNull);
    expect(rankMarks(gaugeLayout(hours(8 * 60)), 8 * 60).notches.length, 1);
    expect(rankMarks(gaugeLayout(hours(0)), 0).notches, isEmpty);
  });

  test('le record : la meilleure fenêtre de 168 h', () {
    final now = DateTime(2026, 12, 9, 15, 0);
    final acts = [Activity(id: 'w', domainId: 'd', name: 'Travail'), Activity(id: 's', domainId: 'd', name: 'Sommeil')];
    Session s(String a, DateTime from, int min) => Session(activityId: a, startAt: from, endAt: from.add(Duration(minutes: min)));
    final sessions = [
      // Une grosse semaine en octobre : 5 jours de 8 h.
      for (var d = 5; d <= 9; d++) s('w', DateTime(2026, 10, d, 8), 480),
      s('s', DateTime(2026, 10, 5, 23), 420),
      // Cette semaine : 2 h.
      s('w', DateTime(2026, 12, 9, 9), 120),
    ];
    final (best, at) = bestActiveWindow(sessions: sessions, activities: acts, now: now);
    expect(best, 40 * 60);
    expect(at, DateTime(2026, 10, 9, 16));
    expect(bestActiveWindow(sessions: const [], activities: acts, now: now), (0, null));
  });

  group('la progression du rang jour par jour', () {
    final acts = [Activity(id: 'w', domainId: 'd', name: 'Travail'), Activity(id: 's', domainId: 'd', name: 'Sommeil')];
    Session s(String a, DateTime from, int min) => Session(activityId: a, startAt: from, endAt: from.add(Duration(minutes: min)));

    test('activeMinAt : les heures actives de la fenêtre qui finit à chaque instant demandé', () {
      // 4 h de travail le 10, 3 h le 14 ; une nuit le 12 ne compte pas.
      final sessions = [
        s('w', DateTime(2026, 12, 10, 9), 240),
        s('s', DateTime(2026, 12, 12, 0), 420),
        s('w', DateTime(2026, 12, 14, 14), 180),
      ];
      final got = activeMinAt(
        sessions: sessions,
        activities: acts,
        now: DateTime(2026, 12, 17, 11),
        ends: [
          DateTime(2026, 12, 10, 8), // avant tout
          DateTime(2026, 12, 10, 11), // 2 h dans le premier chrono
          DateTime(2026, 12, 13), // le premier chrono entier
          DateTime(2026, 12, 15), // les deux
          DateTime(2026, 12, 17, 20), // après maintenant : ramené à maintenant (11 h), le 10 de 9 h à 11 h est sorti
        ],
      );
      expect(got, [0, 120, 240, 420, 120 + 180]);
      expect(activeMinAt(sessions: sessions, activities: acts, now: DateTime(2026, 12, 16, 12), ends: const []), isEmpty);
    });

    test('activeMinAt donne les mêmes heures que la jauge au même instant', () {
      final sessions = [s('w', DateTime(2026, 12, 9, 22), 300), s('w', DateTime(2026, 12, 13, 8), 95), s('w', DateTime(2026, 12, 16, 6), 40)];
      final now = DateTime(2026, 12, 16, 12, 7);
      for (final at in [DateTime(2026, 12, 14, 5), DateTime(2026, 12, 16, 5), now]) {
        expect(activeMinAt(sessions: sessions, activities: acts, now: now, ends: [at]).single,
            weekHours(sessions: sessions, activities: acts, now: at).activeMin);
      }
    });

    test('rankWeek : sept jours vécus, du plus ancien à aujourd\'hui, chacun à la fin de sa journée', () {
      // 8 h par jour du 10 au 15 décembre, de 9 h à 17 h ; rien le 16.
      final sessions = [for (var d = 10; d <= 15; d++) s('w', DateTime(2026, 12, d, 9), 480)];
      final week = rankWeek(sessions: sessions, activities: acts, now: DateTime(2026, 12, 16, 12), dayStartMin: 300);
      expect(week.length, 7);
      expect(week.first.day, DateTime(2026, 12, 10));
      expect(week.last.day, DateTime(2026, 12, 16));
      expect(week.where((d) => d.today).single, week.last);
      // Un rang toutes les 4 h : deux rangs de plus par jour travaillé.
      expect([for (final d in week) d.level], [2, 4, 6, 8, 10, 12, 12]);
      expect(week[5].activeMin, 48 * 60);
      expect([for (final d in week) rankDayShort(d)], ['jeu.', 'ven.', 'sam.', 'dim.', 'lun.', 'mar.', 'auj.']);
    });

    test('rankWeek : avant la bascule, on est encore dans la journée de la veille', () {
      final week = rankWeek(sessions: const [], activities: acts, now: DateTime(2026, 12, 16, 2), dayStartMin: 300);
      expect(week.last.day, DateTime(2026, 12, 15));
      expect(week.last.today, isTrue);
      expect(livedDayOf(DateTime(2026, 12, 16, 5), 300), DateTime(2026, 12, 16));
      expect(livedDayEnd(DateTime(2026, 12, 15), 300), DateTime(2026, 12, 16, 5));
    });

    test('les phrases : l\'écart sur la semaine et le détail d\'un jour', () {
      RankDay day(int d, int hoursActive, {bool today = false, bool frozen = false}) =>
          RankDay(day: DateTime(2026, 12, d), activeMin: hoursActive * 60, today: today, frozen: frozen);
      expect(rankWeekLine([day(10, 56), day(16, 65, today: true)]), '+2 rangs depuis jeudi');
      expect(rankWeekLine([day(10, 65), day(16, 61, today: true)]), '−1 rang depuis jeudi');
      expect(rankWeekLine([day(10, 65), day(16, 66, today: true)]), 'même rang que jeudi');
      expect(rankWeekLine([day(16, 65, today: true)]), '');
      expect(rankDayLine(day(15, 65), 16), 'mar. 15 déc. · Forgeron occasionnel · 65 h actives');
      // Un rang jamais découvert garde son nom caché.
      expect(rankDayLine(day(15, 65), 12), 'mar. 15 déc. · rang 16 · 65 h actives');
      expect(rankDayLine(day(16, 2, today: true), null), 'Aujourd\'hui · Encéphalogramme plat · 2 h actives');
      expect(rankDayLine(day(14, 40, frozen: true), 25), 'lun. 14 déc. · Bosseur honnête · 40 h actives · figé ❄');
    });
  });
}

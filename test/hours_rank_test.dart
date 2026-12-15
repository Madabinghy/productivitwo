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
}

import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/routine_moments.dart';
import 'package:productivitwo_v1/utils/sniper.dart';

/// Bloc « Miracle morning » (2026-12-09) : le bloc réserve le moment Miracle Morning pour ce jour-là, et sans routine
/// rangée dedans, le rituel prend celles du matin.
Activity _r(String id, String name, {String? ctx, int target = 1, List<String> split = const []}) =>
    Activity(id: id, domainId: 'd', name: name, type: 'habit', habitFreq: HabitFreq.daily, habitTarget: target, timeContext: ctx)..splitMoments = split;

void main() {
  // La journée commence à 4 h 30, pas de Miracle Morning réglé.
  const dayStart = 4 * 60 + 30;
  final base = timedMomentsWith(const {}, dayStartMin: dayStart);

  test('le bloc donne sa fenêtre au Miracle Morning, le matin commence à sa fin', () {
    final ms = timedMomentsWithMiracleBlock(base, 4 * 60 + 30, 6 * 60);
    expect([for (final m in ms) m.key], [kMomentMiracle, kMomentMorning, kMomentMidday, kMomentAfternoon, kMomentEvening]);
    expect((ms[0].startMin, ms[0].endMin), (270, 360));
    // Le matin (5 h 30 → 11 h) commençait pendant le bloc : il commence à sa fin.
    expect((ms[1].startMin, ms[1].endMin), (360, 660));
  });

  test('le bloc remplace la fenêtre réglée du Miracle Morning', () {
    final set = timedMomentsWith({kMomentMiracle: (0, 330)}, dayStartMin: dayStart);
    final ms = timedMomentsWithMiracleBlock(set, 6 * 60, 7 * 60);
    expect(ms.where((m) => m.key == kMomentMiracle).single.startMin, 360);
    // Le matin court encore au début du bloc : il s'arrête à son début.
    final mo = ms.firstWhere((m) => m.key == kMomentMorning);
    expect(mo.endMin, 360);
  });

  test('une fenêtre vide ne change rien', () {
    expect(timedMomentsWithMiracleBlock(base, 300, 300), same(base));
  });

  test('hasMiracleRoutine : placée ou répartie sur le Miracle Morning', () {
    expect(hasMiracleRoutine([_r('a', 'Café', ctx: 'morning')]), isFalse);
    expect(hasMiracleRoutine([_r('a', 'Méditer', ctx: 'miracle')]), isTrue);
    expect(hasMiracleRoutine([_r('a', 'Eau', target: 4, split: const [kMomentMiracle, kMomentEvening])]), isTrue);
    expect(hasMiracleRoutine([Activity(id: 't', domainId: 'd', name: 'Lecture', type: 'time', timeContext: 'miracle')]), isFalse);
  });

  group('rituel pendant le bloc', () {
    final cafe = _r('cafe', 'Café', ctx: 'morning');
    final lou = _r('lou', 'Louanges', ctx: 'morning');
    final den = _r('den', 'Dents', ctx: 'evening');
    final pompes = _r('pom', 'Pompes', target: 20, split: const [kMomentMorning, kMomentEvening]);
    final all = [cafe, lou, den, pompes];
    final ms = timedMomentsWithMiracleBlock(base, 4 * 60 + 30, 6 * 60);
    RoutineDay day() => buildRoutineDay(activities: all, hits: const [], now: DateTime(2026, 12, 10, 4, 45), dayStartMin: dayStart, moments: ms);

    test('sans routine rangée dans le Miracle Morning : celles du matin font le rituel', () {
      final sc = sniperScopeOf(day(), ritualOf: kMomentMorning);
      expect(sc.ritual, isTrue);
      expect(sc.section['routine:cafe'], kSniperSecMoment);
      expect(sc.section['routine:lou'], kSniperSecMoment);
      expect(sc.section['routine:pom'], kSniperSecMoment);
      expect(sc.rank.keys, containsAll(['routine:cafe', 'routine:lou', 'routine:pom']));
      expect(sc.later['routine:den'], 'ce soir');
      // La part du matin des pompes seulement.
      expect(sc.shareLeft['routine:pom'], 10);
    });

    test('sans repli : les routines du matin attendent le matin', () {
      final sc = sniperScopeOf(day());
      expect(sc.ritual, isTrue);
      expect(sc.section.containsKey('routine:cafe'), isFalse);
      expect(sc.later['routine:cafe'], 'ce matin');
    });
  });
}

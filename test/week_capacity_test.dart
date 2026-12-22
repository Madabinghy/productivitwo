import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart';

void main() {
  group('DayLimits', () {
    final sat = DateTime(2026, 12, 26), sun = DateTime(2026, 12, 27), mon = DateTime(2026, 12, 21);

    test('lecture : libre par défaut, valeurs abîmées ignorées, journée active reprise', () {
      expect(DayLimits.from(null, null).perDay, isEmpty);
      final l = DayLimits.from({'sat': 360.0, 'sun': 0, 'mon': -5, 'tue': 'x', 'lundi': 60}, {'startMin': 240, 'endMin': 1200});
      expect(l.perDay, {'sat': 360, 'sun': 0});
      expect((l.of(sat), l.of(mon), l.isRest(sun), l.isRest(mon)), (360, null, true, false));
      expect((l.maxFor(sat), l.maxFor(mon)), (360, 16 * 60));
      expect(l.sameAs(DayLimits.from({'sun': 0, 'sat': 360}, {'startMin': 240, 'endMin': 1200})), isTrue);
      expect(l.sameAs(const DayLimits()), isFalse);
    });

    test('régler : un jour libre part de l’effort du moment, zéro = repos, la journée entière = libre', () {
      var l = const DayLimits().step('sat', -1, current: 628);
      expect(l.perDay['sat'], 600);
      expect(const DayLimits().step('sat', 1, current: 628).perDay, isEmpty);
      l = l.withLimit('sat', 60).step('sat', -1, current: 60);
      expect(l.isRest(sat), isTrue);
      expect(l.step('sat', -1, current: 0).perDay['sat'], 0);
      expect(l.step('sat', 1, current: 0).perDay['sat'], 60);
      expect(l.withLimit('sat', 13 * 60).step('sat', 1, current: 0).of(sat), isNull);
    });
  });

  group('DayWindow', () {
    test('parseDayWindow : défaut si absent ou incohérent', () {
      expect(parseDayWindow(null), kDefaultDayWindow);
      expect(parseDayWindow({'startMin': 600}), kDefaultDayWindow);
      expect(parseDayWindow({'startMin': 600, 'endMin': 700}), kDefaultDayWindow); // < 4 h
      expect(parseDayWindow({'startMin': -10, 'endMin': 600}), kDefaultDayWindow);
      expect(parseDayWindow({'startMin': 0, 'endMin': 25 * 60}), kDefaultDayWindow);
    });
    test('parseDayWindow : valeurs valides, nombres ou chaînes', () {
      expect(parseDayWindow({'startMin': 240, 'endMin': 1200}), const DayWindow(240, 1200));
      expect(parseDayWindow({'startMin': '240', 'endMin': '1200'}), const DayWindow(240, 1200));
      expect(parseDayWindow({'startMin': 0, 'endMin': 24 * 60}), const DayWindow(0, 24 * 60));
    });
    test('label et toJson', () {
      expect(const DayWindow(240, 1200).label, '4 h → 20 h');
      expect(const DayWindow(270, 1230).label, '4 h 30 → 20 h 30');
      expect(const DayWindow(240, 1200).toJson(), {'startMin': 240, 'endMin': 1200});
    });
  });
}

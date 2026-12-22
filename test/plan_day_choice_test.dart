import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/week_planner.dart';

ScheduleBlock _b(String start, int dur) =>
    ScheduleBlock(startTime: start, durationMin: dur, title: 'b');

void main() {
  final today = DateTime(2026, 9, 28); // lundi
  bool fits(DateTime d, List<ScheduleBlock> blocks, int dur, {int load = 0, int? cap}) =>
      dayLoad(d, blocks, dur, loadMin: load, capMin: cap, today: today).fits;

  test('dayLoad : la place sous l’effort visé', () {
    expect(fits(today, [_b('08:00', 60)], 45, load: 60, cap: 120), isTrue);
    expect(fits(today, [_b('08:00', 90)], 45, load: 90, cap: 120), isFalse);
    expect(fits(today, const [], 45, cap: 0), isFalse, reason: 'aucun effort visé');
    expect(fits(DateTime(2026, 9, 27), const [], 45), isFalse, reason: 'jour passé');
  });

  test('dayLoad : sans rang choisi, le jour ne dépend que des créneaux', () {
    expect(fits(today, [_b('08:00', 7 * 60)], 45, load: 420), isTrue);
    expect(fits(today, [_b('08:00', 14 * 60)], 45, load: 840), isFalse);
  });
}

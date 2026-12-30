import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/half_days.dart';
import 'package:productivitwo_v1/utils/tray_items.dart';

void main() {
  final now = DateTime(2026, 12, 21, 19);
  final a = Activity(id: 'k', domainId: 'd', name: 'Kingdom', createdAt: DateTime(2026, 9))..goalMin = 60;
  List<String> cards(List<ScheduleBlock> blocks) => [
        for (final t in trayItems(
            activities: [a],
            sessions: const [],
            pace: paceOn(DateTime(2026, 12, 21), activities: [a], minutes: const {}, frozenOf: (_) => const {}),
            blocks: blocks,
            now: now,
            daysAhead: 2))
          '${t.title} ${t.dur} ${t.note ?? ''}'.trim()
      ];
  ScheduleBlock b(int min) => ScheduleBlock(startTime: '09:00', durationMin: min, title: 'Kingdom', category: 'personal', activityId: 'k');

  test('blocs de temps, puis ce qu’il reste à poser, puis ce qui est couvert', () {
    expect(cards(const []), ['Deep work 90', 'Petites choses 45', 'Détente 60', 'Kingdom 60 reste 1 h']);
    expect(cards([b(30)]).last, 'Kingdom 30 reste 30 min');
    expect(cards([b(60)]).last, 'Kingdom 60 tout est posé ✓');
  });
}

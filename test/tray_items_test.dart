import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/half_days.dart';
import 'package:productivitwo_v1/utils/tray_items.dart';

void main() {
  final now = DateTime(2026, 12, 21, 19);
  final a = Activity(id: 'k', domainId: 'd', name: 'Kingdom', createdAt: DateTime(2026, 9))..goalMin = 60;
  List<String> cards(List<ScheduleBlock> blocks, {List<Activity>? only, List<Session> sessions = const []}) => [
        for (final t in trayItems(
            activities: [a],
            sessions: sessions,
            pace: paceOn(DateTime(2026, 12, 21), activities: [a], minutes: const {}, frozenOf: (_) => const {}),
            blocks: blocks,
            now: now,
            daysAhead: 2,
            only: only))
          '${t.title} ${t.dur} ${t.note ?? ''}'.trim()
      ];
  ScheduleBlock b(int min) => ScheduleBlock(startTime: '09:00', durationMin: min, title: 'Kingdom', category: 'personal', activityId: 'k');

  test('blocs de temps, puis ce qu’il reste à poser, puis ce qui est couvert', () {
    expect(cards(const []), ['Deep work 90', 'Petites choses 45', 'Détente 60', 'Kingdom 60 reste 1 h']);
    expect(cards([b(30)]).last, 'Kingdom 30 reste 30 min');
    expect(cards([b(60)]).last, 'Kingdom 60 tout est posé ✓');
  });

  test('un domaine : toutes ses activités, même sans minimum, à leur durée habituelle', () {
    Activity x(String n) => Activity(id: n, domainId: 'd', name: n, createdAt: DateTime(2026, 9))..goalMin = 0;
    expect(cards(const [], only: [x('Vidéo'), x('Appels'), a]), ['Kingdom 60 1 h · reste 1 h', 'Appels 60 1 h', 'Vidéo 60 1 h']);
    expect(cards([b(60)], only: [a, x('Appels')]), ['Appels 60 1 h', 'Kingdom 60 1 h · tout est posé ✓']);
    Session s(int day, int min) =>
        Session(id: '$day', activityId: 'Muscu', startAt: DateTime(2026, 12, day, 8), endAt: DateTime(2026, 12, day, 8, min));
    expect(cards(const [], only: [x('Muscu')], sessions: [s(1, 70), s(3, 74), s(5, 20)]), ['Muscu 75 1 h 15']);
  });
}

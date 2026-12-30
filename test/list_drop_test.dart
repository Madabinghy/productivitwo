import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/block_push.dart';

PushSpan s(String id, int start, int dur, {bool fixed = false}) => PushSpan(id, start, dur, fixed: fixed);

void main() {
  const h = 60;
  group('dropInGap', () {
    test('tient : au début du trou, durée gardée', () {
      final p = dropInGap([s('a', 9 * h, 60), s('b', 12 * h, 60)], (start: 10 * h, end: 12 * h), 45)!;
      expect((p.start, p.dur), (10 * h, 45));
      expect(p.moved, isEmpty);
    });
    test('trop long : raccourci au trou', () {
      final p = dropInGap([s('a', 9 * h, 60), s('b', 10 * h + 30, 60)], (start: 10 * h, end: 10 * h + 30), 90)!;
      expect((p.start, p.dur), (10 * h, 30));
    });
    test('le trou touche la place du bloc tenu : durée gardée', () {
      // tenu de 10:30 à 11:30, trou de 10:00 à 10:30 juste avant.
      final p = dropInGap([s('a', 9 * h, 60), s('b', 12 * h, 60)], (start: 10 * h, end: 10 * h + 30), 60)!;
      expect((p.start, p.dur), (10 * h, 60));
    });
    test('aujourd\'hui : jamais avant maintenant, jamais au-delà de minuit', () {
      expect(dropInGap([s('b', 12 * h, 60)], (start: 10 * h + 20, end: 12 * h), 30, from: 10 * h + 20)!.start, 10 * h + 20);
      final p = dropInGap([s('a', 22 * h, 60), s('nuit', 25 * h, 60)], (start: 23 * h, end: 25 * h), 90)!;
      expect((p.start, p.dur), (23 * h, 60));
      expect(dropInGap([s('a', 23 * h, 60), s('nuit', 25 * h, 60)], (start: 24 * h, end: 25 * h), 30), isNull);
    });
  });

  group('dropBeside', () {
    final day = [s('a', 9 * h, 60), s('b', 10 * h, 30), s('c', 10 * h + 30, 60), s('rdv', 14 * h, 60, fixed: true)];
    test('descendre un bloc : ceux d\'après remontent', () {
      final p = dropBeside(day, day[0], 'b', after: true)!;
      expect(p.start, 9 * h + 30);
      expect(p.moved, {'b': 9 * h});
    });
    test('avant C = après B quand ils se touchent', () {
      final p = dropBeside(day, day[0], 'c', after: false)!;
      expect(p.start, 9 * h + 30);
      expect(p.moved, {'b': 9 * h});
    });
    test('remonter un bloc pousse les autres', () {
      final p = dropBeside(day, day[2], 'a', after: false)!;
      expect(p.start, 9 * h);
      expect(p.moved, {'a': 10 * h, 'b': 11 * h});
    });
    test('nouveau bloc après B : C se pousse', () {
      final p = dropBeside(day, s('n', 0, 60), 'b', after: true)!;
      expect(p.start, 10 * h + 30);
      expect(p.moved, {'c': 11 * h + 30});
    });
    test('un rendez-vous ne bouge pas : le bloc poussé passe après lui, le tenu est refusé dessus', () {
      final p = dropBeside(day, s('n', 0, 180), 'b', after: true)!;
      expect(p.start, 10 * h + 30);
      expect(p.moved, {'c': 15 * h});
      expect(dropBeside(day, s('n', 0, 240), 'b', after: true), isNull);
      expect(dropBeside(day, s('n', 0, 30), 'rdv', after: false), isNull);
    });
    test('jamais dans le passé ni après minuit', () {
      expect(dropBeside(day, s('n', 0, 30), 'a', after: false, from: 9 * h + 30), isNull);
      expect(dropBeside([s('z', 23 * h, 45)], s('n', 0, 30), 'z', after: true), isNull);
    });
  });
}

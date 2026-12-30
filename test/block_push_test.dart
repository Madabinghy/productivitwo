import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/block_push.dart';

void main() {
  PushSpan s(String id, int h, int dur, {int m = 0, bool fixed = false}) => PushSpan(id, h * 60 + m, dur, fixed: fixed);
  String? go(List<PushSpan> o, PushSpan held, {int from = 0}) {
    final p = pushDay(o, held, from: from);
    return p == null ? null : '${p.start} ${p.moved}';
  }

  test('un bloc posé pousse le suivant, et de proche en proche', () {
    expect(go([s('a', 9, 60), s('b', 10, 60), s('c', 14, 60)], s('x', 9, 30)), '540 {a: 570, b: 630}');
    // Sur la moitié basse : il passe après.
    expect(go([s('a', 9, 60), s('b', 10, 60)], s('x', 9, 30, m: 30)), '600 {b: 630}');
    expect(go([s('a', 9, 60)], s('x', 12, 30)), '720 {}');
  });

  test('un rendez-vous ne bouge pas : on le contourne', () {
    final rdv = s('r', 11, 60, fixed: true);
    // Lâché dessus, plutôt haut : juste avant. Plutôt bas : juste après.
    expect(go([rdv], s('x', 10, 60, m: 30)), '600 {}');
    expect(go([rdv], s('x', 11, 60, m: 30)), '720 {}');
    // Pas de place avant (c'est passé) : après.
    expect(go([rdv], s('x', 10, 60, m: 30), from: 615), '720 {}');
    // Un bloc poussé qui ne tient plus avant saute derrière.
    expect(go([s('a', 10, 60), rdv], s('x', 10, 30)), '600 {a: 720}');
  });

  test('pas de place : rien ne bouge ; rien dans le passé', () {
    expect(go([s('n', 22, 120, fixed: true), s('a', 20, 120)], s('x', 20, 60)), isNull);
    expect(go(const [], s('x', 6, 60), from: 540), '540 {}');
    expect(go(const [], s('x', 23, 60, m: 30)), '1380 {}');
    expect(go(const [], s('x', 23, 90), from: 1380), isNull);
  });

  test('deux blocs en parallèle le restent tant que rien n’arrive sur eux', () {
    final both = [s('a', 9, 60), s('b', 9, 60)];
    expect(go(both, s('x', 14, 60)), '840 {}');
    expect(go(both, s('x', 9, 60)), '540 {a: 600, b: 660}');
  });

  test('étirer pousse, et s’arrête au rendez-vous', () {
    final p = pushDay([s('a', 10, 60), s('r', 12, 60, fixed: true)], s('x', 9, 90), stretch: true)!;
    expect('${p.start} ${p.dur} ${p.moved}', '540 90 {a: 630}');
    final q = pushDay([s('r', 12, 60, fixed: true)], s('x', 9, 300), stretch: true)!;
    expect((q.start, q.dur), (540, 180));
  });

  test('premier trou libre : journée active d’abord, jamais avant maintenant', () {
    final l = [s('a', 8, 60), s('b', 9, 60, m: 30), s('n', 22, 120)];
    expect(firstFree(l, 30, open: 480, close: 1320), 540);
    expect(firstFree(l, 60, open: 480, close: 1320), 630);
    expect(firstFree(l, 60, from: 787, open: 480, close: 1320), 795);
    expect(firstFree([s('a', 8, 840)], 60, open: 480, close: 1320), 1320);
    expect(firstFree(const [], 60, from: 1400, open: 480, close: 1320), isNull);
  });
}

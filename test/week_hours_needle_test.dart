import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart';
import 'package:productivitwo_v1/widgets/weld.dart';

/// L'aiguille met [kNeedleTravel] à rejoindre un nouveau total, et fait un tour entier
/// ([kNeedleSpin]) quand on change de mode (demande user 2026-11-21).
void main() {
  WeekHours hours({HoursKind now = HoursKind.free, int active = 480, int leaving = 180}) => WeekHours(
        activeMin: active,
        wellMin: 0,
        sleepMin: 600,
        prevActiveMin: 0,
        leavingMin: leaving,
        dayActive: const [],
        days: const [],
        nowKind: now,
      );

  double needleOf(WidgetTester t) {
    final paint = t.widget<CustomPaint>(find.descendant(of: find.byType(WeekHoursGauge), matching: find.byType(CustomPaint)).first);
    return (paint.painter as dynamic).needleAt as double;
  }

  Future<void> show(WidgetTester t, WeekHours h) =>
      t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: WeekHoursGauge(h: h, size: 200)))));

  testWidgets('sans chrono elle redescend et s\'éteint ; sinon elle va au bout, à la couleur de la partie qui tourne', (t) async {
    final idle = hours(), working = hours(now: HoursKind.active);
    expect(gaugeLayout(idle).needleAt, gaugeLayout(idle).idleAt);
    expect(gaugeLayout(idle).needleAt, lessThan(gaugeLayout(working).needleAt));
    expect(gaugeLayout(hours(leaving: 0)).needleAt, closeTo(gaugeLayout(working).needleAt, 1e-9));
    expect(hoursNeedleColor(idle), kNeedleOff);
    expect(hoursNeedleColor(working), hoursKindColor(HoursKind.active, working));
    expect(hoursNeedleColor(hours(now: HoursKind.sleep)), hoursKindColor(HoursKind.sleep));
  });

  testWidgets('le total tracé change d\'un coup : l\'aiguille glisse de l\'ancien au nouveau', (t) async {
    final idle = hours();
    await show(t, idle);
    final low = gaugeLayout(idle).needleAt;
    // Le premier dessin est en place, sans glissement.
    expect(needleOf(t), closeTo(low, 1e-9));

    final working = hours(now: HoursKind.active, active: 1800);
    final high = gaugeLayout(working).needleAt;
    await show(t, working);
    await t.pump();
    expect(needleOf(t), closeTo(low, 1e-6));
    await t.pump(kNeedleTravel ~/ 2);
    // À mi-chemin à la moitié du trajet (la courbe est approchée : à 5 % près).
    expect(needleOf(t), closeTo((low + high) / 2, (high - low) * .05));
    await t.pump(kNeedleTravel ~/ 2);
    expect(needleOf(t), closeTo(high, 1e-9));

    // Le total revient : elle redescend, dans le même temps.
    await show(t, idle);
    await t.pump();
    await t.pump(kNeedleTravel - const Duration(seconds: 1));
    expect(needleOf(t), greaterThan(low));
    await t.pump(const Duration(seconds: 1));
    expect(needleOf(t), closeTo(low, 1e-9));
  });

  testWidgets('une minute de plus pendant le trajet : l\'aiguille continue, elle ne repart pas de zéro', (t) async {
    await show(t, hours());
    await show(t, hours(now: HoursKind.active, active: 1800));
    await t.pump();
    await t.pump(kNeedleTravel * (2 / 3));
    // La minute tourne : le vert a gagné une minute, la cible a à peine bougé.
    final later = hours(now: HoursKind.active, active: 1801);
    await show(t, later);
    await t.pump(kNeedleTravel * (1 / 3));
    expect(needleOf(t), closeTo(gaugeLayout(later).needleAt, 1e-9));
    // Arrivée : une dérive ne relance rien.
    await show(t, hours(now: HoursKind.active, active: 1802));
    await t.pump();
    expect(needleOf(t), closeTo(gaugeLayout(hours(now: HoursKind.active, active: 1802)).needleAt, 1e-9));
  });

  testWidgets('une seconde jauge ouverte en cours de route reprend la MÊME aiguille (tuile puis feuille)', (t) async {
    List<double> needles() => [
          for (final p in t.widgetList<CustomPaint>(find.descendant(of: find.byType(WeekHoursGauge), matching: find.byType(CustomPaint))))
            if (p.painter is! WeldPainter) (p.painter as dynamic).needleAt as double,
        ];
    Future<void> both(WeekHours h, {required bool sheet}) => t.pumpWidget(MaterialApp(
            home: Scaffold(
                body: Column(children: [
          WeekHoursGauge(key: const ValueKey('tile'), h: h, size: 90),
          if (sheet) WeekHoursGauge(key: const ValueKey('sheet'), h: h, size: 300),
        ]))));
    final idle = hours();
    final working = hours(now: HoursKind.active, active: 1800);
    final low = gaugeLayout(idle).needleAt, high = gaugeLayout(working).needleAt;
    await both(idle, sheet: false);
    await both(working, sheet: false);
    await t.pump(kNeedleTravel ~/ 2);
    final mid = needleOf(t);
    expect(mid, closeTo((low + high) / 2, (high - low) * .05));

    // La feuille s'ouvre à mi-trajet : son aiguille n'est pas déjà arrivée, elle est là où en est celle de la tuile.
    await both(working, sheet: true);
    expect(needles(), [closeTo(mid, 1e-9), closeTo(mid, 1e-9)]);
    await t.pump(kNeedleTravel ~/ 4);
    final later = needles();
    expect(later[0], greaterThan(mid));
    expect(later[1], closeTo(later[0], 1e-9));
    await t.pump(kNeedleTravel ~/ 4);
    expect(needles(), [closeTo(high, 1e-9), closeTo(high, 1e-9)]);

    // La feuille se ferme pendant un nouveau trajet : la tuile continue sans à-coup.
    await both(idle, sheet: true);
    await t.pump(kNeedleTravel ~/ 2);
    final back = needles().first;
    await both(idle, sheet: false);
    expect(needleOf(t), closeTo(back, 1e-9));
    await t.pump(kNeedleTravel ~/ 2);
    expect(needleOf(t), closeTo(low, 1e-9));
  });

  testWidgets('plus aucune jauge à l\'écran : la suivante repart en place, sans glissement', (t) async {
    await show(t, hours());
    await show(t, hours(now: HoursKind.active, active: 1800));
    await t.pump(kNeedleTravel ~/ 3);
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    final idle = hours();
    await show(t, idle);
    expect(needleOf(t), closeTo(gaugeLayout(idle).needleAt, 1e-9));
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('onglet caché pendant le trajet : rien ne tourne, et au retour l\'aiguille est là où elle en serait', (t) async {
    Future<void> tab(WeekHours h, {required bool shown}) => t.pumpWidget(MaterialApp(
        home: Scaffold(body: TickerMode(enabled: shown, child: Center(child: WeekHoursGauge(h: h, size: 200))))));
    final idle = hours();
    final working = hours(now: HoursKind.active, active: 1800);
    final low = gaugeLayout(idle).needleAt, high = gaugeLayout(working).needleAt;
    await tab(idle, shown: true);
    await tab(working, shown: false);
    await t.pump();
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pump(kNeedleTravel ~/ 2);
    await tab(working, shown: true);
    expect(needleOf(t), closeTo((low + high) / 2, (high - low) * .05));
    expect(t.binding.hasScheduledFrame, isTrue);
    await t.pump(kNeedleTravel ~/ 2);
    expect(needleOf(t), closeTo(high, 1e-9));
    // Arrivée, la pointe soude (`weld.dart`) ; onglet caché, plus rien ne tourne.
    await t.pump();
    expect(t.binding.hasScheduledFrame, isTrue);
    await tab(working, shown: false);
    await t.pump();
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  test('needleSpins : un tour dès qu\'on entre dans la détente, le sommeil, ou qu\'on en sort', () {
    expect(needleSpins(HoursKind.free, HoursKind.active), isFalse);
    expect(needleSpins(HoursKind.active, HoursKind.free), isFalse);
    expect(needleSpins(HoursKind.active, HoursKind.active), isFalse);
    expect(needleSpins(HoursKind.free, HoursKind.leisure), isTrue);
    expect(needleSpins(HoursKind.active, HoursKind.sleep), isTrue);
    expect(needleSpins(HoursKind.well, HoursKind.free), isFalse);
    expect(needleSpins(HoursKind.active, HoursKind.well), isFalse);
    expect(needleSpins(HoursKind.well, HoursKind.leisure), isTrue);
    expect(needleSpins(HoursKind.leisure, HoursKind.sleep), isTrue);
    expect(needleSpins(HoursKind.sleep, HoursKind.sleep), isFalse);
  });

  test('la place de l\'aiguille : au bout de la partie qui tourne, sinon là où l\'actif retombe demain', () {
    final idle = gaugeLayout(hours());
    final last = idle.arcs.last.start + idle.arcs.last.len;
    expect(idle.needleAt, idle.idleAt);
    final nap = gaugeLayout(hours(now: HoursKind.sleep));
    final arc = nap.arcs.firstWhere((a) => a.kind == HoursKind.sleep);
    expect(nap.needleAt, closeTo(arc.start + arc.len, 1e-9));
    final work = gaugeLayout(hours(now: HoursKind.active));
    // Les projets ferment le tracé : l'aiguille y dit le total, elle remonte.
    expect(work.needleAt, closeTo(last, 1e-9));
    // Rien de tracé encore dans cette partie : le bout de ce qui est tracé.
    final chill = gaugeLayout(hours(now: HoursKind.leisure));
    expect(chill.needleAt, closeTo(last, 1e-9));
  });

  testWidgets('un chrono de détente démarre : l\'aiguille fait un tour entier puis se pose dessus', (t) async {
    final idle = hours();
    await show(t, idle);
    final low = gaugeLayout(idle).needleAt;
    final chill = hours(now: HoursKind.leisure);
    final on = gaugeLayout(chill).needleAt;
    await show(t, chill);
    await t.pump();
    expect(HoursNeedle.ping, isNotNull);
    // Elle part d'où elle était et tourne dans le sens des aiguilles d'une montre, au-delà du cadran.
    var last = needleOf(t), far = last;
    for (var i = 0; i < 18; i++) {
      await t.pump(kNeedleSpin ~/ 20);
      final a = needleOf(t);
      far = math.max(far, a);
      last = a;
    }
    // Un tour entier au moins, et un petit dépassement avant de revenir.
    expect(far, greaterThan(on));
    await t.pump(kNeedleSpin ~/ 10);
    expect(needleOf(t), closeTo(on, 1e-9));
    expect(HoursNeedle.ping, isNull);

    // Le chrono de détente s'arrête : un tour encore (bien plus court que la minute du vert), puis « si rien ».
    await show(t, idle);
    await t.pump();
    await t.pump(kNeedleSpin);
    expect(needleOf(t), closeTo(low, 1e-9));
    // Plus rien ne tourne : plus aucun battement (la lampe à lave s'arrête avec le chrono).
    await t.pump();
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('le tour fait au moins 360° quelle que soit la place d\'arrivée', (t) async {
    final chill = hours(now: HoursKind.leisure);
    await show(t, chill);
    final from = gaugeLayout(chill).needleAt;
    final sleep = hours(now: HoursKind.sleep);
    final to = gaugeLayout(sleep).needleAt;
    await show(t, sleep);
    await t.pump();
    final start = needleOf(t);
    // Le départ est la place d'avant, à un nombre entier de tours près ; l'arrivée est au moins un tour plus loin.
    final turns = (from - start) / (2 * math.pi);
    expect(turns, closeTo(turns.roundToDouble(), 1e-6));
    expect(to - start, greaterThanOrEqualTo(2 * math.pi - 1e-9));
    await t.pump(kNeedleSpin);
    expect(needleOf(t), closeTo(to, 1e-9));
  });

  testWidgets('animations coupées : l\'aiguille est tout de suite en place', (t) async {
    Future<void> still(WeekHours h) => t.pumpWidget(MaterialApp(
        home: MediaQuery(data: const MediaQueryData(disableAnimations: true), child: Center(child: WeekHoursGauge(h: h, size: 200)))));
    await still(hours());
    final working = hours(now: HoursKind.active, active: 1800);
    await still(working);
    await t.pump();
    expect(needleOf(t), closeTo(gaugeLayout(working).needleAt, 1e-9));
  });
}

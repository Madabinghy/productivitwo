import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/active_sides_view.dart';
import 'package:productivitwo_v1/widgets/calm_gauge.dart';
import 'package:productivitwo_v1/widgets/week_hours_card.dart';
import 'package:productivitwo_v1/widgets/weld.dart';

/// « Le cordon » (2027-01-01) : la pointe soude pendant un chrono d'heures actives, au rythme du reflet des barres.
void main() {
  WeekHours hours(HoursKind now, {int leisure = 400}) =>
      WeekHours(activeMin: 2900, wellMin: 1000, sleepMin: 2700, leisureMin: leisure, prevActiveMin: 0, leavingMin: 300, dayActive: const [], days: const [], nowKind: now);
  final weld = find.byKey(const ValueKey('hours-weld'));
  final shot = GlobalKey();
  Future<void> show(WidgetTester t, HoursKind k, {bool still = false, int leisure = 400}) => t.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
              body: Center(
                  child: RepaintBoundary(
                      key: shot,
                      child: ColoredBox(
                          color: const Color(0xFF101D17),
                          child: SizedBox(width: 300, child: Column(mainAxisSize: MainAxisSize.min, children: [WeekHoursGauge(h: hours(k, leisure: leisure), size: 300), ActiveSidesBar(h: hours(k), level: 16, compact: true)])))))))));

  test('la soudure part quand la lumière du reflet touche le bout de la partie', () {
    expect(reflectShift(kWeldFrom) + kReflectPeak, closeTo(1, .03));
    expect(weldArc(7 + kWeldFrom - .01), 0);
    expect(weldArc(7 + kWeldFrom + .01), greaterThan(.6));
    expect(weldArc(7 + kWeldTo + .01), 0);
  });

  test('le métal rougit, puis refroidit avant la soudure suivante', () {
    expect(weldHeat(3.8), greaterThan(.95));
    expect(weldHeat(3.99), lessThan(.7));
    expect(weldHeat(4.0), closeTo(weldHeat(3.9999), .01));
    expect(weldHeat(4 + kWeldFrom), lessThan(.1));
  });

  testWidgets('projets et bien-être soudent ; sommeil, détente, repos et animations coupées non', (t) async {
    for (final k in HoursKind.values) {
      await show(t, k);
      expect(weld, isActiveKind(k) ? findsOneWidget : findsNothing, reason: '$k');
    }
    await show(t, HoursKind.active, still: true);
    expect(weld, findsNothing);
    await t.pumpAndSettle();
  });

  testWidgets('rien tant que l\'aiguille bouge', (t) async {
    await show(t, HoursKind.free);
    await show(t, HoursKind.active);
    await t.pump();
    WeldPainter p() => t.widget<CustomPaint>(weld).painter as WeldPainter;
    expect(p().restingFor(), isNull);
    await t.pump(kNeedleTravel + const Duration(milliseconds: 100));
    expect(p().restingFor(), closeTo(.1, .02));
  });

  testWidgets('sommeil : des bulles ; détente : une lampe à lave ; ailleurs et animations coupées : rien', (t) async {
    final calm = find.byKey(const ValueKey('hours-calm'));
    CalmPainter p() => t.widget<CustomPaint>(calm).painter as CalmPainter;
    await show(t, HoursKind.sleep);
    expect(p().bubbles, isTrue);
    expect(p().cap, isTrue);
    await show(t, HoursKind.leisure);
    expect(p().bubbles, isFalse);
    expect(p().cap, isFalse);
    await t.pump();
    expect(p().restingFor(), isNull, reason: 'l\'aiguille bouge encore');
    for (final k in [HoursKind.free, HoursKind.active, HoursKind.well]) {
      await show(t, k);
      expect(calm, findsNothing, reason: '$k');
    }
    await show(t, HoursKind.sleep, still: true);
    expect(calm, findsNothing);
    await t.pumpAndSettle();
  });

  for (final (k, leisure) in [(HoursKind.sleep, 400), (HoursKind.leisure, 400), (HoursKind.leisure, 1500)]) {
    testWidgets('les images du calme : ${k.name} $leisure', (t) async {
      await show(t, k, leisure: leisure);
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 2300));
        expect(t.takeException(), isNull);
        final dir = Platform.environment['SHOT_DIR'];
        if (dir == null) continue;
        await t.runAsync(() async {
          final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
          File('$dir/${k.name}$leisure-$i.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
      }
    });
  }

  testWidgets('les images', (t) async {
    await show(t, HoursKind.active);
    for (var i = 0; i < 24; i++) {
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) continue;
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/w${i.toString().padLeft(2, '0')}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
  });
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/objective_end.dart';
import 'package:productivitwo_v1/widgets/objective_end_card.dart';

StrategicObjective _o({DateTime? end, double? last, String at = '2027-01-31', String status = 'active', double from = 60, double to = 50}) => StrategicObjective(
      id: 'o',
      title: 'Courir 10 km',
      status: status,
      startDate: DateTime(2027, 1, 1),
      endDate: end,
      createdAt: DateTime(2027, 1, 1),
      metric: ObjectiveMetric(label: 'Temps', unit: 'min', startValue: from, targetValue: to),
      readings: [if (last != null) ObjectiveReading(date: at, value: last)],
    );

void main() {
  final now = DateTime(2027, 3, 1, 9);

  test('arrivé à son terme : le lendemain de l’échéance, tant qu’il est actif', () {
    expect(isObjectiveEnded(_o(end: DateTime(2027, 2, 28)), now), isTrue);
    expect(isObjectiveEnded(_o(end: DateTime(2027, 3, 1)), now), isFalse);
    expect(isObjectiveEnded(_o(), now), isFalse);
    expect(isObjectiveEnded(_o(end: DateTime(2027, 2, 1), status: 'done'), now), isFalse);
  });

  test('le chemin parcouru', () {
    final half = objectivePath(_o(end: DateTime(2027, 2, 28), last: 53.5), const [], now);
    expect(half.pct, 65);
    expect(half.headline, '65 % du chemin parcouru');
    expect(half.metricLine, '60 → 53,5 min · cible 50 min');
    final done = objectivePath(_o(end: DateTime(2027, 2, 28), last: 49), const [], now);
    expect((done.pct, done.reached, done.headline), (100, true, 'Cible atteinte'));
    expect(objectivePath(_o(end: DateTime(2027, 2, 28), last: 62), const [], now).pct, 0);
    expect(objectivePath(_o(end: DateTime(2027, 2, 28)), const [], now).headline, 'Arrivé à son terme');
  });

  test('à ce rythme : 30 jours pour la moitié, 60 pour tout', () {
    expect(projectedTargetDay(_o(last: 55)), DateTime(2027, 3, 2));
    expect(projectedTargetDay(_o(last: 61)), isNull); // s'éloigne
    expect(projectedTargetDay(_o(last: 50)), isNull); // déjà là
    expect(projectedTargetDay(_o(last: 55, at: '2027-01-04')), isNull); // trop tôt pour le dire
  });

  testWidgets('la carte propose la suite', (tester) async {
    final shots = Platform.environment['SHOT_DIR'];
    if (shots != null) {
      final l = FontLoader('Roboto');
      for (final w in ['Regular', 'Bold', 'ExtraBold']) {
        l.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
      }
      await l.load();
      final icons = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    }
    tester.view.physicalSize = const Size(780, 1500);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    DateTime? until;
    var done = 0;
    final o = _o(end: DateTime(2027, 2, 28), last: 53.5);
    final path = objectivePath(o, const [], now);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: shots == null ? null : 'Roboto'),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              ObjectiveEndRow(objective: o, path: path, onTap: () {}),
              const SizedBox(height: 16),
              ObjectiveEndCard(path: path, onDone: () => done++, onExtend: (d) => until = d, onArchive: () {}),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('65 % du chemin parcouru · choisis la suite'), findsOneWidget);
    if (shots != null) {
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/objectif-fini.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await tester.tap(find.byKey(const ValueKey('objective-end-done')));
    expect(done, 1);
    await tester.tap(find.byKey(const ValueKey('objective-end-extend')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4 semaines de plus'));
    await tester.pumpAndSettle();
    final t = DateTime.now();
    expect(until, DateTime(t.year, t.month, t.day + 28));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/widgets/stop_chrono_button.dart';

void main() {
  testWidgets('le bouton dit ce qui tourne, depuis combien de temps, et l\'arrête', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var stops = 0;
    final since = DateTime.now().subtract(const Duration(hours: 1, minutes: 15, seconds: 5));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(floatingActionButton: StopChronoButton(name: 'Une activité au nom vraiment très long', since: since, onStop: () => stops++))));
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    expect(find.textContaining('1:15:'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Arrêter Une activité')), findsWidgets);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const ValueKey('fab-stop-activity')));
    expect(stops, 1);
    await t.pumpWidget(const SizedBox());
  });
}

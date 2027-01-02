import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/widgets/stop_chrono_button.dart';

void main() {
  testWidgets('le bouton flottant : un petit ■ sans nom, un tap arrête', (t) async {
    var stops = 0;
    await t.pumpWidget(MaterialApp(home: Scaffold(floatingActionButton: StopChronoButton(name: 'Productivitwo', onStop: () => stops++))));
    await t.pumpAndSettle();
    expect(find.text('Productivitwo'), findsNothing);
    expect(t.getSize(find.byType(RawMaterialButton)).width, lessThanOrEqualTo(48));
    await t.tap(find.byKey(const ValueKey('fab-stop-activity')));
    expect(stops, 1);
  });

  testWidgets('la bande : nom, temps, ■ ; rien ne déborde sur un petit écran', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var stops = 0;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: RunningBand(
                name: 'Une activité au nom vraiment très long pour la place',
                since: DateTime.now().subtract(const Duration(hours: 1, minutes: 15, seconds: 5)),
                onStop: () => stops++))));
    expect(find.textContaining('1:15:'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const ValueKey('band-stop-activity')));
    expect(stops, 1);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('un minuteur dit le temps qui reste, puis le temps passé', (t) async {
    final now = DateTime.now();
    Widget app(DateTime end) => MaterialApp(
        home: Scaffold(body: RunningBand(name: 'Louange', since: now.subtract(const Duration(minutes: 3)), endsAt: end, onStop: () {})));
    await t.pumpWidget(app(now.add(const Duration(minutes: 12, seconds: 30))));
    expect(find.textContaining('12:'), findsOneWidget);
    expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
    await t.pumpWidget(app(now.subtract(const Duration(seconds: 1))));
    expect(find.textContaining('03:0'), findsOneWidget);
    expect(find.byIcon(Icons.timer_outlined), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}

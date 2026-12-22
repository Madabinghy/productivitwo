import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/coach_invite.dart';
import 'package:productivitwo_v1/widgets/coach_step_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester t, Future<(CoachStep, String)?> Function() read, {VoidCallback? onOpen}) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: CoachStepCard(onOpen: onOpen ?? () {}, read: read))),
    ));
    await t.pump();
  }

  testWidgets('rien à faire, ou hors connexion : pas de carte', (t) async {
    await pump(t, () async => null);
    expect(find.byKey(const ValueKey('coach-step')), findsNothing);
    await pump(t, () async => throw Exception('réseau'));
    expect(find.byKey(const ValueKey('coach-step')), findsNothing);
  });

  testWidgets('invitation : nom du coach, ouvre l’écran, « Plus tard » la range', (t) async {
    var opened = 0;
    await pump(t, () async => (CoachStep.answer, 'Marie'), onOpen: () => opened++);
    expect(find.text('Marie te propose de t’accompagner'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('coach-step-open')));
    expect(opened, 1);
    await t.tap(find.byKey(const ValueKey('coach-step-later')));
    await t.pump();
    expect(find.byKey(const ValueKey('coach-step')), findsNothing);
  });
}

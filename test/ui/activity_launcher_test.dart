import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/widgets/activity_launcher_sheet.dart';
import 'package:productivitwo_v1/widgets/stop_chrono_button.dart';

/// Lanceur d'activités : ▶ lance, ■ sur la ligne en cours, dormantes repliées.
void main() {
  testWidgets('ActivityLauncher : l’onglet = le focus seul, le petit ▶ ouvre toutes les activités', (tester) async {
    final now = DateTime.now();
    final prod = Activity(id: 'prod', domainId: 'b', name: 'Productivitwo', goalMin: 10);
    final reseau = Activity(id: 'reseau', domainId: 'b', name: 'Réseau', goalMin: 1);
    final reno = Activity(id: 'reno', domainId: 'b', name: 'Rénovation', goalMin: 1);
    final st = AppState(
      domains: [Domain(id: 'b', name: 'Business')],
      activities: [prod, reseau, reno],
      sessions: [
        Session(activityId: 'prod', startAt: now.subtract(const Duration(minutes: 5))),
        Session(activityId: 'reseau', startAt: now.subtract(const Duration(days: 2, minutes: 30)), endAt: now.subtract(const Duration(days: 2))),
      ],
      habitProgress: [],
    );
    final logic = AppLogic(st, () {})..dayStartMin = 0;
    Activity? started;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => Scaffold(
        floatingActionButton: AllActivitiesButton(
          onTap: () => showActivityLauncher(context,
              logic: logic,
              onStart: (a) => started = a,
              onStartTimed: (_, __) {},
              onDeepWork: (_) {},
              onOpenFiche: (_) async {},
              onStop: () async {},
              onNew: () {}),
        ),
        body: ActivityLauncher(
          logic: logic,
          asPage: true,
          onStart: (a) => started = a,
          onStartTimed: (_, __) {},
          onDeepWork: (_) {},
          onOpenFiche: (_) async {},
          onStop: () async {},
          onNew: () {},
        ),
      )),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('EN COURS'), findsNothing); // la bande en haut le dit déjà
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget); // ■ sur sa ligne
    // Focus par défaut : les activités pas couvertes pour la Montre suisse
    // (Productivitwo 5 / 10 min, Rénovation rien) ; Réseau l'est (30 min sur 7 j).
    expect(find.textContaining('2 à couvrir sur 7 jours'), findsOneWidget);
    expect(find.byType(SegmentedButton<bool>), findsNothing);
    expect(find.text('Réseau'), findsNothing);
    expect(find.textContaining("aujourd'hui · reste"), findsWidgets);
    expect(find.text('Peu utilisées · 1'), findsNothing);
    await tester.enterText(find.byType(TextField), 'rés');
    await tester.pump();
    expect(find.text('Réseau'), findsOneWidget); // la recherche cherche dans toutes
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('fab-all-activities')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Toutes les activités'), findsOneWidget);
    expect(find.text('Peu utilisées · 1'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Rénovation')), findsOneWidget); // aperçu du repli seulement
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.byIcon(Icons.play_arrow_rounded)).first);
    expect(started?.id, 'reseau');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BottomSheet), findsNothing); // on reste dans l'onglet
    await tester.pumpWidget(const SizedBox());
  });
}

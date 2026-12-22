import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/web/coach_contract_view.dart';

void main() {
  test('valeur d’un engagement', () {
    expect(coachEngagementValue({'kind': 'time', 'done': 180, 'target': 330, 'kept': false}), '3 h sur 5 h 30');
    expect(coachEngagementValue({'kind': 'routine', 'done': 4, 'target': 7}), '4 / 7');
    expect(coachEngagementValue({'kind': 'time', 'done': null, 'target': null, 'kept': true}), 'tenu');
  });

  testWidgets('un objectif : titre, échéance, état et lignes du serveur', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: CoachObjectiveCard({
          'title': 'Finir le livre',
          'endDate': '2027-01-31',
          'rush': false,
          'meansStatus': 'onTrack',
          'resultStatus': 'behind',
          'lines': ['Temps investi : 4 h sur 5 h attendues à ce jour, en retard'],
        }),
      ),
    ));
    expect(find.text('Finir le livre'), findsOneWidget);
    expect(find.text('jusqu’au 31/01/2027'), findsOneWidget);
    expect(find.text('en retard'), findsOneWidget);
    expect(find.textContaining('Temps investi'), findsOneWidget);
  });
}

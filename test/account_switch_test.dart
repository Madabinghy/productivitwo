import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/sync_health.dart';
import 'package:productivitwo_v1/utils/account_switch.dart';
import 'package:productivitwo_v1/utils/backup.dart';
import 'package:productivitwo_v1/widgets/account_guard.dart';
import 'package:productivitwo_v1/widgets/sync_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

Session _s(String id, int day) =>
    Session(id: id, activityId: 'a', startAt: DateTime(2026, 12, day, 9), endAt: DateTime(2026, 12, day, 10));

AppState _st(List<Session> sessions) => AppState(domains: [], activities: [], sessions: sessions, habitProgress: []);

void main() {
  test('même personne : ce qui a été fait entre-temps est gardé', () {
    final local = _st([_s('1', 29), _s('2', 31)]);
    final remote = _st([_s('1', 29), _s('3', 30)]);
    expect(stateAfterSignIn(local, remote).sessions.map((s) => s.id).toSet(), {'1', '2', '3'});
  });

  test('autre personne : rien ne se mélange', () {
    final remote = _st([_s('9', 29)]);
    expect(stateAfterSignIn(_st([_s('1', 31)]), remote).sessions.map((s) => s.id), ['9']);
  });

  test('un jour connu par l\'agenda seul reçoit les blocs de la sauvegarde', () {
    final agenda = {'id': 'gcal-x', 'gcalEventId': 'x'};
    final saved = {
      'date': '2027-01-01',
      'blocks': [
        {...agenda, 'status': 'deleted'},
        {'id': 'b1'}
      ]
    };
    final day = completedDay({'date': '2027-01-01', 'blocks': [agenda]}, saved)!;
    expect(day['blocks'], [agenda, {'id': 'b1'}]);
    expect(completedDay({'blocks': [agenda, {'id': 'b2'}]}, saved), isNull);
  });

  testWidgets('compte neuf : reprendre son compte est le choix mis en avant', (t) async {
    bool? kept;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(onPressed: () async => kept = await confirmNewAccount(c, 'Apple'), child: const Text('go')))));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.textContaining('connecté avec : Apple'), findsOneWidget);
    await t.tap(find.text('Reprendre mon compte'));
    await t.pumpAndSettle();
    expect(kept, isFalse);
  });

  testWidgets('sans compte Apple ni email, la feuille propose de se connecter', (t) async {
    SharedPreferences.setMockInitialValues({});
    SyncHealth.debugReset();
    var asked = false;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SyncStatusView(
                account: 'sans email',
                linked: false,
                onConnect: () => asked = true,
                onRetry: () async => null,
                onBackup: () {},
                onLogs: () {}))));
    expect(find.text('Téléphone relié à aucun compte'), findsOneWidget);
    expect(find.byKey(const ValueKey('sync-retry')), findsNothing);
    await t.tap(find.byKey(const ValueKey('sync-connect')));
    expect(asked, isTrue);
  });
}

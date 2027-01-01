import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/sync_health.dart';
import 'package:productivitwo_v1/utils/sync_state.dart';
import 'package:productivitwo_v1/widgets/sync_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2027, 1, 1, 10);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncHealth.debugReset();
  });

  test('une attente courte ne dérange pas, une longue oui', () {
    SyncState since(int min, {String? error}) => SyncState(pendingSince: now.subtract(Duration(minutes: min)), error: error);
    expect(syncNeedsAttention(const SyncState(), now), isFalse);
    expect(syncNeedsAttention(since(60), now), isFalse);
    expect(syncNeedsAttention(since(180), now), isTrue);
    expect(syncNeedsAttention(since(5, error: 'refusé'), now), isFalse);
    expect(syncNeedsAttention(since(10, error: 'refusé'), now), isTrue);
  });

  test('l\'attente garde son début, un envoi réussi efface l\'erreur', () {
    var s = const SyncState().started(now).failed('refusé', now.add(const Duration(minutes: 1)));
    s = s.started(now.add(const Duration(minutes: 5)));
    expect(s.pendingSince, now);
    expect(s.error, 'refusé');
    s = s.succeeded(now.add(const Duration(minutes: 6)));
    expect(s.pendingSince, isNull);
    expect(s.error, isNull);
  });

  test('textes', () {
    final ok = DateTime(2026, 12, 30, 22, 20);
    expect(syncMenuLabel(SyncState(lastOkAt: now), now, signedIn: true), 'Données envoyées · 10:00');
    expect(syncMenuLabel(const SyncState(), now, signedIn: false), 'Non connecté');
    expect(syncSentence(SyncState(lastOkAt: ok, pendingSince: ok), now), contains('depuis mer. 30 déc. à 22:20'));
  });

  test('l\'attente est retrouvée au lancement suivant', () async {
    SyncHealth.started();
    await pumpEventQueue();
    final since = SyncHealth.state.value.pendingSince;
    SyncHealth.debugReset();
    await SyncHealth.load();
    expect(SyncHealth.state.value.pendingSince, since);
  });

  testWidgets('bandeau seulement quand rien ne part, feuille avec l\'erreur', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SyncBanner(onOpen: () {}))));
    await t.pump();
    expect(find.byKey(const ValueKey('sync-banner')), findsNothing);
    SyncHealth.state.value = SyncState(pendingSince: DateTime.now().subtract(const Duration(days: 2)), error: 'permission-denied');
    await t.pump();
    expect(find.byKey(const ValueKey('sync-banner')), findsOneWidget);

    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SyncStatusView(account: 'a@b.c', onRetry: () async => 'permission-denied', onBackup: () {}, onLogs: () {}))));
    expect(find.text('permission-denied'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('sync-retry')));
    await t.pump();
    await t.pump();
    expect(find.text('Toujours bloqué.'), findsOneWidget);
  });
}

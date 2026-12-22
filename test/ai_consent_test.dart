import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/ai_consent.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/widgets/delete_account.dart';
import 'package:productivitwo_v1/widgets/privacy_policy_screen.dart';

void main() {
  bool? answer;
  bool? result;
  setUp(() {
    answer = null;
    result = null;
    AiConsent.debugRead = () => answer;
    AiConsent.debugWrite = (v) => answer = v;
  });
  tearDown(() {
    AiConsent.debugRead = null;
    AiConsent.debugWrite = null;
  });

  Future<void> ask(WidgetTester t, {bool auto = false}) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => result = await AiConsent.ensure(c, FirestoreSync(), auto: auto),
          child: const Text('go'),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
  }

  testWidgets('la première fois, on demande ; oui est retenu', (t) async {
    await ask(t);
    expect(find.byKey(const ValueKey('ai-consent')), findsOneWidget);
    expect(find.textContaining('Anthropic'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('ai-consent-yes')));
    await t.pumpAndSettle();
    expect(result, true);
    expect(answer, true);

    await ask(t);
    expect(find.byKey(const ValueKey('ai-consent')), findsNothing);
    expect(result, true);
  });

  testWidgets('un refus : l\'écran automatique ne redemande pas, le bouton si', (t) async {
    await ask(t);
    await t.tap(find.byKey(const ValueKey('ai-consent-no')));
    await t.pumpAndSettle();
    expect(result, false);
    expect(answer, false);

    await ask(t, auto: true);
    expect(find.byKey(const ValueKey('ai-consent')), findsNothing);
    expect(result, false);

    await ask(t);
    expect(find.byKey(const ValueKey('ai-consent')), findsOneWidget);
  });

  testWidgets('fermer la question ne vaut ni oui ni non', (t) async {
    await ask(t);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(result, false);
    expect(answer, null);
  });

  testWidgets('Paramètres : on peut retirer l\'accord', (t) async {
    answer = true;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: AiConsentSetting(sync: FirestoreSync()))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('settings-ai-consent')));
    await t.pumpAndSettle();
    expect(answer, false);
    expect(find.text('Rien n\'est envoyé à une IA'), findsOneWidget);
  });

  test('seul un oui explicite compte', () {
    expect(AiConsent.parse(null), null);
    expect(AiConsent.parse({'granted': 'true'}), null);
    expect(AiConsent.parse({'granted': true}), true);
  });

  test('un échec de suppression dit quoi faire', () {
    expect(deleteAccountErrorText(DeleteAccountFailure.network), contains('ton compte existe encore'));
    expect(deleteAccountErrorText(DeleteAccountFailure.activeCoach), contains('coach'));
  });

  testWidgets('la politique de confidentialité s\'affiche en entier', (t) async {
    await t.pumpWidget(const MaterialApp(home: PrivacyPolicyScreen()));
    await t.scrollUntilVisible(find.textContaining('10. Modifications'), 600);
    expect(find.textContaining('10. Modifications'), findsOneWidget);
  });
}

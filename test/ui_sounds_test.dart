import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/ui_sounds.dart';
import 'package:productivitwo_v1/widgets/confirm_done.dart';
import 'package:productivitwo_v1/widgets/ui_sounds_setting.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final played = <UiSound>[];

  setUp(() {
    played.clear();
    UiSounds.enabled = true;
    UiSounds.debugOnPlay = played.add;
  });
  tearDown(() => UiSounds.debugOnPlay = null);

  test('un +1 posé à la main s\'entend ; un retrait, une coche du chrono ou « sound: false » non', () {
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    final day = DateTime(2026, 12, 12);
    logic.incHabit('r1', 1, day);
    expect(played, [UiSound.plus]);
    logic.incHabit('r1', 3, day);
    expect(played, [UiSound.plus, UiSound.plus], reason: 'un seul son pour +3');
    logic.incHabit('r1', -1, day);
    logic.incHabit('r1', 1, day, hitIds: ['time-r1-20261212-1']);
    logic.incHabit('r1', 1, day, sound: false);
    expect(played.length, 2);
  });

  test('le +1 du lanceur de routines (bouton flottant) s\'entend aussi, pas le −1', () {
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    final day = DateTime(2026, 12, 12);
    logic.incHabitWithAssocEvent('r1', 1, day);
    expect(played, [UiSound.plus]);
    logic.incHabitWithAssocEvent('r1', -1, day);
    expect(played.length, 1);
  });

  test('sons coupés : plus rien ne part, et le réglage est gardé sur l\'appareil', () async {
    SharedPreferences.setMockInitialValues({});
    await UiSounds.setEnabled(false);
    UiSounds.play(UiSound.check);
    UiSounds.play(UiSound.hit);
    expect(played, isEmpty);
    UiSounds.enabled = true;
    await UiSounds.load();
    expect(UiSounds.enabled, isFalse);
    await UiSounds.setEnabled(true);
    UiSounds.play(UiSound.check);
    expect(played, [UiSound.check]);
  });

  testWidgets('« Oui, c\'est fait » joue la coche ; « Annuler » et sound: false, rien', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));

    Future<bool> ask(String button, {bool sound = true}) async {
      final f = confirmDone(ctx, title: 'Corriger les copies', sound: sound);
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      return f;
    }

    expect(await ask('Annuler'), isFalse);
    expect(played, isEmpty);
    expect(await ask("Oui, c'est fait"), isTrue);
    expect(played, [UiSound.check]);
    expect(await ask("Oui, c'est fait", sound: false), isTrue);
    expect(played, [UiSound.check]);
  });

  test('changement de rang : un son quand on monte, un autre quand on descend', () {
    expect(rankChangeSound(from: 15, to: 16), UiSound.rankUp);
    expect(rankChangeSound(from: 14, to: 17), UiSound.rankUp);
    expect(rankChangeSound(from: 16, to: 15), UiSound.rankDown);
  });

  test('chaque son a son fichier dans assets/audio', () {
    for (final s in UiSound.values) {
      expect(File('assets/audio/${s.file}').existsSync(), isTrue, reason: s.file);
    }
  });

  test('la réponse de l\'appareil se lit en clair', () {
    expect(uiSoundStatusLabel('ok cat=AVAudioSessionCategoryAmbient vol=62'), 'Joué · volume du téléphone à 62 %');
    expect(uiSoundStatusLabel('ok cat=AVAudioSessionCategoryPlayback vol=0'), 'Joué, mais le volume du téléphone est à zéro');
    expect(uiSoundStatusLabel('ok'), 'Joué');
    expect(uiSoundStatusLabel('no_file'), contains('introuvable'));
    expect(uiSoundStatusLabel('refused'), contains('refusé'));
    expect(uiSoundStatusLabel('error: boom'), 'Pas joué : error: boom');
  });

  testWidgets('Paramètres : l\'interrupteur coupe tout, « Écouter » joue chaque son et dit le résultat', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: UiSoundsSetting())));
    expect(find.text('Coche, +1, tir du Sniper, rang, blocs · au volume du téléphone'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-ui-sound-status')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings-ui-sound-hit')));
    await tester.pumpAndSettle();
    expect(played, [UiSound.hit]);
    expect(find.text('Joué'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-ui-sound-rankUp')));
    await tester.tap(find.byKey(const ValueKey('settings-ui-sound-rankDown')));
    await tester.pumpAndSettle();
    expect(played, [UiSound.hit, UiSound.rankUp, UiSound.rankDown]);
    played.removeRange(1, 3);

    await tester.tap(find.byKey(const ValueKey('settings-ui-sounds')));
    await tester.pumpAndSettle();
    expect(UiSounds.enabled, isFalse);
    expect(find.text('Coupés · les vibrations restent'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-ui-sound-plus')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings-ui-sounds')));
    await tester.pumpAndSettle();
    expect(played, [UiSound.hit, UiSound.check], reason: 'rallumer joue la coche');
  });
}

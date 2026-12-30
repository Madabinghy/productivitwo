import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Les petits sons de l'interface (2026-12-12, premier lot : trois sons ; 2026-12-16 : le rang gagné ou perdu).
enum UiSound {
  /// Une action ou une étape cochée.
  check('ui_check.wav'),

  /// Un +1 de routine.
  plus('ui_plus.wav'),

  /// Un tir « Touché » du Sniper.
  hit('ui_hit.wav'),

  /// Un rang gagné sur la jauge des 7 jours.
  rankUp('ui_rank_up.wav'),

  /// Un rang perdu.
  rankDown('ui_rank_down.wav'),

  /// Un bloc du programme qui change de quart d'heure sous le doigt (très discret).
  blockTick('ui_block_tick.wav'),

  /// Un bloc posé dans la journée.
  blockDrop('ui_block_drop.wav');

  const UiSound(this.file);
  final String file;
}

/// Le son d'un changement de rang : on monte ou on descend.
UiSound rankChangeSound({required int from, required int to}) => to > from ? UiSound.rankUp : UiSound.rankDown;

/// Ce que l'iPhone a répondu, en clair (ligne de test des Paramètres).
String uiSoundStatusLabel(String status) {
  if (status.startsWith('ok')) {
    final vol = int.tryParse(RegExp(r'vol=(\d+)').firstMatch(status)?.group(1) ?? '');
    if (vol == null) return 'Joué';
    if (vol == 0) return 'Joué, mais le volume du téléphone est à zéro';
    return 'Joué · volume du téléphone à $vol %';
  }
  return switch (status) {
    'no_file' => 'Pas joué : le fichier du son est introuvable dans l\'app',
    'refused' => 'Pas joué : l\'iPhone a refusé de lancer le son',
    'unsupported' => 'Les sons ne marchent que sur iPhone pour l\'instant',
    'off' => 'Sons coupés',
    _ => 'Pas joué : $status',
  };
}

/// Joue un son court au volume du téléphone. Sur iPhone : canal
/// `productivitwo/sounds` (`AppDelegate.playUiSound`, un lecteur par son).
/// Sans minuteur en attente, le son se tait en mode silencieux et se mêle à la
/// musique ; avec un minuteur en attente (`Alarm.hasAlarm`), la session audio
/// reste celle du package `alarm` : le son passe aussi en mode silencieux.
/// Ailleurs (Android, web) : rien pour l'instant.
/// Réglage par appareil (Paramètres › « Sons de l'app »), allumé par défaut.
class UiSounds {
  static const _ch = MethodChannel('productivitwo/sounds');
  static const _prefKey = 'ui_sounds_on';

  static bool enabled = true;

  /// Tests : reçoit chaque son demandé au lieu du canal natif.
  @visibleForTesting
  static void Function(UiSound sound)? debugOnPlay;

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      enabled = p.getBool(_prefKey) ?? true;
    } catch (_) {}
  }

  static Future<void> setEnabled(bool on) async {
    enabled = on;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefKey, on);
    } catch (_) {}
  }

  static void play(UiSound sound) {
    test(sound);
  }

  /// Joue le son et rend la réponse de l'appareil (« ok … », « no_file »,
  /// « refused », « unsupported », « off »…) : voir [uiSoundStatusLabel].
  static Future<String> test(UiSound sound) async {
    if (!enabled) return 'off';
    final hook = debugOnPlay;
    if (hook != null) {
      hook(sound);
      return 'ok';
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return 'unsupported';
    try {
      // Dans le doute (réponse lente, erreur), on fait comme si un minuteur attendait.
      var pending = true;
      try {
        pending = await Alarm.hasAlarm().timeout(const Duration(milliseconds: 150), onTimeout: () => true);
      } catch (_) {}
      final r = await _ch.invokeMethod<String>('play', {'asset': 'assets/audio/${sound.file}', 'keepSession': pending});
      return r ?? 'no_answer';
    } catch (e) {
      return 'error: $e';
    }
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Les petits sons de l'interface (2026-12-12, premier lot : trois sons).
enum UiSound {
  /// Une action ou une étape cochée.
  check('ui_check.wav'),

  /// Un +1 de routine.
  plus('ui_plus.wav'),

  /// Un tir « Touché » du Sniper.
  hit('ui_hit.wav');

  const UiSound(this.file);
  final String file;
}

/// Joue un son court sans toucher à la session audio de l'app : sur iPhone,
/// les sons système d'iOS (canal `productivitwo/sounds`, `AppDelegate`), qui
/// se taisent en mode silencieux et ne coupent ni la musique ni l'alarme du
/// minuteur. Ailleurs (Android, web) : rien pour l'instant.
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
    if (!enabled) return;
    final hook = debugOnPlay;
    if (hook != null) {
      hook(sound);
      return;
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      _ch.invokeMethod<void>('play', {'asset': 'assets/audio/${sound.file}'}).catchError((_) {});
    } catch (_) {}
  }
}

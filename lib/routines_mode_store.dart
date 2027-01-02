import 'package:shared_preferences/shared_preferences.dart';

/// Le côté choisi dans Aujourd'hui (la page ou la liste des routines), gardé sur l'appareil : il ne change que par
/// un geste de l'utilisateur, pas quand l'app est fermée, qu'un chrono part ou qu'on change d'onglet.
class RoutinesModeStore {
  static const _key = 'today_routines_mode';
  static bool on = false;

  /// Lu avant le premier affichage, pour que l'app s'ouvre directement du bon côté.
  static Future<void> load() async {
    try {
      on = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
    } catch (_) {}
  }

  static Future<void> save(bool v) async {
    on = v;
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, v);
    } catch (_) {}
  }
}

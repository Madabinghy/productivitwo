import 'package:shared_preferences/shared_preferences.dart';

/// Le dernier rang VU sur cet appareil (jauge des 7 jours, `utils/hours_rank.dart`) : sert seulement à annoncer
/// « Promu » / « Rétrogradé » une fois. Le rang lui-même n'est jamais stocké, il se recalcule.
class HoursRankStore {
  static const _key = 'hours_rank_seen';
  static int? _seen;
  static bool _loaded = false;

  static bool get loaded => _loaded;
  static int? get seen => _seen;

  /// Tests : repart de rien.
  static void resetForTest({int? seen, bool loaded = false}) {
    _seen = seen;
    _loaded = loaded;
  }

  static Future<void> load() async {
    if (_loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      _seen = p.getInt(_key);
    } catch (_) {}
    _loaded = true;
  }

  static Future<void> save(int level) async {
    _seen = level;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_key, level);
    } catch (_) {}
  }
}

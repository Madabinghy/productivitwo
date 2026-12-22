import 'dart:convert';

import 'package:productivitwo_v1/utils/life_natures.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La nature choisie à la main pour un domaine (Organisation, appui long sur
/// sa tuile) : gardée sur l'appareil (`life_natures`) et dans le compte
/// (`data/meta.lifeNatures`, 2026-12-22 : le web et Claude la lisent). Lue par Organisation et
/// par le calcul du temps de détente.
class LifeNatureStore {
  static const _kPref = 'life_natures';
  static Map<String, DomainNature> overrides = const {};

  static Future<Map<String, DomainNature>> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_kPref);
      overrides = raw == null ? const {} : parseNatures(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {}
    return overrides;
  }

  static Future<void> set(String domainId, DomainNature nature) => _save({...overrides, domainId: nature});

  /// Les natures du compte gagnent sur celles de l'appareil. Rend celles que
  /// seul l'appareil connaît (choisies avant le partage) : à écrire dans le compte.
  static Future<Map<String, String>> adopt(Map<String, DomainNature> account) async {
    final local = await load();
    if (account.entries.any((e) => local[e.key] != e.value)) await _save({...local, ...account});
    return {for (final e in local.entries) if (!account.containsKey(e.key)) e.key: e.value.name};
  }

  static Future<void> _save(Map<String, DomainNature> next) async {
    overrides = next;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kPref, jsonEncode(overrides.map((k, v) => MapEntry(k, v.name))));
    } catch (_) {}
  }
}

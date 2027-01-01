import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:productivitwo_v1/utils/sync_state.dart';

/// Suivi des envois vers le compte, gardé sur l'appareil pour que l'attente
/// se compte d'un lancement à l'autre (voir [SyncState]).
class SyncHealth {
  static final ValueNotifier<SyncState> state = ValueNotifier(const SyncState());

  static const _kOk = 'sync_last_ok';
  static const _kPending = 'sync_pending_since';

  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final ok = DateTime.tryParse(p.getString(_kOk) ?? '');
      final pending = DateTime.tryParse(p.getString(_kPending) ?? '');
      final s = state.value;
      // Un envoi a pu finir pendant la lecture : le plus récent gagne.
      if (s.lastOkAt != null) return;
      state.value = SyncState(lastOkAt: ok, pendingSince: pending ?? s.pendingSince, error: s.error);
    } catch (_) {}
  }

  static void started() => _set(state.value.started(DateTime.now()));
  static void succeeded() => _set(state.value.succeeded(DateTime.now()));
  static void failed(Object e) => _set(state.value.failed('$e', DateTime.now()));

  static void _set(SyncState s) {
    final before = state.value;
    state.value = s;
    if (before.pendingSince == s.pendingSince && before.lastOkAt == s.lastOkAt) return;
    unawaited(_save(s));
  }

  static Future<void> _save(SyncState s) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (s.lastOkAt != null) await p.setString(_kOk, s.lastOkAt!.toIso8601String());
      if (s.pendingSince == null) {
        await p.remove(_kPending);
      } else {
        await p.setString(_kPending, s.pendingSince!.toIso8601String());
      }
    } catch (_) {}
  }

  @visibleForTesting
  static void debugReset([SyncState s = const SyncState()]) {
    _loaded = false;
    state.value = s;
  }
}

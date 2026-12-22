import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:productivitwo_v1/utils/coach_invite.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kCoacheeApiUrl = 'https://coacheeapi-dzos75b65q-uc.a.run.app';

/// Appel à `coacheeApi` (le côté coaché du lien). [fresh] redemande un jeton : juste après une connexion, l'ancien dit
/// encore « anonyme ».
Future<Map<String, dynamic>> coacheeCall(Map<String, dynamic> body, {bool fresh = false}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw Exception('Non connecté');
  final idToken = await user.getIdToken(fresh);
  final resp = await http
      .post(
        Uri.parse(_kCoacheeApiUrl),
        headers: {'Authorization': 'Bearer $idToken', 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      )
      .timeout(const Duration(seconds: 30));
  final data = resp.body.isNotEmpty ? jsonDecode(resp.body) as Map<String, dynamic> : <String, dynamic>{};
  if (resp.statusCode >= 400) {
    throw Exception((data['error'] as String?) ?? 'HTTP ${resp.statusCode}');
  }
  return data;
}

/// Bouge à chaque changement du lien (invitation reçue, réponse, partage) : la carte d'Aujourd'hui se relit.
final coachLinkChanged = ValueNotifier<int>(0);

/// L'invitation reçue, gardée sur l'appareil le temps de se connecter.
class CoachInviteStore {
  static const _kInvite = 'coach_invite';
  static const _kLater = 'coach_card_later';

  static Future<CoachInvite?> load() async =>
      CoachInvite.parse((await SharedPreferences.getInstance()).getString(_kInvite));

  static Future<void> save(CoachInvite invite) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kInvite, invite.stored);
    await p.remove(_kLater);
    coachLinkChanged.value++;
  }

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_kInvite);

  /// « Plus tard » sur la carte d'Aujourd'hui : trois jours sans la revoir.
  static Future<void> later(DateTime now) async =>
      (await SharedPreferences.getInstance()).setInt(_kLater, now.add(const Duration(days: 3)).millisecondsSinceEpoch);

  static Future<bool> isLater(DateTime now) async =>
      ((await SharedPreferences.getInstance()).getInt(_kLater) ?? 0) > now.millisecondsSinceEpoch;
}

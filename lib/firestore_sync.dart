import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:productivitwo_v1/catalog/routine_catalog.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:collection/collection.dart';
import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:productivitwo_v1/utils/routine_moments.dart' show momentWindowsToJson;
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/utils/actions_logic.dart' show attachOwnActionToProject;
import 'package:productivitwo_v1/utils/default_estimate.dart';
import 'package:productivitwo_v1/utils/intervention_builder.dart';
import 'package:productivitwo_v1/utils/folder_merge.dart';
import 'package:productivitwo_v1/gold_economy.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/coach_messages.dart';
import 'package:productivitwo_v1/utils/elan_logic.dart' show dedupeMoodMarks;
import 'package:productivitwo_v1/battle_sim.dart';
import 'package:productivitwo_v1/territory.dart';
import 'package:productivitwo_v1/dev_logger.dart';
import 'package:productivitwo_v1/sync_health.dart';
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/today_logic.dart'
    show blockStartMin, kSkipLetGo, kSkipUnavailable, mirrorKey, settleBlocksByWork;
import 'package:productivitwo_v1/utils/week_planner.dart' show carrySlot, minToClock;
import 'package:productivitwo_v1/utils/project_patch.dart';
import 'package:productivitwo_v1/utils/project_merge.dart';
import 'package:productivitwo_v1/utils/week_capacity.dart';

enum DeleteAccountFailure { activeCoach, network }

class DeleteAccountException implements Exception {
  final DeleteAccountFailure failure;
  const DeleteAccountException(this.failure);
}

/// Synchronisation Firestore.
/// Structure : users/{uid}/<collection>/{id}
class FirestoreSync {
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  String? get uid => _auth.currentUser?.uid;

  DocumentReference _meta() => _db.doc('users/$uid/data/meta');

  /// Interrupteur « Messages ORION / coach » (push FCM) : absent = activé.
  /// Lu par le serveur (`pushAllowed`, `functions/src/push_rules.ts`).
  Future<bool> fetchOrionPushEnabled() async {
    if (uid == null) return true;
    final snap = await _db.doc('users/$uid/orion_config/main').get();
    return snap.data()?['pushEnabled'] != false;
  }

  Future<void> setOrionPushEnabled(bool on) async {
    if (uid == null) return;
    await _db.doc('users/$uid/orion_config/main').set({'pushEnabled': on}, SetOptions(merge: true));
  }
  CollectionReference _col(String name) =>
      _db.collection('users/$uid/$name');

  // ── Auth ────────────────────────────────────────────────────────────────────

  bool get isAnonymous => _auth.currentUser?.isAnonymous ?? true;
  String? get appleEmail => _auth.currentUser?.email;
  Stream<String?> get authUidChanges => _auth.authStateChanges().map((u) => u?.uid);

  // Dernier compte vu sur cet appareil ('account:<uid>' = Apple/email,
  // 'anon:<uid>'). Sert à ne JAMAIS recréer un anonyme par-dessus une session
  // Apple simplement absente au démarrage (Keychain pas encore restauré ou
  // verrouillé) : c'est ce qui « déconnectait » l'utilisateur et forkait ses
  // données sur un compte fantôme (constaté à répétition, 2026-09-30).
  static const _kLastAccountKey = 'auth_last_account';
  static const _kLastLabelKey = 'auth_last_label';

  /// Attend la restauration de la session persistée avant de conclure « pas
  /// d'utilisateur » : `currentUser` peut être null quelques centaines de ms
  /// après `initializeApp`.
  Future<String?> restoredUid({Duration timeout = const Duration(seconds: 3)}) async {
    if (_auth.currentUser != null) return _auth.currentUser!.uid;
    try {
      final u = await _auth.authStateChanges().first.timeout(timeout);
      return u?.uid ?? _auth.currentUser?.uid;
    } catch (_) {
      return _auth.currentUser?.uid;
    }
  }

  Future<void> rememberAccount() async {
    final u = _auth.currentUser;
    if (u == null) return;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kLastAccountKey, '${u.isAnonymous ? 'anon' : 'account'}:${u.uid}');
    if (!u.isAnonymous) {
      final apple = u.providerData.any((i) => i.providerId == 'apple.com');
      await p.setString(_kLastLabelKey, apple ? 'Apple' : (u.email ?? 'un lien email'));
    }
  }

  /// Un compte Apple/email a déjà été utilisé ici (et pas déconnecté exprès).
  Future<bool> hadNamedAccount() async {
    final p = await SharedPreferences.getInstance();
    return (p.getString(_kLastAccountKey) ?? '').startsWith('account:');
  }

  /// Dernier compte Apple ou email utilisé ici, et comment s'y connecter.
  Future<({String uid, String label})?> previousAccount() async {
    final p = await SharedPreferences.getInstance();
    final last = p.getString(_kLastAccountKey) ?? '';
    if (!last.startsWith('account:')) return null;
    return (uid: last.substring('account:'.length), label: p.getString(_kLastLabelKey) ?? 'un autre compte');
  }

  /// Abandonne le compte vide que la connexion vient de créer ; l'appareil
  /// attend de nouveau son compte habituel ([previous]).
  Future<void> dropNewAccount(({String uid, String label}) previous) async {
    final u = _auth.currentUser;
    try {
      await u?.delete();
    } catch (_) {/* compte vide laissé côté serveur : sans conséquence */}
    await _auth.signOut();
    final p = await SharedPreferences.getInstance();
    await p.setString(_kLastAccountKey, 'account:${previous.uid}');
    await p.setString(_kLastLabelKey, previous.label);
  }

  Future<void> forgetAccount() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kLastAccountKey);
    await p.remove(_kLastLabelKey);
  }

  Future<String> signInAnonymously() async {
    if (_auth.currentUser != null) return _auth.currentUser!.uid;
    final cred = await _auth.signInAnonymously();
    await rememberAccount();
    return cred.user!.uid;
  }

  // Retourne true si c'est une nouvelle connexion (compte créé),
  // false si c'est une reconnexion (données Firestore existantes à télécharger).
  Future<({bool isNew, String uid})> signInWithApple() async {
    final rawNonce = _generateNonce();
    final nonce = _sha256(rawNonce);

    final appleCredential = await SignInWithApple.getAppleIDCredential(
      scopes: [AppleIDAuthorizationScopes.email],
      nonce: nonce,
    );

    final idToken = appleCredential.identityToken;
    if (idToken == null || idToken.isEmpty) {
      throw FirebaseAuthException(
        code: 'apple-token-null',
        message: 'Apple n\'a pas retourné de token d\'identité. Réessaie.',
      );
    }

    final oauthCredential = OAuthProvider('apple.com').credential(
      idToken: idToken,
      rawNonce: rawNonce,
      // firebase_auth ≥ 5.2 exige aussi l'accessToken (= authorizationCode Apple) :
      // sans lui, Firebase rejette avec « Invalid OAuth response from apple.com ».
      accessToken: appleCredential.authorizationCode,
    );

    // Connexion directe sans linkWithCredential :
    // linkWithCredential "consomme" le token Apple même en cas d'échec,
    // rendant tout appel suivant invalide. La migration des données locales
    // est gérée dans apple_sign_in_button.dart via pushAll/pull.
    final cred = await _auth.signInWithCredential(oauthCredential);
    await rememberAccount();
    final isNew = cred.additionalUserInfo?.isNewUser ?? false;
    return (isNew: isNew, uid: cred.user!.uid);
  }

  // URL de continuation pour le magic link — doit être dans les domaines autorisés Firebase
  static const _emailLinkUrl = 'https://app.productivitwo.com/email-signin';

  Future<void> sendSignInLink(String email) async {
    final settings = ActionCodeSettings(
      url: _emailLinkUrl,
      handleCodeInApp: true,
      iOSBundleId: 'com.madabinghy.productivitwo',
      androidPackageName: 'com.madabinghy.productivitwo',
      androidInstallApp: true,
      androidMinimumVersion: '21',
    );
    await _auth.sendSignInLinkToEmail(email: email, actionCodeSettings: settings);
  }

  Future<({bool isNew, String uid})> signInWithEmailLink(String email, String link) async {
    if (!_auth.isSignInWithEmailLink(link)) {
      throw FirebaseAuthException(
        code: 'invalid-email-link',
        message: 'Ce lien de connexion n\'est pas valide.',
      );
    }
    final credential = EmailAuthProvider.credentialWithLink(email: email, emailLink: link);
    UserCredential cred;
    if (_auth.currentUser != null && _auth.currentUser!.isAnonymous) {
      try {
        cred = await _auth.currentUser!.linkWithCredential(credential);
      } on FirebaseAuthException catch (e) {
        // Compte déjà créé en amont (webhook systeme.io → formation) : on ne peut
        // pas lier le compte anonyme, on bascule sur le compte existant qui porte
        // déjà les domaines/activités générés par la formation.
        if (e.code == 'email-already-in-use' || e.code == 'credential-already-in-use') {
          cred = await _auth.signInWithCredential(credential);
        } else {
          rethrow;
        }
      }
    } else {
      cred = await _auth.signInWithCredential(credential);
    }
    await rememberAccount();
    final isNew = cred.additionalUserInfo?.isNewUser ?? false;
    return (isNew: isNew, uid: cred.user!.uid);
  }

  String? get userEmail => _auth.currentUser?.email;
  bool isEmailSignInLink(String link) => _auth.isSignInWithEmailLink(link);

  Future<void> signOut() async {
    // Déconnexion VOULUE : on oublie le compte, l'anonyme qui suit est légitime.
    await forgetAccount();
    await _auth.signOut();
    await _auth.signInAnonymously();
    await rememberAccount();
  }

  static String _generateNonce([int length = 32]) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  static String _sha256(String input) {
    final bytes = utf8.encode(input);
    return sha256.convert(bytes).toString();
  }

  // ── Push ────────────────────────────────────────────────────────────────────
  //
  // Push DELTA réel : on garde en mémoire l'empreinte JSON du dernier état
  // poussé (ou lu du remote) par doc, et on n'écrit QUE les docs nouveaux ou
  // modifiés. Avant : chaque save débouncé réécrivait les 8 collections
  // ENTIÈRES (sessions + activités + routines + hits…) → des dizaines de
  // milliers d'écritures Firestore par jour pour de simples coches.
  //
  // Au premier push d'une session (cache vide), la collection distante est lue
  // une fois : elle sert à la réconciliation des hard-deletes ET à amorcer le
  // cache (un doc identique au remote n'est pas réécrit — les lectures coûtent
  // ~10× moins cher que les écritures).

  final Map<String, Map<String, String>> _pushedJson = {};
  final Set<String> _reconciledCollections = {};
  String? _pushedMetaJson;
  String? _pushCacheUid;
  int _pushSeq = 0;

  /// Encodage canonique (clés triées récursivement) pour comparer deux
  /// versions d'un doc — l'ordre des clés du remote peut différer du toJson.
  static Object? _canon(Object? v) {
    if (v is Map) {
      final keys = v.keys.map((k) => k.toString()).toList()..sort();
      return {for (final k in keys) k: _canon(v[k])};
    }
    if (v is List) return v.map(_canon).toList();
    if (v is num || v is bool || v is String || v == null) return v;
    return v.toString(); // DateTime, Timestamp… — seule l'égalité compte
  }

  @visibleForTesting
  static String stableJson(Map m) => jsonEncode(_canon(m));

  static String _stableJson(Map m) => stableJson(m);

  void _resetPushCacheIfUserChanged() {
    if (_pushCacheUid == uid) return;
    _pushedJson.clear();
    _reconciledCollections.clear();
    _pushedMetaJson = null;
    _pushedSnapshotJson = null;
    _pushCacheUid = uid;
  }

  /// Push complet forcé (connexion, seed de compte) : invalide le cache delta
  /// puis re-diffe tout contre le remote.
  Future<void> pushAll(AppState st) {
    _pushedJson.clear();
    _reconciledCollections.clear();
    _pushedMetaJson = null;
    return pushDeltas(st);
  }

  Future<void> pushDeltas(AppState st) async {
    if (uid == null) return;
    _resetPushCacheIfUserChanged();
    final push = ++_pushSeq;
    SyncHealth.started();
    try {
      await Future.wait([
        _pushCollection(st.domains.map((e) => e.toJson()).toList(), 'domains'),
        _pushCollection(st.activities.map((e) => e.toJson()).toList(), 'activities'),
        _pushCollection(st.sessions.map((e) => e.toJson()).toList(), 'sessions'),
        _pushCollection(st.habitProgress.map((e) => e.toJson()).toList(), 'habitProgress'),
        _pushCollection(st.habitHits.map((e) => e.toJson()).toList(), 'habitHits'),
        _pushCollection(st.moodMarks.map((e) => e.toJson()).toList(), 'mood_marks'),
        _pushCollection(st.chainRuns.map((e) => e.toJson()).toList(), 'chain_runs'),
        _pushCollection(st.redemptions.map((e) => e.toJson()).toList(), 'redemptions'),
        _pushCollection(st.blocks.map((e) => e.toJson()).toList(), 'blocks'),
        _pushCollection(st.earnedBadges.map((e) => e.toJson()).toList(), 'badges'),
        _pushMeta(st),
      ]);
      // Hors connexion, une lecture peut venir de la copie de l'appareil et
      // faire croire que tout est déjà en ligne : on attend l'accord du serveur.
      await _db.waitForPendingWrites();
      // Un envoi plus récent a pu partir entre-temps : c'est lui qui conclut.
      if (push == _pushSeq) SyncHealth.succeeded();
    } catch (e) {
      SyncHealth.failed(e);
      devLog.error('Envoi des données échoué', tag: 'FIREBASE', error: e);
    }
  }

  /// « Réessayer » : rouvre la connexion, vérifie que le serveur répond, puis
  /// renvoie tout. Retourne null si tout est parti, sinon l'erreur en clair.
  Future<String?> retryPush(AppState st) async {
    if (uid == null) return 'Aucun compte connecté sur ce téléphone.';
    try {
      await _db.disableNetwork().timeout(const Duration(seconds: 5), onTimeout: () {});
      await _db.enableNetwork().timeout(const Duration(seconds: 5), onTimeout: () {});
      await _meta().get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
      await pushAll(st).timeout(const Duration(seconds: 60));
    } on TimeoutException {
      const msg = 'Le serveur ne répond pas.';
      SyncHealth.failed(msg);
      return msg;
    } catch (e) {
      SyncHealth.failed(e);
      return '$e';
    }
    return SyncHealth.state.value.pendingSince == null ? null : SyncHealth.state.value.error;
  }

  /// Le doc meta n'est réécrit que si son contenu a changé. `lastSync`
  /// (serverTimestamp, jamais lu nulle part) est exclu de l'empreinte.
  Future<void> _pushMeta(AppState st) async {
    final metaMap = _encodeMeta(st);
    final probe = Map<String, dynamic>.from(metaMap)..remove('lastSync');
    final json = _stableJson(probe);
    if (json == _pushedMetaJson) return;
    await _meta().set(metaMap, SetOptions(merge: true));
    _pushedMetaJson = json;
  }

  Future<void> _pushCollection(
      List<Map<String, dynamic>> items, String name) async {
    final col = _col(name);
    final cache = _pushedJson.putIfAbsent(name, () => <String, String>{});

    // Premier push de la session : lecture unique du remote pour (1) réconcilier
    // les hard-deletes, (2) amorcer le cache — un doc local identique au remote
    // ne sera pas réécrit. Ensuite, plus aucune lecture : les suppressions
    // passent par le soft-delete (deleted:true), qui est un delta normal.
    final deletes = <DocumentReference>[];
    if (!_reconciledCollections.contains(name)) {
      final existing = await col.get();
      final localIds = items.map((e) => e['id'] as String).toSet();
      for (final doc in existing.docs) {
        final data = doc.data() as Map<String, dynamic>?;
        if (localIds.contains(doc.id)) {
          if (data != null) cache[doc.id] = _stableJson(data);
        } else if (data?['deleted'] == true) {
          // Item soft-deleted que le local n'a plus : hard-delete. Sinon (créé
          // par MCP pendant que l'app tournait) : laisser, mergé au prochain pull.
          deletes.add(doc.reference);
        }
      }
      _reconciledCollections.add(name);
    }

    // Ne garde que les docs nouveaux ou réellement modifiés.
    final changed = <String, Map<String, dynamic>>{};
    final encoded = <String, String>{};
    for (final item in items) {
      final id = item['id'] as String;
      final json = _stableJson(item);
      if (cache[id] == json) continue;
      changed[id] = item;
      encoded[id] = json;
    }
    if (deletes.isEmpty && changed.isEmpty) return;

    // Batches ≤ 450 opérations (limite Firestore : 500 — l'ancien code plantait
    // silencieusement au-delà). Le cache n'est mis à jour qu'après commit réussi.
    var batch = _db.batch();
    var ops = 0;
    var pendingIds = <String>[];
    Future<void> flush() async {
      if (ops == 0) return;
      await batch.commit();
      for (final id in pendingIds) {
        cache[id] = encoded[id]!;
      }
      pendingIds = <String>[];
      batch = _db.batch();
      ops = 0;
    }

    for (final ref in deletes) {
      batch.delete(ref);
      ops++;
      if (ops >= 450) await flush();
    }
    for (final entry in changed.entries) {
      batch.set(col.doc(entry.key), entry.value);
      pendingIds.add(entry.key);
      ops++;
      if (ops >= 450) await flush();
    }
    await flush();
  }

  // ── Pull ────────────────────────────────────────────────────────────────────

  Future<AppState?> pull() async {
    if (uid == null) return null;
    try {
      final results = await Future.wait([
        _meta().get(),
        _col('domains').get(),
        _col('activities').get(),
        _col('sessions').get(),
        _col('habitProgress').get(),
        _col('habitHits').get(),
        _col('blocks').get(),
        _col('badges').get(),
        _col('redemptions').get(),
        _col('mood_marks').get(),
        _col('chain_runs').get(),
      ]);

      final metaDoc = results[0] as DocumentSnapshot;
      // Si le meta n'existe pas encore, on continue avec des valeurs par défaut
      // (ne pas retourner null — sinon le merge ne se fait jamais)
      final meta = metaDoc.exists
          ? metaDoc.data() as Map<String, dynamic>
          : <String, dynamic>{};

      List<Map<String, dynamic>> docs(int idx) =>
          (results[idx] as QuerySnapshot)
              .docs
              .map((d) => d.data() as Map<String, dynamic>)
              .toList();

      return AppState(
        domains: docs(1).map(Domain.from).toList(),
        activities: docs(2).map(Activity.from).toList(),
        sessions: docs(3).map(Session.from).toList(),
        habitProgress: docs(4).map(HabitProgress.from).toList(),
        habitHits: docs(5).map(HabitHit.from).toList(),
        blocks: docs(6).map(DayBlock.from).toList(),
        earnedBadges: docs(7)
            .map(EarnedBadge.tryFrom)
            .whereType<EarnedBadge>()
            .toList(),
        redemptions: docs(8).map(Redemption.from).toList(),
        moodMarks: docs(9).map(MoodMark.from).toList(),
        chainRuns: docs(10).map(ChainRun.from).toList(),
        onboardingDone: meta['onboardingDone'] ?? false,
        challengesDone: meta['challengesDone'] ?? 0,
        challengeStreak: meta['challengeStreak'] ?? 0,
        lastChallengeYmd: meta['lastChallengeYmd'] as String?,
        dayGoalRoutines: (meta['dayGoalRoutines'] as int?) ?? 1,
        dayGoalBlocks: (meta['dayGoalBlocks'] as int?) ?? 1,
        dayGoalSince: meta['dayGoalSince'] as String?,
        wonDays: (meta['wonDays'] as List?)?.cast<String>(),
        ganttActionsByDay: (meta['ganttActionsByDay'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        dailyStakeByDay: (meta['dailyStakeByDay'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        dailyStakeSettledDays:
            (meta['dailyStakeSettledDays'] as List?)?.cast<String>(),
        challengeWinsByDay: (meta['challengeWinsByDay'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        battleShurikensByDay: (meta['battleShurikensByDay'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        gold: (meta['gold'] as num?)?.toInt() ?? 0,
        goldLifetime: (meta['goldLifetime'] as num?)?.toInt() ?? 0,
        goldLastProcessedDay: meta['goldLastProcessedDay'] as String?,
        goldInventory: (meta['goldInventory'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        goldGelDays: (meta['goldGelDays'] as List?)?.cast<String>(),
        goldTaskShieldDays:
            (meta['goldTaskShieldDays'] as List?)?.cast<String>(),
        goldBoostDays: (meta['goldBoostDays'] as List?)?.cast<String>(),
        cosmeticsOwned: (meta['cosmeticsOwned'] as List?)?.cast<String>(),
        activeTitle: meta['activeTitle'] as String?,
        activeAvatar: meta['activeAvatar'] as String?,
        unlockedLevel: (meta['unlockedLevel'] as num?)?.toInt() ?? 0,
        expeditionCleared:
            (meta['expeditionCleared'] as List?)?.cast<String>(),
        bossInvasions:
            (meta['bossInvasions'] as List?)?.cast<String>(),
        expeditionRevealed:
            (meta['expeditionRevealed'] as List?)?.cast<String>(),
        expeditionPos: meta['expeditionPos'] as String?,
        unifiedRevealed:
            (meta['unifiedRevealed'] as List?)?.cast<String>(),
        unifiedPos: meta['unifiedPos'] as String?,
        snoozedUntil: (meta['snoozedUntil'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), v.toString())),
        nowSkippedByYmd: _decodeByYmd(meta['nowSkippedByYmd']),
        nowDoneByYmd: _decodeByYmd(meta['nowDoneByYmd']),
        routinePushedByYmd: _decodeByYmd(meta['routinePushedByYmd']),
        expeditionPicked:
            (meta['expeditionPicked'] as List?)?.cast<String>(),
        expeditionEntities:
            (meta['expeditionEntities'] as List?)?.cast<String>(),
        expeditionChallenges:
            (meta['expeditionChallenges'] as List?)?.cast<String>(),
        expeditionDonjonLevel:
            (meta['expeditionDonjonLevel'] as num?)?.toInt() ?? 0,
        expeditionGuardianKilledLevel:
            (meta['expeditionGuardianKilledLevel'] as num?)?.toInt() ?? 0,
        weaponsSpent: (meta['weaponsSpent'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        pestKills: (meta['pestKills'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        redRoster: (meta['redRoster'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        craftSpent: (meta['craftSpent'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        releaseTokensUsed: (meta['releaseTokensUsed'] as num?)?.toInt() ?? 0,
        battleMasseEarned: (meta['battleMasseEarned'] as num?)?.toInt() ?? 0,
        battleMasseUsed: (meta['battleMasseUsed'] as num?)?.toInt() ?? 0,
        battleMasseToday: (meta['battleMasseToday'] as num?)?.toInt() ?? 0,
        battleMasseTodayYmd: (meta['battleMasseTodayYmd'] as String?) ?? '',
        deckResetYmd: (meta['deckResetYmd'] as String?) ?? '',
        turretRangeLevel: (meta['turretRangeLevel'] as num?)?.toInt() ?? 0,
        domTurretPos: (meta['domTurretPos'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), v.toString())),
        engagedEnemies: (meta['engagedEnemies'] as List?)?.cast<String>(),
        weaponPickups: (meta['weaponPickups'] as Map?)?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        collection: (meta['collection'] as List?)?.cast<String>(),
        collectionMeta: (meta['collectionMeta'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())),
        lastFreeStepYmd: meta['lastFreeStepYmd'] as String?,
        lastPestDrainAt: meta['lastPestDrainAt'] as String?,
        goldTodayGain: (meta['goldTodayGain'] as num?)?.toInt() ?? 0,
        goldTodayGainYmd: meta['goldTodayGainYmd'] as String?,
        goldEpochYmd: meta['goldEpochYmd'] as String?,
        lastQuestClaimedYmd: meta['lastQuestClaimedYmd'] as String?,
        questStreak: (meta['questStreak'] as num?)?.toInt() ?? 0,
        donjonKeysUsed:
            (meta['donjonKeysUsed'] as List?)?.map((e) => e.toString()).toList(),
        donjonKeysYmd: meta['donjonKeysYmd'] as String?,
        weeklyScoreTarget: meta['weeklyScoreTarget'] ?? 80,
        notifHour: meta['notifHour'] ?? 9,
        notifMinute: meta['notifMinute'] ?? 0,
        notifEnabled: meta['notifEnabled'] ?? true,
        reviewNotifHour: meta['reviewNotifHour'] ?? 21,
        reviewNotifMinute: meta['reviewNotifMinute'] ?? 0,
        reviewNotifEnabled: meta['reviewNotifEnabled'] ?? true,
        habitChecklistByHabitId: (meta['habitChecklistByHabitId'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(),
                (v as List?)?.map((e) => e.toString()).toList() ?? <String>[])),
        habitChecklistDone: (meta['habitChecklistDone'] as Map?)?.map(
            (k, v) => MapEntry(
                k.toString(),
                (v as Map?)?.map((pk, pv) => MapEntry(pk.toString(),
                        (pv as List?)?.map((e) => (e as num).toInt()).toList() ??
                            <int>[])) ??
                    <String, List<int>>{})),
      );
    } catch (e, stack) {
      devLog.error('pull() exception: $e\n${stack.toString().split('\n').take(5).join('\n')}', tag: 'FIREBASE');
      return null;
    }
  }

  // ── Merge des sessions de temps ────────────────────────────────────────────
  // Avant : « local gagne » par id. Un chrono arrêté sur le web (ou supprimé /
  // corrigé via le MCP) revenait ouvert depuis la copie locale du mobile, était
  // re-poussé tel quel, puis compté jusqu'à « maintenant » → sessions de
  // dizaines d'heures et semaines > 168 h. Règles :
  //  - remote `deleted` → la session disparaît (jamais ressuscitée par le local) ;
  //  - remote fermé, local encore ouvert → le remote gagne (arrêté ailleurs) ;
  //  - absente du remote ET ouverte depuis plus de [staleOpen] → chrono fantôme
  //    (hard-deleté ailleurs), on ne le re-pousse pas ;
  //  - sinon le local gagne (édition hors ligne).
  static const staleOpen = Duration(hours: 12);

  @visibleForTesting
  static List<Session> mergeSessions(
      List<Session> local, List<Session> remote, DateTime now) {
    final merged = {for (final r in remote) r.id: r};
    for (final l in local) {
      final r = merged[l.id];
      if (r == null) {
        if (l.endAt == null && now.difference(l.startAt) > staleOpen) continue;
        merged[l.id] = l;
        continue;
      }
      if (r.deleted) continue;
      if (r.endAt != null && l.endAt == null) continue;
      merged[l.id] = l;
    }
    merged.removeWhere((_, s) => s.deleted);
    return merged.values.toList();
  }

  // ── Merge local + remote ───────────────────────────────────────────────────
  // Stratégie : union par ID pour toutes les collections.
  // En cas de conflit sur le même (activité, jour) habitProgress, on garde la valeur max.
  // Les métadonnées scalaires (préférences) viennent du device local.
  static AppState merge(AppState local, AppState remote) {
    // Helpers
    Map<String, T> byId<T>(List<T> items, String Function(T) id) =>
        {for (final i in items) id(i): i};

    // Union simple : remote en base, local écrase par ID
    List<T> union<T>(List<T> localList, List<T> remoteList, String Function(T) id) {
      final map = byId(remoteList, id);
      for (final item in localList) map[id(item)] = item;
      return map.values.toList();
    }

    // habitProgress : clé composite (activityId + yyyymmdd) pour préserver chaque jour.
    // En cas de conflit sur le même (activité, jour), on garde la valeur max.
    String hpKey(HabitProgress h) => '${h.activityId}_${h.yyyymmdd}';
    final remoteHp = byId(remote.habitProgress, hpKey);
    final mergedHp = byId(local.habitProgress, hpKey);
    for (final entry in remoteHp.entries) {
      final loc = mergedHp[entry.key];
      if (loc == null || entry.value.value > loc.value) {
        mergedHp[entry.key] = entry.value;
      }
    }

    return AppState(
      // Domains : remote gagne + déduplication par nom. deleted:true → retiré du local
      domains: () {
        final remoteMap = byId(remote.domains, (d) => d.id);
        final merged = Map.of(remoteMap);
        for (final d in local.domains) {
          if (!remoteMap.containsKey(d.id) &&
              !remoteMap.values.any((r) => r.name == d.name)) {
            merged[d.id] = d;
          }
        }
        merged.removeWhere((_, d) => d.deleted);
        return merged.values.toList();
      }(),
      // Activities : remote gagne. Si deleted:true → retiré de l'état local (suppression réelle).
      // Exception : un champ que le document distant ne porte pas (réécrit par une version
      // plus ancienne de l'app) garde la valeur de l'appareil — `Activity.keepLocalFields`.
      activities: () {
        final remoteMap = byId(remote.activities, (a) => a.id);
        final merged = Map.of(remoteMap);
        for (final a in local.activities) {
          final r = remoteMap[a.id];
          merged[a.id] = r == null ? a : Activity.keepLocalFields(a, r);
        }
        // Supprimer physiquement les items marqués deleted:true → ils disparaissent du local
        merged.removeWhere((_, a) => a.deleted);
        return merged.values.toList();
      }(),
      sessions:      mergeSessions(local.sessions, remote.sessions, DateTime.now()),
      habitHits:     union(local.habitHits,     remote.habitHits,     (h) => h.id),
      // Un pointage par créneau : les documents remplacés (anciens clics) ne reviennent pas.
      moodMarks:     dedupeMoodMarks(union(local.moodMarks, remote.moodMarks, (m) => m.id)),
      chainRuns:     union(local.chainRuns,     remote.chainRuns,     (r) => r.id),
      redemptions:   union(local.redemptions,   remote.redemptions,   (r) => r.id),
      blocks:        union(local.blocks,        remote.blocks,        (b) => b.id),
      earnedBadges:  union(local.earnedBadges,  remote.earnedBadges,  (b) => '${b.id.name}_${b.habitId ?? ""}'),
      habitProgress: mergedHp.values.toList(),
      // Méta scalaire : valeurs locales (préférences de l'appareil actif)
      onboardingDone:        local.onboardingDone,
      // ⚠️ Tout champ AppState absent de ce constructeur retombe à sa valeur
      // PAR DÉFAUT à chaque pull de démarrage (bug historique : le toggle
      // « Masquer les projets Gantt » se réarmait à chaque lancement, les
      // migrations one-shot se rejouaient…). Lors d'un ajout de champ, le
      // reporter ICI avec sa politique de merge.
      hideProjectsTab:       local.hideProjectsTab,
      showTodayPriorities:   local.showTodayPriorities,
      sortTodayByDashboard:  local.sortTodayByDashboard,
      alarmSound:            local.alarmSound,
      activeAvatar:          local.activeAvatar,
      activeTitle:           local.activeTitle,
      streakNotifEnabled:    local.streakNotifEnabled,
      eveningNotifEnabled:   local.eveningNotifEnabled,
      streakNotifHour:       local.streakNotifHour,
      streakNotifMinute:     local.streakNotifMinute,
      challengeNotifEnabled: local.challengeNotifEnabled,
      challengeNotifHour:    local.challengeNotifHour,
      challengeNotifMinute:  local.challengeNotifMinute,
      midDayNotifEnabled:    local.midDayNotifEnabled,
      midDayNotifHour:       local.midDayNotifHour,
      midDayNotifMinute:     local.midDayNotifMinute,
      // Flags de migration one-shot : une migration déjà jouée ne doit JAMAIS
      // se rejouer (sinon elle écrase le choix ultérieur de l'utilisateur).
      ganttHiddenV2Once:            local.ganttHiddenV2Once || remote.ganttHiddenV2Once,
      linkedActivitiesMigratedOnce: local.linkedActivitiesMigratedOnce || remote.linkedActivitiesMigratedOnce,
      voitureMigratedOnce:          local.voitureMigratedOnce || remote.voitureMigratedOnce,
      coursesArchivedOnce:          local.coursesArchivedOnce || remote.coursesArchivedOnce,
      coursesRestoredOnce:          local.coursesRestoredOnce || remote.coursesRestoredOnce,
      coursesRestoredV2:            local.coursesRestoredV2 || remote.coursesRestoredV2,
      domainIdBackfilledOnce:       local.domainIdBackfilledOnce || remote.domainIdBackfilledOnce,
      // Gardes journalières (rollover/carry/prep) : la plus récente fait foi.
      lastCarryYmd:    (local.lastCarryYmd ?? '').compareTo(remote.lastCarryYmd ?? '') >= 0
                           ? local.lastCarryYmd : remote.lastCarryYmd,
      lastPrepYmd:     (local.lastPrepYmd ?? '').compareTo(remote.lastPrepYmd ?? '') >= 0
                           ? local.lastPrepYmd : remote.lastPrepYmd,
      lastRolloverYmd: (local.lastRolloverYmd ?? '').compareTo(remote.lastRolloverYmd ?? '') >= 0
                           ? local.lastRolloverYmd : remote.lastRolloverYmd,
      // Défis : on garde la progression la plus avancée entre les appareils
      challengesDone:        local.challengesDone > remote.challengesDone
                                 ? local.challengesDone : remote.challengesDone,
      challengeStreak:       (local.lastChallengeYmd ?? '').compareTo(remote.lastChallengeYmd ?? '') >= 0
                                 ? local.challengeStreak : remote.challengeStreak,
      lastChallengeYmd:      (local.lastChallengeYmd ?? '').compareTo(remote.lastChallengeYmd ?? '') >= 0
                                 ? local.lastChallengeYmd : remote.lastChallengeYmd,
      // Journée gagnée : jours gagnés = union ; seuil = le plus récemment changé.
      wonDays:               {...local.wonDays, ...remote.wonDays}.toList()..sort(),
      dayGoalRoutines:       (local.dayGoalSince ?? '').compareTo(remote.dayGoalSince ?? '') >= 0
                                 ? local.dayGoalRoutines : remote.dayGoalRoutines,
      dayGoalBlocks:         (local.dayGoalSince ?? '').compareTo(remote.dayGoalSince ?? '') >= 0
                                 ? local.dayGoalBlocks : remote.dayGoalBlocks,
      dayGoalSince:          (local.dayGoalSince ?? '').compareTo(remote.dayGoalSince ?? '') >= 0
                                 ? local.dayGoalSince : remote.dayGoalSince,
      weeklyScoreTarget:     local.weeklyScoreTarget,
      // Or : on garde le côté le plus avancé (goldLifetime monotone le plus élevé).
      gold:                  local.goldLifetime >= remote.goldLifetime ? local.gold : remote.gold,
      goldLifetime:          local.goldLifetime >= remote.goldLifetime ? local.goldLifetime : remote.goldLifetime,
      goldLastProcessedDay:  local.goldLifetime >= remote.goldLifetime ? local.goldLastProcessedDay : remote.goldLastProcessedDay,
      goldInventory:         local.goldLifetime >= remote.goldLifetime ? local.goldInventory : remote.goldInventory,
      goldGelDays:           local.goldLifetime >= remote.goldLifetime ? local.goldGelDays : remote.goldGelDays,
      goldTaskShieldDays:    local.goldLifetime >= remote.goldLifetime ? local.goldTaskShieldDays : remote.goldTaskShieldDays,
      goldBoostDays:         local.goldLifetime >= remote.goldLifetime ? local.goldBoostDays : remote.goldBoostDays,
      unlockedLevel:         local.unlockedLevel >= remote.unlockedLevel ? local.unlockedLevel : remote.unlockedLevel,
      expeditionCleared:     local.goldLifetime >= remote.goldLifetime ? local.expeditionCleared : remote.expeditionCleared,
      bossInvasions:         local.goldLifetime >= remote.goldLifetime ? local.bossInvasions : remote.bossInvasions,
      expeditionRevealed:    local.goldLifetime >= remote.goldLifetime ? local.expeditionRevealed : remote.expeditionRevealed,
      expeditionPos:         local.goldLifetime >= remote.goldLifetime ? local.expeditionPos : remote.expeditionPos,
      unifiedRevealed:       local.goldLifetime >= remote.goldLifetime ? local.unifiedRevealed : remote.unifiedRevealed,
      unifiedPos:            local.goldLifetime >= remote.goldLifetime ? local.unifiedPos : remote.unifiedPos,
      expeditionPicked:      local.goldLifetime >= remote.goldLifetime ? local.expeditionPicked : remote.expeditionPicked,
      expeditionEntities:    local.goldLifetime >= remote.goldLifetime ? local.expeditionEntities : remote.expeditionEntities,
      // Défis : écrits par Orion (serveur) → on garde la version distante dès qu'elle existe.
      expeditionChallenges:  remote.expeditionChallenges.isNotEmpty ? remote.expeditionChallenges : local.expeditionChallenges,
      expeditionDonjonLevel: local.expeditionDonjonLevel >= remote.expeditionDonjonLevel ? local.expeditionDonjonLevel : remote.expeditionDonjonLevel,
      expeditionGuardianKilledLevel: local.expeditionGuardianKilledLevel >= remote.expeditionGuardianKilledLevel ? local.expeditionGuardianKilledLevel : remote.expeditionGuardianKilledLevel,
      // Compteurs monotones (dépenses d'armes / captures) → on garde le plus avancé.
      weaponsSpent:          _mapSum(local.weaponsSpent) >= _mapSum(remote.weaponsSpent) ? local.weaponsSpent : remote.weaponsSpent,
      pestKills:             _mapSum(local.pestKills) >= _mapSum(remote.pestKills) ? local.pestKills : remote.pestKills,
      // Arsenal d'invasion : craftSpent monotone (somme) fait autorité ; le roster
      // (qui peut baisser à l'upgrade/déploiement) suit le même côté que craftSpent.
      craftSpent:            _mapSum(local.craftSpent) >= _mapSum(remote.craftSpent) ? local.craftSpent : remote.craftSpent,
      redRoster:             _mapSum(local.craftSpent) >= _mapSum(remote.craftSpent) ? local.redRoster : remote.redRoster,
      // Dégâts boss au deck : monotone (somme) fait autorité, comme craftSpent.
      deckDamage:            _mapSum(local.deckDamage) >= _mapSum(remote.deckDamage) ? local.deckDamage : remote.deckDamage,
      releaseTokensUsed:     local.releaseTokensUsed >= remote.releaseTokensUsed ? local.releaseTokensUsed : remote.releaseTokensUsed,
      battleMasseEarned:     local.battleMasseEarned >= remote.battleMasseEarned ? local.battleMasseEarned : remote.battleMasseEarned,
      battleMasseUsed:       local.battleMasseUsed >= remote.battleMasseUsed ? local.battleMasseUsed : remote.battleMasseUsed,
      battleMasseTodayYmd:   local.battleMasseTodayYmd.compareTo(remote.battleMasseTodayYmd) >= 0 ? local.battleMasseTodayYmd : remote.battleMasseTodayYmd,
      battleMasseToday:      local.battleMasseTodayYmd == remote.battleMasseTodayYmd ? (local.battleMasseToday >= remote.battleMasseToday ? local.battleMasseToday : remote.battleMasseToday) : (local.battleMasseTodayYmd.compareTo(remote.battleMasseTodayYmd) > 0 ? local.battleMasseToday : remote.battleMasseToday),
      deckResetYmd:          local.deckResetYmd.compareTo(remote.deckResetYmd) >= 0 ? local.deckResetYmd : remote.deckResetYmd,
      turretRangeLevel:      local.turretRangeLevel >= remote.turretRangeLevel ? local.turretRangeLevel : remote.turretRangeLevel,
      domTurretPos:          local.domTurretPos.length >= remote.domTurretPos.length ? local.domTurretPos : remote.domTurretPos,
      engagedEnemies:        local.goldLifetime >= remote.goldLifetime ? local.engagedEnemies : remote.engagedEnemies,
      weaponPickups:         _mapSum(local.weaponPickups) >= _mapSum(remote.weaponPickups) ? local.weaponPickups : remote.weaponPickups,
      collection:            local.collection.length >= remote.collection.length ? local.collection : remote.collection,
      collectionMeta:        local.collection.length >= remote.collection.length ? local.collectionMeta : remote.collectionMeta,
      lastFreeStepYmd:       local.goldLifetime >= remote.goldLifetime ? local.lastFreeStepYmd : remote.lastFreeStepYmd,
      lastPestDrainAt:       local.goldLifetime >= remote.goldLifetime ? local.lastPestDrainAt : remote.lastPestDrainAt,
      goldTodayGain:         local.goldLifetime >= remote.goldLifetime ? local.goldTodayGain : remote.goldTodayGain,
      goldTodayGainYmd:      local.goldLifetime >= remote.goldLifetime ? local.goldTodayGainYmd : remote.goldTodayGainYmd,
      dailyStakeByDay:       local.goldLifetime >= remote.goldLifetime ? local.dailyStakeByDay : remote.dailyStakeByDay,
      dailyStakeSettledDays: local.goldLifetime >= remote.goldLifetime ? local.dailyStakeSettledDays : remote.dailyStakeSettledDays,
      goldEpochYmd:          local.goldLifetime >= remote.goldLifetime ? local.goldEpochYmd : remote.goldEpochYmd,
      lastQuestClaimedYmd:   local.goldLifetime >= remote.goldLifetime ? local.lastQuestClaimedYmd : remote.lastQuestClaimedYmd,
      questStreak:           local.goldLifetime >= remote.goldLifetime ? local.questStreak : remote.questStreak,
      donjonKeysUsed:        local.goldLifetime >= remote.goldLifetime ? local.donjonKeysUsed : remote.donjonKeysUsed,
      donjonKeysYmd:         local.goldLifetime >= remote.goldLifetime ? local.donjonKeysYmd : remote.donjonKeysYmd,
      notifHour:             local.notifHour,
      notifMinute:           local.notifMinute,
      notifEnabled:          local.notifEnabled,
      reviewNotifHour:       local.reviewNotifHour,
      reviewNotifMinute:     local.reviewNotifMinute,
      reviewNotifEnabled:    local.reviewNotifEnabled,
      // État éphémère local — non synchronisé Firestore
      todayItems:            local.todayItems,
      focusTodayIds:         local.focusTodayIds,
      snoozedUntil:          local.snoozedUntil,
      // « Le meilleur à faire » : routines validées ✅ / reculées du jour —
      // union par jour local ∪ distant (sinon la liste revient entière à
      // chaque relance : bug constaté 2026-09-30).
      nowSkippedByYmd:       _unionByYmd(local.nowSkippedByYmd, remote.nowSkippedByYmd),
      nowDoneByYmd:          _unionByYmd(local.nowDoneByYmd, remote.nowDoneByYmd),
      // Reports d'une routine à un moment (« ce soir ») : absents du meta avant
      // 2026-10-30, ils se perdaient à chaque relance.
      routinePushedByYmd:    _mergePushedByYmd(local.routinePushedByYmd, remote.routinePushedByYmd),
      // Checklist routines : union pour ne rien perdre entre appareils.
      // Template (habitId -> items) : on garde la liste la plus longue par habitId.
      habitChecklistByHabitId: () {
        final out = <String, List<String>>{};
        for (final k in {
          ...local.habitChecklistByHabitId.keys,
          ...remote.habitChecklistByHabitId.keys
        }) {
          final l = local.habitChecklistByHabitId[k] ?? const <String>[];
          final r = remote.habitChecklistByHabitId[k] ?? const <String>[];
          out[k] = l.length >= r.length ? l : r;
        }
        return out;
      }(),
      // Coches (habitId -> periodKey -> indices) : union des indices par période.
      habitChecklistDone: () {
        final out = <String, Map<String, List<int>>>{};
        for (final hid in {
          ...local.habitChecklistDone.keys,
          ...remote.habitChecklistDone.keys
        }) {
          final lp = local.habitChecklistDone[hid] ?? const <String, List<int>>{};
          final rp = remote.habitChecklistDone[hid] ?? const <String, List<int>>{};
          final periods = <String, List<int>>{};
          for (final pk in {...lp.keys, ...rp.keys}) {
            final s = <int>{...(lp[pk] ?? const []), ...(rp[pk] ?? const [])};
            periods[pk] = s.toList()..sort();
          }
          out[hid] = periods;
        }
        return out;
      }(),
    );
  }

  // ── Suppression de compte ───────────────────────────────────────────────────

  static const _deleteAccountUrl =
      'https://us-central1-productivitwo-app.cloudfunctions.net/deleteAccount';

  /// Supprime le compte et toutes ses données côté serveur
  /// (`functions/src/account_deletion.ts`). Faux = la personne a renoncé (feuille
  /// Apple refermée) ; lève [DeleteAccountException] si rien n'est garanti.
  Future<bool> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return true;

    // Un compte Apple doit aussi être délié chez Apple (règle 5.1.1(v)) : il
    // faut un code tout frais, donc une confirmation Apple.
    String? appleCode;
    if (!kIsWeb && Platform.isIOS && user.providerData.any((p) => p.providerId == 'apple.com')) {
      try {
        appleCode = (await SignInWithApple.getAppleIDCredential(scopes: const [])).authorizationCode;
      } on SignInWithAppleAuthorizationException catch (e) {
        if (e.code == AuthorizationErrorCode.canceled) return false;
      } catch (_) {}
    }

    // Aucune écriture ne doit recréer un document pendant l'effacement.
    await _db.disableNetwork();
    try {
      final idToken = await user.getIdToken(true);
      if (appleCode != null) {
        try {
          await _auth.revokeTokenWithAuthorizationCode(appleCode);
        } catch (_) {}
      }
      final resp = await http.post(
        Uri.parse(_deleteAccountUrl),
        headers: {'Authorization': 'Bearer $idToken', 'Content-Type': 'application/json'},
      ).timeout(const Duration(minutes: 5));
      if (resp.statusCode == 409) throw const DeleteAccountException(DeleteAccountFailure.activeCoach);
      if (resp.statusCode != 200) throw const DeleteAccountException(DeleteAccountFailure.network);
    } catch (e) {
      await _db.enableNetwork();
      throw e is DeleteAccountException ? e : const DeleteAccountException(DeleteAccountFailure.network);
    }

    await forgetAccount();
    try {
      await _auth.signOut();
      await _db.terminate();
      await _db.clearPersistence();
    } catch (_) {}
    return true;
  }

  Future<Object?> fetchAiConsent() async {
    if (uid == null) return null;
    return ((await _meta().get()).data() as Map<String, dynamic>?)?['aiConsent'];
  }

  Future<void> setAiConsent(bool granted) =>
      setMetaFields({'aiConsent': {'granted': granted, 'at': DateTime.now().toIso8601String()}});

  /// Union clé par clé (ymd → ids), sans doublon, ordre local d'abord ;
  /// les jours de plus de 14 j sont oubliés (l'état n'a de sens que le jour
  /// même — sans purge, la map grossirait indéfiniment dans `meta`).
  static Map<String, List<String>> _unionByYmd(
      Map<String, List<String>> a, Map<String, List<String>> b) {
    final c = DateTime.now().subtract(const Duration(days: 14));
    final cutoff =
        '${c.year}${c.month.toString().padLeft(2, '0')}${c.day.toString().padLeft(2, '0')}';
    final out = <String, List<String>>{};
    for (final k in {...a.keys, ...b.keys}) {
      if (k.length == 8 && k.compareTo(cutoff) < 0) continue;
      out[k] = {...?a[k], ...?b[k]}.toList();
    }
    return out;
  }

  /// Reports « id:moment » par jour : le local prime pour une routine qu'il
  /// connaît (dernier geste sur cet appareil), le distant complète les autres.
  static Map<String, List<String>> _mergePushedByYmd(
      Map<String, List<String>> local, Map<String, List<String>> remote) {
    final out = <String, List<String>>{};
    for (final k in {...local.keys, ...remote.keys}) {
      final l = local[k] ?? const <String>[];
      final ids = {for (final e in l) e.split(':').first};
      out[k] = [...l, for (final e in remote[k] ?? const <String>[]) if (!ids.contains(e.split(':').first)) e];
    }
    final c = DateTime.now().subtract(const Duration(days: 14));
    final cutoff = '${c.year}${c.month.toString().padLeft(2, '0')}${c.day.toString().padLeft(2, '0')}';
    out.removeWhere((k, _) => k.length == 8 && k.compareTo(cutoff) < 0);
    return out;
  }

  static Map<String, List<String>>? _decodeByYmd(dynamic raw) => (raw as Map?)?.map(
      (k, v) => MapEntry(k.toString(), (v as List?)?.map((e) => e.toString()).toList() ?? []));

  Map<String, dynamic> _encodeMeta(AppState st) => {
        'onboardingDone': st.onboardingDone,
        'snoozedUntil': st.snoozedUntil, // activités désactivées jusqu'à une date
        // Routines validées ✅ / reculées du jour (« Le meilleur à faire »).
        'nowSkippedByYmd': st.nowSkippedByYmd,
        'nowDoneByYmd': st.nowDoneByYmd,
        'routinePushedByYmd': st.routinePushedByYmd,
        // Checklist des routines : template (habitId -> items) + coches (habitId ->
        // periodKey -> indices). Synchronisé pour que le dashboard web la voie.
        'habitChecklistByHabitId': st.habitChecklistByHabitId,
        'habitChecklistDone': st.habitChecklistDone,
        'challengesDone': st.challengesDone,
        'challengeStreak': st.challengeStreak,
        'lastChallengeYmd': st.lastChallengeYmd,
        'dayGoalRoutines': st.dayGoalRoutines,
        'dayGoalBlocks': st.dayGoalBlocks,
        'dayGoalSince': st.dayGoalSince,
        'wonDays': st.wonDays,
        'ganttActionsByDay': st.ganttActionsByDay,
        'dailyStakeByDay': st.dailyStakeByDay,
        'dailyStakeSettledDays': st.dailyStakeSettledDays,
        'challengeWinsByDay': st.challengeWinsByDay,
        'battleShurikensByDay': st.battleShurikensByDay,
        // Clés du donjon : état quotidien éphémère, pas or-autoritatif → miroir OK.
        'donjonKeysUsed': st.donjonKeysUsed,
        'donjonKeysYmd': st.donjonKeysYmd,
        'bossInvasions': st.bossInvasions, // boss de donjon en cours (jusqu'à victoire)
        // NB : l'or (gold/goldLifetime/…) est AUTORITATIF en Firestore et écrit
        // uniquement par transaction (applyGoldBatch) → jamais via ce miroir, pour
        // ne pas clobberer un coût appliqué côté web. (meta est écrit en merge.)
        'weeklyScoreTarget': st.weeklyScoreTarget,
        'notifHour': st.notifHour,
        'notifMinute': st.notifMinute,
        'notifEnabled': st.notifEnabled,
        'reviewNotifHour': st.reviewNotifHour,
        'reviewNotifMinute': st.reviewNotifMinute,
        'reviewNotifEnabled': st.reviewNotifEnabled,
        'lastSync': FieldValue.serverTimestamp(),
      };

  // ── Domains ─────────────────────────────────────────────────────────────────

  Future<List<Domain>> fetchDomains() async {
    if (uid == null) return [];
    try {
      final snap = await _col('domains').get();
      return snap.docs
          .map((d) => Domain.from(d.data() as Map))
          .where((d) => !d.deleted)
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ── Projects ────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchDocuments({String? projectId, String? taskId}) async {
    if (uid == null) return [];
    try {
      final snap = await _col('documents')
          .orderBy('createdAt', descending: true)
          .get();
      var docs = snap.docs.map((d) => d.data() as Map<String, dynamic>).toList();
      if (projectId != null) docs = docs.where((d) => d['projectId'] == projectId).toList();
      if (taskId != null) docs = docs.where((d) => d['taskId'] == taskId).toList();
      return docs;
    } catch (_) { return []; }
  }

  Future<void> saveDocument(Map<String, dynamic> doc) async {
    if (uid == null) return;
    await _col('documents').doc(doc['id'] as String).set(doc);
  }

  Future<void> deleteDocument(String docId) async {
    if (uid == null) return;
    await _col('documents').doc(docId).delete();
  }

  /// Projet lu depuis Firestore, empreinte de chargement posée (fusion à la
  /// sauvegarde, `utils/project_merge.dart`).
  Project _loadedProject(Map data) {
    final p = Project.from(data);
    markProjectLoaded(p);
    return p;
  }

  Future<List<Project>> fetchProjects() async {
    if (uid == null) return [];
    final snap = await _col('projects').get();
    return snap.docs.map((d) => _loadedProject(d.data() as Map)).toList();
  }

  Stream<Map<String, dynamic>> streamMetaDoc() {
    if (uid == null) return const Stream.empty();
    return _meta().snapshots().map((s) => s.exists ? s.data() as Map<String, dynamic> : {});
  }

  /// `data/meta` lu sur le serveur ; null hors connexion (on ne conclut rien).
  Future<Map<String, dynamic>?> fetchServerMeta() async {
    if (uid == null) return null;
    try {
      final s = await _meta().get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 20));
      return Map<String, dynamic>.from(s.data() as Map? ?? const {});
    } catch (_) {
      return null;
    }
  }

  Stream<List<Project>> streamProjects() {
    if (uid == null) return const Stream.empty();
    return _col('projects').snapshots().map(
      (snap) => snap.docs.map((d) => _loadedProject(d.data() as Map)).toList(),
    );
  }

  // Temps réel : tous les incréments de routine (HabitHit). Le web s'en sert pour
  // déclencher le voyage de l'avatar dès qu'une routine est validée (y compris
  // depuis le mobile — Firestore synchronise entre appareils).
  Stream<List<HabitHit>> streamHabitHits() {
    if (uid == null) return const Stream.empty();
    return _col('habitHits').snapshots().map(
        (snap) => snap.docs.map((d) => HabitHit.from(d.data() as Map)).toList());
  }

  /// Temps réel (mobile) : hits des [days] derniers jours, pour voir aussitôt un +1 posé
  /// ailleurs (widget de l'écran d'accueil, Siri, Claude).
  Stream<List<HabitHit>> streamRecentHabitHits(int days) {
    if (uid == null) return const Stream.empty();
    final since = DateTime.now().subtract(Duration(days: days)).toUtc().toIso8601String();
    return _col('habitHits').where('ts', isGreaterThanOrEqualTo: since).snapshots().map(
        (snap) => snap.docs.map((d) => HabitHit.from(d.data() as Map)).toList());
  }

  // Temps réel (web) : pointages d'état et sessions d'Enchaîner, pour le deck
  // de badges et les cartes d'élan de l'app web.
  Stream<List<MoodMark>> streamMoodMarks() {
    if (uid == null) return const Stream.empty();
    return _col('mood_marks').snapshots().map((snap) => snap.docs.map((d) => MoodMark.from(d.data() as Map)).toList());
  }

  // Séances de muscu (2026-11-04, `utils/workouts.dart`) : exercices et séances types dans `data/meta.gym`,
  // une séance faite = un doc `workouts/{id}`.
  /// Liberté (`data/meta.freedoms.<id>`, `utils/freedom.dart`) : le plan, une envie, un écart.
  Future<void> _setFreedomField(String id, Map<String, dynamic> field) async {
    if (uid == null) return;
    await _meta().set({
      'freedoms': {id: field}
    }, SetOptions(merge: true));
  }

  Future<void> setFreedomPlan(String id, Map<String, dynamic>? json) => _setFreedomField(id, {'plan': json ?? FieldValue.delete()});

  Future<void> setFreedomUrge(String id, String urgeId, Map<String, dynamic>? json) => _setFreedomField(id, {
        'urges': {urgeId: json ?? FieldValue.delete()}
      });

  Future<void> setFreedomSlip(String id, String slipId, Map<String, dynamic>? json) => _setFreedomField(id, {
        'slips': {slipId: json ?? FieldValue.delete()}
      });

  Future<void> setGymExercise(String id, Map<String, dynamic>? json) async {
    if (uid == null) return;
    await _meta().set({
      'gym': {
        'exercises': {id: json ?? FieldValue.delete()}
      }
    }, SetOptions(merge: true));
  }

  Future<void> setGymTemplate(String id, Map<String, dynamic>? json) async {
    if (uid == null) return;
    await _meta().set({
      'gym': {
        'templates': {id: json ?? FieldValue.delete()}
      }
    }, SetOptions(merge: true));
  }

  Future<void> saveWorkout(Map<String, dynamic> json) async {
    if (uid == null) return;
    await _col('workouts').doc(json['id'] as String).set(json);
  }

  Stream<List<Map<String, dynamic>>> streamWorkouts() {
    if (uid == null) return const Stream.empty();
    return _col('workouts').snapshots().map((snap) => snap.docs.map((d) => Map<String, dynamic>.from(d.data() as Map)).toList());
  }

  Stream<List<ChainRun>> streamChainRuns() {
    if (uid == null) return const Stream.empty();
    return _col('chain_runs').snapshots().map((snap) => snap.docs.map((d) => ChainRun.from(d.data() as Map)).toList());
  }

  // Temps réel : toutes les sessions de temps. Le web s'en sert pour détecter un
  // MINUTEUR EN COURS (session ouverte, endAt == null) lancé depuis le mobile et
  // déclencher la cinématique d'assaut sur l'activité correspondante.
  Stream<List<Session>> streamSessions() {
    if (uid == null) return const Stream.empty();
    return _col('sessions').snapshots().map((snap) => snap.docs
        .map((d) => Session.from(d.data() as Map))
        .where((s) => !s.deleted)
        .toList());
  }

  Stream<List<Domain>> streamDomains() {
    if (uid == null) return const Stream.empty();
    return _col('domains').snapshots().map((snap) => snap.docs
        .map((d) => Domain.from(d.data() as Map))
        .where((d) => !d.deleted)
        .toList());
  }

  /// Catalogue de routines (collection racine `routine_catalog`, lecture
  /// seule, composée par l'administrateur). Vide hors connexion ou sans règle :
  /// l'app sert alors le premier lot embarqué (`catalogOrSeed`).
  Future<List<CatalogRoutine>> fetchRoutineCatalog() async {
    try {
      final snap = await _db.collection('routine_catalog').get().timeout(const Duration(seconds: 6));
      return [for (final d in snap.docs) if (CatalogRoutine.from({'id': d.id, ...d.data()}) case final c?) c];
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveActivity(Activity activity) async {
    if (uid == null) return;
    await _col('activities').doc(activity.id).set(activity.toJson());
  }

  Future<void> saveDomain(Domain domain) async {
    if (uid == null) return;
    await _col('domains').doc(domain.id).set(domain.toJson());
  }

  // ── Artefacts structurés (plan, menu) — sources de blocs ────────────────────

  Stream<List<Artifact>> streamArtifacts() {
    if (uid == null) return const Stream.empty();
    return _col('artifacts').snapshots().map((snap) => snap.docs
        .map((d) => Artifact.from(d.data() as Map))
        .where((a) => !a.deleted)
        .toList());
  }

  Future<Artifact?> fetchArtifact(String id) async {
    if (uid == null) return null;
    final snap = await _col('artifacts').doc(id).get();
    return snap.exists ? Artifact.from(snap.data() as Map) : null;
  }

  Future<List<Artifact>> fetchArtifacts() async {
    if (uid == null) return [];
    try {
      final snap = await _col('artifacts').get();
      return snap.docs
          .map((d) => Artifact.from(d.data() as Map))
          .where((a) => !a.deleted)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveArtifact(Artifact artifact) async {
    if (uid == null) return;
    await _col('artifacts').doc(artifact.id).set(artifact.toJson());
  }

  // ── Bibliothèque de plats (menu déterministe) ───────────────────────────────

  Stream<List<Recipe>> streamRecipes() {
    if (uid == null) return const Stream.empty();
    return _col('recipes').snapshots().map((snap) => snap.docs
        .map((d) => Recipe.from(d.data() as Map))
        .where((r) => !r.deleted)
        .toList());
  }

  Future<List<Recipe>> fetchRecipes() async {
    if (uid == null) return [];
    try {
      final snap = await _col('recipes').get();
      return snap.docs
          .map((d) => Recipe.from(d.data() as Map))
          .where((r) => !r.deleted)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveRecipe(Recipe recipe) async {
    if (uid == null) return;
    await _col('recipes').doc(recipe.id).set(recipe.toJson());
  }

  /// Plat MANGÉ → archive : incrémente le compteur du plat (créé s'il
  /// n'existe pas — tout ce qui est cuisiné entre dans la bibliothèque).
  Future<void> recordMealCooked(String title,
      {List<ShoppingItem>? ingredients}) async {
    final t = title.trim();
    if (t.isEmpty || uid == null) return;
    final all = await fetchRecipes();
    Recipe? existing;
    for (final r in all) {
      if (r.title.toLowerCase() == t.toLowerCase()) existing = r;
    }
    final r = existing ?? Recipe(title: t, ingredients: ingredients);
    r.timesCooked += 1;
    r.lastCookedAt = DateTime.now();
    await saveRecipe(r);
  }

  // ── Rapport hebdo ────────────────────────────────────────────────────────

  Future<WeeklyReport?> fetchWeeklyReport(String weekStart) async {
    if (uid == null) return null;
    final snap = await _col('weekly_reports').doc(weekStart).get();
    return snap.exists ? WeeklyReport.from(snap.data() as Map) : null;
  }

  /// Réponse binaire d'un vital « déclaré » (tour 20) — écrite sur le doc du
  /// rapport (clé "domainId|label"), SEUL endroit où ce vital existe.
  Future<void> setWeeklyReportDeclaredAnswer(
      String weekStart, String key, bool value) async {
    if (uid == null) return;
    await _col('weekly_reports')
        .doc(weekStart)
        .set({'declaredAnswers': {key: value}}, SetOptions(merge: true));
  }

  /// Statut de la décision du rapport (pending → applied | declined).
  Future<void> setWeeklyReportDecision(String weekStart, String status) async {
    if (uid == null) return;
    await _col('weekly_reports')
        .doc(weekStart)
        .set({'decisionStatus': status}, SetOptions(merge: true));
  }

  /// Mode de la semaine À VENIR (17b) : 'minimal' (le rush est fini, on repart
  /// au minimum — le plan se recale) ou 'vital' (encore une semaine de rush —
  /// on protège juste le vital). Lu par proposeDayPlan. Trace aussi le choix
  /// sur le rapport (weekModeChosen) — le rapport suivant détecte la 2ᵉ semaine
  /// minimale d'affilée.
  Future<void> setWeekMode(
      String reportWeekStart, String nextWeekStart, String mode) async {
    if (uid == null) return;
    await _meta().set({
      'weekMode': {'weekStart': nextWeekStart, 'mode': mode},
    }, SetOptions(merge: true));
    await _col('weekly_reports')
        .doc(reportWeekStart)
        .set({'weekModeChosen': mode}, SetOptions(merge: true));
  }

  /// Fait « point fait » : posé quand le check-in du soir atteint son verdict
  /// — la carte du soir se tait ensuite.
  Future<void> markDayReviewed(String date) async {
    if (uid == null) return;
    await _col('daily_schedules').doc(date).set(
        {'reviewedAt': DateTime.now().toIso8601String()}, SetOptions(merge: true));
  }

  /// « Où on va » (24d) : ordre des priorités réordonné par le user (⇅),
  /// écrit sur le doc du rapport dont la stratégie est issue — le rapport
  /// suivant repart de l'ordre du user, pas du sien.
  Future<void> setWeeklyReportStrategyOrder(
      String weekStart, List<String> order) async {
    if (uid == null) return;
    await _col('weekly_reports')
        .doc(weekStart)
        .set({'strategyOrder': order}, SetOptions(merge: true));
  }

  /// Fait « rapport lu » : posé à la première ouverture de l'écran du rapport
  /// — le teaser du dimanche soir se tait ensuite, la carte reprend son cours.
  Future<void> markWeeklyReportRead(String weekStart) async {
    if (uid == null) return;
    await _col('weekly_reports').doc(weekStart).set(
        {'readAt': DateTime.now().toIso8601String()}, SetOptions(merge: true));
  }

  /// Heure de lever PRÉVUE (« HH:mm ») — demandée à chaque planification
  /// (les jours ne se ressemblent pas), la dernière valeur sert de
  /// présélection. Contrainte dure de proposeDayPlan (rien avant le lever).
  Future<String?> fetchWakeTime() async {
    if (uid == null) return null;
    try {
      final snap = await _meta().get();
      final v = (snap.data() as Map?)?['wakeTime'];
      return v is String && RegExp(r'^\d{2}:\d{2}$').hasMatch(v) ? v : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> setWakeTime(String hm) async {
    if (uid == null) return;
    await _meta().set({'wakeTime': hm}, SetOptions(merge: true));
  }

  /// Fuseau du TÉLÉPHONE = fait (`data/meta.tzOffsetMin`, minutes à ajouter à
  /// l'UTC — ex : -240 en Guadeloupe). Posé à chaque ouverture : le serveur
  /// (agenda Google, proposition, assistant) raisonne dans l'heure VÉCUE de
  /// l'utilisateur, jamais dans un « Europe/Paris » supposé. Suit aussi les
  /// voyages et les changements d'heure.
  Future<void> setDeviceTimezone() async {
    if (uid == null) return;
    final now = DateTime.now();
    await _meta().set({
      'tzOffsetMin': now.timeZoneOffset.inMinutes,
      'tzName': now.timeZoneName,
    }, SetOptions(merge: true));
  }

  /// Suppression douce : les autres appareils retirent la session au merge au
  /// lieu de la re-pousser depuis leur copie locale ; la réconciliation du
  /// premier push hard-delete ensuite le doc.
  Future<void> deleteSession(String sessionId) async {
    if (uid == null) return;
    await _col('sessions').doc(sessionId).set({
      'deleted': true,
      'deletedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  Future<void> saveSession(Session s) async {
    if (uid == null) return;
    await _col('sessions').doc(s.id).set(s.toJson());
  }

  // Persistance CIBLÉE d'une validation de routine (le web ne pushe pas via onChange).
  Future<void> saveHabitHit(HabitHit h) async {
    if (uid == null) return;
    await _col('habitHits').doc(h.id).set(h.toJson());
  }

  // Session d'Enchaîner (badges) : écriture ciblée.
  Future<void> saveChainRun(ChainRun r) async {
    if (uid == null) return;
    await _col('chain_runs').doc(r.id).set(r.toJson());
  }

  // Pointage d'état (élan / effort / humeur) : écriture ciblée, comme un hit.
  Future<void> saveMoodMark(MoodMark m) async {
    if (uid == null) return;
    await _col('mood_marks').doc(m.id).set(m.toJson());
  }

  /// Pointages REMPLACÉS (même jour vécu, même créneau / bloc) : suppression
  /// réelle, ce ne sont pas des faits mais des brouillons du pointage gardé.
  Future<void> deleteMoodMarks(Iterable<String> ids) async {
    if (uid == null) return;
    final batch = _db.batch();
    var n = 0;
    for (final id in ids) {
      batch.delete(_col('mood_marks').doc(id));
      n++;
    }
    if (n > 0) await batch.commit();
  }

  // Reconquête : persiste un crédit (registre découplé du relevé factuel).
  Future<void> saveRedemption(Redemption r) async {
    if (uid == null) return;
    await _col('redemptions').doc(r.id).set(r.toJson());
  }

  // Temps réel : crédits de reconquête (le web s'en sert pour rafraîchir les PV).
  Stream<List<Redemption>> streamRedemptions() {
    if (uid == null) return const Stream.empty();
    return _col('redemptions').snapshots().map((snap) =>
        snap.docs.map((d) => Redemption.from(d.data() as Map)).toList());
  }

  Future<void> saveHabitProgress(HabitProgress hp) async {
    if (uid == null) return;
    await _col('habitProgress').doc(hp.id).set(hp.toJson());
  }

  // Persistance CIBLÉE du snooze (activités désactivées jusqu'à une date).
  Future<void> saveSnoozedUntil(Map<String, String> snoozedUntil) async {
    if (uid == null) return;
    await _meta().set({'snoozedUntil': snoozedUntil}, SetOptions(merge: true));
  }

  // Persistance CIBLÉE de la checklist des routines (le web ne pushe pas via onChange).
  Future<void> saveHabitChecklist(
      Map<String, List<String>> template,
      Map<String, Map<String, List<int>>> done) async {
    if (uid == null) return;
    await _meta().set({
      'habitChecklistByHabitId': template,
      'habitChecklistDone': done,
    }, SetOptions(merge: true));
  }

  /// Enregistre le projet en FUSIONNANT avec la version serveur (2026-10) :
  /// seuls les champs et les tâches modifiés ici depuis le chargement
  /// remplacent ceux du serveur ; ce qui a changé ailleurs (MCP, autre
  /// appareil, autre onglet) est conservé. Voir `utils/project_merge.dart`.
  Future<void> saveProject(Project project) async {
    if (uid == null) return;
    unawaited(_settleTodayBlocksOf(project.tasks));
    // Dossier affiché en vue fusionnée : ses « phases » sont les sous-projets
    // et ses tâches leur appartiennent — on enregistre la fiche sans eux et on
    // répartit les tâches.
    final merged = mergedFolderFor(project.id);
    final ref = _col('projects').doc(project.id);
    if (merged != null) {
      final json = project.toJson()
        ..['phases'] = const []
        ..['tasks'] = const [];
      await _mergedOrDirect(
          () => _db.runTransaction((tx) async {
                final snap = await tx.get(ref);
                final server = snap.exists ? snap.data() as Map : const {};
                final out = mergeProjectFields(server: server, local: json, base: projectFieldBaseOf(project))
                  ..['phases'] = const []
                  ..['tasks'] = const [];
                tx.set(ref, out);
              }),
          () => ref.set(json));
      markProjectFieldsSaved(project);
      await saveProjectTasks(project.id, project.tasks);
      return;
    }
    final json = project.toJson();
    final byId = {for (final t in project.tasks) t.id: t};
    final known = knownTaskIdsOf(project.tasks);
    await _mergedOrDirect(() => _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        tx.set(ref, json);
        return;
      }
      final server = snap.data() as Map;
      final out = mergeProjectFields(server: server, local: json, base: projectFieldBaseOf(project));
      out['tasks'] = mergeTaskLists(
        server: (server['tasks'] as List?) ?? const [],
        local: [for (final t in project.tasks) t.toJson()],
        changed: (id) => taskChangedLocally(byId[id]!),
        known: known,
      );
      tx.set(ref, out);
    }), () => ref.set(json));
    markProjectFieldsSaved(project);
    markTasksSaved(project.tasks);
  }

  Future<void> deleteProject(String projectId) async {
    if (uid == null) return;
    await _col('projects').doc(projectId).delete();
  }

  /// Enregistre les tâches d'un projet en FUSIONNANT avec le serveur
  /// (2026-10) : une tâche modifiée ici remplace celle du serveur, une tâche
  /// inchangée ici garde la version serveur (modifiée ailleurs ou non), une
  /// tâche ajoutée ailleurs est conservée, une tâche supprimée ici est retirée.
  /// Avant, tout le tableau était réécrit depuis la copie locale : un onglet
  /// resté ouvert effaçait les modifications faites ailleurs.
  Future<void> saveProjectTasks(String projectId, List<ProjectTask> tasks) async {
    if (uid == null) return;
    unawaited(_settleTodayBlocksOf(tasks));
    final known = knownTaskIdsOf(tasks);
    final byId = {for (final t in tasks) t.id: t};
    final merged = mergedFolderFor(projectId);
    if (merged != null) {
      // Vue fusionnée d'un dossier : chaque sous-projet reçoit ses tâches.
      final split = splitMergedTasks(merged, tasks);
      for (final e in split.entries) {
        final local = [for (final c in e.value) c.toJson()];
        final localById = {for (final j in local) j['id'] as String: j};
        await _mergeWriteTasks(e.key, local,
            (id) => byId[id] == null || taskChangedLocally(byId[id]!, localById[id]), known);
        for (final c in e.value) {
          final src = byId[c.id];
          if (src != null) setTaskBase(src, localById[c.id]!);
        }
      }
      setKnownTaskIds(tasks, byId.keys.toSet());
      return;
    }
    await _mergeWriteTasks(projectId, [for (final t in tasks) t.toJson()],
        (id) => taskChangedLocally(byId[id]!), known);
    markTasksSaved(tasks);
  }

  Future<void> _mergeWriteTasks(String docId, List<Map<String, dynamic>> local,
      bool Function(String id) changed, Set<String>? known) async {
    final ref = _col('projects').doc(docId);
    await _mergedOrDirect(
        () => _db.runTransaction((tx) async {
              final snap = await tx.get(ref);
              if (!snap.exists) return;
              tx.update(ref, {
                'tasks': mergeTaskLists(
                  server: ((snap.data() as Map)['tasks'] as List?) ?? const [],
                  local: local,
                  changed: changed,
                  known: known,
                ),
              });
            }),
        () => ref.update({'tasks': local}));
  }

  /// Écriture fusionnée (transaction) ; hors connexion ou trop lente, repli sur
  /// l'écriture directe d'avant, mise en file par Firestore — l'app reste
  /// utilisable sans réseau (le mobile est local-first).
  Future<void> _mergedOrDirect(Future<void> Function() merged, Future<void> Function() direct) async {
    try {
      await merged().timeout(const Duration(seconds: 10));
    } catch (e) {
      DevLogger.instance.log('fusion projet impossible ($e) — écriture directe', tag: 'sync');
      await direct();
    }
  }

  /// Coche (ou décoche) les blocs du programme du jour qui visent une action /
  /// tâche de [tasks] selon son état (`settleBlocksByWork`) : « Action faite »
  /// depuis n'importe quel écran coche aussi le bloc prévu pour elle.
  Future<void> _settleTodayBlocksOf(Iterable<ProjectTask> tasks) => _settleTodayBlocks(
        actions: {for (final t in tasks) for (final a in t.actions) a.id: a.done},
        tasks: {for (final t in tasks) t.id: t.status == 'done'},
      );

  Future<void> _settleTodayBlocks({
    Map<String, bool> actions = const {},
    Map<String, bool> tasks = const {},
  }) async {
    if (uid == null || (actions.isEmpty && tasks.isEmpty)) return;
    try {
      final ref = _db.doc('users/$uid/daily_schedules/${ymdOf(DateTime.now())}');
      final snap = await ref.get();
      if (!snap.exists) return;
      final blocks = ((snap.data() as Map)['blocks'] as List? ?? const [])
          .map((x) => Map<String, dynamic>.from(x as Map))
          .toList();
      if (settleBlocksByWork(blocks,
          actions: actions, tasks: tasks, nowIso: DateTime.now().toIso8601String())) {
        await ref.update({'blocks': blocks});
      }
    } catch (e) {
      DevLogger.instance.log('blocs du jour non synchronisés ($e)', tag: 'sync');
    }
  }

  /// Document qui porte réellement [taskId] : le sous-projet d'origine quand
  /// [projectId] est un dossier affiché en vue fusionnée.
  String _taskDocId(String projectId, String taskId) =>
      mergedFolderFor(projectId)?.originProject[taskId] ?? projectId;

  /// Écrit UNE action (cocher, étapes, renommer une étape…) dans le projet tel
  /// qu'il est sur le serveur : transaction qui relit le document et ne
  /// remplace que cette action. Ne réécrit jamais les autres tâches depuis la
  /// copie locale (perte de données « 6e — Mathématiques », 2026-10).
  Future<void> patchTaskAction(String projectId, String taskId, TaskAction action) async {
    if (uid == null) return;
    unawaited(_settleTodayBlocks(actions: {action.id: action.done}));
    final ref = _col('projects').doc(_taskDocId(projectId, taskId));
    final json = action.toJson();
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final tasks = replaceActionIn(
          ((snap.data() as Map)['tasks'] as List?) ?? const [], taskId, json);
      if (tasks != null) tx.update(ref, {'tasks': tasks});
    });
  }

  /// [patchTaskAction] en retrouvant la tâche qui contient [action] dans [p].
  Future<void> patchActionOf(Project p, TaskAction action) async {
    for (final t in p.tasks) {
      if (t.actions.any((a) => identical(a, action) || a.id == action.id)) {
        await patchTaskAction(p.id, t.id, action);
        markTaskSaved(t);
        return;
      }
    }
  }

  /// Écrit les seuls champs [keys] de la tâche [task] (statut, dates,
  /// estimation…) dans le projet tel qu'il est sur le serveur.
  Future<void> patchTaskFields(String projectId, ProjectTask task, List<String> keys) async {
    if (uid == null) return;
    if (keys.contains('status')) unawaited(_settleTodayBlocksOf([task]));
    final ref = _col('projects').doc(_taskDocId(projectId, task.id));
    final all = task.toJson();
    final fields = {for (final k in keys) if (k != 'phaseId') k: all[k]};
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final tasks = patchTaskFieldsIn(
          ((snap.data() as Map)['tasks'] as List?) ?? const [], task.id, fields);
      if (tasks != null) tx.update(ref, {'tasks': tasks});
    });
  }

  /// Bascule le todayFlag d'une tâche Gantt sans recharger tout le projet.
  Future<void> toggleTaskTodayFlag(
      String projectId, String taskId, bool value) async {
    if (uid == null) return;
    final snap = await _col('projects').doc(projectId).get();
    if (!snap.exists) return;
    final project = Project.from(snap.data() as Map);
    final tasks = project.tasks.map((t) {
      if (t.id == taskId) t.todayFlag = value;
      return t;
    }).toList();
    await _col('projects').doc(projectId).update({
      'tasks': tasks.map((t) => t.toJson()).toList(),
    });
  }

  /// Bascule le todayFlag d'une activité (routine).
  Future<void> toggleActivityTodayFlag(String activityId, bool value) async {
    if (uid == null) return;
    await _col('activities').doc(activityId).update({
      'todayFlag': value,
    });
  }

  // ── Opérations structurelles (hiérarchie & déplacements) ────────────────────
  // Manipulation directe : déplacer/promouvoir des tâches et actions entre
  // projets. Réutilisent saveProjectTasks/saveProject pour rester dans le pattern
  // local-first + merge par ID de FirestoreSync.

  Future<Project?> _loadProject(String projectId) async {
    if (uid == null) return null;
    final snap = await _col('projects').doc(projectId).get();
    if (!snap.exists) return null;
    return _loadedProject(snap.data() as Map);
  }

  /// (Dé)rattache un projet à un parent (null = projet racine).
  Future<void> setProjectParent(String projectId, String? parentId) async {
    if (uid == null) return;
    if (parentId == projectId) return; // un projet ne peut être son propre parent
    await _col('projects').doc(projectId).update({'parentProjectId': parentId});
  }

  /// Déplace une tâche d'un projet vers un autre (retire de la source, ajoute à
  /// la cible). La tâche perd son phaseId (les phases sont propres au projet).
  Future<void> moveTaskToProject(
      String fromProjectId, String toProjectId, String taskId) async {
    if (uid == null || fromProjectId == toProjectId) return;
    final from = await _loadProject(fromProjectId);
    final to = await _loadProject(toProjectId);
    if (from == null || to == null) return;
    final idx = from.tasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return;
    final task = from.tasks.removeAt(idx);
    task.phaseId = null;
    to.tasks.add(task);
    await saveProjectTasks(fromProjectId, from.tasks);
    await saveProjectTasks(toProjectId, to.tasks);
  }

  /// Déplace une action d'une tâche vers une autre (même projet ou non).
  Future<void> moveActionToTask({
    required String fromProjectId,
    required String fromTaskId,
    required String toProjectId,
    required String toTaskId,
    required String actionId,
  }) async {
    if (uid == null) return;
    final from = await _loadProject(fromProjectId);
    final to = fromProjectId == toProjectId ? from : await _loadProject(toProjectId);
    if (from == null || to == null) return;
    final fromTask = from.tasks.firstWhereOrNull((t) => t.id == fromTaskId);
    final toTask = to.tasks.firstWhereOrNull((t) => t.id == toTaskId);
    if (fromTask == null || toTask == null) return;
    final idx = fromTask.actions.indexWhere((a) => a.id == actionId);
    if (idx < 0) return;
    final action = fromTask.actions.removeAt(idx);
    toTask.actions.add(action);
    if (fromProjectId == toProjectId) {
      await saveProjectTasks(fromProjectId, from.tasks);
    } else {
      await saveProjectTasks(fromProjectId, from.tasks);
      await saveProjectTasks(toProjectId, to.tasks);
    }
  }

  /// Promeut une action en sous-projet enfant du projet courant. L'action est
  /// retirée de sa tâche et devient le titre d'un nouveau projet (source "user").
  /// Retourne le projet créé.
  Future<Project?> promoteActionToSubproject({
    required String parentProjectId,
    required String taskId,
    required String actionId,
  }) async {
    if (uid == null) return null;
    final parent = await _loadProject(parentProjectId);
    if (parent == null) return null;
    final task = parent.tasks.firstWhereOrNull((t) => t.id == taskId);
    if (task == null) return null;
    final idx = task.actions.indexWhere((a) => a.id == actionId);
    if (idx < 0) return null;
    final action = task.actions.removeAt(idx);
    final now = DateTime.now();
    final child = Project(
      title: action.title,
      domainId: parent.domainId,
      parentProjectId: parentProjectId,
      startDate: now,
      createdBy: uid!,
      source: 'user',
    );
    await saveProject(child);
    await saveProjectTasks(parentProjectId, parent.tasks);
    return child;
  }

  // ── Déroulés réutilisables (session_templates) ──────────────────────────────
  // Playlist ordonnée d'une séance sur UNE activité-temps — créés/édités dans
  // la fiche activité, lancés par ▶ (chrono + player). Soft-delete (archived).

  Stream<List<SessionTemplate>> streamSessionTemplates() {
    if (uid == null) return const Stream.empty();
    return _col('session_templates').snapshots().map((snap) => snap.docs
        .map((d) => SessionTemplate.from(
            Map<String, dynamic>.from(d.data() as Map)))
        .where((t) => !t.archived)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt)));
  }

  Future<List<SessionTemplate>> fetchSessionTemplates(
      {String? activityId}) async {
    if (uid == null) return [];
    try {
      final snap = await _col('session_templates').get();
      return snap.docs
          .map((d) => SessionTemplate.from(
              Map<String, dynamic>.from(d.data() as Map)))
          .where((t) =>
              !t.archived &&
              (activityId == null || t.activityId == activityId))
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    } catch (_) {
      return [];
    }
  }

  Future<SessionTemplate?> fetchSessionTemplate(String id) async {
    if (uid == null) return null;
    try {
      final snap = await _col('session_templates').doc(id).get();
      if (!snap.exists) return null;
      final t = SessionTemplate.from(
          Map<String, dynamic>.from(snap.data() as Map));
      return t.archived ? null : t;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSessionTemplate(SessionTemplate t) async {
    if (uid == null) return;
    await _col('session_templates').doc(t.id).set(t.toJson());
  }

  Future<void> archiveSessionTemplate(String id) async {
    if (uid == null) return;
    await _col('session_templates')
        .doc(id)
        .set({'archived': true}, SetOptions(merge: true));
  }

  // ── Propositions ORION (« À valider ») ──────────────────────────────────────
  // ORION autonome propose ; l'utilisateur dispose. L'acceptation applique la
  // mutation côté client via les helpers ci-dessus (déterministe, sans LLM).

  Stream<List<OrionProposal>> streamProposals() {
    if (uid == null) return const Stream.empty();
    return _col('orion_proposals')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrionProposal.from(d.data() as Map))
            .toList()
          ..sort((a, b) => (a.createdAt ?? DateTime(2000))
              .compareTo(b.createdAt ?? DateTime(2000))));
  }

  Future<void> _setProposalStatus(String id, String status) async {
    if (uid == null) return;
    await _col('orion_proposals').doc(id).update({'status': status});
  }

  /// Refuse une proposition et trace l'idée source dans l'historique inbox.
  Future<void> rejectProposal(OrionProposal p) async {
    if (uid == null) return;
    await _setProposalStatus(p.id, 'rejected');
    for (final cid in p.captureIds) {
      await _col('captures').doc(cid).set({
        'status': 'processed',
        'orionNote': 'Proposition refusée : ${p.title}',
        'processedAt': DateTime.now().toIso8601String(),
      }, SetOptions(merge: true));
    }
  }

  /// Accepte une proposition : applique la mutation puis consomme l'idée source.
  /// `overrides` permet la redirection (ex: changer projectId/parentProjectId) ;
  /// `kindOverride` permet de changer la nature (ex: « nouveau projet » → plutôt
  /// rattacher l'idée comme tâche d'un projet existant).
  Future<void> acceptProposal(OrionProposal p,
      {Map<String, dynamic>? overrides, String? kindOverride}) async {
    if (uid == null) return;
    final payload = {...p.payload, ...?overrides};
    final kind = kindOverride ?? p.kind;

    // Texte de l'idée source → provenance « origine » des projets (effet wow).
    ProjectOriginIdea? origin;
    final cid = p.sourceCaptureId;
    if (cid != null) {
      final snap = await _col('captures').doc(cid).get();
      if (snap.exists) {
        final c = CaptureItem.from(snap.data() as Map);
        origin = ProjectOriginIdea(
            text: c.text,
            date: c.createdAt.toIso8601String().substring(0, 10));
      }
    }

    switch (kind) {
      case 'new_project':
        // Applique le plan proposé par ORION : phases + tâches (niveau Gantt,
        // sans sous-actions générées) + la PROCHAINE ACTION GTD contextualisée
        // sur la première tâche. Anciens payloads sans ces champs → projet nu.
        final phases = ((payload['phases'] as List?) ?? const [])
            .map((ph) => ProjectPhase.from(Map<String, dynamic>.from(ph as Map)))
            .toList();
        final tasks = ((payload['tasks'] as List?) ?? const [])
            .map((t) => ProjectTask.from(Map<String, dynamic>.from(t as Map)))
            .toList();
        final fa = payload['firstAction'];
        if (fa is Map && tasks.isNotEmpty) {
          final title = (fa['title'] ?? '').toString().trim();
          if (title.isNotEmpty) {
            tasks.first.actions.add(TaskAction(
              title: title,
              context: fa['context']?.toString(),
            ));
          }
        }
        final start =
            DateTime.tryParse(payload['startDate']?.toString() ?? '') ??
                DateTime.now();
        final end = DateTime.tryParse(payload['endDate']?.toString() ?? '');
        final project = Project(
          title: (payload['projectTitle'] ?? p.title).toString(),
          description: payload['description']?.toString(),
          domainId: payload['domainId']?.toString(),
          strategicObjectiveId: payload['objectiveId']?.toString(),
          startDate: start,
          endDate: end,
          phases: phases,
          tasks: tasks,
          createdBy: uid!,
          source: 'orion',
          status: 'draft',
          originIdeas: origin != null ? [origin] : [],
        );
        await saveProject(project);
        // Back-link objectif → projet (même convention que push_gantt).
        final objectiveId = payload['objectiveId']?.toString();
        if (objectiveId != null && objectiveId.isNotEmpty) {
          try {
            await _col('strategic_objectives').doc(objectiveId).update({
              'projectIds': FieldValue.arrayUnion([project.id]),
            });
          } catch (_) {}
        }
        break;
      case 'create_subproject':
        await saveProject(Project(
          title: (payload['projectTitle'] ?? p.title).toString(),
          domainId: payload['domainId']?.toString(),
          parentProjectId: payload['parentProjectId']?.toString(),
          startDate: DateTime.now(),
          createdBy: uid!,
          source: 'orion',
          status: 'draft',
          originIdeas: origin != null ? [origin] : [],
        ));
        break;
      case 'attach_idea_as_task':
        final projectId = payload['projectId']?.toString();
        if (projectId != null) {
          final target = await _loadProject(projectId);
          if (target != null) {
            target.tasks.add(ProjectTask(
              title: (payload['taskTitle'] ?? p.title).toString(),
              description: payload['description']?.toString(),
              startDate: DateTime.now(),
            ));
            await saveProjectTasks(projectId, target.tasks);
          }
        }
        break;
      case 'archive_project':
        final projectId = payload['projectId']?.toString();
        if (projectId != null) {
          final target = await _loadProject(projectId);
          if (target != null) {
            target.status = 'archived';
            await saveProject(target);
          }
        }
        break;
      case 'add_phase':
        final projectId = payload['projectId']?.toString();
        if (projectId != null) {
          final target = await _loadProject(projectId);
          if (target != null) {
            final start =
                DateTime.tryParse(payload['startDate']?.toString() ?? '') ??
                    DateTime.now();
            final end =
                DateTime.tryParse(payload['endDate']?.toString() ?? '') ??
                    start.add(const Duration(days: 14));
            target.phases.add(ProjectPhase(
              label: (payload['phaseLabel'] ?? p.title).toString(),
              color: payload['color']?.toString(),
              startDate: start,
              endDate: end,
            ));
            await saveProject(target);
          }
        }
        break;
      case 'attach_action_to_task':
        final projectId = payload['projectId']?.toString();
        final taskId = payload['taskId']?.toString();
        if (projectId != null && taskId != null) {
          final target = await _loadProject(projectId);
          if (target != null) {
            final idx = target.tasks.indexWhere((t) => t.id == taskId);
            if (idx >= 0) {
              target.tasks[idx].actions.add(TaskAction(
                  title: (payload['actionLabel'] ?? p.title).toString(),
                  context: payload['context']?.toString()));
              await saveProjectTasks(projectId, target.tasks);
            }
          }
        }
        break;
      case 'add_own_action':
        // Action simple sans projet → ownAction d'une activité-temps (chrono
        // ciblé + programmation déjà câblés côté schedule_day).
        final activityId = payload['activityId']?.toString();
        if (activityId != null && activityId.isNotEmpty) {
          await addOwnActionToActivity(
            activityId,
            (payload['actionLabel'] ?? p.title).toString(),
            context: payload['context']?.toString(),
          );
        }
        break;
      case 'restructure_project':
        // Direction C.3 : le diff validé s'applique d'un coup — tâches
        // hors-sujet sautées (jamais supprimées : l'historique reste),
        // reformulations, ajouts enchaînés après la dernière fin.
        final projectId = payload['projectId']?.toString();
        if (projectId != null) {
          final target = await _loadProject(projectId);
          if (target != null) {
            final archiveIds = ((payload['archiveTaskIds'] as List?) ?? [])
                .map((e) => e.toString())
                .toSet();
            for (final t in target.tasks) {
              if (archiveIds.contains(t.id) && t.status != 'done') {
                t.status = 'skipped';
              }
            }
            for (final r in (payload['reword'] as List?) ?? const []) {
              final m = Map<String, dynamic>.from(r as Map);
              final idx = target.tasks
                  .indexWhere((t) => t.id == m['taskId'].toString());
              if (idx >= 0 && target.tasks[idx].status != 'done') {
                target.tasks[idx].title = (m['title'] ?? '').toString();
              }
            }
            var cursor = DateTime.now();
            for (final t in target.tasks) {
              final e = t.endDate;
              if (e != null && e.isAfter(cursor) && t.status == 'pending') {
                cursor = e;
              }
            }
            for (final a in (payload['addTasks'] as List?) ?? const []) {
              final m = Map<String, dynamic>.from(a as Map);
              final dur = ((m['durationDays'] as num?) ?? 3)
                  .toInt()
                  .clamp(1, 15);
              final start = cursor.add(const Duration(days: 1));
              final end = start.add(Duration(days: dur));
              cursor = end;
              target.tasks.add(ProjectTask(
                title: (m['title'] ?? '').toString(),
                startDate: start,
                endDate: end,
                actions: [
                  for (final act in (m['actions'] as List?) ?? const [])
                    TaskAction(title: act.toString()),
                ],
              ));
            }
            await saveProjectTasks(projectId, target.tasks);
          }
        }
        break;
    }

    await _setProposalStatus(p.id, 'accepted');
    // Les idées sources sont devenues un objet réel → retirées de l'inbox
    // (toutes, pas seulement la première d'un regroupement).
    for (final id in p.captureIds) {
      await _col('captures').doc(id).delete();
    }
  }

  /// Déclenche un cycle ORION complet (même appel que « Déclencher » de la vue
  /// ORION). Utilisé par « Planifier la semaine avec ORION ».
  Future<bool> triggerOrionCycle() async {
    if (uid == null) return false;
    final token = (await ensureOnboardingToken()).rawToken;
    if (token == null || token.isEmpty) return false;
    try {
      final resp = await http.post(
        Uri.parse('https://orionwebhook-dzos75b65q-uc.a.run.app'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'uid': uid, 'token': token}),
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Déclenche une tâche déterministe ORION côté backend (ex: 'weekly_review',
  /// qui propose d'archiver les projets en sommeil dans la file « À valider »).
  Future<bool> triggerOrionTask(String taskId) async {
    if (uid == null) return false;
    final token = (await ensureOnboardingToken()).rawToken;
    if (token == null || token.isEmpty) return false;
    try {
      final resp = await http.post(
        Uri.parse('https://orionwebhook-dzos75b65q-uc.a.run.app'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'uid': uid, 'token': token, 'taskId': taskId}),
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ── Économie d'Or — écriture AUTORITATIVE (transactions, web + mobile) ───────

  /// Lit l'état d'or autoritatif depuis Firestore (`data/meta`).
  Future<Map<String, dynamic>> fetchGold() async {
    if (uid == null) return {};
    final snap = await _meta().get();
    final d = snap.data() as Map<String, dynamic>? ?? {};
    return {
      'gold': (d['gold'] as num?)?.toInt() ?? 0,
      'goldLifetime': (d['goldLifetime'] as num?)?.toInt() ?? 0,
      'goldLastProcessedDay': d['goldLastProcessedDay'] as String?,
      'goldGelDays': (d['goldGelDays'] as List?)?.cast<String>() ?? <String>[],
      'goldTaskShieldDays':
          (d['goldTaskShieldDays'] as List?)?.cast<String>() ?? <String>[],
      'goldBoostDays':
          (d['goldBoostDays'] as List?)?.cast<String>() ?? <String>[],
      'goldInventory': (d['goldInventory'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
          <String, int>{},
    };
  }

  /// Applique une liste d'événements d'or en UNE transaction : solde clampé à 0,
  /// lifetime monotone (gains seuls), curseur optionnel, et écrit le ledger.
  /// Source de vérité unique partagée par le web et le mobile.
  Future<Map<String, int>> applyGoldBatch(
    List<GoldLedgerEntry> entries, {
    String? newCursor,
    Map<String, dynamic>? extraMeta,
  }) async {
    if (uid == null || (entries.isEmpty && newCursor == null && extraMeta == null)) {
      return {'gold': 0, 'goldLifetime': 0};
    }
    final metaRef = _meta();
    return _db.runTransaction((tx) async {
      // LECTURES D'ABORD (règle des transactions Firestore) : meta + chaque
      // entrée de ledger. Une entrée DÉJÀ présente (id déterministe, ex.
      // `gantt_2026-06-11`) ne re-crédite pas → idempotence multi-appareil :
      // deux appareils qui matérialisent le même jour ne doublent pas le solde.
      final snap = await tx.get(metaRef);
      final ledgerRefs =
          entries.map((e) => _col('gold_ledger').doc(e.id)).toList();
      final alreadyApplied = <bool>[];
      for (final ref in ledgerRefs) {
        alreadyApplied.add((await tx.get(ref)).exists);
      }
      final data = snap.data() as Map<String, dynamic>? ?? {};
      var gold = (data['gold'] as num?)?.toInt() ?? 0;
      var lifetime = (data['goldLifetime'] as num?)?.toInt() ?? 0;
      final unlocked = (data['unlockedLevel'] as num?)?.toInt() ?? 1;
      for (var i = 0; i < entries.length; i++) {
        if (alreadyApplied[i]) continue; // déjà au ledger → ne pas re-créditer
        final e = entries[i];
        gold += e.delta;
        if (gold < 0) gold = 0; // plancher pardonnant
        // XP plafonnée au prochain niveau ; le surplus déborde en or seul.
        if (e.delta > 0) {
          lifetime += GoldEconomy.cappedLifetimeAdd(e.delta, lifetime, unlocked);
        }
      }
      final update = <String, dynamic>{
        'gold': gold,
        'goldLifetime': lifetime,
        if (newCursor != null) 'goldLastProcessedDay': newCursor,
        ...?extraMeta,
      };
      tx.set(metaRef, update, SetOptions(merge: true));
      for (var i = 0; i < entries.length; i++) {
        if (alreadyApplied[i]) continue;
        tx.set(ledgerRefs[i], entries[i].toJson());
      }
      return {'gold': gold, 'goldLifetime': lifetime};
    });
  }

  /// Applique un seul événement d'or (raccourci).
  Future<Map<String, int>> applyGold(GoldLedgerEntry entry) =>
      applyGoldBatch([entry]);

  /// Réconcilie EN TEMPS RÉEL le solde pour que le flottant du jour [ymd] vaille
  /// [earned] (gains du jour, dépensables de suite). Le delta est calculé DANS la
  /// transaction depuis le flottant SERVEUR (`goldTodayGain`), pas un flottant
  /// local → juste en multi-appareil : un 2e appareil qui réconcilie le même jour
  /// calcule un delta nul. Gère le changement de jour (retire l'ancien flottant,
  /// banké à part par `materializeGoldUpTo`). Ne touche NI lifetime/XP NI ledger.
  /// Renvoie le solde autoritatif (null si pas d'uid).
  Future<int?> reconcileLiveGoldTx(int earned, String ymd) async {
    if (uid == null) return null;
    final metaRef = _meta();
    return _db.runTransaction((tx) async {
      final data = (await tx.get(metaRef)).data() as Map<String, dynamic>? ?? {};
      var gold = (data['gold'] as num?)?.toInt() ?? 0;
      final serverYmd = data['goldTodayGainYmd'] as String?;
      final serverGain = (data['goldTodayGain'] as num?)?.toInt() ?? 0;
      // Changement de jour : retire le flottant de la veille (sera banké à part).
      if (serverYmd != null && serverYmd != ymd) gold -= serverGain;
      final base = serverYmd == ymd ? serverGain : 0;
      // Garde-fou multi-appareil : si le serveur sait déjà plus que nous (earned
      // calculé sur données incomplètes/périmées), on ne rétrograde pas l'or.
      // Un appareil ne peut qu'apporter de l'info, jamais en retirer.
      if (serverYmd == ymd && earned <= serverGain) return gold;
      gold += earned - base;
      if (gold < 0) gold = 0;
      tx.set(metaRef, {
        'gold': gold,
        'goldTodayGain': earned,
        'goldTodayGainYmd': ymd,
      }, SetOptions(merge: true));
      return gold;
    });
  }

  /// Provenance des collectibles (id → 'ymd|texte'). Stocké dans le meta.
  Future<void> setCollectionMeta(Map<String, String> meta) async {
    if (uid == null) return;
    await _meta().set({'collectionMeta': meta}, SetOptions(merge: true));
  }

  static int _mapSum(Map<String, int> m) =>
      m.values.fold(0, (a, b) => a + b);

  /// Persiste les stats de combat (armes dépensées + captures par type).
  Future<void> setCombatStats(
      Map<String, int> weaponsSpent, Map<String, int> pestKills) async {
    if (uid == null) return;
    await _meta().set(
        {'weaponsSpent': weaponsSpent, 'pestKills': pestKills},
        SetOptions(merge: true));
  }

  /// Persiste le placement des tours de défense de domaine (clé domainId~routineId → x_y).
  Future<void> setDomTurretPos(Map<String, String> pos) async {
    if (uid == null) return;
    await _meta().set({'domTurretPos': pos}, SetOptions(merge: true));
  }

  /// Reset du deck : pose la date de reset + remet à zéro les captures de chasse.
  Future<void> setDeckReset(String ymd, Map<String, int> pestKills) async {
    if (uid == null) return;
    await _meta().set(
        {'deckResetYmd': ymd, 'pestKills': pestKills}, SetOptions(merge: true));
  }

  /// Persiste la liste des combats engagés (épinglés).
  Future<void> setEngagedEnemies(List<String> engaged) async {
    if (uid == null) return;
    await _meta().set({'engagedEnemies': engaged}, SetOptions(merge: true));
  }

  /// Persiste le nombre de jetons de relâche consommés (social « Le Monde »).
  Future<void> setReleaseTokensUsed(int used) async {
    if (uid == null) return;
    await _meta().set({'releaseTokensUsed': used}, SetOptions(merge: true));
  }

  /// Persiste l'arsenal d'invasion : roster de rouges dispo + captures dépensées
  /// au craft (Invasion / Territoires). Trust-client v1.
  Future<void> setInvasionArsenal(
      Map<String, int> redRoster, Map<String, int> craftSpent) async {
    if (uid == null) return;
    await _meta().set(
        {'redRoster': redRoster, 'craftSpent': craftSpent},
        SetOptions(merge: true));
  }

  /// Persiste les dégâts de boss au deck vert (monotone, récupérable en farmant).
  Future<void> setDeckDamage(Map<String, int> deckDamage) async {
    if (uid == null) return;
    await _meta().set({'deckDamage': deckDamage}, SetOptions(merge: true));
  }

  /// Persiste la masse de bataille DÉPENSÉE (le gagné est dérivé de habitProgress).
  Future<void> setBattleMasseUsed(int used) async {
    if (uid == null) return;
    await _meta().set({'battleMasseUsed': used}, SetOptions(merge: true));
  }

  Future<void> setWeaponPickups(Map<String, int> pickups) async {
    if (uid == null) return;
    await _meta().set({'weaponPickups': pickups}, SetOptions(merge: true));
  }

  /// Écrit les défis du donjon (générés côté app). Stockés dans le meta.
  Future<void> setExpeditionChallenges(List<String> challenges) async {
    if (uid == null) return;
    await _meta()
        .set({'expeditionChallenges': challenges}, SetOptions(merge: true));
  }

  /// Régénère les défis du donjon ET remet le parcours à zéro (nœuds franchis
  /// vidés) — utilisé quand un défi est devenu obsolète (cible disparue).
  Future<void> resetExpeditionProgress(List<String> challenges) async {
    if (uid == null) return;
    await _meta().set(
        {'expeditionChallenges': challenges, 'expeditionCleared': <String>[]},
        SetOptions(merge: true));
  }

  /// Mémorise le niveau dont le gardien a été vaincu.
  Future<void> setExpeditionGuardianKilled(int level) async {
    if (uid == null) return;
    await _meta()
        .set({'expeditionGuardianKilledLevel': level}, SetOptions(merge: true));
  }

  /// Mémorise le niveau dont le donjon a été ouvert (entrée auto ensuite).
  Future<void> setExpeditionDonjonLevel(int level) async {
    if (uid == null) return;
    await _meta().set({'expeditionDonjonLevel': level}, SetOptions(merge: true));
  }

  /// Walk state de l'avatar sur le Monde unifié (position + brouillard). Hors du
  /// doc territoire spectatable : c'est l'état personnel de marche, persisté dans
  /// le doc meta de l'user (comme l'expédition).
  Future<void> setUnifiedWorldState(String? pos, List<String> revealed) async {
    if (uid == null) return;
    await _meta().set(
        {'unifiedPos': pos, 'unifiedRevealed': revealed},
        SetOptions(merge: true));
  }

  /// Persiste les tours TD posées (état perso de la grande map).
  Future<void> setUnifiedTurrets(List<String> turrets) async {
    if (uid == null) return;
    await _meta().set({'unifiedTurrets': turrets}, SetOptions(merge: true));
  }

  /// Coffre de la quête du jour : crédite l'or (lifetime plafonné), ajoute le
  /// butin éventuel à la collection, et marque le jour comme réclamé (anti-rejeu).
  Future<void> claimDailyQuest(
      {required int gold, String? collectibleId, required String ymd, required int questStreak}) async {
    if (uid == null) return;
    final metaRef = _meta();
    await _db.runTransaction((tx) async {
      final data = (await tx.get(metaRef)).data() as Map<String, dynamic>? ?? {};
      var bal = (data['gold'] as num?)?.toInt() ?? 0;
      var lifetime = (data['goldLifetime'] as num?)?.toInt() ?? 0;
      final unlocked = (data['unlockedLevel'] as num?)?.toInt() ?? 1;
      bal += gold;
      lifetime += GoldEconomy.cappedLifetimeAdd(gold, lifetime, unlocked);
      final coll =
          (data['collection'] as List?)?.cast<String>().toList() ?? <String>[];
      if (collectibleId != null && !coll.contains(collectibleId)) {
        coll.add(collectibleId);
      }
      tx.set(
          metaRef,
          {
            'gold': bal,
            'goldLifetime': lifetime,
            'collection': coll,
            'lastQuestClaimedYmd': ymd,
            'questStreak': questStreak,
          },
          SetOptions(merge: true));
    });
  }

  /// Vrai si AU MOINS un des docs ledger [ids] existe. Sert à l'auto-heal :
  /// les ids étant déterministes (`time_$ymd`, `rmet_<id>_$ymd`…), leur absence
  /// prouve qu'un jour n'a jamais été matérialisé (curseur empoisonné par reset).
  Future<bool> ledgerHasAny(List<String> ids) async {
    if (uid == null || ids.isEmpty) return false;
    final snaps =
        await Future.wait(ids.map((id) => _col('gold_ledger').doc(id).get()));
    return snaps.any((s) => s.exists);
  }

  // ── Boutique (achats / usages, transactionnels) ─────────────────────────────

  /// Achat boutique : débite l'or si solde suffisant, puis ajoute soit un
  /// consommable (`incInventory`), soit un cosmétique (`addCosmetic` + titre actif).
  /// Renvoie true si l'achat a réussi (solde suffisant).
  Future<bool> purchaseGold({
    required int price,
    required String label,
    String? incInventory,
    String? addCosmetic,
    String? setActiveTitle,
    String? setActiveAvatar,
  }) async {
    if (uid == null) return false;
    final metaRef = _meta();
    final ledgerId = '${DateTime.now().microsecondsSinceEpoch}';
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final gold = (data['gold'] as num?)?.toInt() ?? 0;
      if (gold < price) return false; // achat = il faut pouvoir payer
      final update = <String, dynamic>{'gold': gold - price};
      if (incInventory != null) {
        final inv = (data['goldInventory'] as Map?)
                ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
            <String, int>{};
        inv[incInventory] = (inv[incInventory] ?? 0) + 1;
        update['goldInventory'] = inv;
      }
      if (addCosmetic != null) {
        final owned =
            (data['cosmeticsOwned'] as List?)?.cast<String>().toList() ??
                <String>[];
        if (!owned.contains(addCosmetic)) owned.add(addCosmetic);
        update['cosmeticsOwned'] = owned;
      }
      if (setActiveTitle != null) update['activeTitle'] = setActiveTitle;
      if (setActiveAvatar != null) update['activeAvatar'] = setActiveAvatar;
      tx.set(metaRef, update, SetOptions(merge: true));
      tx.set(_col('gold_ledger').doc(ledgerId), GoldLedgerEntry(
        id: ledgerId, delta: -price, category: 'spend',
        reasonCode: 'shop', label: label,
      ).toJson());
      return true;
    });
  }

  /// Révèle (débloque) un niveau : débite [cost] du solde et fixe `unlockedLevel`
  /// au niveau révélé. Transaction : refuse si solde insuffisant ou si le niveau
  /// n'est pas exactement le suivant (gate séquentiel anti-skip).
  Future<bool> revealLevel({required int level, required int cost}) async {
    if (uid == null) return false;
    final metaRef = _meta();
    final ledgerId = '${DateTime.now().microsecondsSinceEpoch}';
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final gold = (data['gold'] as num?)?.toInt() ?? 0;
      final current = (data['unlockedLevel'] as num?)?.toInt() ?? 0;
      final effective = current < 1 ? 1 : current;
      if (level != effective + 1) return false; // séquentiel uniquement
      if (gold < cost) return false;
      tx.set(metaRef, {'gold': gold - cost, 'unlockedLevel': level},
          SetOptions(merge: true));
      if (cost > 0) {
        tx.set(_col('gold_ledger').doc(ledgerId), GoldLedgerEntry(
          id: ledgerId, delta: -cost, category: 'spend',
          reasonCode: 'level_reveal', label: 'Révélation niveau $level',
        ).toJson());
      }
      return true;
    });
  }

  /// « Royaume » : achète un niveau de PORTÉE de tourelle (séquentiel, anti-skip),
  /// calqué sur [revealLevel]. Débite l'or et monte `turretRangeLevel` d'UN cran.
  /// L'or construit la machine ; les munitions restent gagnées par le travail.
  Future<bool> upgradeTurretRange(
      {required int newLevel, required int cost}) async {
    if (uid == null) return false;
    final metaRef = _meta();
    final ledgerId = '${DateTime.now().microsecondsSinceEpoch}';
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final gold = (data['gold'] as num?)?.toInt() ?? 0;
      final current = (data['turretRangeLevel'] as num?)?.toInt() ?? 0;
      if (newLevel != current + 1) return false; // séquentiel uniquement
      if (gold < cost) return false;
      tx.set(metaRef, {'gold': gold - cost, 'turretRangeLevel': newLevel},
          SetOptions(merge: true));
      if (cost > 0) {
        tx.set(_col('gold_ledger').doc(ledgerId), GoldLedgerEntry(
          id: ledgerId, delta: -cost, category: 'spend',
          reasonCode: 'turret_range', label: 'Portée tourelles niv. $newLevel',
        ).toJson());
      }
      return true;
    });
  }

  /// « Mise du jour » : place une mise [amount] sur le jour [ymd] (YYYYMMDD).
  /// Débite l'or immédiatement (l'or « part en jeu »). Refuse si déjà placée ce jour
  /// ou solde insuffisant. Calquée sur [purchaseGold].
  Future<bool> placeDailyStake(
      {required String ymd, required int amount}) async {
    if (uid == null || amount <= 0) return false;
    final metaRef = _meta();
    final ledgerId = 'stake_place_$ymd';
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final gold = (data['gold'] as num?)?.toInt() ?? 0;
      final stakes =
          Map<String, dynamic>.from(data['dailyStakeByDay'] as Map? ?? {});
      if (stakes.containsKey(ymd)) return false; // déjà misée ce jour
      if (gold < amount) return false;
      stakes[ymd] = amount;
      tx.set(metaRef, {'gold': gold - amount, 'dailyStakeByDay': stakes},
          SetOptions(merge: true));
      tx.set(_col('gold_ledger').doc(ledgerId), GoldLedgerEntry(
        id: ledgerId, delta: -amount, category: 'spend',
        reasonCode: 'stake_place', label: 'Mise du jour',
      ).toJson());
      return true;
    });
  }

  /// « Mise du jour » : règle la mise du jour [ymd] en créditant [payout] (≥ 0 :
  /// remboursement proportionnel au travail réel + bonus à 100 %). Ne touche PAS
  /// `goldLifetime` (pas de farm d'XP en cyclant l'or). Idempotent (jours réglés).
  Future<bool> settleDailyStake(
      {required String ymd, required int payout}) async {
    if (uid == null) return false;
    final metaRef = _meta();
    final ledgerId = 'stake_settle_$ymd';
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final gold = (data['gold'] as num?)?.toInt() ?? 0;
      final settled = List<String>.from(
          (data['dailyStakeSettledDays'] as List?)?.cast<String>() ??
              const <String>[]);
      if (settled.contains(ymd)) return false; // déjà réglé
      settled.add(ymd);
      final newGold = (gold + payout) < 0 ? 0 : (gold + payout);
      tx.set(metaRef, {'gold': newGold, 'dailyStakeSettledDays': settled},
          SetOptions(merge: true));
      if (payout != 0) {
        tx.set(_col('gold_ledger').doc(ledgerId), GoldLedgerEntry(
          id: ledgerId, delta: payout, category: 'gain',
          reasonCode: 'stake_settle', label: 'Règlement de la mise',
        ).toJson());
      }
      return true;
    });
  }

  /// Backfill one-shot : fixe `unlockedLevel` (sans coût) pour les docs antérieurs
  /// au gate — on accorde le rang déjà acquis pour ne rétrograder personne.
  Future<void> setUnlockedLevel(int level) async {
    if (uid == null) return;
    await _meta().set({'unlockedLevel': level}, SetOptions(merge: true));
  }

  /// Franchit un nœud d'expédition : consomme l'outil [toolKey] (si requis) et
  /// ajoute [nodeId] aux nœuds franchis. Idempotent. Renvoie false si l'outil manque.
  Future<bool> advanceExpedition(
      {required String nodeId, String? toolKey}) async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final cleared =
          (data['expeditionCleared'] as List?)?.cast<String>().toList() ??
              <String>[];
      if (cleared.contains(nodeId)) return true; // déjà franchi
      final update = <String, dynamic>{};
      if (toolKey != null) {
        final inv = (data['goldInventory'] as Map?)
                ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
            <String, int>{};
        if ((inv[toolKey] ?? 0) < 1) return false;
        inv[toolKey] = inv[toolKey]! - 1;
        update['goldInventory'] = inv;
      }
      cleared.add(nodeId);
      update['expeditionCleared'] = cleared;
      tx.set(metaRef, update, SetOptions(merge: true));
      return true;
    });
  }

  /// Complète l'expédition : débloque [level] (séquentiel) et remet à zéro la
  /// carte pour le niveau suivant.
  Future<bool> completeExpedition(int level) async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final current = (data['unlockedLevel'] as num?)?.toInt() ?? 0;
      final effective = current < 1 ? 1 : current;
      if (level != effective + 1) return false;
      tx.set(
          metaRef,
          {
            'unlockedLevel': level,
            'expeditionCleared': <String>[],
            'expeditionRevealed': <String>[],
            'expeditionPos': null,
            'expeditionPicked': <String>[],
            'expeditionEntities': <String>[],
          },
          SetOptions(merge: true));
      return true;
    });
  }

  /// Écriture atomique d'une action overworld (déplacement / révélation+spawn /
  /// ramassage / kill). [goldDelta] < 0 = dépense (pas/torche/arme), > 0 = gain
  /// (butin/bonus, crédite aussi le lifetime). [entities] remplace la liste si fourni.
  Future<void> expeditionWrite({
    String? newPos,
    List<String> revealAdd = const [],
    List<String>? entities,
    String? pickedAdd,
    String? collectionAdd,
    String? consumeInventory,
    int goldDelta = 0,
    bool useFreeStep = false,
    String reasonCode = 'expedition',
    String label = 'Expédition',
  }) async {
    if (uid == null) return;
    final metaRef = _meta();
    final ledgerId = '${DateTime.now().microsecondsSinceEpoch}';
    await _db.runTransaction((tx) async {
      final data = (await tx.get(metaRef)).data() as Map<String, dynamic>? ?? {};
      List<String> listOf(String k) =>
          (data[k] as List?)?.cast<String>().toList() ?? <String>[];
      final update = <String, dynamic>{};

      if (consumeInventory != null) {
        final inv = (data['goldInventory'] as Map?)
                ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
            <String, int>{};
        if ((inv[consumeInventory] ?? 0) > 0) {
          inv[consumeInventory] = inv[consumeInventory]! - 1;
          update['goldInventory'] = inv;
        }
      }

      if (goldDelta != 0) {
        var gold = (data['gold'] as num?)?.toInt() ?? 0;
        var lifetime = (data['goldLifetime'] as num?)?.toInt() ?? 0;
        final unlocked = (data['unlockedLevel'] as num?)?.toInt() ?? 1;
        gold += goldDelta;
        if (gold < 0) gold = 0;
        if (goldDelta > 0) {
          lifetime += GoldEconomy.cappedLifetimeAdd(goldDelta, lifetime, unlocked);
        }
        update['gold'] = gold;
        update['goldLifetime'] = lifetime;
      }
      if (newPos != null) update['expeditionPos'] = newPos;
      if (revealAdd.isNotEmpty) {
        final r = listOf('expeditionRevealed');
        for (final t in revealAdd) {
          if (!r.contains(t)) r.add(t);
        }
        update['expeditionRevealed'] = r;
      }
      if (entities != null) update['expeditionEntities'] = entities;
      if (pickedAdd != null) {
        final p = listOf('expeditionPicked');
        if (!p.contains(pickedAdd)) p.add(pickedAdd);
        update['expeditionPicked'] = p;
      }
      if (collectionAdd != null) {
        final c = listOf('collection');
        if (!c.contains(collectionAdd)) c.add(collectionAdd);
        update['collection'] = c;
      }
      if (useFreeStep) {
        final now = DateTime.now();
        update['lastFreeStepYmd'] = '${now.year}'
            '${now.month.toString().padLeft(2, '0')}'
            '${now.day.toString().padLeft(2, '0')}';
      }
      tx.set(metaRef, update, SetOptions(merge: true));
      if (goldDelta != 0) {
        tx.set(
            _col('gold_ledger').doc(ledgerId),
            GoldLedgerEntry(
              id: ledgerId,
              delta: goldDelta,
              category: goldDelta > 0 ? 'gain' : 'spend',
              reasonCode: reasonCode,
              label: label,
            ).toJson());
      }
    });
  }

  // ── 🧪 DEV / TEST (temporaire — à supprimer après les tests) ────────────────
  /// Ajoute [n] à l'or dépensable (sans toucher au lifetime/XP).
  Future<void> devAddGold(int n) async {
    if (uid == null) return;
    final ref = _meta();
    await _db.runTransaction((tx) async {
      final d = (await tx.get(ref)).data() as Map<String, dynamic>? ?? {};
      final g = (d['gold'] as num?)?.toInt() ?? 0;
      tx.set(ref, {'gold': g + n}, SetOptions(merge: true));
    });
  }

  /// Ajoute [n] à l'XP (goldLifetime → niveau), sans toucher au solde.
  Future<void> devAddXp(int n) async {
    if (uid == null) return;
    final ref = _meta();
    await _db.runTransaction((tx) async {
      final d = (await tx.get(ref)).data() as Map<String, dynamic>? ?? {};
      final x = (d['goldLifetime'] as num?)?.toInt() ?? 0;
      tx.set(ref, {'goldLifetime': x + n}, SetOptions(merge: true));
    });
  }

  /// Remet l'économie à zéro (or, XP, niveau, expédition, inventaire). Le curseur
  /// est posé sur la VEILLE (pas le jour du reset) pour que les gains du jour de
  /// reset soient bien matérialisés demain — sinon ce jour-là serait perdu.
  Future<void> devReset() async {
    if (uid == null) return;
    String fmt(DateTime d) => '${d.year}'
        '${d.month.toString().padLeft(2, '0')}'
        '${d.day.toString().padLeft(2, '0')}';
    final today = DateTime.now();
    final yesterday = fmt(today.subtract(const Duration(days: 1)));
    await _meta().set({
      'gold': 0,
      'goldLifetime': 0,
      'unlockedLevel': 1,
      'expeditionCleared': <String>[],
      'expeditionRevealed': <String>[],
      'expeditionPos': null,
      'expeditionPicked': <String>[],
      'expeditionEntities': <String>[],
      'expeditionChallenges': <String>[],
      'collection': <String>[],
      'lastFreeStepYmd': null,
      'goldInventory': <String, int>{},
      'goldLastProcessedDay': yesterday, // gains du jour de reset matérialisés demain
      'goldTodayGain': 0,
      'goldTodayGainYmd': null,
      'goldEpochYmd': fmt(today), // l'historique d'or/XP repart d'aujourd'hui
      'expeditionDonjonLevel': 0, // repasse par l'overworld (pas d'entrée auto)
      'cosmeticsOwned': <String>[], // titres/skins re-verrouillés
      'activeTitle': null,
      'activeAvatar': null,
      'lastQuestClaimedYmd': null,
      'questStreak': 0,
      'donjonKeysUsed': <String>[],
      'donjonKeysYmd': null,
    }, SetOptions(merge: true));
    // Purge le ledger (liste « Historique ») pour repartir propre.
    final ledger = await _col('gold_ledger').get();
    for (var i = 0; i < ledger.docs.length; i += 400) {
      final batch = _db.batch();
      for (final doc in ledger.docs.skip(i).take(400)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  /// Achète ET applique un gel directement depuis la carte de combat (sans passer
  /// par l'inventaire) : débite [price] d'or + pose les entrées [ymds] dans
  /// goldGelDays. Atomic : si solde insuffisant, rien n'est modifié.
  Future<bool> buyAndApplyGelDirect(
      String activityId, List<String> ymds, int price) async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final balance = (data['gold'] as num?)?.toInt() ?? 0;
      if (balance < price) return false;
      final gelDays =
          (data['goldGelDays'] as List?)?.cast<String>().toList() ?? <String>[];
      for (final ymd in ymds) {
        final key = '${activityId}_$ymd';
        if (!gelDays.contains(key)) gelDays.add(key);
      }
      tx.set(
          metaRef,
          {
            'gold': balance - price,
            'goldGelDays': gelDays,
          },
          SetOptions(merge: true));
      return true;
    });
  }

  /// Pose un gel de série sur une routine pour un jour (consomme 1 gel d'inventaire).
  Future<bool> useGel(String activityId, String ymd) async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final inv = (data['goldInventory'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
          <String, int>{};
      if ((inv['gel'] ?? 0) < 1) return false;
      inv['gel'] = inv['gel']! - 1;
      final gelDays =
          (data['goldGelDays'] as List?)?.cast<String>().toList() ?? <String>[];
      final key = '${activityId}_$ymd';
      if (!gelDays.contains(key)) gelDays.add(key);
      tx.set(metaRef, {'goldInventory': inv, 'goldGelDays': gelDays},
          SetOptions(merge: true));
      return true;
    });
  }

  /// Réparation de série : pose un gel sur un jour PASSÉ manqué (consomme 1
  /// 'repair' d'inventaire). Réutilise `goldGelDays` (skippé par habitCurrentStreak).
  Future<bool> useRepair(String activityId, String ymd) async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final inv = (data['goldInventory'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
          <String, int>{};
      if ((inv['repair'] ?? 0) < 1) return false;
      inv['repair'] = inv['repair']! - 1;
      final gelDays =
          (data['goldGelDays'] as List?)?.cast<String>().toList() ?? <String>[];
      final key = '${activityId}_$ymd';
      if (!gelDays.contains(key)) gelDays.add(key);
      tx.set(metaRef, {'goldInventory': inv, 'goldGelDays': gelDays},
          SetOptions(merge: true));
      return true;
    });
  }

  /// Consomme 1 joker d'inventaire (renvoie true si dispo) — annule un coût de suppression.
  Future<bool> consumeJoker() async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final inv = (data['goldInventory'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
          <String, int>{};
      if ((inv['joker'] ?? 0) < 1) return false;
      inv['joker'] = inv['joker']! - 1;
      tx.set(metaRef, {'goldInventory': inv}, SetOptions(merge: true));
      return true;
    });
  }

  /// Consomme 1 sursis (repousser une deadline sans coût). Renvoie false si vide.
  Future<bool> consumeSursis() async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final inv = (data['goldInventory'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
          <String, int>{};
      if ((inv['sursis'] ?? 0) < 1) return false;
      inv['sursis'] = inv['sursis']! - 1;
      tx.set(metaRef, {'goldInventory': inv}, SetOptions(merge: true));
      return true;
    });
  }

  /// Pose un bouclier anti-retard sur une tâche pour plusieurs jours (consomme
  /// 1 bouclier d'inventaire). [ymds] = "taskId_YYYYMMDD".
  Future<bool> useShield(List<String> ymds) async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final inv = (data['goldInventory'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
          <String, int>{};
      if ((inv['shield'] ?? 0) < 1) return false;
      inv['shield'] = inv['shield']! - 1;
      final days =
          (data['goldTaskShieldDays'] as List?)?.cast<String>().toList() ??
              <String>[];
      for (final k in ymds) {
        if (!days.contains(k)) days.add(k);
      }
      tx.set(metaRef, {'goldInventory': inv, 'goldTaskShieldDays': days},
          SetOptions(merge: true));
      return true;
    });
  }

  /// Active le multiplicateur ×2 des gains pour un jour (consomme 1 boost).
  /// Active le multiplicateur ×2 sur plusieurs jours (consomme 1 « boost »).
  Future<bool> useBoostDays(List<String> ymds) async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final inv = (data['goldInventory'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
          <String, int>{};
      if ((inv['boost'] ?? 0) < 1) return false;
      inv['boost'] = inv['boost']! - 1;
      final days =
          (data['goldBoostDays'] as List?)?.cast<String>().toList() ??
              <String>[];
      for (final ymd in ymds) {
        if (!days.contains(ymd)) days.add(ymd);
      }
      tx.set(metaRef, {'goldInventory': inv, 'goldBoostDays': days},
          SetOptions(merge: true));
      return true;
    });
  }

  Future<bool> useBoost(String ymd) async {
    if (uid == null) return false;
    final metaRef = _meta();
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(metaRef);
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final inv = (data['goldInventory'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
          <String, int>{};
      if ((inv['boost'] ?? 0) < 1) return false;
      inv['boost'] = inv['boost']! - 1;
      final days =
          (data['goldBoostDays'] as List?)?.cast<String>().toList() ??
              <String>[];
      if (!days.contains(ymd)) days.add(ymd);
      tx.set(metaRef, {'goldInventory': inv, 'goldBoostDays': days},
          SetOptions(merge: true));
      return true;
    });
  }

  /// Historique d'or, plus récent d'abord (pour la sheet). Limité pour rester léger.
  Stream<List<GoldLedgerEntry>> streamGoldLedger({int limit = 100}) {
    if (uid == null) return const Stream.empty();
    return _col('gold_ledger')
        .orderBy('ts', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => GoldLedgerEntry.from(d.data() as Map)).toList());
  }

  // ── Strategic objectives ────────────────────────────────────────────────────

  Future<List<StrategicObjective>> fetchStrategicObjectives() async {
    if (uid == null) return [];
    try {
      final snap = await _col('strategic_objectives')
          .orderBy('createdAt', descending: true)
          .get();
      return snap.docs
          .map((d) => StrategicObjective.from(d.data() as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveStrategicObjective(StrategicObjective obj) async {
    if (uid == null) return;
    await _col('strategic_objectives').doc(obj.id).set(obj.toJson());
  }

  Future<void> deleteStrategicObjective(String id) async {
    if (uid == null) return;
    // Soft-delete : archive, jamais de delete() physique.
    await _col('strategic_objectives')
        .doc(id)
        .set({'status': 'archived'}, SetOptions(merge: true));
  }

  // ── API tokens ───────────────────────────────────────────────────────────────

  static String _rawTokenPrefsKey(String tokenId) => 'api_token_raw_$tokenId';

  Future<List<ApiToken>> fetchApiTokens() async {
    if (uid == null) return [];
    try {
      final snap = await _col('api_tokens').get();
      final prefs = await SharedPreferences.getInstance();
      return snap.docs.map((d) {
        final token = ApiToken.from(d.data() as Map);
        token.rawToken = prefs.getString(_rawTokenPrefsKey(token.id));
        return token;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Crée un token, le persiste et le retourne (rawToken disponible une seule fois).
  Future<ApiToken> createApiToken(String label) async {
    final rawToken = _generateNonce(32);
    final hash = _sha256(rawToken);
    final token = ApiToken(label: label, tokenHash: hash, rawToken: rawToken);
    await _col('api_tokens').doc(token.id).set(token.toJson());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_rawTokenPrefsKey(token.id), rawToken);
    return token;
  }

  Future<void> revokeApiToken(String tokenId) async {
    if (uid == null) return;
    await _col('api_tokens').doc(tokenId).update({'active': false});
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_rawTokenPrefsKey(tokenId));
  }

  /// Retourne le premier token actif UTILISABLE (secret brut dispo en local), ou
  /// en crée un silencieusement. Utilisé à l'onboarding et par ORION pour éviter
  /// de demander au user de configurer un token.
  ///
  /// Un token dont seul le hash existe en base mais dont le rawToken n'est pas
  /// dans le SharedPreferences de cet appareil (ex : connexion magic link sur un
  /// nouvel appareil, réinstall) est INUTILISABLE pour signer les appels ORION —
  /// on en régénère donc un frais plutôt que de le réutiliser à vide.
  Future<ApiToken> ensureOnboardingToken() async {
    final tokens = await fetchApiTokens();
    final usable = tokens
        .where((t) => t.active && (t.rawToken?.isNotEmpty ?? false))
        .toList();
    if (usable.isNotEmpty) return usable.first;
    return createApiToken('ORION');
  }

  /// Retourne (ou crée) le token dédié aux widgets iOS.
  /// Stocke automatiquement token + uid dans l'App Group UserDefaults via WidgetService.
  Future<ApiToken> ensureWidgetToken() async {
    final tokens = await fetchApiTokens();
    // Réutilisable seulement si le secret brut est présent en local (sinon le
    // widget recevrait un token vide). Voir ensureOnboardingToken.
    final existing = tokens
        .where((t) => t.active && t.label == 'Widget iOS' && (t.rawToken?.isNotEmpty ?? false))
        .firstOrNull;
    if (existing != null) return existing;
    return createApiToken('Widget iOS');
  }

  // ── Debug helpers ────────────────────────────────────────────────────────────

  /// Retourne TOUS les domaines y compris ceux avec deleted:true (usage debug).
  Future<List<Domain>> fetchAllDomains() async {
    if (uid == null) return [];
    try {
      final snap = await _col('domains').get();
      return snap.docs.map((d) => Domain.from(d.data() as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<Activity>> fetchActivities() async {
    if (uid == null) return [];
    try {
      final snap = await _col('activities').get();
      return snap.docs.map((d) => Activity.from(d.data() as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Visibilité du Gantt côté WEB (le mobile lit AppState.hideProjectsTab).
  /// Champ `users/{uid}/data/meta.ganttVisible` — absent ⇒ false (masqué,
  /// pivot GTD opérationnel). Écrit par le toggle Paramètres mobile.
  Future<bool> fetchGanttVisible() async {
    if (uid == null) return false;
    try {
      final snap = await _meta().get();
      final data = snap.data() as Map<String, dynamic>?;
      return (data?['ganttVisible'] as bool?) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setGanttVisible(bool visible) async {
    if (uid == null) return;
    await _meta().set({'ganttVisible': visible}, SetOptions(merge: true));
  }

  /// Contextes GTD disponibles = défauts + personnalisés
  /// (`users/{uid}/data/meta.customContexts`, lisible aussi par les functions).
  Future<List<String>> fetchAvailableContexts() async {
    if (uid == null) return List.of(kDefaultGtdContexts);
    try {
      final snap = await _meta().get();
      final data = snap.data() as Map<String, dynamic>?;
      final customs = (data?['customContexts'] as List?)?.cast<String>() ?? [];
      return [
        ...kDefaultGtdContexts,
        ...customs.where((c) => !kDefaultGtdContexts.contains(c)),
      ];
    } catch (_) {
      return List.of(kDefaultGtdContexts);
    }
  }

  /// Ajoute une action PROPRE (ownAction) à une activité-temps — action simple
  /// GTD sans projet, programmable (schedule_day) et chronométrable (▶ ciblé).
  Future<void> addOwnActionToActivity(String activityId, String title,
      {String? context, List<String>? contexts}) async {
    if (uid == null) return;
    final t = title.trim();
    if (t.isEmpty) return;
    final multi = contexts ?? const <String>[];
    // arrayUnion SANS lecture préalable : le get() bloquait hors-ligne
    // (la création d'action simple moulinait sans réseau — constaté sur
    // build). L'écriture, elle, est mise en file par le SDK.
    await _col('activities').doc(activityId).update({
      'ownActions': FieldValue.arrayUnion([
        TaskAction(
          title: t,
          linkedActivityId: activityId,
          context: multi.isNotEmpty ? multi.first : context,
          contexts: multi,
          estimatedMin: defaultEstimateFor(t, contexts: multi),
        ).toJson()
      ]),
    });
  }

  /// Rattache une action simple d'une activité à un projet (tâche donnée ou
  /// « Au fil de l'eau ») : l'action quitte `ownActions` et entre dans le
  /// projet — fusion à trois voies côté projet, réécriture des ownActions.
  /// Retourne la tâche d'accueil, null si l'action ou le projet est introuvable.
  Future<ProjectTask?> moveOwnActionToProject({
    required Activity activity,
    required String actionId,
    required String projectId,
    String? taskId,
  }) async {
    if (uid == null) return null;
    final p = await _loadProject(projectId);
    if (p == null) return null;
    final t = taskId == null ? null : p.tasks.firstWhereOrNull((x) => x.id == taskId);
    final target = attachOwnActionToProject(activity, actionId, p, task: t);
    if (target == null) return null;
    await saveProjectTasks(p.id, p.tasks);
    await updateOwnActions(activity.id, activity.ownActions);
    return target;
  }

  /// Remplace les ownActions d'une activité (cocher/décocher une action
  /// simple depuis l'onglet Actions).
  Future<void> updateOwnActions(
      String activityId, List<TaskAction> actions) async {
    if (uid == null) return;
    await _col('activities')
        .doc(activityId)
        .update({'ownActions': actions.map((a) => a.toJson()).toList()});
  }

  // ── Intention du jour (onglet Objectifs) ───────────────────────────────────
  // Une phrase, stockée sur le doc daily_schedules du jour (merge : ne touche
  // pas aux blocs). ⚠️ schedule_day (serveur) réécrit le doc entier — une
  // régénération du programme efface l'intention (assumé v1).

  Future<String?> fetchDayIntention(String date) async {
    if (uid == null) return null;
    try {
      final s = await _db.doc('users/$uid/daily_schedules/$date').get();
      if (!s.exists) return null;
      final data = s.data() as Map?;
      final v = data == null ? null : data['intention'];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> setDayIntention(String date, String text) async {
    if (uid == null) return;
    await _db.doc('users/$uid/daily_schedules/$date').set(
      {'date': date, 'intention': text.trim()},
      SetOptions(merge: true),
    );
  }

  // ── Sauvegarde « Coffre » (export/import — lib/utils/backup.dart) ──────────

  /// Dump brut d'une collection (export) : data() tel quel, Timestamps inclus
  /// (convertis en ISO côté backup.dart). Jamais utilisé pour api_tokens.
  Future<List<Map<String, dynamic>>> dumpCollection(String col) async {
    if (uid == null) return [];
    try {
      final snap = await _col(col).get();
      // L'id du doc est gardé quand les données ne le portent pas (élan,
      // sessions de guérilla…) : sans lui la restauration sauterait le doc.
      return snap.docs.map((d) {
        final m = Map<String, dynamic>.from(d.data() as Map);
        if (!m.containsKey('id') && !m.containsKey('date')) m['id'] = d.id;
        return m;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Doc meta brut (customContexts…) pour l'export.
  Future<Map<String, dynamic>> fetchMetaDocRaw() async {
    if (uid == null) return {};
    try {
      final s = await _meta().get();
      return s.exists ? Map<String, dynamic>.from(s.data() as Map) : {};
    } catch (_) {
      return {};
    }
  }

  /// Réécrit des champs du doc meta (restauration du Coffre, `kBackupMetaKeys`).
  Future<void> restoreMetaFields(Map<String, dynamic> fields) async {
    if (uid == null || fields.isEmpty) return;
    await _meta().set(fields, SetOptions(merge: true));
  }

  /// IDs existants d'une collection — restauration en mode Fusionner
  /// (un doc déjà présent n'est pas réécrit : le courant gagne).
  Future<Set<String>> collectionIds(String col) async {
    if (uid == null) return {};
    try {
      final snap = await _col(col).get();
      return snap.docs.map((d) => d.id).toSet();
    } catch (_) {
      return {};
    }
  }

  /// Écrit un doc brut d'une collection (restauration).
  Future<void> writeCollectionDoc(
      String col, String id, Map<String, dynamic> data) async {
    if (uid == null) return;
    await _col(col).doc(id).set(data);
  }

  /// Modèles d'intervention (`data/meta.interventionTemplates`), le défaut en tête.
  Future<List<InterventionTemplate>> fetchInterventionTemplates() async {
    if (uid == null) return parseInterventionTemplates(null);
    try {
      final snap = await _meta().get();
      final data = snap.data() as Map<String, dynamic>?;
      return parseInterventionTemplates(data?['interventionTemplates']);
    } catch (_) {
      return parseInterventionTemplates(null);
    }
  }

  /// Programmation automatique (`data/meta.autoPlan`) : lu chaque matin par
  /// la routine Claude via plan_day / get_user_context ; false = mode manuel.
  Stream<bool> streamAutoPlan() {
    if (uid == null) return Stream.value(false);
    return _meta().snapshots().map((snap) {
      final data = snap.data() as Map<String, dynamic>?;
      return data?['autoPlan'] == true;
    });
  }

  /// Heure de bascule de la journée vécue des routines (`data/meta.dayStartMin`).
  Stream<int> streamDayStartMin() {
    if (uid == null) return Stream.value(kDefaultDayStartMin);
    return _meta().snapshots().map((snap) {
      final data = snap.data() as Map<String, dynamic>?;
      return parseDayStartMin(data?['dayStartMin']);
    });
  }

  /// Veille d'un domaine (modes et coups, lot 0) : `data/meta.restDomains
  /// {domainId: "YYYY-MM-DD"}` ; `untilYmd` null = lever la veille.
  /// Routines acquises (`data/meta.acquired`, `acquireAsked`, `utils/acquired.dart`).
  Future<void> setAcquired(Map<String, dynamic> acquired, List<String> asked) async {
    // mergeFields : la map est REMPLACÉE (une routine remise en active disparaît vraiment).
    await _meta().set({'acquired': acquired, 'acquireAsked': asked}, SetOptions(mergeFields: ['acquired', 'acquireAsked']));
  }

  /// Saisons (`data/meta.seasons`, `utils/seasons.dart`).
  Future<void> setSeasons(List<Map<String, dynamic>> seasons) async {
    await _meta().set({'seasons': seasons}, SetOptions(merge: true));
  }

  /// Historique des veilles (`data/meta.restPeriods`, `utils/rest_periods.dart`).
  Future<void> setRestPeriods(List<Map<String, dynamic>> periods) async {
    await _meta().set({'restPeriods': periods}, SetOptions(merge: true));
  }

  /// Gels d'activité / routine (`data/meta.freezes`, `utils/rest_periods.dart`).
  /// Finances (`data/meta.finances`, 2026-11-02) : écriture ciblée d'un
  /// morceau (une dépense, un fixe passé, un solde) ; `null` = le retirer.
  /// Un ticket de caisse conservé (`finances.receipts`, 2026-11-03).
  Future<void> setFinanceReceipt(String id, Map<String, dynamic>? json) async {
    if (uid == null) return;
    await _meta().set({
      'finances': {
        'receipts': {id: json ?? FieldValue.delete()}
      }
    }, SetOptions(merge: true));
  }

  Future<void> setFinanceExpense(String id, Map<String, dynamic>? json) async {
    if (uid == null) return;
    await _meta().set({
      'finances': {
        'expenses': {id: json ?? FieldValue.delete()}
      }
    }, SetOptions(merge: true));
  }

  Future<void> setFinancePaid(String month, String recurringId, Map<String, dynamic>? json) async {
    if (uid == null) return;
    await _meta().set({
      'finances': {
        'months': {
          month: {
            'paid': {recurringId: json ?? FieldValue.delete()}
          }
        }
      }
    }, SetOptions(merge: true));
  }

  Future<void> setFinanceCheck(String ymd, int? balance, {int? at}) async {
    if (uid == null) return;
    await _meta().set({
      'finances': {
        'checks': {ymd: balance ?? FieldValue.delete()},
        'checksAt': {ymd: balance == null || at == null ? FieldValue.delete() : at},
      }
    }, SetOptions(merge: true));
  }

  Future<void> setFinanceIncome(String id, Map<String, dynamic>? json) async {
    if (uid == null) return;
    await _meta().set({
      'finances': {
        'incomes': {id: json ?? FieldValue.delete()}
      }
    }, SetOptions(merge: true));
  }

  /// Courses générales (`data/meta.groceries`, 2026-11-02) : une ligne
  /// (`null` = la retirer), des mots retenus, la liste des endroits.
  Future<void> setGroceryItem(String id, Map<String, dynamic>? json) async {
    if (uid == null) return;
    await _meta().set({
      'groceries': {
        'items': {id: json ?? FieldValue.delete()}
      }
    }, SetOptions(merge: true));
  }

  Future<void> setGroceryMemory(Map<String, Map<String, dynamic>> memory) async {
    if (uid == null || memory.isEmpty) return;
    await _meta().set({
      'groceries': {'memory': memory}
    }, SetOptions(merge: true));
  }

  Future<void> setGroceryBought(String monday, List<String> keys) async {
    if (uid == null) return;
    await _meta().set({
      'groceries': {
        'bought': {monday: keys}
      }
    }, SetOptions(merge: true));
  }

  /// Mes placards (`data/meta.groceries.pantry`, 2026-11-03) : un produit (`null` = le retirer).
  Future<void> setPantryItems(Map<String, Map<String, dynamic>?> items) async {
    if (uid == null || items.isEmpty) return;
    await _meta().set({
      'groceries': {
        'pantry': {for (final e in items.entries) e.key: e.value ?? FieldValue.delete()}
      }
    }, SetOptions(merge: true));
  }

  /// Repas en 3 familles : la famille retenue d'un mot (null = retirée).
  Future<void> setFoodFamily(String key, String? families) async {
    if (uid == null || key.isEmpty) return;
    await _meta().set({
      'groceries': {
        'families': {key: families ?? FieldValue.delete()}
      }
    }, SetOptions(merge: true));
  }

  /// Champs entiers des courses (rayons, et ce qu'un renommage de rayon touche).
  Future<void> setGroceriesFields(Map<String, dynamic> fields) async {
    if (uid == null || fields.isEmpty) return;
    await _meta().set({'groceries': fields}, SetOptions(merge: true));
  }

  Future<void> setGroceryStores(List<String> stores) async {
    if (uid == null) return;
    await _meta().set({
      'groceries': {'stores': stores}
    }, SetOptions(merge: true));
  }

  /// Champs entiers (`envelopes`, `recurring`, `nothing`).
  Future<void> setFinanceFields(Map<String, dynamic> fields) async {
    if (uid == null) return;
    await _meta().set({'finances': fields}, SetOptions(merge: true));
  }

  /// Quelques champs simples du doc meta (fusion).
  /// Remplace un champ de meta en entier (`setMetaFields` fusionne les maps imbriquées).
  Future<void> replaceMetaField(String key, Object value) async {
    if (uid == null) return;
    try {
      await _meta().update({key: value});
    } on FirebaseException {
      await _meta().set({key: value}, SetOptions(merge: true));
    }
  }

  Future<void> setMetaFields(Map<String, dynamic> fields) async {
    if (uid == null) return;
    await _meta().set(fields, SetOptions(merge: true));
  }

  Future<void> setFreezes(List<Map<String, dynamic>> periods) async {
    await _meta().set({'freezes': periods}, SetOptions(merge: true));
  }

  Future<void> setRestDomain(String domainId, String? untilYmd) async {
    if (uid == null) return;
    await _meta().set({
      'restDomains': {domainId: untilYmd ?? FieldValue.delete()},
    }, SetOptions(merge: true));
  }

  /// Fenêtre de budget des minimums de domaine : 7 (défaut) ou 14 jours.
  Future<void> setBudgetWindowDays(int days) async {
    if (uid == null) return;
    await _meta().set({'budgetWindowDays': days == 14 ? 14 : 7}, SetOptions(merge: true));
  }

  Future<void> setDayStartMin(int min) async {
    if (uid == null) return;
    await _meta().set({'dayStartMin': parseDayStartMin(min)}, SetOptions(merge: true));
  }

  /// Bornes des moments (`data/meta.momentWindows`) ; {} = retour aux défauts.
  Future<void> saveMomentWindows(Map<String, (int, int)> windows) async {
    if (uid == null) return;
    await _meta().set({'momentWindows': momentWindowsToJson(windows)}, SetOptions(merge: true));
  }

  /// Instantané du deck de badges (`data/badges`, lot B 2026-10) : le serveur
  /// (list_badges, hunt_badge, get_user_context) le lit au lieu de recalculer.
  Future<void> saveBadgeSnapshot(Map<String, dynamic> snapshot) async {
    if (uid == null) return;
    await _db.doc('users/$uid/data/badges').set(snapshot);
  }

  /// Chasses aux badges (`data/meta.badgeHunts`, lot A 2026-10).
  Future<void> setBadgeHunts(List<Map<String, dynamic>> hunts) async {
    if (uid == null) return;
    await _meta().set({'badgeHunts': hunts}, SetOptions(merge: true));
  }

  /// Rallumages de séries par les braises (`data/meta.emberSpends`, 2026-10-30).
  Future<void> setEmberSpends(List<Map<String, dynamic>> spends) async {
    if (uid == null) return;
    await _meta().set({'emberSpends': spends}, SetOptions(merge: true));
  }

  /// Parole d'un jour (`data/meta.paroles.<ymd>`, Parole tenue 2026-10-31) :
  /// fusion par jour, les autres jours ne bougent pas.
  /// « Mes activités de sport » (`data/meta.sportPick {add, remove}`).
  /// Menu de la semaine (`data/meta.meals.plans.<lundi>.<ymd|moment>`) :
  /// un repas posé, ou retiré (null).
  Future<void> setMealSlot(String monday, String key, Map<String, dynamic>? meal) async {
    if (uid == null) return;
    await _meta().set({
      'meals': {
        'plans': {
          monday: {key: meal ?? FieldValue.delete()}
        }
      }
    }, SetOptions(merge: true));
  }

  /// Liste de courses de la semaine : lignes cochées et ajouts à la main.
  Future<void> setShopping(String monday, {List<String>? checked, List<Map<String, dynamic>>? extra}) async {
    if (uid == null) return;
    await _meta().set({
      'meals': {
        'shopping': {
          monday: {
            if (checked != null) 'checked': checked,
            if (extra != null) 'extra': extra,
          }
        }
      }
    }, SetOptions(merge: true));
  }

  Future<void> setSportPick(Map<String, dynamic> pick) async {
    if (uid == null) return;
    await _meta().set({'sportPick': pick}, SetOptions(merge: true));
  }

  /// Revue du dimanche (`data/meta.weekReviews.<lundi>`, fusion par semaine).
  Future<void> setWeekReview(String monday, Map<String, dynamic> review) async {
    if (uid == null) return;
    await _meta().set({'weekReviews': {monday: review}}, SetOptions(merge: true));
  }

  Future<void> setParoleDay(String ymd, Map<String, dynamic> day) async {
    if (uid == null) return;
    await _meta().set({'paroles': {ymd: day}}, SetOptions(merge: true));
  }

  /// Réglage « Élan : demander à chaque moment » (`data/meta.elanPromptsAll`).
  Future<void> setElanPromptsAll(bool enabled) async {
    if (uid == null) return;
    await _meta().set({'elanPromptsAll': enabled}, SetOptions(merge: true));
  }

  Future<void> setAutoPlan(bool enabled) async {
    if (uid == null) return;
    await _meta().set(
      {'autoPlan': enabled, 'autoPlanUpdatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
  }

  /// Journée active (`data/meta.dayWindow`), défaut 8 h → 22 h.
  Future<DayWindow> fetchDayWindow() async {
    if (uid == null) return kDefaultDayWindow;
    try {
      final snap = await _meta().get();
      final data = snap.data() as Map<String, dynamic>?;
      return parseDayWindow(data?['dayWindow']);
    } catch (_) {
      return kDefaultDayWindow;
    }
  }

  Future<void> saveDayWindow(DayWindow w) async {
    if (uid == null) return;
    await _meta().set({'dayWindow': w.toJson()}, SetOptions(merge: true));
  }

  /// Restaure les contextes GTD personnalisés depuis une sauvegarde.
  /// Fusion = union avec l'existant ; remplacement = liste du fichier.
  Future<void> restoreCustomContexts(List<String> contexts,
      {required bool replace}) async {
    if (uid == null) return;
    if (replace) {
      await _meta().set({'customContexts': contexts}, SetOptions(merge: true));
    } else {
      await _meta().set({
        'customContexts': FieldValue.arrayUnion(contexts),
      }, SetOptions(merge: true));
    }
  }

  Future<void> addCustomContext(String context) async {
    if (uid == null) return;
    final c = context.trim();
    if (c.isEmpty) return;
    final normalized = c.startsWith('@') ? c : '@$c';
    await _meta().set({
      'customContexts': FieldValue.arrayUnion([normalized]),
    }, SetOptions(merge: true));
  }

  /// Retire un contexte personnalisé (les défauts ne sont pas supprimables —
  /// les actions qui portaient ce contexte le gardent, simple tag orphelin).
  Future<void> removeCustomContext(String context) async {
    if (uid == null) return;
    await _meta().set({
      'customContexts': FieldValue.arrayRemove([context]),
    }, SetOptions(merge: true));
  }

  /// Renomme un contexte personnalisé dans la liste meta. La propagation aux
  /// actions qui le portent est faite par l'appelant (qui a l'état chargé).
  Future<void> renameCustomContext(String from, String to) async {
    if (uid == null) return;
    final snap = await _meta().get();
    final data = snap.data() as Map<String, dynamic>?;
    final customs = ((data?['customContexts'] as List?)?.cast<String>() ?? [])
        .map((c) => c == from ? to : c)
        .toSet()
        .toList();
    await _meta().set({'customContexts': customs}, SetOptions(merge: true));
  }

  /// Sessions des [days] derniers jours (web : progression des objectifs).
  Future<List<Session>> fetchRecentSessions(int days) async {
    if (uid == null) return [];
    try {
      final since =
          DateTime.now().subtract(Duration(days: days)).toIso8601String();
      final snap = await _col('sessions')
          .where('startAt', isGreaterThanOrEqualTo: since)
          .get();
      return snap.docs
          .map((d) => Session.from(d.data() as Map))
          .where((s) => !s.deleted)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Hits de routine des [days] derniers jours (web : progression objectifs).
  Future<List<HabitHit>> fetchRecentHabitHits(int days) async {
    if (uid == null) return [];
    try {
      // ⚠️ ts est stocké en CHAÎNE ISO (HabitHit.toJson) : la comparaison
      // Timestamp ne matchait RIEN → « Ma semaine » web à 0 % partout.
      final since = DateTime.now()
          .subtract(Duration(days: days))
          .toIso8601String();
      final snap = await _col('habitHits')
          .where('ts', isGreaterThanOrEqualTo: since)
          .get();
      return snap.docs.map((d) => HabitHit.from(d.data() as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> hardDelete(String collection, String docId) async {
    if (uid == null) return;
    await _col(collection).doc(docId).delete();
  }

  Future<void> restoreDeleted(String collection, String docId) async {
    if (uid == null) return;
    await _col(collection).doc(docId).update({'deleted': false});
  }

  Future<void> archiveItem(String collection, String docId) async {
    if (uid == null) return;
    await _col(collection).doc(docId).update({'deleted': true});
  }

  // ── Captures (idées rapides) ──────────────────────────────────────────────

  Future<void> saveOrionQueueItem({
    required String instruction,
    String? context,
  }) async {
    if (uid == null) return;
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    await _col('orion_queue').doc(id).set({
      'id': id,
      'instruction': instruction,
      'context': context,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Messages envoyés par le coach (2026-12-22), sans tri ni filtre : `utils/coach_messages.dart`.
  Stream<List<CoachMessage>> streamCoachMessages() {
    if (uid == null) return const Stream.empty();
    DateTime? at(Object? v) => v is Timestamp ? v.toDate() : null;
    return _col('assistant_messages').where('sender', isEqualTo: 'coach').snapshots().map((snap) => [
          for (final d in snap.docs)
            if (d.data() case final Map m)
              CoachMessage(
                id: d.id,
                text: (m['text'] ?? '') as String,
                coachName: (m['characterName'] ?? 'Ton coach') as String,
                targetDate: (m['targetDate'] ?? '') as String,
                createdAt: at(m['createdAt']),
                readAt: at(m['readAt']),
              ),
        ]);
  }

  Future<void> markCoachMessageRead(String id) async {
    if (uid == null) return;
    await _col('assistant_messages').doc(id).update({'readAt': Timestamp.now()});
  }

  Stream<List<CaptureItem>> streamCaptures() {
    if (uid == null) return const Stream.empty();
    return _col('captures')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => CaptureItem.from(d.data() as Map)).toList());
  }

  Future<void> saveCaptureItem(CaptureItem item) async {
    if (uid == null) return;
    await _col('captures').doc(item.id).set(item.toJson());
  }

  Future<void> updateCaptureItem(String id, Map<String, dynamic> data) async {
    if (uid == null) return;
    await _col('captures').doc(id).update(data);
  }

  Future<void> deleteCaptureItem(String id) async {
    if (uid == null) return;
    await _col('captures').doc(id).delete();
  }

  // ── Programme horaire journalier ────────────────────────────────────────────

  /// Stream temps réel du programme du jour (null si aucun programme généré).
  Stream<DailySchedule?> streamDailySchedule(String date) {
    if (uid == null) return const Stream.empty();
    return _db.doc('users/$uid/daily_schedules/$date').snapshots().map(
          (snap) => snap.exists
              ? DailySchedule.from(snap.data() as Map)
              : null,
        );
  }

  Future<void> saveDailySchedule(DailySchedule schedule) async {
    if (uid == null) return;
    await _db
        .doc('users/$uid/daily_schedules/${schedule.date}')
        .set(schedule.toJson());
  }

  /// Lecture one-shot du programme d'un jour (check-in : historique 7 jours).
  Future<DailySchedule?> fetchDailySchedule(String date) async {
    if (uid == null) return null;
    final snap = await _db.doc('users/$uid/daily_schedules/$date').get();
    return snap.exists ? DailySchedule.from(snap.data() as Map) : null;
  }

  // ── Cache de la proposition de planification ─────────────────────────────
  // L'ouverture répétée de l'écran de planification doit coûter 0 appel LLM :
  // le brouillon est persisté par date cible sur le doc du jour et réutilisé
  // tant qu'il est frais et que le programme source n'a pas changé. schedule_day
  // et la validation remplacent le doc → le cache s'invalide naturellement.

  Future<Map<String, dynamic>?> fetchProposalDraft(String date) async {
    if (uid == null) return null;
    final snap = await _db.doc('users/$uid/daily_schedules/$date').get();
    if (!snap.exists) return null;
    final raw = (snap.data() as Map)['proposalDraft'];
    return raw is Map ? Map<String, dynamic>.from(raw) : null;
  }

  Future<void> saveProposalDraft(String date, Map<String, dynamic> draft) async {
    if (uid == null) return;
    await _db
        .doc('users/$uid/daily_schedules/$date')
        .set({'date': date, 'proposalDraft': draft}, SetOptions(merge: true));
  }

  /// Annule un bloc (« pas disponible ») ou le rétablit, en une écriture :
  /// annulé = `skipped` + skipReason [kSkipUnavailable], sans report ni
  /// déplacement ; rétabli = de nouveau à faire, cause effacée.
  Future<void> setBlockCancelled(String date, String blockId, bool cancelled) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    final i = blocks.indexWhere((b) => b['id'] == blockId);
    if (i == -1) return;
    blocks[i]['status'] = cancelled ? 'skipped' : 'pending';
    blocks[i]['skipReason'] = cancelled ? kSkipUnavailable : null;
    await ref.update({'blocks': blocks});
  }

  /// Lâche un bloc (« j'aurais pu, je choisis de ne pas le faire ») ou le
  /// rétablit : lâché = `skipped` + skipReason [kSkipLetGo] (compte comme non
  /// fait) ; rétabli = de nouveau à faire.
  Future<void> setBlockLetGo(String date, String blockId, bool letGo) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)?.map((b) => Map<String, dynamic>.from(b as Map)).toList() ?? [];
    final i = blocks.indexWhere((b) => b['id'] == blockId);
    if (i == -1) return;
    blocks[i]['status'] = letGo ? 'skipped' : 'pending';
    blocks[i]['skipReason'] = letGo ? kSkipLetGo : null;
    if (letGo) blocks[i]['letGoAt'] = DateTime.now().toIso8601String();
    await ref.update({'blocks': blocks});
  }

  /// Écrit le « pourquoi » d'un engagement rompu sur son bloc (check-in étape
  /// 2 ; renégociation). [reportReason] = raison donnée au moment du report
  /// (« pas sur place »…) — skipReason « reporte » garde son sens serveur.
  Future<void> updateBlockSkipReason(
      String date, String blockId, String reason,
      {String? reportReason}) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    for (final b in blocks) {
      if (b['id'] == blockId) {
        b['skipReason'] = reason;
        if (reportReason != null) b['reportReason'] = reportReason;
        break;
      }
    }
    await ref.update({'blocks': blocks});
  }

  /// Renégociation tactique (12a) : repose le bloc à une autre heure / durée
  /// sans toucher au reste du programme.
  Future<void> updateScheduleBlockTime(String date, String blockId,
      {String? startTime, int? durationMin}) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    for (final b in blocks) {
      if (b['id'] == blockId) {
        if (startTime != null) b['startTime'] = startTime;
        if (durationMin != null) b['durationMin'] = durationMin;
        // Rendez-vous d'agenda retouché ici : l'app fait foi jusqu'à ce que Google ait suivi.
        if (b['gcalEventId'] != null) b['gcalDirty'] = true;
        break;
      }
    }
    await ref.update({'blocks': blocks});
  }

  /// Blocs à glisser : pose les nouvelles heures ([times] : id → début, durée) et, au besoin, un bloc de plus, en
  /// UNE écriture ; crée le doc du jour s'il n'existe pas.
  Future<void> placeScheduleBlocks(String date, Map<String, (String, int)> times, {ScheduleBlock? add}) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) {
      if (add != null) await ref.set(DailySchedule(date: date, generatedBy: 'user', blocks: [add]).toJson());
      return;
    }
    final blocks = ((snap.data() as Map)['blocks'] as List?)?.map((b) => Map<String, dynamic>.from(b as Map)).toList() ?? [];
    for (final b in blocks) {
      final t = times[b['id']];
      if (t == null) continue;
      b['startTime'] = t.$1;
      b['durationMin'] = t.$2;
      if (b['gcalEventId'] != null) b['gcalDirty'] = true;
    }
    if (add != null) blocks.add(add.toJson());
    await ref.update({'blocks': blocks});
  }

  /// Rappels d'un bloc-défi recalés après déplacement — n'écrit que la liste.
  Future<void> updateBlockReminders(
      String date, String blockId, List<String> reminders) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    for (final b in blocks) {
      if (b['id'] == blockId) {
        b['reminders'] = reminders;
        break;
      }
    }
    await ref.update({'blocks': blocks});
  }

  /// Renommage d'un bloc (timeline) — n'écrit que le titre.
  Future<void> updateBlockTitle(
      String date, String blockId, String title) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    for (final b in blocks) {
      if (b['id'] == blockId) {
        b['title'] = title;
        if (b['gcalEventId'] != null) b['gcalDirty'] = true;
        break;
      }
    }
    await ref.update({'blocks': blocks});
  }

  /// Disponibilité déclarée : « pas dispo avant [until] » — le coach suit le
  /// flow jusqu'à cette heure. null = « je suis dispo » (efface la fenêtre).
  Future<void> setUnavailability(String date, DateTime? until,
      {String? reason}) async {
    if (uid == null) return;
    await _db.doc('users/$uid/daily_schedules/$date').set({
      'date': date,
      'unavailableUntil': until?.toIso8601String(),
      'unavailableReason': until == null ? null : reason,
    }, SetOptions(merge: true));
  }

  /// État déclaré (24a) : « À fond / Correct / À plat » — un fait posé en
  /// 1 tap, TTL 3 h. N'écrit QUE l'état — la forme de l'onglet suit, les
  /// blocs ne sont jamais touchés. « ↩ Ça va mieux » repasse par ici avec
  /// level "ok" (fait répondu : pas de re-question avant 3 h).
  Future<void> setEnergyState(String date, String level,
      {String? note}) async {
    if (uid == null) return;
    await _db.doc('users/$uid/daily_schedules/$date').set({
      'date': date,
      'energyState': {
        'level': level,
        'at': DateTime.now().toIso8601String(),
        'note': (note ?? '').trim().isEmpty ? null : note!.trim(),
      },
    }, SetOptions(merge: true));
  }

  /// Remotivation (25) : état de la séquence du jour — machine à états écrite
  /// à chaque transition (constat → question → remontée → cap).
  Future<void> setRecoverySequence(String date, RecoverySequence seq) async {
    if (uid == null) return;
    await _db.doc('users/$uid/daily_schedules/$date').set({
      'date': date,
      'recoverySequence': seq.toJson(),
    }, SetOptions(merge: true));
  }

  /// Faits persistants de la remotivation (data/meta, clé `recovery`) :
  /// lastRecoveryAt (jamais rejoué avant 72 h) + la dernière variante de copy
  /// servie par étape (jamais resservie sur deux séquences consécutives).
  Future<Map<String, dynamic>> fetchRecoveryMeta() async {
    if (uid == null) return {};
    final snap = await _meta().get();
    final raw = (snap.data() as Map<String, dynamic>?)?['recovery'];
    return raw is Map ? Map<String, dynamic>.from(raw) : {};
  }

  Future<void> setRecoveryMeta(Map<String, dynamic> patch) async {
    if (uid == null) return;
    await _meta().set({'recovery': patch}, SetOptions(merge: true));
  }

  /// Cause globale d'une journée qui a déraillé (3+ engagements rompus).
  Future<void> setDayReason(String date, String reason) async {
    if (uid == null) return;
    await _db
        .doc('users/$uid/daily_schedules/$date')
        .set({'dayReason': reason}, SetOptions(merge: true));
  }

  /// Met à jour le status d'un bloc (pending → done | skipped) sans recharger le doc entier.
  /// [manual] = geste de l'utilisateur : décocher pose `noAutoWin` (le
  /// passage automatique en « fait » ne recochera plus ce bloc), cocher le
  /// lève. L'automatisme appelle sans [manual].
  Future<void> updateBlockStatus(
      String date, String blockId, String status, {bool manual = false, String? doneBy, DateTime? doneAt}) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    for (final b in blocks) {
      if (b['id'] == blockId) {
        b['status'] = status;
        if (status == 'done') b['doneAt'] = (doneAt ?? DateTime.now()).toIso8601String();
        if (manual && status == 'pending') b['noAutoWin'] = true;
        if (manual && status == 'done') b['noAutoWin'] = false;
        if (manual) b.remove('doneBy');
        if (!manual && doneBy != null && status == 'done') b['doneBy'] = doneBy;
        break;
      }
    }
    await ref.update({'blocks': blocks});
  }

  /// Met à jour la liste des rappels (dates ISO) d'un bloc (read-modify-write).
  Future<void> setChallengeReminders(
      String date, String blockId, List<String> reminders) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    for (final b in blocks) {
      if (b['id'] == blockId) {
        b['reminders'] = reminders;
        break;
      }
    }
    await ref.update({'blocks': blocks});
  }

  /// Ajoute un bloc au programme d'un jour (read-modify-write). Crée le doc
  /// `daily_schedules/{date}` s'il n'existe pas encore. Utilisé pour poser un
  /// défi programmé dans le plan du jour cible.
  /// Report EFFECTIF au lendemain : copie le bloc dans le doc de demain
  /// (statut pending, même heure — ajustable là-bas), en plus de l'annotation
  /// `skipReason:'reporte'` posée sur l'original. Idempotent : pas de double
  /// copie si le bloc source a déjà été reporté (carriedFromDate + id source).
  /// Annule un report au lendemain : la copie posée demain repasse
  /// « supprimée » (tombstone) et l'original redevient à faire, sans cause.
  Future<void> undoReportToTomorrow(String fromDate, String blockId) async {
    if (uid == null) return;
    final from = DateTime.tryParse(fromDate);
    if (from == null) return;
    final t = from.add(const Duration(days: 1));
    final tomorrow =
        '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
    final marker = '$fromDate:$blockId';
    for (final entry in [
      (date: tomorrow, test: (Map b) => b['carriedFromDate'] == marker, patch: {'status': 'deleted'}),
      (date: fromDate, test: (Map b) => b['id'] == blockId, patch: {'status': 'pending', 'skipReason': null}),
    ]) {
      final ref = _db.doc('users/$uid/daily_schedules/${entry.date}');
      final snap = await ref.get();
      if (!snap.exists) continue;
      final blocks = ((snap.data() as Map)['blocks'] as List? ?? const [])
          .map((x) => Map<String, dynamic>.from(x as Map))
          .toList();
      var changed = false;
      for (final b in blocks) {
        if (entry.test(b)) {
          b.addAll(entry.patch);
          changed = true;
        }
      }
      if (changed) await ref.update({'blocks': blocks});
    }
  }

  /// Copie [b] au lendemain sur un créneau libre (`carrySlot`) ; retourne
  /// l'heure retenue et s'il chevauche malgré tout (journée pleine). Null si
  /// rien n'a été posé (déjà reporté, hors session).
  Future<({String startTime, bool conflict})?> reportBlockToTomorrow(
      String fromDate, ScheduleBlock b) async {
    if (uid == null) return null;
    final from = DateTime.tryParse(fromDate);
    if (from == null) return null;
    final t = from.add(const Duration(days: 1));
    final tomorrow =
        '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

    final ref = _db.doc('users/$uid/daily_schedules/$tomorrow');
    final snap = await ref.get();
    final existing = snap.exists
        ? ((snap.data() as Map)['blocks'] as List?)
                ?.map((x) => Map<String, dynamic>.from(x as Map))
                .toList() ??
            <Map<String, dynamic>>[]
        : <Map<String, dynamic>>[];

    // Déjà reporté ? (même bloc source, repérable par id — la copie garde
    // l'id d'origine dans carriedFromDate + un id neuf à elle.)
    final marker = '$fromDate:${b.id}';
    if (existing.any((x) => x['carriedFromDate'] == marker)) return null;

    final slot = carrySlot(
      existing.map(ScheduleBlock.from).toList(),
      blockStartMin(b),
      b.durationMin,
      window: await fetchDayWindow(),
    );
    final copy = ScheduleBlock(
      startTime: minToClock(slot.start),
      durationMin: b.durationMin,
      title: b.title,
      category: b.category,
      projectId: b.projectId,
      taskId: b.taskId,
      activityId: b.activityId,
      actionId: b.actionId,
      challenge: b.challenge,
      kind: b.kind == 'normal' ? 'normal' : b.kind,
      domainId: b.domainId,
      sessionTemplateId: b.sessionTemplateId,
      carriedFromDate: marker,
    );

    if (!snap.exists) {
      await ref.set(DailySchedule(
        date: tomorrow,
        generatedBy: 'user',
        blocks: [copy],
      ).toJson());
    } else {
      existing.add(copy.toJson());
      await ref.update({'blocks': existing});
    }
    return (startTime: copy.startTime, conflict: slot.conflict);
  }

  /// Remplace un bloc par son id (ou l'ajoute s'il est absent) en ne
  /// réécrivant que `blocks` — les autres champs du doc (dayReason, plannedAt,
  /// dayMode…) restent intacts. Crée le doc si le jour n'a pas de programme.
  Future<void> upsertScheduleBlock(String date, ScheduleBlock block, {bool rememberMirror = true}) async {
    if (uid == null) return;
    // Miroir d'agenda rattaché à une activité (sans tâche) : on retient
    // « titre → activité » pour les prochaines occurrences (2026-10). Pas pour
    // une revendication automatique (`rememberMirror: false`) : elle ne vaut
    // que pour cette occurrence.
    if (rememberMirror && block.gcalEventId != null && block.activityId != null && block.taskId == null) {
      unawaited(_meta().set({
        'mirrorActivities': {mirrorKey(block.title): block.activityId},
      }, SetOptions(merge: true)).catchError((_) {}));
    }
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set(DailySchedule(
        date: date,
        generatedBy: 'user',
        blocks: [block],
      ).toJson());
      return;
    }
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    final idx = blocks.indexWhere((b) => b['id'] == block.id);
    if (idx == -1) {
      blocks.add(block.toJson());
    } else {
      // Fusion : les clés que le modèle Dart ne porte pas (ex. `subtitle`
      // des miroirs Google Agenda) survivent à la réécriture.
      blocks[idx] = {...blocks[idx], ...block.toJson()};
      // `timeBlock` n'est écrit que posé : retiré du bloc (mode enlevé dans
      // « Modifier le bloc »), il ne doit pas survivre à la fusion.
      if (block.timeBlock == null) blocks[idx].remove('timeBlock');
      if (block.extraTargets.isEmpty) blocks[idx].remove('extraTargets');
    }
    await ref.update({'blocks': blocks});
  }

  /// Oublie la mémoire « titre de rendez-vous → activité » d'un titre (annuler
  /// une association posée par erreur).
  Future<void> forgetMirrorActivity(String title) async {
    if (uid == null) return;
    await _meta().set({
      'mirrorActivities': {mirrorKey(title): FieldValue.delete()},
    }, SetOptions(merge: true));
  }

  Future<void> addScheduleBlock(String date, ScheduleBlock block) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set(DailySchedule(
        date: date,
        generatedBy: 'user',
        blocks: [block],
      ).toJson());
      return;
    }
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .toList() ??
        [];
    blocks.add(block.toJson());
    await ref.update({'blocks': blocks});
  }

  /// Retire du programme d'un jour les blocs liés à une tâche de projet
  /// (utilisé quand on retire l'étoile « priorité du jour » d'une tâche).
  Future<void> removeTaskScheduleBlocks(
      String date, String projectId, String taskId) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .where((b) =>
                !(b['projectId'] == projectId && b['taskId'] == taskId))
            .toList() ??
        [];
    await ref.update({'blocks': blocks});
  }

  /// Retire du programme d'un jour les blocs (NON-défi) liés à une activité —
  /// utilisé quand on retire l'étoile « planifier aujourd'hui » d'une routine.
  /// Les défis 🔥 programmés pour la même activité sont préservés.
  Future<void> removeActivityScheduleBlocks(
      String date, String activityId) async {
    if (uid == null) return;
    final ref = _db.doc('users/$uid/daily_schedules/$date');
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data() as Map;
    final blocks = (data['blocks'] as List?)
            ?.map((b) => Map<String, dynamic>.from(b as Map))
            .where((b) =>
                !(b['activityId'] == activityId && b['challenge'] != true))
            .toList() ??
        [];
    await ref.update({'blocks': blocks});
  }

  /// Renvoie les `activityId` ayant un défi (challenge) encore en attente,
  /// programmé aujourd'hui ou dans le futur — pour que « Challenge me » ne
  /// re-propose pas une activité déjà planifiée. Doc id = date (YYYY-MM-DD),
  /// comparaison lexicographique = chronologique.
  Future<Set<String>> fetchScheduledChallengeActivityIds() async {
    if (uid == null) return {};
    final now = DateTime.now();
    final todayYmd =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final ids = <String>{};
    try {
      final snap = await _col('daily_schedules')
          .where(FieldPath.documentId, isGreaterThanOrEqualTo: todayYmd)
          .get();
      for (final doc in snap.docs) {
        final sched = DailySchedule.from(doc.data() as Map);
        for (final b in sched.blocks) {
          if (b.challenge &&
              b.status == 'pending' &&
              (b.activityId ?? '').isNotEmpty) {
            ids.add(b.activityId!);
          }
        }
      }
    } catch (_) {
      // pas de programme / index manquant → aucune exclusion
    }
    return ids;
  }

  /// Programmes journaliers de [fromYmd] à [toYmd] inclus (une requête sur
  /// l'id de document), blocs supprimés exclus. Gantt : points des blocs.
  Future<List<DailySchedule>> fetchDailySchedulesRange(String fromYmd, String toYmd) async {
    if (uid == null) return [];
    try {
      final snap = await _col('daily_schedules')
          .where(FieldPath.documentId, isGreaterThanOrEqualTo: fromYmd)
          .where(FieldPath.documentId, isLessThanOrEqualTo: toYmd)
          .get();
      return [
        for (final doc in snap.docs)
          DailySchedule.from(doc.data() as Map)
            ..blocks.removeWhere((b) => b.status == 'deleted'),
      ];
    } catch (_) {
      return [];
    }
  }

  /// Renvoie les `taskId` (Gantt) portés par un bloc encore en attente,
  /// aujourd'hui ou dans le futur — l'étape est déjà PROGRAMMÉE à un moment
  /// choisi par le user : la carte coach ne re-propose pas la tâche.
  Future<Set<String>> fetchScheduledTaskIds() async {
    if (uid == null) return {};
    final now = DateTime.now();
    final todayYmd =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final ids = <String>{};
    try {
      final snap = await _col('daily_schedules')
          .where(FieldPath.documentId, isGreaterThanOrEqualTo: todayYmd)
          .get();
      for (final doc in snap.docs) {
        final sched = DailySchedule.from(doc.data() as Map);
        for (final b in sched.blocks) {
          if (b.status == 'pending' && (b.taskId ?? '').isNotEmpty) {
            ids.add(b.taskId!);
          }
        }
      }
    } catch (_) {
      // pas de programme → aucune exclusion
    }
    return ids;
  }

  /// `activityId` de tout bloc encore en attente planifié d'aujourd'hui à
  /// aujourd'hui+`days`-1 inclus (tout type de bloc, pas seulement les défis).
  /// Sert à ne pas re-proposer dans le donjon une routine déjà programmée.
  Future<Set<String>> fetchPlannedActivityIds({int days = 30}) async {
    if (uid == null) return {};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String ymd(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final start = ymd(today);
    final end = ymd(today.add(Duration(days: days - 1)));
    final ids = <String>{};
    try {
      final snap = await _col('daily_schedules')
          .where(FieldPath.documentId, isGreaterThanOrEqualTo: start)
          .where(FieldPath.documentId, isLessThanOrEqualTo: end)
          .get();
      for (final doc in snap.docs) {
        final sched = DailySchedule.from(doc.data() as Map);
        for (final b in sched.blocks) {
          if (b.status == 'pending' && (b.activityId ?? '').isNotEmpty) {
            ids.add(b.activityId!);
          }
        }
      }
    } catch (_) {
      // index manquant / aucun programme → aucune exclusion
    }
    return ids;
  }

  /// Liste les défis programmés encore en attente (aujourd'hui/futur), triés par
  /// date puis heure. Pour l'écran « défis en cours » (bouton ⚡ de l'app bar).
  Future<List<({String date, ScheduleBlock block})>>
      fetchScheduledChallenges() async {
    if (uid == null) return [];
    final now = DateTime.now();
    final todayYmd =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final out = <({String date, ScheduleBlock block})>[];
    try {
      final snap = await _col('daily_schedules')
          .where(FieldPath.documentId, isGreaterThanOrEqualTo: todayYmd)
          .get();
      for (final doc in snap.docs) {
        final sched = DailySchedule.from(doc.data() as Map);
        for (final b in sched.blocks) {
          if (b.challenge && b.status == 'pending') {
            out.add((date: sched.date, block: b));
          }
        }
      }
    } catch (_) {
      // index manquant / aucun programme → liste vide
    }
    out.sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : a.block.startTime.compareTo(b.block.startTime);
    });
    return out;
  }

  // ── Social (Phase 1) : pseudo + classement XP ───────────────────────────────
  static const _claimPseudoUrl =
      'https://claimpseudo-dzos75b65q-uc.a.run.app';

  /// Réserve/définit un pseudo + opt-in classement. Retourne null si OK, sinon
  /// un message d'erreur (pseudo pris, invalide…).
  Future<String?> claimPseudo(String pseudo, bool optedIn) async {
    final user = _auth.currentUser;
    if (user == null) return 'Non connecté';
    try {
      final idToken = await user.getIdToken();
      final res = await http.post(
        Uri.parse(_claimPseudoUrl),
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'pseudo': pseudo, 'optedIn': optedIn}),
      );
      if (res.statusCode == 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return (body['error'] as String?) ?? 'Erreur (${res.statusCode})';
    } catch (e) {
      return 'Erreur réseau';
    }
  }

  /// Profil public de l'utilisateur courant (pseudo + opt-in), ou null.
  Future<Map<String, dynamic>?> fetchMyProfile() async {
    if (uid == null) return null;
    try {
      final snap = await _db.doc('profiles/$uid').get();
      return snap.exists ? snap.data() as Map<String, dynamic> : null;
    } catch (_) {
      return null;
    }
  }

  /// Entrée de classement de l'utilisateur courant (son propre rang/XP).
  Future<Map<String, dynamic>?> fetchMyLeaderboardEntry() async {
    if (uid == null) return null;
    try {
      final snap = await _db.doc('leaderboard_entries/$uid').get();
      return snap.exists ? snap.data() as Map<String, dynamic> : null;
    } catch (_) {
      return null;
    }
  }

  /// Top 50 du classement pour une période : 'xpTotal' | 'xpWeek' | 'xpMonth'.
  /// Retourne [{uid, pseudo, xp, level}], trié décroissant.
  Future<List<Map<String, dynamic>>> fetchLeaderboard(String field) async {
    try {
      final snap = await _db
          .collection('leaderboard_entries')
          .where('optedIn', isEqualTo: true)
          .orderBy(field, descending: true)
          .limit(50)
          .get();
      final list = snap.docs.map((d) {
        final m = d.data();
        return {
          'uid': d.id,
          'pseudo': m['pseudo'] ?? '—',
          'xp': (m[field] as num?)?.toInt() ?? 0,
          'level': (m['level'] as num?)?.toInt() ?? 1,
          'gold': (m['gold'] as num?)?.toInt() ?? 0,
        };
      }).toList();
      // Départage à XP égale : par or disponible (décroissant).
      list.sort((a, b) {
        final byXp = (b['xp'] as int).compareTo(a['xp'] as int);
        if (byXp != 0) return byXp;
        return (b['gold'] as int).compareTo(a['gold'] as int);
      });
      return list;
    } catch (_) {
      return [];
    }
  }

  // ── Social Phase 2 : bibliothèque de challenges ─────────────────────────────
  static const _submitChallengeUrl =
      'https://submitchallenge-dzos75b65q-uc.a.run.app';
  static const _subscribeChallengeUrl =
      'https://subscribechallenge-dzos75b65q-uc.a.run.app';

  Future<String?> _postAuthed(String url, Map<String, dynamic> body) async {
    final user = _auth.currentUser;
    if (user == null) return 'Non connecté';
    try {
      final idToken = await user.getIdToken();
      final res = await http.post(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );
      if (res.statusCode == 200) return null;
      final m = jsonDecode(res.body) as Map<String, dynamic>;
      return (m['error'] as String?) ?? 'Erreur (${res.statusCode})';
    } catch (_) {
      return 'Erreur réseau';
    }
  }

  /// Soumet un challenge à la bibliothèque (modération super-Orion). null = OK.
  Future<String?> submitChallenge(String title, String description) =>
      _postAuthed(_submitChallengeUrl, {'title': title, 'description': description});

  /// (Dé)abonnement à un challenge de la bibliothèque. null = OK.
  Future<String?> subscribeChallenge(String libraryId, bool subscribe) =>
      _postAuthed(_subscribeChallengeUrl,
          {'libraryId': libraryId, 'subscribe': subscribe});

  /// Challenges approuvés de la bibliothèque (triés par popularité côté client).
  Future<List<Map<String, dynamic>>> fetchChallengeLibrary() async {
    try {
      final snap = await _db
          .collection('challenge_library')
          .where('status', isEqualTo: 'approved')
          .limit(100)
          .get();
      final list = snap.docs.map((d) {
        final m = d.data();
        return {
          'id': d.id,
          'title': m['title'] ?? '',
          'description': m['description'] ?? '',
          'category': m['category'] ?? 'autre',
          'durationMin': (m['suggestedDurationMin'] as num?)?.toInt() ?? 15,
          'xp': (m['xpReward'] as num?)?.toInt() ?? 10,
          'pseudo': m['createdByPseudo'] ?? '',
          'subscribers': (m['subscriberCount'] as num?)?.toInt() ?? 0,
        };
      }).toList()
        ..sort((a, b) =>
            (b['subscribers'] as int).compareTo(a['subscribers'] as int));
      return list;
    } catch (_) {
      return [];
    }
  }

  /// Ids des challenges auxquels l'utilisateur est abonné.
  Future<Set<String>> fetchMySubscriptions() async {
    if (uid == null) return {};
    try {
      final snap = await _col('challenge_subs').get();
      return snap.docs.map((d) => d.id).toSet();
    } catch (_) {
      return {};
    }
  }

  /// Inscrit l'utilisateur au cron ORION (fire-and-forget).
  /// Appelé au démarrage — permet au backend de l'inclure dans runOrionCycle
  /// même sans token MCP.
  void registerOrionSubscription() {
    if (uid == null) return;
    _col('orion_subscription').doc('main').set(
      {
        'enabled': true,
        'platform': kIsWeb
            ? 'web'
            : (Platform.isIOS ? 'ios' : Platform.isAndroid ? 'android' : 'other'),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    ).ignore();
  }

  /// Snapshot productivité du jour → lu par ORION (Cloud Function) pour générer
  /// le « levier du jour » de son brief. Doc singleton, écrit en merge.
  String? _pushedSnapshotJson;

  void pushProductivitySnapshot(Map<String, dynamic> snap) {
    if (uid == null) return;
    _resetPushCacheIfUserChanged();
    // Garde d'empreinte (même principe que _pushMeta) : appelé sur CHAQUE
    // onChange + chaque event du stream projets, et `updatedAt` étant un
    // serverTimestamp, chaque écriture était « nouvelle » — 1 écriture
    // Firestore par tap (constaté : pic d'écritures quotidiennes). Le contenu
    // RÉEL ne change que quelques fois par jour : on n'écrit que là.
    final json = _stableJson(snap);
    if (json == _pushedSnapshotJson) return;
    _pushedSnapshotJson = json;
    _db.doc('users/$uid/data/productivity_today').set(
      {...snap, 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    ).ignore();
  }

  // ── Social « Le Monde » : nuisibles-routines relâchés ─────────────────────
  static const _releaseNuisibleUrl =
      'https://releasenuisible-dzos75b65q-uc.a.run.app';
  static const _followNuisibleUrl =
      'https://follownuisible-dzos75b65q-uc.a.run.app';

  /// Relâche une routine dans Le Monde (le jeton est consommé côté appelant).
  /// Retourne null si OK, sinon un message d'erreur.
  Future<String?> releaseNuisible(WorldNuisible n) async {
    final user = _auth.currentUser;
    if (user == null) return 'Non connecté';
    try {
      final idToken = await user.getIdToken();
      final res = await http.post(
        Uri.parse(_releaseNuisibleUrl),
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'id': n.id,
          'routineId': n.routineId,
          'name': n.name,
          'freq': n.freq,
          'target': n.target,
          'unit': n.unit,
          'iconCode': n.iconCode,
          'domainName': n.domainName,
          'hp': n.hp,
          'streak': n.streak,
        }),
      );
      if (res.statusCode == 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return (body['error'] as String?) ?? 'Erreur (${res.statusCode})';
    } catch (_) {
      return 'Erreur réseau';
    }
  }

  /// Feed « Le Monde » : nuisibles actifs, les plus récents d'abord.
  Future<List<WorldNuisible>> fetchWorldNuisibles({int limit = 50}) async {
    try {
      final snap = await _db
          .collection('world_nuisibles')
          .where('active', isEqualTo: true)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();
      return snap.docs
          .map((d) => WorldNuisible.from(d.data() as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Routines que j'ai relâchées (pour voir mes spectateurs).
  Future<List<WorldNuisible>> fetchMyReleases() async {
    if (uid == null) return [];
    try {
      final snap = await _db
          .collection('world_nuisibles')
          .where('ownerUid', isEqualTo: uid)
          .get();
      return snap.docs
          .map((d) => WorldNuisible.from(d.data() as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Suivre / ne plus suivre une routine relâchée (maj compteur spectateurs).
  /// Retourne null si OK, sinon un message d'erreur.
  Future<String?> followNuisible(String nuisibleId, bool follow) async {
    final user = _auth.currentUser;
    if (user == null) return 'Non connecté';
    try {
      final idToken = await user.getIdToken();
      final res = await http.post(
        Uri.parse(_followNuisibleUrl),
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'nuisibleId': nuisibleId, 'follow': follow}),
      );
      if (res.statusCode == 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return (body['error'] as String?) ?? 'Erreur (${res.statusCode})';
    } catch (_) {
      return 'Erreur réseau';
    }
  }

  /// Ids des nuisibles que je suis.
  Future<Set<String>> fetchMyFollows() async {
    if (uid == null) return {};
    try {
      final snap =
          await _col('world_follows').get();
      return snap.docs.map((d) => d.id).toSet();
    } catch (_) {
      return {};
    }
  }

  // ── Combats publics engagés (sous-collection perso, écriture directe) ──────
  /// Engage un nuisible public : l'épingle dans « Combats publics » avec ses PV.
  Future<void> engageWorldCombat(String nuisibleId, int hp) async {
    if (uid == null) return;
    await _col('world_combats').doc(nuisibleId).set({
      'nuisibleId': nuisibleId,
      'hpLeft': hp,
      'engagedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Met à jour les PV restants d'un combat public (le retire si vaincu).
  Future<void> setWorldCombatHp(String nuisibleId, int hpLeft) async {
    if (uid == null) return;
    final ref = _col('world_combats').doc(nuisibleId);
    if (hpLeft <= 0) {
      await ref.delete();
    } else {
      await ref.set({'hpLeft': hpLeft}, SetOptions(merge: true));
    }
  }

  /// Mes combats publics en cours : {nuisibleId: hpLeft}.
  Future<Map<String, int>> fetchWorldCombats() async {
    if (uid == null) return {};
    try {
      final snap = await _col('world_combats').get();
      return {
        for (final d in snap.docs)
          d.id: ((d.data() as Map)['hpLeft'] as num?)?.toInt() ?? 0
      };
    } catch (_) {
      return {};
    }
  }

  // ── Bataille de nuisibles (PvP async 1v1) ─────────────────────────────────
  static const _createBattleUrl =
      'https://createbattle-dzos75b65q-uc.a.run.app';
  static const _joinBattleUrl = 'https://joinbattle-dzos75b65q-uc.a.run.app';
  static const _deployUnitUrl = 'https://deployunit-dzos75b65q-uc.a.run.app';
  static const _resolveBattleUrl =
      'https://resolvebattle-dzos75b65q-uc.a.run.app';

  Future<String?> _postBattle(String url, Map<String, dynamic> body) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      final idToken = await user.getIdToken();
      final res = await http.post(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );
      if (res.statusCode == 200) return res.body; // JSON brut en succès
      final m = jsonDecode(res.body) as Map<String, dynamic>;
      return '__err__${(m['error'] as String?) ?? 'Erreur ${res.statusCode}'}';
    } catch (_) {
      return '__err__Erreur réseau';
    }
  }

  /// Crée une partie. Retourne le battleId, ou null en cas d'échec.
  Future<String?> createBattle(
      {int width = 7, int lanes = 5, int tickMinutes = 60}) async {
    final r = await _postBattle(_createBattleUrl,
        {'width': width, 'lanes': lanes, 'tickMinutes': tickMinutes});
    if (r == null || r.startsWith('__err__')) return null;
    return (jsonDecode(r) as Map<String, dynamic>)['battleId'] as String?;
  }

  /// Rejoint une partie. null = OK, sinon message d'erreur.
  Future<String?> joinBattle(String battleId) async {
    final r = await _postBattle(_joinBattleUrl, {'battleId': battleId});
    if (r == null) return 'Non connecté';
    if (r.startsWith('__err__')) return r.substring(7);
    return null;
  }

  /// Dépose une unité (la masse est débitée côté appelant). null = OK.
  Future<String?> deployUnit(
      String battleId, int lane, String kind, String tier) async {
    final r = await _postBattle(_deployUnitUrl,
        {'battleId': battleId, 'lane': lane, 'kind': kind, 'tier': tier});
    if (r == null) return 'Non connecté';
    if (r.startsWith('__err__')) return r.substring(7);
    return null;
  }

  /// Demande au serveur de trancher la partie (re-simule + crédite la victoire).
  /// Retourne l'uid vainqueur si la partie est finie, sinon null.
  Future<String?> resolveBattle(String battleId) async {
    final r = await _postBattle(_resolveBattleUrl, {'battleId': battleId});
    if (r == null || r.startsWith('__err__')) return null;
    return (jsonDecode(r) as Map<String, dynamic>)['winnerUid'] as String?;
  }

  Map<String, dynamic> _battleMap(Map<String, dynamic> d) {
    // Convertit le Timestamp startAt en millis pour le modèle pur Battle.
    final m = Map<String, dynamic>.from(d);
    final ts = d['startAt'];
    m['startAtMs'] = ts is Timestamp ? ts.millisecondsSinceEpoch : null;
    return m;
  }

  /// Stream d'une partie (config + état).
  Stream<Battle?> streamBattle(String battleId) => _db
      .collection('battles')
      .doc(battleId)
      .snapshots()
      .map((s) => s.exists ? Battle.from(_battleMap(s.data()!)) : null);

  /// Stream du journal d'événements d'une partie (dépôts).
  Stream<List<BattleEvent>> streamBattleEvents(String battleId) => _db
      .collection('battles')
      .doc(battleId)
      .collection('events')
      .snapshots()
      .map((s) => s.docs.map((d) => BattleEvent.from(d.data())).toList());

  /// Mes parties en cours ou en attente (créées ou rejointes).
  Future<List<Battle>> fetchMyBattles() async {
    if (uid == null) return [];
    try {
      final snap = await _db
          .collection('battles')
          .where('players', arrayContains: uid)
          .where('status', whereIn: ['waiting', 'active']).get();
      return snap.docs.map((d) => Battle.from(_battleMap(d.data()))).toList();
    } catch (_) {
      return [];
    }
  }

  // ── Invasion / Territoires : Cloud Functions + streams ─────────────────────
  static const _releaseInvasionUrl =
      'https://releaseinvasion-dzos75b65q-uc.a.run.app';
  static const _engageInvasionUrl =
      'https://engageinvasion-dzos75b65q-uc.a.run.app';
  static const _deployDefenseUrl =
      'https://deploydefense-dzos75b65q-uc.a.run.app';
  static const _resolveInvasionUrl =
      'https://resolveinvasion-dzos75b65q-uc.a.run.app';

  /// Lance une invasion : `redTier` = ticket (plafond de palier), `force` = copie
  /// du deck vert ≤ palier, métrée en vagues (`[{id,tier,lane,tick}]`). Le rouge
  /// est décrémenté côté appelant (trust v1). Retourne {invasionId, defenderPseudo}
  /// ou null (échec / pas de cible).
  Future<Map<String, dynamic>?> releaseInvasion(
      String redTier, List<Map<String, dynamic>> force) async {
    final r = await _postBattle(_releaseInvasionUrl,
        {'redTier': redTier, 'force': force});
    if (r == null || r.startsWith('__err__')) return null;
    final m = jsonDecode(r) as Map<String, dynamic>;
    return (m['ok'] == true) ? m : null;
  }

  /// Le défenseur engage une invasion (lance l'horloge). null = OK.
  Future<String?> engageInvasion(String invasionId) async {
    final r = await _postBattle(_engageInvasionUrl, {'invasionId': invasionId});
    if (r == null) return 'Non connecté';
    if (r.startsWith('__err__')) return r.substring(7);
    return null;
  }

  /// Le défenseur dépose un bloqueur (`kind:'pest'`) ou tire une flèche
  /// (`kind:'arrow'`). Le stock est débité côté appelant (trust v1). null = OK.
  Future<String?> deployDefense(
      String invasionId, int lane, String kind, String tier) async {
    final r = await _postBattle(_deployDefenseUrl,
        {'invasionId': invasionId, 'lane': lane, 'kind': kind, 'tier': tier});
    if (r == null) return 'Non connecté';
    if (r.startsWith('__err__')) return r.substring(7);
    return null;
  }

  /// Demande au serveur de trancher (re-simule, autoritatif). Retourne le statut
  /// final ('repelled'|'held') si résolu, sinon null (en cours / erreur).
  Future<String?> resolveInvasion(String invasionId) async {
    final r = await _postBattle(_resolveInvasionUrl, {'invasionId': invasionId});
    if (r == null || r.startsWith('__err__')) return null;
    final m = jsonDecode(r) as Map<String, dynamic>;
    if (m['ongoing'] == true) return null;
    return m['status'] as String?;
  }

  Map<String, dynamic> _invasionMap(Map<String, dynamic> d) {
    final m = Map<String, dynamic>.from(d);
    final ts = d['startAt'];
    m['startAtMs'] = ts is Timestamp ? ts.millisecondsSinceEpoch : null;
    return m;
  }

  /// Stream d'une invasion (config + état + force figée).
  Stream<Invasion?> streamInvasion(String invasionId) => _db
      .collection('invasions')
      .doc(invasionId)
      .snapshots()
      .map((s) => s.exists ? Invasion.from(_invasionMap(s.data()!)) : null);

  /// Stream du journal d'événements défenseur (bloqueurs + flèches).
  Stream<List<BattleEvent>> streamInvasionEvents(String invasionId) => _db
      .collection('invasions')
      .doc(invasionId)
      .collection('events')
      .snapshots()
      .map((s) => s.docs.map((d) => BattleEvent.from(d.data())).toList());

  /// Invasions que je SUBIS (en attente ou actives) — à défendre.
  Future<List<Invasion>> fetchInvasionsAsDefender() async {
    if (uid == null) return [];
    try {
      final snap = await _db
          .collection('invasions')
          .where('defenderUid', isEqualTo: uid)
          .where('status', whereIn: ['pending', 'active']).get();
      return snap.docs
          .map((d) => Invasion.from(_invasionMap(d.data())))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Mes invasions en cours (spectateur live) — actives ou tenues.
  Future<List<Invasion>> fetchInvasionsAsInvader() async {
    if (uid == null) return [];
    try {
      final snap = await _db
          .collection('invasions')
          .where('invaderUid', isEqualTo: uid)
          .where('status', whereIn: ['pending', 'active', 'held']).get();
      return snap.docs
          .map((d) => Invasion.from(_invasionMap(d.data())))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ── Jeu de territoire : map persistée ──────────────────────────────────────
  /// Stream de la map d'un user (la sienne, ou celle qu'on envahit en spectateur).
  Stream<Territory?> streamTerritory(String tuid) => _db
      .collection('territories')
      .doc(tuid)
      .snapshots()
      .map((s) => s.exists ? Territory.from(s.data()!) : null);

  /// Crée ma map si elle n'existe pas encore (une grotte par domaine, brouillard).
  /// Idempotent. Trust-client v1 (CF-autoritatif au PvP plus tard).
  Future<void> ensureTerritory(String pseudo,
      {List<String> domainIds = const []}) async {
    if (uid == null) return;
    final ref = _db.collection('territories').doc(uid);
    final snap = await ref.get();
    if (snap.exists) return;
    await ref.set({
      ...initialTerritory(uid!, pseudo, domainIds: domainIds).toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Persiste un état de territoire (merge). Trust-client v1.
  Future<void> saveTerritory(Territory t) async {
    if (uid == null) return;
    await _db.collection('territories').doc(t.uid).set(
      {...t.toJson(), 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
  }

  // ── Invasion / Territoires : classement par puissance de deck ──────────────
  /// Classement par puissance de deck (roster de rouges). Trié décroissant.
  /// Sert au matchmaking ladder (cibler ~3 rangs au-dessus de soi) et à la vue
  /// classement. `deckPower` est posé serveur (writeLeaderboardEntry).
  Future<List<DeckLadderEntry>> fetchDeckLadder({int limit = 100}) async {
    try {
      final snap = await _db
          .collection('leaderboard_entries')
          .where('optedIn', isEqualTo: true)
          .orderBy('deckPower', descending: true)
          .limit(limit)
          .get();
      return snap.docs.map((d) {
        final m = d.data();
        return DeckLadderEntry(
          uid: d.id,
          pseudo: (m['pseudo'] as String?) ?? 'Anonyme',
          deckPower: (m['deckPower'] as num?)?.toInt() ?? 0,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }
}

/// Une ligne du classement par puissance de deck d'invasion.
class DeckLadderEntry {
  final String uid;
  final String pseudo;
  final int deckPower;
  const DeckLadderEntry(
      {required this.uid, required this.pseudo, required this.deckPower});
}

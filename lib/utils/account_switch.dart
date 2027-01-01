import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';

/// Les données de l'appareil et celles du compte viennent-elles de la même
/// personne ? Les identifiants sont tirés au hasard : un seul en commun suffit.
bool sameOwner(AppState local, AppState remote) {
  bool shares(Iterable<String> a, Iterable<String> b) {
    final ids = b.toSet();
    return a.any(ids.contains);
  }

  return shares(local.sessions.map((s) => s.id), remote.sessions.map((s) => s.id)) ||
      shares(local.habitHits.map((h) => h.id), remote.habitHits.map((h) => h.id)) ||
      shares(local.activities.map((a) => a.id), remote.activities.map((a) => a.id));
}

/// Ce que l'appareil garde en se connectant à un compte qui existe déjà.
///
/// Même personne : on réunit les deux, sinon tout ce qui a été fait pendant que
/// l'appareil était hors de ce compte serait perdu. Autre personne : ses
/// données à elle, sans mélange.
AppState stateAfterSignIn(AppState local, AppState remote) =>
    sameOwner(local, remote) ? FirestoreSync.merge(local, remote) : remote;

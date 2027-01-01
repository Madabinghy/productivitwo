/// État de l'envoi des données vers le compte. Pur, testable.
///
/// Les envois échouaient en silence : un téléphone pouvait ne plus rien
/// envoyer pendant des jours sans que rien ne le dise.
class SyncState {
  /// Dernier envoi confirmé par le serveur.
  final DateTime? lastOkAt;

  /// Depuis quand des changements attendent d'être confirmés (null = tout est envoyé).
  final DateTime? pendingSince;

  /// Dernière erreur, telle que donnée par le serveur (null = simple attente).
  final String? error;

  const SyncState({this.lastOkAt, this.pendingSince, this.error});

  SyncState started(DateTime now) => SyncState(lastOkAt: lastOkAt, pendingSince: pendingSince ?? now, error: error);
  SyncState succeeded(DateTime now) => SyncState(lastOkAt: now);
  SyncState failed(String e, DateTime now) =>
      SyncState(lastOkAt: lastOkAt, pendingSince: pendingSince ?? now, error: e);
}

/// Une attente courte est normale (métro, mode avion) : le bandeau ne sort
/// qu'après 10 minutes quand le serveur refuse, 3 heures sans réponse.
const kSyncErrorGraceMin = 10;
const kSyncWaitGraceMin = 180;

bool syncNeedsAttention(SyncState s, DateTime now) {
  final since = s.pendingSince;
  if (since == null) return false;
  return now.difference(since).inMinutes >= (s.error != null ? kSyncErrorGraceMin : kSyncWaitGraceMin);
}

const _days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

/// « 14:32 » le jour même, « mar. 30 déc. à 22:20 » sinon.
String syncMoment(DateTime d, DateTime now) {
  final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
  return '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} à $hm';
}

/// Ligne courte du menu ⋯.
/// [linked] : connecté avec Apple ou un email. Sans ça, les données partent sur
/// un compte provisoire que personne d'autre (Claude, le site) ne lit.
String syncMenuLabel(SyncState s, DateTime now, {required bool signedIn, bool linked = true}) {
  if (!signedIn) return 'Non connecté';
  if (!linked) return 'Téléphone relié à aucun compte';
  if (syncNeedsAttention(s, now)) return 'Données non envoyées';
  if (s.pendingSince != null) return 'Envoi en attente';
  if (s.lastOkAt != null) return 'Données envoyées · ${syncMoment(s.lastOkAt!, now)}';
  return 'Données envoyées';
}

/// Phrase du bandeau et de la feuille.
String syncSentence(SyncState s, DateTime now) {
  final since = s.pendingSince;
  if (since == null) {
    return s.lastOkAt == null ? 'Tout est envoyé.' : 'Tout est envoyé, dernier envoi ${syncMoment(s.lastOkAt!, now)}.';
  }
  return 'Rien n\'est parti de ce téléphone depuis ${syncMoment(s.lastOkAt ?? since, now)}. '
      'Tes données sont gardées ici.';
}

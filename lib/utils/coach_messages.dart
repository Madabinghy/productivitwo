/// Les messages que son coach envoie à la personne (2026-12-22, pilote coaching, lot 3). Pur.
library;

const kCoachMessageFreshDays = 30;

class CoachMessage {
  final String id, text, coachName;

  /// Jour visé, `YYYY-MM-DD` : le message ne se montre pas avant.
  final String targetDate;
  final DateTime? createdAt, readAt;

  const CoachMessage({
    required this.id,
    required this.text,
    required this.coachName,
    required this.targetDate,
    this.createdAt,
    this.readAt,
  });

  bool get unread => readAt == null;
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Ceux qu'on peut montrer, du plus récent au plus ancien. Le serveur date en UTC : le soir, aux Antilles, un
/// message envoyé maintenant porte déjà la date de demain, il doit quand même s'afficher.
List<CoachMessage> visibleCoachMessages(Iterable<CoachMessage> all, DateTime now) {
  final local = _ymd(now), utc = _ymd(now.toUtc());
  final today = local.compareTo(utc) > 0 ? local : utc;
  DateTime at(CoachMessage m) => m.createdAt ?? now;
  return all.where((m) => m.text.trim().isNotEmpty && m.targetDate.compareTo(today) <= 0).toList()
    ..sort((a, b) => at(b).compareTo(at(a)));
}

/// Pas encore lus et assez récents pour tenir en tête d'Aujourd'hui.
List<CoachMessage> unreadCoachMessages(Iterable<CoachMessage> all, DateTime now) =>
    visibleCoachMessages(all, now)
        .where((m) =>
            m.unread && now.difference(m.createdAt ?? now).inDays < kCoachMessageFreshDays)
        .toList();

const _months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

/// « aujourd'hui à 14:05 » · « hier à 14:05 » · « le 3 nov. à 14:05 ».
String coachMessageWhen(DateTime? at, DateTime now) {
  if (at == null) return 'à l’instant';
  final hm = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  if (_ymd(at) == _ymd(now)) return 'aujourd’hui à $hm';
  if (_ymd(at) == _ymd(DateTime(now.year, now.month, now.day - 1))) return 'hier à $hm';
  return 'le ${at.day} ${_months[at.month - 1]} à $hm';
}

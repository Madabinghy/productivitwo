import 'dart:math' as math;

import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/recharge.dart' show isBasicNeedName;

/// Une carte par activité chronométrée (2027-01-01) : ses heures de chrono la soudent. Les heures sont acquises, rien ne repart.
/// Logique pure, rien de stocké.
const kActivityStages = [10, 25, 50];

/// Pièces posées à la fin de chaque étape.
const _kPieces = [7, 14, 23];
const kActivityFrameNames = ['Cadre cuivre', 'Cadre argent', 'Cadre or'];

/// Les mots d'un nom d'activité → son dessin (`kActivityScenes`).
const _kWords = <String, List<String>>{
  'courir': ['courir', 'course a pied', 'footing', 'running', 'jogging'],
  'renovation': ['renovation', 'travaux', 'bricolage', 'bricoler', 'chantier'],
  'productivitwo': ['productivitwo', 'application', 'developpement', 'programmation', 'coder'],
  'interventions': ['intervention', 'interventions', 'enseignement', 'enseigner', 'formation', 'formations', 'classe'],
  'kingdom': ['kingdom', 'royaume'],
  'motivation': ['motivation', 'mindset'],
  'louanges': ['louange', 'louanges', 'adoration', 'piano', 'musique', 'chant', 'chorale'],
  'contenu': ['contenu', 'contenus'],
  'preparation': ['preparation', 'preparations', 'preparer', 'prepa'],
  'obligations': ['obligation', 'obligations', 'administratif', 'administration', 'papiers', 'paperasse', 'demarches'],
  'etudes': ['etude', 'etudes', 'etudier', 'bible', 'biblique'],
  'soins': ['soin', 'soins', 'hygiene', 'toilette'],
  'cuisiner': ['cuisiner', 'cuisine'],
  'reseau': ['reseau', 'reseaux', 'reseautage', 'networking'],
  'mangas': ['manga', 'mangas', 'anime', 'animes', 'bande dessinee'],
  'sorties': ['sortie', 'sorties', 'sortir', 'cinema'],
  'exterieur': ['exterieur', 'exterieurs', 'jardin', 'jardinage', 'jardiner'],
  'vaisselle': ['vaisselle'],
  'gds': ['gds'],
  'nettoyer': ['nettoyer', 'nettoyage', 'menage'],
  'lecture': ['lecture', 'lectures', 'lire', 'livre', 'livres'],
  'gestion': ['gestion', 'gerer'],
  'rangement': ['rangement', 'rangements', 'ranger'],
  'courses': ['courses', 'supermarche', 'faire les courses'],
  'bain-de-mer': ['bain de mer', 'bains de mer', 'plage', 'baignade', 'mer', 'nager', 'natation', 'piscine'],
  'musculation': ['musculation', 'muscu', 'salle de sport', 'fitness'],
  'echecs': ['echecs', 'echec'],
  'strategie': ['strategie', 'strategies', 'strategique'],
  'relentless': ['relentless', 'boxe', 'perseverance'],
  'planification': ['planification', 'planifier', 'planning'],
  'lessive': ['lessive', 'linge', 'repassage'],
  'voiture': ['voiture', 'auto', 'garage'],
  'budget': ['budget', 'finances', 'comptes', 'comptabilite'],
};

String _plain(String s) => ' ${s.toLowerCase().replaceAll(RegExp('[éèêë]'), 'e').replaceAll(RegExp('[àâ]'), 'a').replaceAll(RegExp('[îï]'), 'i').replaceAll(RegExp('[ôö]'), 'o').replaceAll(RegExp('[^a-z0-9]+'), ' ').trim()} ';

/// Le dessin d'une activité d'après son nom ; null = pas encore dessinée.
String? activityDrawingOf(String name) {
  final n = _plain(name);
  for (final MapEntry(:key, :value) in _kWords.entries) {
    if (value.any((w) => n.contains(' $w '))) return key;
  }
  return null;
}

/// Combien de pièces sont posées après [hours] ; la partie décimale = la pièce en cours.
double activityPiecesAt(double hours) {
  var h0 = 0, p0 = 0;
  for (var i = 0; i < kActivityStages.length; i++) {
    final h = kActivityStages[i], p = _kPieces[i];
    if (hours < h) return p0 + math.max(0, hours - h0) / (h - h0) * (p - p0);
    h0 = h;
    p0 = p;
  }
  return p0.toDouble();
}

class ActivityCard {
  final String id, name, drawing;

  /// Chronos terminés ; [since] = début du chrono en cours.
  final Duration closed;
  final DateTime? since;
  const ActivityCard({required this.id, required this.name, required this.drawing, required this.closed, this.since});

  double hoursAt(DateTime now) {
    final open = since == null ? Duration.zero : now.difference(since!);
    return (closed + (open.isNegative ? Duration.zero : open)).inSeconds / 3600;
  }
}

/// Étapes atteintes, de 0 à 3.
int activityStagesWon(double hours) => kActivityStages.where((h) => hours >= h).length;

/// « 13 h sur 25 », puis « 185 h » une fois la carte complète.
String activityCount(double hours) {
  final won = activityStagesWon(hours);
  return won == kActivityStages.length ? '${hours.floor()} h' : '${hours.floor()} h sur ${kActivityStages[won]}';
}

/// « Cadre argent dans 12 h ».
String activityNext(double hours) {
  final won = activityStagesWon(hours);
  if (won == kActivityStages.length) return 'Carte complète';
  final min = ((kActivityStages[won] - hours) * 60).ceil();
  return '${kActivityFrameNames[won]} dans ${min >= 60 ? '${(min / 60).ceil()} h' : '$min min'}';
}

/// La carte d'une activité ; null pour une routine, le sommeil, les repas, ou sans dessin.
ActivityCard? activityCardOf(Activity a, Iterable<Session> sessions) {
  if (a.deleted || a.isHabit || isBasicNeedName(a.name)) return null;
  final drawing = activityDrawingOf(a.name);
  if (drawing == null) return null;
  var closed = Duration.zero;
  DateTime? since;
  for (final s in sessions) {
    if (s.deleted || s.activityId != a.id) continue;
    if (s.endAt == null) {
      since = s.startAt;
    } else if (s.endAt!.isAfter(s.startAt)) {
      closed += s.endAt!.difference(s.startAt);
    }
  }
  return ActivityCard(id: a.id, name: a.name, drawing: drawing, closed: closed, since: since);
}

/// Toutes les cartes commencées, la plus avancée d'abord.
List<ActivityCard> activityCards(Iterable<Activity> activities, Iterable<Session> sessions, DateTime now) => [
      for (final a in activities)
        if (activityCardOf(a, sessions) case final c? when c.hoursAt(now) > 0) c
    ]..sort((a, b) => b.hoursAt(now).compareTo(a.hoursAt(now)));

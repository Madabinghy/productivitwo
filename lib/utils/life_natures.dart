import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/meal_day.dart' show isBalancedMealRoutine, isCookActivity, isEatActivity;
import 'package:productivitwo_v1/utils/sport_stats.dart' show isSportDomainName;

/// Onglet « Ma vie » (maquette validée 2026-11-01) : chaque domaine a une
/// NATURE qui décide de sa tuile et de ce qui s'ouvre au tap. Devinée au
/// départ, changeable d'un tap (`LifeNatureStore`, `data/meta.lifeNatures`).

enum DomainNature { night, sessions, meals, money, work, practice, tracking, upkeep, leisure }

const kNatureLabels = {
  DomainNature.night: 'Nuit',
  DomainNature.sessions: 'Séances',
  DomainNature.meals: 'Repas',
  DomainNature.money: 'Finances',
  DomainNature.work: 'Travail',
  DomainNature.practice: 'Pratique',
  DomainNature.tracking: 'Suivi',
  DomainNature.upkeep: 'Entretien',
  DomainNature.leisure: 'Détente',
};

const kNatureHints = {
  DomainNature.night: 'feuille Sommeil · nuits, coucher, dette',
  DomainNature.sessions: 'feuille Sport · séances, repos, répétitions',
  DomainNature.meals: 'feuille Repas · menu, plats, courses',
  DomainNature.money: 'feuille Finances · reste à vivre, jours suivis',
  DomainNature.work: 'temps de la semaine, projets, objectifs',
  DomainNature.practice: 'jours tenus, routines, minimum',
  DomainNature.tracking: 'relevé, chiffre de l’objectif',
  DomainNature.upkeep: 'routines de la maison, choses à faire',
  DomainNature.leisure: 'loisirs, jeux, repos choisi · compté à part dans tes 7 jours',
};

const kNatureEmoji = {
  DomainNature.night: '🌙',
  DomainNature.sessions: '🏃',
  DomainNature.meals: '🍽',
  DomainNature.money: '💶',
  DomainNature.work: '💼',
  DomainNature.practice: '🙏',
  DomainNature.tracking: '📏',
  DomainNature.upkeep: '🏠',
  DomainNature.leisure: '🌴',
};

bool _has(String name, String pattern) => RegExp(pattern, caseSensitive: false).hasMatch(name);

/// Un domaine de DÉTENTE d'après son nom (2026-11-18) : Chill, Détente, Loisirs, Jeux, Temps libre…
bool isLeisureDomainName(String name) =>
    _has(name, r'chill|détente|detente|loisir|divertissement|hobb|relax|plaisir|amus|temps libre|\bfun\b|\bjeux?\b');

/// Les activités (temps et routines) des domaines de nature Détente : leur
/// temps est compté à part dans les 7 derniers jours, jamais comme « actif ».
Set<String> leisureIdsOf(List<Domain> domains, List<Activity> activities, Map<String, DomainNature> overrides) {
  final leisure = {
    for (final d in domains)
      if (!d.deleted && (overrides[d.id] ?? guessNature(d, activities)) == DomainNature.leisure) d.id,
  };
  if (leisure.isEmpty) return const {};
  return {
    for (final a in activities)
      if (!a.deleted && leisure.contains(a.domainId)) a.id,
  };
}

/// La nature devinée d'un domaine : son nom d'abord, puis ce qu'il contient.
DomainNature guessNature(Domain d, List<Activity> activities) {
  final n = d.name;
  if (_has(n, r'sommeil|nuit|repos')) return DomainNature.night;
  if (isSportDomainName(n)) return DomainNature.sessions;
  if (_has(n, r'repas|nutrition|alimentation|cuisine|manger')) return DomainNature.meals;
  if (isLeisureDomainName(n)) return DomainNature.leisure;
  if (_has(n, r'business|travail|pro|boulot|carri|entreprise|job|études|etudes|formation')) return DomainNature.work;
  if (_has(n, r'financ|budget|argent|compta')) return DomainNature.money;
  if (_has(n, r'intendance|maison|ménage|menage|foyer|logement|organisation')) return DomainNature.upkeep;
  final mine = activities.where((a) => !a.deleted && a.domainId == d.id);
  if (mine.any((a) => isBalancedMealRoutine(a) || isCookActivity(a) || isEatActivity(a))) return DomainNature.meals;
  return DomainNature.practice;
}

Map<String, DomainNature> parseNatures(Map<String, dynamic>? raw) {
  if (raw == null) return const {};
  return {
    for (final e in raw.entries)
      if (DomainNature.values.any((x) => x.name == e.value)) e.key: DomainNature.values.firstWhere((x) => x.name == e.value),
  };
}

/// Ordre des tuiles : le corps (nuit, séances, repas), puis le travail, puis le reste.
int natureOrder(DomainNature n) => DomainNature.values.indexOf(n);

/// « Ta semaine en une phrase » (en tête de Ma vie) : où tu en es, en
/// quelques mots, du plus important au moins — le contrat, le corps, puis
/// ce qui traîne. [behindDomains] = domaines en retard sur leur minimum.
String lifeSentence({
  required int kept,
  required int engagements,
  int? sleepAvgMin,
  int sleepTargetMin = 450,
  int? sportSessions,
  int? mealsBalanced,
  int? mealsCounted,
  List<String> behindDomains = const [],
}) {
  final parts = <String>[];
  if (engagements > 0) {
    parts.add(kept >= engagements ? 'Semaine au rythme' : (kept * 2 >= engagements ? '$kept / $engagements engagements au rythme' : 'Semaine en retard ($kept / $engagements)'));
  }
  if (sleepAvgMin != null) parts.add(sleepAvgMin < sleepTargetMin - 30 ? 'nuits courtes' : 'bien dormi');
  if (sportSessions != null) parts.add(sportSessions == 0 ? 'pas encore de sport' : '$sportSessions séance${sportSessions > 1 ? 's' : ''} de sport');
  if (mealsCounted != null && mealsCounted >= 3 && mealsBalanced != null && mealsBalanced * 2 < mealsCounted) parts.add('repas à surveiller');
  if (behindDomains.isNotEmpty) {
    parts.add(behindDomains.length == 1 ? '${behindDomains.first} en retard' : '${behindDomains.take(2).join(' et ')} en retard');
  }
  if (parts.isEmpty) return 'Rien à mesurer encore cette semaine.';
  final s = parts.join(' · ');
  return s[0].toUpperCase() + s.substring(1);
}

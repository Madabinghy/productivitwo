import 'package:productivitwo_v1/catalog/routine_drawings.dart';
import 'package:productivitwo_v1/models.dart';

/// Catalogue de routines (maquette validée 2026-11-01 « Catalogue de
/// routines ») : composé par l'administrateur, lu par tous. Chaque routine a
/// sa carte illustrée (un SVG 100 × 100 et une couleur de fond) et ses
/// réglages de départ ; « Activer » la crée chez la personne avec
/// `Activity.catalogId`. Source : la collection racine `routine_catalog`
/// (lecture seule côté client), sinon le premier lot ci-dessous, composé à
/// partir des routines de l'administrateur. Logique pure.

class CatalogRoutine {
  final String id;
  final String name;
  final String text;
  /// Rubrique du catalogue (Santé, Sport, Esprit, Foi, Maison, Finances, Travail).
  final String rubric;
  final HabitFreq freq;
  final int target;
  final String? unit;
  final int? timerMin;
  /// Moment (clé de `kTimeContexts` : morning / midday / afternoon / evening / allday…).
  final String? timeContext;
  /// Routine répartie : deux moments ou plus.
  final List<String> splitMoments;
  /// Fond de l'illustration (ARGB).
  final int bg;
  /// Le dessin, SVG 100 × 100.
  final String svg;
  final int order;
  const CatalogRoutine({
    required this.id,
    required this.name,
    required this.text,
    required this.rubric,
    this.freq = HabitFreq.daily,
    this.target = 1,
    this.unit,
    this.timerMin,
    this.timeContext,
    this.splitMoments = const [],
    required this.bg,
    required this.svg,
    this.order = 0,
  });

  /// « 1 fois / jour », « 20 / jour », « 3 / semaine ».
  String get cadence {
    final per = switch (freq) { HabitFreq.daily => 'jour', HabitFreq.weekly => 'semaine', HabitFreq.monthly => 'mois' };
    if (target == 1) return '1 fois / $per';
    return '$target${unit == null ? '' : ' $unit'} / $per';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'text': text,
        'rubric': rubric,
        'freq': freq.index,
        'target': target,
        if (unit != null) 'unit': unit,
        if (timerMin != null) 'timerMin': timerMin,
        if (timeContext != null) 'timeContext': timeContext,
        if (splitMoments.isNotEmpty) 'splitMoments': splitMoments,
        'bg': bg,
        'svg': svg,
        'order': order,
      };

  static CatalogRoutine? from(Map j) {
    final id = j['id']?.toString();
    final name = j['name']?.toString();
    final svg = j['svg']?.toString();
    if (id == null || name == null || svg == null || j['published'] == false) return null;
    final f = (j['freq'] as num?)?.toInt() ?? 0;
    return CatalogRoutine(
      id: id,
      name: name,
      text: j['text']?.toString() ?? '',
      rubric: j['rubric']?.toString() ?? 'Autres',
      freq: HabitFreq.values[f.clamp(0, HabitFreq.values.length - 1)],
      target: (j['target'] as num?)?.toInt() ?? 1,
      unit: j['unit']?.toString(),
      timerMin: (j['timerMin'] as num?)?.toInt(),
      timeContext: j['timeContext']?.toString(),
      splitMoments: (j['splitMoments'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      bg: (j['bg'] as num?)?.toInt() ?? 0xFF1F4A5C,
      svg: svg,
      order: (j['order'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Ordre des rubriques à l'écran.
const kCatalogRubrics = ['Santé', 'Sport', 'Esprit', 'Foi', 'Maison', 'Finances', 'Travail'];

const _health = 0xFF1F3F5C, _sport = 0xFF5A2E1F, _mind = 0xFF5C4A1D, _faith = 0xFF3D3366, _home = 0xFF2B4A3F, _money = 0xFF4A3F12, _work = 0xFF4A1F3A;

/// Le premier lot (2026-11-01) : les routines de l'administrateur.
final kRoutineCatalogSeed = <CatalogRoutine>[
  CatalogRoutine(
    id: 'boire-eau', order: 1, name: 'Boire de l’eau', rubric: 'Santé', target: 6, unit: 'verres', bg: _health,
    splitMoments: const ['morning', 'midday', 'afternoon', 'evening'],
    text: 'Six verres répartis dans la journée : un au réveil, un à chaque repas, le reste entre deux. La fatigue de l’après-midi vient souvent de là.',
    svg: kRoutineDrawings['boire-eau']!,
  ),
  CatalogRoutine(
    id: 'hygiene-matin', order: 2, name: 'Hygiène du matin', rubric: 'Santé', timeContext: 'morning', bg: _health,
    text: 'Douche, dents, visage : la même suite chaque matin, sans y penser. Le premier geste qui lance la journée.',
    svg: kRoutineDrawings['hygiene-matin']!,
  ),
  CatalogRoutine(
    id: 'hygiene-soir', order: 3, name: 'Hygiène du soir', rubric: 'Santé', timeContext: 'evening', bg: _health,
    text: 'Dents, visage, préparer le lendemain. Le signal pour le corps que la journée se ferme.',
    svg: kRoutineDrawings['hygiene-soir']!,
  ),
  CatalogRoutine(
    id: 'cafe', order: 4, name: 'Café', rubric: 'Santé', timeContext: 'morning', bg: _health,
    text: 'Le café du matin, posé, assis : cinq minutes pour soi avant de commencer.',
    svg: kRoutineDrawings['cafe']!,
  ),
  CatalogRoutine(
    id: 'repas-equilibre', order: 5, name: 'Repas équilibré', rubric: 'Santé', target: 2, bg: _health,
    splitMoments: const ['midday', 'evening'],
    text: 'Midi et soir : des légumes, une protéine, un féculent. Pas de régime, une assiette pensée.',
    svg: kRoutineDrawings['repas-equilibre']!,
  ),
  CatalogRoutine(
    id: 'cuisiner', order: 6, name: 'Cuisiner', rubric: 'Santé', timeContext: 'evening', bg: _health,
    text: 'Préparer un vrai repas, même simple. Cuisiner deux portions = le midi de demain déjà prêt.',
    svg: kRoutineDrawings['cuisiner']!,
  ),
  CatalogRoutine(
    id: 'pompes', order: 10, name: 'Faire des pompes', rubric: 'Sport', target: 20, unit: 'pompes', bg: _sport,
    splitMoments: const ['morning', 'evening'],
    text: 'Vingt pompes, en deux fois : dix le matin, dix le soir. Genoux au sol au début, c’est très bien aussi.',
    svg: kRoutineDrawings['pompes']!,
  ),
  CatalogRoutine(
    id: 'tractions', order: 11, name: 'Tractions', rubric: 'Sport', target: 10, unit: 'tractions', bg: _sport,
    splitMoments: const ['morning', 'evening'],
    text: 'Dix tractions, matin et soir par séries courtes. Une barre de porte suffit.',
    svg: kRoutineDrawings['tractions']!,
  ),
  CatalogRoutine(
    id: 'footing', order: 12, name: 'Footing', rubric: 'Sport', freq: HabitFreq.weekly, target: 3, bg: _sport,
    text: 'Trois sorties par semaine, à ton rythme : on doit pouvoir parler en courant. La régularité compte plus que la distance.',
    svg: kRoutineDrawings['footing']!,
  ),
  CatalogRoutine(
    id: 'salle', order: 13, name: 'Aller à la salle', rubric: 'Sport', freq: HabitFreq.weekly, target: 2, bg: _sport,
    text: 'Deux séances de musculation par semaine. Le plus dur, c’est de franchir la porte : le reste suit.',
    svg: kRoutineDrawings['salle']!,
  ),
  CatalogRoutine(
    id: 'lecture', order: 20, name: 'Lecture', rubric: 'Esprit', timeContext: 'evening', timerMin: 20, bg: _mind,
    text: 'Vingt minutes de papier avant de dormir : ça calme la tête et ça remplace l’écran. Le minuteur sonne à la fin.',
    svg: kRoutineDrawings['lecture']!,
  ),
  CatalogRoutine(
    id: 'motivation', order: 21, name: 'Motivation', rubric: 'Esprit', timeContext: 'morning', bg: _mind,
    text: 'Une vidéo, un texte, une phrase qui te remet dans l’axe. Cinq minutes pour rallumer le pourquoi.',
    svg: kRoutineDrawings['motivation']!,
  ),
  CatalogRoutine(
    id: 'planifier-journee', order: 22, name: 'Planifier ma journée', rubric: 'Esprit', timeContext: 'morning', bg: _mind,
    text: 'Deux minutes le matin (ou la veille) : ce qui compte aujourd’hui, et quand. Une journée posée se tient mieux.',
    svg: kRoutineDrawings['planifier-journee']!,
  ),
  CatalogRoutine(
    id: 'lire-bible', order: 30, name: 'Lire la Bible', rubric: 'Foi', timeContext: 'morning', bg: _faith,
    text: 'Une page par jour. Lire lentement, garder une phrase pour la journée.',
    svg: kRoutineDrawings['lire-bible']!,
  ),
  CatalogRoutine(
    id: 'louanges', order: 31, name: 'Louanges', rubric: 'Foi', bg: _faith,
    text: 'Un chant, un temps de louange. Commencer ou finir la journée par la gratitude.',
    svg: kRoutineDrawings['louanges']!,
  ),
  CatalogRoutine(
    id: 'faire-lit', order: 40, name: 'Faire mon lit', rubric: 'Maison', timeContext: 'morning', bg: _home,
    text: 'La première chose réussie de la journée, en une minute. Et le soir, un lit qui t’attend.',
    svg: kRoutineDrawings['faire-lit']!,
  ),
  CatalogRoutine(
    id: 'vaisselle', order: 41, name: 'Faire la vaisselle', rubric: 'Maison', timeContext: 'evening', bg: _home,
    text: 'Une cuisine propre avant d’aller dormir : le matin commence sans retard.',
    svg: kRoutineDrawings['vaisselle']!,
  ),
  CatalogRoutine(
    id: 'lessive', order: 42, name: 'Faire la lessive', rubric: 'Maison', freq: HabitFreq.weekly, target: 3, bg: _home,
    text: 'Trois machines par semaine, étendues dans la foulée. Le linge ne s’entasse plus.',
    svg: kRoutineDrawings['lessive']!,
  ),
  CatalogRoutine(
    id: 'aspirateur', order: 43, name: 'Passer l’aspirateur', rubric: 'Maison', freq: HabitFreq.weekly, target: 2, bg: _home,
    text: 'Deux passages par semaine, une pièce après l’autre. Quinze minutes suffisent.',
    svg: kRoutineDrawings['aspirateur']!,
  ),
  CatalogRoutine(
    id: 'ranger', order: 44, name: 'Ranger', rubric: 'Maison', bg: _home,
    text: 'Dix minutes par jour, chaque chose à sa place. Pas de grand ménage, juste remettre en ordre.',
    svg: kRoutineDrawings['ranger']!,
  ),
  CatalogRoutine(
    id: 'laver-voiture', order: 45, name: 'Laver la voiture', rubric: 'Maison', freq: HabitFreq.monthly, target: 1, bg: _home,
    text: 'Une fois par mois : l’extérieur au jet, l’intérieur à l’aspirateur.',
    svg: kRoutineDrawings['laver-voiture']!,
  ),
  CatalogRoutine(
    id: 'budget', order: 50, name: 'Suivre mon budget', rubric: 'Finances', timeContext: 'evening', bg: _money,
    text: 'Chaque soir, noter les dépenses du jour. Deux minutes, et plus aucune surprise en fin de mois.',
    svg: kRoutineDrawings['budget']!,
  ),
  CatalogRoutine(
    id: 'creer-contenu', order: 60, name: 'Créer du contenu', rubric: 'Travail', bg: _work,
    text: 'Un post, une vidéo, un brouillon : créer un peu chaque jour plutôt que beaucoup une fois.',
    svg: kRoutineDrawings['creer-contenu']!,
  ),
];

/// Le catalogue servi : la collection serveur si elle a des routines, sinon
/// le premier lot ; trié par rubrique puis par ordre.
List<CatalogRoutine> catalogOrSeed(List<CatalogRoutine> remote) {
  final list = remote.isEmpty ? [...kRoutineCatalogSeed] : [...remote];
  int rub(String r) {
    final i = kCatalogRubrics.indexOf(r);
    return i < 0 ? 99 : i;
  }

  list.sort((a, b) {
    final c = rub(a.rubric).compareTo(rub(b.rubric));
    return c != 0 ? c : a.order.compareTo(b.order);
  });
  return list;
}

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[’\']'), ' ')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[àâ]'), 'a')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùû]'), 'u')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// La routine de la personne qui correspond à une routine du catalogue :
/// celle qui porte son `catalogId`, sinon (proposition à lier) une routine
/// active du même nom.
({Activity? linked, Activity? sameName}) catalogMatch(CatalogRoutine c, List<Activity> activities) {
  final routines = activities.where((a) => !a.deleted && a.isHabit).toList();
  final linked = routines.where((a) => a.catalogId == c.id).firstOrNull;
  if (linked != null) return (linked: linked, sameName: null);
  final n = _norm(c.name);
  final same = routines.where((a) => a.catalogId == null && (_norm(a.name) == n || n.contains(_norm(a.name)) && _norm(a.name).length >= 5)).firstOrNull;
  return (linked: null, sameName: same);
}

/// Le domaine proposé à l'activation : celui dont le nom rappelle la
/// rubrique, sinon le premier.
String? domainForRubric(String rubric, List<Domain> domains) {
  const hints = {
    'Santé': ['santé', 'sante', 'bien-être', 'hygiène'],
    'Sport': ['sport', 'muscu', 'fitness', 'course'],
    'Esprit': ['mindset', 'esprit', 'développement', 'mental', 'lecture'],
    'Foi': ['spiritualité', 'foi', 'église', 'prière'],
    'Maison': ['intendance', 'maison', 'foyer', 'ménage'],
    'Finances': ['finance', 'budget', 'argent'],
    'Travail': ['business', 'travail', 'pro', 'carrière'],
  };
  final keys = hints[rubric] ?? const <String>[];
  for (final d in domains) {
    final n = d.name.toLowerCase();
    if (keys.any(n.contains)) return d.id;
  }
  return domains.firstOrNull?.id;
}

/// La routine créée par « Activer ».
Activity activityFromCatalog(CatalogRoutine c, String domainId) => Activity(
      domainId: domainId,
      name: c.name,
      type: 'habit',
      habitFreq: c.freq,
      habitTarget: c.target,
      unit: c.unit,
      timerMin: c.timerMin,
      timeContext: c.splitMoments.isNotEmpty ? c.splitMoments.first : c.timeContext,
      splitMoments: c.splitMoments.length >= 2 ? [...c.splitMoments] : null,
      catalogId: c.id,
    );

/// « Matin », « midi et soir »…
String momentLabel(CatalogRoutine c) {
  const names = {'morning': 'matin', 'midday': 'midi', 'afternoon': 'après-midi', 'evening': 'soir', 'allday': 'toute la journée', 'day': 'journée'};
  if (c.splitMoments.length >= 2) {
    final l = [for (final m in c.splitMoments) names[m] ?? m];
    return l.length == 2 ? '${l[0]} et ${l[1]}' : '${l.sublist(0, l.length - 1).join(', ')} et ${l.last}';
  }
  return c.timeContext == null ? 'quand tu veux' : (names[c.timeContext] ?? c.timeContext!);
}

/// Temps de DÉTENTE (2026-11-18) : les activités des domaines de nature
/// « Détente » (loisirs, jeux, repos choisi). Posées par l'app
/// (`AppLogic.refreshLeisure`).
/// Depuis le 2026-12-22, le web la pose aussi (natures de `data/meta.lifeNatures`).
/// Vide = rien n'est traité comme de la détente (tests).
Set<String> leisureActivityIds = const {};

bool isLeisureId(String? activityId) => activityId != null && leisureActivityIds.contains(activityId);

import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/life_natures.dart';

/// Les heures actives en deux côtés (2026-12-29, maquette validée « Heures actives, projets et bien-être ») : ce qu'on
/// fait pour ses PROJETS, ce qu'on fait pour soi (BIEN-ÊTRE). Un domaine entier va d'un côté ; le rang compte les deux.

/// Valeurs de `data/meta.activeSides {<id de domaine>: well|project}` (choix faits à la main).
const kSideWell = 'well', kSideProject = 'project';

/// Les activités des domaines du bien-être, posées par l'app (`AppLogic.refreshLeisure`). Vide = tout le temps actif
/// va aux projets, sauf les besoins de base. Le web n'en a pas besoin : il ne montre que le total.
Set<String> wellActivityIds = const {};

Map<String, String> parseActiveSides(Object? raw) => raw is Map
    ? {
        for (final e in raw.entries)
          if (e.value == kSideWell || e.value == kSideProject) '${e.key}': e.value as String,
      }
    : const {};

/// Sans choix fait à la main : le travail, l'argent et l'entretien vont aux projets, le reste (sport, pratique,
/// repas, suivi) au bien-être.
bool isWellNature(DomainNature n) => n != DomainNature.work && n != DomainNature.money && n != DomainNature.upkeep;

bool isWellDomain(Domain d, List<Activity> activities, {Map<String, DomainNature> natures = const {}, Map<String, String> sides = const {}}) {
  final picked = sides[d.id];
  return picked == null ? isWellNature(natures[d.id] ?? guessNature(d, activities)) : picked == kSideWell;
}

/// Les domaines à ranger : tous sauf la détente et la nuit, comptées à part.
List<Domain> sidedDomains(List<Domain> domains, List<Activity> activities, Map<String, DomainNature> natures) => [
      for (final d in domains)
        if (!d.deleted && !const {DomainNature.leisure, DomainNature.night}.contains(natures[d.id] ?? guessNature(d, activities))) d,
    ];

Set<String> wellIdsOf(List<Domain> domains, List<Activity> activities, {Map<String, DomainNature> natures = const {}, Map<String, String> sides = const {}}) {
  final well = {
    for (final d in domains)
      if (isWellDomain(d, activities, natures: natures, sides: sides)) d.id,
  };
  return {for (final a in activities) if (well.contains(a.domainId)) a.id};
}

/// « 1 h sur 3 » : la part du bien-être dans les heures actives, en toutes lettres.
String wellShareSentence(int wellMin, int activeMin) {
  if (activeMin <= 0) return 'Rien d’actif sur 7 jours pour l’instant.';
  if (wellMin <= 0) return 'Tout est allé à tes projets, rien pour toi.';
  final r = wellMin / activeMin;
  if (r >= .97) return 'Presque tout est allé à toi.';
  if (r > .55) return '${(r * 100).round()} % de tes heures actives sont allées à toi.';
  if (r >= .45) return 'La moitié de tes heures actives est allée à toi.';
  final n = (1 / r).round();
  return n > 10 ? 'Moins d’une heure active sur 10 est allée à toi.' : 'Environ une heure active sur $n est allée à toi.';
}

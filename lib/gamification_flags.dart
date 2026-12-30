/// Coupe-circuit de l'ANCIENNE gamification (moteur « or » / combat / monde /
/// expéditions / donjon / arène). false = accès retirés de l'app ; le code et
/// les données Firestore restent intacts (repasser à true pour tout réactiver).
///
/// `final` (et non `const`) volontairement : le code gaté reste compilé (code
/// mort conservé, réactivable) et l'analyseur ne le signale pas comme `dead_code`.
final bool kOldGamificationEnabled = false;

/// Coupe-circuit de la NOUVELLE couche jeu mobile (Manoir d'Ombrelune,
/// compteur de nuisibles, mise du jour). false = UI retirée de l'app mobile ;
/// le code et les données Firestore restent intacts (repasser à true pour
/// tout réactiver). Même principe `final` que ci-dessus : code mort conservé.
final bool kGameLayerEnabled = false;

/// Méta-collection des badges (audit 2026-11-07, décision user : « récompenser
/// le fait de jouer plutôt que le fait de vivre ») : points et badges de
/// collection, compteurs au long cours, piles de compteurs, récolte du matin,
/// retournement des cartes, cartes à aller chercher, Sniper ciblé, Chasseur de
/// cartes, partage. false = retirés de l'interface et du deck ; les badges
/// restent des cartes simples dans l'album. Même principe `final`.
final bool kCollectionMetaEnabled = false;

/// Sniper allégé (audit 2026-11-07) : false = le viseur est une simple liste
/// « ce qui tombe, avec combien de temps » (on écarte d'un tap) — plus de
/// réglage − / + ni de mini-tirs, plus d'ordre à la main, plus de chiffres de
/// précision au bilan. Le calcul du temps exact et l'enchaînement des tirs
/// restent. Même principe `final`.
final bool kSniperTuningEnabled = true;

/// Aujourd'hui allégé (2026-11-20, demande user : « tout ce qu'il y a au-dessous des tuiles, je ne l'utilise
/// jamais ») : false = l'onglet Aujourd'hui mobile s'arrête au tableau de bord — plus de tuile PROJETS, plus de
/// « Ta journée » / « Ce soir », plus de « Le matin en trois choses », plus de MAINTENANT ni de zone coach. Les
/// cartes de passage (session à reprendre, envie en cours, coucher, bilan de saison, revue, série cassée hier…)
/// restent : elles n'apparaissent que lorsqu'il y a quelque chose à faire. Le code reste, repasser à true pour
/// tout remettre. Même principe `final` que ci-dessus : code mort conservé.
final bool kTodayNowEnabled = false;

/// La barre des heures actives graduée sur le MEILLEUR rang atteint, avec la case dorée du rang suivant (2026-12-30,
/// à l'essai : « si je perds la vision globale sur les 168 heures, on fera marche arrière »). false = la barre
/// revient aux 25 rangs (100 h). Même principe `final`.
final bool kRankBarOnBest = true;

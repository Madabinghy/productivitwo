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

/// L'histoire des 25 rangs (mise de côté le 2027-01-01, retour user : « j'aime pas les histoires finalement ») :
/// false = ni chapitres, ni épisode au rang gagné, ni annonce de rang acquis. Dessins et textes restent dans le code ;
/// l'Udarnik continue. Même principe `final`.
final bool kRankStoryEnabled = false;

/// Modes Flemme · Normal · En forme (2027-01-02, demande user : épurer Aujourd'hui, « je n'utilise pas tellement cette
/// fonctionnalité ») : false = l'app est toujours en Normal — plus de pilule ni de feuille du mode, plus de question
/// d'élan, plus de « malgré tout » / « à fond », plus de carte Recharge ; les enjeux d'élan des badges se taisent. Les
/// pointages déjà faits restent en base, rien n'est effacé : repasser à true remet tout. Pas `final` : les tests du mode
/// le rallument.
bool kMoodModesEnabled = false;

/// Les ronds en bas à gauche d'Aujourd'hui (Guérilla, Offensive, Planifier ; même demande du 2027-01-02) : false = retirés
/// de la page. La tuile du Sniper reste dans la grille ; Guérilla et Offensive s'ouvrent encore depuis un bloc Petites
/// choses ou Deep work, un projet, ou une session à reprendre.
final bool kTodayLaunchersEnabled = false;

/// Nouvelle page Aujourd'hui (2027-01-02, maquette validée par Emeric) : quoi faire maintenant en grand, la journée en trois
/// chiffres, les 7 jours, et le Sniper dans un bouton flottant. Faux = l'ancienne grille de tuiles.
final bool kTodayFocusPage = true;

# Productivitwo — CLAUDE.md

Application de productivité Flutter (iOS/Android/Web). Backend Firebase.
Langue du code : anglais. Langue des commentaires et UI : français.

---

## ⏪ Pivot productivité (2026-07) + points de restauration

**Depuis 2026-07, la couche jeu est ABANDONNÉE** : Productivitwo redevient une pure app de
productivité (cible : power users prêts à payer — Pro via RevenueCat, app web, Gantt).
La refonte « Soft Pop » de 2026-06 (design Fredoka/palette violet-corail + couche jeu
tower-defense XP/⚡/💎) n'est **pas retenue** côté jeu.

État de la couche jeu :
- **Coupée de l'UI** par deux flags à `false` dans `lib/gamification_flags.dart` :
  `kOldGamificationEnabled` (or/combat/donjon/expédition/hub) et `kGameLayerEnabled`
  (Manoir d'Ombrelune, mise du jour). Le code gaté restant est du code mort volontaire.
- **Purgée progressivement** : orphelins mobiles, écrans Flame/Rive, `social.ts` backend
  (leaderboards, batailles, invasions), règles/index Firestore du jeu — déjà supprimés.
  Le reste (`lib/web/unified_world_sheet.dart` etc.) partira par lots.
- Onglets mobiles actuels : **Ma vie / Projets / Aujourd'hui** (3 depuis le 2026-11-01 : les actions vivent dans Projets ;
  avec `hideProjectsTab`, l'onglet Actions revient à la place de Projets). Avant : Ma vie / Projets / Actions / Aujourd'hui (depuis le
  2026-11-01 Objectifs et Domaines sont fusionnés dans **Ma vie** — `_Tab.dashboard`, `_Tab.stats` ne s'affiche plus et pointe
  sur Ma vie ; `_Tab` dans `lib/main.dart`, onglet d'arrivée = Aujourd'hui). Ne pas réintroduire d'UI de jeu.
  **Changement d'onglet instantané** (2026-11-04, retour user : une petite seconde de latence) : plus de fondu au tap, et la pile
  (`IndexedStack` de `_buildBody`) enveloppe chaque onglet dans `_TabFreeze` (main.dart) — caché, il garde son dernier widget (même
  instance, sous-arbre non reconstruit, animations coupées par `TickerMode`) ; seul l'onglet ouvert se reconstruit.
  **Actions mobile** (refonte 2026-10, handoff `docs/specs/actions-mobile-2026-10/README.md`,
  `lib/widgets/actions_view.dart`) : jamais vide, groupée par urgence (Maintenant · Aujourd'hui · En retard · Cette
  semaine · par projet · simples) ou par projet, filtres optionnels J'ai / Je suis / Domaine (le contexte ne verrouille
  plus), tap = feuille d'action (étapes `StepsSection`, chrono, caser, fait), glisser droite = fait / gauche = caser
  demain, capture rapide → boîte d'entrée, et **« n captures à trier en actions »** (2026-10,
  `widgets/capture_triage_sheet.dart`) : une capture à la fois, titre retouchable, destination projet › tâche (« Au fil de
  l'eau » = `flowTaskOf`, `utils/actions_logic.dart`) ou activité-temps ; la capture passe `processed` avec la trace
  « → action … ». **« Nouveau projet »** (2026-11-02, 3ᵉ choix du tri) : ouvre `showNewProjectSheet(initialTitle:, onProject:)` pré-rempli ; une fois créé, la capture passe `processed` (« → projet … »). Même logique pure que le web (`utils/actions_logic.dart`).
  Chaque carte porte au-dessus du titre « Projet › Tâche » (la tâche seule en vue par projet) ; la feuille d'action
  affiche le porteur puis la tâche EN ENTIER (plus de fil d'Ariane tronqué). **« Rattacher à un projet »** (2026-10, feuille
  d'une action SIMPLE) : choix du projet (actifs, hors dossiers) puis de la tâche ou « Au fil de l'eau » ; l'action quitte
  `ownActions` et entre dans le projet en gardant titre, `note`, contextes, estimation et son activité en `linkedActivityId`
  (chrono) — elle prend le « Pour » du projet (`attachOwnActionToProject`, `utils/actions_logic.dart` ;
  `FirestoreSync.moveOwnActionToProject`). Le « Pour » n'est jamais une étiquette : toujours déduit de la hiérarchie.
  **À venir** (2026-10, mobile et web) : une action dont la TÂCHE n'a pas encore commencé (`startDate` > aujourd'hui,
  `isUpcomingTask`) sort de la liste principale et des compteurs pour une section repliée « À venir · n », triée par
  date de début avec « dès demain / dès jeu. 15 oct. / dès le 2 nov. » (`upcomingActions`, `upcomingLabel`,
  `utils/actions_logic.dart`) ; toujours cochable. Exception mobile : action au programme du jour = reste devant. Web :
  `_taskFilter` exclut toujours les tâches à venir ; un projet dont tout est à venir affiche « Prochaine action dès … »
  au lieu de « Définir la prochaine action ».
  **Date par action** (2026-10, lot 1 = modèle + MCP + logique pure, rien de visible) : `TaskAction.dueDate` (jour, optionnel,
  `YYYY-MM-DD` en base) ; l'échéance EFFECTIVE d'une action = `effectiveDueDate(a, task)` (la sienne, sinon celle de la
  tâche ; `isOverdueAction`, `overdueActionCount` par action) — ne jamais lire `dueDate` ou `task.endDate` seuls. MCP :
  `dueDate` sur les objets action de `push_gantt` / `add_task` / `update_task` (préservée au re-push par titre) et
  `add_activity_action`, `update_action {dueDate | clearDueDate}` (`action_patch.ts`). **Lot 2 (livré)** : mobile —
  tuiles et feuille d'action sur l'échéance effective (« ⚑ » = échéance propre), bouton « Échéance » de la feuille
  (demain · fin de semaine · date · retirer, `_pickDueDate`) ; web — badge « ⚑ éch. … » sur la ligne, champ « Échéance
  propre » du dialog d'édition, filtre « En retard » PAR ACTION (`entryFilter` de `projectActionGroups`, `_entryOk`).
  Étiquettes partagées `actionDueLabel` / `shortDateFr`. **Planificateur de semaine** (`week_planner.dart`, 2026-10) :
  `WeekTask.due` = échéance effective la plus proche des actions ouvertes (sinon la tâche), `overdue` par action, une tâche
  hors fenêtre entre si une action y a sa propre échéance (`actionsDueInWindow`, « ⚑ n » dans la ligne) ; tri, groupe
  « En retard » et prompt Claude sur `due`. **Prochaine action** (`nextAction`, `project_health.dart`) = l'action ouverte
  à l'échéance effective la plus proche (sans date → ordre Gantt, après les datées) : Projets, tête des groupes d'Actions.
  **Dossiers / clients** (2026-10) : un projet racine sans tâche dont d'autres projets dépendent (`parentProjectId`) est un
  *dossier* (`isFolderProject`, `rootProjectOf`, `clientRoots`, `groupByFolder` dans `utils/actions_logic.dart`). Web :
  vue fusionnée (`utils/folder_merge.dart`, Vision/Plan d'action/Réalisation) + regroupement dans Projets + filtre
  « Pour… » dans Actions. Mobile : en-tête de FAMILLE repliable dans Projets (`goals_view.dart`, `groupByRoot` : racine dossier OU projet
  avec ses propres tâches, dont la carte devient « Général » ; plus de mention « sous-projet de ») + filtre « Pour » dans
  Actions ; jamais « Définir la prochaine action » sur un dossier. Filtre « Pour… » (`inClient`, `actions_logic.dart`) :
  un client choisi ne montre QUE ses projets (les actions simples d'activité disparaissent) ; entrée **« Perso »**
  (`kPersoClientId`) = les actions sans projet ; « Tous » = tout.
  **Inbox mobile** (2026-10-30, `widgets/inbox_sheet.dart`) : section « À VALIDER · n » EN TÊTE = les propositions ORION en
attente (`streamProposals`), validables sur place (`ProposalCard` partagée avec `proposals_sheet.dart` : Accepter · Rediriger ·
Refuser) ; une idée « proposée » dont la proposition est affichée n'est plus listée en double ; « TRAITÉ PAR ORION · n » replié
par défaut, 20 plus récents. **Propositions disparues** (2026-10-30) : une idée restée `proposed` sans proposition `pending` (traitée, expirée ou supprimée côté ORION) n'ouvrait rien au tap ; section « PROPOSITIONS DISPARUES · n » (seulement une fois les propositions chargées, `_propsLoaded`), tap = Remettre dans les idées (`pending`) · Marquer traitée (`processed`) · Supprimer (`_decideOrphan`). Cause corrigée : une proposition ORION qui regroupe plusieurs idées ne retenait que la première (`sourceCaptureId`), les autres restaient `proposed` à vie ; elle porte désormais `sourceCaptureIds` (`executeProposeChange`, `orion_inbox.ts`) et l'app les consomme toutes à l'acceptation / au refus (`OrionProposal.captureIds`) — ⚠️ `firebase deploy --only functions`.
  **App bar mobile** (2026-10-30) : titre = pilule 24 h (`MiniHourBars24h`, 192 px de large depuis le 2026-10-30, 156 px depuis le 2026-11-01 pour faire place au bouton Sport ; depuis le 2026-10-31 chaque barre EMPILE ses domaines, `segments`, dans l'ordre des domaines, `hourSegments` (`utils/hour_segments.dart`) sur `AppLogic.domainMinutesByHourLast24` ; dans la pilule une tranche < 10 min se fond dans le domaine majoritaire de l'heure, la feuille 24 h montre tout) + **barres de sommeil** (`SleepBars`, `widgets/sleep_bars.dart`, depuis le 2026-10-30 : une barre par nuit sur 7 nuits, hauteur = durée sur 9 h, dernière nuit en clair ; logique pure `sleepNights` / `sleepRunning`, `utils/sleep_nights.dart` : chronos d'une activité de sommeil commencés de 10 h avant à 7 h après la bascule ; tap = fiche de l'activité de sommeil, `_openSleepActivity`) puis un petit rond **Sport** (2026-11-01, icône course `kSportAccent`, tap = `showSportSheet`) et un rond **Repas** (🍽 `kMealAccent`, tap = `showMealSheet`) dans un `FittedBox` (jamais de débordement). **Feuille « Dernières 24 h »** (tap sur la pilule, refonte 2026-10-31, `widgets/last24h_sheet.dart`, `showLast24hSheet` sur `showFiche`) : chip « n chronométrées », 24 barres horaires à la couleur du domaine (dernière = l'heure en cours), RÉPARTITION par domaine (barre empilée + légende durée · %), CHRONOS en cartes (icône de l'activité, domaine · début → fin, durée ou « en cours » ; tap = `openEditSessionSheet`, glisser = supprimer). **La `ModePill` est passée dans l'en-tête d'Aujourd'hui, centrée au-dessus des deux lanceurs Guérilla / Offensive** (`_header`, `today_view.dart`, retour user : la place de la barre va au sommeil) ; `actions`
= Inbox (point ambre si captures) + menu ⋯ (Propositions à valider, Orion, Filtres, Nouveautés, Catalogue, Paramètres ; Revue et Repas en sont sortis le 2026-11-01 : ils vivent dans Recul, Ma vie et la barre du haut).
Ne rien rajouter d'autre dans le titre.
**Question d'état retirée** (2026-10-30) : la carte « ORION · ÉTAT » (À fond · Correct · À plat, `EnergyQuestionCard`) n'est plus
posée par `now_coach_zone.dart` (fichier `energy_cards.dart` supprimé) : le mode Flemme / Normal / En forme la remplace.
**Fusion Aujourd'hui + Maintenant** (handoff `docs/specs/ios-aujourdhui-2026-09/README.md`) : la carte
  MAINTENANT (`lib/widgets/now_card.dart`) + zone coach (`now_coach_zone.dart`) sont en tête de
  `lib/widgets/today_view.dart` ; `focus_view.dart` a été supprimé ; programme du jour en liste 48 px
  (`daily_schedule_view.dart`, titre vide = nouveau style) — handoff livré (3 PR). Toute navigation « vers Maintenant » passe par `_goNowTab()` (Aujourd'hui + scroll haut).

**Points de restauration permanents (ne jamais modifier/supprimer) :**

- **`archive/couche-jeu-complete-2026-07`** = état complet AVANT la purge du jeu
  (commit `f72eb3a`). Repêcher : `git checkout archive/couche-jeu-complete-2026-07 -- <chemin>`.
- **`archive/style-actuel-2026-06`** (commit `2f335d1`) = l'app/style AVANT la refonte Soft Pop.
- Rien n'est perdu tant qu'on ne **force-push jamais** sur `main`. ⚠️ Ne **jamais** force-push.
- Note : les **tags** ne sont pas poussables via le proxy git de session (403 politique) — d'où
  l'usage de **branches d'archive** comme repères, créées via l'API GitHub.

---

## 🎯 Cap produit & business (2026-07) — lire avant tout développement

**Référence** : business plan v1.0 → résumé dans `docs/VISION.md` ; spec prioritaire dans
`docs/specs/espace-coach-v1.1.md`.

**Le pari** : le problème n°1 des apps de productivité est l'abandon (~72 % de churn annuel B2C).
Le levier anti-churn est la redevabilité humaine → Productivitwo est l'app quotidienne du coaché,
avec une couche de visibilité pour le coach (**Contrat d'Engagement partagé** : objectifs +
engagements hebdo formalisés en séance, mesurés automatiquement, cockpit coach avec alertes).
Croisement vide sur le marché francophone.

**Séquencement (ne pas développer en avance de phase)** :
1. **Phase 1 (→ oct. 2026)** : coaching augmenté — 5 coachés actifs au 01/10/2026.
2. **Phase 2 (6-18 mois)** : cohortes 8-12 semaines.
3. **Phase 3 (12-36 mois)** : abonnement B2C (essai 14 j, PAS de freemium), puis licence B2B coachs.

**Priorités de dev** (⚠️ gel V1 **levé par l'utilisateur le 2026-07-24** — Export/Import et
Espace Coach peuvent démarrer sans attendre le 17/08) :
1. Finaliser la **V1** (échéance 17/08/2026).
2. **Export / import des données** (lot « Coffre », `docs/specs/export-import-donnees/README.md`) :
   lot 1 = export .json, lot 2 = restauration Fusionner/Remplacer — **livrés** (mis à jour le 2026-11-01).
3. **Espace Coach V1.1** (`docs/specs/espace-coach-v1.1.md`) : invitation/consentement →
   cockpit multi-coachés → rapport de pré-séance → message coach via ORION → alerte décrochage.
   Design hifi (thème sombre) : `docs/specs/espace-coach-design/README.md` — cible = console
   coach `8a` ; le design dépasse le périmètre V1.1, suivre le MoSCoW de la spec.
4. Parcours de cohorte (T1 2027), puis onboarding self-service + Stripe + essai 14 j (T2-T3 2027).

**Refonte de l'app web (2026-09, lots 0 à 7 livrés)** : handoff dans `docs/specs/refonte-web-2026-09/README.md`
(shell à 5 onglets Aujourd'hui / Cette semaine / Projets / Actions / Bibliothèque, thème vert sombre
de l'Espace coach, 8 lots = 8 PR). La nouvelle interface **remplace** le shell web actuel, sans flag ni
route `?proto=` (le prototype `?proto=pisteb` de la PR #425 a été absorbé au lot 1). Shell :
`lib/web/web_shell.dart` (`WebTab`, `WebTopBar`) · tokens `lib/web/theme_tokens.dart` · vues dans
`lib/web/views/`. ORION n'est plus un onglet (route plein écran via le menu ⋯), plus d'overlay flottant.
Focus a disparu (lot 3) : son contenu est réparti entre Aujourd'hui, Cette semaine (`week_view.dart` +
`lib/utils/week_planner.dart`) et Projets ; la carte Vision vit dans le menu ⋯ (`vision_dialog.dart`).
**Cette semaine v2** (handoff `docs/specs/cette-semaine-2026-09/README.md`, remplace le § 3) : Gantt
7 / 14 jours pleine page, tout se manipule dans la grille (clic sur un jour = popover « caser », points =
blocs du programme, glisser = déplacer les dates, tirer le bord = échéance, clic droit = couleur). Pas de
tableau de colonnes par jour ni de liste « à caser » séparée (décision § 7 du handoff). Audit d'ergonomie 2026-10
(3 lots livrés, détail dans le handoff) : annulation partout, infobulles/curseurs, dates + estimation sur la ligne
(`estimatedMin` éditable depuis le popover), capacité dans le popover, groupe « En retard » en tête, et
« Planifier la semaine avec Claude » (`planWeekPrompt`, `claude_link.dart`) à la place du bouton ORION. Colonne des
tâches **réglable à la souris** (400 px par défaut, persistée), poignée partagée avec le Gantt projet :
`lib/web/column_resizer.dart`.
**Remis en ordre** (2026-11-07, maquette validée « Web Cette semaine, remis en ordre », lot 1) : au-dessus du Gantt, LA SEMAINE =
une carte par jour (`_dayStrip` / `_dayCard` : charge sur capacité, « k / n faits » d'un jour passé, « pas posé », deux blocs —
rendez-vous agenda et séances en or, `_isDated` —, « + n blocs ») ; tap = panneau de 400 px à droite du Gantt (`_dayPanel`,
`_openDay`) : le programme du jour avec l'état de chaque bloc (fait · lâché · empêché · déplacé · pas fait · agenda · à faire,
`_blockState`), CE QUI A AVANCÉ (actions cochées ce jour-là), ‹ › jour voisin, et pour un jour à venir « + Ajouter un bloc »
(`showScheduleBlockDialog`) et « Préparer avec Claude » (`planDayPrompt`). **Rail** (lot 2, `_rail`, `_kRail`, comme Aujourd'hui) : Contrat
(`weekSummary` de la semaine en cours : engagements fait / attendu, en retard en ambre) · Montre suisse (`paceOn` sur 7 jours
glissants, reste à faire par activité) · Dates (rendez-vous agenda, séances, échéances et jalons de tâches ouvertes de la fenêtre,
`_datedItems`) · Capacité (retirée le 2026-12-22, voir « Plus de capacité par jour ») ; pastilles d'attention (`_railBadge`), un panneau de 380 px à la fois (`_railPanel`,
`_railKey`, ferme le panneau d'un jour) ; calculs mis en cache à la minute (`_refreshRail`). `WeekView` reçoit `activities` et
`objectives` du shell et suit sessions et hits (`streamSessions`, `streamHabitHits`). **En-tête allégé** (lot 3) : une phrase (« 31 h posées sur 45 h ·
2 rendez-vous et séances · 3 tâches en retard · 4 à caser · contrat 6 / 9 au rythme »), 7 / 14 jours et « Planifier avec Claude » ;
« Masquer le fait » passe dans l'en-tête du Gantt (« fait visible / fait masqué », `week-hide-done`), la capacité dans le rail ;
les colonnes du Gantt ne portent plus que le jour (la charge vit dans LA SEMAINE) ; les gestes sont derrière « ⓘ Les gestes ».
**Une vraie semaine** (2026-11-07, maquette validée « Web Cette semaine, à placer », lot 1 — remplace LA SEMAINE en cartes et le Gantt
des tâches, qui reste dans la Vision d'un projet) : la vue est une grille d'agenda, une colonne par jour sur la journée active
(`_weekGrid` / `_gridBody` ; depuis le 2026-11-07, comme la frise d'Aujourd'hui, de minuit à minuit (`_gridRange`) avec la journée active à la hauteur visible, défilement vertical `_gridScroll` recentré sur l'heure actuelle à l'ouverture et à chaque changement de semaine (`_gridScrolled`), sinon sur le début de la journée active ; **zoom vertical** comme la frise d'Aujourd'hui : Ctrl / ⌘ + molette ou pincement autour du curseur, boutons − · 24 h / ×n · + dans l'en-tête (`_zoomControls`, `_zoomBy`), de « les 24 h à l'écran » à ×6, mémorisé `week_grid_zoom`) ; en-tête de jour (`_gridDayHeader` :
charge sur capacité, ou « k / n faits · m lâchés » d'un jour passé ; tap = panneau du jour) ; blocs à leur heure (`_gridBlock` :
rendez-vous agenda et séances en or `_isDated`, fait, lâché, déplacé, en cours, pas fait ; côte à côte via `overlapColumns`), trait
rouge « maintenant » sur toute la semaine (fin sur les autres jours, appuyé avec un point sur le jour même, heure en pastille dans la marge, rafraîchi toutes les 30 s par `_clockTick`) ; **glisser** un bloc à faire = autre heure ou autre jour (`_gridCommit`, pas de 15 min : d'un jour à l'autre =
copie à destination + origine `skipped` / `reporte`, comme le report au lendemain ; jamais un jour passé ; un rendez-vous d'agenda, voir « Glisser un rendez-vous Google Agenda »), **bord
bas** = durée, **clic sur un créneau vide** = nouveau bloc à ce quart d'heure (`_addBlockOn(at:)`), tap = « Modifier le bloc », clic
droit = Déplacer à demain · Retirer. En-tête : « n blocs à faire » au lieu des tâches en retard / à caser. **À placer cette semaine** (lot 2, colonne de 300 px à
gauche de la grille dès 1100 px, `_placeColumn` / `_toPlace` → `_PlaceItem`) : MONTRE SUISSE · RESTE (activités à minimum, hors
besoins de base : 7 × minimum − chrono de la fenêtre − blocs à venir de l'activité, ≥ 10 min), SÉANCES À PRÉPARER (prépa 📝 ouverte
d'une séance de la fenêtre + 2 j, sans bloc sur sa tâche), PROJETS EN RETARD (`projectPlan` en retard, sans bloc visé sur le projet →
Deep work visé), ÉCHÉANCES (tâches ouvertes hors séance qui finissent dans la fenêtre, sans bloc) ; en bas, POSER DU TEMPS (Deep work ·
Petites choses). Une ligne se GLISSE sur un jour (`Draggable` → `DragTarget` par colonne, fantôme à l'heure visée), au lâcher la durée
(`_PlaceDurationDialog` : 30 · 45 · 1 h · 1 h 30 · tout le reste) puis le bloc est posé (`_dropItem`, « Annuler »), et la ligne se
recalcule (« il reste … » / disparue). **Ménage** (lot 3) : la Montre suisse quitte le rail (elle vit dans À placer), restent Contrat ·
Dates · Capacité ; plus de bascule 7 / 14 jours (la grille montre toujours la semaine, lundi → dimanche).
**Rendez-vous posés par Claude** (2026-11-16, bug user : « Cléa Num » du 17 et du 20 nov. n'arrivaient jamais dans l'app) : l'import
(`importGcalDay`, `functions/src/gcal.ts`) n'ignore plus tout événement marqué « source: productivitwo » — seuls les événements de la
synchro native (`isNativeEvent`, propriété privée pwo) sont ignorés d'office ; un événement marqué par Claude l'est seulement s'il recopie
un bloc ordinaire du programme, même retiré ou sauté (`isCopyOfBlock`, même début et même titre ou même durée). Sinon il arrive en miroir
comme un rendez-vous. Une **copie faite à la main** dans Google (« Dupliquer » un événement poussé par l'app) garde la propriété pwo avec le
jour d'origine : `isNativeEvent(ev, date)` ne l'ignore que si `pwoDate` est le jour importé, et `syncDayToGcal` ne touche qu'aux événements
qui tombent vraiment ce jour-là (une copie posée ailleurs n'est plus ramenée ni supprimée) (⚠️ `firebase deploy --only functions`).
**Un bloc = un événement Google** (2026-12-22, bug user : doublons dans l'agenda) : `syncDay` importe (ce qui réécrit le programme et
réveille `gcalOnScheduleWrite`) puis pousse ; les deux envois simultanés créaient chacun l'événement. L'événement a maintenant un id FIXE par
(jour, bloc) (`eventIdFor`, `functions/src/gcal_events.ts`) : une seconde création est refusée par Google (409 → PATCH). Chaque synchro d'un
jour retire aussi les doubles d'un même `pwoBlockId` créés à moins de 30 s d'écart (`splitDuplicates`) ; une copie faite à la main reste.
**Google Agenda sur toute la semaine** (2026-11-07, retour user : préparer la semaine prochaine) : le mobile ne synchronise qu'aujourd'hui
et demain ; la vue relit chaque jour à venir de la semaine affichée (`_syncAgenda` → `gcalSyncDay`, même appel que le ⟳ d'Aujourd'hui) à
l'ouverture et à chaque changement de semaine, état « agenda Google à jour · HH:MM » cliquable dans l'en-tête (`_agendaStatus`).
**Glisser un rendez-vous Google Agenda** (2026-11-22, retour user : une intervention déplacée de lundi à mardi ne se glissait pas) :
dans la grille de Cette semaine, un rendez-vous d'agenda À FAIRE d'un jour non passé se glisse et s'allonge comme un bloc (`_canGridDrag`),
et l'événement Google suit (`_commitMirror`, `gcalUpdateEvent` → `patchEvent`, qui accepte une autre date). Même jour : heure / durée posées
ici et marquées `gcalDirty` (la synchro suivante repousse si Google ne répond pas). Autre jour : l'événement passe d'abord dans Google —
s'il ne suit pas, rien ne bouge (« Google Agenda n'a pas suivi ») — puis les deux jours sont relus (`gcalSyncDay` : le miroir quitte l'un,
arrive dans l'autre), « Annuler » le remet. Pas de clic droit sur un rendez-vous (Déplacer à demain · Retirer restent aux blocs).
**La nuit continue le lendemain** (2026-11-07, retour user : le Sommeil s'arrêtait à minuit) : un bloc qui passe minuit est dessiné
jusqu'à minuit dans sa colonne puis repris en haut de la colonne du lendemain (copie d'affichage `…~tail`, « suite · jusqu'à 06:00 »,
tap = le bloc de la veille, ni glisser ni clic droit) ; la veille du lundi est aussi lue (`_subscribe`) pour la fin de sa nuit. Un bloc
peut désormais être glissé ou allongé au-delà de minuit (début ≤ 23:45, durée ≤ 24 h) ; le bord bas d'un bloc qui passe minuit n'est pas tirable.
Aujourd'hui, **disposition active** (2026-10, `docs/specs/maintenant-actif-2026-10/README.md`) : quand le chrono
tourne SUR la source du bloc en cours (`_liveBlock`, bloc d'activité ; les blocs de tâche passent par la bande
Focus), MAINTENANT prend la colonne large (`_nowCardWide` : anneau + reste, déroulé du bloc, contexte, Ensuite)
et le programme passe en liste compacte de 340 px (`_scheduleListCard`). Seuil ≥ 1280 px ; en dessous, repos.
Dès qu'elle est affichée (chrono ou pas), la frise se **recentre sur le trait « maintenant »** (`scrollToNow`,
appelé par `_go(WebTab.today)` du shell ; aussi au premier programme chargé, au changement de jour et quand la
frise revient après la disposition active).
**Aujourd'hui orienté action** (2026-10, `docs/specs/aujourdhui-web-actions-2026-10/README.md`) : carte « Au
programme · concrètement » (`_agendaCard` : blocs à venir dépliables, étapes de l'action visée cochables, actions
possibles d'une activité, +1 de routine, « Définir la prochaine action ») sous MAINTENANT ; ligne concrète dans les
blocs hauts de la frise (`_blockHint`) ; carte « Routines du jour » (`_routinesCard`, logique `utils/routines_today.dart`).
Frise **« Aujourd'hui | Demain »** (`_daySwitch`, `_cardDate` / `_cardBlocks`) : demain dans la même frise, sans trait
« maintenant », ni coche, ni chrono ; **zoom vertical** ×1 → ×8 (`_zoomBy` : Ctrl/⌘ + molette ou pincement autour du curseur,
boutons − / +, repères :30 / :15 quand on zoome, mémorisé en SharedPreferences) ; **clic sur un créneau vide = nouveau bloc** à ce quart
d'heure (fantôme « + HH:MM » au survol, `_addBlock(at:)`) ; **« + » au survol d'un bloc** = bloc en parallèle (même heure,
même durée) ; **glisser un bloc** = le déplacer, **tirer son bord bas** = changer sa durée (pas de 5 min,
heures affichées pendant le geste, annulable ; jamais un miroir agenda — `_canDrag`) ; blocs qui se chevauchent côte à côte (`overlapColumns`) ; Modifier / Ajouter / « Préparer avec Claude » (`planDayPrompt`) agissent sur demain.
**Clic sur un bloc à contenu = ouvert sur place** (`_detailCard`, frise et liste) : « Projet › Tâche », action visée et ses
étapes cochables (`blockWork`), autres actions ouvertes, « Ouvrir le projet » / « Modifier le bloc » / « Bloc terminé ».
Modules de la colonne de droite **repliables en accordéon** (Routines, Chronos, À traiter, Cette semaine, Échéances ;
`_foldHeader`, état mémorisé `today_side_folded` en SharedPreferences).
Bouton « Demain → » à côté de la date = dialog `web/tomorrow_schedule_dialog.dart` (‹ › jours suivants, blocs dépliables).
Projets (lot 4) = tableau `views/projects_view.dart` + `lib/utils/project_health.dart` (état calculé,
prochaine action, 7 jours) ; menu ⋯ d'une ligne : **Terminer le projet** (`status:'done'`, confirmation s'il
reste des tâches ouvertes) → liste « Terminés · n » (Rouvrir / Archiver) ; « Définir la prochaine action » partagé dans `web/quick_add_action_dialog.dart`. **Remis en ordre** (2026-11-07, maquette validée « Web Projets, remis en ordre », lot 1) : en-tête =
une phrase (n actifs · à risque · sans prochaine action · séances à 14 jours), sélecteur Actifs · En veille · Terminés · Archivés
(`_modeSwitch`), « Domaine : tous ▾ » (`_domainMenu`), recherche, Nouveau projet ; le tableau prend la page ; rail de droite (`_rail`,
`_kRail`) : Séances (le radar `_weekCard`) · Rushs · Objectif, un panneau de 400 px à la fois (`_railPanel`, `_railKey`). Les puces de
domaine et les blocs radar / rush / objectif au-dessus du tableau sont retirés. **Colonne de gauche** (lot 2, 420 px, Actifs seulement, dès 1200 px) : PROJET
DU MOMENT (`rankProjectMoments`, même classement que le mobile ; « parce que : séance dans n jours · n tâches de retard sur le plan… »,
`_reasonOf` ; briques, plan fait / attendu, prochaine action cochable, « Lancer le chrono » sur l'activité de l'action sinon du projet
(`_startChrono`, ferme le chrono ouvert), « Ouvrir le projet », « Suivant › » = passé pour la session, `_skippedMoments`) puis POUR
AUJOURD'HUI (`todayActions` : au programme du jour d'après `_byDay`, visées aujourd'hui, un retard par projet ; la parole n'est pas lue
sur le web ; cochable, tap = projet sur la tâche). **Tableau du plus pressant** (lot 3) : en Actifs, l'ordre est celui de
`rankProjectMoments` (un dossier prend la place de son sous-projet le mieux classé), puis l'échéance ; colonne « Projet · du plus
pressant ».
Fiche projet (lot 5) = `views/project_plan_view.dart`, onglets **Vision · Plan d'action · Réalisation** (2026-10, du
plus large au plus fin : Vision = Gantt, Plan d'action = tâches + actions, Réalisation = étapes des actions), hébergée
dans le shell ; **s'ouvre sur Vision** au clic sur un projet (essai 2026-10), sur **Plan d'action** quand elle vise
une tâche (bloc, action : `targetTaskId` → phase de la tâche dépliée) ; « Masquer le fait » actif par défaut ; « Nouvelle tâche » partagé dans `web/add_task_dialog.dart`, visionneuse de
documents dans `web/document_viewer_dialog.dart`. L'onglet **Document** (`ProjectDocView`, playbook Markdown) a été
**retiré** en 2026-10 au profit de **Réalisation** (`views/project_checklists_view.dart`, handoff
`docs/specs/checklists-2026-10/README.md`) : plan phases → tâches → actions à gauche, espace de travail de l'action à
droite (étapes cochables, renommables en place, réordonnables, ajout à la volée, marquer faite / rouvrir). Pas de 4ᵉ
niveau : le modèle `ChecklistItem` est inchangé, donc tout reste cochable sur mobile et par le MCP ; la fiche de tâche
mobile (`widgets/project_sheet.dart`, `_StepsSection`) déplie les étapes au tap (cocher, ajouter, appui long =
renommer / retirer). Helpers purs dans
`utils/checklist_logic.dart` (`setChecklistItem`, `addChecklistItem`, `renameChecklistItem`, `moveChecklistItem`,
`setActionDone`, `nextChecklistItem`). **Fiche de tâche mobile** (2026-10, `widgets/task_fiche_sheet.dart`, `showTaskFiche`,
`showTaskDetail` de `project_sheet.dart` y délègue ; l'ancienne `_TaskDetailSheet` est retirée) : `FicheHeader` (émoji de rôle
📝 / 🎯 / ✅ en petit, titre sans l'émoji, chip faite / chrono en cours / en retard · n j / au programme / à faire, ligne projet ·
phase · dates · k / n actions · ⏱ passées), ACTIONS en `StatusRow` (cocher = fait avec Annuler, tap = fiche d'action
`showActionFicheOfTask` : ÉTAPES `StepsSection`, DÉTAIL note, ÉCHÉANCE propre, ACTIVITÉ LIÉE, Lancer / Marquer faite /
Modifier / Organiser ; appui long = Monter · Descendre · Déplacer · Promouvoir · Supprimer), FAITES repliées, DÉTAIL repliable
(description, dates + phase, activité liée, documents via `showDocList`), `FicheActions` (Lancer la prochaine action si une
activité est liée et `onStartTimer` fourni, sinon Ouvrir ; Arrêter le chrono ; Rouvrir ; + Action · Modifier · ⋯ : Au
programme, Déplacer la tâche, Repousser l'échéance, Documents, Supprimer). Écritures ciblées `patchActionOf` /
`patchTaskFields`, structure par `saveProjectTasks`.
**Gantt projet** (refonte 2026-10, handoff `docs/specs/gantt-projet-2026-10/README.md`, 4 lots) : `gantt_screen.dart`
n'a plus d'AppBar ni de Scaffold (un seul en-tête = celui de la fiche), couleurs `kB*` ; axe de temps en logique
pure `lib/utils/gantt_axis.dart` (`GanttAxis` : plage lundi−7 j → +14 j couvrant toutes les tâches, `x(date)`,
mois, semaines calées sur les lundis, zoom 0,2–3) ; défilement à deux `ScrollController` (molette = défilement,
Ctrl/⌘ + molette ou pincement = zoom autour du curseur), en-têtes et colonne des libellés figés par overlays,
boutons Aujourd'hui / Ajuster au projet ; barres manipulables (glisser = dates, bord droit = échéance,
annulation) ; sections par phase repliables via `phaseSections()` (`utils/project_health.dart`) ; points des
blocs du programme via `FirestoreSync.fetchDailySchedulesRange`. Ne pas réintroduire `InteractiveViewer` ni
de thème clair.
Actions (lot 6) = `views/actions_view.dart` + `lib/utils/actions_logic.dart` (filtres Je suis / J'ai /
Domaine persistés en SharedPreferences, groupes par projet, Possible maintenant) ; CRUD des actions dans
`web/action_dialogs.dart`. `ActionsHubView` et `WebActionsView` ont été supprimés.
**Remis en ordre** (2026-11-07, maquette validée « Web Actions, remis en ordre », lot 1) : plus de colonne de filtres à gauche ni de
colonne Engagements / Routines à droite (elles vivent dans Cette semaine et Aujourd'hui). En-tête = une phrase (`_pageHeader`, `_counts` :
ouvertes · au programme · visées aujourd'hui · en retard · à re-viser), recherche dans les titres (`_query`, dans `_filter`), « + Action »
(action simple) ; dessous, les filtres en UNE ligne de menus (`_filterBar`, `_menuPill` : Je suis · J'ai · Domaine · Pour · En retard
seulement, ✕ pour effacer, mêmes préférences qu'avant) et « En pause · n » ; la liste prend la page.
**Par urgence** (lot 2, vue par défaut, bascule « Par urgence | Par projet » de l'en-tête, `_viewSwitch`, `web.actions.by_urgency`) :
`_urgencyCard` range chaque action ouverte (filtres compris) dans la PREMIÈRE section qui la retient — AU PROGRAMME AUJOURD'HUI (bloc à
faire du jour qui la vise, « bloc HH:MM ») · VISÉES AUJOURD'HUI · EN RETARD · À RE-VISER (ambre) · CETTE SEMAINE (date de travail à
7 jours) · ENSUITE · UNE PAR PROJET (projets dont rien n'est encore listé) · SANS PROJET ; 6 lignes par section puis « + n autres » ;
ligne `_entryRow` (« Projet › Tâche » au-dessus du titre, état, étapes, estimation). « Par projet » = l'ancienne liste.
**Panneau d'action** (lot 3) : un clic sur une action (les deux vues, Possible maintenant, À venir, actions simples) l'ouvre dans un
panneau de 420 px à droite (`_actionPanel`, `_selectedId`, relue par son id à chaque dessin `_selectedEntry` ; re-clic = fermer) : chemin
complet (dossier › projet › tâche), titre, puces (faite · chrono en cours · bloc · ☀ jour visé · ⚑ échéance · estimation et temps passé
`spentByAction` · contextes), ÉTAPES cochables (`setChecklistItem`) + « + Ajouter une étape » (`addChecklistItem`), DÉTAIL (`note`) ;
en bas « Lancer le chrono » (activité liée de l'action, sinon du projet, sinon la porteuse ; ferme le chrono ouvert, `_startEntryChrono`)
ou « Arrêter le chrono », « Action faite » (`setActionDone`, « Annuler ») ; liens Viser demain (annulable) · Modifier (le dialog
d'avant, aussi derrière ⋯) · Ouvrir le projet. Écritures `patchActionOf` / `updateOwnActions`.
**Captures à trier** (lot 4) : bandeau « n captures à trier en actions · Trier › » en tête de la liste (`_capturesBanner`,
`streamCaptures`, statut `pending`) → `web/capture_triage_dialog.dart` (`showCaptureTriageDialog`, même geste que la feuille mobile :
une capture à la fois, titre retouchable, Dans un projet (projet › tâche ou « Au fil de l'eau » `flowTaskOf`, `saveProjectTasks`) ·
Action simple (activité-temps, `addOwnActionToActivity`), Créer l'action · Passer · Supprimer ; la capture passe `processed` avec la
trace « → action … »). « Nouveau projet » depuis une capture reste au mobile.
⚠️ Clé des docs `daily_schedules` = `ymdOf(d)` (`YYYY-MM-DD`, `utils/engagement_stats.dart`) — PAS
`yyyymmdd(d)` (`YYYYMMDD`, réservé à `habitProgress`).
Modèle (lot 0) : `ProjectTask.estimatedMin` / `TaskAction.estimatedMin` (null = 45 min / passe les
filtres) et `data/meta.weekCapacityMin` (`lib/utils/week_capacity.dart`). **Journée active** (2026-10) :
`data/meta.dayWindow {startMin, endMin}` (`DayWindow`, défaut 8 h → 22 h, réglable dans le dialog Capacité de
Cette semaine) ; seule la part des blocs dans cette fenêtre compte pour la charge, « journée bloquée » (≥ 6 h) et
les créneaux proposés (`activeMin`, `week_planner.dart`) ; `plan_day` (serveur) y prend ses heures par défaut.

**Règles de décision** :
- Privilégier ce qui renforce la boucle coaché → données d'exécution → coach.
- Zéro double saisie : toute donnée montrée au coach vient de l'usage normal de l'app.
- Partage coach-coaché : consentement explicite, granulaire, révocable (RGPD par conception).
- Interface 100 % français ; cible particuliers + entrepreneurs/indépendants francophones.
- Pricing cible : app 9,90 €/mois ou 79 €/an · app+coach 49-69 €/mois · licence coach 29-39 €/mois.

---

## Workflow PR (important)

L'utilisateur **merge chaque PR dès qu'elle est créée**, pour la tester aussitôt
(prototypes via routes cachées `?proto=…`). Conséquences pour Claude :

- **Toujours `git fetch origin main` puis brancher depuis `origin/main` à jour**
  juste avant de créer une PR (le main a souvent bougé entre deux PR).
- **Une PR = une seule fonctionnalité**, et ne committer **que les fichiers
  réellement modifiés** pour elle — ne jamais embarquer une version périmée d'un
  fichier déjà modifié par une autre PR mergée (sinon on l'annule).
- Si des commits sont poussés **après** que la PR a été mergée, ils deviennent
  orphelins : refaire une **PR propre** depuis `origin/main` (n'inclure que les
  fichiers voulus).
- **Claude merge lui-même ses PR** (accord user 2026-10-30) dès que la CI est verte, sans conflit ni
  commentaire de revue ouvert : merge simple, jamais de force-push, puis il le signale.
- **Un merge sur `main` = un déploiement** : `deploy-web-functions.yml` met en ligne le web ET les Cloud Functions,
  personne n'a de commande à lancer. **Seules les règles et index Firestore restent manuels** (`firestore.rules`,
  `firestore.indexes.json`) : Claude le rappelle à chaque merge qui y touche (GitHub › Actions › « Deploy Web +
  Functions » › Run workflow › `firestore`, ou `firebase deploy --only firestore:rules,firestore:indexes`). Autre cas à
  signaler : une PR qui RETIRE une Cloud Function fait échouer le déploiement des fonctions tant que l'utilisateur ne
  l'a pas relancé à la main avec `functions` et « allow_deletions » coché. Les « ⚠️ `firebase deploy --only
  functions` » notés ailleurs dans ce fichier datent d'avant : ne plus les rappeler.
- **La CI d'une PR** (`pr-build.yml`) : analyse, tests et compilation web si `lib/`, `test/` ou le pubspec changent ;
  compilation et tests du serveur si `functions/` change. Un nouveau test serveur doit être ajouté à la liste du script
  `test` de `functions/package.json`, sinon il ne tourne pas.

---

## Stack

- **Flutter** `>=3.0`, Dart `>=3.0`
- **Firebase** : Auth (Apple Sign-In + anonyme), Firestore, Cloud Functions (Node 22, 2nd Gen — Node 20 décommissionné le 2026-10-30)
- **State management** : `AppLogic` (ChangeNotifier) + `FirestoreSync` pour la persistance
- **Plateforme web** : compilée séparément (`lib/web/`), hébergée sur Firebase Hosting
- **MCP** : serveur remote (Cloud Function) + serveur local stdio (`mcp-server/index.js`)

---

## Structure `lib/`

```
lib/
├── models.dart          — tous les modèles de données (AppState, Activity…)
├── app_logic.dart       — logique métier centrale (ChangeNotifier)
├── firestore_sync.dart  — lecture/écriture Firestore, merge par ID
├── main.dart            — entrée app mobile/desktop
├── storage.dart         — persistance locale JSON (SharedPreferences)
├── notifications.dart   — notifications locales
├── pro_manager.dart     — gestion abonnement RevenueCat
├── web/                 — app web autonome (refonte 2026-09, thème vert sombre)
│   ├── web_home_screen.dart — shell : barre d'onglets (WebTab) + IndexedStack des vues + fiche projet hébergée
│   ├── web_shell.dart / theme_tokens.dart — barre du haut, menu ⋯, tokens kB*
│   ├── views/           — une vue par fichier : today, week, projects, project_plan, project_checklists,
│   │                      actions, library (documents + archives), orion
│   ├── gantt_screen.dart — onglet Vision (Gantt) de la fiche projet (Réalisation = views/project_checklists_view.dart)
│   ├── *_dialog.dart, tokens_panel.dart, vision_dialog.dart — dialogs partagés
│   └── …
└── widgets/             — sheets, tiles, vues partagées mobile
    ├── daily_schedule_view.dart  — timeline programme horaire (onglet Maintenant)
    └── …
```

---

## Modèles clés (`models.dart`)

| Classe | Collection Firestore | Notes |
|--------|----------------------|-------|
| `Domain` | `domains` | Domaine de vie (Santé, Travail…) |
| `Activity` | `activities` | Tracking temps (`type: time`) ou fréquence (`type: habit`) ; `ownActions: TaskAction[]` = actions propres (sans tâche/projet), chrono ciblé via `Session.actionId` |
| `TaskAction.checklist` | (embarqué) | Micro-actions `ChecklistItem[] {id,title,done,doneAt}` (3ᵉ niveau projet → tâche → action → item), cochées pendant un bloc du programme. **Règle : dernier item coché = action faite ; décocher rouvre** (UI web + `mark_checklist_item`). Vide = pas de checklist. |
| `DayBlock` | `blocks` | Blocs de journée (Matin, Midi, Soir…) |
| `Session` | `sessions` | Session de temps loggué |
| `HabitHit` | `habitHits` | Incrément de routine |
| `Project` | `projects` | Projet Gantt (phases + tasks embarquées) ; `parentProjectId?` = hiérarchie (null = racine, adjacency list, arbre reconstruit côté client) |
| `StrategicObjective` | `strategic_objectives` | Objectif lié à un projet Gantt |
| `Document` | `documents` | Programmes HTML, briefs, livrables |
| `ApiToken` | `api_tokens` | Tokens Bearer pour le MCP |
| `AssistantMessage` | `assistant_messages` | Messages planifiés de l'assistant IA |
| `ScheduleBlock` + `DailySchedule` | `daily_schedules` | Programme horaire journalier (voir ci-dessous) |

Structure Firestore : `users/{uid}/{collection}/{id}` — toujours.
Exception `daily_schedules` : doc unique par jour — `users/{uid}/daily_schedules/{YYYY-MM-DD}`.

> **`DayPlanItem` supprimé** — le modèle Flutter, toute la logique associée, ET les anciens outils MCP
> `get_day_plan` / `add_to_day_plan` / `clear_day_plan` / `delete_action` ont été
> **entièrement retirés** (Cloud Functions + orion.ts). La collection Firestore `dayPlan` existe
> encore en base mais n'est plus lue ni écrite. Ne pas recréer de logique autour de `DayPlanItem`.
> Le scheduling est désormais géré par `DailySchedule` + les outils MCP `schedule_day` / `plan_day`.
> ⚠️ Le nouvel outil `plan_day` (agrégateur de contexte) est **sans rapport** avec l'ancien `plan_day` supprimé.

---

## Programme horaire (`DailySchedule`)

Un doc par jour : `users/{uid}/daily_schedules/{YYYY-MM-DD}`

```
DailySchedule {
  date: "YYYY-MM-DD",
  generatedBy: "claude" | "orion",
  generatedAt: timestamp,
  blocks: ScheduleBlock[]
}

ScheduleBlock {
  id, startTime ("HH:mm"), durationMin,
  title, category ("project"|"routine"|"personal"|"break"),
  projectId?, taskId?, activityId?, actionId?,   ← liens vers les objets existants
  status: "pending" | "done" | "skipped" | "deleted",
  doneAt?
}
```

`actionId?` = action ciblée par le bloc (action PROPRE d'une activité avec son `activityId`, OU
sous-action d'une tâche avec `projectId`+`taskId`). Lancer le bloc (▶) démarre un chrono **ciblé**
(`logic.start(activityId, taskId:, actionId:)` → `Session.actionId`).

**Soft-delete des blocs** : swipe dans l'app → `status: "deleted"` (jamais retiré du tableau).
`get_day_schedule` affiche les blocs supprimés avec `❌ [supprimé — ne pas recréer]` pour que
Claude ne les recrée pas lors d'une régénération.
**Sautés / déplacés hors de la vue** (B12, 2026-10) : le programme n'affiche que ce qui reste à faire ou ce qui a été
fait. Un bloc `skipped` (sauté, reporté, déplacé via `update_block {moveTo}`, non relisté par un `schedule_day` de
remplacement → trace `skipReason:"replanifie"`) sort de la vue, mobile et web, et ne laisse qu'un compteur discret
« 2 blocs déplacés · 1 sauté » (pied de liste mobile, en-tête de la carte web ; tap = liste : heure prévue, titre,
destination ou cause — `asideBlocks` / `asideLabel` / `asideDetail`, `utils/today_logic.dart`). Déplacé = `movedTo
{date, startTime, blockId}` sur l'origine (ou `skipReason:"reporte"`). Ces traces n'ont qu'un usage : check-in du soir
(« ↪ DÉPLACÉ → … » / « ❌ SAUTÉ (cause) ») et `estimate_accuracy`. Un miroir 📅 agenda ne se saute ni ne se déplace
depuis l'app (refusé par `update_block`) : il se déplace dans l'agenda.
**Annuler un bloc** (« pas disponible », 2026-10) : sans report ni déplacement — mobile : appui long → « Annuler le
bloc » ; web : « Pas disponible » dans « Modifier le bloc ». `skipped` + `skipReason: kSkipUnavailable`
(`"indisponible"`, `FirestoreSync.setBlockCancelled`) ; compté à part (« 1 annulé », `asideBlocks().cancelled`) et
**rétablissable** depuis la liste « Hors du programme ». Jamais sur un miroir agenda (`canCancelBlock`).

**Modifier un bloc ne lui retire rien** (2026-11-21, bug user : Sommeil — un rendez-vous d'agenda — passé à 23:00 depuis « Modifier
le bloc », puis disparu du programme). Trois causes en chaîne, trois correctifs : (1) la feuille mobile reconstruisait le bloc avec
ses seuls champs et perdait le reste, dont `gcalEventId` et le doc d'un bloc de la nuit → `editedBlock(base, …)`
(`utils/block_edit.dart`) repart du bloc et ne change que l'heure, la durée, le titre, la catégorie, le mode et la cible (changer de
projet lâche les cibles suivantes) ; (2) l'import, ne trouvant plus de miroir relié, en recréait un sous le même id `gcal-<événement>`
→ `relinkMirrors` (`functions/src/schedule_dedupe.ts`, appelé par `importGcalDay`) rend son lien au bloc et retire ses doubles ;
(3) deux blocs au même id cassaient la liste (une `GlobalKey` par id, la ligne disparaît) → `uniqueBlocks` dans `DailySchedule.from` :
un seul bloc par id à la lecture, le relié d'abord. En plus, un rendez-vous d'agenda retouché dans la liste (heure, durée, titre) est
poussé vers Google Agenda (`_pushMirror` de `daily_schedule_view.dart`, comme la frise) : sans ça la synchro suivante le remettait à
l'heure de l'agenda. Tout nouveau code qui réécrit un bloc part du bloc existant (`editedBlock` ou `{...ancien, ...nouveau}`), jamais
d'un `ScheduleBlock(...)` neuf.
**L'app fait foi sur un rendez-vous qu'on y retouche** (2026-11-21, demande user : « si je prends la peine de modifier dans mon
appli, c'est que le rendez-vous a été déplacé ») : un rendez-vous d'agenda dont l'heure, la durée ou le titre change dans l'app
mobile (liste : « Modifier le bloc », durée ; frise : glisser, tirer, renommer) est marqué `ScheduleBlock.gcalDirty` (écrit seulement
à vrai ; posé par `_saveBlock`, `updateScheduleBlockTime` et `updateBlockTitle`) puis poussé vers Google (`gcalUpdateEvent` →
`patchEvent`, qui lève la marque par `clearMirrorDirty`). Si l'envoi échoue, la marque reste et c'est l'import qui pousse :
`mirrorDirection(bloc, événement)` (`schedule_dedupe.ts`) = `push` (bloc marqué et différent : l'agenda suit) · `clear` (déjà
pareil) · `pull` (pas retouché ici : l'agenda fait foi, comme avant) · `none`. Un bloc que `relinkMirrors` vient de relier est marqué
aussi : il avait perdu son lien parce que l'app l'avait retouché. Un rendez-vous modifié dans Google sans retouche dans l'app arrive
toujours dans l'app. Pas concernés : le web (un rendez-vous n'y change pas d'heure) et `update_block` côté Claude (toujours refusé
sur un rendez-vous d'agenda).

**Outils MCP** :
- `get_day_schedule(date)` — lit le programme du jour
- `schedule_day(date, blocks[])` — crée ou remplace le programme (un bloc peut porter `actionId` → chrono ciblé). **Le vécu
  est immuable** (B10, 2026-10) : en mode remplacement, un bloc **fait**, un bloc sur lequel un **chrono réel** a tourné
  (`blockHasSession`, sessions du jour) et les tombstones (`skipped` / `deleted`) survivent (`isSettledBlock`,
  `schedule_dedupe.ts`) et un entrant qui les chevauche est écarté ; un bloc passé NON fait a sauté : non relisté, il est
  retiré. En mode `fill`, un entrant écarté dit **quel bloc occupe le créneau** (titre, heure, statut, id) et propose le
  prochain créneau libre **vers l'avant** à partir de max(maintenant, heure demandée) pour aujourd'hui, de l'heure demandée
  sinon, jamais depuis 00:00 (B11, `nextFreeSlot`) ; rien de libre ⇒ « aucun créneau de N min libre avant « Sommeil » 23:30 »
- `add_activity_action(activityId, title, context?, contexts?)` — crée une **action propre** (`Activity.ownActions`) sur une activité-temps, programmable ensuite via `schedule_day` (`activityId`+`actionId`)
- `mark_checklist_item(projectId, taskId, actionId, itemId, done)` — coche une micro-action ; `checklist` accepté sur les actions de `push_gantt` / `add_task` / `update_task` (string ou `{title, done?}`, ids préservés au re-push)
- `link_action_to_activity(projectId, taskId, actionId, activityId)` — associe une sous-action de tâche à une activité-temps (`TaskAction.linkedActivityId`) → chrono ciblé. L'IA le **propose** quand une action n'est pas déjà liée et qu'une activité-temps du même domaine existe
- `delete_task(projectId, taskId, force?)` — supprime UNE tâche (et ses actions) comme « Supprimer la tâche » de l'app ;
  libère les blocs À VENIR qui la visent (`deleted`), le vécu ne bouge pas ; tâche principale de séance refusée sans
  `force` (logique pure `functions/src/task_delete.ts`). Garder une trace = `update_task_status skipped`
- `update_action(activityId? | projectId+taskId, actionId, title?, contexts?, addContexts?, removeContexts?, estimatedMin?,
  clearEstimate?, linkedActivityId?, done?, delete?)` — retouche UNE action existante (propre d'une activité ou sous-action de
  projet) sans réécrire les autres ; `done:true` coche aussi la checklist. Logique pure `functions/src/action_patch.ts`.
  Préférer à `update_task` (qui remplace toutes les sous-actions) pour une modification ponctuelle
- `estimate_accuracy(days?, limit?)` — **estimé vs réel** : temps réel = sessions de chrono ciblées (`actionId`,
  tâches via `taskId`), facteur médian réel/estimé sur les actions terminées + par contexte / porteur, actions en cours
  au-delà de l'estimation, actions travaillées sans estimation. `plan_day` en inclut un résumé et demande d'estimer
  (avec ce facteur) puis de poser `estimatedMin` sur toute action programmée sans estimation. Logique pure
  `functions/src/estimates.ts` ; côté app `lib/utils/time_spent.dart` (« ⏱ … passées » : Actions mobile, Réalisation web).
  Handoff `docs/specs/estime-vs-reel-2026-10/README.md`
- `list_sessions(from, to?, activityId?, anomaliesOnly?)` / `delete_sessions(sessionIds)` / `update_session(sessionId, startAt?, endAt?, activityId?)`
  — audit des sessions de chrono (total compté vs temps réel sans chevauchement, doublons, chevauchements, sessions
  longues, chronos ouverts) et correction en **suppression douce** (`deleted:true` ; `update_session` = tombstone +
  nouvelle session). Logique pure `functions/src/sessions_audit.ts` ; toute lecture serveur de stats passe par
  `liveSessionDocs()`. Côté app, `FirestoreSync.mergeSessions` : un remote supprimé ou fermé gagne sur une copie
  locale ouverte (fin des chronos « ressuscités » → semaines > 168 h)
- `update_domain(domainId, name?, goalMinDay?, autoGoal?, colorValue?)` — retouche un domaine (renommage sûr : tout
  référence le domaine par id) ; la fiche intention / minimum vital reste dans `save_domain_definition`, qui ne renomme
  jamais. **Retouches unitaires** (2026-10) : `update_task {description}` (`""` = effacer), `update_project {phases:[{id,
  label?, color?, startDate?, endDate?}]}` (par id, jamais d'ajout / suppression : `push_gantt`), `update_project {linkedActivityId}` (activité-temps liée, `""` = délier), `update_block(date,
  blockId, title?, startTime?, durationMin?, category?, status?, skipReason?, delete?, projectId?, taskId?, activityId?,
  actionId?)` (`""` sur un lien = le retirer ; `status:"skipped"` + `skipReason` ou `delete:true` libèrent le créneau d'un
  bloc passé non fait ; `moveTo {date, startTime}` = déplacement ATOMIQUE (copie à destination, origine tracée
  `movedTo`, refusé si le créneau est occupé) ; le reste du programme est intact)
- `log_mood(kind: elan|effort|mood, value, moment?, blockId?, date?)` — **pointage d'état** (lot 2 badges, 2026-10) : élan avant
  (1 Flemme → 5 Lancé, un par créneau matin / aprem / soir du jour vécu), effort après un bloc (0 Facile · 1 Juste · 2 Dur),
  humeur du jour (0 Bas · 1 Neutre · 2 Bon) → `users/{uid}/mood_marks`, même donnée que l'app (`models/mood.dart`,
  `AppLogic.logMood`). Seulement quand l'utilisateur DIT son état. `get_user_context` (donc `plan_day`) porte un bloc
  `elan` : résumé 7 j (élan moyen, pointages, fenêtres de flemme gagnées, taux de discipline, efforts). Logique pure
  `functions/src/elan.ts` ↔ `lib/utils/elan_logic.dart` (**garder alignés**)
- **Historique des changements d'élan** (2026-10) : chaque changement de mode est un pointage ; un changement < 5 min
  après le précédent du même jour vécu le REMPLACE (`kElanCorrectionMin`, correction d'un clic ; `logMood` supprime le
  document remplacé via `deleteMoodMarks`). `dedupeMoodMarks` (`utils/elan_logic.dart` ↔ `functions/src/elan.ts`,
  **garder alignés**) applique la règle à la lecture (fusion, fenêtres, flux web) ; effort = un par (jour, bloc), humeur =
  un par jour. Moyennes **pondérées par le temps tenu** (`ElanMarkView.minutes`, `ElanDay.mean`, `elanMetrics.mean`,
  `elanSummary.mean`), « créneaux pointés » (`slots`, 3 par jour max) pour Baromètre et les en-têtes, bande horaire du
  jour calculée par quart d'heure (`elanTimeline`, `ElanDayStrip` dans la feuille du mode), valeur DOMINANTE par créneau
  (`todayElanSlots`, `changes`). Rien n'est échantillonné.
- **Voir son élan** (2026-10, maquette « Élan visible », `lib/utils/elan_view.dart`) : `todayElanSlots` (matin · aprem · soir :
  valeur, heure, choses faites dans la fenêtre), `hardestBucket`, `elanMonth` (30 derniers jours : moyenne, jours de flemme
  et gagnés, en forme, série de pointages, `previousMean` sur les 30 d'avant → `trendLabel`), `weeklyMeans`. UI = la
  **feuille du mode** (`showModeSheet(context, logic, badges:)`, `widgets/mode_sheet.dart`) : trois postures en tête, puis
  AUJOURD'HUI, CETTE SEMAINE (`ElanWeekGraph` : un point par pointage, anneau vert = fenêtre de flemme gagnée, COURBE de la
  moyenne glissante sur 7 jours depuis le 2026-10-31 — `rollingElanMeans(days60, 7)`, `utils/elan_view.dart` : chaque jour = moyenne
  pondérée des 7 jours qui finissent ce jour-là), FACE À LA FLEMME, 30 DERNIERS JOURS (`ElanMonthGrid`, tap = le jour) + 3 chiffres + TENDANCE, CE QUE ÇA VAUT
  (Marée haute, Vent contraire, Malgré tout, Baromètre). Programmes via `BadgeCenter.schedules` quand il est passé, sinon
  61 jours relus. **Pilule du mode** (`ModePill`, barre du haut mobile + carte MAINTENANT ; `WebModePill` web, visible
  dès qu'un pointage existe) = mode + traînée `ElanTrail` des trois créneaux du jour (`todayElanValues`). Stats : ligne
  « Élan · 2,9 / 5 » (`_elanRow`, mini-courbe 7 j, tap = feuille) ; la carte « Élan & discipline » n'est plus dans la
  fiche Ma semaine (elle reste sur le web).
- `list_badges()` / `hunt_badge(action: set|remove, badgeId, tier?, targetDate?)` — **badges et chasse** (lot B,
  2026-10) : le deck est calculé par l'APP (`lib/utils/badges_logic.dart`, `BadgeCenter`) qui dépose un instantané dans
  `users/{uid}/data/badges` à chaque recalcul ; le serveur ne recalcule rien (`functions/src/badges_mcp.ts`). Chasses dans
  `data/meta.badgeHunts` (3 max, palier restant, jamais posées sans accord explicite). `get_user_context` porte un bloc
  `badges` (compteur, dernier obtenu, chasses, paliers proches).
- **Ce qu'il manque aujourd'hui** (badges, 2026-10, `lib/utils/badge_today.dart`) : `badgeToday(badge, TodayFacts)` → `BadgeToday`
  (enjeu `TodayStake` en jeu / à portée / tenu / perdu aujourd'hui / rien, chip, jauges fait / suffisant, `GapItem`s = routines
  nommées non atteintes, blocs à faire, pointer l'élan, minutes du rythme, reprise d'Enchaîner, relevés dus, notes de marge).
  Faits du jour vécu composés par `BadgeCenter.todayFacts()` ; section AUJOURD'HUI de la fiche badge (`showBadgeSheet(facts:,
  actions: BadgeTodayActions)` : +1 routine, Pointer, Ouvrir le bloc). Les compteurs restent sur les jours clos (`scoreDays`
  jusqu'à hier vécu) : la journée en cours n'est montrée que « pour l'instant ». `badgesInPlay(deck, facts)` = suites en jeu. **Fiche en direct** (2026-11-03, bug user : un +1 de la section AUJOURD'HUI incrémentait sans mettre la fiche à jour) : `showBadgeSheet(factsOf:)` relit les faits du jour à chaque dessin et la fiche écoute `AppLogic` (un « Annuler » du +1 la redessine aussi) ; album et feuille du mode passent `BadgeCenter.todayFacts`.
  **Impact du jour sur la jauge** : `BadgeToday.gain` (+1 des journées solides, dont le compteur ne voit que les jours clos)
  → trait jaune « atteignable ce soir » sur la jauge du badge (`BadgeView(todayGain:, todaySecured:)`, `BadgePainter.tick` /
  `provisional`) et segment jaune jusqu'au trait quand la journée tient (`gainSecured`) ; `dayDone / dayTotal` = « faisable
  du jour » (mini-barre des lignes En jeu / À portée de la galerie).
- `manage_contexts(action: list|add|rename|delete, context?, newContext?, detach?)` — contextes GTD : `list` (défauts +
  personnalisés `data/meta.customContexts`, usage ouvertes/faites, orphelins), `add`, `rename` (propagé à toutes les
  actions des projets et des activités, fusion si le nom existe), `delete` (tag orphelin conservé sauf `detach:true`). Les
  6 défauts sont fixes ; « Je suis @… » (`nowContexts`) est local à l'app. Logique pure dans `functions/src/contexts.ts`
- `plan_day(date?, startHour?, endHour?, syncToCalendar?)` — agrège user context + schedule existant + projets actifs en un appel ; retourne le contexte consolidé + workflow pour générer le programme et le syncer dans Google Calendar
- `plan_week(startDate?, syncToCalendar?)` — idem sur 5 jours ouvrés (défaut : lundi prochain)
- `sync_calendar(date?)` — lit le programme existant et retourne les instructions GCal précises (delete + create_event avec colorId et tag `source: productivitwo`)

**Vue Flutter** : `lib/widgets/daily_schedule_view.dart` dans l'onglet Maintenant. **Rafraîchi en direct** (2026-11-02, bug user) : la liste et la frise (`day_timeline_view.dart`) écoutent `AppLogic` (`_onLogic`, reporté après la frame si besoin) — un chrono lancé / arrêté redessine aussitôt le bloc en cours, même dans la feuille Programme, au lieu d'attendre le tick de la minute.
**Toucher un bloc de tâche** (mobile, 2026-10) : ouvre l'écran « bloc » (`widgets/block_work_screen.dart`, logique
`utils/block_work.dart`) — l'action visée (sinon la 1ʳᵉ ouverte) en avant avec ses étapes cochables, les autres actions
repliées, chrono, « Voir la tâche » (fiche), « Bloc terminé ». Bloc de séance (🎯 d'une intervention) → écran séance.
Routage dans `_openBlockSource` (`main.dart`).
**Retouches « action » mobile (2026-10, maquettes validées)** : écran bloc → bouton **« Étape suivante »** (coche l'étape
en cours de l'action en avant, « Ensuite : … ») ; arrêt d'un chrono sans tâche ni action (≥ 3 min, geste user :
`AppLogic.onUserStopped`, jamais au changement de chrono) → feuille **« Ces n min, c'était pour quoi ? »** avec les
actions probables de l'activité (`stopTargetCandidates` : programme du jour, puis échéance, jamais à venir ; 5 au plus) puis, depuis le 2026-11-01, les TÂCHES SANS ACTION des projets liés (`stopTaskCandidates` : rattache par `taskId` seul ; feuille défilante) ; Actions
→ pastille **« NOUVEAU »** + groupe « Arrivées aujourd'hui » pour les tâches qui démarrent le jour même
(`startsToday`) ; programme du jour, à partir de 18 h et 2 blocs passés non faits (hors miroirs) → encart **« Caser
les n demain »** (`blocksToCarry` / `showCarryCard`, annulable via `undoReportToTomorrow`) ; **miroirs récurrents** :
`upsertScheduleBlock` d'un miroir avec activité sans tâche retient `data/meta.mirrorActivities {mirrorKey(titre):
activityId}`, appliqué EN MÉMOIRE aux miroirs libres au chargement (`applyMirrorMemory`, après `linkMirrorsToSessions`
— la séance prime).
**Mode « Enchaîner »** (mobile, 2026-10, lot 1 ; proposition validée : file jusqu'à la fin du programme, débordement
= on laisse tourner et on propose, routines par accroche au lot 2) : bouton « Enchaîner · n choses jusqu'à HH:MM » sur
la carte MAINTENANT → `widgets/chain_screen.dart`, plein écran, une seule chose à la fois. File = logique pure
`utils/chain.dart` (`buildChain` : blocs à faire dont la fin n'est pas passée, dans l'ordre ; bloc de tâche → action
visée puis autres actions ouvertes, une **étape de checklist par écran**, dernière étape = action faite ; bloc de routine
→ carte compteur − x / y + (plusieurs +1 possibles avant « suivante », sautée si la routine est atteinte) ; bloc de séance → « Ouvrir la séance » ; rendez-vous / bloc perso →
carte « Fait ») ; `orderChain` (« Plus tard » = fin de file, « Pas aujourd'hui » = écarté). Le **chrono suit** le bloc
affiché (`onLaunch` du bloc à l'entrée, arrêt à sa sortie) ; bloc épuisé → `updateBlockStatus done` + écran de
transition (« Commencer », « Attendre HH:MM » / « Souffler 5 min » → reprise auto, « Sortir ») ; bloc qui déborde →
bandeau « Décaler la suite de N min » (`overrunMin`, `shiftFollowing` : jamais un miroir agenda) / « Laisser » ; « Sortir »
ou file vide → la session s'enregistre et l'écran se ferme (l'écran récap « SESSION TERMINÉE » est retiré le 2026-10-30, retour user : il ne servait à rien ; le bouton de fin s'appelle « Terminer ») ; l'écran reste allumé (`wakelock_plus`). **Session reprenable** (2026-10, `utils/chain_session.dart` ↔ `chain_session_store.dart`, SharedPreferences `chain_pending`) : sortir de l'écran met la session EN ATTENTE (`PendingChain` : compteur, faits, reportés, écartés, blocs épuisés, id de la `ChainRun`) ; MAINTENANT affiche « Reprendre l'enchaînement · n faites » tant que la journée vécue est la même et l'inactivité < 45 min (`isLive`) ; à la reprise, les blocs passés faits et les routines atteintes pendant la pause entrent dans le compte (`resumedDoneAts`) ; la `ChainRun` est réécrite avec le même id (`recordChainRun` upsert). Fin réelle = « Terminer la session » dans le récap, file vide, 45 min ou bascule. **Badge Enchaîneur** : une session compte dès 3 choses faites, sortie ou pas (`chainRunCounts`, paliers 5 / 20 / 50 `kChainTiers`) ; « Plein jour » garde seul la file vidée du premier au dernier bloc ; le récap dit « Session comptée · n choses » / « Encore k … ».
Complément d'Aujourd'hui, pas un remplacement. **Habillage refait** (maquette validée 2026-11-03 « Enchaîner, refait ») : monde à
lui comme Sniper et Guérilla — fond sarcelle `_cBg`, accent menthe `kChainAccent`, palette `_chainPal` ; en-tête « ⛓ ENCHAÎNER · k / n »
+ « Je m'arrête » (`_header`), piste en segments (`_track` : faites, en cours, à venir, groupées par bloc, routines en orange), anneau
200 px du reste du bloc, contexte en capitales menthe, titre 26 px, sous-ligne « étape k sur n · chrono sur … » (`_subLine`), cartes
LES ÉTAPES (`_stepLine`) et ENSUITE, UN gros bouton (« Étape faite », « Action faite »…) ; transition « Bloc fait » (coche, trois chiffres
tenues · faites · à suivre, carte BLOC SUIVANT · DANS n MIN, « Commencer maintenant », Souffler 5 min · Attendre HH:MM, lien « Terminer
l'enchaînement »). Fonctionnement inchangé.
**Segment « Actions · Routines »** (mobile, 2026-10, handoff Claude Design « Segment Routines Aujourd'hui », lot 1 — ⚠️ la pilule a été RETIRÉE au lot 4 « une carte, une fiche » : Routines et Objectifs sont deux lignes EN PARALLÈLE sous le programme, dont la fiche héberge les vues décrites ici) :
pilule en tête d'Aujourd'hui (`_segmentBar`, persistée `today_view_segment_routines`). Actions = l'onglet tel quel, où
« Le meilleur à faire » est remplacé par la ligne courte « Routines · 5 / 18 · 3 à faire ce matin → » (`_routinesLine`,
`RoutineDay.shortLine`). Routines = `widgets/routines_day_view.dart` : carte « Routine du moment » (anneau x / y du moment,
+1, −1 si ≥ 1 occurrence, « Pas maintenant ▾ » → plus tard dans le moment / report à un moment plus tard / pas
aujourd'hui ; cible atteinte par le +1 de la carte = la routine **reste en carte** (`_held`, série « Pompes » cible 1 → « ✓ 7 / 1
aujourd'hui »), « Suivante » passe à la file ; les lignes affichent « 7/1 » dès qu'on dépasse la cible ; à côté de la pilule
chrono : ⏱ minuteur (`timerMin` réglé = décompte direct, sinon choix de durée mémorisé ; via `onStartTimed`, routine cochée à
la fin) et réglages = `showRoutineSheet`) puis « La journée par moments » (moment courant ouvert, « Toute la journée » toujours ouverte, lignes coche /
−1 / +1). Logique pure `utils/routine_moments.dart` : le **moment** d'une routine = son `timeContext` effectif
(`effTimeContextOf`, réglé ou deviné) ramené à six cases (`momentKeyOf` : repas → midi, journée → toute la journée, rien →
libre) ; `currentMoment` (creux → suivant) ; `buildRoutineDay` → `RoutineDay` (`queue` = restées des moments passés puis
moment courant, « Pas maintenant » en fin ; `countOf`, `leftoverCountOf`, `laterMoments`). État du jour : « Pas
maintenant » = `nowSkippedByYmd` (ordre = ordre du report), « Pas aujourd'hui » = `nowDoneByYmd`, report à un moment =
`AppState.routinePushedByYmd` (`"id:moment"`, `AppLogic.routinePushed` / `setRoutinePushed`) — synchronisé dans `data/meta` depuis le 2026-10-30 (`_mergePushedByYmd` : le local prime par routine ; avant, perdu à chaque relance) — le `timeContext` n'est
jamais modifié par ces gestes. Ordre manuel dans un moment = `Activity.routineOrder` (null = après, par nom). **Routine répartie** (2026-10-30) : `Activity.splitMoments` (≥ 2 moments horaires ; fiche routine, section unique **« Moments »** depuis le 2026-10-30 — fusion de « Contexte horaire » et « Répartir » : Auto · Matin · Midi · Après-midi · Soir (un = placée, `timeContext` ; plusieurs = répartie, `timeContext` = le premier ; non quotidienne = un seul) · Toute la journée · Libre ; logique pure `pickedMomentsOf` / `toggleMoment`, aperçu « Répartie : 1 ce midi · 1 ce soir ») partage la cible du jour (`momentShareOf` : cible ÷ moments, surplus aux premiers, moment sans part ignoré) ; la routine reste dans le premier moment dont la part cumulée n'est pas atteinte et qui n'est pas fini, puis passe d'elle-même au suivant (un moment fini laisse son reste au suivant) ; `RoutineSlot.share` → « 7 / 10 ce matin » sur la ligne et la carte ; un report manuel prime. Vide = comportement d'avant. MCP : `splitMoments` (clés ou matin / midi / après-midi / soir, [] = retirer) sur `update_activity` et `create_routine` ; `get_user_context` et la liste des routines de `plan_day` disent « répartie : 10 le matin · 10 le soir » (logique pure `functions/src/routine_split.ts` ↔ `routine_moments.dart`, **garder alignés**) ; Claude propose, applique sur demande ou accord (⚠️ `firebase deploy --only functions`).
**Objectif du moment** (mobile, 2026-10, segment Objectifs d'Aujourd'hui, `widgets/objectives_day_view.dart` `_momentCard`) : carte en tête du segment sur le modèle de MAINTENANT / « Routine du moment » — UN objectif, UN geste. Logique pure `rankObjectiveMoments` (`utils/objective_day.dart`) : d'abord l'objectif désigné par la journée (bloc en cours ou chrono qui tourne pour lui), sinon le plus en retard sur son rythme hebdo (`weekPercent`, anneau « n % du rythme ») parmi ceux qui ont encore du travail aujourd'hui, puis relevé dû, puis prochaine action ; `ObjectiveMove` = running (Arrêter) · block (lancer) · time (chrono de l'engagement le plus en retard) · routine (+1) · reading (Noter un relevé → fiche) · nextAction (ouvrir) · none ; « Reste aujourd'hui : 25 min de X · 1 routine · bloc à 14:00 » (`remaining`), bouton « Fiche » = `showObjectiveTrajectorySheet`, pilule « 1 / n · suivant › » fait tourner les objectifs. Les cartes par objectif restent en dessous. **Enchaîner un objectif** : bouton « Enchaîner · n choses pour cet objectif » sur la carte → `showChainScreen(objective:)` (même écran Enchaîner, file `buildObjectiveChain` dans `utils/chain.dart` : routines non atteintes, blocs du programme encore à faire qui servent l'objectif, engagements de temps en retard sur le rythme du jour (bloc fabriqué `~obj-time/…` de la durée restante, chrono dessus), puis LA prochaine action de chaque projet (`~obj-task/…`, étapes une à une) ; rien n'est ajouté en plus de ce qui est déjà posé en bloc ; pas de session Enchaîner enregistrée, pas de « Caser demain » sur les blocs fabriqués ; **le chrono ne se lance jamais tout seul sur un bloc fabriqué** — bouton « Lancer le chrono » (`_chronoButton`, `_enterBlock` pose `_paused`), et un chrono lancé pour lui s'arrête quand la file le quitte).
**« Une carte, une fiche »** (mobile, 2026-10, handoff `docs/specs/une-carte-une-fiche-2026-10/README.md`, 5 lots) : chaque onglet = la *carte du moment* en tête (`widgets/moment_card.dart`, `MomentCard` : étiquette, anneau, titre, ligne d'état, UN bouton plein + « Fiche »), des *lignes* identiques (`widgets/status_row.dart`, `StatusRow` : barre fait / attendu avec repère « attendu aujourd'hui », chip ou écart aux paliers `palier_colors.dart`) — depuis le 2026-10-30 la **chip d'état est EN LIGNE** en tête de la sous-ligne (`StateChip(compact: true)`), le titre a toute la largeur (2 lignes max) ; la colonne de droite ne sert plus qu'à `trailing` / `delta`, et une *fiche* au tap (`widgets/fiche.dart`, `showFiche` + `FicheHeader` / `FicheTitle` / `FicheStep` / `FicheActions`, sections CETTE SEMAINE → DEPUIS LE DÉBUT → RÉSULTAT / PROCHAINE ÉTAPE → gestes). **Lot 1 livré = Projets** : `goals_view.dart` réécrit — PROJET DU MOMENT (`rankProjectMoments`, `utils/project_moment.dart` : séance à 7 j la plus proche, sinon le plus en retard sur son plan `projectPlan` = tâches faites / attendues à ce jour), lignes par projet, sections repliées À venir / En pause / Terminés / En veille, fiche `widgets/project_fiche_sheet.dart` (`showProjectFiche` ; le plan détaillé reste `showProjectSheet`, appui long sur la ligne). Le radar `week_radar_card.dart` n'est plus affiché sur mobile. **Lot 2 livré = Actions** (`actions_view.dart`) : carte ACTION DU MOMENT (`pickActionMoment`, `actions_logic.dart` : chrono en cours → bloc en cours → retard → programme du jour → prochain bloc → semaine → première ; geste = étape suivante / chrono / fait / arrêter), lignes `StatusRow` (barre des étapes, chip d'état, ▶), filtres derrière le bouton ⚙ « Filtrer » de l'en-tête depuis le 2026-10-30 (comme Projets : pastille = nombre actifs, feuille « Filtrer les actions » J'ai · Je suis · Domaine · Pour, `_filterButton` / `_openFilters`, redessinée via `_filtersTick` ; plus de ligne FILTRES dans la page), fiche d'action sur `showFiche` (ÉTAPES · DÉTAIL · ÉCHÉANCE · gestes). **Lot 3 livré = Stats** : `_buildDashboardBody` (main.dart) n'affiche plus que `widgets/week_stats_view.dart` (`WeekStatsView`) — carte MA SEMAINE (`weekSummary`, `utils/week_stats.dart` : engagements des objectifs, `engagedRoutineIds`, chrono de la semaine calendaire), lignes par domaine (`domainWeeks` : fait / minimum vital × jours écoulés, routines tenues ; tap = page du domaine), fiche « Ma semaine » qui reprend les anciennes cartes (jauges + courbe, Élan, temps, camembert, retards) via `weekDetails`. **Page domaine** (2026-10, `widgets/domain_page.dart`, `showDomainPage`, remplace les 1 300 lignes de `_showDomainDetail` ; `domain` null = toutes les activités / routines) : en-tête = ligne de Stats dépliée (minimum sur la fenêtre de budget, fait, attendu, routines tenues, `ExpectedBar`), segment Temps / Routines (carte ACTIVITÉ DU MOMENT RETIRÉE le 2026-10-30 : doublon de la tête d'À RATTRAPER), lignes `StatusRow` (moyenne 7 j / objectif par jour, barre fait / attendu, chip %, ▶ dans l'icône, appui long = reporter à demain / mettre en pause / supprimer), sections À RATTRAPER (< 95 % de l'attendu) · AU RYTHME · EN PAUSE repliée ; routines : À FAIRE · ATTEINTES avec − / + et 🔥 série, tap = `showRoutineSheet`. « + Nouvelle activité / routine » dans le titre de section (plus de bouton flottant). Courbe 60 j et heatmap partent dans la fiche d'activité. Renvoie `true` quand un chrono est lancé (la racine passe sur Aujourd'hui). **Fiche activité** (2026-10, `widgets/activity_fiche_sheet.dart`, `showActivityFiche`, remplace `_openActivitySheet` de main.dart et le fichier mort `activity_detail_sheet.dart`) : en-tête `FicheHeader` (pastille domaine, chip au rythme / à surveiller / en retard / en pause / domaine en veille, ligne minimum · 7 jours · engagée dans « … »), UN geste selon le mode (Chrono + ⏱ durées 5 → 45 · « 10 min, malgré tout » · « Deep work 90 min » présélectionné · « Arrêter »), CETTE SEMAINE / SUR 14 JOURS (`ExpectedBar` + une barre par jour via `timeByDayForActivity`), ENGAGEMENTS (`CommitmentProgress` de l'activité par objectif, tap = fiche trajectoire), ACTIONS (propres ouvertes + actions de projet liées, cocher, ▶ chrono ciblé, « + ajouter », « lier » = `linkedActivityId` via `patchActionOf`, 3 dernières faites avec chip de mode), DÉROULÉS repliés (éditeur, ▶ `startTemplate`), RÉGLAGES repliés (domaine, cible quotidienne, minuteur par défaut, « Mettre en pause jusqu'à… » / Reprendre, Renommer, Supprimer). DERNIERS CHRONOS (3 dernières sessions, tap = `openEditSessionSheet`, fonction de main.dart partagée avec « Dernières 24 h » : début, fin, activité, bloc, suppression) et TENDANCE repliée (moyennes 7 / 30 j, `MiniAvgLineChart`, heatmap 12 semaines). Les trois PR (page domaine, fiche lot 1, fiche lot 2) sont livrées. **Lot 4 livré = Aujourd'hui** : plus de segment Actions · Routines · Objectifs dans `today_view.dart` ; section EN PARALLÈLE sous le programme (`_parallelSection`) = ligne Routines (`RoutineDay.countAll`, `shortLine`) et ligne Objectifs (`rankObjectiveMoments`, relevés dus), tap = fiche `showFiche` hébergeant `RoutinesDayView` / `ObjectivesDayView` (`_openRoutinesFiche`, `_openObjectivesFiche`) ; `ObjectiveReadingsCard` n'est plus en tête d'Aujourd'hui. L'écran bloc (`showBlockWorkScreen`) est devenu une feuille `showFiche` à `FicheHeader` (▶ chrono, chip en cours / à HH:MM / fait). **Lot 5 livré = Objectifs + harmonisation** : `widgets/objective_moment_card.dart` (`ObjectiveMomentCard`, carte OBJECTIF DU MOMENT sur `MomentCard`, partagée par l'onglet Objectifs et la fiche Objectifs d'Aujourd'hui) ; `objectives_card.dart` = carte du moment + lignes `StatusRow` (temps investi avec repère) + « ARCHIVÉS · n » repliée avec Réactiver ; confirmation sur Archiver (fiche trajectoire) ; `ObjectiveReadingsCard` n'est plus affichée ; la carte Routine du moment est sur `MomentCard` (slots `detail` / `actions`). **Les 5 lots sont livrés.**
**Mur des projets** (2026-10, maquette validée « Mur des projets », largeur des briques ÉGALE, le plan d'action à part est
remplacé par le projet déplié sur place au lot 2) : UNE brique répétée à trois profondeurs — projet = rangée de briques (une par
tâche, remplie par ses actions), tâche = rangée (une par action, remplie par ses étapes), action = points (un par étape). Logique
pure `utils/progress_bricks.dart` (`BrickState` done · started · late · running · todo · upcoming, `projectBricks` / `taskBricks`
→ `BrickRow` avec `expected` = trait « attendu aujourd'hui », `taskFill` / `actionFill`, `runningTargets`, `wallDigest`,
`behindLabel`) ; widgets `widgets/progress_bricks.dart` (`ProgressBricks` painter, tap sur une brique = index ; `StepDots`).
**Lot 1 livré** : onglet Projets mobile (`goals_view.dart`) = trois chiffres (`_digest` — retirés le 2026-10-30 à la demande
de l'user ; `wallDigest` reste en logique pure), carte du moment avec la rangée en détail, lignes `_wallRow` (nom · k / n · écart au plan, briques, prochaine action ; tap brique = fiche de la tâche) — projet dans un
dossier (2026-10-30) : « 📁 Chérubins › » en petit sur la ligne du compteur, le nom du projet seul dessous, pleine largeur.
**Lot 2 livré** : le **projet déplié sur place** remplace le plan d'action — `showProjectSheet` (`project_sheet.dart`, appui long
sur une ligne de Projets, « Déplier le projet » dans la fiche projet) garde l'en-tête éditable (titre, domaine, dates, activité
liée, phases, ajouter tâche / phase, documents) mais sa rangée de briques tient lieu de barre (tap sur une brique = déplie cette
tâche) et chaque tâche est une `WallTask` (`widgets/wall_task.dart`) : titre · k / n · état + rangée des actions ; tap = ses
actions (points des étapes, chip, cocher = `setActionDone` + `patchActionOf`) ; tap sur une action à étapes = ses étapes
cochables (`setChecklistItem`), sans étape = fiche d'action ; ↗ / appui long = fiche de tâche ; l'ancien `_TaskTile` est retiré
(« Au programme » reste dans le ⋯ de la fiche de tâche). **Ajouter une action en place** (2026-11-02, retour user) : la tâche dépliée finit par un champ « + Ajouter une action » (`WallTask.onAddAction` → `_addActionTo`, `project_sheet.dart` : titre seul, `defaultEstimateFor`, `saveProjectTasks`, SnackBar « Annuler ») ; une tâche sans action se déplie aussi au tap pour l'afficher (fiche par ↗ ou appui long).
**Lot 3 livré** : la rangée de briques de la TÂCHE (une par action, remplie par ses étapes) sous l'en-tête de la fiche de tâche
mobile ; sur le web, la colonne « avancement » du tableau Projets (`views/projects_view.dart`) est la rangée de briques du
projet (tap sur une brique = fiche projet sur cette tâche). **Les 3 lots sont livrés.**
**Viser une brique** (retour user 2026-10) : sous `kBrickMinTapWidth` (26 px) par brique, le tap ouvre le **sélecteur**
`showBrickPicker` (liste des briques avec carré d'état, titre, k / n, état, séparateur « attendu aujourd'hui ») ; appui long =
toujours le sélecteur ; aide « Touche une brique… » une fois dans Projets (`bricks_hint_seen`) et sous la rangée de la feuille projet.
**Tap = projet déplié** (retour user 2026-10) : dans Projets, le tap sur une ligne ouvre le projet déplié en **pleine page**
(`showProjectSheet`, `initialChildSize: 1.0`, tâches ET actions faites masquées par défaut — « Afficher les faites · n » / « n faites » les ramènent —, description derrière un bouton discret
« Détail ») ; l'appui long ouvre la fiche projet (`showProjectFiche`). `_ExpandableDescription` (« voir plus ») est retiré.
**Un seul niveau dans Projets** (retour user 2026-10, « perdu entre les niveaux ») : la carte PROJET DU MOMENT, ses briques, les
lignes et leurs briques mènent TOUS au projet déplié (`_openPlan(p, taskId:)`, la tâche visée dépliée) ; « Déplier » remplace
« Fiche » sur la carte ; ▶ lance le chrono si une activité est liée, sinon ouvre le projet déplié sur la tâche de la prochaine
action. La fiche projet ne s'ouvre plus que par appui long sur une ligne ; la fiche de tâche depuis le projet déplié (↗).
**Cartes du moment, grammaire de Projets** (maquette validée « Cartes du moment », 2026-10) : chaque carte du moment suit les
cinq couches de PROJET DU MOMENT — étiquette + pilule · anneau + UNE ligne de contexte + titre · un **visuel** pleine largeur à la
place d'une sous-ligne dense (`MomentCard.visual` + `MomentLegend`) · UN bouton de deux ou trois mots sur toute la largeur · une
ligne de liens discrets (fiche · geste secondaire `chainLabel` · « ⋯ Autres » = feuille `showMomentActions` des gestes rares,
`MomentCard.moreActions` de `MomentAction`). Le bouton contour « Fiche » à côté du bouton plein n'existe plus. **Lot 1 livré** :
squelette + ACTION DU MOMENT (sous-ligne = échéance · estimation ; `StepDots` + légende « Étape en cours : … · ⏱ · @contextes » ;
« Étape faite » ; Autres = Chrono · Fait · Caser · Ouvrir le projet). **Lot 2 livré** : ROUTINE DU MOMENT (`routines_day_view.dart`) — un point par routine du moment (atteinte pleine, en avant cerclée),
légende « Les routines ce matin · X en cours · n restent », sous-ligne « 0 / 1 aujourd'hui · ensuite Y », bouton « +1 » (« Suivante »
quand la cible vient d'être atteinte), lien « Enchaîner · n », Autres = −1 · Chrono · Minuteur · Plus tard / moments suivants · Pas
aujourd'hui · Réglages ; la pilule chrono n'apparaît que si un chrono tourne. **Lot 3 livré** : OBJECTIF DU MOMENT (`objective_moment_card.dart`) — les morceaux du jour en briques violettes (`_pieces` : temps
engagés fait / attendu, routines compte / cible, blocs, relevé dû ; `ProgressBricks(accent:)`), légende « Aujourd'hui : … », sous-ligne =
état du rythme · relevé dû, boutons courts (Arrêter · Lancer · HH:MM · Chrono · n min · +1 · X · Noter un relevé · Ouvrir l'action),
lien « Enchaîner · n », Autres = Bloc de 90 min · relevé · chronos des autres temps · +1 des autres routines · prochaines actions.
**Lot 4 livré** : MA SEMAINE (`week_stats_view.dart`) — titre = « k / n au rythme », sous-ligne « attendu à ce jour · chrono · mode »,
sept barres par jour (`WeekSummary.dayHits`, `weekDayHits` dans `utils/week_stats.dart` : occurrences des routines engagées, jour courant
cerclé), légende « à rattraper : n », bouton « Détail », lien « Élan · 2,9 / 5 » (feuille du mode ; la section « ÉLAN · CETTE SEMAINE »
et `_elanRow` sont retirées), Autres = Mode du jour · Gérer les domaines. **Lot 5 livré** : MAINTENANT (`now_card.dart`, carte sur mesure) — titre = l'ACTION du bloc quand il en vise une (`blockWork`), contexte
« Projet › Tâche », sous-ligne « étape : … » ou « bloc 14:00 → 15:00 » ; visuel `_dayStrip` = la journée en blocs (largeur = durée, faits
pleins, bloc en avant marqué d'un trait, légende « le 3ᵉ est en avant · 3 après · jusqu'à 18:00 ») ; bouton principal inchangé (Lancer /
Commencer / « 10 min, malgré tout » en Flemme / Terminer + Pause / Arrêter / Bloc ▾) ; lien « Enchaîner · n » / « n petites choses » /
« Reprendre · k faites » (`_chainLink`) ; « ⋯ Autres » = Lancer sans minuteur ou 10 min malgré tout, Fait, Deep work 90 min, Enchaîner
tout, Voir la source ; « Ton élan, là ? » passe sous les liens ; **bloc Sommeil** (2026-11-07, retour user : une fois les autres blocs faits, MAINTENANT proposait « Marquer fait » sur le Sommeil, qui finit le lendemain) : « Je vais me coucher » (`NowCard.onGoToBed` → `_goToBed`, chrono Sommeil) puis « Je me lève » pendant (arrête le chrono, le bloc se règle le lendemain par le chrono) ; le dépliant « Étapes de la session » (`NowSessionPanel`) est retiré le 2026-10-30 (toujours vide). **Les 5 lots sont livrés.**
**« Titre d'abord »** (maquette validée 2026-10-30, `MomentCard`, TOUTES les cartes du moment) : le titre prend toute la largeur
(21 px, 18 au-delà de 60 car.), UNE ligne de contexte dessous = `context_` · `sub` (3 lignes max, jamais d'ellipse du titre),
puis l'anneau en MINIATURE (`MomentRing(size: 30, stroke: 5)`, sans texte dedans) avec « ringBig ringSmall » en minuscules à côté,
puis le `visual` et la légende. Plus de gros anneau à gauche. ACTION DU MOMENT : `sub` = ☀ visée · estimation · contextes
(l'échéance n'apparaît qu'une fois, dans la pilule), légende de progression = étape en cours · ⏱ passé. MAINTENANT
(`now_card.dart`, carte sur mesure) n'est pas concernée.
**Gestes rares en icônes** (2026-10-30) : « ⋯ Autres » est remplacé par `MomentActionIcons` (`moment_card.dart`) — ronds de
`kMomentIconBtn` (42 px) aux icônes DISTINCTES (infobulle = libellé · indice), **sur la même ligne** que la fiche et le geste
secondaire : un `LayoutBuilder` garde ≥ 120 px au geste secondaire (≥ 150 px au lien « Enchaîner » de MAINTENANT) et met autant
de ronds que la largeur permet (`maxInline`, 5 au plus, « ⋯ » compris) ; le reste derrière « ⋯ » → `showMomentActions`. Toutes les cartes du moment et MAINTENANT (`now_card.dart`). **Bouton fiche en icône** (2026-10-30) : `MomentCard.ficheIcon` → bouton rond 52 px (icône seule, `ficheLabel` en infobulle) ; « Détail » = `Icons.description_outlined` sur Action, Objectif, Bloc et Projet (Projet : icône = fiche, bouton « Projet » = projet déplié).
**« Une liste, un seul bloc ouvert »** (maquette validée 2026-10-29, `widgets/moment_item.dart`) : la ligne et la carte du moment
sont deux états du MÊME item (`MomentItem(open, collapsed, expanded, onToggle, onLongPress)`), un seul ouvert par page
(`OpenItem` : le premier du classement par défaut tant que rien n'est touché, puis le choix de l'utilisateur, y compris aucun ;
retoucher le bloc ouvert le referme ; `settle` recale le défilement pour que la ligne touchée ne bouge pas). Trois gestes partout :
**tap = explorer** (ouvrir sur place, rien ne part), **bouton plein = lancer**, **lien = feuille**. Plus de carte du moment à part ni de
doublon dans la liste. **Lot 1 livré = Projets** (`goals_view.dart`) : `_item` = `_wallRow` repliée / `_momentCard` ouverte (étiquette
PROJET DU MOMENT · PROJET · PROJET À VENIR, pilule séance ou écart au plan, liens « Projet » = projet déplié · « Détail » = fiche), appui long = fiche ; la ligne repliée est UN seul geste (ses briques ne sont plus tappables, elles le restent dans le bloc ouvert) ; la pilule
« 1 / n · suivant » disparaît. **Arrivée sur Projets** (retour user 2026-10-30) : tous les projets repliés (`defaultId: null`, `OpenItem.reset()` à chaque retour sur l'onglet via `GoalsView.visible`) ; plus de filtres dans la page : bouton ⚙ « Filtrer » (pastille = nombre actifs) dans la barre « Projets » → feuille « Filtrer les projets » (Domaine · Pour, Tout effacer) ; « n masqués » dans le compteur de la barre. **Tap = la feuille** (retour user 2026-10-30) : Projets et Actions n'ouvrent plus de bloc sur place (`MomentItem(open: false)`) — dans Projets, tap = projet déplié (`showProjectSheet`, retour user 2026-10-30), appui long = fiche projet (`showProjectFiche` : prochaine action en page focus, décisions, actions) ; dans Actions, tap = page focus (`_openFocus`), appui long = feuille d'action, et les gestes de l'ancienne carte (Détail de l'action · Fait · Viser un jour · Caser dans le programme · Ouvrir le projet) sont derrière le ⋯ de la barre de la page focus (`showActionFocusScreen(moreActions:)`). `_momentCardFor`, `_pickMoment` (Actions) et `_momentCard`, `_startNext`, `_openBrick` (Projets) sont retirés. `MomentCard.chainIcon` (null = lien texte seul). **Lot 2 livré = Actions** (`actions_view.dart`) : plus de carte ACTION DU MOMENT en tête ; `_pickMoment` désigne l'action du moment
(item ouvert par défaut), chaque `_entryTile` = `MomentItem` (ligne `StatusRow` repliée sans ▶ ni chevron, bloc `_momentCardFor`
ouvert : étiquette ACTION DU MOMENT · ACTION EN RETARD · ACTION, pilule d'état, liens « Détail » = feuille d'action · « Projet » =
projet déplié sur la tâche) ; glisser droite / gauche et la coche restent sur la ligne ; appui long = feuille d'action. **Lot 3 livré = Objectifs + Routines** : `rankedObjectiveMoments(logic, objectives)` partagé ; `ObjectiveMomentCard(objectiveId:)` =
bloc ouvert d'UN objectif (étiquette OBJECTIF DU MOMENT / COUP EN COURS si premier, sinon OBJECTIF / COUP, pilule « n % du rythme »,
lien « Détail ») ; `objectives_card.dart` : plus de carte en tête, chaque `_row` = `MomentItem` (appui long = éditer). Routines
(`routines_day_view.dart`) : plus de carte en tête, chaque ligne des sections par moment = `MomentItem` (clé `moment/id`, padding
zéro), bloc ouvert = `_momentCard(pal, day, slot)` (étiquette ROUTINE DU MOMENT si c'est la routine en avant, sinon ROUTINE CE
MATIN…), défaut = la routine en avant de la file ; le nom de la ligne n'ouvre plus la fiche (appui long). **Bloc ouvert = la routine seule** (retour user 2026-10-30, plus de doublon avec l'en-tête de section) : étiquette ROUTINE DU MOMENT / ROUTINE, pilule « atteinte » seulement, anneau = SA progression (part du moment si répartie, sinon jour ou 7 j), contexte domaine · « restée ce matin », plus de pilule du moment, plus de points des routines du moment ni de légende ; l'en-tête de section porte le moment, sa fenêtre (tap = `showMomentsEditor`) et son compte ; « Enchaîner les n routines … » est sur sa propre ligne sous l'en-tête du moment courant (dans l'en-tête, il écrasait la fenêtre). **Faites à part** (2026-10-30, comme le lanceur) : les sections par moment ne listent que ce qui reste à faire (une section sans rien à faire disparaît, sauf le moment courant) ; les routines atteintes ou « pas aujourd'hui » vont dans « Faites · n » replié en bas (`_doneSection`, `_isDone` ; la routine gardée en carte après son +1 reste à sa place jusqu'à « Suivante »). **Reporter à un moment** (« Reporter à ce soir », flèche des gestes rares) demande confirmation puis propose « Annuler » ; une routine reportée a « Annuler le report » dans ses gestes et « reportée · revenir cet après-midi » touchable sur sa ligne (`AppLogic.clearRoutinePushed` : le report annulé reste en base sous `id:-` = `kPushCleared`, sinon la fusion « local prime par routine » le ressusciterait ; `routinePushed` l'ignore). `OpenItem.settle(id, apply,
{scroll})` : sans contrôleur, recale le `Scrollable` englobant. **Lot 4 livré = Aujourd'hui** (`daily_schedule_view.dart`, mode liste) : MAINTENANT reste la ligne ouverte par défaut en tête ; chaque
bloc du programme (hors blocs `session` d'onboarding et prépa) est un `MomentItem` : ligne `_blockLine` repliée (inchangée) / carte
`_blockCard` ouverte (étiquette BLOC · BLOC EN COURS · BLOC FAIT, pilule « à HH:MM » / « en cours · reste n min » / « fait », anneau
durée, « Projet › Tâche », l'action visée et ses étapes, bouton Lancer / Commencer / Fait / Rouvrir, lien « Détail » = fiche de la
source ou feuille du bloc, Autres = Fait · Modifier · Ajuster · Pas disponible · Supprimer) ; aucun bloc ouvert par défaut ; appui
long = ajuster ; glisser gauche = supprimer. La frise (mode timeline) est inchangée. **Les 4 lots sont livrés.**
**Page focus** (maquette validée « Page focus », 2026-10, `widgets/action_focus_screen.dart`, `showActionFocusScreen(logic, action,
project?, task?, ownerActivity?, chronoActivity?)`) : ▶ sur une action ouvre un écran plein (pas un onglet) en trois états — AVANT
(contexte en entier, titre, « ≈ est · déjà passées · k / n étapes », anneau étapes ou temps / estimation, étapes `StepsSection`,
note, bouton « Lancer le chrono » si une activité de chrono existe sinon « Étape faite » / « Action faite », lien « Durée · Deep
work 90 min » = feuille 25 / estimation / 90 → `deepWorkBlock` posé dans le programme du jour puis chrono) ; PENDANT (anneau =
chrono sur l'estimation, étape en cours en avant, `StepDots`, « Ensuite : … », bouton « Étape faite » / « Action faite », liens
Pause · Action faite · Terminer ; écran allumé) ; APRÈS (trace : ce chrono, total sur estimé, étapes ; « La tâche avance » = barre
actions faites + reste ; « C'était comment ? » = `logMood(kMoodEffort)` ; « Enchaîner · action suivante » rouvre la page dessus).
Chrono ciblé `logic.start(activityId, taskId:, actionId:)`, écriture `patchActionOf` / `updateOwnActions`, rien de nouveau en
base. **Grammaire de l'écran séance** (retour user 2026-10-30) : en-tête ✕ + titre + « bloc X · Projet › Tâche » (⏱ en action
quand le chrono peut partir), bandeau « Étape k / n » + temps (≈ estimé · déjà passé, chrono en cours, ou reste du bloc) + barre des étapes
(barre fine du chrono par-dessus), l'étape en cours en GRAND (28 px) + « Ensuite : … », Précédente · Étape suivante / Action faite, la
liste complète des étapes (tap = cocher, ⋯ ou appui long = Renommer · Cocher · Monter · Descendre · Supprimer avec « Annuler », « Ajouter une étape »), DÉTAIL ; en bas : « Lancer le chrono »
/ « Commencer · … » (bloc) puis « Pause » pendant, liens « Mode d'exécution » (icône vitesse, feuille Sprint 25 · Estimation · Deep work 90) / Terminer le bloc / Terminer · bilan / Suivante ›. **En feuille** (2026-10-30, retour user : `_focusSheetRoute` : `DraggableScrollableSheet` comme `showFiche`, la liste de la page sur le contrôleur de la feuille via `_SheetScroll` — glisser vers le bas réduit puis ferme ; coins arrondis, poignée) : la page focus (action, bloc, enchaînement, bloc terminé) n'est plus un écran plein. **Refermable d'un geste** (2026-10-30, `widgets/pull_down_to_close.dart`, `PullDownToClose`) : tirer vers le bas depuis le haut de la liste (rebond iOS / overscroll Android) ou une zone fixe ferme la page ; toutes les routes de la page focus (action, bloc, Enchaîner, bloc terminé) en sont enveloppées. **Où j'en suis** (2026-10-30, `_whereAmI`) : la barre du haut n'a plus de fil d'Ariane tronqué (titre seulement en APRÈS) ; en tête de page, un encart BLOC · PROJET · TÂCHE · (ACTION quand l'étape est en grand), une ligne chacun, en entier. **Supprimer l'action** (2026-11-01, retour user : introuvable) : le ⋯ de la barre de la page focus porte toujours « Supprimer l’action » (action de tâche → `saveProjectTasks`, action propre → `updateOwnActions` ; confirmation, page refermée, SnackBar « Annuler » qui la remet à sa place). L'anneau
et `StepsSection` ne sont plus sur cette page. Entrées : ▶ de PROJET DU MOMENT (`_startNext`) et bouton « Focus » d'ACTION DU MOMENT (« Étape faite » / « Arrêter le chrono »
en lien, « Ouvrir le projet » dans les gestes rares ; « Chrono seul » RETIRÉ le 2026-10-30 — sur la carte, le chrono part toujours
de la page focus). ⚠️ `widgets/focus_screen.dart` (écran focus de session, Aujourd'hui)
est un autre fichier.
**Actions = l'essentiel** (décision user 2026-10-29 : « trop de blocs, doublons projets / actions ») : par défaut l'onglet Actions
ne montre que ce qui est à portée de main — actions libres (sans projet), UNE action par projet (`nextAction`, déjà sa plus en
retard) et celles au programme du jour (plus « toutes les en retard » depuis le 2026-10-30 : les autres retards d'un projet
attendent leur tour) ; en vue par urgence, plus de section « Plus tard · par projet » (2026-10-30) : les actions restantes sont des
cartes simples sous « ENSUITE » (« Projet › Tâche » sur chacune), sans en-tête de projet ni « Définir la prochaine action » (vue
par projet et onglet Projets seulement) ; plus de bascule « Tout » depuis le 2026-10-30
(décision user : l'onglet ne montre QUE l'essentiel). Le reste d'un projet se lit dans Projets. Suite prévue (maquette à valider) : Aujourd'hui = blocs
d'ACTIVITÉ et de temps, la page focus lancée depuis un bloc d'activité enchaîne la prochaine action de chaque projet lié ;
`plan_day` posera des blocs d'activité, pas un bloc par action.
**Jour visé** (décision user 2026-10-30, lot 1 livré = modèle + MCP + logique pure + migration) : `TaskAction.focusDate` (jour,
`YYYY-MM-DD` en base) = une INTENTION — « je veux l'avoir sous la main ce jour-là » — jamais une échéance (jamais en retard),
jamais un bloc. C'est la **date par défaut d'une action** ; `dueDate` ne sert qu'aux vraies dates butoirs (séance, rendu,
démarche). Logique pure `utils/actions_logic.dart` : `focusDateOf`, `isFocusedOn(a, day)`, `isStaleFocus` (visée passée, non
faite = « à re-viser », pas rouge), `workDate(a, t)` = jour visé sinon échéance effective (c'est elle qui ORDONNE : `nextAction`,
file d'un bloc, groupes), `focusLabel` (« visée aujourd'hui / demain / hier / il y a n j / 3 nov. ») ; `isOverdueAction` ne
regarde que l'échéance. **« Aujourd'hui » des jours visés = la journée vécue** (2026-11-05, retour user : à 1 h, une action visée aujourd'hui partait sur demain et une visée de la veille passait « à re-viser » dès minuit) : `focusToday()` (`utils/actions_logic.dart`, bascule `focusDayStartMin` posée par main.dart et le shell web à l'arrivée de `data/meta.dayStartMin`) sert à la création (« À faire aujourd'hui »), à « Viser demain », au choix d'un jour (`pickFocusDay`), aux tuiles, listes, fiches et enjeux (`buildStakeBoard` sur sa `dayStartMin`), comme le widget iOS. File d'un bloc (`block_queue.dart`) : visées aujourd'hui (ou avant) EN TÊTE, puis retards, puis par
date de travail (`QueueItem.focus` / `focusedToday` / `work`). Actions mobile : l'essentiel inclut les visées aujourd'hui et
les à re-viser. MCP : `focusDate` sur les objets action de `push_gantt` / `add_task` / `update_task` (préservé au re-push) et
`add_activity_action`, `update_action {focusDate | clearFocusDate}` (`action_patch.ts`), `DATING_RULES` dans `WRITING_RULES`
(`title_style.ts`) ; `plan_day` liste « ACTIONS VISÉES POUR CE JOUR » (`focusedActions`, `focus_dates.ts`) et dit de reporter
par `update_action {focusDate}`, jamais par un bloc ; **`migrate_focus_dates(projectId?, dryRun=true, includeActivities)`** =
`dueDate` → `focusDate` des actions ouvertes hors tâches de séance (`isInterventionTask`), actions propres comprises. **Lot 2 livré
(mobile)** : feuille partagée `widgets/focus_day_sheet.dart` (`pickFocusDay` → `FocusDay` / `FocusClear`, aujourd'hui · demain ·
lundi prochain (`nextMonday`) · date · retirer) ; Actions : sections « VISÉES AUJOURD'HUI » (après Au programme) et « À RE-VISER »
(ambre, jamais rouge), « ☀ visée … » dans la sous-ligne, « CETTE SEMAINE » sur la date de travail, **glisser gauche = « Viser
demain »** (`_focusTomorrow`, annulable — plus « Caser demain »), « Viser un jour » dans Autres et dans la feuille d'action
(section JOUR VISÉ + bouton) ; fiche d'action de la fiche de tâche : section JOUR VISÉ ; file d'un bloc : « ☀ visée … » sur
la ligne. **Lot 3 livré (web)** : dialog d'action (`web/action_dialogs.dart`) champ « Jour visé » (date · Aujourd'hui · Demain · retirer)
au-dessus de « Échéance propre · seulement une vraie date butoir » ; badge « ☀ visée … » sur la ligne d'Actions (ambre si à
re-viser). **Les 3 lots sont livrés** (⚠️ `firebase deploy --only functions` puis `migrate_focus_dates`). « Programmer » (Actions mobile, `_scheduleAction`) propose aussi « Plutôt viser ce jour, sans bloc » (pose `focusDate` au jour choisi, annulable).
**Blocs d'activité, lot 1 livré** (maquette validée 2026-10-29) : le ▶ d'un bloc d'ACTIVITÉ (activité-temps, sans
`actionId`, hors routine et séance) ouvre la page focus en mode « bloc » (`showBlockFocusScreen`, `BlockFocus`,
`action_focus_screen.dart`) : LA FILE DU BLOC = `blockQueue` (`utils/block_queue.dart` : une action par projet vivant lié à
l'activité — `linkedActivityId` du projet ou d'une action ouverte, `projectServesActivity` —, prochaine action par échéance
effective, en retard d'abord, puis datées, puis actions propres de l'activité ; tâches à venir, dossiers, projets en pause
exclus), tap = choisir, « Commencer · … » = chrono ciblé sur l'activité du bloc, « Suivante › » passe à la prochaine sans
sortir, « Enchaîner · … » après une action faite ; en-tête « bloc · reste n min » (`BlockFocus.remainingMin(now, dayStartMin:)`,
sur la journée vécue : un bloc de la nuit compte +24 h). **Changer d'action = sur place** (2026-10-30) : tap dans la file,
« Suivante » et « Enchaîner » changent `_index` de l'état (`_goTo` → `setState`), jamais de fermeture / réouverture de la page. File vide = chrono
seul comme avant. **Lot 2 livré** : « Terminer le bloc » (lien avant / après, bandeau « Le bloc est fini · le chrono
continue » pendant) → écran BLOC TERMINÉ (`_BlockEndScreen`, `blockOutcome` : temps tenu = sessions de l'activité tronquées
au créneau, actions de la file faites dans la fenêtre avec leurs minutes, étapes cochées, reste de la file — qui ne va nulle
part) ; le bloc passe `done` (`doneBy:"focus"`) dès qu'il a du temps ; « Caser un bloc … demain » = NOUVEAU bloc même
activité / heure / durée sans action (`carriedActivityBlock`, `carriedFromDate`). **Lot 3 livré** : « Nouveau bloc »
mobile ouvre sur des chips BLOC D'ACTIVITÉ (`_pickActivity` : titre = nom, `activityId` seul) ; serveur : `BLOCK_RULES`
(`block_style.ts`) et le workflow de `plan_day` disent « travail de fond = blocs d'activité, jamais un bloc par action,
bloc de tâche réservé au daté », et la liste des activités-temps porte la charge « n projets liés · k actions en retard »
(`activityLoad` / `activityLoadLabel`, pure) ; prompt de la routine auto aligné dans le handoff. **Les 3 lots sont livrés**
(⚠️ `firebase deploy --only functions` à faire).
**Aujourd'hui en enjeux** (maquette validée 2026-10-30, « Aujourd'hui en enjeux », 4 lots) : Aujourd'hui devient une interface de
décision — ce que la journée peut faire gagner ou perdre. **Une ligne = un GESTE** (+1 routine, chrono d'activité, bloc, action), avec
tout ce qu'il rapporte en étiquettes (série de badge, palier ce soir, chasse, objectif en retard sur le rythme, prépa de séance à 7 j,
action visée) ; un même geste n'apparaît qu'une fois (fusion par clé `routine:` / `activity:` / `block:` / `action:`) ; il n'existe pas
de ligne « badge » seule. **Lot 1 livré** : logique pure `utils/stakes.dart` (`buildStakeBoard(deck, facts, hunts, projects,
activities, dayStartMin)` → `StakeBoard {top, rest, won, lost}` ; `StakeGesture`, `StakeGain` (`StakeGainKind` seriesTonight ·
tierTonight · series · hunt · objective · session · focus · routine, poids, jauge), `Stake.score` = Σ poids + 5 par gain de plus −
coût / 6, tri « se perd ce soir » d'abord, coupe `kStakesTop` (5) avec plafond `kStakesFamilyCap` (2) par famille pour les gestes à un
seul gain, `kStakeRestFamilies` pour la ligne dépliée). Sources : `badgeToday` (séries en cours ou chassées, badges chassés), rythme des
`ObjectiveDay` (attendu à ce jour = hebdo × jour / 7), `nextInterventionOf` (prépa), `isFocusedOn` / `isStaleFocus`, routines du jour.
**Lot 2 livré** : `widgets/stakes_section.dart` dans `today_view.dart` (`_stakeBoard()`, calculé une fois par build depuis
`BadgeCenter.deck` + `todayFacts()`, rien sans deck ni sur Demain) — `StakeScoreboard` (sous le programme depuis le 2026-10-30 ; gagnés · en jeu · perdus,
barre = enjeux tenus avec un trait à l'heure de la journée 8 h → 22 h (`dayElapsed`), « tenu k sur n » ; barre verte en avance, ambre en retard (`stakesPace` : attendu = total × part passée) — pas de légende « en retard de n », retirée le 2026-10-30, trop longue) ; sur mobile le compteur de droite est **PERDUS HIER** (2026-10-30, `StakeScoreboard(lostYesterday:)` = `lostSeriesYesterday().length` : séries cassées hier, une braise effective — routine refaite aujourd'hui — la retire ; « perdu » d'aujourd'hui restait toujours à 0), le web garde les perdus du jour et `StakesList` sous la zone coach : lignes EN JEU = `MomentItem` (titre ·
avancement, chips de gains colorées par nature, bouton +1 / Chrono / Lancer / Focus), ouvert = « CE QUE ÇA RAPPORTE » (une jauge
`StakeGauge` par gain, case de ce soir en clair) + gros bouton + « Tous les badges » ; « + n autres en jeu » replié par famille
(`kStakeRestFamilies`) ; GAGNÉ / PERDU en une ligne. Gestes : `_runStake` (`routinePlusWithUndo`, `logic.start`, `onNowLaunch`,
`showActionFocusScreen`). **Lot 3 livré** : « TON TABLEAU DE BORD » REMPLACE la section EN PARALLÈLE ; depuis le 2026-10-30 (retour user) il était EN TÊTE
d'Aujourd'hui, au-dessus de MAINTENANT — depuis le 2026-11-06 (retour user) il passe SOUS MAINTENANT et la zone coach ; le tableau du jour « Ta journée » / « Ce soir » est TOUT EN HAUT, sous l'en-tête, à la place de
l'ancienne carte « journée gagnée » (`_dayWinCard`, retirée le 2026-10-30 ; `adaptDayGoalOnOpen` tourne toujours) ; **les enjeux ne sont plus
sur la page** (2026-10-30) : tap sur « Ta journée » (ou sur « Ce soir », compact sur la page : `EveningLedgerCard(compact: true)`) =
feuille `_openStakesSheet` (tableau ou bilan complet du soir + `StakesList` — le soir, ENCORE POSSIBLE CE SOIR passe EN TÊTE, le bilan dessous ; un +1 garde la feuille ouverte, chrono / focus la ferment) ; le **programme du jour n'est plus sur la
page** (2026-10-30) : la tuile PROGRAMME (toujours présente, « Rien de prévu » sans bloc) ouvre la
feuille `_openProgramSheet` (`showFiche` + `_programSection` : en-tête, liste ou frise, bascule) ; « Demain » bascule DANS la
feuille (2026-10-30, `_openProgramSheet` : état local `tomorrow`, `_programSection(tomorrow:, onToggleDay:)`), la page ne bouge pas. Le passage auto en « fait » des blocs de routine (`_maybeAutoWin`) ne tourne que feuille ouverte
(`_parallelSection(cs, stakes)` → `widgets/dashboard_tiles.dart` `DashboardTiles`, logique pure `utils/dashboard_tiles.dart`) : PROGRAMME
(`programTile` : bande des blocs, en cours / ensuite, trait ROUGE « maintenant » sur la bande — `ProgramTile.nowAt`, `stripNowAt`, même pondération `stripWeight`, 2026-11-02 ; tap = remonte au programme), ROUTINES (`routinesTile`, tap = fiche Routines),
OBJECTIFS (`objectivesTile` : au rythme ≥ 85 %, relevés dus ; tap = fiche Objectifs), BADGES (`badgesTile` : palier ce soir, séries à
sauver, plus proche ; tap = feuille `BadgesInPlayScreen(sheetScroll:)` sur mobile (2026-10-30, comme les autres tuiles ; écran / dialog web) — SE PERD CE SOIR · PALIER CE SOIR · CHASSES · PROCHES, `badgesInPlay` —, bouton =
le geste, « Tous les badges » = galerie), ACTIONS (`actionsTile` : visées aujourd'hui ; tap mobile = feuille `_openFocusedActionsSheet` depuis le 2026-10-30 — « Ajouter une action visée » (`showNewFocusedAction`, `widgets/focused_action_create.dart` : titre + Libre = action propre d'une activité-temps, ou Projet › tâche / « Au fil de l'eau » via `showTaskPicker` ; créée avec `focusDate` = aujourd'hui), À FAIRE (tap = page focus, ⋯ ou appui long = Viser demain · Ne plus viser · Renommer · Supprimer avec confirmation) · FAITES · lien « Ouvrir l'onglet Actions » ; web = onglet Actions),
PROJETS (`projectsTile(sessions:, skipped:)` : depuis le 2026-10-30 le PROJET DU MOMENT, même classement que l'onglet Projets
(`rankProjectMoments`), raison en tête (séance + prépa, retard sur le plan, prochaine action), `DashTile.targetId` ; tap mobile =
la fiche du projet `showProjectFiche(onSkipToday:)` avec une section DÉCISIONS — Suivant (passé pour aujourd'hui, `project_tile_skipped`
= « ymd|ids » en SharedPreferences, jour vécu), Viser demain (prochaine action `focusDate` = demain + passé), Mettre en pause
(`paused`) ; à la fermeture la tuile se recalcule, le même projet reste s'il est toujours le plus pertinent ; depuis la tuile, `actionsOpenFocus: true` : tap sur une action
de CETTE SEMAINE = la page focus de l'action (`showActionFocusScreen`) ; DÉCISIONS AU-DESSUS de CETTE SEMAINE ; tap web = onglet Projets).
Dans toute fiche projet, le bouton principal porte le TITRE de la prochaine action et ouvre sa page focus (jamais de chrono lancé
d'ici : il se lance explicitement dans le focus), ligne « Prochaine action · Tâche · ouvre la page focus » dessous. **CRUD des actions dans la fiche projet** (2026-10-30) : CETTE SEMAINE liste toutes les actions échues à 7 j (plus de coupe à 6), « Toutes · + n » déplie les autres actions ouvertes, « Ajouter une action » (titre + tâche, défaut = celle de la prochaine action, sinon « Au fil de l'eau » ; estimation par défaut ; tâche choisie dans `showTaskPicker`, `widgets/task_picker_sheet.dart` : tâches ouvertes par phase, émoji en icône, k / n actions · échéance, tâche proposée en avant — même sélecteur pour « Rattacher à un projet » d'Actions) ; appui long sur une action = Renommer · Estimation · Note · Jour visé · Marquer faite (`confirmDone`) · Supprimer (confirmation) — une action par `patchActionOf`, ajout / suppression par `saveProjectTasks` ; `FicheStep.onLongPress`. **Lot 4 livré** :
bilan du soir (`utils/evening_ledger.dart`, `isEvening` = journée vécue ≥ 19 h) — `EveningLedgerCard` remplace le tableau du jour :
gagnés · encore · perdus, AVANCÉ AUJOURD'HUI (paliers obtenus aujourd'hui `tierDates`, séries tenues, actions faites par projet
`doneAt`, temps par activité avec l'objectif servi), LAISSÉ FILER (perdus, engagements de temps en retard sans rien aujourd'hui),
« Demain en jeu » + « Encore possible ce soir » ; la liste devient ENCORE POSSIBLE CE SOIR (`StakesList(evening: true)`, sans
gagné / perdu). **Les 4 lots sont livrés.**
**Web** (2026-10-30, `web/views/today_view.dart`) : même logique, rien de neuf en base — faits du jour composés par
`composeTodayFacts` (`utils/today_facts.dart`, partagé avec `BadgeCenter.todayFacts`), deck partagé avec la carte BADGES
(`WebDeckSource`, `web/badges_web.dart`), tableau recalculé au plus une fois par minute (`_board`, le ticker redessine chaque
seconde). « TON TABLEAU DE BORD » en rangée sous l'en-tête (`DashboardTiles(row: true)` dès 1064 px ; empilé sinon) : Programme =
recentre la frise, Routines / Objectifs = déplient leur module, Badges = dialog « Badges en jeu », Actions / Projets = onglets
(`onOpenActions`). Colonne MAINTENANT : tableau du jour (ou « Ce soir » après 19 h) en tête, puis MAINTENANT, puis la liste EN JEU,
puis « Au programme · concrètement ». Gestes `_runStake` : `_incRoutine`, `_startActivityChrono`, `_startChrono`, chrono sur l'action
(`_startActionChrono`, sinon fiche projet sur la tâche). Pas d'enjeux en disposition active ni en bande Focus.
**Remis en ordre** (2026-11-07, maquette validée « Web Aujourd'hui, remis en ordre », lot 1) : plus de rangée de tuiles ni de colonne
de modules. En-tête = date · Demain → · bande « Ta journée » (`_dayStrip` : gagnés · en jeu · perdus · Journée parfaite · braises ;
tap = dialog du tableau ou du bilan du soir + tous les enjeux, `_openDayDialog`) · « Planifier avec Claude » (`planDayPrompt` du jour) ;
le bandeau ORION est retiré (messages dans le menu ⋯). Colonne gauche 440 px (380 sous 1360) : MAINTENANT, CE QUI SE JOUE (3 enjeux,
le reste derrière « + n autres », `_stakesList(cap:)`), ENSUITE (ex-« Au programme · concrètement »). La frise prend le reste. Rail de
droite (`_rail`, `_kPanels`) : Routines · Objectifs · Chronos · Semaine (en retard, engagements, échéances, élan) · Collection, pastilles
d'attention (`_railBadge`) ; un tap ouvre UN panneau de 380 px (`_drawer`, `_drawerKey`) avec le module existant déplié. Sous 1000 px,
tout s'empile comme avant (`_sideColumn`). **MAINTENANT web = `pickNow`** (lot 2) : même ordre que le mobile (rendez-vous daté à 15 min, chrono,
bloc en cours, se perd ce soir, parole, visées, prochain bloc ; pas de modes sur le web), ligne « parce que : … », carte d'un enjeu
(`_stakeFrame` : titre, avancement, gains, UN bouton +1 · Lancer le chrono · Noter le relevé), « Autre chose › » (`_openOther`,
`nowAlternatives`) et « Pas maintenant » (`_postponeStake` : plus tard aujourd'hui 2 h · viser demain pour une action de projet ;
compteur de reports et « 5 minutes, maintenant » dès 2, mêmes clés SharedPreferences que le mobile, propres au navigateur). **Ménage** (lot 3) : « La journée en un coup d'œil » est
retirée de MAINTENANT (la frise le montre) ; dans le tiroir les modules sont toujours dépliés, sans chevron (`_inDrawer` :
`_isFolded` / `_foldHeader`, `onToggleFold` null pour `WebBadgesCard` / `WebObjectivesCard` / `SessionsCard`), un panneau vide dit
« Rien ici aujourd'hui ».
**Braises** (maquette validée 2026-10-30, « Braises de rattrapage », recommandations retenues) : une **journée parfaite** forge une
braise (réserve `kEmberCap` = 3) ; une braise **rallume une série de routine cassée HIER**, à condition d'atteindre la routine AUJOURD'HUI
(sinon elle ne coûte rien) ; une série ne se rallume qu'une fois tous les 30 jours (`kRekindleCooldownDays`) ; le jour comblé compte pour
la SÉRIE seulement, jamais pour Journée parfaite / solide (donc jamais de braise qui se recharge elle-même) ; séries de routines seulement.
**Lot 1 livré (logique + données)** : logique pure `utils/embers.dart` (`EmberSpend {activityId, lostYmd, spentYmd}`, `emberLedger` rejoue
journées parfaites et rallumages → `EmberLedger {stock, pending, bridged, used, history, perfectYmds}`, `lostYesterday` → `LostSeries`
(rallumable / en attente / bloquée : déjà rallumée · braise déjà en attente · aucune braise), `withRekindle` / `withoutPending`). Stockage
`data/meta.emberSpends` (`FirestoreSync.setEmberSpends`, flux meta → `AppLogic.emberSpends`) ; la réserve n'est JAMAIS stockée.
`computeBadges(emberSpends:)` calcule les journées d'abord, puis le registre, puis les séries avec `bridged` (`routineSeries` /
`routineBadge(bridged:)`, case `TrackCell.bridged` couleur `kEmberColor`, fait « Jours rallumés ») ; `BadgeDeck.embers` ; `BadgeCenter`
pose `logic.embers` ; `AppLogic.bridgedOf`, `emberLedgerNow` (registre frais : un +1 rend effectif un rallumage en attente),
`lostSeriesYesterday`, `rekindle` / `cancelRekindle`. Séries comblées aussi dans la page domaine, la fiche routine (`RoutineTiersLine(bridged:)`),
les routines du jour et le web (`WebHuntStore.emberSpends` → `WebDeckSource.deck(emberSpends:)`). Coach : instantané `data/badges.embers
{stock, rekindled[{name, ymd, domainId}]}` (30 j), filtré par domaine partagé (`badgesForCoach`), résumé `badgesSummary.embers`, ligne
« Braises » du rapport de pré-séance (⚠️ `firebase deploy --only functions`). **Lot 2 livré (écrans, `widgets/embers_view.dart`)** :
`LostYesterdaySection` sous « Ta journée » (page : séries rallumables ou en attente seulement ; feuille des enjeux : toutes, indisponibles
comprises) — `LostSeriesRow` « Pompes · série de 4 j cassée » + « Rallumer · 🔥1 » / en attente « rallumée · fais Pompes aujourd’hui (0 / 1) pour garder la série » + ✕ seul (confirmation « Annuler le rallumage ? » ; plus de bouton +1 depuis le 2026-11-01, retour user : la routine se fait par le geste habituel, la ligne disparaît alors d’elle-même) / « Indisponible » +
raison, puis `EmberDots` (réserve) ; `showRekindleSheet` (six derniers jours, hier en braise, Prix · Condition · Résultat · Trace, « Rallumer
avec une braise ») ; `_onEmbersChanged` recharge le deck. « Badges en jeu » (mobile et web) : `EmberLedgerPanel` en tête (réserve, 5
derniers événements). Bilan du soir : « Journée parfaite · une braise » (`isPerfectSoFar(TodayFacts)`, `buildEveningLedger(perfectToday:,
emberStock:)`). Tuile **RECUL** (2026-10-30, mobile, case libre à côté d'Actions, `DashboardTiles.review`) : « Bilan · cap », tap = choix Résumé du jour / Où on va (`_openReviewChoice`) ; les deux boutons du bas d'Aujourd'hui sont retirés. Tuile **JOURNÉE PARFAITE** (2026-10-30, à côté de Routines depuis le 2026-10-30 — Objectifs passe à côté de Badges —, mobile et web ; `perfectDayTile(facts, ledger)`, `utils/dashboard_tiles.dart`) : « Il manque n » (routines non atteintes + blocs à faire) / « Parfaite ✓ », une case par chose à tenir, badge « 🔥 k / 3 » ; tap mobile = feuille `_openPerfectDaySheet` (routines à atteindre = `RoutinesDayView(onlyMissing: true)`, la vue de la fiche Routines par moment filtrée sur les quotidiennes non atteintes ; blocs à faire = `DailyScheduleView(onlyToDo: true)`, la liste du programme sans les blocs faits ni miroirs ; braises `EmberDots` + `EmberLedgerPanel`), web = dialog « Badges en jeu ». La tuile Badges ne parle plus des braises. **Feuille refaite** (maquette validée 2026-11-03 « Journée parfaite, revue ») : sous l'en-tête, une case par chose à tenir (`_perfectCells` : routines pleines, blocs en contour, vert = tenu) ; `RoutinesDayView(onlyMissing: true)` rend désormais une liste courte (`_missingList` / `_missingLine`) — sections « Restées du matin » · moment courant · moments suivants (repliés par défaut, une ligne des noms), une ligne par routine : anneau à la couleur du domaine (`domainColor`), nom, UNE ligne d'infos (compte ou part du moment ou minuteur · 🔥 série · activité liée), ▶ / ⏱ seulement s'il lance quelque chose, puis − / + pour saisir directement (couleur du domaine) ; appui long = fiche ; plus de carte « Routine du moment » ni d'écusson ; blocs à faire dans la même grammaire (`_perfectBlocks` : heure, titre, durée · offensive / guérilla, ▶ = lancer, tap = la source), au lieu de `DailyScheduleView(onlyToDo)`. **Fiche Routines aussi** (2026-11-03, retour user « pareil pour les routines ») : `RoutinesDayView` complet (tuile ROUTINES d'Aujourd'hui) rend les MÊMES lignes (`_missingList` / `_missingLine`) — en-tête de moment avec sa fenêtre (tap = `showMomentsEditor`), moment courant toujours affiché (« Rien à faire ce matin. »), « Enchaîner les n routines … » sous son en-tête, « Faites · n » replié (lignes cochées pleines, − / + pour corriger), section ACQUISES ; plus de carte « Routine du moment » ni de `MomentItem` ; **appui long sur une ligne = gestes rares** (`_rowActions` : Fiche de la routine · Plus tard ce … · Annuler le report · Reporter à … · Pas aujourd'hui), aussi dans la feuille Journée parfaite. **Tuile ROUTINES retirée** (2026-11-03, retour user : doublon de Journée parfaite et du lanceur) : sur mobile, le tableau de bord d'Aujourd'hui = PROGRAMME (pleine largeur) · JOURNÉE PARFAITE (pleine largeur, `DashboardTiles(perfectWide: true)`) · Collection à gauche avec Objectifs et Recul empilés à droite à sa hauteur (`_smallRows`, retour user 2026-11-03 ; la tuile restante, Actions, en pleine largeur) · PROJETS ; la fiche Routines d'Aujourd'hui (`_openRoutinesFiche`) est supprimée. Deux portes : Journée parfaite = ce qui manque aujourd'hui (avec « Enchaîner les n routines … » sous le moment courant), le lanceur (FAB) = toutes les routines, qui porte désormais « Organiser » (icône à côté de « Nouvelle », `showRoutinesOrganizeScreen`). Le web garde sa tuile Routines (elle déplie le module de la colonne de droite). **Faits du jour en direct** (2026-10-31, bug : le dernier bloc coché n'était vu qu'après relance) : `BadgeCenter.todayFacts()` lit `liveToday` (programme du jour vécu posé par le flux d'Aujourd'hui, `recompose`) plutôt que la copie relue toutes les 5 min ; chaque changement du programme relance aussi `WidgetService.update` (widgets iOS). Pas de rallumage depuis le web (affichage seulement).
**Vision à terme (backlog, user 2026-10-29)** : la carte du moment de chaque onglet prend toute la page par défaut (l'essentiel
pour voir où on en est et agir), et ce qu'il y a autour se découvre de façon fluide ; pour l'instant on améliore l'existant.
**Journée vécue** (2026-10, `utils/lived_day.dart`) : la journée des ROUTINES bascule à `data/meta.dayStartMin` (défaut
5 h, réglable dans Paramètres « La journée commence à », 0 → 12 h ; `AppLogic.dayStartMin`, alimenté par
`FirestoreSync.streamDayStartMin`), pas à minuit : compte du jour (`routinesForToday`, `routineTodayCount`), moment courant
(`buildRoutineDay` → avant la bascule on est encore « ce soir »), clés d'état du jour (`AppLogic.livedYmdNow` pour « pas
maintenant » / « pas aujourd'hui » / reports), `incHabit` sur `livedDate`. **Compte du jour = les hits** (2026-10-30) : `incHabit(+n)` pose n hits (un par unité, plus un seul) ; le lanceur « Lancer une routine » (`_showRoutinesSheet`, main.dart) et le compteur `showHabitCountSheet` lisent `routineTodayCount` / les hits de la journée vécue et écrivent sur `logic.livedToday` — plus le compteur `habitProgress` du jour calendaire. `incHabitWithAssocEvent` pose aussi n hits. **Réconciliation** (`utils/habit_reconcile.dart`, `reconcileHabitStores`, à chaque fusion local + remote dans main.dart, avant le re-push) : compteur et hits alignés jour par jour sur le plus grand des deux (hits manquants à ids `recon-<habit>-<ymd>-<k>`, compteurs créés `recon-<habit>-<ymd>` : deux appareils ne doublent rien), idempotent. Web : « déjà atteinte ? » (Actions, +1 d'un bloc de routine d'Aujourd'hui, `WebDailyScheduleCard`) = `livedHitCount` (`utils/lived_day.dart`, hits de la journée vécue) — le web n'a pas les compteurs `habitProgress` en mémoire. Le programme du jour reste sur la date
calendaire côté STOCKAGE, mais le mobile le lit sur la journée vécue (lot 2, 2026-10) : `AppLogic.livedToday` /
`livedTodayYmd` (programme « d'aujourd'hui » = la veille jusqu'à la bascule : Aujourd'hui, Demain, Actions « au
programme », MAINTENANT, Enchaîner, écran bloc) et `livedNowMinNow` (00:30 → 24 h 30, pour que Sommeil 22:00 → 05:00
soit « en cours » : bloc courant, auto-coche, « Caser demain », trait « maintenant » — masqué dans la frise après
minuit). **La nuit appartient à la journée vécue** (2026-10-30, mobile) : le stockage reste par date calendaire, mais Aujourd'hui
(`daily_schedule_view.dart`, `today_view.dart`) lit DEUX docs — celui du jour vécu et celui du lendemain — et fusionne via
`mergeLivedDay` / `livedDayBlocks` (`utils/lived_day.dart`) : les blocs du lendemain qui commencent AVANT la bascule (la nuit
après minuit) entrent dans la journée vécue avec `ScheduleBlock.dayOffset = 1` et `docDate` (champs RUNTIME, jamais
sérialisés) ; `blockStartMin` ajoute +24 h, donc tri, bloc en cours, trait « maintenant », « Plus tôt » les placent après le
soir ; `startTime` reste « 00:20 » à l'affichage. Les blocs du doc du jour qui commencent avant la bascule appartiennent à la
nuit de la veille et ne sont pas montrés dans sa vue. Toute écriture sur un bloc passe par son doc (`_docOf(b)` =
`b.docDate ?? widget.date`, `_saveBlock` → `upsertScheduleBlock` sur `docDate`) ; un bloc CRÉÉ après minuit va sur le doc du
lendemain à l'heure de l'horloge (`docForNewBlock`). La frise (`day_timeline_view.dart`) reste sur le jour calendaire.
**Web** (2026-10) : le shell suit `data/meta.dayStartMin` (`streamMetaDoc`) et passe `dayStartMin` à Aujourd'hui
(date du flux, minute vécue, Demain, routines, cartes retard / échéances), Cette semaine, Projets et Actions ; les moments
réglés ne sont pas lus par le web (pas d'UI moments). **Moments réglables** : bornes dans `data/meta.momentWindows`
(`timedMomentsWith`, `parseMomentWindows`, `validateMoments` ; `AppLogic.moments` / `allMoments`, `RoutineDay.moments`) ;
sans réglage le **Soir court de 19 h au début de journée** (5 h) — la nuit appartient au soir. Éditeur
`widgets/moments_editor_sheet.dart` (pastille « Soir · 19 h → 5 h » de la carte du moment, Paramètres « Moments de la
journée »). Les contextes horaires des routines (`routine_context.dart`) suivent ces moments via
`AppLogic.timeContexts` (`timeContextsWith`, `effTimeContextOf(contexts:)`, `allows` gère une fenêtre qui passe minuit) :
coach « faisable maintenant » (`computeCoachMoment(timeContexts:)`) et heure proposée par la renégociation. La fiche
routine garde les libellés par défaut (choix du contexte).
**Enchaîner les routines** (lot 2, `widgets/routine_chain_screen.dart`, bouton de la carte du moment) : la file du moment
une routine par écran, compteur − x / y + sur place (`routinePlus` / `routineMinus` / `routineTodayCount`, partagés avec la
vue), « Suivante » selon le compteur (rien : inactif · partiel : « Garder 1 / 2 » · atteinte : « Cible atteinte »),
« Pas maintenant ▾ » (fin de file / report à un moment plus tard), « Pas aujourd'hui » ; progression = routines traitées /
total ; écran de fin « Matin terminé · n sur total » + gardées / reportées + « La suite : à 11 h 30 (midi) » ; écran
allumé. **Organiser** (lot 3, `widgets/routines_organize_screen.dart`, bouton de la vue) : par moment (6 sections, appui
long + glisser vers une autre section = change `timeContext`, ▲▼ = `routineOrder` renuméroté 0..n-1 dans le moment) ou par
domaine (chip du moment sur chaque ligne → rangée des 6 moments) ; écrit via `saveActivity`.
**Un seul Enchaîner** (2026-10) : `buildChain` accroche les routines à la file du programme (`anchorRoutines`, défaut true) —
en tête, la file du moment courant (restées + moment courant, ordre de la vue Routines) ; à l'entrée de chaque moment
suivant (premier bloc qui y commence), ses routines ; après chaque bloc de travail (tâche / action), UNE routine « toute la
journée » non atteinte, à tour de rôle. Portées par des blocs fabriqués (`~morning`, `~<blockId>`, `ChainItem.synthetic` :
ni transition ni écriture) ; une routine déjà posée en bloc n'est pas accrochée en plus ; même état du jour que la vue
Routines (`pushed` / `deferred` / `dismissed`, « Pas aujourd'hui » depuis la file écrit `nowDoneByYmd`).
Actions : tap checkbox → done, tap → éditer, swipe gauche → supprimer, long press → réordonner.

**Lien session ↔ bloc** (`lib/utils/today_logic.dart`) : une `Session` ne pointe PAS vers un bloc, le lien
est recalculé à l'affichage par `sessionMatchesBlock` (tâche du bloc, sinon activité-temps ou activité liée
de la routine, sinon activité liée du projet ; l'action n'est pas regardée). Au `start()` d'un chrono, si le
bloc en cours **ou celui qui commence dans les 15 min** (`blockToAttachAt`, cours de 14 h lancé à 13 h 55)
est sur une autre source, l'UI proposait « Pour ce bloc » = `attachSessionToBlock` → `AttachResult` — **question COUPÉE depuis le
2026-10-30** (`AppLogic.askBlockOnChrono = false`, retour user, sans réglage : au lancement ET au changement de bloc ; le chrono fait
foi, rattachement à la main par « Bloc ▾ » de la carte mobile). **Bloc libre revendiqué** (essai 2026-10-30) : au `start()`, un bloc LIBRE déjà
commencé (`freeBlockToClaim` : à faire, ni projet / tâche / activité / déroulé, `kind` normal, pas une pause, ≤ 3 h — jamais Sommeil)
prend en silence l'activité du chrono (`claimFreeBlock` ; la session garde sa tâche / action) et compte pour lui ; écrit par
`upsertScheduleBlock(rememberMirror: false)` — pas de mémoire « titre → activité » pour un rendez-vous récurrent. **Le chrono
fait foi** (2026-10) : la session GARDE son activité (c'est elle qui alimente les stats, l'utilisateur l'a choisie)
et prend la tâche/action du bloc ; un bloc **sans tâche** sur une autre activité ou **libre** (miroir Google Agenda,
bloc perso, projet sans activité liée) prend l'activité du chrono (`AttachResult.sessionAndBlock`, persisté par
`upsertScheduleBlock`, qui fusionne pour garder `subtitle` des miroirs) ; seule exception, un bloc de ROUTINE fait
basculer la session sur l'activité liée de la routine. Plusieurs sessions peuvent viser un même bloc (le lien vit
sur chaque session) ; limite : un bloc sans tâche ne reconnaît que la dernière activité rattachée. Même action
après coup : menu « Bloc ▾ » de la carte mobile, pilule « Pour ce bloc » de la carte web. La resync Google ne
touche qu'heure/durée/titre, le lien survit. Un miroir d'événement récurrent change d'id chaque occurrence :
rattachement à refaire (mémoire « titre → activité » = piste ultérieure). **Miroir = séance** (2026-10) : un miroir
agenda sans tâche posé le jour d'une intervention native dont le créneau se recouvre (≥ 15 min) reçoit EN MÉMOIRE le
projet et la tâche 🎯 de la séance (`linkMirrorsToSessions`, `utils/interventions.dart`, appelé au chargement du
programme mobile et web) : ▶, écran séance, déroulé, temps attribué — sans rien stocker, donc valable pour chaque
occurrence d'un événement récurrent. **Réveil au changement de bloc** : `BlockTransitionWatcher`
(tick minute `AppLogic.tickBlockTransition` côté mobile → même feuille ; ticker de `TodayView` web → SnackBar
« Pour ce bloc ») signale un bloc qui VIENT de devenir courant pendant un chrono hors source, une fois par
couple session × bloc, jamais à l'ouverture de l'app. Le web n'affiche jamais « Terminer le bloc » pour un chrono
hors bloc (état `aside`, comme le mobile). Passage auto en « fait » = mobile mode liste uniquement
(`_maybeAutoWin`), blocs avec `activityId` ; rien côté serveur. **Depuis 2026-10 : seul un bloc de ROUTINE se coche tout
seul** (cible atteinte = geste explicite). Pour un bloc d'activité ou de tâche, le temps de chrono atteint (≥ 60 % du
bloc dans son créneau) n'est qu'une **proposition** « 1 h 05 fait · Marquer fait ? » (tap = confirmer, bloc de tâche →
feuille « où en est la tâche » ; ✕ = écarter). Un bloc **décoché à la main** porte `noAutoWin` (mobile et web,
`updateBlockStatus(manual: true)`) : plus de coche automatique ni de proposition ; recocher le lève. **Règlement du soir** (2026-10, `utils/day_settle.dart`, `AppLogic.settleFinishedDay`) : à la bascule de journée vécue (ou au premier tick de l'app), les blocs de la VEILLE encore `pending` dont le chrono a couvert ≥ 60 % du créneau (plancher 10 min, heures d'horloge du jour calendaire du programme, Sommeil 22:00 → 05:00 compris) passent `done` avec `doneBy:"chrono"` — la journée est close, plus personne ne peut confirmer ; jamais un bloc `noAutoWin` ni sans source ; une fois par jour et par appareil (`day_settled_ymd`). C'est ce qui rend la journée parfaite atteignable avec un bloc Sommeil. **Rattachement après coup** (2026-10) : une session
TERMINÉE se rattache à un bloc depuis la feuille « Modifier la session » du mobile (ligne « Bloc du programme », feuille
« Dernières 24 h ») et depuis la carte « Chronos du jour » du web (`web/sessions_card.dart` : voir / corriger début, fin,
activité / supprimer / rattacher) — candidats triés par chevauchement (`blockCandidatesForSession`, `today_logic.dart`),
même mutation `attachSessionToBlock` ; côté MCP `update_session {taskId, actionId}` (`""` = détacher).

---

## Programmation automatique (2026-10, `docs/specs/programmation-auto-2026-10/README.md`)

Toggle `data/meta.autoPlan` (mobile : Paramètres ; web : menu ⋯). **Pas de cycle serveur** : une **routine
Claude** quotidienne (6 h Paris, connecteur Productivitwo) appelle `plan_day`, dont la **première bannière**
dit si la programmation automatique est activée ; désactivée ⇒ la routine ne modifie rien (une demande
directe de l'utilisateur n'est pas concernée). Elle écrit le programme en **`schedule_day(mode:"fill",
generatedBy:"auto")`** (garde tout l'existant, remplit les trous — `fillAgainstExisting`) et passe les
changements de projets par `propose_change`. `generatedBy:"auto"` ⇒ « planifiée automatiquement » dans
l'en-tête d'Aujourd'hui (web). Le prompt de la routine est versionné dans le handoff : le modifier là d'abord.

## Envoi des données visible (2027-01-01)

Constat : un téléphone n'envoyait plus rien depuis deux jours et rien ne le disait (`pushDeltas` avalait toute erreur). Un envoi n'est
réussi que confirmé par le serveur (`waitForPendingWrites`). `SyncHealth` (`lib/sync_health.dart`, gardé sur l'appareil ; textes purs
`utils/sync_state.dart`) retient le dernier envoi confirmé, le début de l'attente et l'erreur. Menu ⋯ : « Données envoyées · 14:32 » / « Envoi en
attente » / « Données non envoyées » ; bandeau `SyncBanner` après 10 min de refus ou 3 h sans réponse (jamais pour une coupure courte) ; feuille
`showSyncSheet` (`widgets/sync_status.dart`) : compte, erreur, « Envoyer maintenant » (`retryPush`), sauvegarde, journal. Ne jamais remettre un
`catch` vide sur un envoi. Tests : `test/sync_status_test.dart`.
**Le bon compte** (même jour ; un téléphone envoyait tout sur un AUTRE compte, l'app disait « envoyé ») : se connecter à un compte existant RÉUNIT
les données de l'appareil et du compte quand c'est la même personne (`stateAfterSignIn`, `utils/account_switch.dart` : un identifiant en commun),
jamais un écrasement ; deux personnes ne se mélangent pas. Une connexion qui crée un compte vide alors que l'appareil en avait déjà un le dit
(`confirmNewAccount`). Se déconnecter confirme, envoie d'abord, puis vide l'appareil (`confirmSignOut`, Apple ET email, `widgets/account_guard.dart`).
Téléphone sans compte Apple ni email = « relié à aucun compte », jamais « envoyé ». Restaurer en Fusionner rend les blocs d'un jour que le
compte ne connaît que par l'agenda (`completedDay`). Tests : `test/account_switch_test.dart`.

**Modules éteints par erreur** (même jour ; cartes de routine disparues après une reconnexion) : juste après une connexion, `data/meta` lu en local ne
contient que nos propres écritures (fuseau), l'app le prenait pour un nouveau compte et éteignait tous les modules. « Nouveau compte » se juge sur le
serveur (`fetchServerMeta`, `isBlankMeta`) et jamais avec des chronos anciens ; un réglage déjà posé à tort est remis (`wronglyReset`). Ne jamais
conclure « vide » d'un premier instantané Firestore. `BadgeCenter.attach` suit le nouvel `AppLogic` au changement de compte.

## Organisation : agir et voir sa progression (2027-01-01)

En tête d'Organisation, MA PROGRESSION (`ProgressCard`, `widgets/progress_card.dart`) REMPLACE la carte de la jauge des 7 jours (`WeekHoursCard`,
supprimée : doublon d'Aujourd'hui). Huit semaines d'heures actives (7 jours glissants chacune, pure `utils/progress_weeks.dart`), une phrase qui dit
ce qui va (« Mieux que tes 3 semaines d'avant ») ou ce qui reste pour égaler la précédente, jamais un reproche ; « Ce qui monte » = deux activités
au plus. Tap = Ma progression (rangs). Dans chaque tuile de domaine, UN geste direct (`_move`, `life-move-<id>` ; choix pur `domainMove`,
`utils/domain_move.dart`) : l'activité la plus en manque sur 7 jours, celles de l'objectif d'abord (« Lecture · 25 min »), sinon une routine à cocher,
« Arrêter … » pendant son chrono, « À jour » quand tout est couvert ; « Dépense » et « Noter le repas » pour Finances et Repas, rien pour la Nuit ni un
domaine en veille. Lancer garde Organisation ouverte. Le widget iOS ne change pas. Tests : `test/domain_progress_test.dart`.

## Aujourd'hui : ce qui a été fait, ce qui se conclut (2027-01-01)

Tuile PROGRAMME : tant qu'un bloc est en cours ou à venir, elle ne change pas ; ensuite, ou sans programme, elle montre le temps VRAIMENT chronométré
aujourd'hui (« 4h10 aujourd'hui · Guitare, Lecture », une case de bande par activité, sommeil exclu ; `programDoneTile`, `programStillRuns`) au lieu
de « Rien de prévu ». Tuile et feuille OBJECTIFS : un objectif arrivé à son terme n'y est plus en retard, il est « à conclure ».

## Objectif arrivé à son terme (2027-01-01)

Un objectif actif dont l'échéance est passée (`isObjectiveEnded`, le lendemain du dernier jour) restait affiché « en retard » pour toujours. Il sort
des tuiles et de la liste pour une section « À CONCLURE » en tête d'Organisation et de la feuille Objectifs (`ObjectiveEndRow`). Sa fiche s'ouvre sur
`ObjectiveEndCard` : le chemin parcouru d'abord (`objectivePath`, `utils/objective_end.dart` : « 65 % du chemin parcouru », ou « Cible atteinte »), puis
la suite : Atteint · Continuer (date à choisir) · Archiver. Jamais « échoué ». En cours de route, la fiche dit « À ce rythme, … vers le … »
(`projectedTargetDay` : au moins une semaine de relevés, seulement si on avance). Tests : `test/objective_end_test.dart`.

## Paramètres rangés par sujet (2027-01-01)

Une vingtaine de réglages à plat : plus personne ne s'y retrouvait. `_showSettingsSheet` = Mes modules · Ma journée · Notifications et sons ·
Claude, agenda et Siri · Mon coach · Compte et données · Proposer une idée · Avancé (journal, démo), chaque sujet replié (`SettingsGroup`,
`widgets/settings_group.dart`). Tout nouveau réglage va DANS un sujet. Retirés : aperçu Soft Pop et tout `lib/softpop/`, aperçu des badges, Mode du
jour (pilule d'Aujourd'hui), « Défis du moment » (le champ `showTodayPriorities` reste en base, plus lu).

## Écritures ciblées des projets (2026-10)

Cocher une action / une étape, cocher une tâche, changer ses dates ou son estimation depuis le WEB n'écrit plus
tout le tableau `tasks` depuis la copie locale (un onglet resté ouvert écrasait les modifications faites ailleurs —
perte réelle sur « 6e — Mathématiques ») : `FirestoreSync.patchTaskAction` / `patchActionOf` (UNE action) et
`patchTaskFields` (quelques champs d'une tâche) relisent le projet dans une transaction et ne remplacent que ça
(logique pure `utils/project_patch.dart`, sous-projet d'origine pour un dossier fusionné). Branchés : Aujourd'hui,
Actions, Projets, Plan d'action, Réalisation, Cette semaine, aperçu de séance. **Tout le reste** (éditions
structurelles web, Gantt, fiche projet, tout le mobile) passe par `saveProjectTasks` / `saveProject`, qui
**fusionnent à trois voies** au lieu d'écraser (`utils/project_merge.dart`) : empreinte de chaque tâche et des champs
du projet posée au chargement (`_loadedProject` : `fetchProjects`, `streamProjects`, `_loadProject` ; copies de la vue
fusionnée via `copyTaskBase`), transaction qui relit le serveur ; tâche/champ modifié ici → local, inchangé ici →
serveur, tâche ajoutée ailleurs → gardée, supprimée ici (id connu de la liste locale) → retirée. Liste sans ids connus
(projet jamais chargé, liste reconstruite) = comportement historique. Les deux appareils modifient la MÊME tâche →
la dernière écriture gagne pour cette tâche. Hors connexion / transaction > 10 s : repli sur l'écriture directe
d'avant (`_mergedOrDirect`), mise en file par Firestore — le mobile reste utilisable sans réseau. Bande Focus web : « Arrêter le chrono » (geste principal, l'action reste ouverte) ≠
« ✓ Action faite » (coche + arrête, annulable).

**Fiche routine glissable** (2026-10-30) : `showRoutineSheet` passe par `showFiche` (85 %, tirer vers le bas = fermer), comme la fiche activité et la page domaine. **Lanceur de routines (FAB)** (maquette validée 2026-10-30, `widgets/routine_launcher_sheet.dart`, `showRoutineLauncher` / `RoutineLauncher`,
appelé par `_showRoutinesSheet` de main.dart) : en-tête « Routines » + Nouvelle, « 15 / 30 aujourd'hui · n à faire cet après-midi · 🔥 n
séries en cours » + barre, recherche ; routines À FAIRE rangées par domaine (couleur, compte du domaine), « Faites · n » replié en bas (atteintes
et « pas aujourd'hui »). **Focus · Tout** (2026-10-31, retour user, comme le lanceur d'activités) : bascule sous la recherche, Focus par défaut à chaque ouverture = ce qui reste à faire ; Tout = les faites aussi, à leur place dans leur domaine ; le repli « Faites » est retiré ; une recherche cherche dans toutes ; Focus vide → « Tout est fait pour aujourd'hui · Voir toutes les routines ». **Dernier onglet gardé** (2026-11-01, retour user) : les deux lanceurs (routines, activités) se rouvrent sur le dernier onglet choisi Focus / Tout (`LauncherTabStore`, `lib/launcher_tab_store.dart`, SharedPreferences ; Focus la première fois ; « Voir toutes… » d'un Focus vide ne change pas le choix). Données = `buildRoutineDay` (même état que la vue Routines). **Lignes − / +** (2026-11-03, retour user : même grammaire que Journée parfaite et la fiche Routines) : anneau 36 px à la couleur du domaine (compte dedans, plein ✓ atteinte, non tappable), nom, UNE ligne d'infos (compte ou part du moment, moment, 🔥 série ≥ 2 j, activité liée, « reportée · revenir … » touchable), ▶ / ⏱ seulement s'il lance quelque chose, puis − / + sur TOUTES les lignes ; tap = compteur, appui long = gestes rares (`_rowActions` : Fiche · Compteur · Plus tard · Annuler le report · Reporter à … · Pas aujourd'hui / Remettre aujourd'hui). **Flocon** (2026-11-06, retour user) : une routine gelée aujourd'hui (le minimum, une veille, un gel, une journée difficile — `logic.frozenOf`) porte un petit ❄ sous son anneau (`_ring`, `launcher-frozen-<id>`). Ce qui suit décrit l'état d'avant. Une ligne = anneau (compte, « + » si rien) — **depuis le 2026-10-31 (retour user) : tap sur l'anneau = +1 tout de suite** (anneau plein = compteur), **tap sur la ligne = le compteur**, appui long = la fiche routine ; avant : l'anneau ouvrait le
**compteur** (− compte + au jour ou aux 7 j, part du moment, puis Chrono sur l'activité liée · Minuteur · Mettre au / Retirer du programme ·
Réglages), nom + UNE ligne d'infos (compte, part du moment « 0 / 10 ce soir » ou moment, « 🔥 n j ») qui ouvre la fiche routine, au plus UN
lanceur (▶ activité liée, sinon ⏱ minuteur) ; appui long = compteur. Plus de ☆, pastille « Quotidien » ni flammes répétées sur la ligne ; seules les routines FAITES (repli « Faites ») gardent − / + sur la ligne (retour user 2026-10-30 : corriger sans ouvrir la fiche). **Couleur du domaine** (essai 2026-10-31, comme le lanceur d'activités — retour à l'orange `kRoutineAccent` si ça ne convient pas) : anneau, rond plein « atteinte » et sa coche, « + », infos colorées (moment, part, 🔥), lanceur ▶ / ⏱, − / + des faites et du compteur prennent la couleur du domaine de la routine (`_colorOf`, orange sans domaine) ; la barre globale et « Nouvelle » restent orange.

**Sélecteur d'activité partagé** (2026-10-30, retour user « partout où je choisis une activité ») : `widgets/activity_picker.dart` —
`groupActivitiesByDomain` (ordre des domaines, domaine préféré en tête, « Sans domaine » à la fin), `ActivityDomainHeader` (pastille de
couleur), `showActivityPicker` (feuille défilante, coche sur l'activité courante, entrées « Aucune » / « Juste cocher » via
`ActivityPickerExtra`), `groupedActivityItems` (liste déroulante web). Branché : Modifier la session (Dernières 24 h), chrono d'un bloc de
projet, « Où tracer le temps » d'une routine, activité liée (projet, routine, action de tâche), action propre depuis la frise, action visée
libre, deep work « Autre », tri d'une capture, chrono d'une action (feuille d'action d'Actions : un bouton au lieu de 8 puces), nouvelle
action simple, Nouveau bloc (« Toutes »), web : « Modifier le chrono » et « Action simple ». Tout nouveau choix d'activité passe par lui.

**Lanceur d'activités (FAB)** (maquette validée 2026-10-30, `widgets/activity_launcher_sheet.dart`, `showActivityLauncher` /
`ActivityLauncher`, appelé par `_showLaunchActivitySheet` de main.dart) : « n chronométré aujourd'hui · k en retard », carte EN COURS (seul
élément hero : nom, temps qui défile, domaine · depuis, Arrêter · Fiche), recherche, puis par domaine (plus de section « À rattraper » depuis le 2026-10-30, retour user :
on vient lancer une activité déjà choisie ; une activité en retard — minimum ≥ 5 min / j et < 95 % de l'attendu sur la fenêtre de budget,
`launcherRows` / `LauncherRow` — le dit dans sa ligne, barre de la fiche objectif (`ExpectedBar`, 2026-10-30) : « 37 min / 2h » à droite du nom (fait / minimum de toute la fenêtre, vert ou ambre), barre dont le repère = attendu à ce jour (minimum × jours écoulés, aujourd'hui compris), sous-ligne « 31 min aujourd'hui · objectif 6 min / j » ; l'icône est dans un ANNEAU = cible du jour, fait aujourd'hui / minimum par jour, plein vert ✓ une fois atteinte, `_dayRing`) (temps du jour dans l'en-tête), « Peu
utilisées » repliées (aucun chrono sur 30 j). Ligne = icône du domaine, nom + infos + jauge (tap = fiche), **▶ lance le chrono tout de suite**
(■ si elle tourne) ; appui long = Lancer · 10 / 20 / 30 / 45 min · Deep work 90 (`showDeepWorkSheet(preferActivityId:)`) · Fiche. Activités en
pause exclues. **Focus · Tout** (2026-10-31, retour user) : bascule sous la recherche, **Focus par défaut à chaque ouverture** = seulement les activités PAS ENCORE COUVERTES pour la Montre suisse (depuis le 2026-10-31, retour user : l'anneau du jour faisait du bruit ; `paceOn` sur 7 jours glissants, `_watchPace`, `!onPace`), toujours rangées par domaine, sans « Peu utilisées », sous-ligne « reste n min pour la Montre suisse » ; en Focus la ligne parle le langage du filtre : « fait 7 j / 7 × minimum » à droite et barre des 7 jours glissants (`_rollingBar`, maquette validée 2026-10-31 « Jauge Focus » : tout le fait dans la couleur du domaine, TRAIT BLANC = les 6 jours passés, du trait au bout = la cible du jour `ActivityPace.dayTargetMin` — la régularité fait avancer le trait, l'effort du jour comble le reste) ; l'ANNEAU de la ligne = fait aujourd'hui / cible du jour, plein ✓ seulement une fois couverte ; sous-ligne « 23 min / 44 min aujourd'hui · reste 21 min » (ou « cible du jour 1h20 · d'habitude 20 min » quand rien n'est fait et qu'elle dépasse le minimum) ; en Focus le ⓘ du titre ouvre le **tuto de la jauge** (`showFocusGaugeGuide`, `widgets/focus_gauge_guide.dart`, textes purs `utils/focus_gauge.dart` : `FocusGaugeStory`, `pickGaugeExample` = une activité à couvrir au trait avancé et avec du temps aujourd'hui, sinon un exemple) — la ligne d'une VRAIE activité en grand, puis cinq étapes avec ses chiffres (bout = 7 × minimum, couleur = fait, trait = 6 jours passés, du trait au bout = cible du jour avec le retard à rattraper, anneau), « En clair : encore n min aujourd'hui… », lien vers la règle de la vue Tout — en « Tout », barre de la fenêtre avec son repère comme avant ; « Tout » = la vue complète ; une recherche cherche dans toutes ; rien à couvrir → « Tout est couvert pour la Montre suisse · Voir toutes les activités ». **Couleur du domaine** (2026-10-31, retour user) : anneau du jour, coche « atteinte » (rond plein), ▶ de la ligne, carte EN COURS (bord, libellé, temps) et feuille d'appui long (« Lancer le chrono », Deep work) prennent la couleur du domaine de l'activité (`_onColor` pour le texte posé dessus) ; seuls la barre de la fenêtre (`ExpectedBar`) et son « 37 min / 2h » gardent vert / ambre (au rythme / en retard), et « Arrêter » reste rouge. **Défi ORION retiré** (2026-10-30, jamais utilisé) : plus de bouton doré « Challenge me », de puce « Défi ORION » dans MAINTENANT,
de proposition de défi dans la carte coach, ni de notification « Défi du jour » (annulée au démarrage, `cancelById(4)`, réglage retiré). Les
champs `challenge*` restent en base ; les défis déjà programmés (blocs 🔥) et `_programChallenge` (carte de combat) ne bougent pas.

**Bouton flottant : ▶ toujours là, petit ■ au-dessus** (2026-11-20, retour user : avec le ■ à la place du ▶, il fallait couper le
chrono pour voir l'état de ses activités) : `ActivityFab` garde le ▶ (`fab-launch-activity`, infobulle « Voir mes activités » pendant
un chrono) qui ouvre TOUJOURS le lanceur ; quand un chrono tourne, un petit ■ rouge (`fab-stop-activity`, mini, heroTag
`fab_stop_activity`) se pose juste au-dessus et l'arrête (`_stopFromFab`, inchangé). La rangée des boutons (`_buildFab`) est alignée
en bas, les trois petits boutons gardent 4 px de marge basse pour rester centrés sur le ▶. Le paragraphe suivant décrit l'état d'avant.

**Bouton flottant ▶ / ■** (2026-11-19, demande user) : le grand bouton flottant des activités (`ActivityFab`, `widgets/activity_fab.dart`,
posé par `_buildFab` de main.dart) ouvre le lanceur tant qu'aucun chrono ne tourne (`fab-launch-activity`) ; dès qu'un chrono tourne il
devient ■ rouge (`fab-stop-activity`) et l'arrête d'un tap (`_stopFromFab` : même arrêt que « Arrêter » de MAINTENANT — décompte annulé,
`stopActive`, donc la feuille « c'était pour quoi ? » quand elle s'applique —, SnackBar « Chrono arrêté · Lecture · 42 min »), puis
redevient ▶ pour en lancer une autre. Appui long sur ■ = le lanceur quand même (changer d'activité sans passer par l'arrêt).

## Suivi du sommeil (2026-11-01, maquette validée « Suivi du sommeil »)

Tap sur les barres de sommeil de la barre du haut = une feuille « Sommeil » dédiée (plus la fiche d'activité générique). Rien à
saisir : chronos Sommeil, bloc Sommeil du programme, élan. **Lot 1 livré (logique pure)** `utils/sleep_stats.dart` :
`sleepNightList` (même fenêtre que `sleepNights`, une `SleepNight` par nuit = ses chronos fusionnés, `minutes` sans les réveils,
`awakeMin`, `bed` / `wake`, `nextYmd` = lendemain vécu), `sleepTargetMin` (minimum de l'activité Sommeil s'il fait ≥ 4 h, sinon
7 h 30), `sleepStats` (moyenne, dette = manque nuit par nuit, coucher moyen autour de minuit `bedClockMin` / `clockOf`, régularité =
écart moyen du coucher, lever moyen), `plannedSleep` / `sleepBlockOf` (bloc Sommeil le plus récent), `sleepImpact` (lendemains
`SleepNextDay` des nuits ≥ cible − 30 min contre < cible − 60 min : élan, part en Flemme, actions, journées parfaites ; ≥
`kSleepImpactMinNights` (5) de chaque côté, `sentence`). **Lot 2 livré (écrans)** `widgets/sleep_sheet.dart` (`showSleepSheet`, branché sur
`_openSleepActivity` de main.dart) : en-tête « Sommeil » + chip nuit courte / complète, carte bleu nuit CETTE NUIT (durée, coucher →
lever, écart à la cible), trois chiffres (moyenne · régularité ± n min · dette 7 nuits), 14 NUITS (`_NightsChart` : une barre par
nuit du coucher au lever, réveils en creux, RANGÉES PAR JOUR DU COUCHER depuis le 2026-11-02 (retour user : « lu » = la nuit de lundi à mardi ; dernière case = ce soir, vide tant qu'on n'est pas couché ; `sleepNightsByBedDay`), bande du bloc Sommeil, trait rouge fin et discret à l'heure en cours de 18 h à 10 h, sans texte, ambre sous la cible − 30 min, dernière cerclée ; tap = la nuit),
TON COUCHER (`_BedDots` : un point par nuit, bloc en pointillés, moyenne, trait ROUGE à l'heure en cours (demi-hauteur, sans texte) de 18 h à 10 h — où tomberait
le coucher si on allait se coucher là, retour user 2026-11-01 ; « ≈ n par semaine » quand le coucher dérape ≥ 15 min),
UNE NUIT COURTE CHANGE-T-ELLE TA JOURNÉE ? (ex-« Ce que ça change le lendemain », retour user 2026-11-01 : une phrase dit d'abord ce qu'on compare — les journées après une nuit longue contre après une nuit courte —, puis deux colonnes, ou ce qu'il manque en « journées après une nuit … »), 30 NUITS (grille, tap = la nuit ; nuit sans chrono = ✕ rouge, retour user 2026-11-01), CE SOIR (bloc prévu,
heure de coucher pour rattraper un peu de dette, « Je vais me coucher » = chrono Sommeil / « Je me lève » s'il tourne), liens
Corriger une nuit · Cible & fiche de l'activité. **Une nuit** (`_NightSheet`) : durée, horaires réels / prévus, pastilles (sous la
cible, couché après le bloc), frise, CHRONOS (tap = `openEditSessionSheet`), LE LENDEMAIN (bande d'élan, élan moyen, victoires,
actions), Modifier les heures · Supprimer cette nuit (confirmation, sessions supprimées).

## Suivi du sport (2026-11-01, maquette validée « Suivi du sport »)

Une feuille « Sport » comme celle du sommeil, rien à saisir. **Lot 1 livré (logique + réglage)** : logique pure
`utils/sport_stats.dart` — activités suivies = domaines de sport par défaut (`isSportDomainName` : sport, muscu, fitness,
course…, `defaultSportIds`) ± réglage « Mes activités de sport » (`SportOverrides {add, remove}` dans `data/meta.sportPick`,
`AppLogic.sportOverrides` / `saveSportOverrides`, `FirestoreSync.setSportPick`, dans le Coffre), rôle par type (`sportKindOf` :
activité-temps = séance, routine quotidienne à cible ≥ 5 = répétitions, autre routine = routine de séance). `sportDays` : par
journée vécue, minutes par activité, séances (`kSportSessionMin` = 10 min cumulées par activité ; +1 d'une routine de séance
sans chrono de séance sur son activité liée — ou sans aucun chrono si elle n'en a pas), répétitions ; un jour sans séance =
repos (les répétitions seules n'en font pas une). `sportSummary` (semaine en cours, séances 7 j, semaines à 3 séances sur 8,
plus long repos sur 30 j), `sportWeeks` / `sportDecline` (« baisse depuis 4 semaines » : 4 semaines closes < moitié des 4 d'avant
≥ 30 min), `repsStats` (semaine, cible × 7, record d'un jour, 8 semaines), `sportCommitments` (engagements des objectifs actifs
sur les activités suivies) (une routine de séance s'y compte par ses COCHES, `SportDay.routineHits`, même un jour déjà couvert par le chrono de son activité liée — bug user 2026-11-02 : Footing coché restait à 0 / 3), `sportObjective` (objectif chiffré qui engage le sport : le poids), `sportLaunchOrder` (plus en retard
d'abord), `sportImpact` (lendemains d'une séance contre d'un jour sans : part de Flemme et nuit qui suit, ≥ 5 de chaque côté). **Lot 2 livré (écrans)** : `widgets/sport_sheet.dart` (`showSportSheet`, accent
`kSportAccent`, ⓘ `kRuleSport`) — chip « n séances cette semaine », CETTE SEMAINE (temps actif, une colonne par jour empilée par
activité, points = routines de répétitions faites, jour courant cerclé, routines de séance en retard en ambre), trois chiffres,
TES ENGAGEMENTS (objectifs actifs), RÉPÉTITIONS (semaine / cible, record, mini-barres 8 semaines), « Lancer une séance » (feuille :
plus en retard d'abord, ▶ = `logic.start`), « Mes activités de sport › » (`_SportPicker` : interrupteurs par rôle, « Voir toutes
les activités »), 8 SEMAINES (barres empilées, pointillés = engagement, phrase de baisse), TON POIDS (métrique de
`sportObjective` : droite attendue, relevés, écart du jour, Noter un relevé · Fiche de l'objectif), LE LENDEMAIN D'UNE SÉANCE
(phrase de ce qu'on compare, deux colonnes ou ce qu'il manque), 8 SEMAINES EN CASES. Sessions relues sur 66 j
(`fetchRecentSessions`) fusionnées aux locales. Entrées : ligne « Sport · n séances » en tête des domaines (onglet Domaines,
`_sportLine` de `week_stats_view.dart`) et « Voir le suivi du sport » dans la page d'un domaine qui porte une activité suivie.
**+1 automatique** : après `kSportSessionMin` min de chrono sur une activité, la routine de séance suivie qui la lie
(`linkedActivityId`, Footing → Courir) prend son +1 du jour si elle n'en a pas (`AppLogic._checkSportRoutine`, tick minute, une
fois par session ; SnackBar « Footing +1 · séance comptée » via `onSportRoutineCounted`).

## Séances de muscu (2026-11-04, maquette validée « Séances de muscu », 3 lots)

Préparer une séance (salle ou maison, avec ou sans poids), la dérouler série par série avec le repos minuté, comparer avec la fois
d'avant, suivre ses exercices et ses séances (semaine, mois). Pour la reprise, volontairement simple : le lieu est une étiquette
(`maison` / `salle`) sur la séance type ; échelle de niveaux type Lafay, circuit, enchaînement A → B → C et échauffement = plus tard
(décision user). **Lot 1 livré (données + logique, rien de visible)** : logique pure `utils/workouts.dart` — `Exercise {name, gear?,
kind weight · bodyweight · duration, restSec (repos retenu, défaut 90), stepKg (2,5)}`, `TemplateItem {exerciseId, sets, reps? (secondes
en durée, null = max), weightKg?}`, `WorkoutTemplate {name, place?, items}`, `Gym` (`data/meta.gym {exercises, templates}`, `parseGym`),
`SetLog {exerciseId, reps, weightKg?, seconds?, restSec? = repos réellement pris avant la série, at}`, `Workout {templateId?, name, place?,
ymd (jour vécu), startAt, endAt?, sets, activityId?}` (collection `users/{uid}/workouts`, `FirestoreSync.saveWorkout` / `streamWorkouts`,
suivie par main.dart). `exerciseByName` (nom déjà connu, sans accents ni casse), `lastSetsOf` / `lastWorkoutOf` (la fois d'avant),
`suggestedWeight` (toutes les séries prévues faites au poids d'avant → un pas de plus), `plannedSet`, `volumeOf` / `repsOf` / `avgRestSec`,
`bestSet` / `isRecord` (première fois = pas un record), `compareExercise` → `ExerciseDelta` (« +2,5 kg » · « +2 reps » · « −10 s » ·
« pareil »), `summarize` → `WorkoutSummary` (volume et écart %, records, repos moyen, par exercice), `workoutsBetween` / `countByName`
(semaine, mois), libellés `kgLabel` / `restLabel` / `setLabel` / `itemLabel`. `AppLogic.gym` / `workouts`, `saveExercise` (un nom connu
réutilise l'exercice), `setExerciseRest` (« Garder 1 min 45 pour cet exercice »), `saveWorkoutTemplate` / `removeWorkoutTemplate` (doux),
`saveWorkout` ; `FirestoreSync.setGymExercise` / `setGymTemplate`. Coffre : `workouts` dans `kBackupCollections`, `gym` dans
`kBackupMetaKeys`. **Lot 2 livré (écrans, `widgets/workout_screens.dart`)** : bouton « Séance de muscu · séries et repos »
de la feuille Sport (`open-workout`) → `showWorkoutHub` (Ma séance, `showFiche`) : puces des séances types (+ « Libre », « + Séance
type » = `showTemplateEditor` : nom, À la maison / À la salle), une ligne par exercice (« dernière fois : … », « +2,5 kg proposé » ;
tap = régler, glisser = retirer, appui long = ordre), champ « Ajouter un exercice… » (nom déjà connu = même exercice), « Démarrer la
séance ». `showExerciseEditor` (Régler un exercice) : nom, machine, Avec poids · Poids du corps · Durée, séries / répétitions (ou max)
/ poids au pas, REPOS ENTRE DEUX SÉRIES (45 s · 1 min · 1 min 30 · 2 min · 3 min, ±15 s ; repos réellement pris la dernière fois).
`WorkoutPlayer` (plein écran, écran allumé, chrono sur l'activité de séance de sport — « muscu » de préférence — arrêté à
l'enregistrement) : EN SÉRIE (« SÉRIE k / n », poids et répétitions − / +, « dernière fois, série k : … · aujourd'hui +2,5 kg »,
liste des séries face à avant, « Série faite · repos … », Liste des exercices, Passer cet exercice) → REPOS (anneau, ±15 s,
`CoupAlarm` qui sonne téléphone en veille, « Garder 1 min 45 pour cet exercice » = `setExerciseRest`, ENSUITE, « J'y vais » ; le repos
réellement pris est noté sur la série suivante) → BILAN (`summarize` : titre « Mieux que ven. », volume et écart %, durée, records,
exercice par exercice aujourd'hui / avant, « La prochaine fois », « Enregistrer la séance »). La séance est écrite après chaque série
(rien de perdu si l'app se ferme). **Lot 3 livré (`widgets/workout_history.dart`)** : MES SÉANCES
(`showWorkoutsSheet`, « Mes séances › » de la feuille Sport et de Ma séance) : « n séances cette semaine / ce mois-ci », durée · kg
soulevés · semaine (mois) dernière, Semaine = 7 cases avec les séances du jour (tap = la séance), Mois = calendrier (jours de séance
pleins) + nombre par séance type, DERNIÈRES SÉANCES (durée · exos · séries · volume, écart de volume % face à la même séance type).
UNE SÉANCE PASSÉE (`showWorkoutDetail`) : jour, heures, volume · répétitions · records (et lesquels) face à la fois d'avant, LE CONTENU
série par série par exercice (RECORD ou écart, repos moyen, volume ; tap = fiche de l'exercice), « Refaire cette séance » (séance type
si elle existe, sinon `itemsFromWorkout`). FICHE D'UN EXERCICE (`showExerciseFiche`, icône courbe sur une ligne de Ma séance, carte du
bilan, contenu d'une séance) : n séances depuis …, repos réglé, RECORD, DEPUIS LE DÉBUT (poids ou reps), VOLUME / dernière, courbe
Poids · Volume · Reps · Repos (`exerciseHistory`, `curveValue`), DERNIÈRES SÉANCES (`setsLine` + repos moyen réellement pris),
« Réglages · repos, pas de poids ». Logique pure ajoutée : `ExerciseSession`, `periodSummary`, `volumeLabel`. **Les 3 lots sont livrés.**

## Liberté · sortir d'une dépendance (2026-11-04, maquette validée « Sortir d'une dépendance », 3 lots)

Les choses qu'on veut **arrêter** ou **réduire** — **plusieurs à la fois** depuis le 2026-11-04 (retour user, d'abord une seule), chacune à part avec son plan, ses envies et ses écarts. L'app ne nomme AUCUNE dépendance : la
personne donne le nom qu'elle veut, même discret ; ce qu'on compte est libre (« fois », « verres », « minutes »). On ne compte pas les
chutes mais les victoires : chaque **envie surmontée** reste acquise, même après un écart ; un écart = une info, pas une rechute.
Privé par défaut (le coach ne voit rien sans un consentement à part, lot 3). Une seule mise en garde, à la création : « si ton corps en
dépend, un arrêt brutal peut être dangereux, demande conseil à un médecin » ; « Trouver de l'aide › » = médecin puis lignes d'écoute
gratuites. Pas de jalons santé : caps neutres. **Lot 1 livré (données + logique, rien de visible)** : logique pure `utils/freedom.dart` —
`FreedomPlan {name, goal stop|reduce, limit?, period day|week, unit, startYmd, costPerDay? (centimes), why, triggers, parades,
supportName?, supportPhone?, warned}`, `FreedomUrge {at, intensity 1-5, trigger?, parade?, passed, durationSec?}`, `FreedomSlip {at,
count, triggers, next?}` (écart en Arrêter, consommation en Réduire), `Freedom {plan, urges, slips}`, une par chose, dans `data/meta.freedoms.<id>` (`parseFreedoms`, `activeFreedomIds` : plan posé, par date de départ)
(`parseFreedom`, `FirestoreSync.setFreedomPlan(id, …)` / `setFreedomUrge(id, …)` / `setFreedomSlip(id, …)`, flux meta de main.dart via `_freedomJson`, `freedoms` dans
`kBackupMetaKeys`). Calculs : `freeSince` (départ ou dernier écart ; le départ = `FreedomPlan.startAt`, l'heure exacte de création, depuis le 2026-11-05 — retour user, « libre depuis 20 h » partait de minuit ; un plan d'avant sans `startAt` part de minuit, `startMoment`), `freeLabel` (« 12 j 6 h »), `urgesOvercome`, `freeDaysTotal` /
`savedCents` (coût × jours sans écart, Arrêter seulement), `nextMilestone` / `milestoneLabel` (`kFreedomMilestones` 1 · 3 · 7 · 14 · 30 ·
60 · 90 · 180 · 365 j), `usedThisPeriod` / `overLimit` (Réduire), `urgeDays` (barres 14 j), `meanIntensity` / `intensityTrendPct` (7 j
face aux 7 d'avant), `urgeHeat` (semaine / week-end × 6 moments), `triggerShares`, `paradeRates` / `bestParade` (≥ 3 essais),
`meanUrgeSec`, `slipTriggers` ; `kUrgeWaveSec` (10 min). `AppLogic.freedoms` / `freedomOf(id)` / `freedomIds`, `saveFreedomPlan(id, …)`, `logUrge(id, …)`, `logSlip(id, …)`, `removeSlip(id, …)` ; tous les écrans prennent l'`id` (`FreedomSetup(id: null)` = une nouvelle).
**Lot 2 livré (écrans, `widgets/freedom_screens.dart`, accent menthe `kFreeAccent`, envie `kUrgeAccent`)** : `showFreedomSetup` / `FreedomSetup` (nom libre « même discret, personne d'autre ne le voit », Arrêter · Réduire avec limite − / + par jour / semaine, unité, coût par jour, pourquoi, CE QUI ME POUSSE et MES PARADES en puces + « Autre », quelqu'un à appeler, LA mise en garde médecin, Commencer / Enregistrer, « Arrêter le suivi » = plan retiré, envies et écarts gardés) ; `showFreedomSheet` / `FreedomView` (écoute `AppLogic`) : nom + chip, carte LIBRE DEPUIS (ou « k / n fois cette semaine », ambre au-delà), trois chiffres (envies surmontées · pas dépensés · force des envies 7 j), « J'ai une envie », « Noter un écart / une fois », CES 14 JOURS (barres d'envies, rose = jour d'écart), PROCHAINS CAPS (7 · 14 · 30 j + euros de côté), Ce que ça m'apprend › · Trouver de l'aide › ; `showUrgeScreen` / `UrgeScreen` (plein écran : force 1-5, déclencheur, anneau des 10 min, respiration 4-4-6, le pourquoi, parades — la meilleure en avant avec « k/n » —, Appeler (tel:), « Elle est passée » = envie surmontée · « J'ai craqué » = envie notée puis l'écart) ; `showSlipSheet` / `SlipView` (« Un écart, pas une rechute. », ce qui ne bouge pas, combien, ce qui a poussé, « La prochaine fois, je… », Je repars aujourd'hui · Je passe en réduire) ; `FreedomInsights` (quand : `urgeHeat` semaine / week-end × 6 moments + ton creux, `triggerShares`, déclencheurs des écarts, `paradeRates`, durée moyenne et tendance) ; `showFreedomHelp` (médecin d'abord, puis lignes d'écoute gratuites : Drogues · Alcool · Tabac · Joueurs info service, SOS Amitié). Organisation : section LIBERTÉ sous MES DOMAINES, une carte par chose (son nom, libre depuis / limite, envies surmontées, lien discret « J'ai une envie » ; tap = sa feuille). **« J'ai une envie » discret** (2026-11-05, retour user : un bouton coloré se lisait comme un appel à l'action) : lien gris sur la carte d'Organisation, bouton contour gris côte à côte avec « Noter un écart » dans la feuille puis « + Une autre habitude » ; rien de suivi = le lien discret « Quitter une habitude › ». **Envie en cours, écran quitté** (2026-11-04, retour user : on veut faire autre chose pendant les 10 min) : l'envie est gardée sur l'appareil (`PendingUrge`, logique pure `utils/urge_session.dart`, `UrgeSessionStore`, SharedPreferences `urge_pending`, une seule, oubliée après 12 h) ; « Faire autre chose » (en-tête de l'écran) le quitte sans rien arrêter — alarme de fin (`CoupAlarm.scheduleUrge`, id 46 + notification id 33, charge utile `urge` → `reopenPendingUrge`) ; carte « ENVIE EN COURS · reste n min » en tête d'Aujourd'hui (`PendingUrgeCard`, Revenir), qui rouvre l'écran d'elle-même une fois au bout ; au bout, l'écran demande « Les 10 minutes sont passées · Alors, ça a été ? », QU'AS-TU FAIT ? (parades, sinon les idées par défaut, + « Autre ») puis Ça a été · J'ai craqué ; « J'ai une envie » rouvre l'envie en cours ; « Fausse alerte · ne pas la compter » l'efface. **Un seul écran d'envie** (2026-11-07, bug user : au bout des 10 min, app ouverte, la carte d'Aujourd'hui rouvrait l'écran et le tap sur la notification en empilait un second — deux validations = deux envies) : `showUrgeScreen` n'ouvre rien si un écran d'envie est déjà ouvert (`_urgeScreenOpen`) ; l'id d'une envie = son début (`urgeIdOf`, une seconde validation remplace) ; `parseFreedom` fusionne les envies au même début (doublons déjà enregistrés). **Cartes Liberté** (lot 3, maquette validée 2026-11-04 « Cartes Liberté », famille à part plutôt que Discipline) : `BadgeFamily.freedom` (« Liberté », fond `#1E4A3F`, encre menthe), cumulée sur toutes les choses suivies, JAMAIS le nom de l'habitude — `liberte-envies` Envie surmontée (symbole `wave`, `kFreedomUrgeTiers` 1 · 10 · 50 · 100 · 250, `overcomeTimes`), `liberte-jours` Jours libres (total, pas d'affilée ; `unchained`, `kFreedomDayTiers` 7 · 14 · 30 · 60 · 90 · 365, `freeDayList`), `liberte-limite` Sous la limite (seulement avec un Réduire ; `scale`, `kFreedomWeekTiers` 4 · 12 · 26, `weeksUnderLimit` = semaines closes lundi → dimanche sous la limite) ; `freedomBadges` (`badges_logic.dart`, `computeBadges(freedoms:, freedomHidden:)`), rien sans chose suivie. **Privée** : jamais dans l'instantané `data/badges` ni son compteur (coach, Claude) ; dans l'album « Privé · ton coach ne voit pas ces cartes · Masquer » (`data/meta.freedomCardsHidden`, `AppLogic.setFreedomCardsHidden`, `FirestoreSync.setMetaFields`) — masquée, la famille sort du total et de Collectionneur, une ligne « LIBERTÉ · cartes masquées · Montrer » reste. **Reste à faire** : widget « J'ai une envie », partage coach à part.

## Courses générales (2026-11-02, maquette validée « Courses générales »)

UNE liste de courses : les ingrédients du menu de la semaine (dérivés comme avant, `shoppingFor`) + les lignes à la main ou via Claude,
chacune avec un domaine de vie, parfois un projet, et un endroit (Supermarché · Bricolage · Pharmacie · Marché). À la caisse on tape le
total du ticket : il est réparti par (domaine, projet) en dépenses Finances (enveloppe Courses). Chaque ligne retient un prix estimé (sa
part du ticket) : base du coût d'un plat et de la future photo de ticket. **Lot 1 livré (données + logique)** : logique pure
`utils/groceries.dart` — `GroceryItem {label, qty, domainId?, projectId?, store, source hand|claude, inBasket}`, `GroceryMemory {domainId?,
projectId?, store?, price?}` par mot (`normLabel`), `guessFor` (mémoire, sinon domaine du projet, sinon dernier domaine) ; caisse :
`CheckoutLine` (ligne à la main ou ingrédient du menu, prix estimé), `splitTicket` (poids = prix estimé, sinon moyenne des connus, sinon
parts égales ; somme juste au centime), `adjustShare` (corriger une part, les autres au prorata), `learnedPrices` (moyenne avec l'ancien
prix) ; `spentByDomain` / `spentByProject` (mois en cours, '' = sans domaine), `dishCost` (somme des prix connus — prix d'un achat, pas
d'une portion). `Expense` porte `domainId?`, `projectId?`, `items`. Stockage `data/meta.groceries {items, memory, stores}`
(`FirestoreSync.setGroceryItem` / `setGroceryMemory` / `setGroceryStores`, flux meta `_groceriesJson`, dans `kBackupMetaKeys`).
`AppLogic` : `groceries`, `addGrocery` (pas de doublon hors panier), `updateGrocery`, `removeGrocery`, `setGroceryInBasket`,
`addGroceryStore`, `checkoutGroceries` (une dépense par part, lignes à la main achetées retirées, prix retenus) ; `logExpense(domainId:,
projectId:, items:)`.
**Lot 2 livré (la liste)** : `widgets/groceries_sheet.dart` — `showGroceriesSheet` (accent `kGroceryAccent`) : « n à prendre », champ
« Ajouter… » (mot déjà retenu avec un domaine = ajout direct + SnackBar « Modifier », sinon l'éditeur), bandeau « Du menu de la semaine
· n ingrédients », sections par endroit (`rowsByStore`), ligne = case (tap = panier ; ingrédient du menu → `meals.shopping.checked` de la
semaine, comme avant), pastille du domaine, « pour Bolognaise » / nom du domaine, étiquettes menu · projet · via Claude, quantité ;
appui long = éditeur, glisser = retirer (« Annuler ») ; DANS LE PANIER replié. `showGroceryEditor` : libellé, quantité, POUR QUEL
DOMAINE ?, POUR UN PROJET ? (actifs, choisir un projet pose son domaine), OÙ ÇA S'ACHÈTE ? (+ un endroit). Logique pure `groceryRows`
(menu + à la main, un mot du menu n'est montré qu'une fois ; domaine d'un ingrédient = retenu, sinon `menuDomainOf` : routine Repas
équilibré · Cuisiner · « Santé »), `checkoutLinesOf`. La feuille Repas et « Les repas de la semaine » ouvrent désormais cette liste
(l'ancienne `ShoppingSheet` reste dans `meal_week_sheet.dart`, plus appelée).
**Lot 3 livré (en magasin, en caisse)** : `widgets/grocery_shop_screen.dart` — « J'y vais » sur un endroit ou « Je pars faire les courses »
→ `GroceryShopScreen` (plein écran, écran allumé `wakelock_plus`) : « Au rayon … », barre « k / n dans le panier · Bricolage ensuite »,
À PRENDRE en gros (tap = panier), DANS LE PANIER barré, ⓘ magasin = changer d'endroit, « Passer en caisse · n » (tout le panier, tous
endroits). `GroceryCheckout` (`showGroceryCheckout`) : « Le ticket fait ? » → répartition en direct (`splitTicket`, barre empilée aux
couleurs des domaines, une ligne par domaine · projet avec ses lignes), tap = corriger (`adjustShare`), « Enregistrer · n dépenses »
(`checkoutGroceries(monday:)`) ; SnackBar « ✓ Jour suivi · n dépenses dans « Courses » ». Les ingrédients du menu passés en caisse
quittent la liste (`Groceries.boughtMenu`, `data/meta.groceries.bought.<lundi>`, `CheckoutLine.menuKey`, `groceryRows(monday:)`).
**Lot 4 livré (Finances par domaine + connecteur)** : feuille Finances — CE MOIS · PAR DOMAINE DE VIE (`spentByDomain`, barre par domaine
à sa couleur, « Sans domaine »), PROJETS CE MOIS (`spentByProject`), lien « Liste de courses › » ; la saisie d'une dépense propose
« POUR QUEL DOMAINE ? facultatif » (`logExpense(domainId:)`). Serveur (⚠️ `firebase deploy --only functions`) : logique pure
`functions/src/groceries.ts` (`groceryKey` = clé de l'app, `resolveDomain` par nom ou id sans accents, `existingItem`, `newGroceryItem` —
domaine / endroit retenus pour le mot, `source:"claude"` —, `findItems`, `groceriesText` par endroit) ; `get_shopping_list` lit
`data/meta.groceries` (+ l'ancienne liste de l'artefact `weekly_menu` s'il en reste une), `add_shopping_item {label, qty?, domain?,
projectId?, store?}` écrit la ligne et la mémoire du mot, `check_shopping_item` met dans le panier (repli : ancienne liste du menu). Le
passage en caisse reste dans l'app. **Les 4 lots sont livrés.**
**Ticket de caisse lu par Claude** (2026-11-02, `record_receipt`, ⚠️ `firebase deploy --only functions`) : l'utilisateur envoie la photo de
son ticket à Claude, qui lit chaque ligne et son prix, donne un domaine de vie à chaque ligne (et `listLabel` = l'article de la liste
couvert), appelle `record_receipt {lines:[{label, price, domain?, projectId?, listLabel?}], total?, store?, date?, envelope?, apply}` —
`apply:false` (défaut) = la répartition proposée, rien n'est écrit ; `apply:true` après accord. Logique pure `planReceipt`
(`functions/src/groceries.ts` : vrais prix, écart total ≠ somme des lignes réparti au prorata, domaine donné sinon celui de l'article de
la liste ou du mot retenu, groupes par (domaine, projet)), `mondayOfYmd`. Écrit dans `data/meta` : une dépense par part
(`finances.expenses`, enveloppe Courses, `items`, `at`), le prix EXACT de chaque mot (`groceries.memory`), retire les lignes de la liste
couvertes (`groceries.items`) et marque les ingrédients du menu achetés (`groceries.bought.<lundi>`) ; retire le « rien dépensé » du jour.
Côté app, `AppLogic.onFinancesFromServer` (flux meta de main.dart, hors premier chargement) : un jour devenu suivi (aujourd'hui ou hier)
coche « Suivre mon budget ». La photo prise dans l'app elle-même (lecture côté serveur) reste à faire.

## Mes placards (2026-11-03, maquette validée « Mes placards », 4 lots)

La liste de courses devient un suivi de ce qu'on a chez soi : le ticket scanné range chaque produit dans un RAYON (Épicerie · Frais ·
Fruits et légumes · Surgelés · Boissons · Ménager · Hygiène · Autre, `kDefaultAisles`, réglables) et le passe « J'en ai » au placard ;
trois états seulement (J'en ai · Bientôt fini · Plus rien, `PantryState`, jamais de quantité) ; un produit HABITUEL (`staple`) revient
sur la liste dès qu'il n'y en a plus. Le magasin (`store`) reste une autre information. **Lot 1 livré (données + logique + Claude,
rien de visible)** : `data/meta.groceries.pantry {<mot>: {label, aisle, state: have|low|out, staple?, boughtAt?}}`, `aisles: [..]`,
`memory.<mot>.aisle`, `items.<id>.aisle`, `Expense.byAisle` (centimes par rayon d'une dépense de courses). Logique pure
`utils/pantry.dart` ↔ `functions/src/pantry.ts` (**garder alignés** : `kAisleKeywords` / `AISLE_KEYWORDS`, même ordre — Ménager,
Hygiène, Surgelés, Boissons, Épicerie prioritaire (sauce, conserve…), Frais, Fruits et légumes, Épicerie ; mots entiers sans accents,
pluriel en s / x) : `guessAisle`, `aisleFor` (mot retenu → placard → deviné → Autre), `withPantryState`, `nextPantryState`,
`afterPurchase`, `pantryByAisle`, `pantryNeeds` (bientôt fini / plus rien hors liste), `withAisleAdded` (avant Autre) /
`withAisleRenamed` (partout ; nom existant = fusion) / `withAisleRemoved` (vers Autre, Autre reste), `aisleSplit`. `AppLogic` :
`setPantryState`, `updatePantryItem`, `removePantryItem`, `addAisle` / `renameAisle` / `removeAisle` ; `addGrocery(aisle:)` ;
`checkoutGroceries` pose `byAisle` et passe les produits achetés « J'en ai ». `FirestoreSync.setPantryItems` / `setGroceriesFields`.
MCP (⚠️ `firebase deploy --only functions`) : `record_receipt` lignes `{name, aisle}` (nom simple du produit, rayon) → placard « j'en
ai » daté, dépense `byAisle`, résumé « Par rayon » ; `get_pantry(aisle?, state?)` ; `update_pantry(items:[{label, state?, aisle?,
staple?, remove?}])` (quand l'utilisateur DIT ce qu'il a) ; `manage_aisles(action: list|add|rename|delete, aisle?, newName?)` (à la
demande seulement) ; `add_shopping_item {aisle}` ; `get_shopping_list` montre le rayon. **Lot 2 livré (écran)** : `widgets/pantry_sheet.dart` — `showPantrySheet` (`showFiche`) : « n produits », ligne bientôt fini · plus rien, bandeau « Achats du … · n produits rangés » (dernier `boughtAt`), champ « J'ai… » (produit « J'en ai », rayon deviné, SnackBar « Modifier »), puces des rayons (filtre), sections par rayon (pastille `aisleColor`, palette fixe par position), ligne = nom + « habituel · à racheter / sur la liste · acheté le … », pastille d'état (tap = suivant, `nextPantryState`), tap = `showPantryItemEditor` (CHEZ TOI · RAYON · Produit habituel · Retirer), glisser = retirer (« Annuler ») ; « Gérer les rayons » = `showAislesSheet` (renommer, retirer, ajouter avant Autre). Entrées : « Mes placards › » sous le titre de la feuille Courses (`open-pantry`) et dans la feuille Repas. **Lot 3 livré (liste par rayon)** : `groceryRows` porte le rayon (`GroceryRow.aisle`, `aisleFor`), n'ajoute plus un ingrédient du menu qu'on a « J'en ai » (sauf déjà au panier ; `menuCoveredByPantry` → ligne « n ingrédients du menu déjà au placard : … ») et ajoute ce que le placard demande (`source: 'pantry'`, `pantryKey`, `pantryState` : « plus rien au placard » / « bientôt fini au placard », étiquette « habituel ») ; cocher une ligne du placard = `AppLogic.basketPantryRow` (devient une ligne de la liste, au panier). `rowsByAisle` : la feuille Courses range chaque endroit par rayon (pastille `aisleColor`), le mode magasin aussi ; l'éditeur d'une ligne a QUEL RAYON ? Finances : COURSES PAR RAYON dans la page d'une catégorie (`aislesOf`, d'après `Expense.byAisle`). **Lot 4 livré (cuisiner avec ce qu'on a)** : logique pure `dishReadiness` (ce qu'on a — J'en ai ou Bientôt fini —, `low`, `missing` = Plus rien ou inconnu), `doableDishes` (tout est là d'abord, puis à un ingrédient près, plus de produits du placard à égalité ; jamais un plat sans ingrédient), `finishCandidates`. « Mes plats » (`DishesSheet(logic:)`) : section AVEC CE QUE TU AS (5 au plus, « tous les ingrédients au placard » / « il manque … », k / n) ; fiche d'un plat (`DishSheet(logic:)`) : ✓ / ! / ✕ devant chaque ingrédient, « Ajouter les n manquants à la liste » (`dish-add-missing`, sauf déjà listés), « Tout est au placard. » ; feuille Repas, après « ✓ Mangé, équilibré » d'un plat : « Tu as fini quelque chose ? » (puces des ingrédients du plat au placard, `_askFinished` → « Plus rien »). `showDishesSheet` / `showDishSheet` prennent `logic` (feuille Repas, Les repas de la semaine). **Les 4 lots sont livrés.** **Ingrédients du menu libres** (2026-11-03, retour user : « ribs » ne se supprimait pas et n'allait pas en Frais ; un ingrédient ne doit pas vivre que par son plat) : dans la feuille Courses, glisser une ligne du menu = retirée de la liste pour la semaine (`Groceries.skippedMenu`, `data/meta.groceries.skipped.<lundi>`, `AppLogic.skipMenuLine`, « Annuler ») ; appui long = elle devient une ligne libre (`detachMenuRow` : `GroceryItem` `source:'menu'`, quantité, domaine, rayon, magasin gardés, la ligne du menu passe en `skipped`) et l'éditeur s'ouvre ; l'éditeur d'une ligne a « J'en ai déjà » (`alreadyHave` : placard « J'en ai », ligne retirée). Rayon Frais : + ribs, travers, côte, bacon, filet, rôti, cuisse, aiguillette, nugget, cordon bleu, veau, agneau, canard, gigot, blanc de poulet, escargot (app et serveur). **Le placard dit ce qu'on a, la liste ce qu'on veut acheter** (2026-11-04, retour user : des choses épuisées qu'on ne veut pas racheter maintenant, des lignes du placard impossibles à retirer) : seuls les produits HABITUELS reviennent tout seuls sur la liste (`pantryNeeds` filtre `staple`) ; un produit ordinaire à « Plus rien » reste noté au placard, son éditeur propose « Ajouter à la liste de courses » (`pantry-add-to-list`) ; glisser une ligne du placard dans la feuille Courses = « Pas cette semaine » (`pantryRowKey`, rangée dans `skippedMenu.<lundi>` avec les lignes du menu, l'état du placard ne bouge pas, « Annuler ») ; appui long sur une ligne du placard = son éditeur (CHEZ TOI · RAYON · Produit habituel) sans quitter la liste. Tuto ⓘ `kRuleGroceries` (`utils/game_rules.dart` : trois sources · toucher = panier · appui long = modifier · glisser = retirer · le placard dit ce que tu as · en caisse) à côté du titre de la feuille Courses et de Mes placards (ouvert sur la carte du placard).

## Où va mon argent (2026-11-03, maquette validée « Où va mon argent », 2 lots)

Le mois en un coup d'œil par domaine, enveloppe ou magasin, jusqu'au ticket et ses articles. **Pas de photo** (décision user) : le
ticket est RECOMPOSÉ à partir de ce que Claude a lu. **Lot 1 livré (ticket conservé)** : `Finances.receipts {<id>: Receipt {ymd,
time?, store?, place?, ref?, total, envelopeId, lines: [ReceiptLine {label (imprimé), name (simple), price (centimes payés),
domainId?, projectId?, aisle?}], at?}}` (`utils/finances.dart`, `FirestoreSync.setFinanceReceipt`) ; `Expense.receiptId`. Logique
pure `utils/receipts.dart` : `receiptParts` (par domaine · projet, remise au prorata, `byAisle`), `receiptExpenses` (ids stables
`<ticket>-<n>`), `withReceiptLineDomain`, `expensesOfReceipt`, `receiptOf`. `AppLogic.setReceiptLineDomain` réécrit le ticket et
recalcule ses dépenses. Fiche `widgets/receipt_sheet.dart` (`showReceiptSheet`) : le ticket « papier » (magasin · lieu, date heure,
« Ticket n° », lignes imprimées, TOTAL), LES ARTICLES (nom, pastille domaine · rayon, prix ; tap = changer le domaine), RÉPARTI
(barre + une ligne par domaine). Feuille Finances : tap sur une dépense d'un ticket conservé = sa fiche (au lieu de l'éditeur).
MCP `record_receipt {store, place, time, ref}` conserve le ticket ligne par ligne (`ReceiptPlan.lines`) et pose `receiptId` sur ses
dépenses (⚠️ `firebase deploy --only functions`). Les tickets d'avant n'ont pas de fiche (dépense « Courses · Lidl » + articles).
**Lot 2 livré (le mois)** : logique pure `utils/month_spend.dart` — `monthSpends` (dépenses + parts de tickets + fixes passés hors revenus, jusqu'à aujourd'hui, les plus récentes d'abord ; `SpendItem.store` = magasin du ticket, sinon « Courses · X » → X, sinon la note), `MonthBy` domain · envelope · store, `monthCategories` (« Sans domaine » puis « Fixes » `kFixedKey` en fin), `categoryHint` (« 4 tickets · Courses, Maison »), `breakdown` (domaine → enveloppes, sinon → domaines), `shiftMonth`, `monthName`. Carte `widgets/money_month_card.dart` (`MoneyMonthCard`, sous « Mon année › » dans la feuille Finances, `money-month`) : OÙ VA MON ARGENT · MOIS ‹ ›, total, « dont n € en k tickets lus par Claude », Domaines · Enveloppes · Magasins, barre empilée, une ligne par catégorie (indice, montant, %) ; tap = `showSpendCategorySheet` : PAR ENVELOPPE / PAR DOMAINE, TICKETS ET DÉPENSES (magasin, « 3 nov. · ticket 4521 · 5 articles », « sur 62,40 » pour une part ; tap = fiche du ticket ou éditeur), OÙ, CE MOIS. L'ancien bloc « CE MOIS · PAR DOMAINE DE VIE » est retiré (restent PROJETS CE MOIS).
**Dépenses côté Claude** (2026-11-03, ⚠️ `firebase deploy --only functions`) : `list_expenses(from?, to?)` (défaut : mois en cours, ids, note, enveloppe, domaine, articles, ticket) et `delete_expenses(expenseIds? | receiptIds?, wholeReceipt?, apply)` — à la demande seulement, `apply:false` = aperçu ; un ticket retiré emporte toutes ses dépenses, une part de ticket retirée seule laisse le ticket (`wholeReceipt:true` = tout). Retrait définitif (comme « Supprimer cette dépense » de l'app). Logique pure `functions/src/expenses_mcp.ts` (`expensesIn`, `expenseLine`, `planDelete`). **Corriger** (2026-11-03, retour user : ajouter « K-Market » à un ticket déjà lu) : `update_receipt(receiptId, store?, place?, time?, ref?, date?)` (`""` = retirer ; prix, articles, placards inchangés ; les dépenses du ticket suivent — note « Courses · magasin » sauf note écrite à la main, date) et `update_expense(expenseId, note?, amount? €, envelope?, domain?, projectId?, date?)` (montant / date d'une part de ticket refusés) ; `planReceiptUpdate`, `planExpenseUpdate`, `noteForStore`.

## Repas et menu (2026-11-01, maquette validée « Repas et menu »)

Une feuille « Repas » comme Sommeil et Sport ; le plat est la seule chose à saisir, une fois (nom, portions, temps, ingrédients
avec quantités) ; la semaine pose les plats (un plat ×3 remplit les midis suivants avec les restes) ; la liste de courses fait la
somme des ingrédients (« Pâtes 1 kg · pour Bolognaise, Pâtes au thon »). Reprend l'ancienne bibliothèque `recipes` et la liste de
l'artefact `weekly_menu` (lisible par `get_shopping_list`). Les repas restent des besoins de base : seuls « Cuisiner en avance » et
« Courses » peuvent devenir des blocs. **Lot 1 livré (Mes plats)** : `Recipe.portions` (défaut 2) et `Recipe.minutes` ; logique pure
`utils/meals.dart` (`parseIngredientLine` / `parseIngredients` : « 2 oignons », « 1 kg pâtes », « Bœuf haché 500 g », plusieurs par
ligne séparés par des virgules ; `ingredientSuggestions` = ingrédients des autres plats, du plus fréquent ; `sortDishes` = les plus
faits · pas faits depuis `kStaleDishDays` (14) j · pas encore cuisinés ; `sinceLabel`) ; écrans `widgets/dishes_sheet.dart` —
`showDishesSheet` (recherche plat ou ingrédient, sections, « Nouveau ») et `showDishSheet` (nom, portions − / +, temps, ingrédients
avec quantité touchable, ✕, ligne d'ajout, suggestions, Créer / Enregistrer, « Retirer ce plat » = `deleted`). Entrée provisoire :
menu ⋯ (la feuille Repas du lot 3 la remplacera). **Lot 2 livré (menu + courses)** : logique pure
`utils/meal_plan.dart` — stockage `data/meta.meals {plans: {<lundi>: {<ymd|midi|soir>: PlannedMeal {recipeId?, title, portions,
out?}}}, shopping: {<lundi>: {checked: [clés], extra: [{label, qty}]}}}` (`parseMeals`, `AppLogic.meals` / `mealWeek` / `setMeal` /
`setShoppingChecked` / `setShoppingExtra`, `FirestoreSync.setMealSlot` / `setShopping`, flux meta de main.dart via `_mealsJson`,
dans `kBackupMetaKeys`) ; `leftoversOf` (un plat de n portions remplit les n − 1 MIDIS suivants restés vides) ; `shoppingFor` (les
ingrédients de chaque plat posé, une fois par plat, additionnés par libellé — `sumQty` : « 500 g + 500 g = 1 kg », unités
différentes jointes « 500 g + 1 boîte » —, provenance `from`, puis les ajouts à la main). Écrans `widgets/meal_week_sheet.dart` :
`showMealWeekSheet` (« Les repas de la semaine », ‹ › semaines, midi et soir des 7 jours, tap = plat de la bibliothèque · Nouveau plat ·
Dehors / libre · Vider ; sur une case de RESTES (2026-11-02, retour user : vider ou remplacer une case de restes les poussait au midi suivant) : « Retirer ces restes » (une portion de moins, les autres restes remontent sur les midis libres les plus proches, `removeLeftoverAt` ; vider un « Dehors » fait aussi remonter les restes) · « Pas de restes de ce plat » (1 portion) ; sur un plat : Portions − n + ; restes en « ↳ les restes · … » ; bouton « Liste de courses · n à prendre », lien « Mes plats › ») et
`showShoppingSheet` (lignes à cocher avec provenance et quantité, « + Ajouter », DANS LE PANIER). **Lot 3 livré (feuille Repas)** : `PlannedMeal.ate`
(`ok` équilibré · `other` autre chose, `withAte`) ; logique pure `utils/meal_day.dart` — `isBalancedMealRoutine` (routine « Repas »,
« équilibré »), `isCookActivity` (« Cuisiner »), `isEatActivity` (« Manger », « Repas »…), `momentOfMeal` (avant 16 h = midi),
`currentMealMoment` (midi jusqu'à 15 h), `mealWeekView` (les restes d'un plat à plusieurs portions comptent comme « prévu », 2026-11-03 ; case par repas : équilibré = +1 de la routine dans le moment ou `ate:ok` ;
autre chose = `ate:other`, chrono Manger ou Dehors ; rien noté ; prévu ; repas équilibrés / comptés, midis sans rien, chrono Cuisiner
de la semaine, heures moyennes du déjeuner et du dîner d'après Manger). Écran `widgets/meal_sheet.dart` (`showMealSheet`, ⓘ
`kRuleMeals`) : chip « k / n équilibrés », CE MIDI / CE SOIR (plat prévu ou restes, portions, temps ; ▶ Cuisiner = chrono Cuisiner ·
« ✓ Mangé, équilibré » = `ate:ok` + `routinePlus` de la routine + `recordMealCooked` · « Autre chose… » — depuis le 2026-11-03 (retour user : il notait sans rien demander) une feuille « Qu'as-tu mangé ? » (`_otherMeal` : texte, un de ses plats en puces `sortDishes`, Dehors, « C'était équilibré » → `ate:ok` + le +1, sinon `ate:other`) ; une fois noté, « ✓ Noté : Sandwich » + « Changer » + « Effacer » (`_clearMeal` : la case redevient « prévue », ou se vide si rien n'était prévu, et un repas équilibré rend son +1 via `routineMinus`). Un plat PRÉVU reste prévu (restes, courses) : on note seulement ce qu'on a mangé à la place (`PlannedMeal.ateWhat`) ; une case créée seulement pour noter un repas porte `noted` ; « ✓ Mangé » sur des restes crée une case notée « les restes · … » (`kLeftoverPrefix`) qui consomme sa portion au lieu de pousser les restes suivants (`leftoversOf`)), CETTE SEMAINE (grille midi /
soir), trois chiffres, TES HEURES DE REPAS, « Les repas de la semaine », Mes plats ›, Liste de courses · n. Entrées : rond 🍽
(`kMealAccent`) dans la barre du haut après Sport, ligne « Repas · k / n équilibrés » dans Domaines (`_mealLine`) ; tuile Repas de Ma vie.

## Repas en 3 familles (2026-11-04, spec + maquette validées, handoff `docs/specs/repas-3-familles-2026-11/README.md`, 4 lots)

Un repas = briques de 3 familles (protéines · féculents · fibres), 2 sur 3 suffisent ; ail, oignon, sauces, épices,
desserts = accompagnements (affichés, jamais comptés) ; légumineuses = féculent ET protéine. Trois créneaux : petit-déj ·
midi · soir (pas de collation). **Lot 1 livré (familles des produits, rien de visible)** : logique pure
`utils/meal_families.dart` ↔ `functions/src/meal_families.ts` (**garder alignés** : `kFamilyKeywords` / `FAMILY_KEYWORDS`,
même ordre ; le mot-clé le plus LONG gagne, à égalité la première famille de la liste) — `guessFamilies`, `parseFamilies`
/ `formatFamilies` (accompagnement exclusif), `familiesFor` (retenue `data/meta.groceries.families.<mot>` → devinée →
rayon Ménager · Hygiène · Boissons = aucune → accompagnement), `pantryByFamily` (J'en ai et Bientôt fini, deux familles =
deux places), `withFamilies`. `Groceries.families`, `AppLogic.setFoodFamilies`, `FirestoreSync.setFoodFamily`. MCP (⚠️
`firebase deploy --only functions`) : `record_receipt` lignes `{family}` (retenue pour le mot), `update_pantry {family}`
(`""` = automatique), `get_pantry` sans filtre ajoute « PAR FAMILLE ». Lots 2-4 (petit-déj + composer un repas,
suggestions + MCP repas, placards par famille) : voir le handoff.
**Lot 2 livré (petit-déj + composer un repas)** : `kMealMoments` = `petit-dej · midi · soir` (`kMealMomentShort` matin · midi ·
soir, `kMealMomentLabel`, `mealMomentTitle` CE MATIN / CE MIDI / CE SOIR) ; `momentOfMeal` / `currentMealMoment` : avant 10 h 30
(`kBreakfastEndMin`) = petit-déj ; `mealWeekView` affiche le petit-déj mais les chiffres (équilibrés, comptés, midis sans rien)
restent sur midi et soir ; les restes ne vont toujours qu'aux midis. `PlannedMeal.components` (`MealComponent {label, families}`,
`isComposed`, conservés par `withAte` / `withPortions`). Logique pure `utils/meal_compose.dart` : `coveredFamilies`,
`isValidMeal` (≥ 2 familles), `composedTitle` (protéines · féculents · fibres), `sidesOf`, `isBreakfastItem` (appris
`learnedBreakfast` ou mots `kBreakfastKeywords`), `composedHistory`, `optionsFor` (placard par famille, filtré au petit-déj),
`suggestMeals` → `MealIdea` (3 familles +3 / 2 : +1 ; Frais ou Fruits et légumes acheté il y a > 3 j, ou bientôt fini, +2 « … à
finir » ; déjà composé +1 ; même protéine qu'au repas d'avant −2 hors petit-déj ; identique ≤ 3 j −3 ; 3 idées). Écran
`widgets/meal_compose_sheet.dart` (`showMealComposeSheet(logic, monday, ymd, moment)`) : sélecteur Petit-déj · Midi · Soir (✓ si
posé), IDÉE AVEC CE QUE TU AS (« Je prends » · « Autre idée »), une rangée de pastilles par famille (couleurs `kFamilyColors`,
« Autre » = brique tapée — depuis le 2026-11-04 (bug user : « Côtes de porc » choisie sans se voir) elle passe au placard « J'en ai » avec la famille de sa rangée et s'affiche choisie dans la rangée, SnackBar « ajouté au repas et à tes placards »), « Avec (facultatif) » pour les accompagnements, assiette à 3 cases, « Valider · n familles sur 3 » — **plusieurs briques par famille** depuis le 2026-11-05 (retour user : œufs ET bacon ; `_pick` = liste par famille, toucher ajoute ou retire, la case de l'assiette dit « Œufs + Bacon ») ; une brique choisie reste dans sa rangée même si le placard ne la propose pas à ce moment (bug user : « Bacon » tapé au petit-déj était choisi sans se voir) ; + bacon, saucisse, saumon fumé, avocat dans `kBreakfastKeywords` —
dès 2. **Choisir le jour** (2026-11-05, retour user : préparer vendredi depuis la feuille d'aujourd'hui) : titre « Composer · demain / vendredi 6 nov. » et une rangée des 7 jours de la semaine (`_dayStrip` : point = un repas déjà posé, ‹ › = même jour de la semaine d'avant / d'après) ; changer de jour recharge le créneau de ce jour et écrit dans SA semaine (`_ymd`, `_monday`). Entrées : bouton « Composer » / « Recomposer » de la carte CE MATIN / MIDI / SOIR de la feuille Repas, tap sur une case de
la grille CETTE SEMAINE (trois rangées matin · midi · soir), « Composer avec ce que j'ai » en tête du choix d'un repas dans « Les
repas de la semaine » (trois cases par jour).
**Lot 3 livré (MCP repas)** (⚠️ `firebase deploy --only functions`) : logique pure `functions/src/meal_plan_mcp.ts` (`parseMoment`
petit-dej · midi · soir et alias, `covered`, `composedTitle` aligné sur l'app, `toComponent` — famille donnée sinon celle du mot —,
`composedHistory`, `toFinish`, `mealOptionsText`, `planMeals` : refuse un repas à moins de 2 familles, garde `ate` / `ateWhat`).
`get_meal_options(date?, moment?)` = créneau(x), placard par famille, À FINIR, derniers repas composés, protéine du repas d'avant ;
`plan_meals(meals:[{date, moment, components: ["Riz" | {label, family}], clear?}], apply)` écrit
`data/meta.meals.plans.<lundi>.<ymd|moment>` (`{title, portions: 1, components}`), aperçu par défaut.
**Lot 4 livré (placards par famille)** : Mes placards (`pantry_sheet.dart`) — trois compteurs Protéines · Féculents · Fibres sous
le bandeau d'achats (`_familyCounter`, `pantryByFamily`, « plus rien » en ambre quand une famille est vide ; tap = filtre `_family`,
combiné au filtre de rayon) ; éditeur d'un produit (hors Ménager · Hygiène · Boissons) : FAMILLE POUR LES REPAS = « Auto · … »
(devinée) · Protéines · Féculents · Fibres · Accompagnements · Féculents + Protéines → `AppLogic.setFoodFamilies`. **Les 4 lots
sont livrés.**

## Finances, 100 % manuel (2026-11-02, maquette validée « Suivi des finances »)

Objectif user « Reprendre mon budget en main 100 % manuel · 90 jours suivis » : une feuille Finances comme Sommeil, Sport et Repas ;
noter une dépense en cinq secondes, « Rien dépensé » en un tap ; un **jour suivi** (au moins une dépense notée ce jour-là, ou « Rien
dépensé ») coche une fois la routine « Suivre mon budget » (`AppLogic.budgetRoutine` : carte `budget` du catalogue, sinon
`isBudgetRoutineName`). Pas de synchronisation bancaire ni d'import (voulu). Le coach ne voit jamais un montant. **Lot 1 livré (données
+ logique)** : logique pure `utils/finances.dart` — montants en CENTIMES ; `Envelope {id, name, monthly}` (plafond, 0 = aucun ;
`kDefaultEnvelopes` Courses · Essence · Sorties · Maison · Imprévus), `Recurring {id, name, amount, day, income?}` (fixe ou revenu
mensuel), `Expense {ymd, amount, envelopeId, note?}`, `Paid` (fixe passé : montant réel, jour coché), soldes `checks`. Stockage
`data/meta.finances {envelopes, recurring, expenses: {<id>: …}, nothing: [ymd], months: {<YYYY-MM>: {paid: {<id>: …}}}, checks: {<ymd>:
cents}}` (écritures ciblées `FirestoreSync.setFinanceExpense` / `setFinancePaid` / `setFinanceCheck` / `setFinanceFields`, flux meta de
main.dart via `_financesJson`, dans `kBackupMetaKeys`). Une dépense ne se note que pour aujourd'hui ou hier (`canLogOn`, journée vécue) ;
`trackedDays` / `trackingStreak` / `trackedSince` ; `monthSummary` (reste à vivre = revenus − fixes − dépenses, montant réel d'un fixe
passé sinon prévu ; `EnvelopeMonth.expected` = plafond × jour / jours du mois, `ahead`) ; `balanceCheck` (dernier solde recopié avant
aujourd'hui − dépenses − fixes passés + revenus cochés depuis → `expected`, `gap`) ; `euros` / `parseEuros`. `AppLogic` : `finances`,
`logExpense` (retire le « rien dépensé » du jour), `removeExpense`, `setNothingSpent`, `saveEnvelopes`, `saveRecurring`, `setPaid`,
`recordBalance` ; `_countTrackedDay` pose le +1 (hier : hit à 22 h dans la journée vécue d'hier). Limite : tout vit dans le doc meta
(≈ 30 Ko par an à deux dépenses par jour).
**Lot 2 livré (écrans)** : `widgets/finance_sheet.dart` — `showFinanceSheet` (accent `kMoneyAccent`, ⓘ `kRuleFinances`) : chip « 🔥 n jours
suivis », RESTE À VIVRE du mois (sans revenus posés : « n € dépensés » + « Revenus et fixes › »), AUJOURD'HUI (dépenses du jour —
glisser = retirer, « Annuler » —, « + Dépense » · « ✓ Rien dépensé », « Hier n'est pas suivi : Dépense d'hier · Rien hier »),
ENVELOPPES DU MOIS (barre + trait blanc de l'attendu, ambre en avance, rouge au-delà du plafond ; tap = plafond), LES FIXES (revenus ↓
puis fixes par jour du mois ; tap = coché avec le montant réel / décoché ; ambre si la date est passée), grille des 90 JOURS SUIVIS
(plein = dépense, clair = rien dépensé). `showExpenseSheet` (montant clavier ouvert, enveloppe = la dernière utilisée, note, Aujourd'hui
· Hier) — **corriger une dépense** (2026-11-03, retour user : le glisser pour retirer était introuvable) : tap sur une dépense = la même feuille déjà remplie (`showExpenseSheet(edit:)` → `AppLogic.updateExpense`, id et heure gardés), « Enregistrer » · « Supprimer cette dépense » (« Annuler » = `restoreExpense`, domaine et heure compris) ; les dépenses d'HIER sont aussi listées sous AUJOURD'HUI, avec l'aide « Touche une dépense pour la corriger ou la supprimer » ; **depuis n'importe où** (2026-11-04, bug user : une amende de l'avant-veille ne se supprimait pas depuis « Où va mon argent », la feuille se fermait sans rien retirer) : `editExpense` / `removeExpenseWithUndo` (`finance_sheet.dart`) font corriger + supprimer + « Annuler » au même endroit, et la feuille d'une dépense plus ancienne garde son jour en premier choix, `showEnvelopesSheet` (renommer, plafond, ajouter, retirer), `showRecurringSheet` (revenus et fixes : nom, montant, jour). Ma vie :
nature `DomainNature.money` (devinée pour financ · budget · argent · compta), tuile FINANCES = le SOLDE DU COMPTE (`accountNow`, retour user 2026-11-03) · « sur ton compte · k / 90 jours suivis », mini-graphique = la version mini de la courbe 30 jours de la feuille (`FinanceFlowMini` : solde + barres entré / sorti, point du jour réduit à 2,5 px, 2026-11-04) ; sans solde posé, reste à vivre ou dépensé ce mois comme avant.
**Lot 3 livré (le point de la semaine)** : `widgets/balance_check_sheet.dart` (`showBalanceCheck`) — « Ton compte dit ? » (solde recopié,
case « À découvert »), interrupteur « Chrono Budget » (activité-temps du nom budget, `budgetTimeActivity`, jamais lancé sans geste) ;
premier point = base posée ; ensuite le calcul (point précédent − dépenses − fixes passés + revenus reçus = « D'après l'app », écart,
`gapIsZero` < 1 €) et le classement : écart négatif → « Noter n € oubliés » (choix de l'enveloppe, Imprévus en avant, note « oubli ·
point du … ») ou « C'est lui » sur un fixe pas encore coché ; écart positif → un revenu pas coché ; « Garder ce solde tel quel » ou
« Je vérifierai plus tard ». Le solde posé devient la base du point suivant (`recordBalance`). Carte LE POINT DE LA SEMAINE dans la feuille
Finances (`checkDue` : jamais fait ou ≥ 7 jours, `lastCheckYmd`). **Les 3 lots sont livrés.**
**Indépendant : rentrées, solde de départ, compte en direct** (2026-11-02, retour user : des factures, pas un salaire) : `Income {ymd, amount,
from?, domainId?, projectId?, at?}` (`finances.incomes`, `AppLogic.addIncome` / `removeIncome` / `restoreIncome`,
`FirestoreSync.setFinanceIncome`) — « + Rentrée » à côté de « + Dépense » (`showIncomeSheet` : montant, De qui ?, domaine — un domaine de
travail par défaut, `defaultIncomeDomain` —, projet, Aujourd'hui · Hier · un autre jour jusqu'à 90 j), section RENTRÉES CE MOIS (glisser =
retirer, « Annuler »). **Client d'une rentrée** (2026-11-03, retour user) : DE QUI ? = puces des clients (`incomeClients`, logique pure `utils/income_clients.dart` : dossiers de projets vivants, puis noms déjà tapés sur des rentrées, récents d'abord) + champ « Un autre client » ; un dossier choisi pose `Income.clientId`, son domaine et limite POUR QUEL PROJET DE … à ses projets (`projectsOfClient`) ; `incomeByClient` prêt pour un « par client ». Types de clients (organisme / individuel) : plus tard. Les rentrées comptent dans le revenu du mois (`monthSummary`) et dans le point de la semaine. Chaque mouvement porte
son heure (`Expense.at`, `Income.at`, `Paid.at`) et chaque solde recopié la sienne (`finances.checksAt`) : le même jour, seul ce qui est
noté APRÈS le solde s'y ajoute (`_after`, sans heure = déjà dans le solde). **Le compte en direct** (`accountNow` → `AccountNow`) : dernier
solde recopié (aujourd'hui compris) − dépenses − fixes passés + rentrées et revenus reçus depuis ; reste à vivre = compte + revenus
mensuels pas encore reçus − fixes du mois pas encore passés. En tête de la feuille : SUR TON COMPTE · d'après le solde du … (dès qu'un solde
existe, sinon le reste à vivre « revenus − fixes − dépenses » et le bouton « Ton compte dit ? · Poser mon solde »), lien « Mettre à jour le
solde » (`askBalance`, n'importe quand : le solde devient la base, SnackBar avec l'écart « une dépense oubliée ? »).
**Solde et dépenses du même jour** (2026-11-03, bug user : une amende notée le soir après le solde n'était pas retranchée) : face à un
solde horodaté, un mouvement du même jour SANS heure compte après lui (`_after` ; un ancien solde sans heure contient tout son jour).
Le calcul se lit sous le montant (`_accountDetail` : « solde du … à HH:MM · depuis : −… de dépenses, −… de fixes, +… reçus », champs
`AccountNow.sinceAt` / `spentSince` / `outSince` / `inSince`) ; une dépense du jour notée AVANT le solde (`AccountNow.before`) est dite
« supposée déjà dedans » avec le lien « Pas encore dedans · la retrancher » (`AppLogic.expenseAfterBalance` : son heure passe juste après
le solde ; un ancien solde sans heure est d'abord horodaté juste avant cette dépense).

**Finances, en courbes** (maquette validée 2026-11-03, 2 lots). **Lot 1 livré (30 jours)** : logique pure `utils/finance_charts.dart`
(`flowSeries` : un `DayFlow` par jour — rentrées (ponctuelles + revenus cochés), sorties (dépenses + fixes passés), solde de fin de
journée = `accountNow(f, ymd)` d'après le dernier solde recopié jusqu'à ce jour, null avant le premier (courbe non tracée), `checked`,
libellés ; `flowTotals`). Carte `widgets/finance_flow_card.dart` (`FinanceFlowCard`) sous « Sur ton compte » : 30 j · 90 j, courbe du
solde (points = soldes recopiés), barres par jour entré ↑ / sorti ↓ (échelle racine), tap / glisser = détail du jour, trois chiffres
rentré · sorti · net. **Lot 2 livré (Mon année)** : lien « Mon année › » sous la carte → `widgets/finance_year_sheet.dart`
(`showFinanceYearSheet`) : choix de l'année (`financeYears`), rentré · dépensé (dépenses + fixes) · gardé et moyenne par mois
(`yearSummary` : du premier mois suivi au mois en cours), Par enveloppe · Par domaine · Fixes (`yearCategories`, `YearBy`), une barre
par mois empilée (palette catégorielle fixe, couleur du domaine en vue domaine ; tap = détail du mois), une ligne par catégorie (total,
/ mois, plafond, 12 mini-barres, `trend3` = 3 derniers mois clos face aux 3 d'avant). Tap sur une enveloppe = son année : barres face
au plafond en pointillés, `monthsOverCap`, LES PLUS GROSSES (`biggestOf`), CE QUE ÇA DIT, « Changer le plafond » (`editEnvelopeCap`,
partagé avec la feuille Finances). **Les 2 lots sont livrés.**

## Cockpit coach · signaux de la semaine (2026-11-01, maquette validée « Cockpit coach »)

Le coach voit ce que l'app mesure en plus des engagements : sommeil, parole tenue, Montre suisse, Métronome, journée posée la
veille. **Lot 1 livré (app)** : logique pure `utils/coach_signals.dart` — `coachSignals(...)` sur les 7 derniers jours clos
(`signalDays`) : une case par jour (`true` / `false` / `null` = rien à mesurer) pour `watch` (+ `blockers` : les 3 activités
qui ont coûté la montre, avec `domainId`), `metronome`, `parole` (jours où une parole ≥ 3 a été donnée), `cap` (`capStateOf` :
`held` · `posed` · null), et `sleep` (7 nuits en minutes, cible, moyenne, dette, coucher moyen, régularité, bloc prévu, `impact`
part en Flemme après nuits longues / courtes). Déposé par `BadgeCenter._pushSnapshot` dans `data/badges.signals` (le serveur ne
recalcule rien ; il filtrera : sommeil = consentement à part, blockers = domaines partagés). **Lot 2 livré (serveur + écrans,
⚠️ `firebase deploy --only functions`)** : consentement `sharing.games` (parole, montre, métronome, posé la veille) et
`sharing.sleep` (à part), opt-in, acceptés par `coacheeApi.updateSharing`, exposés par `listClients` ; logique pure
`functions/src/coach_signals.ts` (`signalsForCoach` filtre — rien sans opt-in, blockers des domaines non partagés retirés ;
`signalTiles`, `signalReportLines` → rapport de pré-séance, `talkingPoints` → « À aborder en séance » (4 phrases, règles fixes,
jamais d'IA ; croise parole manquée et nuit courte via `sleep.nightsBefore`), `watchFlag` pour le lot 3) ; le dashboard porte
`signals`, `signalTiles`, `talkingPoints`, `watchFlag`, `gamesShared`, `sleepShared`. Console web (`coach_console_screen.dart`) :
SA SEMAINE EN SIGNAUX (`_signalsRow`, cinq tuiles, une case par jour ; « privé » quand le sommeil n'est pas partagé) et À ABORDER
EN SÉANCE. Coaché, « Mon coach » (`coach_space_sheet.dart`) : interrupteurs MES JEUX DE LA JOURNÉE et MON SOMMEIL dans l'éditeur
de partage, puis CE QUE … VOIT / CE QU'IL NE VOIT PAS (`_sharedList` : engagements, temps et programme, badges, état, jeux,
sommeil — et toujours : domaines non partagés, texte des idées et notes, aucun export), ⓘ `kRuleCoachSharing`. **Lot 3 livré** : pastille
« À SURVEILLER » dans la console (`_CState.surveiller`, après EN RETARD, avant RIEN DE PARTAGÉ) quand les engagements tiennent mais
que `watchFlag` signale un fond qui se dégrade (5 nuits courtes sur 5+ mesurées, ou parole tenue < 50 % sur 4+ jours donnés) ;
bandeau « … un signal de fond se dégrade : nuits courtes », action « En parler en séance » (mot pré-rempli) ; aucune notification.

## Relier un client à son coach (2026-12-22, pilote coaching, lot 1 sur 3)

L'email de la fiche ne suffisait pas (email masqué par Apple, autre adresse) : le lien d'invitation (`consentLink`) porte un jeton et un CODE
court (ABCD-EFGH, 14 jours) ; la personne connectée se relie elle-même. Logique pure `functions/src/coach_link.ts` (`planClaim`, `pickFiche`,
`coachDisplayName`) ↔ `lib/utils/coach_invite.dart`. `coacheeApi` : `invitePreview` (lisible sans compte) · `claim` (accepter / refuser par jeton ou
code, compte nommé exigé) · `answer` (invitation trouvée par l'email vérifié). Une fiche reliée à un AUTRE compte n'est reprise que si rien
n'est partagé ou si ce compte n'existe plus ; changer de compte repart d'un partage vide ; couper le lien dans l'app périme les anciens liens.
Page web d'acceptation : étapes + « Ouvrir l'app » (`com.madabinghy.productivitwo://coach?token=…`) + code. App (`lib/coach_link_api.dart`) :
invitation gardée sur l'appareil (`CoachInviteStore`) le temps de se connecter ; « Mon coach » s'ouvre toujours par `_openCoachSpace` (main.dart) :
se connecter → Accepter → ce qu'on partage ; carte `CoachStepCard` en tête d'Aujourd'hui tant qu'il reste une étape (`coachStepOf`) ;
« J'ai un coach » à l'accueil d'un nouveau compte. Nom du coach vu par ses clients = `coaches/{uid}.name` (`setCoachName`, demandé avant la
première invitation). Android : le manifeste déclare le schéma de liens de l'app (sans lui, le lien de connexion par email ne rouvrait pas l'app).

## Le contrat lu par le coach (2026-12-22, pilote coaching, lot 2 sur 3)

Logique pure `functions/src/coach_contract.ts` (`buildContract`) : objectifs EN COURS des domaines partagés (`visibleObjectives` ; sans domaine =
visible seulement si tous ses engagements sont partagés), engagements = heures promises (`kind:"time"`, la plus grande promesse par activité, au
prorata des jours d'un objectif récent) puis routines des objectifs (sans objectif visible engagé : toutes celles du périmètre), tendance sur les
deux. Granularité « statuts » : ni minutes, ni valeur relevée (`done` / `target` null). Un moyen d'un domaine fermé n'apparaît nulle part.
**Heures** : l'app écrit ses dates SANS fuseau → toute comparaison en heure murale de la personne (`wallMsOf`, `tzOffsetMin`, journée vécue).
Chronos supprimés exclus (`liveSessionDocs`), chrono ouvert compté sous 16 h. Blocs du jour : projet d'un domaine fermé écarté, bloc sans domaine =
« Créneau personnel » (`blocksForCoach`). Affichage : `lib/web/coach_contract_view.dart` ; rapport de pré-séance `contractReportLines`.

## Messages du coach (2026-12-22, pilote coaching, lot 3 sur 3)

Un message du coach (`coachApi` `message`) reste un doc `assistant_messages`, reconnu par `sender: "coach"` (`PushSender`, `push_rules.ts` ;
`coach_alert` = alerte de l'Espace coach au coach, laissée à Orion). Sur le téléphone : `CoachMessageCard` au-dessus du tableau d'Aujourd'hui
(avec `CoachStepCard`), sans aucun module à allumer, tant que `readAt` est null (30 jours) ; « J'ai lu » ou l'ouverture de « Mon coach »
(`CoachMessagesSection`, SES MESSAGES) le pose. Logique pure `utils/coach_messages.dart`. Tap sur la notification = « Mon coach »
(`kPayloadCoach`, `FcmService.onCoachNotificationTap`) ; le `type` du push reste `orion_message` pour les anciennes versions. Orion mobile
n'affiche ni n'archive plus ces messages ; le web les montre toujours dans les messages de l'assistant.

## Revue du dimanche (2026-11-01, maquette validée « Revue du dimanche »)

Dix minutes le dimanche : ce qui a tenu, ce qui a avancé, ce qui a coûté (trancher), puis poser la semaine suivante. **Lot 1
livré (logique + données)** : logique pure `utils/week_review.dart` — `reviewWindowOpen` (carte du samedi 18 h au lundi midi,
journée vécue), `reviewedMonday` (semaine en cours le week-end, la précédente sinon), `weekDays`, `WeekReview {at, intention,
decisions}` (`data/meta.weekReviews.<lundi>`, `FirestoreSync.setWeekReview`, flux meta → `AppLogic.weekReviews`,
`AppLogic.saveWeekReview`, dans `kBackupMetaKeys`), `weekIntention` (phrase posée le dimanche d'avant, rappelée la semaine
suivante), `projectWeeks` (actions cochées et tâches finies par projet vivant), `stalledProjects` (vivants, pas en pause, une
action ouverte, rien coché depuis 10 j), `minutesByDomainOf`, `ReviewDecision`. `coachSignals(days:)` accepte les jours de la
semaine revue (jeux par jour, sommeil). **Lot 2 livré (écran)** : `widgets/week_review_screen.dart`
(`showWeekReviewScreen`, plein écran, accent violet `kReviewAccent`, 4 étapes et une barre) — CE QUI A TENU (contrat de la semaine
d'après `BadgeDeck.weeks`, jeux une case par jour : Métronome · Montre suisse · Parole tenue · Posé la veille, journées parfaites,
sommeil, temps dit par mode ; une valeur longue passe sous son libellé, `_row`) · CE QUI A AVANCÉ (actions / tâches, `projectWeeks` — 0 en ambre —, temps par domaine, paliers de la
semaine) · CE QUI A COÛTÉ (au plus 3 cartes : activité qui coûte la Montre suisse `watchBlockers` → Baisser à n / Pas de minimum /
Garder ; projet endormi → Viser lundi (`focusDate` de `nextAction`) / Mettre en pause / Garder ; nuits courtes ≥ 3 → « Me coucher à
HH:MM cette semaine » (texte de décision seulement) ; lien « Mise au clair » = l'ancienne `showWeeklyReviewSheet`) · LE CAP (phrase,
décisions, « Poser la semaine → » = `showPlanScreen(week: true)` qui ouvre directement la Planification de la semaine). Entrées :
`WeekReviewCard` en tête d'Aujourd'hui pendant `reviewWindowOpen` tant que la semaine n'est pas revue (« Plus tard » =
`week_review_later` en SharedPreferences), `WeekIntentionCard` « Ton cap de la semaine » la semaine suivante (✕ =
`week_intention_hidden`) — les deux attendent la première lecture du doc meta (`AppLogic.metaLoaded`, posé par le flux meta de main.dart) et des préférences (bug 2026-11-01 : la carte apparaissait au démarrage puis disparaissait), « Revue de la semaine » dans le choix de la tuile RECUL et les modes de Ma vie (plus dans le menu ⋯ depuis le 2026-11-01).

## Minimum des activités (calibration, 2026-10-30)

`AppLogic.autoAdjustStandardsRealtime` (au lancement mobile) cale `goalMin` des activités-temps sur la moyenne 30 j (monte ≥ 120 %,
descend ≤ 50 %, ±max(5, 20 %), cooldown 48 h) ; jamais une cible épinglée (`targetSource:"user"`, réglage de la fiche activité).
**Aucun chrono ou activité occasionnelle sur 30 j** (moyenne < `kOccasionalMin` = 3 min/j, ex. 30 min toutes les deux semaines ; `kIdleZeroDays`, activité d'au moins cet âge) ⇒ `goalMin = 0` = plus de minimum (sort de Montre suisse,
du minimum du domaine) ; le plancher 1 min ne s'applique plus à un 0, et la branche « seed » le remonte si l'activité revit.
MCP : `update_activity_goal` / `update_activity` acceptent `goalMin: 0` et `pinGoal` (true = épinglée comme à la main, false = rendue
à la calibration ; seulement à la demande de l'utilisateur, ⚠️ `firebase deploy --only functions`).

## Recharge (2026-10-30, maquette validée « Mode Recharge »)

La nuit sort des modes (logique pure `utils/recharge.dart` ↔ `functions/src/elan.ts`, **garder alignés**). **Début** = premier
début de sommeil APRÈS le dernier pointage d'élan réel du jour vécu : bloc dont le titre ou l'activité est un nom de sommeil
(`isSleepName` : Sommeil · Dormir · Nuit · Coucher) — **depuis le 2026-10-31, seul le chrono Sommeil démarre la recharge** (`sleepStartsOf` : sessions seulement ; serveur `rechargeStartMs(sessions:)`, `elanSummary(sessions:)` ; retour user : on ne se couche pas pile à l'heure, le mode doit continuer de compter). **Carte « Je vais me coucher »** (`BedtimeCard`, `recharge_card.dart` ; logique pure `bedtimePrompt`) en tête d'Aujourd'hui, à partir d'une heure avant le premier bloc Sommeil du soir (≥ 18 h) et jusqu'à 3 h après : demain pas planifié (doc du lendemain sans `generatedBy:"plan"` / `plannedAt`) → « Pose demain, puis au lit » (Planifier demain = `openPlan`, lien Aller me coucher) ; planifié → « Va te coucher » (lance le chrono Sommeil de l'activité du bloc, sinon « Sommeil », créée au besoin) ; « Pas encore » = 30 min de répit. **En recharge maintenant** (`AppLogic.rechargeSinceNow` /
`inRecharge`, d'après `todayBlocks`) : soir au sommeil sans pointage depuis, chrono Sommeil qui tourne, matin avant le premier
geste (pointage, +1, chrono hors repos, bloc fait). **Écrans** : `ModePill` « 🌙 Recharge » (bleu nuit `kRechargeColor` /
`kRechargeInk`), `RechargeBanner` en tête de la feuille du mode, `RechargeCard` (`widgets/recharge_card.dart`) en tête d'Aujourd'hui
— matin « Bonjour · 7 h 25 de recharge · Comment tu démarres ? » (Flemme · Normal · En forme ; sans choix le premier geste vaut
Normal, rien n'est écrit), soir « Recharge depuis 22:40 » + « Pas encore couché · garder … » (repointe le mode : la recharge attend
le chrono Sommeil). **Chrono Sommeil lancé** (2026-10-31, retour user : le bouton ne changeait rien) : si la recharge vient d'un chrono Sommeil qui tourne, le bouton devient « Pas encore couché · arrêter le chrono Sommeil » (`_stillUp` : arrête le chrono, retire la session si < 5 min, remet le mode). ⓘ `kRuleRecharge` en haut à droite de la carte (4 cartes : la nuit sort des modes · quand elle démarre · pas encore couché · au réveil). **Statistiques** : un pointage VIRTUEL de valeur `kRechargeValue` (0) ferme le dernier pointage du jour
(`withRechargeMarks`, `AppLogic.elanMarksWithRecharge` : feuille du mode, Domaines, `ElanStatsCard`, badges via `BadgeCenter`) ;
une fenêtre de recharge ne compte ni dans l'élan moyen, ni dans les créneaux, ni comme flemme (`MoodMark.lowElan` exclut 0,
`modeFromElan(0)` = Normal : ni malgré tout ni à fond) et n'est jamais « corrigée » par `dedupeMoodMarks`. Bande du jour : case
de recharge en bleu nuit. **Sieste** : un bloc de repos fait (`isRestBlock` : sommeil ou « Sieste ») n'est jamais une victoire
sur la flemme (`winsIn`, app et serveur). Jamais stocké.

## Malgré tout (2026-10-30, maquette validée « Malgré tout »)

En Flemme, c'est DÉMARRER qui compte. Une victoire sur la flemme (`flemmeWinsIn` → `FlemmeWin {at, what, how}`, `utils/elan_logic.dart` ;
`winsIn` = ses instants) = dans une fenêtre d'élan bas : un **chrono lancé dans la fenêtre et tenu `kFlemmeChronoMin` (10) min** (« 10 min,
malgré tout » comme « Tout le bloc », chrono en cours compris), une **action cochée** (`doneActionsOf(projects, activities)` : projets et
actions propres), un **bloc fait** (sauf si un chrono compté porte déjà sur son activité : une seule victoire), une **routine atteinte**.
Jamais un besoin de base (`isBasicNeedName` / `isBasicNeedBlock`, `utils/recharge.dart` : repos + Manger · Repas · Déjeuner · Dîner ·
Petit-déjeuner · Goûter ; **Cuisiner compte**, décision user). Branché : badges (`disciplineStats(sessions:, doneActions:)`), faits du jour
(`TodayFacts.flemmeWins`, `disciplineWinsToday`), feuille du mode (`buildElanDays` / `todayElanSlots`). **Écrans** : carte d'un bloc du programme
en Flemme (`DailyScheduleView.onLaunchTimed`) → bouton principal « 10 min, malgré tout », lien « Tout le bloc · n min » ; `ModePill` en Flemme =
« Flemme | n victoires » (calcul au plus une fois par minute) ; SnackBar « Victoire sur la flemme · 10 min tenues sur … · n aujourd'hui » à la
10ᵉ minute (`AppLogic.onFlemmeVictory`, `_checkFlemmeChrono` dans le tick minute, une fois par session) ; fiche du badge = la liste du jour
(`badgeToday` notes « 17:30 · Rédiger · chrono tenu 25 min ») et la règle — dès qu'il y a une victoire, même si l'élan moyen du jour dépasse 2 (journée Normal puis Flemme, bug du 2026-10-30) ; feuille du mode : section **VICTOIRES SUR LA FLEMME · n** sous les cartes Guérilla / Offensive (`_winsSection`, une ligne par victoire : quoi · comment · heure). **Règlement du soir** : un bloc coché `doneBy:"chrono"` prend
`doneAt` = fin de son créneau (`updateBlockStatus(doneAt:)`), plus 5 h le lendemain. Serveur (`elan.ts`) : besoins de base exclus des blocs et
routines ; chronos et actions comptés côté app seulement.

## Guérilla (2026-10-30, maquette validée « Mode Guérilla »)

« La flemme ou moi » : pas bien, mais debout. Lanceur ⚡ de l'en-tête d'Aujourd'hui (la carte de la feuille du mode est retirée le
2026-10-31, doublon) → écran plein `widgets/guerilla_screen.dart` (`showGuerillaScreen`) : le corps de 1 à 5 (requis
pour lancer), puis UN coup à la fois (minuteur 5 min, « Fait · suivant » · « Pas ça » sans question · « Encore 5 min » · « Je m'arrête »),
un point d'étape tous les 3 coups (eau + respirations, Mieux / Pareil → on continue, Moins bien → bilan), bilan : coups gagnés, corps
avant → après, « Sur tes n guérillas, k t'ont fait remonter », badge. File = logique pure `utils/guerilla.dart` (`buildGuerillaQueue` :
routines non atteintes de la file du moment puis « toute la journée » et libres, +1 ou +5 pour une cible ≥ 10 (`guerillaDelta`), en
alternance deux routines / une action — visées aujourd'hui puis actions propres des activités, « 5 min sur … » avec chrono ciblé si rien
ne tourne ; jamais un besoin de base ni une activité en pause). Stockage = `ChainRun` `kind:"guerilla"` + `bodyBefore` / `bodyAfter`
(`chain_runs`), jamais compté pour Enchaîneur ni Plein jour (`chainRunCounts`, `fullDay`). Badge **Guérilla** (`guerilla`, Discipline,
symbole `bolt`, paliers 1 / 5 / 15) : une guérilla compte dès 3 coups faits (`guerillaCounts`). ⓘ `kRuleGuerilla`.

**Reprenable** (2026-10-30, retour user : quitter l'app annulait tout, et un chrono lancé avant restait allumé) : la session est écrite
sur l'appareil après chaque coup (`PendingRun`, logique pure `utils/run_session.dart` ; `RunSessionStore`, `lib/run_session_store.dart`,
SharedPreferences `run_pending`, une seule à la fois, Guérilla ou Offensive). Reprenable tant que la journée vécue est la même et
l'inactivité < 45 min (`isLive`) : carte « GUÉRILLA EN COURS · n COUPS » en tête d'Aujourd'hui (`PendingRunCard`, sous `RechargeCard` :
Reprendre · Terminer ici) et carte de la feuille du mode « Reprendre la guérilla · n coups » ; la reprise repart au coup suivant
(coups faits / passés restaurés, chrono du coup interrompu arrêté puis relancé). Expirée = close telle quelle (`expiredRunOf` →
`ChainRun`, ses coups comptent). **Rouverte d'elle-même** au premier affichage d'Aujourd'hui après un lancement de l'app (`PendingRunCard._autoResumed`) ; fermer telle quelle arrête le chrono d'un coup resté ouvert ; un coup passé ou fait en < 1 min ne laisse pas de session « 0 min » (`dropShortSession`). ⚠️ `isLive` compare les dates sans tirets (bug du 2026-10-30 : `livedYmd` = `YYYYMMDD` contre `YYYY-MM-DD` stocké, toute session semblait expirée) ; appelants sur `livedTodayYmd`. Seul le bilan (« Terminer », ou quitter le bilan) clôt la session. **Chrono** : un chrono déjà
lancé à la main s'arrête au lancement de la guérilla / de l'offensive (annoncé sur l'écran de départ), sans la feuille « c'était pour quoi ».
**Alarme de fin de coup** (2026-10-30) : `CoupAlarm` (`lib/coup_alarm.dart`) = même sonnerie que le minuteur d'une routine
(`alarmSound`, package `alarm`, sans boucle, ids 43 / 44 qui alternent pour ne pas couper la fin du coup précédent) + filet
`NotificationService.scheduleCoupEnd` (id 31) si l'app est tuée ; annulée au « Fait », « Pas ça », à l'arrêt, re-posée par « Encore
5 min » / « +N min ». Le minuteur se lit sur l'heure de fin (`_endsAt`) : il continue de décompter téléphone en veille.

**Temps des coups** (2026-10-30, retour user) : le chrono d'un coup tourne sur l'activité de l'action (sinon celle du projet) ; un
coup de ROUTINE lance aussi le chrono sur l'activité liée de la routine (`Activity.linkedActivityId`) ; une action de projet sans
activité demande, au moment du coup et une fois par action, « Où compter ce temps ? » (`askCoupActivity`,
`widgets/coup_activity_sheet.dart` : pour cette action = `linkedActivityId` via `patchActionOf` · pour tout le projet =
`linkProjectActivity` → `Project.linkedActivityId` via `saveProject` · Sans chrono). Offensive : ligne « Le temps de ce projet ne
compte nulle part · Lier une activité » au départ quand aucune action prête du front n'a d'activité (`_unlinkedFront`) ; le chrono
de l'action précédente s'arrête quand la suivante n'a pas d'activité.

**Routines branchées** (2026-11-04, retour user : la Guérilla proposait « Planifier ma journée » sans moyen de le faire, et « un verre
d'eau » au point d'étape sans pouvoir le compter) : logique pure `utils/linked_routines.dart` — carte du catalogue d'abord
(`planifier-journee`, `boire-eau`), sinon le nom (`isPlanRoutineName`, `isWaterRoutineName`, `planRoutineOf`, `waterRoutineOf`,
`isPlanRoutine`) ; `AppLogic.planRoutine` / `waterRoutine`. **Planifier ma journée** = la porte de l'écran de planification : poser la
journée dans `plan_screen.dart` (`_save`, demain comme la fin d'aujourd'hui) donne le +1 du jour vécu à la routine, une fois
(`AppLogic.countPlannedDay`) ; dans la Guérilla, son coup affiche « Planifier maintenant » (`_planNow` : minuteur et chrono arrêtés,
`showPlanScreen`, au retour journée posée = coup fait sans second +1, sinon le coup reprend) ; lanceur de routines (`RoutineLauncher(onPlan:)`)
et Journée parfaite (`RoutinesDayView(onPlan:)`) : lanceur 🧭 au lieu de ▶ / ⏱. **Point d'étape** : bouton « +1 verre d'eau · n / cible »
(`_waterButton`, `guerilla-water`) quand une routine d'eau existe.

## Offensive (2026-10-30, maquette validée « Offensive »)

L'équivalent EN FORME de la Guérilla : avancer à fond. Lanceur ↗ de l'en-tête d'Aujourd'hui, ▶ d'un bloc Deep work (la carte de la
feuille du mode est retirée le 2026-10-31) → écran `widgets/offensive_screen.dart` (`showOffensiveScreen`) :
durée d'un coup (10 / 15 / 25 min) et FRONT (un projet — `offensiveFronts` : en retard d'abord, puis séance la plus proche, ligne
`frontLine` « 2 en retard · séance le 9 nov · 4 actions prêtes » — ou « Tout mélanger » = la prochaine action de chaque projet, en
retard d'abord). Puis les actions l'une après l'autre (`buildOffensiveQueue` / `openTargets` : hors tâches à venir, par date de travail
puis ordre Gantt) : « Projet › Tâche », titre, minuteur du coup, étape en cours + « Ensuite », liste des étapes ; « Étape faite »
(`setChecklistItem`, dernière = action faite) · « Action faite » · « +N min » · « Pas ça » ; chrono ciblé sur l'activité de l'action
sinon du projet (jamais par-dessus un chrono déjà lancé à la main). Un coup est GAGNÉ au bout de son minuteur, même sans finir.
Point d'étape tous les 3 coups (3 min debout, « déjà gagné », À fond · Je ralentis = coups de 10 min · C'est bon pour aujourd'hui).
Bilan : coups · durée · chrono, par projet touché la rangée de briques, « x → y tâches faites », retard sur le plan avant → après
(`planSnapshot`), badge, « Caser la suite demain » (`focusDate` = demain sur l'action en cours). Écritures `patchActionOf`. Stockage
`ChainRun` `kind:"offensive"` (doneCount = coups gagnés, total = actions finies). Badge **Offensive** (`offensive`, Discipline, symbole
`arrow`, 1 / 5 / 15) dès 3 coups (`offensiveCounts`). Le deep work 90 min reste à part (un seul gros bloc). ⓘ `kRuleOffensive`.
Logique pure `utils/offensive.dart`. **Illimité** (2026-11-04, retour user : tranches de 25 min qui sonnent pendant qu'on est plongé) : grand choix « ∞ Illimité » au-dessus de 10 / 15 / 25 min (`_unlimitedChoice`, `kOffensiveUnlimited` = 0) — aucun minuteur ni alarme, le temps passé monte, un coup compte en silence toutes les `kUnlimitedCoupMin` (25) min (`coupMinutes`), pas de point d'étape, pas de « +N min » ; l'atterrissage avant un rendez-vous daté reste. **Devenu « Deep work »** (2026-11-05, retour user : fusion du bloc Deep work et de l'Illimité) : le grand choix s'appelle Deep work (« Aucun minuteur. Le bloc Deep work s'écrit dans ton programme, fait dès 30 min. »), choisi par défaut à l'ouverture (2026-11-06, retour user) ; au lancement, sans bloc Deep work prévu en cours (`currentDeepBlock`), `_openLiveDeep` pose un bloc `timeBlock:"deep"` visé sur le front à l'heure de maintenant (`liveDeepBlock`, 90 min provisoires, `docForNewBlock`) ; à la fin (`_end` → `_settleLiveDeep`), il prend la durée réelle et passe fait dès `kDeepSessionMin` (30) min (`settledLiveDeep`, `doneBy:"deepwork"`), sinon il est retiré (`deleted`) ; SnackBar du résultat ; pas de « On continue ? » sur ce bloc ; la session garde `liveDeep` / `liveDeepDoc` / `liveDeepFrom` (reprise). Le badge Deep work reste à 60 min dans le bloc. Page focus d'une action de projet : « Deep work » du Mode d'exécution ouvre cette offensive en Deep work à partir de l'action (`showOffensiveScreen(deepWork:)`, `OffensiveScreen.deepWork`) ; une action propre garde l'ancien bloc de 90 min + chrono. **Annuler « Action faite »** (même jour, retour user : le gros bouton touché en croyant relancer avait coché une action pas finie) : SnackBar « … faite · Annuler » 6 s après « Action faite » ou la dernière étape (`_offerUndo` / `_undoDone` : l'action et ses étapes reviennent, l'offensive y retourne). **Resté plongé dedans** (2026-11-03, retour user : coups de 10 min, « +10 » répétés, puis resté dans les copies l'app fermée — le chrono tournait encore à 50 min mais l'offensive avait disparu) : la session porte le coup en cours (`extra.cur` / `endsAt` / `own` / `chronoBase` / `chronoFrom`, réécrite aussi à chaque « +N min », `lastActiveAt` = fin du coup) ; tant que SON chrono tourne sur l'action en cours, elle reste vivante au-delà des 45 min (`chronoKeepsAlive`, `utils/run_session.dart` ; `RunSessionStore.live`, carte d'Aujourd'hui « Ton chrono tourne toujours… ») ; à la reprise le chrono n'est plus coupé, l'offensive repart sur la même action et les coups passés pendant l'absence comptent (`overtimeCoups` : 1 + tranches pleines au-delà de la fin du coup), bandeau « Tu es resté dedans : +n coups comptés · chrono 52 min ». **Faire autre chose dans l'app** (2026-11-07, retour user : chercher quelque chose dans l'app sans arrêter l'offensive / le Deep work) : lien sous les boutons d'un coup (`_goAway`, `offensive-away`) — l'écran se ferme sans rien arrêter (`_away` : `dispose` ne coupe ni l'alarme ni le chrono), la session garde le coup en cours avec `away: true` ; la carte d'Aujourd'hui dit « Coup en cours jusqu'à HH:MM · reviens valider tes étapes » / « Deep work en cours… » et « Reprendre » rouvre la même action (aussi sans chrono : `awayNoChrono` dans `_restore`). **Depuis un projet** (2026-10-31, retour user) : `showOffensiveScreen(projectId:, firstActionId:)` — front présélectionné (en tête de la liste) ; bouton « ↗ Offensive sur ce projet · n actions prêtes » dans la fiche projet (`_offensiveButton`, au-dessus de CETTE SEMAINE, si des actions sont prêtes) ; 4ᵉ option « Offensive » du « Mode d'exécution » de la page focus d'une action de projet (la page laisse place à l'offensive, qui commence par cette action). Même bouton dans le projet déplié (`showProjectSheet`, sous « Activité liée », `_offensiveButton`). Page focus d'une action de projet : icône ↗ orange dans la barre du haut, à côté du ⏱ (avant le chrono, `_openOffensive`).

## Miracle Morning (2026-11-16, maquette validée « Mon Miracle Morning »)

⚠️ **Retiré le 2026-11-21** (Sniper par moment, lot 3) : le Miracle Morning est devenu un moment de la journée déroulé par le Sniper ;
cette section décrit l'état d'avant.

Ta matinée, tes étapes dans ton ordre ; l'heure ne compte pas (on le fait quand on se lève). Module Modes d'action. Remplace
« Enchaîner le matin » dans MAINTENANT tant qu'il n'est pas fait. Logique pure `utils/miracle_morning.dart` — `MiracleStep {id, name,
routineId?, minutes, note?}`, `MiracleMorning {steps}` dans `data/meta.miracleMorning` (null = jamais réglé : `defaultMiracle` = les
routines quotidiennes du MATIN, `momentKeyOf`, durée = leur minuteur sinon 5 min), idées S.A.V.E.R.S. `kMiracleIdeas`, fait aujourd'hui =
`ChainRun` `kind:"miracle"` du jour vécu (`miracleDoneOn`, jamais compté pour Enchaîneur). `AppLogic.miracleMorning` / `miracleNow` /
`miracleToday` / `saveMiracleMorning` (flux meta de main.dart, `kBackupMetaKeys`). Écrans `widgets/miracle_morning_screen.dart` (accent
`kMiracleAccent`) : `showMiracleSetup` (Mon Miracle Morning : étapes à réordonner par appui long, durée au tap, ✕, « Une de mes routines »
via `showActivityPicker`, « Une étape », idées en puces) ; `showMiracleMorning` / `MiracleMorningScreen` (une étape à la fois : piste,
anneau du temps prévu, au bout `CoupAlarm` sonne et l'anneau passe en « en plus », rien n'avance tout seul ; « Fait · suivant » = +1 de la
routine de l'étape si elle n'est pas atteinte, « +2 min », « Passer », « Je m'arrête » ; chrono sur l'activité liée de la routine, jamais
par-dessus un chrono lancé à la main) puis le bilan (« k sur n · m min », routines qui ont pris leur +1, élan du matin Flemme · Normal · En
forme = `setMode`, ENSUITE le prochain bloc, « Ta journée commence »). Entrées : MAINTENANT le matin (`pickNow(miracleAvailable:)` avant
midi, rien de fait, ≥ 15 min avant le prochain bloc ; `NowCard.miracle` / `onMiracle` : « Lancer mon Miracle Morning · 42 min ») et le rond
🌅 de l'en-tête d'Aujourd'hui tant qu'il n'est pas fait (`_miracleBtn` : tap = lancer, ou régler s'il n'y a aucune étape ; appui long = les
étapes ; la rangée des ronds se réduit si besoin, `FittedBox`). `CoupAlarm.enabled` (tests d'écran seulement). **Reprenable** (2026-11-16) : la
session est écrite sur l'appareil à chaque étape (`PendingRun` `kind:"miracle"`, `RunSessionStore`, comme la Guérilla : étapes faites /
passées, temps de chaque étape, étape en cours avec son début et sa fin, +1 déjà donnés) ; tant que le jour vécu est le même et < 45 min
sans rien, `PendingRunCard` la rouvre d'elle-même au lancement (« Miracle Morning en cours · n étapes faites », Reprendre · Terminer ici),
le rond 🌅 porte un point et reprend (`pendingMiracle`) ; à la reprise l'étape repart avec son temps d'avant et garde le chrono qui tourne.
Expirée = close telle quelle (ses étapes comptent).

## Plongé, pas perdu (2026-11-03, maquette validée « Plongé, pas perdu »)

En deep work, la tête dans le travail, on perd de vue ce qui est prévu. Règle : seule une chose DATÉE dérange — un rendez-vous
d'agenda (miroir `gcalEventId`) ou une séance (bloc qui vise une tâche 🎯, `sessionTaskIdsOf`) ; blocs de temps, besoins de base
(sommeil, repas), blocs souples, routines et actions attendent. Logique pure `utils/landing.dart` (`isFixedBlock`, `nextFixed` sur
`logic.todayBlocks` de la journée vécue, `FixedAhead.landingAt` = début − `kLandingLeadMin` (10), `inLabel`). **Lot 1 livré
(Offensive)** : ligne « Ensuite Cours 6e à 14:00 · dans 1 h 05 » sous la piste (`_aheadLine`, ambre dans les 10 dernières minutes) ;
alarme d'atterrissage UNE fois par rendez-vous (`CoupAlarm.scheduleLanding`, alarme id 45 + notification id 32, sonne téléphone en
veille ou app fermée ; annulée à la fin de l'offensive) ; à l'heure, feuille « Atterrissage » (`_showLanding`) : « Je finis ce coup,
puis j'y vais » (l'offensive s'arrête au bout du coup, `_leaveAfterCoup`) · « J'arrête maintenant ». **Lot 2 livré (point d'étape)** :
tous les 3 coups, le chrono CONTINUE (« Le chrono continue · 47 min sur … ») ; « Lève la tête 20 secondes » : CE QUI ARRIVE
(`upcomingBlocks` : 3 prochains blocs à faire, pastille daté / souple), SE PERD CE SOIR SI RIEN (`seriesAtRisk` : routines quotidiennes
non atteintes, série ≥ 2 j jusqu'à hier, hors acquises et gelées), DÉJÀ GAGNÉ ; Je continue · Je souffle 3 min (arrête le chrono) ·
Coups de 10 min · C'est bon. La session garde `cur` / `endsAt` pendant le point d'étape (resté dedans = coups comptés). **Lot 3 livré (fin du bloc Deep
work)** : l'offensive retient le bloc Deep work où elle tourne (`currentDeepBlock`) ; à sa fin, pendant un coup, UNE fois par fin
(`_checkDeepEnd`) : « Tu es lancé. On continue ? » — « Rien de daté avant HH:MM », les blocs souples qui suivent (`softFollowing` :
jusqu'au prochain daté, hors besoins de base et nuit) avec « passerait à … », le daté « ne bouge pas » ; « Continuer n min · la suite
se décale » (`continueRoom` : 30 min au plus, jamais dans les 10 min d'atterrissage du daté ; `extendDeep` allonge le bloc et recule le
souple, écrit par `upsertScheduleBlock`) · « Passer à la suite » (fin de l'offensive) · « Laisser tourner sans rien changer ». **Lot 4 livré
(reprise)** : rouverte après être resté dedans au-delà du coup (`overtimeCoups` > 0), l'offensive s'ouvre sur « Pendant que tu étais
dedans » (`_Phase.back`, `_back`) avant de replonger : la note du chrono, PASSÉ SANS TOI (`missedWhileAway` : blocs à faire finis
depuis la fin du coup, hors blocs de temps et besoins de base ; Fait · Demain (`reportBlockToTomorrow`, pas pour un miroir) · Je
lâche (`setBlockLetGo`)), SE PERD CE SOIR SI RIEN (+1 · Plus tard), ENCORE À VENIR (prochain daté), « Reprendre l'offensive » ; le
chrono continue pendant ce temps. Rien de passé ni de série en jeu = reprise directe. **Les 4 lots sont livrés.**

## Sniper (2026-11-01, maquette validée « Mode Sniper »)

Entre la Guérilla et l'Offensive : l'app calcule le temps EXACT qui fait tomber chaque enjeu du jour et enchaîne les tirs sans
décision entre deux (« Lecture 37 min » = pile ce qui couvre la Montre suisse). **Lot 1 livré (logique + badge)** : logique pure
`utils/sniper.dart` — `sniperTargetOf(Stake)` (cibles = gestes de `buildStakeBoard` ; activité = `costMin` = le manque, action =
estimé × facteur réel / estimé arrondi à 5, routine = `+n` coches restantes (`routineLeft`, minuteur s'il est réglé), relevé = geste
immédiat ; jamais un bloc ni une routine sans autre enjeu), `compareSniper` (se perd ce soir → palier ce soir → poids / minute),
`planSniper` (glouton dans le budget, pauses `kSniperPauseMin` 2 min comprises, au plus `kSniperMaxTargets` 8, une cible > 60 min =
« pour l'Offensive » ; le reste `outOfReach` avec sa raison « ne tient plus avant HH:MM »), `adjustPlan` / `fitsPlan` (2026-11-01, bug user : écarter une cible faisait entrer la suivante hors de portée, le temps visé ne bougeait pas — le plan est calculé une fois, écarter le retire vraiment, une cible hors de portée n'entre que touchée à la main et si elle tient), `sniperBudget` (temps libre jusqu'au
prochain bloc À FAIRE hors blocs de temps, sinon fin de journée active), `sniperPrecision`. Session = `ChainRun` `kind:"sniper"`
(`doneCount` = cibles touchées, `total` = visées) ; badge **Sniper** (`sniper`, Discipline, symbole `crosshair`, 1 / 5 / 15) : une
session compte quand toutes les cibles visées tombent, au moins 3 (`sniperCounts`). Jamais compté pour Enchaîneur.
**Lot 2 livré (écran + entrées)** : `widgets/sniper_screen.dart` (`showSniperScreen(logic, badges:, resume:)`, accent saumon (bleu ciel jusqu'au 2026-11-04 : couleurs échangées avec l'Offensive, essai user — Offensive / Deep work en bleu ciel, plus doux, Sniper en saumon, plus urgent)
`kSniperAccent`, ⓘ `kRuleSniper`) — VISEUR (« Libre jusqu'à HH:MM · bloc », barre temps visé / libre, cibles avec durée exacte et
puces de gains, tap = écarter / remettre, HORS DE PORTÉE avec raison ; enjeux = `buildStakeBoard` sans coupe, facteur
`estimateFactor`, journée active `fetchDayWindow`), TIR (minuteur pile + `CoupAlarm`, chrono sur l'activité — action : liée, sinon
projet, sinon porteuse ; routine : activité liée ; une activité tombe seule au bout du minuteur, une action attend « Action faite »
(`confirmDone`, `setActionDone` + `patchActionOf` / `updateOwnActions`), routine = `incHabit(+n)`, relevé = `noteReadingQuick` ;
Pause · +5 min · Passer), TOUCHÉ (temps tiré / visé, ce qui vient de tomber, tir suivant après `kSniperPauseMin` min — Tirer
maintenant · Souffler 5 min · Passer cette cible), BILAN (k / n touchées, tirées / visées, précision, tombé, badge). Reprenable comme
Guérilla / Offensive (`PendingRun` `kind:"sniper"`, carte `PendingRunCard(badges:)`). **Faire ça dans l'app** (2026-11-03, bug user : une cible Planification se fait dans l'app, l'écran plein la bloquait) : lien sous les boutons du TIR (`_goAway`) — l'écran se ferme sans arrêter le tir : minuteur, alarme et chrono continuent (`_away` : `dispose` ne les coupe pas), la session attend avec le tir en cours (`extra.cur` / `endsAt` / `shotStart` / `paused` / `own`, `lastActiveAt` = fin du minuteur) ; la carte d'Aujourd'hui dit « Tir en cours · le minuteur continue jusqu'à HH:MM » et « Reprendre » rouvre CE tir là où il en est (`_restore`), au bout du minuteur il tombe. **Ajuster le tir** (2026-11-01, retour user : 20 pompes
d'un coup, 6 verres d'eau ; Cuisiner proposé à 15 min) : dans le viseur, chaque cible visée porte − valeur + (`stepAmount`,
`sniperStep` : routine par 1, par 5 dès 10 à faire, de 1 à ce qui manque ; temps par 5 min, de 5 à `kSniperMaxMin`) ; la cible
proposée reste ce qui manque (`SniperTarget.need`), un tir plus petit est un **mini-tir** (`isMini`, `leftAfter` : « mini-tir ·
il en restera 10 », gains grisés, rien ne « tombe » au bilan) ; agrandir vérifie le temps libre (`fitsPlan` remplace la cible
de même clé) ; `adjustPlan(amounts:)` garde l'ordre des cibles entières ; montants persistés dans `PendingRun.extra.amounts`. **Badge** : une session compte quand toutes les cibles visées sont touchées
dont au moins 3 EN ENTIER (`ChainRun.fullCount`, `sniperSessionCounts` ; une session d'avant n'a pas `fullCount` = toutes pleines) ;
le bilan dit « dont 3 pleines · session comptée » / « il faut 3 cibles pleines » ; ⓘ `kRuleSniper` : cartes « Ajuster le tir » et « Le badge ». **Réordonner** (2026-11-01) : appui long + glisser dans CIBLES
(`ReorderableListView`, `_order`) = l'ordre des tirs (`adjustPlan(order:)` ; une cible ajoutée va en fin), lien « Ordre conseillé »
pour revenir au calcul ; l'ordre des tirs est déjà celui persisté (`aimed`). Le réglage − / + absorbe ses taps (bouton grisé compris) : il n'écarte jamais la cible (bug 2026-11-01). Une routine à minuteur (Louanges 15 min, `timedRoutine`) se règle en minutes (pas de 5) : la coche tombe au bout, jamais un mini-tir. Entrées : lanceur ◎ entre ⚡ et ↗ en haut
d'Aujourd'hui (`openRun(kSniperKind)`), MES MODES de Ma vie, lien `…://sniper`.
**Sniper en lunette** (2026-11-20, maquette validée « Sniper en lunette », demande user : « rendre l'écran de sniper plus sexy ») :
la lunette devient l'image de chaque étape ; règles, calculs et boutons inchangés. Géométrie pure `utils/sniper_scope.dart`
(`aimScope(costs:, freeMin:, pauseMin:)` → `AimScope {arcs, airStart, airSweep, ticks}` : le tour = le temps libre, un arc par cible à
sa durée, la pause reste vide entre deux arcs, arc minimum `kScopeMinArc` 9°, un trait par minute jusqu'à `kScopeMinuteTicks` 90 puis
par 5 min ; `impactRadius(gapMin)` et `kCardRings` ±1 · ±2 · ±3 · ±5 min, `shotCard(shots)` → `CardImpact` — les tirs pile se groupent
dans le centre, un seul = en plein milieu, mini-tir creux, cible passée = pas d'impact ; `kSniperImpact` 1,5 s). Dessins
`widgets/sniper_scope.dart` (base 280, `kSniperAccent` / `kSniperInk` y vivent désormais, réexportés par `sniper_screen.dart`) :
`SniperAimScope`, `SniperShotScope`, `SniperImpactScope`, `SniperShotCard`, `SniperMagazine` (`MagRound`), `SniperTargetDot`,
`sniperGainColor` / `sniperTargetColor` (rose = se perd ce soir, or = palier ou série, vert = la journée, violet = objectif ; la
couleur d'une cible = celle de son enjeu le plus lourd, ce qui se perd ce soir d'abord). **Viseur** : plus de titre ni de paragraphe
(ils sont derrière le ⓘ) — la lunette en tête (`sniper-aim-scope` : « LIBRE JUSQU'À 14:00 · 37 min · visées sur 52 min », arcs colorés
numérotés, pointillés = l'air), ligne « 4 cibles avant « Cours 6e » · il reste 15 min d'air » (`sniper-aim-line`), puis les cibles : le
NUMÉRO du tir à la couleur de son arc remplace la case à cocher (écartée = rond gris « + »), bouton « Tirer · n cibles · … ».
**Tir** : le minuteur est la lunette (`sniper-shot-scope` : anneau lumineux, graduations, réticule, point blanc au bout, un point qui
fait le tour chaque minute, à l'arrêt en pause ; verte quand le temps est passé), les tirets du haut sont un chargeur (faits en vert,
en cours allumé, passés en gris), les enjeux du tir portent une petite cible ; **vibration** quand le minuteur arrive à zéro, une fois
par tir (`_buzzed`, remise par « +5 min »). **Impact** (`_Phase.hit`, `_impactView`, `sniper-impact`) : au « Suivant » d'un tir ENTIER,
vibration, la lunette se referme en vert avec un éclat, « TOUCHÉ », les enjeux se cochent l'un après l'autre, « TIR 3 · TOUT DE
SUITE » avec sa barre ; au bout de `kSniperImpact` le tir suivant démarre (ou le bilan), toucher l'écran = tout de suite
(`_afterImpact`, une seule fois) ; il remplace le message « Touché · … » du bas de l'écran. Un mini-tir et une cible passée n'ont pas
d'impact (le mini-tir garde un message). L'ancien écran TOUCHÉ à compte à rebours (`_hitView`, `_breakSec`, `_fireNext`) est retiré.
**Bilan** : le carton de tir (`sniper-card`, « au centre = pile le temps visé »), trois chiffres tirées · visées · précision (à la
place de précision · enjeux tombés · décision), TOMBÉ avec le numéro du tir. Fond de l'écran : halo radial, vert pendant l'impact.
Tests : `test/sniper_scope_test.dart`, `test/ui/sniper_screen_test.dart` (`SniperScreen(stakes:)` = enjeux fournis, tests seulement).
**Le Sniper en feuille** (2026-11-20, demande user : « dans un sheet normal, sans la croix ») : `showSniperScreen` n'ouvre plus un
écran plein mais une feuille comme la page focus (`ModalBottomSheetRoute` + `DraggableScrollableSheet` à 95 %, coins arrondis,
poignée `sniper-sheet-handle`) ; son contrôleur pilote la liste de chaque étape (`SniperScreen(sheetScroll:)`), donc tirer vers le
bas — depuis la liste remontée en haut ou une zone fixe — ou toucher au-dessus la referme. Plus de ✕ dans le viseur. **Refermée
pendant un tir, la feuille n'arrête rien** (`dispose`) : minuteur, alarme et chrono continuent, la session attend avec ce tir en cours
(`_away`, `_persist(away: true)`, message « Le minuteur continue · l'alarme sonnera à la fin »), comme « Faire ça dans l'app » ; la
carte d'Aujourd'hui et la tuile la rouvrent. Seul « Je m'arrête » met fin au Sniper. Refermée au viseur : rien n'a commencé ; au
bilan : la session est enregistrée comme avant.
**La lunette dans la tuile du mode** (2026-11-20, demande user : « comme la jauge des 7 jours, la miniature du Sniper dans le
widget ») : quand le mode du moment est le Sniper, la tuile carrée d'Aujourd'hui (`mode-tile`) n'affiche plus l'icône mais la miniature
du viseur (`SniperModeTile`, `widgets/sniper_scope.dart` ; `SniperAimScope(mini: true)`, `mode-tile-scope` : arcs épais à la couleur
de l'enjeu, pointillés = l'air, ni numéros ni traits de minute) et les minutes visées au centre (« 37 min », « 1h05 » au-delà de
99) ; rien à viser = le réticule seul. Fond sombre du Sniper, comme la tuile de la jauge. Le détail est en infobulle et pour la
lecture d'écran (« Sniper · 4 cibles · 37 min visées sur 52 min libres jusqu'à 14:00 ») ; le point d'une session à reprendre et le tap
(`openRun`) ne changent pas. Le calcul est le MÊME que celui du viseur : `lib/sniper_now.dart` (`sniperStakesNow` = enjeux du jour
sans coupe + coches restantes, `sniperFactorNow`, `sniperBudgetNow`, `sniperPlanNow`), utilisé par `_compute` de l'écran et par
`_sniperTile` (`today_view.dart`), qui ne recalcule qu'une fois par minute ou quand la journée bouge (chrono, coche, bloc, deck ;
`_sniperKey`). La fin de la journée active y est lue une fois (`_dayEndMin`, `fetchDayWindow`). Guérilla et Offensive gardent leur icône.
**La tuile Sniper se recharge et montre la session** (2026-11-20, demandes user) : `SniperModeTile` est un `StatefulWidget` — quand
ce qu'elle montre change (`_TileFace.sig` : les cibles et leurs montants, ou l'état des tirs ; jamais le temps libre qui rétrécit
d'une minute), un balayage fait le tour en `kSniperReload` (1,8 s, `utils/sniper_scope.dart`) : l'ancienne lunette devant le trait,
la nouvelle derrière (`SniperAimScope(reveal:, oldScope:, oldColors:)`), les minutes du centre glissent de l'ancien total au nouveau ;
premier dessin en place, animations coupées = tout de suite. **Session en cours** (la feuille refermée après des tirs) : la tuile
reçoit `session:` = `sniperRounds(PendingRun.extra)` (`MagRound` par cible visée : touchée, passée, en cours = le tir laissé en route
sinon le prochain, à venir) et dessine un arc ÉGAL par cible — touchées en vert, en cours en bleu, à venir éteintes, passées en gris —
avec « 2/4 touchées » au centre (`mode-tile-session`) ; infobulle « Reprendre le Sniper · 2 cibles touchées sur 4 · un tir en
cours ». À la fermeture de la feuille, `SniperScreen.dispose` appelle `logic.onChange()` après la frame : Aujourd'hui se redessine
avec la session gardée, close ou effacée. **Aiguille de la jauge des 7 jours** : `kNeedleTravel` passe d'une à DEUX minutes. Lignes
de la jauge (carte et feuille, demande user du même jour) : « Maintenant » puis « Il y a 7 jours » juste dessous (les deux se
comparent), puis « Demain si rien » et « Demain à fond ».
**Un bloc déplacé recharge la tuile Sniper** (2026-11-21, demande user : « quand je déplace un bloc pour avoir plus de temps, que le
Sniper se mette à jour ») : la tuile ne recalculait pas, sa clé (`_sniperKey`, `today_view.dart`) ne regardait que l'identité et l'état
des blocs — elle porte désormais leur heure, leur durée et `dayOffset`. `SniperModeTile(until:)` = la minute où le temps libre s'arrête
(prochain bloc à faire, fin de la journée active ; null quand la borne glisse avec l'heure, en fin de journée sans bloc) : elle entre
dans la signature de la tuile, donc le balayage de rechargement part quand la borne BOUGE (bloc déplacé, retiré, ajouté, ou le bloc
suivant qui commence), jamais pour une minute qui passe. Un changement arrivé pendant qu'une feuille cache la tuile (le Programme où
l'on déplace le bloc, le Sniper lui-même) attend le retour (`_waiting`, `ModalRoute.isCurrent`) : la tuile est déjà à jour dessous, et
le balayage part quand on la revoit. Le viseur, lui, recalcule à chaque ouverture (`_compute`).
**Sniper préparé** (2026-11-21, demande user : « une étape entre préparer un Sniper et le faire », la sélection se perdait en
refermant) : au viseur, dès qu'on retouche la sélection (écarter, remettre, régler, ordonner — `_touched`) ou qu'on touche « Garder
prêt · je tire plus tard » (`sniper-keep`), refermer la feuille GARDE le viseur sans rien lancer : `PendingRun` `kind:"sniper"` avec
`extra.prepared` (`PendingRun.prepared` ; `aimed`, `amounts`, `ordered`, `aimedMin`, `total`, `done: 0` ; `_persistPrepared`, jamais
par-dessus une autre session vivante). Il attend toute la journée vécue (`isLive` sans fenêtre de 45 min), ne compte pour rien et ne
laisse aucune `ChainRun` (`closeAsIs` l'efface sans toucher au chrono). Rouvert (`_restorePrepared`) : en-tête « SNIPER PRÊT », les mêmes
cibles à leurs montants dans leur ordre — une cible tombée entre-temps n'y est plus, plus rien = oublié. « Tirer » le lance (même
`runId`, la marque part au premier `_persist`). « Je m'arrête » en haut à droite du viseur (`sniper-drop`, visible dès qu'il est
retouché ou prêt, `_drop`) l'abandonne et remet l'ordre conseillé (`_resetSelection`). Tuile du mode : `SniperModeTile(ready: true)`
= un arc par cible et « n prêtes » au centre, infobulle « Sniper prêt · n cibles · … · touche pour tirer » ; le rond Sniper de
l'en-tête porte son point. Pas de carte « session à reprendre » (`PendingRunCard`) ni de réouverture d'office pour un Sniper seulement
préparé. Un viseur ouvert puis refermé sans rien toucher ne garde rien. ⓘ `kRuleSniper` carte « Préparer sans tirer ».
**Chrono d'une routine liée, depuis le tir** (2026-11-21, retour user : Café, il fallait fermer le Sniper pour lancer l'activité
puis le rouvrir pour le +1) : sur un tir de routine SANS minuteur dont la routine a une activité liée (`linkedActivityId`), la rangée du
bas porte « ▶ Chrono · Pause café » à côté de « Passer » (`sniper-routine-chrono`, `_toggleRoutineChrono`) : il arrête un chrono lancé
ailleurs et part sur l'activité liée (chrono du Sniper, « chrono sur … » sous le titre), puis devient « ■ Arrêter le chrono » ; le +1 qui
fait tomber la cible l'arrête, comme un tir minuté. Un tir minuté lance déjà son chrono tout seul.
**Le tir suivant attend ton signal** (2026-11-21, retour user : après « Touché », le tir suivant partait tout seul et il fallait
mettre pause) : l'impact joue son animation (`kSniperImpact`) puis RESTE affiché — « TIR 3 · QUAND TU VEUX » et un bouton plein
« Tirer · Lecture » (`sniper-next`), « Voir le bilan » après le dernier, « Je m'arrête » en haut ; toucher l'écran finit seulement
l'animation. Rouvert entre deux tirs (feuille refermée, carte « Reprendre »), le Sniper revient sur ce même écran d'attente au lieu de
lancer le tir suivant (`_restore`). Cela remplace « au bout de `kSniperImpact` le tir suivant démarre » de « Sniper en lunette ».
**Une cible touchée garde sa place à la reprise** (2026-11-21, bug user : la feuille refermée puis rouverte passait de « TIR 2 / 8 » à
« TIR 1 / 7 », et ainsi de suite) : une cible déjà touchée n'est plus dans les enjeux du jour, et la reprise (`_restore`) la retirait des
tirs, puis la session réenregistrée l'oubliait pour de bon. La session garde maintenant la trace de chaque cible visée (`extra.snap`,
`sniperSnapshot` : titre, nature, montants, partie, gains) et la reprise reconstitue une cible touchée ou passée absente des enjeux à sa
place (`sniperFromSnapshot`, `utils/sniper.dart`) : compteur, piste, bilan et TOMBÉ restent justes. Une session d'avant sans trace garde
l'ancien comportement.
**Précision sur les seuls tirs du Sniper** (2026-11-21, retour user : 79 % pour un carton presque parfait) : une cible tombée HORS du
Sniper (cochée ailleurs pendant une sortie, puis comptée touchée à la reprise) n'a pas de temps de tir — elle était dessinée au centre
du carton mais comptait 0 min tirée dans la précision. Au bilan (`_end`), seules les cibles tirées dans le Sniper (`_fired`) vont sur le
carton et dans tirées · visées · précision ; les autres restent touchées (compteur, badge) et l'écran le dit : « Pompes faite ailleurs ·
hors carton » sous le carton (`sniper-elsewhere`), « sur 6 tirs » sous la précision au lieu de « précision », « faite ailleurs » dans TOMBÉ.
**Un Sniper commencé attend toute la journée** (2026-11-22, retour user : quitté entre deux tirs pour cuisiner, il avait expiré au
retour) : un Sniper en attente n'a plus la fenêtre de 45 minutes — comme un Sniper préparé, il reste reprenable toute la journée vécue
(`PendingRun.wholeDay`, `isLive`) ; carte « Sniper en cours » d'Aujourd'hui et tuile du mode le montrent, « Je m'arrête » ou
« Terminer ici » le closent. Il ne se rouvre de lui-même au lancement de l'app que si on vient de le quitter (`PendingRun.recent`,
45 min, `PendingRunCard`). Guérilla et Offensive gardent la fenêtre de 45 min. **Clôture d'une session expirée** : elle n'arrête plus
que SON chrono (`ownsChrono`, `utils/run_session.dart` : la session retient le début du chrono qu'elle a lancé, `extra.chronoStart`
via `openChronoStart`, Sniper · Guérilla · Offensive) — avant, elle coupait aussi un chrono lancé à la main après coup (Cuisiner).
**Sniper dans le bloc en cours** (2026-11-21, maquette validée « Sniper dans le bloc en cours ») : avant, le Sniper ignorait le
bloc commencé (il comptait son temps comme libre jusqu'au bloc suivant). Quand un bloc de tâche ou d'activité est en cours, le viseur
porte deux choix en tête (`sniper-in-block` · `sniper-after-block`, « Ce bloc · reste 38 min » | « Après le bloc · 15:00 → 16:30 »),
« Ce bloc » par défaut. **Ce bloc** : en-tête « SNIPER · BLOC EN COURS », carte du bloc (`sniper-block-card` : créneau, BLOC DE TÂCHE /
D'ACTIVITÉ, titre), la lunette = ce qui reste du bloc (« JUSQU'À 15:00 »), les cibles dans l'ORDRE DU BLOC (« DANS LE BLOC · DANS SON
ORDRE ») — bloc de tâche : l'action visée puis les autres actions ouvertes de chaque tâche visée (un projet entier : sa prochaine
action) ; bloc d'activité : sa file (`blockQueue` : une action par projet lié, puis ses actions propres) puis « <activité>, le temps qui
reste » (cible de temps jusqu'à la fin du bloc). Durées = estimé × facteur réel / estimé, au multiple de 5 ; une première action plus
longue que le bloc prend tout ce qui reste ; le reste « ne tient plus avant HH:MM ». Le chrono d'une action tourne sur l'activité du bloc
quand il en porte une. **Après le bloc** : le Sniper habituel, son temps libre part de la fin du bloc (`sniperBudgetNow(fromMin:)`) ; tant
que le bloc tourne, le bouton dit « Préparer · je tire à 15:00 » (`sniper-prepare-after`, Sniper préparé) avec « Tirer maintenant »
dessous. Jamais pour un rendez-vous d'agenda, un bloc de temps (Deep work, Petites choses, Détente : ils ont leur mode), un besoin de base,
une pause, un bloc de séance 🎯 ou à déroulé, ni dans les 5 dernières minutes du bloc ; un bloc sans rien à viser = Sniper habituel.
Logique pure `utils/sniper_block.dart` (`sniperBlockOf`, `blockSniperStakes`, `blockTargetOf`, `planBlockSniper`, `blockFillStake`) ;
état de l'app `sniperBlockNow` / `sniperBlockPlanNow` (`sniper_now.dart`), aussi lus par la tuile du mode (`sniperPlanNow`). La session
garde le bloc (`extra.block`, retrouvé par son id à la reprise même fini) ; un Sniper préparé « Après » garde `extra.after`.

**L'activité comme contenant** (2026-11-21, maquette validée « Sniper, l'activité comme contenant », retour user : le Sniper visait
« Kingdom 37 min » ET les actions dont le chrono tourne sur Kingdom, le même temps demandé deux fois) : une action dont le chrono
tourne sur une activité déjà visée en temps (`chronoActivityIdOf` : liée, sinon projet, sinon porteuse) n'est plus une cible à part —
elle entre dans la cible de l'activité avec ses gains (`containTargets` / `containerOf`, `utils/sniper.dart`, appelé par `planSniper`),
puis la file de l'activité complète tant que son temps n'est pas rempli (`planSniper(fill:)`, `containerFill` = `blockQueue` : visées
aujourd'hui, en retard, prochaine action de chaque projet lié, actions propres ; `sniperFillNow`, `lib/sniper_now.dart`). Le tir dure ce
qui manque à l'activité, ou plus si les actions absorbées le demandent ; le reste = « Temps libre sur Kingdom ». `SniperStep`
(geste, minutes, raison « promise hier » · « visée aujourd'hui » · « en retard » · « prochaine action · projet »), `SniperTarget.steps` /
`isContainer` / `stepsMin` / `freeMin` / `withSteps`. **Viseur** : sous la cible, ses actions (a, b, c…) et le temps libre, lien
« Changer les actions › » (`sniper-steps-<clé>`, aussi « Choisir des actions de … » quand l'activité a des actions mais aucune n'est
proposée) → feuille « Kingdom aujourd'hui » (CHOISIES PAR LE SNIPER · AUTRES ACTIONS DE LA FICHE, `activityStepPool` ; cases à cocher,
« Valider · n min », refusé si le temps libre ne suffit pas) ; le choix est gardé par cible (`_picks`, session `extra.picks`). **Tir** :
un seul minuteur pour l'activité ; « KINGDOM · ACTION k SUR n », l'action en grand, DANS CE TIR (faites barrées, en cours, à venir,
temps libre), « Action faite · ensuite … » (`sniper-step-done` : l'action se coche, pas de confirmation, SnackBar « Annuler ») et
« Passer cette action » ; le chrono reste sur l'activité et cible l'action en cours (`_retargetChrono`) ; une fois les actions faites,
« Temps libre sur Kingdom » puis « Suivant › » comme une cible de temps. Faites / passées gardées dans la session (`extra.stepDone`,
`extra.stepSkip`). **Bloc d'activité en cours** : une seule cible, l'activité jusqu'à la fin du bloc (60 min au plus), qui contient
la file du bloc (`planBlockSniper(fill:)`). Pas encore : le Deep work qui reprend la même liste, le lien « Continuer en Deep work ».

**Sniper et Deep work, deux ponts** (2026-11-21, suite de « l'activité comme contenant ») : (1) **la même liste** — un Deep work visé
sur une activité (`showOffensiveScreen(activityId:)`, bloc Deep work qui porte une activité) propose en tête des fronts « Tout Kingdom »,
choisi d'office (`offensive-front-activity`, front `~activity:<id>`, `activityFront` / `activityOfFront`) : `buildActivityQueue`
(`utils/offensive.dart`) = d'abord une action par projet lié dans l'ordre du contenant du Sniper (`blockQueue` : visées aujourd'hui, en
retard, datées, prochaine, et les actions propres de l'activité), puis les autres actions prêtes de ces projets qui servent l'activité ;
chrono sur l'activité ; le bloc posé s'appelle « Deep work · Kingdom » et
porte `activityId` (`liveDeepBlock(activityId:)`). (2) **le passage** — dans un tir de temps du Sniper, une fois le minuteur fini, lien
« Continuer en Deep work sur Kingdom · le chrono continue » (`sniper-deep`, `_deepWorkFor` : activité-temps avec une file de projet non
vide) : la cible tombe, le Sniper s'arrête là et enregistre son bilan (les autres cibles restent non tirées), puis le Deep work démarre
sans écran de réglage sur l'action en cours (`showOffensiveScreen(keepChrono: true, autoStart: true, firstActionId:)`) et prend le chrono
qui tourne au lieu de le couper.

**Projets décide, le Deep work exécute** (2026-11-22, maquette validée « Sniper et Deep work, où ça se voit », rangée du bas ; retour
user : l'Offensive avait son propre classement de projets, en doublon de l'onglet Projets) : (1) **onglet Projets** — à droite du titre
POUR AUJOURD'HUI, « Deep work » (`projects-deep-today`) enchaîne exactement cette liste ; à droite de MES PROJETS, « Du plus pressant »
(`projects-deep-pressing`) enchaîne la prochaine action de chaque projet dans l'ordre de la liste (`_deepHeader` / `_deepWork` de
`goals_view.dart` : Deep work sans écran de réglage, une offensive en route reprend ; module Modes d'action seulement). (2) **rond ↗
allégé** (`_generalChoices`, quand l'Offensive n'est visée ni sur une activité ni sur un bloc à plusieurs cibles) : plus de liste de projets
à classement propre ni de « Tout mélanger » — « Pour aujourd'hui · n actions » (choisi d'office, `offensive-front-today`) · LE PROJET DU
MOMENT avec « parce que : … » (`offensive-front-moment`, `momentReason`) · « Tous mes projets, du plus pressant » (`offensive-front-pressing`)
· « Choisir un autre projet dans Projets › » (`offensive-choose-project` : ferme l'écran et passe sur Projets via `onChooseProject`, posé
par `openRun` d'Aujourd'hui ; sans lui, la liste des projets se déplie sur place) ; ouvert depuis une fiche projet, ce projet est en tête
et choisi. Fronts `kTodayFront` / `kPressingFront` (`utils/offensive.dart`) : `queueFromToday` (la liste `todayActions` de Projets, même
calcul : parole, programme, visées, un retard par projet) et `buildPressingQueue` (`rankProjectMoments`). (3) **actions sans projet** :
`OffensiveTarget` porte soit `project` + `task`, soit `owner` (`OffensiveTarget.own`, action propre d'une activité) ; chrono sur
l'activité porteuse, écriture `updateOwnActions`, regroupement du bilan `groupKey` / `groupTitle` (carte « SANS PROJET · … »).

**Le mode du moment en tuile** (maquette validée 2026-11-03 « Modes en tuile », remplace le gros bouton sous l'en-tête du
2026-11-01) : une tuile CARRÉE à droite de Journée parfaite (`DashboardTiles.modeTile`, 104 px, `_modeTile` de `today_view.dart`,
`mode-tile`) = le mode qui va avec l'élan (`_modeKind` : Flemme → Guérilla, Normal → Sniper, En forme → Offensive ; rien en recharge ni
sur Demain), l'ICÔNE SEULE en grand à la couleur du mode, un point quand une session de ce mode attend, le nom en infobulle et pour la
lecture d'écran ; tap = `openRun`. En haut à droite, les petits ronds des deux autres modes et Planifier. **Icônes des modes**
(`widgets/mode_glyph.dart`, `ModeGlyph(kind:, size:, color:)`, SVG via `flutter_svg` teintés `srcIn`) : Guérilla = shuriken en plein vol
vers le haut à droite, trois traînées ; Offensive = l'infini du Deep work (depuis le 2026-11-06, retour user ; avant : la percée) ; Sniper = viseur `Icons.gps_fixed`.
Branché : ronds et tuile d'Aujourd'hui, MES MODES de Ma vie, écrans Guérilla / Offensive, boutons « Offensive sur ce projet » (fiche
projet, projet déplié, page focus). Le widget iOS Lanceurs garde ses SF Symbols (⚡ / ↗).

**Sniper par moment, lot 1** (2026-11-21, maquette validée « Sniper par moment », 3 lots — lot 2 = le moment Miracle Morning et les
parts réglables, lot 3 = le passage des étapes en routines et le retrait de l'ancien Miracle Morning) : le viseur ne propose plus
toutes les routines de la journée, il suit le MOMENT (matin · midi · après-midi · soir, `AppLogic.moments`). Logique pure
`utils/sniper.dart` : `SniperScope` (`sniperScopeOf(RoutineDay)` : `section` par clé de geste `routine:<id>` — `kSniperSecLeft` restée
d'un moment d'avant, `kSniperSecMoment` du moment, absente = `kSniperSecOther` ; `later` = routines des moments plus tard, mises de
côté ; `shareLeft` / `shareLabel` = la part du moment d'une routine RÉPARTIE, ce qui n'a pas été fait avant compris — « 2 d'avant + 2
ce midi », `MomentShare.carried` ; `leftLabel` « RESTE DU MATIN », `before` « avant midi »). `sniperTargetOf(scope:)` : avec un moment,
toute routine du jour est une cible (même sans autre enjeu) ; une part ne montre que la part (elle ne fait pas tomber la série) ;
`SniperTarget.section`, et `compareSniper` range d'abord par partie (reste d'avant → moment → le reste : activités, actions, relevés,
routines « toute la journée » et « libre »), puis l'ordre habituel. `planSniper(scope:)` → `SniperPlan.later` ; `adjustPlan` sait
ajouter une cible de `later`. `sniperMomentShift` : à moins de `kSniperMomentLeadMin` (15) min de la fin d'un moment, le Sniper prend
déjà le suivant. État de l'app (`lib/sniper_now.dart`) : `sniperScopeNow`, `sniperBudgetNow(scope:)` — la lunette s'arrête au prochain
bloc OU à la fin du moment, le premier des deux —, `sniperPlanNow` renvoie aussi `scope` (tuile du mode : « Sniper · ce matin · … »).
Viseur (`sniper_screen.dart`) : en-tête « SNIPER · CE MATIN », un titre par partie sur sa première cible (« RESTE DU MATIN · 2 »,
« CE MIDI · 4 », « AUSSI EN JEU · 2 » ; plus de titres dès qu'on range à la main), « n cibles avant midi », ligne « Plus tard · 3 cet
après-midi · 4 ce soir · ajouter » (`sniper-later`, s'ouvre, toucher une routine l'avance). Pas de moment pour un Sniper ciblé sur une
carte. Le montant d'une part est toujours gardé dans la session (`_keepsAmount`). ⓘ `kRuleSniper` carte « Par moment ». Tests :
`test/sniper_moment_test.dart`, `test/ui/sniper_screen_test.dart` (`SniperScreen(scope:)`, tests seulement).

**Sniper par moment, lot 2 : le moment Miracle Morning et les parts réglées** (2026-11-21). Un CINQUIÈME moment, avant le matin :
`kMomentMiracle` (`kMiracleMoment`, `utils/routine_moments.dart`), qui n'existe que s'il est réglé (`data/meta.momentWindows.miracle`,
interrupteur « Miracle Morning » du réglage des moments, `moments-miracle`) ; il commence TOUJOURS là où la journée commence
(`dayStartMin`), seule sa fin se règle, et le matin commence quand il finit (`timedMomentsWith`). `kTimedMomentKeys` = l'ordre des cinq
clés ; `kTimedMoments` reste les quatre moments de base. Une routine s'y place comme dans un autre moment (`timeContext: 'miracle'`,
fiche routine, « Organiser ») ; moment éteint, ses routines et sa part sont celles du matin (`liveMomentKey`, `liveMomentParts`,
contexte horaire `miracle` = fenêtre du matin dans `timeContextsWith`). **Parts réglées** : `Activity.momentShares` (moment → part,
vide = parts égales) ; `momentParts(n, clés, parts)` répartit la cible du jour au prorata, au plus fort reste (la somme suit la cible
quand elle change : cible automatique, routine sur 7 jours) ; fiche routine, sous les puces de moments d'une routine répartie : − n +
par moment (`_sharesEditor`, `routine-share-<clé>`, une part qui monte prend sur la plus grosse des autres) et « Parts égales » ;
changer les moments choisis remet les parts à égalité. **Le Sniper pendant le Miracle Morning** = un rituel (`SniperScope.ritual`) :
ses routines dans TON ordre (`rank` = l'ordre réglé, `SniperTarget.rank`), rien d'autre (les autres enjeux passent derrière « Plus
tard · … ensuite »), titre « MIRACLE MORNING · n · dans ton ordre » ; « Plus tard » au-delà de deux groupes = le premier puis « n
ensuite » (`laterLine`). Pendant ce moment, la tuile du mode d'Aujourd'hui montre le Sniper quel que soit l'élan, même en recharge
(`_inMiracle`). Serveur (déployé au merge) : `functions/src/routine_split.ts` ↔ `routine_moments.dart` (**garder alignés** :
`momentParts`) — moment `miracle` (alias « miracle morning », « réveil »), `momentShares` sur `update_activity` et `create_routine`
(`normalizeMomentShares` ; seulement quand l'utilisateur donne ses parts), repris dans `get_user_context` et la liste des routines de
`plan_day` ; contexte horaire `miracle`. L'ancien Miracle Morning (écran, rond 🌅, bloc) est retiré au lot 3.

**Sniper par moment, lot 3 : le passage, et l'ancien Miracle Morning retiré** (2026-11-21). L'écran « Mon Miracle Morning »
(`widgets/miracle_morning_screen.dart`, SUPPRIMÉ), ses étapes, le rond 🌅 de l'en-tête d'Aujourd'hui, sa session reprenable et sa place
dans MAINTENANT (`pickNow(miracleAvailable:)`, `NowCard.miracle`) n'existent plus : le Miracle Morning est le moment de la journée du
lot 2, déroulé par le Sniper. **Le passage** (une fois, `AppLogic.miraclePassageDue` : des étapes réglées dans
`data/meta.miracleMorning` et pas encore `data/meta.miracleMigrated`) : carte « Ton Miracle Morning devient un moment de la journée »
en tête d'Aujourd'hui (`MiraclePassageCard`, `widgets/miracle_passage.dart`, « Plus tard » = jusqu'au prochain lancement) → feuille
`showMiraclePassage` (une ligne par étape, interrupteur « garder » sur les étapes libres, la fenêtre du moment, « Faire le passage »).
Logique pure `utils/miracle_morning.dart` : `miraclePassage(étapes, activités)` → `PassageLine` (`moved` = la routine passe au moment
`miracle` ; `shared` = routine répartie, elle garde ses moments et prend une part de 1 au Miracle Morning, prise sur la plus grosse ;
`created` = étape libre, ou dont la routine n'existe plus, qui devient une routine quotidienne du moment avec sa durée en minuteur),
`applyMiraclePassage` (l'ordre des étapes devient `routineOrder` ; une routine à faire une fois sans durée prend celle de l'étape),
`miracleEndFor` (fin proposée = temps des étapes + 15 min, à la demi-heure, une heure au moins), `withMiracleWindow`
(`routine_moments.dart`). `AppLogic.runMiraclePassage(dropped:)` allume le moment s'il ne l'est pas, range les routines, pose
`miracleMigrated` (dans `kBackupMetaKeys`). Rien n'est effacé : les étapes restent dans le doc meta, les matinées déjà faites restent
des `ChainRun` `kind:"miracle"`. Une étape libre gardée compte désormais dans la journée (Métronome, Journée parfaite) : la feuille le
dit. **Le bloc « Miracle morning »** (`timeBlock:"morning"`) n'est plus proposé (Nouveau bloc, Planifier, POSER DU TEMPS, Mode de
« Modifier le bloc », `schedule_day` côté Claude : « ne plus le poser ») ; un bloc déjà posé garde son nom et son mode, son ▶ ouvre le
Sniper (« Lancer le Sniper »). Une session en attente de l'ancien écran est oubliée (`PendingRunCard`). Les sections « Miracle Morning
(2026-11-16) » et « Miracle morning, 3ᵉ bloc de temps » plus haut décrivent l'état d'avant.

**« Toute la journée » répartie par le Sniper** (2026-11-21, retour user : « Boire de l'eau », cible 8, en « Toute la journée »
d'après son nom, et le Sniper proposait les 8 dès le matin) : une routine « Toute la journée » à 2 fois par jour ou plus est partagée à
parts égales entre les moments du matin au soir (`_spreadAllDay`, `utils/sniper.dart` ; `momentParts`, le Miracle Morning reste au
rituel) — elle entre dans la partie du moment avec sa part et ce qui n'a pas été fait avant (« 2 d'avant + 2 ce midi ») ; part du moment
déjà faite = « Plus tard · ce midi » ; pendant le Miracle Morning = « Plus tard · ce matin ». À une fois par jour, elle reste avec le
reste de ce qui est en jeu. Concerne aussi Pompes et Tractions (« Journée » d'après leur nom). Fiche routine : l'aide de « Toute la
journée » le dit. Les autres écrans (lanceur, Journée parfaite) ne la découpent pas.

**Le bloc Miracle morning revient** (2026-12-09, retour user : poser son Miracle Morning à 4 h 30 dans Cette semaine au lieu
de Petites choses) : `timeBlock: "morning"` se propose de nouveau — POSER DU TEMPS de Cette semaine (`time:morning`, 60 min,
category `routine`), le Mode de « Modifier le bloc » web (`block-mode-morning`) et « Nouveau bloc » / « Modifier » mobile. Le bloc
RÉSERVE le moment Miracle Morning pour ce jour-là : tant qu'un bloc Miracle morning à faire est en cours (`miracleBlockNow`,
`lib/sniper_now.dart`), le Miracle Morning prend la fenêtre du bloc (`sniperMomentsNow` → `timedMomentsWithMiracleBlock`,
`utils/routine_moments.dart` : le matin commence à la fin du bloc, un moment qui courait encore s'arrête à son début), même s'il n'est
pas réglé ; la tuile du mode passe sur le Sniper (`inMiracleNow`, `_inMiracle` de `today_view.dart`) et le ▶ du bloc ouvre le Sniper,
qui déroule le rituel dans l'ordre réglé. Sans routine rangée dans le Miracle Morning (`hasMiracleRoutine`), le rituel prend celles du
MATIN (`sniperScopeOf(ritualOf: kMomentMorning)` : leur part du matin pour une routine répartie). Le bloc doit tomber après le début
de la journée vécue : posé avant (`dayStartMin`), il appartient à la nuit de la veille — Cette semaine le dit à la pose. Serveur :
`schedule_day {timeBlock:"morning"}` à poser seulement à la demande (description de `tools.ts`). Ce qui précède sur « le bloc Miracle
morning n'est plus proposé » décrit l'état d'avant.

## MAINTENANT, la bonne chose (2026-11-07, maquette validée, 3 lots)

UNE chose en grand, choisie dans un ordre fixe, avec la règle qui a gagné. **Lot 1 livré (l'ordre et le « parce que »)** : logique
pure `utils/now_pick.dart` (`pickNow` → `NowPick {kind, block, current, stake, why}`) — un rendez-vous daté dans `kNowFixedLeadMin`
(15) min (`nextFixed`, seul cas qui passe devant un chrono : « J'y vais » arrête le chrono et lance le bloc) · le chrono qui tourne ·
le bloc en cours · ce qui se perd ce soir (gain `losesTonight` / `seriesTonight` / `tierTonight` des enjeux `buildStakeBoard`) · la
parole (gain « Parole tenue ») · les visées (gain `focus`) — ces trois-là seulement s'il reste ≥ `kNowStakeRoomMin` (15) min avant le
prochain bloc, jamais un geste « bloc » — · le prochain bloc · sinon le mode du moment (Flemme → Guérilla, Normal → Sniper, En forme →
Offensive ; rien en recharge). `NowCard` : ligne « parce que : … » au-dessus du titre (ambre, braise pour ce qui se perd ; « dans
10 min · un rendez-vous ne bouge pas »), et pour un enjeu ou le mode une carte courte (`_pickFrame` : raison, titre, avancement ·
estimation, UN bouton `stakeButtonLabel` = +1 · Lancer · Focus · Noter le relevé, ou « Lancer Sniper » → `openRun`) ; branchée par
`today_view.dart` (`stakes`, `onStake: _runStake`, `modeOfMoment`, `onMode: openRun`). **Lot 2 livré (« Autre chose › »)** : lien sous le bouton de la carte (`_otherLink`, `now-other`) →
feuille « Plutôt autre chose ? » (`_openOther`) : les trois suivantes de l'ordre sans la chose montrée (`nowAlternatives` : bloc en
cours, se perd ce soir, parole, visées, prochain bloc), chacune avec sa raison, tap = « Prendre » (enjeu → `onStake`, bloc → `onLaunch`,
sinon sa source), puis Sniper · Guérilla · Offensive (`onMode`). **Lot 3 livré (selon le moment)** : `pickNow(chainAvailable:)` — un bloc fini il y a moins de
`kNowJustEndedMin` (15) min et le suivant dans 30 min → le suivant avec « bloc fini · on enchaîne, HH:MM » ; MATIN (rien de fait encore,
avant midi, ≥ 15 min avant le premier bloc, des routines dans les enjeux) → « POUR DÉMARRER », les routines du jour, « Enchaîner le matin ·
n » (`onChain`) ; SOIR (≥ `kNowEveningMin` 19 h) → « CE SOIR IL RESTE », « n choses avant Sommeil à 22:00 », « Finir la journée · n »
(`onChain`). `NowPick.items` = titres des routines ; `_pickFrame` les rend. **Les 3 lots sont livrés.**
**Pas maintenant** (2026-11-07, retour user : pouvoir reporter « Dicter les bilans en vrac » sans inviter à la procrastination) : lien
« Pas maintenant » à côté de « Autre chose › » sur la carte d'un enjeu (`NowCard.onPostpone` → `_postponeStake`, `today_view.dart`) —
« Plus tard aujourd'hui » (revient dans `kNowSnoozeMin` = 2 h : `now_snooze` {clé du geste : fin} en SharedPreferences, passé à
`NowCard.snoozed` → `pickNow(skip:)` / `nowAlternatives(skip:)`) · « Viser demain » (action : `focusDate` = demain). Garde-fous : nombre
de reports par geste (`now_postpones`) — dès `kNowPostponeWarn` (2), la feuille dit « Déjà repoussée n fois » et propose d'abord
« 5 minutes, maintenant » (lance le geste) ; une action de la parole prévient qu'elle fait perdre Parole tenue. Le compteur suit la chose d'un jour à l'autre et repart à zéro (`postponesCleared`, `now_pick.dart` ; `_clearPostpones` chaque minute et à l'ouverture de la feuille ; dernier report dans `now_postponed_at`) quand l'action est faite, ou qu'on s'y est vraiment mis APRÈS le dernier report : ≥ `kNowPostponeResetMin` (5) min de chrono sur l'action / l'activité, un +1 sur la routine — un appui sur « 5 minutes » suivi d'un arrêt ne suffit pas. Estimation plus
doublée sur la carte ; boutons des modes de « Autre chose » avec leur icône (`ModeGlyph`), sans retour à la ligne.

## Planification (2026-10-31, maquette validée « Mode Planification »)

Poser demain en dix minutes le soir, la semaine le dimanche, à partir de ce qui se joue. **Lot 1 (logique pure)** :
`utils/planning.dart` — `PlanStake` (`PlanStakeKind` dated · losing · behind : daté qui ne bouge pas, se perd si rien, en retard
sur le rythme), `freeGaps(blocks, DayWindow)` / `freeMinutes` (créneaux libres hors blocs à faire / faits), `PlanLoad` léger · normal ·
à fond (`fillRatio` 50 / 80 / 95 % du libre), `proposeDay(gaps, wants, budget)` → `PlannedBlock` (blocs d'ACTIVITÉ, premier créneau
qui tient, 10 min d'air, quart d'heure, raccourci jusqu'à 30 min), `planBlockOf`. Badge **Cap tenu** : `capHeld(DailySchedule)` =
programme posé la VEILLE par le mode (`generatedBy:"plan"`, `plannedAt` < jour, pas `plannedSameDay`) et ≥ 70 % des blocs (hors
miroirs) faits ; `capHeldCount`, paliers `kCapTiers` 5 · 20 · 50.
**Lot 2 (écran mobile)** : 3ᵉ rond 🧭 de l'en-tête d'Aujourd'hui (`_planBtn` / `openPlan`, à côté de Guérilla et Offensive) →
`widgets/plan_screen.dart` (`showPlanScreen`, plein écran, accent `kPlanAccent` bleu) : PRENDRE LE CAP (Demain par défaut à partir de
midi, sinon « La fin d'aujourd'hui » ; interrupteur « Chrono sur Planification » — activité créée au besoin dans le domaine
Organisation, sinon le premier ; chrono arrêté à la fin) → CE QUI SE JOUE (`_buildStakes` : daté = miroirs agenda / séances du jour
visé ; se perd = séries de routines quotidiennes, Montre suisse `tomorrowNeedMin`, relevés au dernier jour ; en retard = prépa de séance
à 3 j et projets en retard sur le plan avec une activité liée ; cases à cocher) → LE TEMPS QUI RESTE (blocs déjà posés + créneaux
libres `freeGaps` de la journée active, état Léger / Normal / À fond) → REMPLIR (`proposeDay` : blocs d'activité avec leur raison,
glisser = retirer, « À caser si tu veux » = +45 min, « Avec Claude » = `planDayPrompt`) → POSÉ (ce qu'on tient, laissé pour plus tard,
progression Cap tenu). « Poser » AJOUTE les blocs au doc du jour visé (rien n'est remplacé) et pose `generatedBy:"plan"`, `plannedAt`,
`plannedSameDay` (fin d'aujourd'hui = ne compte pas pour Cap tenu).
**REMPLIR lisible** (2026-10-31, retour user « je ne sais pas si je vois tout ») : la liste montre TOUTE la journée visée — les blocs déjà posés (cadenas, « déjà posé », `_shownPosed`, fin de journée : ceux pas finis) mêlés aux proposés, par heure (`_timeline`) ; en-tête « n proposées · sur m · Normal » ; « + … » (AJOUTER · 45 MIN SUR TON TEMPS LIBRE) est posé APRÈS la proposition, sur le temps libre réel, hors plafond de l'état (`_addExtra`), et dit « Plus de créneau libre de 30 min » s'il ne tient nulle part (avant : ignoré sans un mot). **Régler à la main** (2026-10-31, retour user) : à REMPLIR, tap sur un bloc proposé = feuille Début (± 15 min, tap = heure) · Durée (± 15 min, 30 / 45 / 1 h / 1h30 / 2 h) · Retirer ; le réglage est gardé (`_manual`, bordure bleue) et le reste se repose autour à chaque nouvelle proposition ; chevauchement d'un bloc déjà posé signalé, pas bloqué. Sommeil, sieste et repas (`isBasicNeedName`) ne sont jamais proposés ni « à caser ».
**Chaque case fait quelque chose** (2026-11-06, retour user : 21 cases cochées pour un seul bloc posé, sans savoir où il était allé ; maquette validée « Planification lisible ») : CE QUI SE JOUE = DÉJÀ POSÉ (verrouillé) · À PLACER DANS LE TEMPS (enjeux avec activité → blocs) · À NOTER (relevés) · ROUTINES repliées, toutes cochées (`_routinesOpen`) — une routine DÉCOCHÉE est écartée « pas ce soir / pas demain » à la pose (`_applyExcuses` → `nowDoneByYmd` de la journée vécue visée, `_excuseYmd` ; mêmes effets que « Pas aujourd'hui » : hors Journée parfaite, série arrêtée, pas de braise ; recochée = remise ; une routine déjà écartée arrive décochée ; en fin de journée une routine déjà atteinte n'est plus listée) ; bouton « Placer n choses · écarter k ». REMPLIR : chaque bloc dit « pour : … » (enjeux cochés de son activité, `_coveredBy`) et « n choses en 1 h : ≈ 20 min chacune · touche pour allonger » ; bouton « Ajouter au programme · n blocs ». POSÉ : « Ajouté à ton programme » (blocs, heures, ce qu'ils couvrent), « Voir mon programme » (`showPlanScreen(onOpenProgram:)` → feuille Programme d'Aujourd'hui), ROUTINES « n à tenir » + « Écartées ce soir : … · séries arrêtées · pas de braise · annuler » (`_restoreExcused`), LAISSÉ POUR PLUS TARD sans les routines.
**Chrono visible** (2026-10-31, retour user : le chrono tournait sans se voir) : pastille dans la barre de chaque étape (temps qui défile ; tap = arrêter / relancer, « ▶ Chrono » s'il ne tourne pas) ; l'interrupteur du cap est activé d'office seulement si une activité « Planification » existe, puis mémorise le dernier choix (`plan_chrono`, SharedPreferences) ; « Terminer » / ✕ arrêtent le chrono s'il tourne sur Planification.
**Lot 3 (badge)** : `cap-tenu` (Discipline, symbole `compass`, paliers 5 · 20 · 50) dans `computeBadges` — journées closes `capHeld`, faits « Journées posées la veille » · « Tenues à 70 % » · « La dernière ».
**Planifier la semaine : code supprimé** (2026-11-16, ménage du lot 6 des modules ; retiré de l'interface depuis le 2026-11-01,
retour user « pas exploitable ») — plus de choix « La semaine » au cap, ni de `showPlanScreen(week:)`, ni de `week_place.dart` /
`week_spread.dart` / `spreadWeek`. La Revue du dimanche finit sur « Terminer la revue ». Une autre approche viendra plus tard ; l'état
d'avant reste dans l'historique git (avant la PR « Ménage : supprimer Planifier la semaine »).

## Parole tenue (2026-10-31, maquette validée « Parole tenue »)

La veille, on donne sa parole sur au moins `kParoleMin` (3) actions pour le lendemain ; le lendemain, toutes faites avant la bascule
= une journée de Parole tenue (badge `parole-tenue`, Discipline, symbole `pledge`, paliers `kParoleTiers` 5 · 20 · 50 journées, record
d'affilée en fait ; compteur des journées tenues, pas une série). **Anti-triche** : `TaskAction.focusSetAt` (posé par le setter de
`focusDate` côté app, par `action_patch` / `push_gantt` / `update_task` / `add_activity_action` côté MCP) — seule une action visée AVANT
le début de son jour vécu compte (`paroleCandidates`) ; la parole d'un jour est GELÉE dans `data/meta.paroles.<ymd> {ids, givenAt?}`
(`FirestoreSync.setParoleDay`, fusion par jour) au premier tick du jour vécu (`AppLogic.freezeTodayParole`) ou par « Donner ma parole »
(`giveParole`) — une action déplacée ensuite reste dans la parole, la journée ne compte pas, rien n'est perdu. Faite = cochée avant la
fin du jour vécu (`paroleOutcome`). Pas de report automatique d'une visée non faite : elle passe « À RE-VISER ». Logique pure
`utils/parole.dart` (`paroleIndex`, `freezeParole`, `paroleStats`, `paroleOfDay`). **Lot 1 livré** (modèle + MCP + logique + badge).
**Lot 2 livré** : étape « Ta parole pour demain » de Planifier demain (`_Step.parole`, `plan_screen.dart`, après REMPLIR, seulement pour
demain) — déjà visées demain présélectionnées, propositions `paroleProposals` (visées aujourd'hui et pas faites en tête, « pas faite
aujourd'hui » en ambre, puis à re-viser, puis la prochaine action de chaque projet vivant, en retard d'abord), total estimé face au libre
après les blocs, « Donner ma parole · n actions » (≥ 3 : pose `focusDate` = demain, retire la visée de demain des actions décochées,
`giveParole`) ou « Poser demain sans parole » ; l'écran POSÉ liste la parole. **Lot 3 livré** : la tuile ACTIONS devient
PAROLE quand une parole (≥ 3) existe (`actionsTile(parole:)` : « k / n tenue », une case par action, « la dernière · … » / « +n hors
parole »), mobile et web ; enjeu dans Ta journée (`buildStakeBoard(parole:)` : « Parole tenue · encore n », la dernière passe en
`seriesTonight` = SE PERD CE SOIR) ; feuille « Ta parole aujourd'hui » (`_openFocusedActionsSheet`, `_paroleToday`) : « donnée hier à
21:40 · encore n pour tenir », TA PAROLE · À FAIRE puis AJOUTÉES AUJOURD'HUI · HORS PAROLE, ⓘ `kRuleParole`. Reste possible : frise des
14 jours dans la fiche du badge, ligne du bilan du soir.

## Ton élan, autrement (2026-10-31, maquette validée)

La feuille du mode (`showModeSheet`, `widgets/mode_sheet.dart`) se lit de haut en bas : je dis comment je suis, je lance, je vois ma
semaine, je comprends. **PR 1 livrée** : en tête « Là, tu es comment ? » = trois tuiles CÔTE À CÔTE (`_modeCard`, retour user 2026-10-31 :
« trois choses qui vont ensemble » ; Flemme · Normal · En forme, « depuis 14:20 » sur le mode en cours, sinon « petits démarrages · le
programme · le gros ») et, dessous, une ligne = ce que l'app propose dans le mode choisi (`_modePromise`) ; **un tap ne change pas le mode** (retour user 2026-10-31) : il l'explique dans une carte sous les tuiles (`_preview`, `_modeExplainCard`, `_modeExplain` : « Passer en Flemme ? », ce que le mode change, « Pas maintenant » · « Passer en Flemme » ; sur le mode en cours « Tu es en Normal depuis 13:15 » · OK) ; puis Guérilla / Offensive
et les victoires du jour ; puis **CETTE SEMAINE en bandes** (`_weekBands`, logique pure `utils/elan_bands.dart`) à la place des
créneaux du jour, de la bande du jour et du graphique à points : une phrase (`weekBandSentence` : mode dominant, jour de la flemme,
démarrages malgré tout), une bande par jour en quarts d'heure (`elanCellsOfDay`, `bandModeOf` : Flemme ambre · Normal vert · En forme
cyan · Recharge `kRechargeBand` · pas dit), « ⚡ n » = flemmes gagnées (`lowWinsOf`), « dit k jours sur 7 » (`saidDays`), TON TEMPS DIT
(`modeShareOf`). Tap sur une bande ou une case des 30 jours = **un jour en détail** (`showElanDaySheet` : bande, trois chiffres, le fil
des pointages heure · mode · durée, victoires du jour). **PR 2 livrée** : CE QUE ÇA T'APPREND (`_learnSection`, 30 jours) à la place
de FACE À LA FLEMME, des trois chiffres du mois et de TENDANCE — ton creux (`lowByMoment` / `hardestMoment` : temps en Flemme par
moment, `bandMomentOf`), « En Flemme, tu démarres quand même k/n » (`lowWindowsOf`), « Après une guérilla, tu remontes k/n »
(`guerillaRebound` : `bodyAfter` > `bodyBefore`), « Ta tendance » (`weeklyLowPct` : part de Flemme sur 4 semaines) ; la grille des
30 jours reste dessous (tap = un jour en détail), puis les badges du mode. `ElanWeekGraph` n'est plus affiché ; la moyenne glissante sur 7 jours reste en
titre de la section (« dit 6 j sur 7 · élan 7 j 2,9 ↗ », `_rollingLabel`). **Feuille allégée** (2026-10-31, retour user « trop chargée ») :
visibles = les trois modes, CETTE SEMAINE (bandes + TON TEMPS DIT) et 30 DERNIERS JOURS en UN graphique (`_monthBars` : une barre
par jour empilée par mode, vide = rien de dit, tap = le jour) ; EN SAVOIR PLUS replié (`_more`) = victoires du jour, CE QUE ÇA
T'APPREND, badges du mode ; les cartes Guérilla / Offensive (doublon des lanceurs d'Aujourd'hui) et la grille des 30 jours sont retirées.

## Blocs de temps (2026-10-31, maquette validée « Planifier du temps, pas des tâches »)

Retour user : un programme détaillé est faux dès la première interruption. On réserve du TEMPS, on choisit quoi faire au moment de
lancer. `ScheduleBlock.timeBlock` = `deep` (Deep work) · `small` (Petites choses) · `buffer` (Tampon), sans source ; tout chrono compte
dans son créneau (`loggedMinForBlock`, `sessionMatchesBlock`), donc il est fait à 60 % du créneau tenu, quelle que soit l'activité
(proposition « Marquer fait ? » en journée, `blocksSettledByChrono` au règlement du soir) ; jamais revendiqué par un chrono
(`freeBlockToClaim`). **Lot 1 livré** : Planifier demain, étape REMPLIR, bascule « Blocs de temps | Détailler par activité » (défaut
blocs de temps, mémorisée `plan_time_mode`) — `timeBlockWants` (`utils/planning.dart` : Deep work 2 h, Petites choses 45 min, Deep work
1 h 30, Tampon 45 min, au plus trois Deep work, clés `~time:<kind>:n`, `timeKindOf`), « pour : … » sous un Deep work = aperçu (parole,
projets en retard), « + Deep work · + Petites choses · + Tampon », réglage à la main comme avant ; posé par `planOrTimeBlockOf`. ▶ sur un
bloc de temps (`_launchTimeBlock`, main.dart) : choix de l'activité du chrono. **Lot 2 livré** : ▶ = « Sur quoi tu pars ? » — la page focus en
mode bloc (`showBlockFocusScreen`, activité de façade `~time:<kind>` au nom du bloc) sur `timeBlockQueue` (`utils/block_queue.dart`,
calculée AU LANCEMENT : PAROLE, SÉANCE PROCHE (prépa à 7 j), EN RETARD, VISÉE AUJOURD'HUI, À RE-VISER, PROCHAINE ACTION de chaque projet
vivant ; Petites choses = actions ≤ 20 min devant ; `QueueItem.activity` = chrono de l'action (liée, sinon projet, sinon porteuse),
`QueueItem.reason` affiché) ; changer d'action sur place ; « Terminer le bloc » → BLOC TERMINÉ avec tout chrono du créneau
(`blockOutcome(activityId: null)`), « Caser un bloc … demain » garde `timeBlock`. Tampon ou file vide → choix de l'activité du chrono.
**Deep work visé** (2026-11-03, décision user : choisir un projet après Deep work en faisait un bloc d'activité) : un bloc `deep` peut
porter `projectId` (sans tâche) ou `activityId` et reste un bloc de temps (tout chrono du créneau compte, 60 %, badge) ; « Nouveau bloc » /
« Modifier » : ligne « Sur : n'importe quoi · Un projet… · Une activité… » sous la puce Deep work (`_deepTargetRow`, projets =
`offensiveFronts`, titre `deepWorkTitle` « Deep work · … » ; la section BLOC D'ACTIVITÉ se cache) ; ▶ = Offensive avec ce projet en front,
ou les projets de l'activité (`showOffensiveScreen(activityId:)`, `frontsForActivity`, tous si aucun). Petites choses ne se vise pas.
MCP : `schedule_day` accepte `timeBlock:"deep"` + `projectId` / `activityId` (description et `BLOCK_RULES`). Badge Deep work : un bloc `deep` compte dès 60 min cumulées de chronos dans son créneau (`deepWorkSessions`). Serveur (⚠️ `firebase
deploy --only functions`) : `schedule_day` accepte `timeBlock`, `BLOCK_RULES` dit « blocs de temps par défaut ». Web : un bloc de temps
s'affiche comme un bloc libre (pas de « Sur quoi tu pars ? »). **Un bloc = un MODE** (2026-10-31, retour user : « programmer des modes de fonctionnement de temps ») :
▶ sur un Deep work lance l'**Offensive**, sur des Petites choses la **Guérilla** (`_launchTimeBlock`, reprise d'une session en attente du
même mode) ; boutons « Lancer l'offensive » / « Lancer la guérilla » sur la carte du bloc et MAINTENANT (`now_card.dart`, jamais « 10 min,
malgré tout » sur un bloc de temps) ; le chrono des coups compte pour le bloc (60 %). La file « Sur quoi tu pars ? » ne sert plus qu'à
un ancien Tampon. **Tampon retiré** : plus proposé (`timeBlockWants`) ni dans « + » / « Nouveau bloc » (la marge vient du niveau Léger /
Normal / À fond) ; un Tampon existant reste modifiable. **« Nouveau bloc »** (2026-10-31) : puces BLOC DE TEMPS
(Deep work 90 min · Petites choses 45 · Tampon 45, `_pickTimeBlock`, `daily_schedule_view.dart`) en tête, avant BLOC D'ACTIVITÉ — un bloc
de temps se pose le jour même en un tap ; le Planifier « La fin d'aujourd'hui » propose aussi des blocs de temps.

## Empiler sur un bloc (2026-11-16, retour user sur « Cette semaine » web)

Retour user : « j'ai un temps associé à une activité, que j'utilise en Deep work ou Petites choses pour faire telle tâche, séance ou
projet ». **Rien de neuf en base** : un bloc porte déjà trois COUCHES indépendantes — un MODE (`timeBlock` deep · small), une ACTIVITÉ
(`activityId`, là où le temps compte) et une CIBLE (`projectId` / `taskId` / `actionId`). Logique pure `utils/block_stack.dart` :
`BlockLayers` (`of`, `applyTo`, `withoutMode` / `withoutActivity` / `withoutTarget`), `stackLayers(base, add)` (chaque couche apportée
remplace la sienne, les autres restent ; une cible vient entière ; changer d'activité sans cible lâche l'action propre de l'ancienne),
`canStackOn` / `stackRefusal` (bloc à faire, normal, pas une pause ; un rendez-vous d'agenda ne reçoit qu'une activité), `layersTitle`
(« Deep work · Préparer la séance »), `retitled` (un titre posé par l'app suit les couches, un titre écrit à la main reste),
`layersLine` (les couches que le titre ne dit pas déjà). **Web, Cette semaine** (`week_view.dart`) : chaque bloc de la grille est une
`DragTarget<_PlaceItem>` — une ligne de « À placer » (activité de la Montre suisse, prépa de séance, projet en retard, échéance) ou
Deep work / Petites choses lâchée SUR un bloc s'y ajoute (`_stackOn`, survol « + … » `week-stack-<id>`, SnackBar « ajouté à … ·
Annuler ») au lieu de créer un bloc ; jamais sur un jour passé, un besoin de base ni la suite d'une nuit ; le bloc affiche ses couches
sous l'heure (`_layersLineOf`, `week-layers-<id>`) ; la Montre suisse « reste » retranche tout bloc à venir qui porte l'activité, tâche
visée ou non. **« Modifier le bloc »** (`schedule_block_dialog.dart`, avec `activities` / `projects` / `domains` — Cette semaine
seulement ; dans Aujourd'hui, à la création seulement) : section CE BLOC PORTE = Mode (puces, re-toucher = retirer) · Activité · Projet ·
Tâche ou séance (« Tout le projet ») ; boutons du bas en `Wrap` (ils débordaient). `upsertScheduleBlock` retire `timeBlock` de la
fusion quand le mode est enlevé. **Mobile** (main.dart) : un bloc de tâche qui porte une activité-temps lance le chrono sur ELLE sans
demander (`_blockTimeActivity`) ; un Deep work qui porte projet + activité ouvre l'Offensive sur le projet, commence par l'action
visée (`firstActionId`) et fait tourner le chrono des coups sur l'activité du bloc (`showOffensiveScreen(chronoActivityId:)`,
`_chronoOf`, gardée dans la session `extra.blockChrono`). **Pas fait** : l'empilement dans la frise d'Aujourd'hui et sur mobile
(le mode « Miracle morning » est venu ensuite, voir plus bas).
**Plusieurs cibles dans un même bloc** (2026-11-16, demande user ; seul vrai changement de modèle) : `ScheduleBlock.extraTargets`
(`BlockTarget {projectId, taskId?, actionId?}`, écrit seulement s'il y en a) = les cibles SUIVANTES, dans l'ordre ; `projectId` /
`taskId` / `actionId` restent LA cible principale, donc tout le code d'avant continue de lire le bloc. Lire toutes les cibles par
`block.targets` (principale d'abord ; `targets =` pose la liste, la première devient principale) et `targetTaskIds` — jamais
`extraTargets` seul. `kMaxBlockTargets` = 6. `BlockLayers.targets` (liste) + `ownActionId` (action propre d'un bloc d'activité sans
projet) ; `stackLayers` : mode et activité REMPLACENT, une cible S'AJOUTE (déjà portée = même projet et même tâche, `sameAs` → rien) ;
`withoutTargetAt` (la suivante devient principale), `withTargetAt`. Titre de l'app « Deep work · Préparer la séance + 2 »
(`layersTitle`), ligne du bloc « Maths 6e › Préparer + Corriger + CM » (`layersLine`, projet répété dit une fois). **Chrono** : le temps
de CHAQUE cible compte pour le bloc (`sessionMatchesBlock`, `loggedMinForBlock`). **Web** : glisser une 2ᵉ tâche sur un bloc l'ajoute
(« n cibles dans ce bloc »), une tâche posée comme cible suivante sort de « À placer » ; « Modifier le bloc » liste les cibles (une
ligne par cible : sa tâche réglable ou « Tout le projet », ✕ = retirer) + « Ajouter un projet ». **Mobile** : ouvrir ou lancer un
bloc à plusieurs cibles demande « sur quoi ? » (`_pickBlockTarget`, la cible choisie passe en tête pour l'écran bloc et le chrono) ;
un Deep work à plusieurs cibles ouvre l'Offensive sur le front « Ce bloc · n cibles » (`kBlockFront`, `buildBlockQueue` : les actions
ouvertes de chaque tâche visée, l'action du bloc d'abord, un projet entier = ses actions prêtes ; gardé dans la session
`extra.blockTargets`). **Serveur** (⚠️ `firebase deploy --only functions`) : logique pure `functions/src/block_targets.ts`
(`normalizeExtraTargets`, `extraTargetLinks`) ; `schedule_day` accepte `extraTargets` sur un bloc, `get_day_schedule` les montre
(« aussi projet:… tâche:… »). **Le reste de l'app lit toutes les cibles** (2026-11-16, lot 2) : `ScheduleBlock.targetActionIds` →
« au programme » des actions (Actions mobile et web, Projets mobile et web) et `targetTaskIds` (Projets web, Enchaîner) ;
`activeTargetOf(block, projects)` (`utils/block_work.dart`) = la cible DU MOMENT, la première dans l'ordre du bloc où il reste à
faire → MAINTENANT (« Projet › Tâche · 2 / 3 ») et les widgets iOS (`widgetBlock` : contexte, action, étape et ids de la cible du
moment, donc « Étape faite » agit sur elle) ; Enchaîner (`chainItemsOf`) déroule la tâche principale puis les suivantes ; le détail
d'un bloc d'Aujourd'hui web (`_extraTargetWork`) liste chaque cible suivante avec son travail cochable. **`update_block` les modifie
toutes** (2026-12-22, déployé au merge) : `extraTargets` REMPLACE les cibles suivantes (`[]` = les retirer, absent = elles restent) ; la
principale retirée (`projectId: ""`), la suivante prend sa place, comme dans l'app (`patchBlockTargets`, `block_targets.ts`) ; doublons et
dépassement (6 au total) écartés et dits dans la réponse. **Pas fait** : côté serveur, `delete_task` ne voit que la cible principale.

**Rendez-vous associés à une activité** (2026-11-16, retour user : une fois le minimum d'« Interventions » posé, la ligne quittait
« À placer » et on ne pouvait plus associer les rendez-vous restants) : sous les groupes de « À placer », section repliée **AUTRES
ACTIVITÉS · n** (`_otherActivities`, `week-other-acts`, lignes `week-place-act:<id>`) = toutes les activités-temps hors besoins de base
qui ne sont pas dans « Montre suisse · reste » (« minimum de la semaine posé » · « sans minimum » · « reste … à poser »), toujours
glissables sur un bloc ou un jour, hors du compte « n à placer ». **Mémoire « titre → activité » sur le web** : le shell lit
`data/meta.mirrorActivities` et la passe à Aujourd'hui et Cette semaine (`mirrorActivities`), qui l'appliquent en mémoire aux
rendez-vous libres (`applyMirrorMemory`, comme le mobile) ; glisser une activité sur un rendez-vous d'agenda l'écrit sur ce rendez-vous
(donc dans la mémoire, par `upsertScheduleBlock`) et la donne aussitôt aux autres rendez-vous DU MÊME NOM de la semaine (« … et à n
autres rendez-vous du même nom ») — ils comptent dans le reste de la Montre suisse ; « Annuler » défait aussi la mémoire
(`FirestoreSync.forgetMirrorActivity`). Au lancement, mobile comme web, un rendez-vous associé lance le chrono sur SON activité.
**AUTRES ACTIVITÉS remontée** (2026-11-23, retour user : tout en bas, on ne la trouvait pas) : la section se place juste sous
« Montre suisse · reste », au-dessus de SÉANCES À PRÉPARER (`_othersSection`, `_kWatchGroup`), en tête de la liste quand la Montre
suisse n'a plus rien à placer.

**Retoucher une séance depuis la semaine** (2026-11-16, retour user : « je veux travailler autre chose avec les enfants demain ») :
`web/session_rework_dialog.dart` (`showSessionReworkDialog`) — « Ce que tu fais pendant cette séance » (le titre de la séance native ;
ses trois tâches 📝 / 🎯 / ✅ et leur `groupLabel` suivent), PRÉPARATION (actions ouvertes de la 📝 : renommer, ✕, ajouter), DÉROULÉ
(étapes pas encore cochées de l'action « Dérouler… » : renommer, ✕, ajouter), « Ouvrir dans le projet » ; rien n'est écrit avant
« Enregistrer » (`saveProject`). Logique pure `utils/session_rework.dart` (`ReworkLine`, `prepLinesOf`, `stepLinesOf`,
`applySessionRework` : une action faite ou une étape cochée ne bouge jamais, une ligne vidée ou absente retire, sans id = nouvelle ;
`sessionTaskIds`). Entrées dans Cette semaine : ✎ sur une ligne de SÉANCES À PRÉPARER (`_PlaceItem.onTap`,
`week-place-edit-prep:<id>`) et ✎ à côté d'une cible de séance dans « Modifier le bloc » (`canRework` / `onRework`,
`block-target-rework-<i>`) — une prépa posée dans un bloc reste donc retouchable. Un bloc vise la séance par son id, pas par son
texte : après un changement de thème, les blocs de la semaine dont le titre vient de l'app sont renommés (`_reworkSession`).

**Miracle morning, 3ᵉ bloc de temps** (2026-11-16, demande user) : `timeBlock: "morning"` (`kTimeBlockLabels`, couleur dans
`kTimeBlockColors`, `timeBlockDefaultMin` = 60 min, `timeBlockCategory` = `routine`, `utils/planning.dart` — une seule source des
libellés, `block_stack.dart` la réexporte). Comme Deep work = Offensive et Petites choses = Guérilla, **Miracle morning = l'écran
« Mon Miracle Morning »** (voir la section Miracle Morning) : ▶ (`_launchTimeBlock`) ouvre `showMiracleMorning` (reprise d'une
session en route comprise), `showMiracleSetup` s'il n'y a aucune étape ; au retour le bloc passe fait si le Miracle Morning du jour
l'est (`logic.miracleToday`), sinon il attend (déjà fait = SnackBar). Bouton « Lancer mon Miracle Morning » sur la carte du bloc et
MAINTENANT, « · miracle morning » dans la feuille Journée parfaite. Se pose depuis « Nouveau bloc » mobile (puce BLOC DE TEMPS),
Planifier (« + Miracle morning »), POSER DU TEMPS de Cette semaine (puces en `Wrap`) et le Mode de « Modifier le bloc » ; s'empile
comme un mode. Serveur (⚠️ `firebase deploy --only functions`) : `schedule_day` accepte `timeBlock:"morning"`, à poser seulement à
la demande. Jamais proposé d'office par Planifier (`timeBlockWants`). Reste un bloc de temps pour le règlement du soir (60 % du
créneau au chrono) ; le web l'affiche comme un bloc libre.

## Montre suisse et Métronome (2026-10-30, maquette validée)

Les deux moitiés de la Journée parfaite, en badges de famille Journées (logique pure `utils/half_days.dart`, paliers
`kHalfDayTiers` 5 · 20 · 50 · 100 journées gagnées, record d'affilée en fait ; aucune braise). **Montre suisse** (`montre-suisse`,
symbole `watch`) : à la bascule, chaque activité-temps à minimum vital (`goalMin` > 0) a fait 7 × son minimum sur les **7 derniers
jours glissants** (maquette validée 2026-10-30 « Montre suisse glissante » ; `kWatchWindowDays`, `paceOn` : jours gelés et jours
d'avant la création ne réclament rien ; `ActivityPace.pastMin` / `todayMin` / `aheadMin` / `leavingMin` / `tomorrowNeedMin`) — plus de
mur le lundi, indépendant de la fenêtre de budget des Domaines. Fiche du badge : `WatchPaceView` (`widgets/watch_pace_view.dart`,
« k / n couvertes », une barre par activité : gris = 6 jours passés, vert = aujourd'hui, « reste n min » / « ✓ couverte · n d'avance »,
Chrono), ⓘ `kRuleWatch` (carte 1 : « on additionne les 7 derniers jours… AU TOTAL, un jour léger se rattrape », retour user 2026-11-01 : la phrase laissait croire à un minimum chaque jour) ; `badgeToday` annonce « Demain : … » (jour qui sort de la fenêtre). **Donner la main sur les minimums** (maquette validée 2026-10-30) :
logique pure `utils/watch_minimums.dart` (`watchBlockers` : activité à minimum en retard un soir de montre perdue ≥ `kBlockerLostDays` (3)
fois sur `kBlockerWindowDays` (30) jours clos, `avgMin`, `suggestedMin` = ce que tu fais vraiment) ; `widgets/watch_minimums_sheet.dart` :
`WatchBlockerCard` sous la barre de l'activité dans la fiche du badge (« Courses te coûte souvent la Montre suisse » · Pas de minimum ·
Baisser à n min · Garder), `setActivityMinimum` (pose `goalMin` + `targetSource:"user"`, « Annuler »), « Garder » = 30 j sans redemander
(`WatchKeepStore`, SharedPreferences), feuille « Tes minimums » (`showWatchMinimumsSheet` : TE COÛTENT LA MONTRE · TENUS · SANS MINIMUM,
tap = `pickDurationMin`) ; `WatchPaceView(logic:)` se recalcule elle-même ; au-delà de `kWatchMaxBehind`, `StakeBoard.watchOutOfReach` →
ligne « Montre suisse · n activités en retard · Régler › » dans la feuille Ta journée (`StakesList(onWatchSettings:)`) ; ⓘ carte « Tes
minimums ». Jamais « épingler » ni « calage » à l'écran. **Métronome** (`metronome`, symbole `metronome`) :
toutes les routines quotidiennes dues atteintes. Hors domaines en veille (jours gelés, `frozenOf`) et routines acquises ; jour sans rien
à tenir = neutre. Aujourd'hui : `TodayFacts.pace` (activités face à l'attendu, `composeTodayFacts(budgetWindowDays:,
restingDomainIds:)`) et `metronomeRoutines` ; `badgeToday` (`_montre`, `_metronome`) ; enjeux = section dédiée de `buildStakeBoard`
(gain `StakeGainKind.halfDay` « Métronome · la dernière · palier 5 ce soir » sur les routines manquantes, « Montre suisse · k / n » sur
les activités en retard, seulement s'il y en a au plus `kWatchMaxBehind` (3) — au-delà la journée n'est plus jouable et rien
n'est posé ; gagnée → `won`).

## Relevés en jeu (2026-10-30)

Un relevé de métrique dû devient un enjeu d'Aujourd'hui (logique pure `utils/reading_due.dart`, `readingsDue` : jours depuis le
dernier relevé, suite en cours du badge Relevé fidèle ; `lastDay` = écart déjà à `checkInEvery` + 1 j, la suite se perd à la bascule).
`buildStakeBoard` pose un geste `StakeGestureKind.reading` « Noter le relevé · … » (bouton « Noter » = `noteReadingQuick`,
`objective_readings_card.dart`, mobile et web) : gain `seriesTonight` le dernier jour (donc tuile Badges « à sauver »), `series` avant,
`tierTonight` si un palier tombe, `reading` (sans série). Bilan du soir : ligne dans LAISSÉ FILER le dernier jour ; notification du soir
(`eveningDigest(readingsLastDay:)`) : « 📏 relevé … : dernier jour », seule quand rien d'autre ne manque.

## Rush (ex-« coup », 2026-10-30)

À l'écran et dans les textes MCP on dit **rush**, jamais « coup » (le code garde `coup*`, `horizon:"tactical"` et le champ
`coups` de `list_objectives` / `get_user_context`). **Lancer un rush** (`widgets/coup_sheet.dart`, maquette validée) = UNE feuille :
Quoi · Pour (`_SourcePicker` : recherche, onglets Projets / Activités, rangés par domaine, dossier en sous-ligne) · Cible facultative ·
Jusqu'à quand (3 / 5 / 7 / 10 j avec la date de fin, ou date) · « PENDANT LE RUSH, LES AUTRES DOMAINES » : légende 🌙 En pause (ne
compte pas, séries gelées) / Actif, un interrupteur « 🌙 En pause | Actif » par domaine, En pause par défaut, domaine du rush absent ;
un bouton « Lancer le rush · n j · k en pause » (veille posée par `applyRest`, `rest_sheet.dart`). Plus de seconde feuille de veille.

## Pause, record et reprise (2026-10-30, handoff `docs/specs/pause-record-reprise-2026-10/README.md`)

Lot 1 de la gamification moyen terme (contre l'abandon). **Veille = séries gelées** : `data/meta.restPeriods`
`[{domainId, from, to}]` (écrit par `rest_sheet.dart` et le MCP `rest_domain`, jamais rétroactif ; logique pure
`utils/rest_periods.dart` ↔ `functions/src/rest_periods.ts`, **garder alignés**) ; `AppLogic.frozenOf(activityId)`
→ `routineSeries` / `routineBadge(frozen:)`, `lostYesterday(frozen:)` : un jour gelé ne casse rien et ne compte pas
(`TrackCell.frozen`, `kFrozenColor`). **Record** : `recordLine` dans la fiche routine. **Reprise** (`utils/reprise.dart`,
`reprisesOf`) : 2 jours manqués ou plus (1 jour = braise), puis 3 jours tenus ; badge `reprise` (Discipline, symbole
`rebound`, 1 / 5 / 15), `BadgeDeck.reprises` → gain `StakeGainKind.reprise` sur le +1 de la routine dans Ta journée.
**Semaines tenues** (lot 2, handoff `docs/specs/semaines-tenues-2026-10/README.md`, logique pure `utils/held_weeks.dart`) :
semaine calendaire close où le contrat (routines des objectifs qui couvraient la semaine, sinon toutes) atteint 80 % ;
jours gelés = cible réduite, semaine sans rien à tenir = neutre. Badge `semaines-tenues` (Objectifs, symbole `week`,
4 / 12 / 26 / 52), `BadgeDeck.weeks` ; une semaine tenue forge une braise (`emberLedger(heldWeekYmds:)`, `EmberEvent.week`) ;
carte MA SEMAINE (série + 10 semaines), gain `StakeGainKind.week` le dimanche, ligne du bilan du soir.
**Saisons** (lot 3, handoff `docs/specs/saisons-2026-10/README.md`, logique pure `utils/seasons.dart`, écrans
`widgets/season_view.dart`) : six semaines, trois chasses figées (remplacent `badgeHunts`, date visée = fin), lâcher sans
remplacer, attrapée = palier tombé pendant la saison, bilan une fois à la fin ; `data/meta.seasons` ; carte en tête de
l'onglet Objectifs (`SeasonCard`, sous la rangée Badges) ; badge `saisons` (≥ 2 chasses sur 3, 1 / 4 / 8). Web : badge seul.
**⚠️ Refonte 2026-11-04 (maquette validée « Saisons et objectifs ») : une saison = la PÉRIODE DE TES OBJECTIFS**, plus de chasses de
badges (ancien format `hunts` relu, marqué `legacy`, jamais en cours ; `season_view.dart` et `objectives_home_view.dart` supprimés).
Logique pure `utils/seasons.dart` : `Season {n, start, end, goals, bilanSeen, held?, total?}` (`v:2`), `SeasonGoal {objectiveId, name,
kind metric|rhythm, from, target, unit, decision keep|adjust|drop}`, durée `kSeasonDurations` 4 · 6 · 8 · 12 semaines (`seasonEndFor(weeks:)`),
`goalFor` (métrique = dernier relevé → cible de l'objectif, sinon le rythme des engagements), `seasonGoalView` → `SeasonGoalView`
(métrique : sur la trajectoire si l'écart à l'attendu ≤ 10 % de l'écart visé, `kSeasonMetricTolerance` ; rythme : `weekPercent` ≥ 85 % ;
à la fin, atteint / manqué, rythme = moyenne des semaines `seasonRhythmMean`), `label()` « −0,6 kg » · « sur la ligne » · « 92 % du
rythme » · « 84 / 90 kg ». Reposer le cap en cours de route clôt l'ancienne à hier. Badge `saisons` = saisons dont le résultat figé au
bilan (`held` / `total`) tient 2 objectifs sur 3 (`seasonHeldNeeded`, `wonSeasons`). `AppLogic.openSeason(goals, weeks:)`,
`setSeasonTarget`, `closeSeasonBilan(held:, decisions:)`. **Cible d'un objectif qui court au-delà de la saison** (2026-11-05, bug user : 12 livres jusqu'en juin visés en 4 semaines) : la cible de saison d'une métrique = la valeur de la ligne de l'objectif (départ → cible, `startDate` → `endDate`) au soir de la fin de saison, au dixième (`seasonMetricTarget`, `goalFor(o, seasonEnd:)`), sa cible finale s'il finit avant ; « Poser le cap » la recalcule quand la durée change, sauf cible réglée à la main (`_manual`) ; une saison ouverte avant avec la cible finale est relue sur la ligne (`effectiveSeasonGoal`, appliqué par `seasonGoalView`, les tuiles d'Organisation et la fiche de l'objectif de saison). **Lot 1 livré** (`widgets/season_widgets.dart`) : `SeasonBanner` en tête
d'Organisation (SAISON n · SEMAINE k / N, « Jusqu'au dim. 14 déc. », barre, « n sur la trajectoire » · « n en retard » ; sinon « Poser le
cap de tes objectifs ») → `showSeasonCapSheet` (`SeasonCapView` : durée, objectifs actifs à cocher avec leur cible réglable, « + Nouvel
objectif », « Lancer la saison · n objectifs » ; saison en cours = ses objectifs, état, cibles réglables, « Reposer le cap » ; une nouvelle
saison reprend ce que le dernier bilan a gardé / ajusté) ; dans chaque tuile dont le domaine porte un objectif de saison : ligne
`SeasonGoalLine` (point violet, nom, état vert / ambre) et, pour une métrique, le mini-graphique `SeasonMetricPainter` (fenêtre de la saison
en violet clair, trajectoire en pointillés du DÉPART DE L'OBJECTIF (valeur de départ, `objectiveStart`) jusqu'à sa cible — comme la fiche, retour user 2026-11-04 : voir le chemin parcouru face au plan d'origine —, chemin des relevés qui part du même point, relevés, trait d'aujourd'hui) ; Finances garde la courbe du solde avec la cible
en pointillés violets (`FinanceFlowMini(targetCents:)`, objectif en €). **Lot 2 livré** : la ligne de saison d'une tuile ouvre
`showSeasonGoalSheet` (`SeasonGoalView2` : SAISON n · DOMAINE, état, semaine k / N ; métrique = grand `SeasonMetricPainter`, « fin · 90 kg
le … », dernier relevé · attendu aujourd'hui · reste en n sem., Noter un relevé · Changer la cible ; rythme = une barre par semaine de la
saison, `seasonRhythmWeeks` (semaine en cours mesurée à ce jour), vert ≥ 85 % ; CE QUI LE FAIT AVANCER · CETTE SEMAINE = engagements
fait / cible ; « Fiche de l'objectif › »). Bilan : `SeasonBilanCard` en tête d'Aujourd'hui (et le bandeau d'Organisation « SAISON n
TERMINÉE ») tant qu'une saison close n'a pas son bilan → `showSeasonBilanSheet` (`SeasonBilanView` : « k objectifs sur n tenus », réussie
ou non, par objectif atteint / pas atteint + Garder · Ajuster (cible demandée pour une métrique) · Laisser ; « Lancer la saison n+1 » fige
le résultat (`closeSeasonBilan`) puis ouvre le cap, qui reprend les objectifs gardés / ajustés ; « Fermer le bilan, sans nouvelle
saison »). **Les 2 lots sont livrés.**
**Routine acquise** (handoff `docs/specs/routine-acquise-2026-10/README.md`, logique pure `utils/acquired.dart`, écrans
`widgets/acquired_view.dart`) : proposée une fois au palier de 66 j (carte Aujourd'hui, interrupteur de la fiche routine) ;
une acquise sort de la journée parfaite / solide (`scoreDay(acquired:)`), des faits du jour (`composeTodayFacts(acquired:)`),
du matin et des moments (`buildRoutineDay(exclude:)`), reste cochable (section ACQUISES), compte toujours dans le contrat ;
décroche = 2 semaines closes < 4 / 7 → carte (remettre active / c'est voulu 4 sem.). `data/meta.acquired` + `acquireAsked`.
**Fiche routine allégée** (2026-11-21, retour user : trop d'éléments) : plus de bloc « Série · n jours » (`RoutineTiersLine`,
supprimé : la carte de série de CE QUE ÇA FAIT AVANCER le dit déjà) ni d'interrupteur « Routine acquise » (une mécanique qu'on ne
comprend pas en la voyant) ; l'acquise reste proposée d'elle-même au palier de 66 j et à la décroche, et la fiche d'une routine déjà
acquise dit seulement « Routine acquise · hors journée parfaite » + « La remettre active » (`routine-release`).

## Projets avec les actions (3 onglets, 2026-11-01, maquette validée « Projets et actions »)

L'onglet Actions disparaît de la barre ; tout passe dans **Projets** (`goals_view.dart`) : bandeau « n captures à trier en actions »
(`streamCaptures`, `showCaptureTriageSheet`), **POUR AUJOURD'HUI** (logique pure `utils/projects_today.dart`, `todayActions` : la parole
du jour, les actions au programme (`AppLogic.todayBlocks.actionId`), les visées aujourd'hui, puis UN retard par projet = sa prochaine
action en retard ; projets et actions propres ; 5 lignes, « + n autres »), **MES PROJETS** (chaque ligne garde ses briques et porte sa
prochaine action cochable et lançable, `_nextActionRow` — sauf si elle est déjà dans Pour aujourd'hui), **SANS PROJET · n** replié
(`looseActions` : actions propres ouvertes), puis À venir / En pause / Terminés / En veille, et « Toutes les actions › » = l'ancien
`ActionsView` complet en page (filtres J'ai · Je suis · Domaine · Pour, vue par urgence ou par projet). Ligne d'action (`_actionLine`) :
rond = fait (`confirmDone`, `setActionDone` + `patchActionOf` / `updateOwnActions`, « Annuler »), tap = page focus
(`showActionFocusScreen`, chrono = activité liée de l'action, sinon du projet, sinon la porteuse), glisser à droite = fait sans question,
à gauche = viser demain (annulable). Plus de pastille « en retard » sur l'onglet Projets (retour user 2026-11-03) ; l'onglet Aujourd'hui porte un viseur (`Icons.gps_fixed`) au lieu du soleil ; la tuile Actions d'Aujourd'hui y mène.

**Progresser et agir** (2027-01-01, demande user : « orienter vers la progression, l'action ») : en tête de Projets, le mur de la semaine
(`WeekWallCard`, `widgets/project_progress_view.dart` ; logique pure `utils/project_progress.dart`) = 7 journées vécues, une brique par action faite
(`doneAt`, rien de stocké), couleur du domaine ; une brique gagnée tombe sous les yeux une fois la page revenue au premier plan ; tap = « Ce que tu as
fait ». Il ne montre JAMAIS de retard (les trois chiffres de synthèse, retirés en 2026-10, ne reviennent pas). Les briques d'un projet se
remplissent en direct (`LiveBricks`) ; son état dit d'abord ce qui avance (« +3 en 7 jours », `projectStateChip`). La première action de POUR
AUJOURD'HUI, et la prochaine action en tête du projet déplié, sont des `LeadActionCard` (« Commencer » = page focus). **Dernière action cochée = tâche
finie** (`isFullyTicked`, jamais « Au fil de l'eau » ni une 🎯), toujours annulable ; les tâches déjà toutes cochées ont « Clôturer ». « Définir la
prochaine action » et « Terminer le projet » sont des boutons sur la ligne. Bouton flottant = « Ajouter » (action ou projet) ; gestes rares du
projet déplié derrière ⋯. Tests : `test/project_progress_test.dart`.

**Un projet en cours à la fois** (2027-01-01, maquette validée ; retour user : du mal à avancer) : côté « Mes projets », UN projet en grand
(`CurrentProjectCard`) avec une PETITE action pour démarrer (`starterActions`), puis « Aussi en cours » (3 au plus, `kMaxInProgress`), « Prochains
projets » (« Démarrer », jamais de retard affiché) et la semaine en bas, avec le temps passé (`projectTime`, hors sommeil et repas). Choix dans
`data/meta.projectFocus` (`ProjectFocus`, pur `utils/projects_in_progress.dart` ; sans choix, le projet qui a le plus avancé). Un projet qui attend
ne met pas ses retards dans POUR AUJOURD'HUI ni dans le Deep work (`splitOwn`, `noLateFrom`). **« Reprendre mes projets »** (jamais « Repartir » :
mot mal compris) : dates dépassées, un projet à la fois (je le reprends = dates décalées, `restartDates` · plus tard · terminé), puis séances passées
à clôturer sans cocher leurs actions ; tout s'annule. « Mon travail » garde son calendrier. Tests : `test/projects_in_progress_test.dart`.

**Placer le projet en cours dans une journée** (2027-01-02, maquette validée) : Projets dit quoi faire, UNE ligne de la grande carte dit quand
(`PlacingLine`, `project-placing` : « Pas encore placé · Placer », puis « Demain à 10:30 · 45 min · Changer »). Le programme entier n'est PAS recopié dans
Projets (doublon, choix assumé), et les prochains projets n'ont pas la ligne. Feuille « Quand ? » (`widgets/project_placing_sheet.dart`) : aujourd'hui ·
demain · lundi · une date (60 jours), durée, et TOUTE la journée heure par heure, même vide (retour user) : glisser le bloc,
toucher une heure libre, ou « Choisir l'heure » ; heure prise = la plus proche, et on le dit. Proposition : 9 h ou après, jamais 4 h 30 ; aujourd'hui plein = demain. Le bloc vise l'action
affichée, avec son activité de temps (`projectBlock`) ; l'écriture suit l'affichage, « Annuler ». Un rendez-vous, une séance, un bloc commencé ne se changent pas
d'ici. Pur : `utils/project_placing.dart`. Tests : `test/project_placing_test.dart` (`PlacingIo`).

**Une action placée quitte le focus** (2027-01-02, demande user) : « Placer » pose un bloc qui vise L'ACTION en grand (`taskId` + `actionId`, son titre),
et la suivante prend sa place ; celles déjà placées se lisent dessous avec leur heure (« Changer », « Commencer » à l'heure dite, « Retirer du
programme », qui demande pourquoi si c'est aujourd'hui). Rien de stocké : `placedActions` relit le programme (`AppLogic.todayBlocks` + `aheadBlocks`,
posés par Claude, le web ou le téléphone), donc un bloc retiré, sauté ou passé sans être fait rend l'action au focus. Chrono en cours = elle reste. Une
action placée un autre jour n'est plus réclamée dans POUR AUJOURD'HUI. **Dans Aujourd'hui**, elle arrive à son heure en haut de la page (« Quoi
faire maintenant », `NowChoice.action` : titre sur deux lignes, durée, projet ; texte = page focus) ; déjà faite, son bloc laisse la place à la suite. Pas
dans l'onglet Activités : ce n'est pas là que l'utilisateur la cherche.

**« Ma journée »** (2027-01-02) : REMPLACE la tuile Programme d'Aujourd'hui, à la même place et à la même taille (tap = la feuille Programme) : le temps
fait aujourd'hui (chronos hors sommeil, rendez-vous cochés), une barre fait / en cours / à venir, « puis 14:00 … », et les actions cochées dans le coin.
Un fil en liste sur toute la largeur a été essayé une heure puis RETIRÉ (« ça prend beaucoup de place pour rien » : trop de petites choses dans une
journée) : ne pas le reproposer. Jamais ce qui est raté. Logique pure `dayTile` (`utils/day_flow.dart`), rien de stocké. Tests : `test/day_flow_test.dart`.

## Ma vie (2026-11-01, maquette validée « Onglet Ma vie »)

Retour user : « une page avec des widgets de ce que je gère dans ma vie », comme Aujourd'hui pour ce que je fais maintenant.
L'onglet **Ma vie** (`widgets/life_view.dart`, `LifeView`, construit par `_buildObjectivesBody` de main.dart ; icône = la mosaïque `Icons.space_dashboard_outlined` / `_rounded` depuis le 2026-11-03, à la place de la fleur ; libellé de l'onglet et titre de la page = « Organisation » depuis le 2026-11-04, essai user — le code garde « Ma vie » / `LifeView`) remplace Objectifs et
Domaines : titre + « Gérer » (domaines), **Ta semaine en une phrase** (`lifeSentence`, `utils/life_natures.dart` : contrat k / n
au rythme, nuits courtes / bien dormi, séances de sport, repas à surveiller, domaines à < 70 % de l'attendu — hors nuit et repas),
MES MODES (lanceurs Guérilla · Offensive — reprise d'une session en attente, point —,
Planifier, Revue du dimanche), CETTE SEMAINE (`WeekStatsView(onlyWeekLine: true)` : la ligne MA SEMAINE seule, tap = fiche Ma
semaine), MES DOMAINES = une tuile par domaine (deux colonnes) selon sa **nature** (logique pure `utils/life_natures.dart` :
`DomainNature` nuit · séances · repas · travail · pratique · suivi · entretien, `guessNature` par le nom puis le contenu — routine
Repas / Cuisiner / Manger → repas —, réglage par appui long sur une tuile, `life_natures` en SharedPreferences) : Nuit = feuille
Sommeil (moyenne, dette, 7 barres), Séances = feuille Sport (séances de la semaine, une case par jour), Repas = feuille Repas
(équilibrés, repas qui vient) — une seule tuile par nature à feuille —, les autres = page du domaine (temps de la semaine sur
l'attendu ou routines au rythme, ambre en retard, en veille). **Tuiles égales** (2026-11-02, retour user) : toutes à la même hauteur (`kLifeTileHeight`, à l'échelle du texte), places fixes pour la sous-ligne (2 lignes), un MINI-GRAPHIQUE des 7 jours dans chacune (Nuit = 7 nuits, Séances = temps actif par jour, Repas = repas équilibrés par jour, Finances = dépense par jour — petit trait = « rien dépensé », autres = minutes chronométrées du domaine ou coches de ses routines, `_domainDays`) et l'objectif (« pas d'objectif » sinon, « +n » sur la ligne). **Graphiques des feuilles en mini** (2026-11-04, retour user) : Sommeil = les nuits du coucher au lever comme « 14 NUITS » (`SleepNightsMini`, 7 nuits, ambre sous la cible ; l'heure du haut et celle du bas en repère à gauche depuis le 2026-11-05, retour user), Sport = la trajectoire du poids quand un objectif chiffré engage le sport (`WeightTrajectoryPainter`, sinon les barres), Finances = `FinanceFlowMini`, Repas = la grille midi / soir des 7 jours (`_mealGrid`, couleurs de la feuille, repas en cours cerclé) ; mini-graphiques à `kLifeVizHeight` (48 px). **Un graphique par nature** (maquette validée 2026-11-05 « Graphiques des tuiles Organisation », logique pure `utils/tile_charts.dart`, `_natureChart`) : Travail = ① cumul de la fenêtre face au rythme (`cumulChart`, `_CumulPainter` : trait plein + aire, droite attendue en pointillés, jours à venir en fond ; « depuis lundi · +32 min sur le rythme », `cumulLabel`) ou ④ les briques du projet du moment (`projectBricks` du premier de `rankProjectMoments` parmi les projets vivants du domaine ; interrupteur « Briques du projet du moment » dans la feuille de l'appui long, `life_tile_bricks` en SharedPreferences) ; Pratique = ② calendrier des 28 derniers jours (`calendarLevels` face au minimum du jour, sinon au meilleur jour ; coches des routines si le domaine n'a pas de temps ; « 19 / 28 jours ») ; Entretien et Suivi = ③ routines × jours de la semaine (`routineGrid` : quotidiennes tenues jour par jour, hebdo par coches face au prorata des jours passés, mensuelles exclues ; 4 lignes au plus, celles qui décrochent d'abord, en ambre ; « 4 / 6 · 2 à rattraper ») — sans routine, les barres des 7 jours restent. La tuile à grille routines × jours prend **toute la largeur** (2026-11-05, retour user : noms illisibles en carré ; `_wideGrid`, noms sur 130 px). **Demi-tuiles par deux** (2026-11-19, retour user : Business seule à gauche, Chill seule en bas, une place vide à côté de chacune) : une tuile pleine largeur qui tomberait après une demi-tuile seule attend la demi-tuile suivante (`packTiles`, `utils/tile_charts.dart` ; l'ordre des demi-tuiles entre elles et des pleines largeurs entre elles ne change pas ; le widget iOS n'est pas concerné). **Nature à feuille déjà prise** (Nuit, Séances, Repas, Finances) par un autre domaine : si la nature a été CHOISIE à la main, la tuile ne disparaît plus (bug user 2026-11-05), elle reste en tuile de domaine (`_fallbackNature` : Pratique s'il a du temps, sinon Entretien) ; une nature DEVINÉE en double (Sport et Musculation) garde une seule tuile, la feuille couvre les deux. Nuit, Séances, Repas, Finances et l'objectif de saison chiffré gardent leur graphique. Chaque tuile porte l'objectif actif de son domaine le plus en
retard (`computeObjectiveProgress`, % du rythme, tap = fiche trajectoire) et « + n objectifs ». OBJECTIFS SANS DOMAINE en lignes.
**Épurée** (2026-11-04, retour user) : plus de phrase de la semaine, plus de MES MODES (lanceurs dans l'en-tête d'Aujourd'hui), plus de rangée Saison · Badges · Objectifs en bas (badges = tuile Collection d'Aujourd'hui ; la Saison sera repensée) ; le bouton « Objectifs · n » de l'en-tête (`life-objectives`, à côté de « Gérer ») ouvre la feuille `ObjectivesCard` complète (rushs, veille, archivés, création). `lifeSentence` reste en logique pure.
L'ancien `ObjectivesHomeView` et le corps Domaines (`_buildDashboardBody`) ne sont plus affichés.
**Prendre du recul** (2026-11-16, ménage) : la tuile RECUL d'Aujourd'hui est retirée ; ses trois accès sont en bas d'Organisation,
section PRENDRE DU RECUL (`_recul`, `life_view.dart`) : Résumé du jour (`showDayReviewSheet`) · Revue de la semaine (module
Planification, `showWeekReviewScreen`) · Où on va (`WhereWeGoScreen`). Sur mobile, le tableau de bord = Collection à gauche, Objectifs
et Actions empilés à droite.
**Les 168 heures** (2026-11-11, maquette validée « Jauge des 168 heures », retour user : voir sa zone d'accélération) : carte en tête d'Organisation (`WeekHoursCard`, `widgets/week_hours_card.dart`, `week-hours-card`) = compteur sur les **7 derniers jours glissants** (maintenant − 168 h, minute par minute) : arc rempli actif · besoins de base · sommeil · dans le flou, aiguille au bout de l'actif, « 62 h actives », « 126 / 168 h tracées », écart aux 7 jours d'avant ; tap = feuille `showWeekHoursSheet` (grand compteur, trait des 7 jours d'avant, légende, heures actives par jour, ZONE D'ACCÉLÉRATION : moyenne par jour, meilleur jour, ce qui sort de la fenêtre d'ici demain). Logique pure `utils/week_hours.dart` (`weekHours` → `WeekHours` : une minute comptée une fois, sommeil > besoins de base > actif, `isSleepName` / `isBasicNeedName`). Pas dans la barre du haut (décision user).

## Détente (2026-11-18, demande user : « un domaine chill, pour s'amuser, se détendre, loisirs »)

À l'écran on dit **Détente** (l'utilisateur nomme son domaine comme il veut : « Chill », « Loisirs »…). **Lot 1 livré (nature + jauge)** :
neuvième nature de domaine `DomainNature.leisure` (« Détente », 🌴, `utils/life_natures.dart`), devinée par le nom
(`isLeisureDomainName` : chill · détente · loisir · divertissement · hobby · relax · plaisir · amus… · temps libre · fun · jeu(x) —
« repos » reste la Nuit) ou choisie par appui long sur la tuile ; sa tuile = le calendrier des 28 jours, comme Pratique. Les natures
choisies à la main passent par `LifeNatureStore` (`lib/life_nature_store.dart`, même clé `life_natures` en SharedPreferences, chargé au
lancement par main.dart). **Temps de détente** = les activités (temps et routines) des domaines de nature Détente : `leisureIdsOf`
(pure) → registre `leisureActivityIds` / `isLeisureId` (`utils/leisure.dart`), posé par `AppLogic.refreshLeisure` (lancement, tick
minute, changement de nature) ; VIDE sur le web et dans les tests = rien n'est de la détente. **Jauge des 7 jours** (`weekHours(leisureIds:)`) :
une minute de détente n'est jamais « active » — ordre sommeil > besoins de base > détente > actif ; `WeekHours.leisureMin` /
`prevLeisureMin` / `dayLeisure`, `trackedMin` la compte ; arc rose `kHoursLeisure` entre l'actif et les besoins, ligne « n h de détente »
sur la carte (`week-hours-leisure`), ligne Détente dans la feuille, barres du jour empilées actif + détente, et sans domaine de détente
une aide « crée un domaine… ou donne la nature Détente… » (`week-hours-leisure-hint`). **Jamais une victoire sur la flemme** : chrono,
bloc ou routine d'une activité de détente sont exclus de `flemmeWinsIn` et de l'annonce en direct (`_checkFlemmeChrono`). Montre suisse,
minimums et objectifs ne changent pas (une activité de détente avec un minimum le garde).
**Lot 2 livré (bloc Détente)** : quatrième bloc de temps `timeBlock: "leisure"` (« Détente », 60 min par défaut, catégorie `personal`,
rose `kTimeBlockColors['leisure']`, `ScheduleBlock.isLeisureBlock`) = du temps réservé pour souffler, s'amuser, se reposer. **Il ne pèse
sur rien** (décision : on ne punit pas quelqu'un d'avoir travaillé au lieu de se reposer) : hors `countsForBadges` (Journée parfaite,
tuile, notifications) et hors `capHeld`, jamais une victoire sur la flemme (app et `functions/src/elan.ts`). ▶ sur mobile
(`_launchTimeBlock`) : « Détente · tu fais quoi ? » = `showActivityPicker` sur les activités-temps de détente (toutes les activités, avec
une aide, s'il n'y a aucun domaine de détente), le chrono part dessus ; un bloc qui porte déjà une activité la lance sans demander.
Bouton « Me détendre » sur la carte du bloc et MAINTENANT. Comme tout bloc de temps, il se règle au chrono (60 % du créneau, toutes
activités). Se pose depuis « Nouveau bloc » mobile, Planifier (« + Détente »), POSER DU TEMPS de Cette semaine (`time:leisure`) et le
Mode de « Modifier le bloc » (`block-mode-leisure`) ; s'empile comme un mode. Jamais proposé d'office par Planifier. Serveur (⚠️
`firebase deploy --only functions`, fait par le déploiement au merge) : `schedule_day` accepte `timeBlock:"leisure"`, à poser quand
l'utilisateur demande du temps pour lui, jamais pour remplir un trou. Le web l'affiche comme un bloc libre.
**Feuille « Domaines »** (« Gérer », `_showDomainsSheet` de main.dart ; bug user 2026-11-18 : avec onze domaines, le dernier était hors
écran et rien ne défilait) : la liste des domaines défile dans la feuille (`Flexible` + `ListView`), l'en-tête et « Ajouter » restent
en haut, et la feuille s'arrête sous la barre d'état (`useSafeArea`).
Couleur d'un domaine (`kColorPickerOptions`, `utils/domain_colors.dart`) : + le rose doux de la détente `#F08BC0` (retour user 2026-11-18).
**Compteur redessiné** (2026-11-18, maquette validée « Couleurs de la jauge », retour user : l'orange-marron du « flou », une jauge
plus travaillée, l'aiguille qui ne dit que l'actif, « un peu triste ») : le temps non tracé s'appelle **libre** (« 47 h libres », ligne
« Libre · pas encore investi ») et se dessine en TIRETS menthe `kHoursFree` — des cases à remplir, du temps à convertir en actif.
Sur la carte, sous le grand chiffre, le reste du cadran se lit en texte, dans son ordre et à ses couleurs (retour user 2026-11-18) :
« 2 h de besoins » en jaune (`week-hours-basic`) · « 52 h de sommeil » en bleu (`week-hours-sleep`) · « 5 h de détente » en rose · « 47 h libres »
en menthe (`week-hours-free`), dans un `Wrap` (deux par ligne si la place le permet, une part à zéro n'est pas écrite), puis « n / 168 h tracées ».
Palette plus vive (`week_hours_card.dart` : actif `kHoursActive` avec halo et dégradé vers `kHoursActiveHi`, besoins de base en jaune
`kHoursBasic`, sommeil `kHoursSleep` plus franc, détente inchangée). `_GaugePainter` : une graduation par jour (7 traits de 24 h), un
joint entre les morceaux, et **le socle d'abord** (choix user) : l'ordre du cadran est besoins de base (jaune, ils remplissent le bout arrondi du départ) → sommeil → détente → actif,
l'aiguille effilée au bout du vert compte donc TOUT ce qui est tracé, et l'actif touche le temps libre, dans lequel il grandit ; le
filet intérieur, sous le vert = heures actives des 7 jours d'avant (remplace le trait en pointillés). Le grand chiffre reste les heures
actives. Petites
durées : `spanLabel` (« 30 min » sous une heure, jamais « 0 h » ni « 1 h ») et `gaugeFractions` (un morceau non nul n'est jamais dessiné
sous 3° sur 240 ; le libre absorbe la différence, les totaux restent exacts). Feuille : le chiffre passe sous le compteur, un paragraphe
dit comment le lire (`week-hours-reading`).
**Aiguille et repère** (2026-11-19, maquette validée « Aiguille et repère », demande user) : l'aiguille ne marque plus la fin du vert, elle
SUIT CE QUI TOURNE — elle se pose au bout du morceau en cours (sommeil, détente, actif, besoins de base), ce morceau s'éclaire (le halo
n'est plus toujours sur le vert) et le point du centre prend sa couleur ; sans chrono, elle va au MILIEU des tirets du temps libre (au
bout du vert elle se confondrait avec « actif »). Un TRIANGLE BLANC au-dessus du cadran se pose de la même façon sur ce qui tournait il
y a 7 jours à la même minute : alignés = tu fais pareil. C'est la minute qui sort de la fenêtre, remplacée par celle de maintenant,
d'où la phrase « La détente avance, le vert recule. » (`hoursMoveSentence`). Logique pure `utils/week_hours.dart` : `HoursKind` (free ·
active · leisure · basic · sleep, public, même ordre de force qu'avant), `WeekHours.nowKind` / `nowName` (chrono encore OUVERT, le plus
fort s'il y en a deux) et `pastKind` / `pastName` (chrono qui couvrait maintenant − 168 h), `hoursKindLabel`, `hoursMomentLabel`
(« Détente · Jeux vidéo », le nom n'est pas répété pour « Sommeil »). Carte : deux lignes sous un filet, `HoursMomentLine`
(`week-hours-now` « Maintenant · ● … », `week-hours-past` « Il y a 7 jours · ▼ … »). Feuille : les deux mêmes lignes et la phrase
(`week-hours-sheet-now`, `week-hours-sheet-past`, `week-hours-move`) sous le chiffre, texte de lecture mis à jour. Le total tracé se lit
à la jonction vert / tirets et dans « n / 168 h tracées ». Pas d'étiquette « il y a 7 j » dessinée sur le cadran (les lignes la disent).
**L'aiguille qui redescend** (2026-11-19, maquette validée « Aiguille qui redescend », demande user : « un sentiment de jauge qui
redescend ») : sans chrono, l'aiguille ne va plus au milieu des tirets, elle se pose DANS le vert, là où il s'arrêtera demain à la même
heure si rien n'est fait — `WeekHours.tomorrowActiveMin` = heures actives − `leavingMin` (l'actif des 24 premières heures de la fenêtre),
`tomorrowShare` = sa part du vert ; LE VERT SEUL (choix user : le sommeil et les repas qui sortent ne la font pas reculer, on redormira).
Le bout du vert qui dépasse l'aiguille est hachuré (`_GaugePainter`, rayures sur fond sombre) = ce qui sort d'ici là ; rien ne sort =
aiguille au bout du vert, sans hachures. Elle descend quand l'heure qui approche de la sortie était active il y a 6 jours, reste à plat
sinon. Un chrono qui tourne : inchangé (elle le suit). Le triangle parle pareil (retour user 2026-11-19 : au milieu des tirets, il donnait
l'impression d'avoir travaillé il y a 7 jours) : « rien de tracé » se pose au même endroit que l'aiguille sans chrono (`mark[free]` =
la position de demain si rien), donc aiguille et triangle sont alignés quand on ne fait rien aujourd'hui comme il y a 7 jours. Ligne en plus, sans
chrono seulement, sur la carte et la feuille : « Demain si rien · ↘ 55 h · −12 h 27 » (`HoursTomorrowLine`, `hoursTomorrowLabel`,
`spanExact` ; `week-hours-tomorrow`, `week-hours-sheet-tomorrow` ; ambre `kHoursLoss`, vert « rien ne sort ») ; infobulle de la tuile et
paragraphe de lecture mis à jour ; les tirets du temps libre ne s'éclairent plus.
**L'aiguille suit ce que tu fais** (2026-11-20, maquette validée « Aiguille à fond », variante A, demande user : « où on en sera si on
travaille non-stop pendant 24 heures ») : dès qu'un chrono ACTIF tourne, l'aiguille ne s'arrête plus au bout du vert, elle passe de
l'autre côté, là où le vert arrivera demain à la même heure À FOND — `WeekHours.fullTomorrowActiveMin` = `tomorrowActiveMin` + 24 h
(`kFullDayMin`, choix user : 24 h sans arrêt, un plafond théorique ; changer cette constante suffit pour une « journée pleine »),
`fullGainMin`, `hoursFullLabel` (« 79 h · +11 h 33 »). Ce plafond est dessiné en permanence : une BANDE VERT CLAIR après le vert, fermée
par un trait (`GaugeLayout.fullAt`), pâle sans chrono, allumée pendant un chrono actif ; les tirets du temps libre commencent après
elle ; les hachures (ce qui sort si rien) restent aussi pendant un chrono actif. Sans chrono, sommeil, détente, besoins : comme avant.
Le triangle parle pareil (actif il y a 7 jours = au bout de la bande claire). Géométrie pure `gaugeLayout(h)` → `GaugeLayout {arcs,
activeStart, activeLen, trackedEnd, idleAt, fullAt, marks}` (`utils/week_hours.dart`, `kGaugeStart` / `kGaugeSweep`), lue par le
peintre et par le widget. **Changer de cible prend une minute** (`kNeedleTravel`, demande user « pour avoir un effet ») :
`WeekHoursGauge` est un `StatefulWidget` qui fait glisser l'aiguille vers sa nouvelle place (`easeInOutCubic`) ; le premier dessin est
déjà en place ; une cible qui dérive de moins de 2° (une minute de plus) ne relance pas le trajet ; animations coupées
(`disableAnimations`) = tout de suite en place. Lignes : « Demain à fond · ↗ 79 h · +11 h 33 » sous « Demain si rien », sur la carte et
la feuille (`HoursTomorrowLine(full: true)`, `week-hours-full`, `week-hours-sheet-full`), toutes deux affichées sans chrono ET pendant
un chrono actif (`hoursShowsTomorrow`) ; infobulle de la tuile et paragraphe de lecture mis à jour.
**Une seule aiguille pour toutes les jauges** (2026-11-20, demande user : « fusionner l'animation du widget avec quand on clique
dessus, et pareil dans l'onglet Organisation ») : avant, chaque jauge avait son propre trajet et se dessinait en place à son premier
affichage — la feuille s'ouvrait aiguille déjà arrivée pendant que celle de la tuile glissait encore. `HoursNeedle`
(`week_hours_card.dart`) porte l'aiguille pour TOUTES les jauges (tuile d'Aujourd'hui, feuille, carte d'Organisation) : départ, cible
et début du trajet, daté sur l'heure des images (`currentSystemFrameTimeStamp`) ; `HoursNeedle.aim(cible, still:)` garde la règle
d'avant (dérive < 2° = pas de nouveau trajet, animations coupées = en place) ; la première jauge affichée est en place, plus aucune
jauge à l'écran = tout est oublié. Une jauge qui s'ouvre ou revient à l'écran en cours de route reprend donc l'aiguille là où elle en
est. Le peintre lit `HoursNeedle.angle` au moment de peindre et se redessine par `repaint: HoursNeedle.moves` (plus d'`AnimatedBuilder`
ni de `setState`) ; chaque jauge garde un battement à elle (`Ticker`, coupé quand son onglet est caché) qui ne sert qu'à redessiner
pendant le trajet : rien ne tourne quand aucune jauge n'est visible. Tests : `test/week_hours_needle_test.dart`.
**Aiguille : une minute dans le vert, un tour pour changer de mode** (2026-11-21, demande user) : `kNeedleTravel` revient à UNE minute
et ne sert plus qu'au vert — un chrono ACTIF qui démarre ou s'arrête (sans chrono ↔ actif), l'aiguille monte ou redescend. Tout
changement de MODE vers ou depuis la détente, le sommeil ou un besoin de base (`needleSpins(from, to)`) joue une autre animation,
`kNeedleSpin` (1,8 s) : l'aiguille fait un tour entier dans le sens des aiguilles d'une montre (360° au moins), dépasse le morceau de
7° puis revient s'y poser, pendant qu'un rond à la couleur du mode s'ouvre au centre (`HoursNeedle.ping`). `HoursNeedle.aim(cible,
kind:)` retient le mode en cours (`_kind`) ; un angle en cours de tour est ramené sur le cadran avant un nouveau trajet (`_onDial`).
Animations coupées = en place, comme avant. Tests : `test/week_hours_needle_test.dart`.
**Aujourd'hui allégé** (2026-11-20, demande user : « tout ce qu'il y a au-dessous des tuiles, je ne l'utilise jamais — le projet en
cours, Ta journée, Maintenant ») : flag `kTodayNowEnabled = false` (`lib/gamification_flags.dart`, code gardé, repasser à true pour
tout remettre). Sur mobile, l'onglet Aujourd'hui s'arrête au tableau de bord : plus de tuile PROJETS (`DashboardTiles(projects:
null)`), plus de « Ta journée » / « Ce soir » (`StakeScoreboard`, `EveningLedgerCard`), plus de « Le matin en trois choses »
(`_morningCard`), plus de MAINTENANT (`NowCard`) ni de zone coach (`NowCoachZone`). RESTENT, parce qu'elles n'apparaissent que
lorsqu'il y a quelque chose à faire : Recharge / « Je vais me coucher », session à reprendre (`PendingRunCard`), envie en cours,
bilan de saison, revue du dimanche, proposition de module, routine acquise, et la ligne courte « n séries cassées hier · décider › »
(seule porte de la journée difficile et du minimum). Ce qui passait par MAINTENANT se fait ailleurs : chrono par le bouton flottant,
bloc en cours par la tuile PROGRAMME, Miracle Morning par le rond 🌅 de l'en-tête, modes par la tuile du mode et les ronds. Les
sections de ce fichier qui décrivent MAINTENANT, Ta journée et la tuile Projets décrivent l'état d'avant ; le web n'est pas concerné.
**Tableau de bord tout en haut d'Aujourd'hui** (2026-11-19, essai demandé par l'user : « dès qu'on change de page, on voit tout de
suite où on en est sur la jauge et le réalisé ») : sur mobile, « TON TABLEAU DE BORD » (`_parallelSection`, `today_view.dart`) est posé
juste sous l'en-tête, AVANT les cartes passagères (Recharge, session en cours, envie, bilan de saison, revue, proposition de module),
« Ta journée » / « Ce soir », MAINTENANT et la zone coach — il était sous MAINTENANT depuis le 2026-11-06. Revenir en arrière =
remettre l'appel après `NowCoachZone`.
**La jauge dans Aujourd'hui** (2026-11-19, demande user : « un mini widget avec juste la jauge ») : tuile carrée de 104 px à droite de
PROGRAMME dans TON TABLEAU DE BORD (`DashboardTiles.hoursTile`, mobile ; `WeekHoursTile`, `week_hours_card.dart`, `hours-tile`) — la jauge
seule, sans texte (le détail en infobulle et pour la lecture d'écran), tap = `showWeekHoursSheet`. Module Analyse, pas sur Demain.
`_hoursTile` (`today_view.dart`) ne recompte les 7 jours qu'une fois par minute ou quand un chrono démarre / s'arrête (`_hoursKey`).
La bande de Programme mesure sa largeur (`LayoutBuilder`) : pas d'`IntrinsicHeight` sur cette rangée, la tuile est `Positioned` sur la
hauteur de Programme (104 au moins).
**Les heures actives dans la tuile** (2026-11-21, demande user) : sous l'aiguille, dans l'ouverture du cadran (l'arc s'arrête à 30° sous
l'horizontale, l'aiguille n'y descend jamais), la tuile écrit les heures actives des 7 derniers jours en vert, comme le grand chiffre de
la feuille (`hours-tile-active`, `spanLabel` : « 70 h », « 40 min », taille fixe sans agrandissement du texte).
**Demain en petit dans la tuile** (2026-11-23, demande user : « en un coup d'œil, à peu près où j'en suis ») : sous ce chiffre, en
petit, « ↘70 · ↗94 » = demain si rien (ambre quand quelque chose sort) et demain à fond (`hours-tile-tomorrow`, `hoursRound` = heures
arrondies sans unité), seulement quand la feuille montre aussi ces lignes (`hoursShowsTomorrow` : sans chrono ou chrono actif) ; le
chiffre des heures actives remonte alors de 6 px.
**Il y a 7 jours en haut de la tuile** (2026-11-23, demande user : comparer sans ouvrir la feuille, et donner envie de refaire
pareil) : « ▼ Productivitwo » (`hours-tile-past`, triangle blanc comme le repère du cadran, nom de l'activité à la couleur de sa
nature, sinon la nature, sinon « rien » en gris — `hoursPastShort`) ; la jauge passe à 88 px et descend de 12 px pour lui faire la place.
**Tout compris dans la feuille** (2026-11-23, demande user : voir le total sur les 168 h, pas seulement l'actif) : sous « actives sur 7
jours », la feuille des 7 jours dit « Tout compris : 128 h tracées sur 168 h » (`week-hours-sheet-tracked`, `trackedMin`) puis, en petit et
à leurs couleurs, actives · besoins · sommeil · détente · libres (`_sheetPart`).
**Les rangs sur la jauge** (2026-12-09, maquette validée « Projets, travail et rangs », lot 1 ; inspiré de Productivity Challenge) :
un rang toutes les 4 h ACTIVES sur les 168 dernières heures (`kRankStepMin`), 25 rangs, le sommet à 100 h. Le rang est RECALCULÉ à
partir de la jauge, jamais stocké : il monte quand on travaille, redescend tout seul quand une heure ancienne sort de la fenêtre.
Tout le temps actif compte (le vert, choix user) ; un seul rang. Logique pure `utils/hours_rank.dart` : `rankLevelOf`, `rankOf` →
`HoursRank {level, name, floorMin, nextMin, toNextMin, progress}`, `rankTomorrow`, `rankKeepNeedMin` (ce qu'il faut d'ici demain pour
garder son rang = seuil du rang − `tomorrowActiveMin`), `rankMarks` (crans du cadran), `rankChangeLine`. **Noms** (`rankName`, ton
piquant choisi par l'user) : 0 Encéphalogramme plat · 1-3 Flemmard assumé · récidiviste · en rémission · 4-6 Touriste égaré · curieux ·
assidu · 7-9 Stagiaire perdu · motivé · prometteur · 10-12 Bosseur honnête · appliqué · acharné · 13-15 Pilier fiable · solide ·
indispensable · 16-18 Forgeron occasionnel · déterminé · irrécupérable · 19-21 Machine rodée · bien huilée · de guerre (les deux familles inversées le 2026-12-15, demande user : le Forgeron sous la Machine) · 22-24 Forcené
en herbe · décoré · légendaire · 25 Udarnik. **Noms cachés** (demande user) : un nom ne se découvre qu'en atteignant son rang ;
`data/meta.hoursRankTop` = le plus haut rang atteint (`AppLogic.hoursRankTop` / `noteHoursRank`, flux meta de main.dart au plus grand
des deux, dans `kBackupMetaKeys`), tout ce qui est en dessous est connu (`rankUnlocked`, `rankLabel` « Rang 16 », `rankNextLine`
« pour découvrir le rang 16 ») ; le premier passage pose le rang du moment sans rien annoncer. **Figé pendant Le minimum**
(`hoursRankNow`, `lib/hours_rank_now.dart` → `HoursRankNow {rank, real, frozen, top}`) : le rang affiché est celui du début de la période
(jauge recalculée à cette date), ni promotion ni rétrogradation ; il reprend avec les heures réelles à la fin. Une veille de domaine ou
le gel d'une activité ne figent PAS le rang (ils ne concernent qu'une partie du temps). **Écrans** : cadran (`_GaugePainter`) = un cran par
rang passé dans le vert (jauges ≥ 100 px) et le seuil du rang suivant en trait doré `kRankGold` ; tuile d'Aujourd'hui = pastille dorée
avec le numéro dans le coin bas droit (`hours-tile-rank`, bleue quand figé) ; carte d'Organisation = ligne « Rang 15 · Pilier
indispensable » (`week-hours-rank`) ; feuille des 7 jours = `HoursRankBlock` (`widgets/hours_rank_sheet.dart`, `hours-rank-block` : RANG
k SUR 25, nom, barre jusqu'au suivant, « Demain si rien · ↘ 55 h · Pilier fiable », « Pour garder ton rang · 4 h 50 d'ici demain ») ;
tap = l'échelle `showHoursRankSheet` (25 → 0, `rank-row-<n>`, noms pas atteints « ? ? ? » + cadenas, le sien en doré, cadre ambre
« demain si rien », ⓘ `kRuleHoursRank`) ; tap sur le rang 25 = la carte du sommet `showSummitCard` (carte rouge et or : nom et
description du « travailleur de choc » une fois atteint, sinon « ? ? ? » ; LA DISTINCTION : 100 h actives en 7 jours, 14 h 20 par
jour, ton record = `bestActiveWindow` (`utils/week_hours.dart`, meilleure fenêtre de 168 h sur 370 jours, recalculée), obtenu ou pas).
**Annonces** (`_noteRank` de `today_view.dart`, à chaque calcul de la tuile) : « Promu : Forgeron occasionnel · nouveau rang découvert » /
« Rétrogradé : Pilier solide · 57 h actives sur 7 jours », une fois par changement face au dernier rang VU sur l'appareil
(`HoursRankStore`, `lib/hours_rank_store.dart`, SharedPreferences `hours_rank_seen`) ; le sommet découvert ouvre sa carte. Module Analyse,
mobile seulement.
**Le rang jour par jour** (2026-12-16, demande user : « voir sur la semaine la progression des niveaux jour par jour ») : en tête
de l'échelle des rangs (`showHoursRankSheet`, au-dessus de TOUS LES RANGS), `RankWeekStrip` (`widgets/hours_rank_sheet.dart`,
`rank-week`) = TA SEMAINE : une colonne par jour VÉCU, les six derniers jours puis « auj. » (`rank-day-<i>`), le numéro du rang
(`rank-day-level-<i>`) au-dessus d'une barre à sa hauteur (échelle entre le plus bas et le plus haut rang de la semaine), ▲ / ▼ quand
le rang a changé depuis la veille (`rank-day-move-<i>`), aujourd'hui en doré, un jour figé (Le minimum) en bleu ; à droite du titre
« +2 rangs depuis jeudi » · « −1 rang depuis jeudi » · « même rang que jeudi » (`rank-week-line`) ; toucher un jour = son détail
dessous (`rank-day-line` : « mar. 15 déc. · Forgeron occasionnel · 65 h 20 actives », « rang 16 » si le nom n'est pas découvert,
« · figé ❄ »), aujourd'hui par défaut. Le rang d'un jour passé = celui de la FIN de sa journée vécue (les heures actives des 168 h
qui finissent à la bascule suivante, `dayStartMin`), aujourd'hui = le rang du moment. Rien de stocké : recalculé des chronos, en une
passe (`activeMinAt`, `utils/week_hours.dart` : les heures actives de la fenêtre qui finit à chaque instant demandé). Logique pure
`utils/hours_rank.dart` : `RankDay {day, activeMin, today, frozen, level}`, `livedDayOf`, `livedDayEnd`, `rankWeek`, `rankDayShort`,
`rankWeekLine`, `rankDayLine` ; état de l'app `rankWeekNow` (`lib/hours_rank_now.dart` : un jour passé au minimum porte le rang figé
de sa période, comme l'app l'affichait). Mobile seulement. Tests : `test/hours_rank_test.dart`, `test/ui/hours_rank_sheet_test.dart`.
**Le rang en tuile sous Objectifs** (2026-12-11, demande user : voir son rang et retrouver tous les rangs sans ouvrir la jauge
des 72 h) : dans TON TABLEAU DE BORD mobile, la colonne à droite de Badges est coupée en deux — Objectifs en haut, le rang dessous
(`DashboardTiles.rankTile`, placé juste après Objectifs par `_smallRows` ; `HoursRankTile`, `widgets/hours_rank_sheet.dart`,
`rank-tile`) : « RANG 18 SUR 25 » en doré (❄ quand figé), le nom, la barre jusqu'au rang suivant, « encore 3 h 49 » · « rang 19 », puis
ce qu'il faut pour le garder (« 41 min pour le garder » en ambre, « rang gardé demain » en vert, « figé pendant Le minimum ») ; tap =
l'échelle de tous les rangs (`showHoursRankSheet`), directement. Mêmes heures que la tuile de la jauge (`_hoursNow`,
`today_view.dart`), même condition (module Analyse, pas sur Demain). Quand la tuile Actions existe, elle n'a plus de place à droite :
elle passe en pleine largeur dessous. Sans Badges, le rang se met à côté d'Objectifs.
**Le bloc de la nuit hors du compte du jour** (2026-12-12, retour user : le Sommeil ne se règle que le lendemain au réveil, il
laissait toujours « un bloc à faire ») : la tuile PROGRAMME (`programTile(…, activities:)`, `utils/dashboard_tiles.dart`) et
l'en-tête d'Aujourd'hui (`_header`, « 2 / 2 blocs ») ne comptent plus le bloc Sommeil — ni dans « n blocs · k faits », ni dans la
bande, ni dans « en cours / prochain », ni dans les heures restantes. Reconnu par son titre ou son activité (`isSleepBlock`,
`utils/recharge.dart` ; une sieste reste un bloc comme un autre). En-tête sans rien de restant : « 2 / 2 blocs · tout est fait ».
Le bloc reste dans la feuille Programme, où il se règle au chrono le lendemain. Mobile seulement.
**Mes projets | Mon travail** (2026-12-09, même maquette, lot 2 ; retour user : les projets perso passaient toujours derrière la prépa
**Séances : cette semaine et la suivante** (2026-12-09, demande user : 30 séances à préparer d'un coup, ça décourage) : « Mon
travail » ne liste plus que les séances pas encore faites du LUNDI de cette semaine au DIMANCHE de la semaine prochaine
(`workWindow(today)` → `(from, to)`, `utils/work_split.dart` ; la fenêtre avance chaque lundi), au lieu de tous les retards + 14 jours
glissants. `workSessions` = la fenêtre (une séance de cette semaine déjà passée y reste, « en retard ») ; `pastWorkSessions` = les
séances d'avant ce lundi restées ouvertes, plus récentes d'abord — hors de la liste et du compte « à préparer », rappelées d'une ligne
« n séances passées à clôturer » qui se déplie (`work-past`, `WorkSessionsSection(past:, until:)`, devenue `StatefulWidget`). Sous le
titre : « Cette semaine et la suivante · jusqu'au dim. 20 déc. » (`work-window`). Même règle côté Claude : la description de
`add_intervention` (`functions/src/tools.ts`) dit de ne créer que les séances de la fenêtre, jamais toute une période d'avance, et
d'ajouter chaque lundi celles de la semaine qui entre (déployé au merge).
des cours) : l'onglet Projets mobile (`goals_view.dart`) porte une bascule en tête (`ProjectSideSwitch`,
`widgets/work_sessions_section.dart`, `projects-side-own` / `projects-side-work`, côté gardé sur l'appareil `projects_side`) —
**Mes projets** = ce qui a un but et une fin, **Mon travail** = ce qui revient de séance en séance. Rien ne change dans les
projets : seul l'affichage se sépare. Logique pure `utils/work_split.dart` : `sideOf` / `sidesOf` (en une passe) — le choix fait à la
main pour le projet, sinon pour son dossier, sinon deviné : du TRAVAIL dès que le projet, ou un projet du même dossier, porte une
vraie séance (`hasSessions` : séance native, ou jalon accompagné de sa préparation ou de sa clôture ; un simple jalon de plan n'en
fait pas du travail). Choix à la main = `data/meta.projectSides {<id>: own|work}` (`AppLogic.projectSides` / `setProjectSide`, champ
remplacé en entier, flux meta de main.dart, dans `kBackupMetaKeys`), posé depuis la fiche projet (appui long sur une ligne) : « Rangé
dans « Mon travail » · Mettre dans Mes projets » (`project-side-switch`). La bascule n'existe que s'il y a du travail à séparer
(`_split`) : sans projet à séances, l'onglet reste entier. Chaque côté filtre tout l'onglet (`_onSide` dans `_passes`) : POUR
AUJOURD'HUI (les actions sans projet restent côté Mes projets), la liste des projets et son projet du moment, À venir · En pause ·
Terminés · En veille, SANS PROJET (Mes projets seulement), et les deux Deep work (`showOffensiveScreen(onlyProjectIds:, withLoose:)` :
« Pour aujourd'hui » et « du plus pressant » ne prennent que les projets du côté affiché). **Mon travail** ajoute en tête
`WorkSessionsSection` : SÉANCES · n · « k à préparer » — les séances pas encore faites des 14 jours (`workSessions` → `WorkSession
{session, client, daysTo, prepared, prepLabel, whenLabel, taskToOpen}`, en retard d'abord, puis date et heure), rangées par client
(`sessionsByClient` : le dossier, sinon le projet), une ligne par séance (jour, heure, titre, « demain » · « dans 5 j » · « en
retard », « prête » · « à imprimer » · « 1 / 3 préparé ») ; la première pas prête est cerclée et le bouton « Préparer · … »
(`work-prepare-next`, `nextToPrepare`) ouvre sa préparation dans le projet déplié ; tap sur une séance = sa préparation tant qu'elle
n'est pas finie, sinon la séance. Puis AU FIL DE L'EAU (`flowWork` : la prochaine action hors tâches de séance de chaque projet de
travail), puis PROJETS DU TRAVAIL (les lignes habituelles). Pas encore : le web (tableau Projets), la tuile Projets d'Aujourd'hui.

## Modules (2026-11-16, inventaire validé « cœur, modules, à couper » + maquette « Modules et parcours », 6 lots)

Un coaché commence par le CŒUR (Aujourd'hui, projets, routines, objectifs, coach, filets) et allume des modules au fur et à mesure ;
l'app lui en proposera un quand il est prêt (parcours, lot 3) ; « Repartir comme un débutant » (lot 4) remet le cœur seul sans rien
perdre. **Lot 1 livré (interrupteurs, rien n'est encore masqué)** : logique pure `utils/modules.dart` — `AppModule` (modes · planning ·
game · seasons · sleep · sport · kitchen · finances · freedom · analysis · trainer · assistant), `kModules` / `ModuleInfo` (clé, nom,
contenu, `proposedWhen`, `private` pour Liberté), `ModuleSettings` (`on` null = tout allumé), `parseModules`, `withModule`. Stockage
`data/meta.modules {v: 1, on: [clés]}` ; ABSENT = compte d'avant les modules, tout allumé (un écrit remplace par la liste explicite,
jamais de clé `all` : `setMetaFields` fusionne). `AppLogic.modules` / `moduleOn` / `setModule`, flux meta de main.dart, dans
`kBackupMetaKeys`. Écran `widgets/modules_sheet.dart` (`showModulesSheet`, Paramètres « Mes modules ») : le cœur, ALLUMÉS, À DÉCOUVRIR
avec « proposé … », un interrupteur par module. **Lot 2 livré (branchement)** : Aujourd'hui (`today_view.dart`, `_on`) — Modes d'action
= ronds Guérilla · Sniper · Offensive, tuile du mode, mode du moment de MAINTENANT ; Planification = rond 🧭, cartes Revue du dimanche,
tuile Recul ; Jeu et badges = enjeux (tableau Ta journée, se perd ce soir de MAINTENANT, tuile Badges ; sans lui la feuille ouverte par
« n séries cassées hier » ne montre que `LostYesterdaySection`, titre « Hier ») ; Saisons = carte bilan ; Sommeil = carte Recharge et
« Je vais me coucher » ; Liberté = envie en cours. Barre du haut (main.dart) : barres de sommeil, ronds Sport et Repas ; menu ⋯ :
Propositions et Orion suivent Assistant. Organisation (`life_view.dart`) : compteur des 168 h (Analyse), bandeau de saison, section
Liberté ; une nature à feuille (Nuit, Séances, Repas, Finances) dont le module est éteint redevient une tuile de domaine
(`_kSheetModules` → `_fallbackNature`). **Nouveau compte = le cœur seul** : au premier flux meta, sans `modules` et avec un meta
presque vide (≤ 2 champs), `modules {on: []}` est écrit. Pas encore branchés : Formateur (séances), le web. **Lot 3 livré (le parcours)** : logique pure
`utils/module_journey.dart` — `ModuleJourney` (`since`, `pending`, `lastProposed`, `declined {clé: never | later:YYYY-MM-DD}`, rangés
dans `data/meta.modules` à côté de `on`), `JourneyFacts` / `journeyFactsOf` (comptés depuis `since` : jours d'usage, jours avec chrono
sur 7, jours en Flemme sur 7, jours à 70 % des routines quotidiennes sur 14, objectif engagé depuis 14 j, nuits et séances
chronométrées, routine Repas tenue 7 j, domaine ou objectif d'argent), `moduleSignal` (seuil, « pourquoi maintenant », phrase ;
Liberté, Formateur, Assistant jamais proposés), `nextProposal` (la proposition en attente reste jusqu'à sa réponse ; sinon une tous
les `kProposalGapDays` (7) j, jamais quand bloqué = Le minimum, remontée, lendemain de journée difficile ; « Plus tard » = 30 j).
`AppLogic.journey` / `proposeModule` / `declineModule` ; `setModule(on)` efface la proposition en attente. Carte « Nouveau pour toi »
(`widgets/module_proposal_card.dart`, `ModuleProposalCard`, en tête d'Aujourd'hui via `_moduleProposal`) : phrase, pourquoi
maintenant, ce que le module apporte, Essayer · Plus tard · Pas pour moi ; Essayer = SnackBar « … allumé · tu le trouves dans … »
(`kModuleWhere`). Rien ne s'affiche tant que tout est allumé. **Lot 4 livré (repartir comme un débutant)** : « Repartir comme un débutant »
en bas de Mes modules → `showRestartSheet` (tu gardes tout · mis de côté, pas effacé · ce qui repart à zéro, « Repartir du premier
jour ») → `AppLogic.restartAsBeginner` : `beginnerModules` (cœur seul, `since` = aujourd'hui, `before` = les modules allumés avant) ;
le champ `modules` est REMPLACÉ en entier (`FirestoreSync.replaceMetaField`, sinon la fusion garderait refus et proposition). Le
parcours se recompte depuis ce jour. « Retrouver mon app complète » (même écran, tant que `before` existe) → `restoreFullApp`
(`restoredModules`). Rien n'est effacé : les données des modules éteints reviennent avec eux. **Lot 5 livré (le coach propose)** (⚠️ `firebase deploy --only
functions`) : logique pure `functions/src/modules_coach.ts` (`coachModuleView` : allumés / proposables / en attente, JAMAIS Liberté ;
`planCoachProposal` : refuse privé, déjà allumé, inconnu → `pending`, `pendingBy:"coach"`, `pendingCoach`, `lastProposed`) ; le
dashboard de `coachApi` porte `modules`, action `proposeModule {id, module}` (consentement requis). Console web : SES MODULES (puces,
« Proposé, en attente de sa réponse », « + Proposer un module »). App : `ModuleJourney.pendingCoach`, la carte dit « PROPOSÉ PAR
MARIE » (une proposition du coach passe avant celle de l'app, même bloquée) ; accepter / refuser efface `pendingBy`.

## Objectifs et Domaines : une liste, une fiche (2026-10-30, maquette « Objectifs et Domaines »)

Onglet **Objectifs** (`objectives_home_view.dart`) : titre, deux tuiles (`SeasonTile` : saison en cours / bilan / ouvrir, tap =
carte de saison en feuille ; Badges : acquis / total, tap = `showBadgeGallerySheet`), puis `ObjectivesCard` (coups, veille,
objectifs, archivés) — **tap sur une ligne = fiche de l'objectif** (`showObjectiveTrajectorySheet`), appui long = édition ; plus de
bloc déplié sur place. Retirés : intention du jour, prochain bloc, carte des engagements 7 j (`WeekDashboardCard`), entrée vers
l'ancien Accueil. Onglet **Domaines** (ex-Stats, `week_stats_view.dart`) : titre + « Gérer », MA SEMAINE en une ligne (`_weekLine` :
k / n au rythme, semaines tenues, élan, sept jours ; tap = fiche Ma semaine, qui porte désormais la bande des semaines tenues et
« Mode du jour »), puis les domaines (tap = page du domaine), chacun avec la rangée de ses jours sous la barre (`_dayBars`, `StatusRow.below`, échelle propre au domaine). **Aujourd'hui** : le bouton rond « Chrono libre » (doublon du FAB)
est remplacé par **Badges** → `showBadgeGallerySheet` (tous les badges en feuille, 94 %). **Depuis le 2026-10-30 (retour user)**, les deux ronds en haut à droite d'Aujourd'hui sont les **lanceurs Guérilla (⚡) et Offensive (↗)** (`_launcherBtn`, `today_view.dart` : couleur du mode, point = session à reprendre, tap = reprise) ; les badges restent sur la tuile BADGES (« Tous les badges ») et l'onglet Objectifs, ORION dans le menu ⋯. Le compteur « 9 / 72 » de la tuile BADGES est une pastille à part qui ouvre la galerie complète (`DashboardTiles.onBadgesGallery`, mobile).
**Fiche « Objectifs aujourd'hui »** (maquette validée 2026-10-30, tuile OBJECTIFS d'Aujourd'hui → `ObjectivesDayView`, logique pure
`utils/objectives_today.dart`, `buildObjectivesToday`) : trois étages — le chiffre du jour (k / n choses faites : temps du jour, routines,
blocs, relevés ; barre avec le repère de l'heure, « n en retard »), OÙ J'EN SUIS (une ligne par objectif : % du rythme ou « ✓ tenu
aujourd'hui », barre, « reste aujourd'hui : … » ; tap = fiche trajectoire), À FAIRE (UNE liste de gestes classés — objectif le plus en
retard d'abord, relevé > bloc > temps > routine, prochaines actions en fin et hors compte ; le premier en avant ; un bouton par geste
Chrono · +1 · Noter · Lancer · Ouvrir ; l'objectif servi en étiquette ; un geste commun à deux objectifs = une ligne), puis « Enchaîner
les n » et « ✓ Fait aujourd'hui · n » repliable. Retirés : carte OBJECTIF DU MOMENT, Badges visés, paragraphe (→ ⓘ `kRuleObjectivesToday`).
**Moyens d'un objectif par domaine** (2026-10-30) : à l'étape Moyens de l'édition d'objectif (`objective_edit_sheet.dart`, `_byDomain`), activités et routines sont rangées par domaine (`groupActivitiesByDomain`, domaine de l'objectif en tête, pastille de couleur, « n choisies »).
**Bouton « + » d'Aujourd'hui = action visée aujourd'hui** (2026-10-30) : dans l'onglet Aujourd'hui, le FAB « créer » ouvre
`showNewFocusedAction` (feuille « ☀ À faire aujourd'hui » : titre, « Pour » pré-rempli = chrono en cours sinon dernière activité
chronométrée, puces des 3 projets du moment `rankProjectMoments`, « Ailleurs… » = activité / projet ; créée avec `focusDate` =
aujourd'hui) ; lien « Plutôt un projet ou une action sans jour » = `showCreateActionOrProjectSheet`, qui reste le FAB des autres onglets. Clavier ouvert (2026-10-31, bug) : le haut de la feuille défile, le bouton « Viser aujourd'hui » reste collé au-dessus du clavier.
**Fiches préchargées** (2026-10-30, `utils/fiche_cache.dart`, `FicheCache`) : objectifs et déroulés relus en arrière-plan ; `showDomainPage` attend les objectifs (cache, sinon lecture bornée à 700 ms) avant de s'ouvrir et précharge les déroulés de ses activités ; la page domaine et la fiche d'activité partent du cache et ne se redessinent que si la relecture diffère (`sameObjectives`, `sameTemplates`). Domaines et Objectifs remplissent le cache.
**Page domaine = le domaine vu par toute l'app** (maquette validée 2026-10-30, `domain_page.dart`) : en-tête = nom + chip, intention
en italique, puces minimum vital · fait / total, ⚙ = intention et minimum (Orion) · veille · nom / couleur (`onManageDomains`) ; puis
**CETTE SEMAINE** (grammaire des feuilles, 2026-11-01, `_weekBlock`) : `ExpectedBar` fait / attendu, une barre par jour de la fenêtre
(`dailyMinutesByDomain`, jour courant cerclé) et UN bouton plein à la couleur du domaine = l'activité la plus en retard (« Kingdom ·
reste 25 min », `_start`, absent si un chrono du domaine tourne) ; puis
OBJECTIFS (actifs du domaine, « n % du rythme », tap = fiche trajectoire) · ROUTINES (à faire puis atteintes) · ACTIVITÉS (chip au
rythme / à rattraper, EN PAUSE repliée) · PROJETS (vivants du domaine, hors dossiers ; tap = projet déplié, appui long = fiche). Plus de
segment Temps / Routines ni d'en-tête chiffré. **Fiche Ma semaine = le contrat seul** : engagements à ce jour + semaines tenues ; la
répartition, les jauges, le temps 12 semaines, le temps du jour et les retards sont retirés (`weekDetails` supprimé).

## ⚠️ Méta-collection coupée (2026-11-07, audit de la gamification, décision user)

Règle retenue : un élément de jeu reste s'il rend visible un fait réel et aide à décider maintenant ; il part s'il récompense
le fait de jouer. Flag `kCollectionMetaEnabled = false` (`lib/gamification_flags.dart`, même principe que les deux autres :
code et données intacts, repasser à true pour tout réactiver). Coupés : points et badges de collection (Collectionneur, Écrin
d'or, Légende, Famille au complet — étagère MES BADGES, en-tête « n pts · Prochain badge »), compteurs au long cours
(`longHaulBadges` plus ajoutés au deck, piles de compteurs, `gainsFor` sans compteurs, « +1 bonus » de `routinePlusLabel`),
récolte du matin / Ouvre ta collection / retournement des cartes / Un badge tombe (`CardRevealPrompt` plus en tête
d'Aujourd'hui), cartes à aller chercher et Sniper ciblé (`_questsSection`), Chasseur de cartes (plus dans le deck), « Elle compte
pour » et « Partager la carte » dans la fiche d'une carte. La tuile Collection devient **BADGES** (séries à sauver, paliers de
ce soir, sans points ni cadre visé) ; l'album s'appelle « Badges » et garde les cartes par famille (« k / n » à la place de
l'écusson de famille) et la pile des séries de routine. Les sections ci-dessous décrivent l'état AVANT la coupe.
**Braises coupées** (lot 2 de l'audit, même jour) : flag `kEmbersEnabled = false` — plus de réserve à forger (journée parfaite,
semaine tenue) ni de série à rallumer dans l'interface : carte Perdu hier sans « Garder une série » (les rallumages en attente
restent annulables ; la journée difficile s'offre dès UNE série cassée), plus de 🔥 k / 3 sur la tuile Journée parfaite, plus de
BRAISES dans sa feuille ni dans « Badges en jeu », bilan du soir « Journée parfaite · tout est tenu », textes et règles sans
braise. Le registre (`emberLedger`) est toujours rejoué : les jours déjà comblés le restent, aucune série ne casse après coup.
Restent comme filets : journée difficile, Le minimum, gel, veille.
**Braises : code retiré** (2026-11-16, décision user « on simplifie ») : plus de flag `kEmbersEnabled`, ni de rallumage
(`rekindle`, `withRekindle`, `showRekindleSheet`), ni de réserve à l'écran (`EmberDots`, `EmberLedgerPanel`, `LostSeriesRow`,
`kRuleEmbers`), ni de `perfectDayTile(…, ledger)` / `buildEveningLedger(emberStock:)`, ni d'`embers` dans l'instantané coach et le widget
iOS. On garde seulement `utils/embers.dart` (`emberLedger` rejoue les rallumages déjà enregistrés dans `data/meta.emberSpends`, pour que
leurs jours comblés tiennent toujours les séries ; `perfectYmds` sert à la Revue et au Sommeil ; `lostYesterday` alimente la carte Perdu
hier) et `LostYesterdaySection` (`embers_view.dart`) = journée difficile + Le minimum seulement. Le serveur lit encore `embers` s'il est
là (rien à déployer).
**Sniper allégé** (lot 3, même jour, À L'ESSAI — le user pense que régler le tir fait l'intérêt du Sniper, il teste puis on
décide) : flag `kSniperTuningEnabled = false` — le viseur devient une simple liste « CE QUI TOMBE » (tap = écarter / remettre),
sans réglage − / + ni mini-tirs (`_stepper`), sans ordre à la main (`ReorderableListView`, « Ordre conseillé »), sans les chiffres
précision · enjeux tombés · décision au bilan ; ⓘ `kRuleSniper` sans la carte « Ajuster le tir ». Le calcul du temps exact, les
tirs, la pause et le badge restent. Revenir = repasser le flag à true (et remettre la carte de la règle). **Fin de l'essai** (2026-11-09, retour user : pouvoir ajuster le nombre de pompes ou le temps) : `kSniperTuningEnabled = true`, la carte « Ajuster le tir » est remise dans `kRuleSniper` ; le Sniper repasse aussi dans sa palette bleu ciel (`kSniperAccent` `0xFF7FD3FF`, fond `_bg` bleu nuit), comme l'Offensive.
**Sniper : rien n'enchaîne tout seul, le temps en plus est tracé** (2026-11-07, retour user) : au bout du minuteur, l'alarme sonne
mais la cible ne tombe plus d'elle-même — le chrono CONTINUE, l'anneau passe au vert avec « +05:12 · en plus · le chrono continue »
(`_overSec` ; « +5 min » se cache) ; le bouton dit « Suivant › » (`_touch`, aussi « Fait plus tôt · suivant » avant la fin) et passe
DIRECTEMENT au tir suivant (`_finishShot` → `_enter`, plus de compte à rebours de 2 min entre deux tirs ni d'écran TOUCHÉ ; SnackBar
« Touché · Lecture · 30 min (+5 min tracées) »). Le temps tiré compte le dépassement (`_firedNowMin` sur l'heure de fin, pause
comprise en négatif ; au-delà du temps visé seule une minute ENTIÈRE compte, `firedMinutes` : 5 min 30 pour 5 visées = « pile », 2026-12-30 ;
une pause ne compte pas) ; la session de chrono s'arrête au « Suivant ». ⓘ `kRuleSniper` carte « Toi qui passes ».

## Badges en cartes (2026-11-01, maquette validée « Badges en cartes »)

Retour user : sur l'écusson, le dessin ne se voit pas ; un badge devient une carte à collectionner, rien ne change dans le calcul.
**Lot 1 livré (carte, rareté, album)** : logique pure `utils/badge_cards.dart` — `rarityOf` (badge simple obtenu = or ; à paliers,
bronze → argent → or répartis, le dernier palier toujours légendaire : 5 paliers = bronze, bronze, argent, or, légendaire),
`rarityLadder`, `faceOf` (gagnée · commencée = grisée + jauge · jamais commencée = de dos), `cardHint` (le premier palier en clair),
`cardFooter`, `cardAlbum` (cartes gagnées / total hors séries de routine, compte par rareté), `albumOrder` ; widget
`widgets/badge_card.dart` (`BadgeCardView` 5 / 7 : cadre de la rareté — légendaire irisé qui brille —, symbole du gabarit en grand
via `BadgePainter.paintSymbol` sur le fond de sa famille `familyArtColor` / `familyInkColor`, nom en petit sur deux lignes (en entier), points des paliers, jauge ambre
« ce soir ? », dos rayé « ? » + indice, pastille NOUVEAU). Galerie (`badge_gallery_screen.dart`) : en-tête album « k / n cartes ·
x or · paliers » + barre, puis deux rangées défilantes de mini cartes nommées (`_cardStrips`, 2026-11-03, retour user : « c'est quoi les 7, c'est quoi les 30 ? ») : TES n CARTES · À GAGNER · m (les plus avancées d'abord, `albumOrder`), tap = fiche, trois cartes par rangée par famille (`albumOrder`) ; EN JEU AUJOURD'HUI et À PORTÉE tiennent dans UN bouton compact (`_inPlayButton` : mini cartes, « n à tenir · il manque k choses · m à portée ») qui ouvre leur feuille (mini cartes) ; ce bouton est AUSSI juste au-dessus de « À aller chercher », sous l'en-tête de l'album (2026-11-04, retour user : la tuile Collection annonce « n séries à sauver », on y accède dès l'ouverture ; `_inPlayButton(atTop: true)`, clé `in-play-top`) ; **en direct** (2026-11-04, bug user : une routine validée depuis la fiche d'une carte n'apparaissait qu'après relance) : l'album écoute `AppLogic` (`_onLogic`), la feuille « En jeu aujourd'hui » relit `todayFacts()` à chaque `onChange` (`ListenableBuilder` sur `AppLogic.listenable`, adaptateur `Listenable` des écouteurs d'AppLogic, qui n'est pas un ChangeNotifier), et `showBadgeSheet` l'utilise aussi ; la section EN CHASSE de l'album est retirée (2026-11-01, retour user ; les chasses vivent dans la Saison) ; fiche d'un badge : la carte en tête et « les paliers
= les cadres » (`_CardLadder` : jamais de « … », paliers courts `_shortTier` 1k / 2,5k / 10k et texte réduit pour tenir dans la case, 2026-11-02). `BadgeView` (écusson) reste pour les petites tailles (lignes, tuiles).
**Lot 2 livré (une carte tombe)** : `newCards(deck, seen)` / `seenOf` / `newCardLine` (« Nouvelle carte » · « Passe en argent » ·
« Palier 7 j ») ; paliers vus par badge sur l'appareil (`lib/card_seen_store.dart`, `CardSeenStore`, SharedPreferences
`badge_cards_seen` ; premier passage = tout ce qui est gagné compte vu, pas d'avalanche). `widgets/card_reveal.dart` :
`CardRevealPrompt` en tête d'Aujourd'hui (sous `PendingRunCard`, « n cartes à retourner », rouverte d'elle-même une fois par
lancement) → `showCardReveal` / `CardRevealScreen` (une carte à la fois, de dos, « Retourner » ou tap = rotation 3D + halo de la
rareté, « Carte or · Sniper », prochain palier, Carte suivante / Fermer · Voir l'album ; tout ce qui a été montré passe vu).
Pastille NOUVEAU dans l'album tant qu'une carte n'est pas retournée. Remplace `UnlockSignalCard` (plus affichée).
**Lot 3 livré (tuile, ce soir, partage)** : tuile BADGES = « k / n cartes » + éventail des trois plus belles cartes (`bestCards`,
`DashTile.fan`, `CardFan`) — **devenue COLLECTION le 2026-11-01** (retour user : elle ne visait qu'une routine, titre coupé, petit lien peu engageant) : l'éventail en grand en tête (`CardFan(width: 44)`), « n cartes ce soir » (paliers de ce soir) sinon « n séries à sauver » sinon « k cartes », sous-ligne « Lecture 10 fois, Pompes 7 j +2 · jusqu'à or · séries à sauver · n pts · Collectionneur III 42 / 50 » (les cartes de ce soir NOMMÉES depuis le 2026-11-03, retour user : « 4 cartes ce soir, lesquelles ? » — `tonightCardNames`) ; les séries à sauver aussi (« 2 séries à sauver » → « Lecture 12 j, Ranger 4 j · … », `losingSeriesNames`), et sans enjeu ce soir les cartes de l'éventail (« 7 cartes » → « Sniper or, Lecture argent, Métronome bronze +4 · … »), toute la tuile ouvre l'album en feuille glissante (mobile, `showBadgeGallerySheet` : `DraggableScrollableSheet`, `BadgeGalleryScreen(sheetScroll:)`, tirer vers le bas = fermer, 2026-11-02 ; plus de pastille ni de feuille « Badges en jeu », retirée d'Aujourd'hui mobile) ; la carte que donnerait un palier de ce soir (`tonightRarity`) → sous-ligne « carte bronze ce soir » ;
« Badges en jeu » : section CARTE CE SOIR (`BadgesInPlay.tierCards`, mini carte + « carte argent ») et mini cartes des PROCHES ;
fiche d'un badge gagné : « Partager la carte » (PNG de la carte, `RepaintBoundary` → `shareImage`, `utils/image_share.dart` :
feuille de partage sur mobile, téléchargement sur le web). **Les 3 lots sont livrés.**

## Badges de collection (2026-11-01, maquettes validées « Badges de collection » + « Badges en écusson »)

Les cartes se récoltent, les badges se méritent. Chaque carte rapporte des points selon son cadre (`cardPoints` : bronze 1 · argent
2 · or 3 · légendaire 5 ; une carte qui monte de cadre rapporte la différence ; séries de routine comprises). **Lot 1 livré** : logique
pure `utils/collection_badges.dart` — `collectionPoints`, `collectionBadges(deck)` → `CollectionBadge` (Collectionneur
`kCollectorTiers` 10 · 25 · 50 · 80 · 120 pts, symbole `cards` ; Écrin d'or `kGoldCaseTiers` 5 · 15 · 30 cartes or ou mieux, `chest` ;
Légende `kLegendTiers` 1 · 3 · 10 légendaires, `crown` ; une « Famille au complet » par famille hors séries de routine, `crest`, nom
de la famille sur le ruban : toutes gagnées = argent, toutes en or = or, `missing` = cartes qui manquent ou pas encore en or) ;
métal = le palier comme une carte (`rarityOf`), `palier`, `figure`, `nextLine`, `shelfOrder`, `nextCollectionBadge`, `roman`. Rien
de stocké. Dessin : l'écusson d'origine (`BadgePainter`) avec `metal: BadgeMetal` (bronze · argent · or · légendaire : dégradé,
liseré, encre, ruban) et quatre symboles (`cards`, `crest`, `chest`, `crown`) ; texte du ruban dès 64 px pour un écusson de métal.
Widgets `widgets/collection_badge_view.dart` : `CollectionShield`, `CollectionPlaque` (l'écusson monté sur sa plaque gravée : fond
sombre teinté du métal, liseré et vis, nom · palier · chiffre ; pas encore = silhouette + jauge), `showCollectionBadgeSheet` (écusson
150, jauge, ce qu'il manque, LES CARTES du badge en grille depuis le 2026-11-01 — `cardsOfCollection` : famille = toutes ses cartes, Collectionneur = les gagnées, Écrin d'or = or et mieux, Légende = légendaires ; tap = fiche de la carte —, la règle ; feuille glissante `DraggableScrollableSheet`, sinon elle ne se fermait plus avec beaucoup de cartes). Album : « n pts » et « Prochain badge : … » dans l'en-tête, étagère MES BADGES (deux plaques
par rangée) avant les familles de cartes. **Lot 2 livré** : au retournement, chaque carte dit ce qu'elle rapporte (« +1 pt · bronze →
argent ») et où en est Collectionneur après elle (`showCardReveal(points:)`) ; paliers vus des badges de collection sur l'appareil
(`CardSeenStore.pendingCollection` / `markCollectionSeen`, SharedPreferences `collection_badges_seen`, premier passage = vus) ; après
les cartes, écran « Un badge tombe » (`showCollectionDrop` / `CollectionDropScreen` : écusson en grand, rayons qui tournent au
métal, « Collectionneur III », chiffre et prochain palier, Badge suivant / Sur l'étagère · Voir l'album) ; un badge en attente sans
carte (app quittée entre les deux) : « Un badge à poser sur l'étagère » en tête d'Aujourd'hui.

## Récolter des cartes (2026-11-01, maquette validée « Récolter des cartes »)

Retour user : pas de lien visible badges ↔ cartes, pas de sensation de ramasser (au premier lancement, les cartes déjà gagnées
étaient marquées vues sans jamais être retournées). **Lot 1 livré** : **Ouvre ta collection** (une fois) — `CardSeenStore.packPending`
(toutes les cartes gagnées tant que `collection_opened` n'est pas posé) → carte dorée « Ouvre ta collection · n cartes déjà gagnées,
jamais ouvertes » en tête d'Aujourd'hui (`CardRevealPrompt._packPrompt`, pas d'ouverture automatique) → `showCardReveal(pack: true)`
(« TA COLLECTION · k / n », Collectionneur qui monte carte après carte, « Tout retourner » = grille de toutes les cartes + « Ranger
dans l'album ») puis `markOpened`. **Album en pochettes** : chaque famille (hors séries) commence par son badge « au complet »
(écusson, « k / n », « remplis les n pochettes → écusson argent » / « toutes en or → écusson or », jauge ; tap = fiche du badge),
puis les cartes numérotées (`albumOrder`), une carte jamais commencée = pochette vide en pointillés (`BadgeCardView(pocket:)` :
numéro, nom, indice). **Elle compte pour** dans la fiche d'une carte (`cardFeeds(card, deck)` : Collectionneur « +3 pts » /
« bronze = +1 pt », Famille « 1 des 12 » / « il la faut pour le compléter », Écrin d'or, Légende ; tap = fiche du badge ;
`showBadgeSheet(deck:)`). **Lot 2 livré (la récolte du matin)** : instantané de la mesure et du palier de chaque carte sur l'appareil
(`CardSeenStore` `harvest_snapshot` {ymd, values, levels}) ; une fois par jour vécu, `harvestPending` compare le deck à l'instantané
(`harvestOf` → `HarvestItem` : paliers d'abord, puis le plus gros gain relatif ; `harvestLabel` « +1 j » / « OR » / « palier ») →
carte « Ta récolte d'hier » en tête d'Aujourd'hui (`_harvestPrompt` : « +n pts », « k cartes ont avancé · j nouvelles », 4 lignes
mini carte · mesure · gain) ; « Ranger dans l'album » retourne les cartes passées d'un palier puis les badges de collection
(`_collect`), et pose l'instantané (`markHarvested`). Rien de neuf, ou premier passage = instantané posé en silence ; après
l'ouverture de la collection seulement.

## Cartes au long cours (2026-11-02, retour user : « une fois les enjeux gagnés, continuer ne rapporte rien »)

Le cumul, sans série ni journée : chaque minute de chrono et chaque coche en plus de la cible comptent, rien ne se perd. Logique pure
`utils/long_haul.dart` (`longHaulBadges`, appelé par `computeBadges`) : `heures-<activité>` (famille Temps investi, paliers
`kActivityHourTiers` 5 · 20 · 50 · 100 · 250 · 500 · 1 000 · 10 000 h, dès 1 h), `heures-total` « Le chemin des 10 000 h » (`kTotalHourTiers`
1 000 · 5 000 · 10 000 · 25 000 · 50 000 h, dès 1 h), `heures-annee` « L'année 2026 » (depuis le 1er janvier, `kYearHourTiers` 100 → 2 500 h ; sommeil, sieste et repas exclus — `isBasicNeedName`), `fois-<routine>` (famille Actions, `kRoutineCountTiers` 10 · 50 · 100 · 250 · 500 · 1 000 coches, dès 3, dessin du
catalogue si la routine en a un). Hors du « n sur N » (`BadgeDeck.counted`) et des « Famille au complet » (`isLongHaulId`) ; dans l'album, section à part
**« TES COMPTEURS »** après les familles (`_counters`, `badge_gallery_screen.dart` : l'année et le total en tête, sans écusson ; les familles ne
les montrent plus), la récolte du matin et les retournements comme les autres. Un +1 au-delà de la cible dit « +1 bonus · n fois au total · palier … dans k »
(`routinePlusLabel`). Textes `badge_texts.dart`.
**Ce que ça fait avancer** (2026-11-02, retour user : voir le prochain gain hors de l'album) : `widgets/gains_section.dart` — `gainsFor(deck,
activityId)` (série, compteur de coches, heures de l'activité, l'année, le chemin des 10 000 h ; deck de `WidgetService.badges`),
`GainRow` (libellé, « 152,4 / 250 h », prochain cadre, petite jauge à sa couleur ; tap = fiche de la carte), `GainsSection`. **En cartes** (2026-11-03, retour user) : `GainsSection` = une rangée défilante de mini cartes `GainCard` (`BadgeCardView` 92 px, libellé, « 152,4 / 250 h », jauge et « vers argent » à la couleur du prochain cadre ; tap = fiche) ; la fiche d'activité y ajoute les cartes « temps investi » des objectifs qui l'engagent (`gainsFor(objectiveIds:)` → `temps-<objectif>`). `GainRow` ne sert plus qu'à la carte EN COURS du lanceur. Branché :
fiche d'activité (section CE QUE ÇA FAIT AVANCER avant ENGAGEMENTS), fiche routine (série + compteur, sous les paliers), carte EN COURS du
lanceur d'activités (heures de l'activité + l'année, jauges fines). Compteurs (heures, coches) recalculés EN DIRECT depuis `AppState` (`gainsFor(state:)` → `longHaulBadges`), la série reste au deck (bug 2026-11-02 : « 152,4 h » ne bougeait qu'à la relance).

## Piles : séries et compteurs à part (2026-11-03, retour user)

« Je ne veux pas mélanger les cartes de badge avec les compteurs et les séries de routine » : l'album montre d'abord les badges (familles hors
séries), puis deux rangées de PILES — SÉRIES DE ROUTINE et TES COMPTEURS — une pile par cadre (bronze · argent · or · légendaire) plus
« En route » (commencées sans cadre, ne compte pas). **Placées au-dessus de MES BADGES** (2026-11-05, retour user) : sous « À aller chercher », avant l'étagère et les familles. Logique pure `utils/badge_cards.dart` : `cardPiles(deck)` (8 `CardPile {kind, rarity,
cards}`, `won` = au moins une carte, `name` « Séries or »), `pileStarted`, et `cardAlbum` compte chaque pile gagnée comme UNE carte (total =
badges + 8 piles). Widget `widgets/card_pile_view.dart` (`CardPileView` : dos décalés, cadre de la pile, icône flamme / sablier, nombre ;
`showCardPileSheet` : les cartes de la pile en grille, tap = fiche). En-tête : TES n CARTES / À GAGNER y ajoutent les piles ; la ligne
« séries de routine · hors compteur » est retirée. Tuile Collection : éventail et noms sur les badges seulement (`bestCards` sur `deck.counted`).
## Cartes à aller chercher (2026-11-03, maquette validée « Cartes à aller chercher », Sniper seul, pas de « Viser »)

Les cartes que la journée peut faire avancer, leur stratégie et un Sniper ciblé sur une carte. **Lot 1 livré (logique pure)**
`utils/card_quests.dart` : `cardQuestOf(badge, activities:, facts:)` → `CardQuest {kind, nextRarity, need, days, effortMin, strategy,
steps, modeKind}` ou null hors de portée — `QuestKind` time (`heures-<activité>`, ≤ `kQuestMaxMin` 120 min, tir ≤ 60 min) · reps
(`fois-<routine>`, ≤ 10 coches) · series (`serie-<routine>`, ≤ 3 j, tir = le +1 du jour s'il manque) · days (Métronome : routines qui
manquent ; Montre suisse : activités en retard, ≤ 3 ; ≤ 3 j) · mode (Guérilla, Offensive, Sniper : ≤ 2 sessions, pas de tir) ;
`QuestStep {key 'activity:<id>' | 'routine:<id>', activity, amount, minutes}` = mêmes clés que les enjeux ; `cardQuests(deck, …, limit:)`
classe par jours, puis effort du jour, puis avancement. L'année et le chemin des 10 000 h ne sont jamais proposés.
**Lot 2 livré (album)** : section « À ALLER CHERCHER » sous l'en-tête de l'album (`_questsSection`, `badge_gallery_screen.dart` : « n à
portée aujourd'hui », trois lignes — mini carte, « carte bronze · 9 / 10 fois », jauge à la couleur du prochain cadre, `need` —, « Voir les
n autres ») ; tap = feuille de la quête (`_openQuest` : la carte, LA STRATÉGIE, LES TIRS, CE QU'ELLE RAPPORTE = points de collection et
Collectionneur après, « Fiche de la carte »).
**Lot 3 livré (Sniper ciblé)** : bouton « ◎ Sniper sur cette carte · ≈ n min » de la feuille de la quête → `showSniperScreen(focus:)` ; le
viseur porte « Visée : … · carte bronze » et `need`, les tirs de la carte passent en tête à leur montant (`_aimAt` : `_added`, `_amounts`,
`_order`), les autres enjeux sont proposés écartés (« remettre »). `focusStakes` (`card_quests.dart`) pose le gain « carte … »
(`questGain`, `StakeGainKind.hunt`) sur les enjeux du jour visés, et fabrique l'enjeu d'un tir absent (routine déjà atteinte, activité au
rythme). Session reprenable : `PendingRun.extra.focus` = id du badge, la quête est recalculée à la reprise (`_resumedFocus`). Quête de
mode : « Lancer une guérilla / une offensive / le Sniper ».
**Lot 4 livré (badge Chasseur de cartes, idée user)** : `chasseur-cartes` (Discipline, symbole `crosshair`, paliers `kCardHunterTiers`
1 · 5 · 15 · 50) = cartes prises d'un seul Sniper ciblé : `CardQuest.fallsToday` (le palier peut tomber aujourd'hui en tirant tous les
`steps` en entier) et chaque tir touché à son montant (`cardTakenBy`) ; la session porte `ChainRun.cardId` / `cardTaken`
(`cardHunterCounts`). Bilan du Sniper ciblé : « Carte prise : … · Chasseur de cartes +1 » / « pas encore, un tir manque » / « avance ».

## Catalogue de routines (2026-11-01, maquette validée « Catalogue de routines »)

Un catalogue composé par l'administrateur, que les utilisateurs activent ; chaque routine a sa carte illustrée. **Lot 1 livré** :
logique pure `catalog/routine_catalog.dart` — `CatalogRoutine` (nom, texte, rubrique `kCatalogRubrics` Santé · Sport · Esprit · Foi ·
Maison · Finances · Travail, fréquence / cible / unité, minuteur, moment ou moments répartis, fond `bg` ARGB, dessin `svg` 100 × 100,
`cadence`, `toJson` / `from` — `published:false` = écartée), **premier lot `kRoutineCatalogSeed`** = les 23 routines de
l'administrateur dessinées, `catalogOrSeed` (collection serveur si non vide, sinon le lot embarqué), `catalogMatch` (routine liée par
`Activity.catalogId`, sinon même nom → proposition de lier), `domainForRubric`, `activityFromCatalog`, `momentLabel`.
`Activity.catalogId` (nouveau champ). Serveur : collection racine `routine_catalog` en lecture pour tout utilisateur connecté, écriture
admin seulement (`firestore.rules` — ⚠️ `firebase deploy --only firestore:rules` ; sans déploiement l'app sert le lot embarqué),
`FirestoreSync.fetchRoutineCatalog`. Écran `widgets/routine_catalog_screen.dart` (`showRoutineCatalog`, menu ⋯ « Catalogue » ; les
anciennes suggestions de domaines et d'activités restent en lien en bas) : rubriques en puces, cartes `CatalogCardView` (SVG via
`flutter_svg`, pastille ACTIVÉE), fiche (carte, texte, RÉGLÉE POUR TOI, domaine proposé) → « Activer la routine » ou, si la
personne a déjà une routine du même nom, « C'est ma routine « … » · lier la carte » (pose `catalogId`, réglages inchangés).
**Lot 2 livré** : la carte de série d'une routine du catalogue porte son dessin et son fond au lieu de la flamme (`BadgeCardView`, gris
quand elle est commencée), donc partout où une carte s'affiche (album, retournement, récolte, tuile, en jeu) ; registre
`catalog/catalog_art.dart` (`CatalogArt.forActivity(activityId)`, posé à chaque recalcul du deck par `BadgeCenter` et au chargement du
catalogue serveur dans `_bindDayStart`). **Lot 3 à venir** : composer le catalogue sur le web.

## Règles du jeu en place (2026-10-30)

Retour user : « pas une tonne de texte, pas un tuto au fond des paramètres ». Toute fonctionnalité à enjeux porte un petit
ⓘ (`InfoDot(rule, startAt:)`, `widgets/info_dot.dart`) qui ouvre un mini-tuto en cartes (`showRuleSheet` : émoji, titre, une
phrase, points, Suivant / Compris). Règles = données dans `utils/game_rules.dart` (`GameRule`, `RuleCard`) : `kRuleBlockVsFocus`
(« Programmer » d'une action, « Viser un jour » qui s'ouvre sur la carte 3), `kRulePerfectDay` (feuille Journée parfaite),
`kRuleEmbers` (PERDU HIER, panneau BRAISES), `kRuleSeries` (fiche Routines, remplace l'ancien « À SAVOIR »), `kRuleStakes`
(feuille Ta journée / Ce soir), `kRuleActivityPace` (lanceur d'activités), `kRuleModes` (feuille du mode). `FicheHeader(info:)`
colle le ⓘ au titre. Nouvelle règle = une constante + un `InfoDot` à l'endroit où elle sert ; pas d'explication en texte long.

## Notifications (refonte 2026-10-30, 7 PR)

**Un seul routage des taps** (PR 1) : `flutter_local_notifications` est UN plugin partagé — `NotificationService.init` est le seul
`initialize` (FCM l'emprunte via `NotificationService.plugin()`, jamais de second `initialize` : il écrasait le routage, d'où des
taps qui n'ouvraient rien une fois connecté). Chaque notification porte une charge utile (`kPayloadProgram` · `kPayloadPerfect` ·
`kPayloadReview` · `kPayloadToday` · `kPayloadOrion` · URL) ; `_onNotificationTap(id, payload)` (`main.dart`) ouvre la cible :
Programme → feuille Programme d'Aujourd'hui (`TodayViewState.openProgramSheet`), Perfect → feuille Journée parfaite
(`openPerfectDaySheet`), Review → bilan du soir, Orion → écran ORION, URL → navigateur ; l'id sert de repli pour les anciennes
notifications planifiées.
**Matin « Ta journée »** (PR 2, id 1, réglage « Ta journée (matin) ») : « 4 blocs · 12 routines · 2 actions visées · 🔥 1 série à tenir »
(`morningDigest`, `utils/notif_digest.dart`) pour le jour de la prochaine occurrence (`nextOccurrenceDay`) — blocs à faire qui comptent
(`countsForBadges`, programme relu), routines quotidiennes hors pause, actions visées ce jour (`isFocusedOn`), séries en cours.
`_refreshDayNotifs` (main.dart) recalcule au démarrage, au retour dans l'app et 20 s après un changement (`logic` écouté,
`_scheduleDayNotifsRefresh`). Limite : sans ouverture de l'app, le texte répété peut dater.
**Rappels des blocs** (PR 3) : 5 min avant chaque bloc À FAIRE du programme d'aujourd'hui et de demain (docs calendaires relus),
hors miroirs d'agenda (`gcalEventId`), pauses et blocs prépa / session ; notifications PONCTUELLES ids 200–259
(`NotificationService.scheduleBlockAlerts`, replanifiées par `_refreshDayNotifs`), « Dans 5 min · 14:00 → 15:00 », charge utile
`block:<ymd>|<id>` → `_openBlockFromNotif` → `_openBlockSource` (page focus d'un bloc d'activité, écran bloc d'une tâche, séance).
Les anciens rappels du modèle `DayBlock` (ids 10–29) sont annulés ; `scheduleBlockReminders` est retiré. Pas de réglage dédié.
**Soir « Journée parfaite : il manque n »** (PR 4, id 3, remplace « Streak en danger ») : PONCTUELLE, aujourd'hui seulement (heure
`streakNotifHour`, 20 h), annulée quand rien ne manque — texte `eveningDigest` (« 🔥 Pompes, Lecture à tenir ce soir · 2 routines ·
1 bloc »), faits du jour vécu `_badges.todayFacts()` (routines non atteintes, blocs qui comptent encore à faire, séries en cours en
jeu). Réglage « Ce soir · journée parfaite » = nouveau champ `AppState.eveningNotifEnabled` (ACTIVÉ par défaut, merge local) ;
`streakNotifEnabled`, `scheduleStreakReminder` et `streakAtRiskNames` ne servent plus (champ gardé en base). Tap = feuille Journée parfaite.
**Résumé du jour** (PR 5) : inchangé (21 h, id 2), tap = bilan du soir. **Retirés** (PR 6) : « Score mi-journée » (id 5, réglage
supprimé, annulé au démarrage comme l'id 4 du Défi du jour), les alarmes / rappels des **défis programmés** (`scheduleChallengeAt`
et `challengeReminderIds` supprimés ; `rescheduleChallengeNotifications` ne fait plus qu'annuler ; `_programChallenge` n'arme plus
rien). Restent : minuteur de fin (id 30 / alarme `alarm` 42) et messages ORION / coach (FCM, id 100 au premier plan).
**Push ORION / coach** (PR 7, serveur, ⚠️ `firebase deploy --only functions`) : logique pure `functions/src/push_rules.ts` —
`pushTitleFor(sender, characterName)` (un coach signe « 🎓 Marie » / « 🎓 Espace coach », sinon « ◉ ORION ») via le nouvel argument
`sender: "coach"` de `executePushAssistantMessage` (posé par `coaching.ts`) ; `shouldPushNow` : un message daté d'un jour à venir
n'est PAS poussé (il s'affiche ce jour-là dans l'app) ; `pushAllowed` : interrupteur « Messages ORION / coach » de Paramètres ›
Notifications = `orion_config/main.pushEnabled` (absent = activé ; `FirestoreSync.fetchOrionPushEnabled` / `setOrionPushEnabled`).

## Lâcher un bloc (2026-11-01, maquette validée « Lâcher un bloc »)

Retour user : « je ne veux pas supprimer le bloc, ce serait tricher », puis la culpabilité paralyse. Avant, un bloc supprimé ou
sauté sortait des comptes (pas de conséquence) ; maintenant retirer un bloc À FAIRE hors agenda (glisser, « Retirer » des gestes,
« Retirer le bloc » de l'ajustement) ouvre « Pourquoi ? » (`widgets/remove_block_sheet.dart`, `showRemoveBlockSheet` →
`RemoveBlockChoice`, ⓘ `kRuleLetGo`) : **↪ Je le déplace** (`showMoveBlockSheet`, rien n'est perdu) · **✋ Je lâche ce bloc**
(`skipped` + `skipReason: kSkipLetGo` = `"lache"`, `letGoAt` ; `FirestoreSync.setBlockLetGo`) — COMPTE comme non fait :
`countsForBadges` et `capHeld` l'incluent, la tuile Journée parfaite dit « Pas aujourd'hui · … lâché · le reste compte toujours » ;
Montre suisse, Métronome et séries ne bougent pas · **⛔ J'ai été empêché** (= l'ancien « Pas disponible », `kSkipUnavailable`, ne
compte pas) · « Posé par erreur » (effacé, `deleted`). En Flemme, une ligne propose d'abord « 10 min » (`onLaunchTimed`). Après
« Je lâche » : `showLetGoDoneSheet` (« C'est décidé. Le reste de ta journée est intact », prochains blocs, routines à atteindre,
Guérilla, ce que ça change dont Cap tenu). « Hors du programme » : `asideBlocks().letGo`, « ✋ lâché » / « ⛔ empêché », Rétablir
pour les deux. Blocs faits : suppression comme avant. **Rendez-vous d'agenda** (retour user 2026-11-01 : « Supprimer partout » = triche) :
le miroir passe aussi par « Pourquoi ? », sans « Je le déplace » (il se déplace dans Google Agenda) ; lâché / empêché, le rendez-vous
reste dans l'agenda (l'import garde le statut) ; un miroir LÂCHÉ compte comme non fait (`countsForBadges`, `capHeld` : `isLetGoBlock`
avant le filtre miroir), à faire il ne compte toujours pas ; « Posé par erreur » = l'ancien choix Masquer ici / Supprimer partout. Reste possible : ligne du bilan du soir, compte lâchés /
empêchés côté coach.

## Geler une activité ou une routine (2026-11-02, retour user : vacances, « pas avant lundi »)

`data/meta.freezes` = liste de `RestPeriod` dont `domainId` porte l'id de l'ACTIVITÉ (logique pure `utils/rest_periods.dart` :
`withFreezeSet` — peut commencer plus tard, jamais avant aujourd'hui —, `withFreezeLifted`, `currentFreezeOf`, `frozenDaysOfActivity`).
`AppLogic.freezes` (flux meta de main.dart, `FirestoreSync.setFreezes`, dans `kBackupMetaKeys`), `freezeOf` / `freezeActivity` /
`unfreezeActivity` ; `AppLogic.frozenOf(id)` = veille du domaine ∪ gels propres, et `computeBadges(freezes:)` fait l'union : un jour
gelé ne réclame rien et ne casse rien (séries, Métronome, Montre suisse, journée parfaite) ; `composeTodayFacts` ne réclame plus une
routine gelée aujourd'hui. Écran `widgets/freeze_sheet.dart` : `FreezeChip` (« ❄ Geler une période » / « Gelée jusqu'au … ») EN TÊTE
de la fiche d'activité et de la fiche routine, à côté des puces **Cible** et **Minuteur** (remontées des réglages, retour user) ;
`showFreezeSheet` : Aujourd'hui seulement · Pas avant lundi · Une semaine · Deux semaines · Choisir les dates (plage, peut commencer
plus tard) · Dégeler. La « pause jusqu'à » des activités (`snoozedUntil`) reste à part (elle masque, ne gèle pas).

## Journée difficile (2026-11-06, maquette validée « Journée difficile », lot 1)

Retour user : une journée hors norme cassait 8 séries d'un coup ; plus de braises ne règle rien (une braise = une série). Le lendemain,
on DÉCLARE hier journée difficile : toutes les séries de ce jour-là sont GELÉES (ni cassées, ni allongées), comme un jour de veille.
Rare : une fois tous les `kHardDayCooldownDays` (14) jours. Le jour déclaré est NEUTRE (`computeBadges(hardDays:)` remplace son
`DayScore` par un score vide) : ni Journée parfaite / solide, ni braise ; Métronome et Montre suisse le voient gelé (rien réclamé).
Logique pure `utils/hard_days.dart` (`parseHardDays`, `canDeclareHardDay`, `lastHardDayBefore`, `nextHardDayAfter`, `withHardDay`,
`withoutHardDay`, `hardDaysUpTo`) ; stockage `data/meta.hardDays` (liste `YYYY-MM-DD`, `setMetaFields`, flux meta de main.dart, dans
`kBackupMetaKeys`) ; `AppLogic.hardDays`, `frozenOf` = veille ∪ gels ∪ journées difficiles, `declareYesterdayHard` /
`cancelYesterdayHard`, `canDeclareYesterdayHard`, `lostSeriesIfNotHard`. Écran (`widgets/embers_view.dart`, `LostYesterdaySection`
réécrite) : UNE carte « Hier, n séries se sont cassées » — « C'était une journée difficile » en premier (dès 2 séries cassées, si
possible ; sinon « déjà prise le … · à nouveau possible le … »), puis « Ou garder une série » avec la braise (3 lignes compactes
« Garder », le reste replié) ; feuille `showHardDaySheet` (CE QUE ÇA FAIT · CE QUE ÇA COÛTE · « Oui, je gèle la journée d'hier » ·
« Non, j'utilise plutôt ma braise ») ; hier déclarée : « Hier gelée · n séries gardées » + « Annuler, je préfère perdre ces séries ».
**Plus sur la page** (2026-11-11, retour user : avec Ta journée et MAINTENANT, ça faisait beaucoup) : la carte n'est plus dans Aujourd'hui, elle vit dans la feuille Ta journée (`_openStakesSheet`, `LostYesterdaySection(all: true)`) qu'ouvre le compteur PERDUS HIER du tableau ; le soir ou sans tableau, une ligne courte « n séries cassées hier · décider › » (`_lostYesterdayLink`, `lost-yesterday-link`) l'ouvre. ⓘ `kRuleHardDay`. Web : pas encore (le deck web ne lit pas `hardDays`). Suite prévue : mode « Le minimum » (période difficile, lot 2)
puis gamification (veilleuse, remontée, Tenir bon, famille Luttes, lot 3).

## Le minimum (2026-11-06, maquette validée « Journée difficile », lot 2)

Quand ça dure plus d'un jour (retour user : « je ne suis pas en forme ces temps-ci »). On garde 2 ou 3 routines, toutes les
autres sont GELÉES le temps de la période (ni cassées, ni allongées ; une routine gelée faite quand même compte et allonge sa série).
Une journée de la période qui tient les routines gardées = « journée tenue au minimum », sous son vrai nom : le jour est NEUTRE
pour Journée parfaite / solide et les braises (`computeBadges(minimumPeriods:)`), Montre suisse et Métronome n'y réclament rien
(`frozenAllOf`). Question tous les `kMinimumCheckDays` (3) jours. Logique pure `utils/minimum.dart` (`MinimumPeriod {from, to?,
keep, checkAt}`, `currentMinimum`, `minimumDaysUpTo`, `minimumFrozenDaysOf`, `withMinimumStarted` / `Ended` (s'arrête hier) /
`Extended` / `Keep`, `minimumCheckDue`, `minimumHeldDays`, `suggestMinimum` = les plus tenues sur 30 j) ; stockage
`data/meta.minimumPeriods` (`setMetaFields`, flux meta de main.dart, `kBackupMetaKeys`) ; `AppLogic.minimumPeriods`, `minimumNow`,
`frozenOf` ∪ minimum, `startMinimum(keep, fromYesterday:)` (hier compris s'il n'est pas déjà journée difficile ; hier est gelé pour TOUTES les routines, gardées comprises — `MinimumPeriod.keepFrom` = jour du choix, bug user 2026-11-06 : les gardées restaient cassées hier), `endMinimum`,
`extendMinimum`, `setMinimumKeep`. Écrans `widgets/minimum_view.dart` : `showMinimumSheet` (« Qu'est-ce que tu tiens quand même ? »,
cases à cocher, gardées avec leur série / « gelée », « Passer au minimum · n routines » ; `edit:` = changer) ; `MinimumCard` (plus en tête d'Aujourd'hui depuis le 2026-11-06, retour user : doublon de la tuile ; elle ne vit que dans la feuille ouverte par la tuile) (LE MINIMUM · JOUR n, « Ça va mieux », « Journée tenue au minimum · k / n », barre, routines gardées avec +1, « n
routines gelées · elles t'attendent · Changer » ; question due : « Comment tu te sens ? » · Ça va mieux · Encore 3 jours) ; tuile
« AU MINIMUM » à la place de Journée parfaite (`minimumTile`), tap = la carte en feuille ; bilan du soir sans « Journée parfaite ·
une braise » pendant la période. Entrées : « Ça dure · passer au minimum » dans la carte Perdu hier (dès 2 séries cassées, gèle hier
et aujourd'hui), « Pas en forme en ce moment ? Passer au minimum » en bas de la feuille Journée parfaite. ⓘ `kRuleMinimum`.

## Luttes : veilleuse, remontée, Tenir bon (2026-11-06, maquette validée « Journée difficile », lot 3)

On récompense ce qui demande du courage — tenir le minimum, remonter pas à pas, gagner contre la flemme, contre une envie, contre une
journée difficile — jamais le fait d'entrer dans le minimum. **Veilleuse** (`MinimumCard._veilleuse`) : « Tu gardes le feu · n
journées tenues au minimum », barre Tenir bon, SOUS LA CENDRE = les séries gelées avec leur longueur. **Remontée** : « Ça va mieux »
propose « Pas à pas » (`AppLogic.startClimb`, `withClimbStarted` : la période s'arrête hier, `MinimumPeriod.climb`) ou « Tout d'un
coup » ; pendant la remontée les routines non gardées restent gelées jusqu'à être ravivées (`revived {id: ymd}`,
`minimumFrozenDaysOf`), une par jour (`ClimbCard`, plus sur la page depuis le 2026-11-07 — retour user : trop de place — elle s'ouvre par la tuile « REMONTÉE » à la place de Journée parfaite : « k / N séries ravivées », Raviver, « En raviver une de
plus », « Tout reprendre d'un coup » ; tuile « REMONTÉE »), finie quand tout est ravivé (`climbDone`, `withRevived`,
`AppLogic.reviveRoutines`) ; les jours de remontée restent neutres pour les journées (`minimumNeutralDays`). ⓘ `kRuleClimb`. **Feuille refaite** (maquette validée 2026-11-07 « Feuille Remontée ») : avant le geste du jour, « Quelle série rallumes-tu aujourd'hui ? » (barre des séries, la série la plus longue PROPOSÉE en grand avec « Raviver … », OU UNE AUTRE en lignes) ; après, « Tu remontes la pente » (escalier `_stairs`, une marche par série, la prochaine cerclée, « ≈ n jours encore »), « Aujourd'hui : … ravivée », DEMAIN TA PROCHAINE MARCHE, SOUS LA CENDRE en puces, « J'ai de l'élan : en raviver une de plus ». **Activités chronométrées dès le début de la remontée** (décision user 2026-11-07) : seules les ROUTINES remontent pas à pas ; `minimumFrozenDaysOf(routine: a.isHabit)` ne gèle une activité-temps que les jours AU minimum, et la Montre suisse (badge `frozenWatchOf`, lanceur, enjeux) reprend dès la remontée ; Métronome et journées restent neutres. Au minimum, le lanceur Focus vide dit « La Montre suisse est en pause » (`launcher-watch-paused`) au lieu de « Tout est couvert ». **Tuile en escalier** (2026-11-07, retour user : plus parlant) : la tuile REMONTÉE dessine le même escalier que la feuille (`DashTile.stairs`, une marche par série, ravivées en braise, la prochaine cerclée `TileMark.current`).
**Famille Luttes** (`BadgeFamily.struggles`, fond `#3A2440`, encre `#FFC27A`, ruban LUTTES) : Malgré tout, Guérilla, Reprise et
Offensive y passent (elles étaient en Discipline) + deux nouvelles — `tenir-bon` (symbole `reed`, `kHoldOnTiers` 3 · 7 · 14 · 30
journées tenues au minimum, `minimumHeldDays`) et `remontee` (symbole `climb`, `kClimbTiers` 1 · 3 · 5, `climbsDone`). Les cartes
d'envies restent en Liberté (privées). **Tes luttes** (`showStrugglesSheet`, lien « Tes luttes › » sous la famille dans l'album et
dans la carte de remontée) : contre la flemme (Malgré tout, guérillas) · contre les envies (privé, seulement si Liberté existe) ·
contre les journées difficiles (Tenir bon, remontées, reprises).

## Routines sur 7 jours (2026-11-19, maquette validée « Routines sur 7 jours », 3 lots)

Retour user : devoir refaire chaque routine chaque jour, sans que 20 pompes au lieu de 10 ne comptent demain. Une routine QUOTIDIENNE
peut être réglée « Sur 7 jours » (`Activity.rolling`, faux par défaut ; fiche routine, section **Rythme** : Chaque jour · Sur 7 jours,
`routine-rhythm-daily` / `routine-rhythm-rolling`). Décisions user : l'avance tient TOUT (série, Métronome, Journée parfaite), le retard
ne s'accumule PAS, réglage par routine (eau, prière, planifier restent « chaque jour »). **Lot 1 livré (la règle)** : logique pure
`utils/routine_cover.dart` — `rollingDayTarget(cible, somme des 6 jours d'avant)` = clamp(7 × cible − passé, 0, cible) : l'avance réduit
la part du jour jusqu'à zéro, un jour raté ne l'augmente jamais ; `routineCover(a, hits, now)` → `RoutineCover {target, todayDone,
pastDone, dayTarget, aheadDays, tomorrowTarget, held, left, coveredByAdvance, canGetAhead, heldLabel}` (« couverte jusqu'à samedi » /
« jusqu'à demain soir » / « par ton avance ») ; `rollingHeldDays` = jours tenus, avance comprise, jamais un jour à venir. L'avance vit
7 jours (elle sort de la fenêtre), on avance mais on ne reporte pas (un soir non couvert arrête la série). Branché aux points
centraux : `routineReachedDays` (`badges_logic.dart`, donc séries, journées parfaites / solides, Métronome, reprises, séries cassées hier,
Tenir bon ; `now:` borne les jours), `composeTodayFacts` (`RoutineToday.target` = part du jour, 0 = tenue sans coche → tuile Journée
parfaite, enjeux, notification du soir, Sniper), `routinesForToday` (`RoutineToDo.cover`, `dayTarget` = part du jour, `reached` = tenue →
lanceur, Journée parfaite, Enchaîner, Guérilla, web), `AppLogic.habitStreakInfo` / `habitStreakEndingOn` (🔥 des lignes),
`AppLogic.routineCoverOf` / `routineAskedToday` (programme du jour, Le minimum, Planifier, point d'étape de l'Offensive). Une routine
tenue par son avance affiche « ✓ couverte jusqu'à … » (lanceur, Journée parfaite). Les hebdomadaires comptaient déjà sur 7 jours
glissants (`rollingStatFor`). Pas touché : semaines tenues (contrat hebdo par coches), victoires sur la flemme, le serveur (MCP, coach
lisent encore la cible du jour). **Lot 2 livré (lanceur de routines, `routine_launcher_sheet.dart`)** : Focus en trois étages — À FAIRE
(par domaine, comme avant ; une routine « sur 7 jours » dit « 0 / 5 aujourd'hui » et porte la **jauge du jour**, `_dayGauge`,
`launcher-cover-bar-<id>` — maquette validée 2026-11-19 « Jauge des routines 7 jours », à la place de la jauge de la semaine des activités,
qui s'arrêtait quand l'avance commence et montrait une dette que la règle ne réclame pas : une case par jour que les coches d'AUJOURD'HUI
achètent, « ce soir » à la couleur du domaine puis « demain », « sam. », « dim. » en vert, largeur d'une case = son prix en coches, jours au
même prix fusionnés « dem. + sam. », case déjà acquise par l'avance pleine d'office ; logique pure `RoutineCover.thresholds`, `coverSlots` /
`CoverSlot`, `coverSlotLabel` ; la jauge reste sur une routine couverte dans l'onglet Tout),
**PRENDRE DE L'AVANCE** (`launcher-ahead` : tenues ce soir mais demain demandera quelque chose, `RoutineCover.canGetAhead` ; « encore 10 = demain
libre », − / + et lanceur gardés ; le nombre = `RoutineCover.toFreeTomorrow`, ce qu'il faut VRAIMENT ajouter pour que demain ne demande rien — plus que la cible quand la semaine a des trous), et les **couvertes** repliées sur une ligne (`launcher-covered`, `_coveredLine` :
« 6 couvertes · Étirements jusqu'à samedi · … · +3 », les plus proches d'abord ; tap = Tout) = routines « sur 7 jours » avec de l'avance
et hebdomadaires atteintes (`weeklyAheadDays` : elle revient quand sa coche la plus ancienne qui compte sort de la fenêtre). Une routine
« chaque jour » faite n'apparaît qu'en Tout, comme avant. **Infos jamais coupées** (2026-11-19, retour user : « ce matin », « cet après-midi » tronqués) : la ligne d'infos d'une routine (toutes les lignes du lanceur) passe à la ligne ENTRE deux infos, sur 3 lignes au plus — espaces insécables dans une info, coupure après « · » (`nb` / `sep` dans `_row` ; les tests comparent avec `nb(...)`). **Lot 3 livré (le chrono coche)** : `Activity.minPerHit` (minutes de chrono
sur l'activité liée `linkedActivityId` pour UNE coche ; null = non ; toute fréquence) — fiche routine, sous l'activité liée, LE CHRONO
COCHE : Non · 1 coche = 5 · 10 · 15 · 20 · 30 min (`routine-min-per-hit-<m>`). Logique pure (`routine_cover.dart`) : `hasTimeHits`,
`livedMinutesOn` (minutes de la journée vécue, chrono en cours compris), `timeHitsEarned` = minutes ÷ durée, `timeHitId` =
`time-<routine>-<ymd>-<k>` (id FIXE : jamais deux fois, même sur deux appareils), `timeHitsGiven`. `AppLogic.checkTimeHits` (tick minute,
arrêt du chrono `stopActive`, fin d'un minuteur de routine, choix du réglage) pose les coches manquantes par `incHabit(hitIds:)` et
annonce « Rangement +1 · 10 min de chrono · Annuler » (`onTimeHits`, main.dart) ; elles s'AJOUTENT aux coches à la main ; une coche
annulée ne revient pas tant que l'app reste ouverte (`_timeHitsDone` en mémoire — après une relance, la dernière retirée peut revenir).
Avec ce réglage, la fin du minuteur ne coche plus elle-même et le +1 automatique d'une séance de sport (`_checkSportRoutine`) est
laissé au chrono. **Les 3 lots sont livrés.** **Côté Claude** (2026-11-19, demande user, déployé au merge) : logique pure
`functions/src/routine_cover.ts` ↔ `lib/utils/routine_cover.dart` (**garder alignés** : `rollingDayTarget`, `routineCover`,
`livedYmdOfTs`, `coverNote`, `normalizeMinPerHit`, `rhythmPatch`). `update_activity {rolling, minPerHit, linkedActivityId}` (`rolling`
refusé hors routine quotidienne ; `minPerHit: 0` = retirer ; `linkedActivityId: ""` = délier, activité de temps exigée) et
`create_routine {rolling, minPerHit}` (qui écrit aussi `linkedActivityId`, le champ que l'app lit — avant, seul `activityId` était
posé et le lien n'arrivait pas dans l'app). `get_user_context` porte `rolling` / `minPerHit` / `linkedActivityId` ; la liste des routines
de `plan_day` dit « sur 7 jours · COUVERTE ce jour-là par son avance … ne pas la programmer » / « l'avance réduit la part du jour à 5 »
et ne pose plus de bloc pour une routine couverte. Les coches du chrono restent posées par l'app. Reste possible : l'app qui PROPOSE
« Sur 7 jours » pour les routines à volume, le coach (dashboard) qui lit encore la cible du jour.
**Un champ récent ne se perd plus** (2026-11-19, bug user : Pompes et Tractions réglées « sur 7 jours », puis le réglage disparu du
serveur) : au lancement les activités du serveur gagnent, et chaque version de l'app repousse la routine ENTIÈRE (`_pushCollection`,
`batch.set`) — une version plus ancienne, sur un autre appareil ou une autre installation, réécrit donc le document sans les champs
qu'elle ne connaît pas. `Activity.from` retient les champs du document lu (`docKeys`, runtime) et la fusion
(`FirestoreSync.merge` → `Activity.keepLocalFields`) garde la valeur de l'appareil pour tout champ ABSENT du document distant ; un champ
présent gagne toujours, même à faux. Le push qui suit le remet sur le serveur. Limites : seulement les activités (pas les domaines) ;
un réglage posé par Claude pendant que l'app tourne n'arrive qu'au prochain lancement.

**Routines rattrapables** (2026-11-19, maquette validée « Routines rattrapables », lot 1 : rythme + rattrapage + lanceur) : TROIS
rythmes pour une routine quotidienne (fiche routine, section Rythme : `routine-rhythm-daily` · `routine-rhythm-catchup` ·
`routine-rhythm-rolling`) — **Chaque jour** (raté = raté) · **Rattrapable** (`Activity.catchUp`, nouveau : un jour raté se rattrape dans
les 7 jours, PAS d'avance — vaisselle, rangement) · **Sur 7 jours** (`rolling` : rattrapage ET avance). Logique pure
`utils/routine_cover.dart` : `isCatchUpRoutine` (catchUp ou rolling), `catchUpOf(a, hits, now, frozen:)` → `CatchUp {repaired, open}` —
on rejoue les jours : ce qu'un jour fait EN PLUS de ce qu'il demande comble les jours ratés des 6 jours d'avant, le plus récent d'abord
(déficit partiel possible) ; un jour gelé n'est jamais un trou ; passé 7 jours, le trou ne se rattrape plus. **Un jour rattrapé recolle
la SÉRIE seulement** (décision user) : il passe par le canal `bridged` (`AppLogic.bridgedOf` = anciens rallumages ∪ `repairedOf`,
`computeBadges`, `habitStreakInfo` / `habitStreakEndingOn`, `lostSeriesYesterday`) — jamais par `routineReachedDays`, donc ni Journée
parfaite ni Métronome après coup ; la fiche dit « Jours rattrapés ». `RoutineCover` vaut aussi pour « Rattrapable » (`advance: false`,
part du jour = la cible, jamais d'avance) et porte `holes`, `holeThresholds`, `holesLeft`, `canCatchUp`, `toNextHole`, `nextHole` ;
`AppLogic.routineCoverOf` la renvoie pour les deux rythmes. Jauge du jour (`coverSlots`, `CoverSlot.hole`) : ce soir, puis les jours à
rattraper en AMBRE (3 au plus, étiquette datée « hier », « lun. 16 » pour ne pas se confondre avec un jour à venir), puis l'avance en
vert (« Sur 7 jours » seulement). Lanceur de routines, Focus : section **À RATTRAPER** (`launcher-catching`, entre À faire et Prendre de
l'avance : tenue ce soir, un jour raté attend ; « encore 1 = hier rattrapé », en minutes quand le chrono coche : « encore 10 min = hier
rattrapé ») ; le rattrapage passe avant l'avance. **Côté Claude** (lot 3, 2026-11-19, déployé au merge) : logique pure `functions/src/routine_cover.ts` ↔ `lib/utils/routine_cover.dart`
(**garder alignés** : `isCatchUpRoutine`, `catchUpOf`) + `catchUpNote`. `update_activity {catchUp}` et `create_routine {catchUp}`
(`rhythmPatch` : quotidienne seulement, exclusif de `rolling` — demander les deux garde « sur 7 jours », qui rattrape déjà ; `minPerHit`
pose aussi `timerMin`, une seule durée). `get_user_context` porte `catchUp`, `onceMin` (durée d'une fois d'une routine sans chrono qui
coche) et `timerMinBefore` (ancienne durée du minuteur quand elle diffère encore de `minPerHit` en base). La liste des routines de
`plan_day` dit « rattrapable (pas d'avance) » et « 2 jours ratés encore rattrapables (11-18, 11-17) : 20 min en plus de la part du jour
recollent la série » (coches lues sur 28 jours).
**Une seule durée par routine** (lot 2, 2026-11-19) : « la durée d'une fois » remplace les deux réglages qui faisaient doublon dans la
fiche (« Minuteur » / « Minuteur par défaut » et « Le chrono coche »). `Activity.onceMin` = `minPerHit` s'il est réglé, sinon `timerMin` ;
`setOnceMin(m)` règle le minuteur ET la coche du chrono si elle est allumée (0 = aucune durée, le chrono ne coche plus) ;
`setChronoHits(on)` allume / éteint la coche du chrono à cette durée. Le stockage garde les deux champs (`timerMin`, `minPerHit`) : à la
lecture d'une routine dont les deux diffèrent, celle du chrono gagne (`Activity.from` → `_oneDuration` ; décision user). Fiche routine :
puce « Durée · 10 min » en tête (`routine-once-min`, `_pickOnceMin`) et, sous l'activité liée, UN interrupteur « Le chrono de « … »
coche tout seul » (`routine-chrono-hits`, « 10 min = 1 fois · 20 min = 2 fois ») — gardé parce qu'une activité liée sert parfois à autre
chose ; allumé sans durée, il la demande d'abord. `AppLogic.setActivityTimerMin` passe par `setOnceMin`.

**Jauge du jour : trois défauts corrigés** (2026-11-20, capture user « il n'y a pas un problème de dates ? ») : les dates étaient
justes (« hier », « mer. 18 », « lun. 16 » = des jours RATÉS encore rattrapables, placés entre « ce soir » et « demain »), mais
(1) les étiquettes étaient coupées (« ce soi », « mer. 1 ») : la largeur minimale d'une case est désormais celle, MESURÉE, de son
nom, et les cases qui ne tiennent pas sont retirées (`fitCoverSlots`, `utils/routine_cover.dart` : les jours ratés les plus anciens
d'abord, puis les jours à venir les plus lointains, « ce soir » reste) ; (2) un jour à rattraper vide était gris comme un jour à
venir : sa case est ambrée même vide, son nom aussi ; (3) « demain » s'affichait VERT alors que rien n'était acquis, quand il se
gagne au même seuil que le dernier jour raté (case sans prix) : `CoverSlot.fill` ne vaut 1 pour une case sans prix que si son seuil
est atteint. À savoir : la 🔥 série d'une ligne compte avec le joker hebdomadaire (`computeStreak` : un jour raté par semaine
glissante ne la casse pas), donc une série peut traverser un jour que la jauge propose encore de rattraper. **Rangée comme un
calendrier** (même jour, demande user) : les cases s'AFFICHENT du passé vers l'avenir — jours ratés du plus ancien au plus récent,
puis « ce soir », puis « demain » et la suite (`calendarOrder`, « mar. 17 · mer. 18 · hier · ce soir · demain ») — et se REMPLISSENT
toujours dans l'ordre d'achat (ce soir, le jour raté le plus récent, …, puis l'avance) ; la prochaine à remplir garde son nom en clair.

**Le chrono coche d'office** (2026-11-20, retour user : 25 min de chrono sur « Motivation » n'avaient rien coché — l'interrupteur
était éteint, comme sur 21 de ses 22 routines liées) : une routine qui a une DURÉE d'une fois (`onceMin`) et qui est la SEULE routine
liée à son activité se coche toute seule par le chrono, sans réglage. Logique pure `chronoHitMin(a, all)` (`utils/routine_cover.dart`) :
réglé à la main (`minPerHit`) → cette durée ; éteint à la main (`Activity.chronoOff`, nouveau champ, écrit par l'interrupteur de la
fiche) → jamais ; sinon durée d'une fois si elle est seule sur l'activité parmi les routines non supprimées ; sinon null.
`hasTimeHits(a, all)` et `timeHitsEarned(…, all:)` passent par elle (sans `all` : seulement le réglage à la main) ; branché dans
`AppLogic.checkTimeHits`, `_checkSportRoutine`, la fin du minuteur d'une routine (main.dart) et le lanceur. `setChronoHits(on)` pose /
lève `chronoOff` et garde la durée du ⏱. Fiche routine : l'interrupteur « Le chrono de « … » coche tout seul » montre l'état EFFECTIF
(`_chronoHitsHint` : « Allumé d'office : c'est la seule routine liée à … », réglé, éteint, ou « Plusieurs routines sont liées… »).
**Pas de plafond** (décision user) : une longue séance coche plusieurs fois ; c'est la Cible automatique qui régule (à 120 % la cible
monte, donc les mêmes coches couvrent moins de jours) — un plafond l'aurait empêchée de monter. **Plusieurs routines sur la même
activité** : rien d'office ; à l'arrêt du chrono par l'utilisateur (`onUserStopped`, après la feuille « c'était pour quoi ? »),
`_askStopRoutine` (main.dart) demande « Ces 25 min, c'était pour quelle routine ? » — candidates `routinesToAsk(activityId, all,
minutes)` : routines de l'activité avec une durée, ni réglées à la main (elles se cochent déjà) ni éteintes, à qui le chrono donne au
moins une coche ; celle choisie prend `askedHits` = minutes ÷ sa durée, ids fixes `askedHitId` = `ask-<routine>-<session>-<k>` (une
seule fois par session), SnackBar « … +2 · 25 min de chrono · Annuler » ; « Aucune » ne coche rien. Une routine sans durée (Pompes,
en répétitions) n'est jamais proposée. Serveur : `update_activity {minPerHit: 0}` pose aussi `chronoOff: true` (`rhythmPatch`),
`get_user_context` porte `chronoOff` ; la règle d'office reste appliquée par l'app. Le jour de la mise à jour, le chrono déjà fait
dans la journée peut ajouter des coches à celles posées à la main.

**Minuteur d'une routine : une seule coche** (2026-12-24, bug user : minuteur de 5 min sur Soins, coché à la fin, puis « c'était pour
quelle routine ? » à l'arrêt cochait encore) : la coche de fin de minuteur porte l'id de la session (`AppLogic.countRoutineTimer`,
`askedHitId`) et l'arrêt du chrono ne demande plus rien quand la session a déjà donné sa coche (`routineCountedIn`) ; pareil après le +1
automatique d'une séance de sport. Un minuteur arrêté avant la fin, ou un chrono lancé sans routine, pose toujours la question.

**Durée réglée = minuteur, pas ▶** (2026-11-19, retour user sur la feuille Journée parfaite) : sur la ligne d'une routine, le lanceur
unique suit cet ordre — Planifier 🧭 · ■ si le chrono de l'activité liée tourne · **⏱ minuteur à la durée réglée (`timerMin`)**, même avec
une activité liée (il démarre l'activité liée ET le décompte, `_startRoutineTimer`) · ▶ chrono de l'activité liée seulement sans durée
réglée. Journée parfaite et fiche Routines (`_missingLine`, `routine-timer-<id>`), lanceur de routines (`_row`, `launcher-timer-<id>` /
`launcher-go-<id>`, infobulle « Minuteur 25 min ») ; dans le lanceur, une routine à durée réglée et cible 1 dit « 25 min » au lieu de
« 0 / 1 ». Le chrono sans fin reste dans les gestes rares du lanceur (appui long).

## Cible automatique d'une routine (2026-11-20, demande user : « à 120 %, on augmente un petit peu le standard »)

Par routine QUOTIDIENNE sans cap, interrupteur **« Cible automatique »** de la fiche routine (`routine-auto-target`, éteint par
défaut ; caché quand un cap `finalTarget` existe : les paliers la pilotent déjà). `Activity.autoTarget`. Règle fixe, jamais d'IA,
logique pure `utils/auto_target.dart` (`autoTargetDecision`, `canAutoTarget`, `autoStep`) : sur les 7 derniers jours CLOS (hier
compris, pas aujourd'hui), fait ≥ 120 % du demandé (`kAutoRaiseRatio`) → un cran de plus, jamais au-dessus de la moyenne vraiment
faite (cible 1 : il faut 2 par jour en moyenne pour passer à 2) ; fait < 50 % (`kAutoLowerRatio`) → un cran de moins (plancher 1) ;
un cran = 10 % de la cible, 1 au moins (`kAutoStepPct`). Un jour gelé (veille, gel, Le minimum, journée difficile, `frozenOf`) ne
compte ni dans le fait ni dans le demandé, au moins `kAutoMinDays` (5) jours comptés. Un seul changement par semaine : il faut une
semaine pleine à la cible actuelle (`lastTuneAt` = dernier changement, automatique ou à la main via `AppLogic.setRoutineTarget`, que
la fiche appelle ; routine créée depuis 7 jours). Passe faite une fois par lancement, APRÈS la première lecture du doc meta (gels et
bascule de journée connus) : `_runAutoTargets` (main.dart) → `AppLogic.applyAutoTargets` → SnackBar « Cible ajustée — Pompes : cible
20 → 22 par jour (120 % sur 7 jours) ». La fiche dit « Dernier changement : 20 → 22 depuis le 20 nov. » (`lastTargetChangeLabel`).
**Un jour passé est jugé avec la cible de ce jour-là** : `Activity.targetLog` (`TargetStep {until, target}` : jusqu'à ce jour
compris, la cible valait tant ; `keepTargetUntil(hier)` avant chaque changement automatique, `kTargetLogMax` 120) et
`Activity.targetOnYmd(ymd)` — lus par `routineReachedDays`, `rollingHeldDays`, `catchUpOf`, les séries d'`AppLogic`
(`habitStreakInfo`, `habitStreakEndingOn`, `habitBestStreak`) et `weekTargetFor(monday:)` des semaines tenues : une hausse ne casse
jamais une série ni une semaine déjà tenue. Les paliers d'une routine à cap (`applyWeeklyProgression`) posent la même trace. Un
changement À LA MAIN ne pose pas de trace (comme avant : le passé est relu avec la nouvelle cible). **Côté Claude** (déployé au
merge) : `update_activity {autoTarget}` et `create_routine {autoTarget}` (`rhythmPatch`, `functions/src/routine_cover.ts` : routine
quotidienne sans cap seulement, sinon refus expliqué ; seulement à la demande ou sur accord) ; `get_user_context` porte
`autoTarget` ; une cible changée par `update_activity {habitTarget}` sur une routine à cible automatique pose `lastTuneAt` (l'app
attend une semaine pleine). La règle reste appliquée par l'app. Pas fait : routines hebdomadaires, l'historique des cibles côté
serveur (Claude et le coach jugent le passé avec la cible du jour).

## « Pas aujourd'hui » sur une routine (2026-11-02, décision user)

Une routine écartée « pas aujourd'hui » (`nowDoneByYmd`, clé `YYYYMMDD`) n'est plus réclamée ce jour-là : hors journée parfaite /
solide (`scoreDay(excused:)`, `scoreDays(excusedOf:)`), hors Métronome (`metronomeDays(excusedOf:)`) et hors faits du jour
(`composeTodayFacts(excused:)` : tuile Journée parfaite, enjeux, notification du soir). Branché par `BadgeCenter`
(`excusedOf: nowDoneSet(ymd sans tirets)`). La série de la routine, elle, n'est pas comblée : le jour reste non atteint.
**Pas de braise, et on le dit** (2026-11-04, décision user : sinon on fabriquerait des braises en écartant tout) : une journée parfaite
où une routine a été excusée reste parfaite (badge Journée parfaite) mais ne forge PAS de braise (`DayScore.excused`,
`DayScore.forgesEmber`, `perfectYmds` de `computeBadges`) ; le bilan du soir dit « Journée parfaite · n routine(s) excusée(s) · pas de
braise ce soir » (`buildEveningLedger(excusedToday:)`, `AppLogic.excusedRoutinesToday`). Le « Pas aujourd'hui » du lanceur, de la vue
Routines et d'Enchaîner les routines affiche « … · ta journée parfaite reste possible (sans braise), la série de 12 j s'arrête »
(`notTodayLine`, `utils/not_today.dart` ; `AppLogic.notTodayMessage` / `currentSeriesOf`), 6 s, avec « Annuler ».

## SnackBar : toujours `showClosingSnackBar` (2026-11-01)

Une `SnackBar` avec une `action` (« Annuler ») peut rester affichée indéfiniment (Flutter récent : `persist` vrai par défaut ;
navigation accessible iOS) — bug user : « faite · Annuler » ne partait pas. Tous les appels passent par
`ScaffoldMessengerState.showClosingSnackBar` (extension `ClosingSnackBar`, `widgets/undo_snack.dart`) qui la ferme après sa durée.
Ne pas utiliser `persist:` (absent de la version de Flutter de la CI). Toute nouvelle SnackBar : `showClosingSnackBar`.

**Feuille des 7 jours : l'étiquette d'un jour tient sur une ligne** (2026-12-12, CI rouge entre 1 h et 2 h du matin) : dans JOUR PAR
JOUR (`week_hours_card.dart`), la durée au-dessus d'une barre (« 57 min ») passait sur deux lignes dans une colonne étroite et un jour
qui empile détente et actif débordait des 130 px. Elle est sur une ligne, réduite si besoin (`FittedBox(scaleDown)`). Le test « un
domaine Chill » posait ses chronos à partir de l'heure courante et ne tombait sur ce cas qu'une heure par jour ; un test à dates fixes
le couvre (`test/life_view_test.dart`, « ne déborde pas »).

**La tuile Journée parfaite s'appelle DISCIPLINE** (2026-12-12, demande user : « que ça parle de discipline », le titre seul) :
`kPerfectTileLabel` (`utils/dashboard_tiles.dart`), posé par `perfectDayTile` sur mobile et web. Rien d'autre ne change : valeur
(« Il manque n », « Parfaite ✓ »), cases, feuille « Journée parfaite », badge et widget iOS gardent leur nom. Pas « Taux de
discipline » : la tuile ne montre pas un taux, et ce nom désigne déjà une mesure de l'élan (fenêtres de flemme gagnées). Les tuiles
AU MINIMUM et REMONTÉE, qui prennent sa place, gardent leur titre.

**« Demain à fond » sans la nuit** (2026-12-12, demande user : personne n'est actif 24 heures) : le plafond de la jauge des 7 jours
n'ajoute plus 24 h pleines mais 24 h MOINS LA NUIT — `WeekHours.sleepAheadMin` (0 = rien de connu, 24 h pleines comme avant),
`fullDayMin` = 24 h − la nuit, `fullTomorrowActiveMin` = `tomorrowActiveMin` + `fullDayMin` (`utils/week_hours.dart`). La nuit = le
sommeil prévu à l'heure SUPÉRIEURE (`sleepAheadOf` : 6 h 30 → 7 h, pour un chiffre rond ; les repas ne sont pas retirés, décision
user). `sleepAheadNow(logic)` (`lib/hours_rank_now.dart`) : la durée du bloc Sommeil du programme de la journée vécue
(`logic.todayBlocks`, `isSleepBlock`, hors retiré / sauté), sinon la cible d'une nuit (`sleepTargetMin` : minimum de l'activité
Sommeil s'il fait ≥ 4 h, sinon 7 h 30 → 8 h). `weekHoursNow(logic, now)` = la jauge de l'app avec cette nuit, appelée par la carte
d'Aujourd'hui, la carte d'Organisation et la feuille des 7 jours — tout nouvel affichage de la jauge passe par elle, pas par
`weekHours` nu. Suivent le même chiffre : la ligne « Demain à fond », la bande vert clair du cadran et l'aiguille pendant un chrono
actif. Quand il sort plus d'heures qu'il ne peut en entrer, « à fond » peut être sous les heures d'aujourd'hui (la bande claire
disparaît). « Demain si rien » et les rangs ne changent pas. Tests : `test/week_hours_test.dart`, `test/sleep_ahead_test.dart`.

## Aujourd'hui sur un écran (2026-12-12, maquette validée « Aujourd'hui sur un écran », proposition B « la jauge en tête »)

Demande user : tous les widgets d'Aujourd'hui sur UN écran, sans défiler, rangés de façon cohérente. Mobile seulement ;
ce qui suit REMPLACE, pour la page Aujourd'hui, ce que les sections plus haut disent du tableau de bord (titre « TON
TABLEAU DE BORD », Programme + tuile carrée de la jauge, Journée parfaite + tuile carrée du mode, Badges à gauche avec
Objectifs et le rang empilés, lanceurs dans l'en-tête). De haut en bas :
- **En-tête** (`_header`, `today_view.dart`) : la date et la `ModePill` sur UNE ligne. Plus de « n / m blocs · restantes »
  (le compte est sur la tuile Programme) ni de lanceurs ici. Sur Demain, l'en-tête d'avant.
- **La carte des 7 jours** (`WeekHoursHero`, `week_hours_card.dart`, `hours-hero`, `DashboardTiles.hero`, module Analyse) =
  la jauge ET le rang, à la place de `WeekHoursTile` et `HoursRankTile` (supprimées). À gauche (`rank-tile`, tap =
  l'échelle de tous les rangs) : « 7 JOURS · RANG 17 SUR 25 » (❄ figé), le nom en entier (réduit s'il est long), la barre,
  « encore 1 h 50 pour le rang 18 », « 2 h 02 pour le garder » en ambre SEULEMENT quand le rang est en jeu (ou « figé
  pendant Le minimum »), puis « Demain si rien · 66 h · −4 h » (`hours-hero-tomorrow`, « rien ne sort » en vert) et
  « Demain à fond · 90 h » (`hours-hero-full`) quand l'aiguille parle de demain (`hoursShowsTomorrow`), sinon
  « Maintenant · Détente » (`hours-hero-now`). À droite (`hours-tile`, tap = la feuille des 7 jours) : ▼ ce qui tournait il
  y a 7 jours (`hours-tile-past`), la jauge de 106 px, les heures actives dessous (`hours-tile-active`). 150 px au moins,
  elle grandit avec un texte agrandi.
- **La grille** (`DashboardTiles`, `widgets/dashboard_tiles.dart`) : des tuiles ÉGALES, deux par rangée, dans l'ordre
  Programme · Discipline · Parole (ou Actions) · Objectifs · Badges · le mode du moment ; une tuile seule en fin de grille
  prend la largeur. Rangée de `kRowHeight` (100 px) au moins, à hauteur commune (`IntrinsicHeight` : jamais de
  `LayoutBuilder` dans une tuile — le trait rouge « maintenant » de la bande est placé par `Align`, `program-now`).
  Tuile (`_Tile`) : libellé + coin (`badge`), valeur sur une ligne (réduite si besoin, jamais coupée ; le titre du bloc de
  Programme, lui, est coupé), cases ou bande, sous-ligne (une ligne avec des cases, deux sans). Textes raccourcis pour la
  demi-largeur (`utils/dashboard_tiles.dart`) : Programme = le bloc en cours (sinon le prochain) en titre, « 2 / 5 » dans
  le coin, « fin 11:30 · puis 14:00 » / « prochain bloc à 14:00 » ; Objectifs « 2 / 3 au rythme » ; Badges « 3 séries » en
  ambre (`DashTile.warn`) + « à sauver ce soir : Lecture 12 j, Pompes 7 j +1 », ou « 4 cartes » + « ce soir : … », sans
  éventail de cartes (`CardFan` supprimé). L'escalier de la remontée fait 24 px.
- **Le mode du moment** = la sixième tuile, LARGE : Sniper = `SniperModeTile(wide: true)` (la lunette à gauche, « SNIPER »,
  les minutes visées `mode-tile-minutes`, « 4 cibles » ; session : « 2/4 touchées », préparé : « n prêtes ») ; Guérilla et
  Offensive = l'icône, le nom, sa phrase (`_modeTile`). En recharge la tuile porte le Sniper (`_tileKind`), pour que la
  grille garde six tuiles.
- **Les deux autres modes et Planifier** : ronds en bas à gauche, à la hauteur des boutons flottants
  (`_floatingLaunchers`, `today-launchers`, `launcher-<kind>`, `launcher-plan` ; posés dans le `Stack` de la page, fond
  plein). Ils se réduisent (`FittedBox`) pour s'arrêter avant la rangée des boutons flottants (`_fabRowWidth`) : environ
  36 px sur un écran de 390.
- Les cartes passagères (Recharge, session à reprendre, envie, bilan de saison, revue…) restent SOUS la grille. Marge basse
  de la page : 96 px (140 avant), juste de quoi dégager les boutons flottants.
Hauteur : 12 + 40 + 10 + 150 + 8 + 316 = 536 px de contenu, pour ≈ 650 px visibles sur un iPhone de 390 × 844 ; sur un
écran plus petit ou avec un texte agrandi, la page défile. `DashboardTiles(row: true)` (ancienne rangée web) n'a plus
d'appelant. Pas de test de la page entière (elle écoute Firestore) : tuiles, carte et tuile Sniper sont testées
(`test/dashboard_tiles_test.dart`, `test/sniper_scope_test.dart`).

## Garder ou gagner un rang (2026-12-21, maquette validée « Monter de rang »)

Demande user : voir, pas lire, l'effort qu'il reste pour garder ou gagner un rang, et une stratégie sur la semaine. Principe : **chaque
journée vécue remplace le même jour de la semaine passée** — faire plus = monter, faire moins = descendre. À l'écran on dit « mardi
dernier : 1 h 38 » et « la semaine passée », jamais « ce qui sort ». REMPLACE, dans la carte des 7 jours d'Aujourd'hui (`WeekHoursHero`),
la barre dorée et les lignes « pour le garder » · « Demain si rien » · « Demain à fond » · « Maintenant » (la feuille des 7 jours les
garde). Mobile seulement. Logique pure `utils/rank_plan.dart`.
- **Règle du jour** (`DayRule` / `dayRule`, `dayRuleNow` de `hours_rank_now.dart` : gardée avec sa jauge ; `activeMinBetween`,
  `week_hours.dart`) : `past` = les 7 jours vécus d'avant, `done` = aujourd'hui ; `needFor(rang)` = seuil du rang − les 6 derniers jours =
  ce que la JOURNÉE doit totaliser pour finir à ce rang à la bascule. Barre pleine largeur sous la jauge (`DayRuleBar`, `day-rule`) :
  heures actives du jour, un trait par rang (`marks` : le sien, le suivant, celui d'après sous 17 h), les heures dessous. Texte
  (`rank-tile-status`, `rank-tile-next`) : « Rang 15 gardé ce soir » · « Encore 1 h 13 pour garder le rang 15 » · « Ce soir, rang 14 si tu
  t'arrêtes là » (plus assez de temps avant la bascule) ; « encore 2 h 30 pour le rang 16 » ou « le rang 16 se jouera un autre jour ». Pied :
  « Demain · mardi dernier : 1 h 38 · facile de monter » (`weightOf` : ≤ 65 % de la moyenne du rang) / « dur à tenir » (≥ 130 %).
  Pendant Le minimum : pas de règle, « figé ». La carte fait environ 210 px.
- **Stratégie** (`showRankPlanSheet`, `widgets/rank_plan_sheet.dart`, tap sur la carte hors jauge) : rang visé un DIMANCHE (`planSunday` : celui de la
  semaine s'il reste 4 jours avec aujourd'hui, sinon le suivant), quatre rangs au choix, effort À PARTS ÉGALES (`evenEffort`, ce qui
  est fait aujourd'hui compris, 17 h au plus) ; une colonne par jour (barre = effort, pointillé = la semaine passée, vert = tu montes, ambre
  = tu descends, chiffre doré = rang du soir), tap = le jour réglable par 30 min (− / +), avec les heures déjà posées au programme en repère
  (`postedActiveMin` : hors pauses, besoins de base, détente). **T bleu** (2026-12-21,
  demande user) : le temps déjà posé au programme se voit sur chaque jour, un T dont le trait monte avec les blocs (`_PostedT`,
  `rank-plan-t-<i>` ; aujourd'hui il part de ce qui est fait et ne compte que ce qui reste à venir), rien de posé = pas de T ; sous la
  légende « au programme : 25 h 30 sur 58 h 38 à faire » (`postedOverPlan`, `rank-plan-ratio`). « Répartir à parts égales » efface les réglages. Rang visé et jours réglés
  gardés sur l'appareil (`RankGoalStore`, SharedPreferences `rank_goal`) jusqu'à ce dimanche. « Tous les rangs › » = l'échelle ; la liste des rangs
  s'ouvre au tap sur le titre du rang de la carte (« 7 JOURS · RANG 15 SUR 25 » + son nom, `rank-tile-title`, demande user 2026-12-22). Rien d'écrit dans le programme. Tests : `test/rank_plan_test.dart` (police Inter chargée ;
  `SHOT_DIR=<dossier>` y dépose deux captures).

**La semaine dans la carte des 7 jours** (2026-12-22, maquette validée « La semaine sous le widget des 7 jours », version A + la règle
gardée dessous, demande user) : dans `WeekHoursHero`, entre la jauge et la règle du jour (`day-rule`), `RankWeekChart`
(`rank_plan_sheet.dart`) = la stratégie du LUNDI au DIMANCHE, toujours sept colonnes (`hero-day-<i>` ; jours passés = ce qui a été fait,
en vert ou ambre pâle, sans T). Calcul = `rankBand` du web (`weekFactsNow`, gardé avec la jauge comme `dayRuleNow`). Toucher un jour = son
détail dessous (`hero-said`, `hero-detail`) ; « Ma semaine › » (`hero-week`) = « Monter de rang » ouvert sur ce jour. Colonne partagée avec
la feuille : `RankDayColumn`. Programme relu au plus toutes les 10 min ou quand celui du jour bouge. La ligne « Demain · mardi dernier… »
est retirée (`DayRuleTomorrow`, `weightOf`). Rien pendant Le minimum. La carte fait environ 355 px (210 avant) : la dernière rangée de tuiles
passe sous les boutons flottants ou demande de défiler (à l'essai).

**Planifier une journée depuis la stratégie** (2026-12-22, maquette validée « Planifier depuis la stratégie », lot 1 sur 3) : bouton
« Planifier mardi › » (`rank-plan-open-day`) sous le jour touché de « Monter de rang » → `showDayPlanner` (`widgets/day_planner_screen.dart`,
plein écran) : ‹ › jours, « 6 h sur 9 h 43 visées · il manque 3 h 43 » en direct (`postedActiveMin`, aujourd'hui = fait + ce qui reste posé), la
frise habituelle `DayTimelineView(onEmptyTap:)` — un simple TOUCHER dans le vide pose un bloc à cette heure, le reste peut rester vide
(ailleurs, l'appui long reste le geste) — et « Propose-moi la journée ». Choix du bloc : heure ± 15 min, durée (habituelle : 1 h 30 Deep work,
45 min Petites choses, 1 h activité, coupée au bloc suivant), Deep work · Petites choses · les 6 activités les plus chronométrées sur 30 jours
(`frequentActivities`) · « Toutes les activités › » (`showActivityPicker`) · « Écrire un titre, une tâche › » (saisie de la frise). Proposition
(`proposeEffort`) : Deep work et Petites choses jusqu'à **80 %** de l'effort visé (`kProposeRatio`, choix user : le reste du temps actif ne se
programme pas), 15 min d'air autour des blocs, 12 h 30 → 13 h 30 gardé sans repas posé (`proposeGaps`), écrit tout de suite avec « Annuler ». Ne
compte pas pour Cap tenu (posé par le mode Planification seulement). Lots suivants : rang visé et domaines de détente partagés
avec le web, puis le bandeau d'effort au-dessus de la grille de Cette semaine. Tests : `test/day_planner_test.dart` (frise remplacée,
`DayPlannerIo`).

**Rang visé et natures de domaine dans le compte** (2026-12-22, lot 2) : `data/meta.rankGoal {sunday, goal, edits}` (`RankGoal`,
`AppLogic.rankGoal` / `saveRankGoal`, champ REMPLACÉ en entier) — la feuille « Monter de rang » le relit à chaque dessin, donc suit un
changement fait ailleurs — et `data/meta.lifeNatures {<domaine>: nature}` (natures choisies à la main ; `LifeNatureStore` garde une copie
sur l'appareil, le compte gagne ; un domaine sans choix reste deviné par son nom, `guessNature`). Passage une fois de ce qui vivait sur
l'appareil : `_shareDeviceChoices` (main.dart). Les deux sont dans `kBackupMetaKeys`. Le web ne les affiche pas encore (lot 3).

**Monter de rang côté Claude** (2026-12-22, outils MCP, déployés au merge) : `get_rank_plan(goal?)` = rang du moment, ce qu'il faut
aujourd'hui, la stratégie jour par jour (effort visé · semaine passée · posé au programme · rang du soir) ; `goal` = simulation sans écrire.
`set_rank_goal(goal?, days?: [{date, minutes | null}], even?)` écrit `data/meta.rankGoal`, à la demande seulement, sans poser de bloc
(`schedule_day` pour ça). `plan_day` porte « EFFORT VISÉ » pour un jour d'une stratégie CHOISIE (80 % au plus). Les noms des rangs ne sont
jamais donnés à Claude (numéros seulement : ils se découvrent dans l'app) ; Le minimum = rang figé, rien à viser. Logique pure
`functions/src/rank_plan.ts` ↔ `rank_plan.dart`, `hours_rank.dart`, `week_hours.dart`, `life_natures.dart` (**garder alignés**).

**Le rang visé dans « Cette semaine »** (web, 2026-12-22, maquette validée « Rang visé sur le web », lot 3) : entre les jours et la grille,
un bandeau (`RankBand`, `lib/web/rank_band_view.dart`, `week-rank-band` ; calcul pur `lib/utils/rank_band.dart` : `weekFacts`, `rankBand`)
aligné sur les colonnes — rang du soir (numéros seulement : les noms se découvrent sur le téléphone), barre de l'effort visé (vert = plus
que la semaine passée, ambre = moins), pointillé = la semaine passée, T bleu = posé au programme, « 6 h sur 9 h 43 » ; un jour passé
montre ce qui a été fait. En tête : quatre rangs au choix, effort par jour ou « dimanche : rang 15 », temps posé sur temps à faire,
« Replier » (`week_band_folded`, par navigateur). Toucher une barre = réglage du jour (± 30 min, semaine passée, « Propose-moi la
journée » = `proposeEffort`, parts égales). Même stratégie que le téléphone et Claude (`data/meta.rankGoal`, passée par le shell :
`WeekView(rankGoal:, onRankGoal:)`). Une semaine hors stratégie le dit en une ligne ; Le minimum = « figé ». **Clic dans un créneau vide**
= « Mardi à 17:00, tu poses quoi ? » à côté du clic (`BlockPicker`, partagé avec l'écran Planifier du téléphone ; « Écrire un titre, une
tâche › » = l'ancien dialog). La petite jauge « posé sur capacité » de l'en-tête des jours est retirée. Le shell web pose désormais
`leisureActivityIds` (natures de `data/meta.lifeNatures`) : la détente ne compte plus comme du temps actif sur le web non plus.
Tests : `test/week_rank_band_test.dart`.

**Composer un bloc dès la création** (2026-12-22, retour user : il fallait créer le bloc puis le rouvrir) : dans Cette semaine web, « Composer :
mode, activité, projet, titre » (choix d'un créneau vide, `BlockPicker(compose:)`) et « + Ajouter un bloc » (panneau d'un jour) ouvrent la même
fenêtre que « Modifier le bloc », CE BLOC PORTE en tête (`_blockDialog(isNew:)`) ; le titre et la catégorie se remplissent d'après les choix.
Les choix en un clic du créneau (Deep work, activités fréquentes) restent. **Aussi dans Aujourd'hui web** (même jour) : clic sur un créneau vide de la frise, « + » d'un bloc,
« + Ajouter un bloc » et le dialog « Demain → » ouvrent directement cette fenêtre complète (`showNewBlockDialog`, `schedule_block_dialog.dart`) ; « Modifier le bloc » y reste l'ancienne fenêtre.

**Plus de capacité par jour** (2026-12-22, décision user) : UN seul chiffre par jour, l'effort visé. La capacité (`data/meta.weekCapacityMin`,
son dialog, « journée bloquée », `autoPlace`) est retirée et n'est plus lue. Des limites par jour de semaine (`data/meta.dayLimits`, « Mes
limites ») ont été en ligne quelques heures puis RETIRÉES (« ça complexifie pour rien ») : ne pas les réintroduire ; pour un jour particulier,
on règle sa barre dans le bandeau. Reste la **journée active** (`data/meta.dayWindow`, bouton « Journée » du rail de Cette semaine,
`DayWindowBar`, par demi-heures) : entre quelles heures proposer des blocs. « Planifier » une tâche (Plan d'action web, `dayLoad`) : jour
plein quand le temps actif posé atteint l'effort visé d'un rang CHOISI (`chosenEfforts`), sinon seuls les créneaux libres comptent.
`planWeekPrompt` envoie l'effort visé jour par jour.

**Historique des rangs** (2026-12-21, maquette validée, demande user : voir sa progression sur les mois) : dans « Tous les rangs », sous TA
SEMAINE (`RankHistory`, `widgets/rank_history.dart`, `rank-history`). En tête le PLANCHER, le vrai standard : « Ton plancher monte : 8,
puis 11, puis 14 » (`floorTrend` : le plus bas des trois derniers mois comparables ; mois entamé en route écarté, mois en cours dès 10 jours) ;
calendrier du mois ‹ › (rang de chaque fin de journée, plus doré quand il est haut, bleu quand figé ; tap = nom, heures actives du jour) ;
une ligne par mois (plus bas en vert, moyenne en trait blanc, plus haut ; tap = l'ouvre). Rien de stocké : `rankHistoryNow`
(`hours_rank_now.dart`) = `rankWeekNow(days:)` depuis `historyStart` (première semaine à ≥ 16 h tracées par jour, avant les chronos ont
trop de trous ; à défaut 7 jours après le premier chrono ; 400 jours au plus). Logique pure `utils/rank_history.dart`. Rien d'autre à
ajouter en statistiques (choix assumé), et pas dans Aujourd'hui. Tests : `test/rank_history_test.dart`.

## Blocs à glisser au doigt (2026-12-30, maquette validée « Blocs à glisser »)

Demande user : « un petit côté ludique, sans gros projet de gamification ». La FRISE d'une journée (`day_timeline_view.dart` : feuille
Programme en mode « Frise », écran « Planifier » d'un jour) se manipule ; ni points ni badges. REMPLACE l'ancien mode édition à poignées.
- **Maintenir** un bloc (190 ms) le décolle : il suit le doigt (`_ghostWidget`, overlay) avec ses heures, sa place en pointillés, les autres
  se poussent en direct, l'écran défile aux bords. **Tirer son bord bas** = sa durée. **Toucher** = la barre d'actions (heure exacte…).
- **Réserve** en bas (`BlockTray`, `BlockTrayController`, `widgets/block_tray.dart` ; cartes = `trayItems`, `utils/tray_items.dart` : Deep
  work · Petites choses · Détente, activités avec ce qu'il leur reste) : glisser une carte vers la journée, ou la toucher = premier trou de la
  journée active. Ramener un bloc en bas l'enlève (à l'instant ou jour à venir : direct ; bloc d'aujourd'hui : « Pourquoi ? »). Les
  messages et « Annuler » s'y lisent. Sous les cartes, des onglets (`tray-domains`, demande user : toutes les activités ne se glissaient
  pas) : « Suggérés » puis un par domaine = TOUTES ses activités-temps en cartes (`trayItems(only:)`),
  à leur durée habituelle (`usualMin`, médiane des chronos sur 90 jours ; sinon le minimum réclamé, sinon 1 h).
- **En-tête et bascule « Liste | Frise » fixes** en haut de la feuille Programme (`_programTop`, `today_view.dart`, demande user) : seul le
  programme défile dessous (`_programBody`).
- Règles pures `utils/block_push.dart` (`pushDay`, `firstFree`) : pas de 15 min, rien dans le passé ; ne bougent pas : fait, commencé, rendez-vous
  d'agenda, séance 🎯, Sommeil, prépa. Un bloc poussé sans place passe après l'obstacle ; aucune place = rien ne bouge.
- Écriture d'un geste en une fois : `FirestoreSync.placeScheduleBlocks`. Sons `UiSound.blockTick` / `blockDrop`, vibrations.
- **Associer une activité à un bloc déjà posé** (frise, demande user, comme `_stackOn` du web) : lâcher une carte d'activité SUR un rendez-vous
  d'agenda ou une séance 🎯 (fixes, donc rien à pousser) l'y associe (`_ontoAt` / `_link`) ; sur un bloc souple, la carte se pose et le pousse
  comme avant. Toucher n'importe quel bloc à faire › « Associer une activité » (`tl-link-activity`, « Aucune activité » pour l'enlever). Titre
  et heure d'un rendez-vous ne bougent pas, ceux du même nom suivent, l'activité est retenue (`mirrorActivities`, désormais lue aussi par la frise).
Tests : `test/block_push_test.dart`, `test/day_timeline_drag_test.dart` (`DayTimelineIo`, `SHOT_DIR=<dossier>` y dépose des captures).

## La liste du programme, pour faire sa journée (2026-12-30)

La frise construit la journée, la liste la déroule (`daily_schedule_view.dart`). Bloc en cours = grand bouton sans l'ouvrir (`_currentButton` :
lancer, « 10 min, malgré tout » en Flemme, ou « Arrêter · 23 min » quand SON chrono tourne ; un bloc de temps lance toujours son mode). Entre deux
blocs, « 1h30 libre » (`freeSlots`, `today_logic.dart`, ≥ 15 min, jamais dans le passé), toucher = nouveau bloc à cette heure, sans déborder.
Couleur = `blockDomainColor` (`utils/block_colors.dart`), la même qu'en frise : domaine de l'activité, sinon du projet. Un bloc qui passe minuit
montre sa vraie fin ; le Sommeil est hors du résumé (prévu, fait, nombre de blocs). Tests : `test/daily_schedule_list_test.dart` (`preview:`).

**Glisser dans la liste** (2026-12-30, maquette validée « Glisser dans la liste ») : la réserve de blocs est aussi sous la liste, et les lignes se
manipulent comme en frise (`ProgramListDrag`, `widgets/program_list_drag.dart` ; règles pures `dropInGap` / `dropBeside`, `utils/block_push.dart`).
Lâcher sur « 30 min libre » remplit le trou depuis son début, raccourci s'il le faut (la durée visée se lit avant de lâcher) ; lâcher entre deux
lignes (trait bleu) s'insère, les heures qui changent passent en jaune en direct ; ramener en bas enlève ; pas de place = rien ne bouge.
L'appui long DÉPLACE désormais une ligne : « Ajuster » reste dans le bloc ouvert et au toucher. La liste « à faire » (`onlyToDo`) et toute liste
sans `tray` gardent l'ancien appui long. Tests : `test/list_drop_test.dart`, `test/program_list_drag_test.dart` (`DailyScheduleView(io:)`).

## Heures actives : projets et bien-être (2026-12-29, maquette validée, choix « une barre, deux couleurs »)

Demande user : voir, dans les heures actives, ce qui va aux projets et ce qui va à soi. **Deux côtés, UN rang** : le rang compte les deux.
Les besoins de base (repas, douche) ne sont plus une part séparée : ils comptent dans le bien-être, donc dans les heures actives et le
rang ; la sieste compte avec le sommeil. Les sections plus haut qui parlent de « besoins de base » dans la jauge décrivent l'état d'avant.
- `HoursKind` = free · active (projets) · well · leisure · sleep (`isActiveKind`) ; `WeekHours.activeMin` = le TOTAL, `projectMin` /
  `wellMin` / `dayWell` = la répartition (`utils/week_hours.dart`). Force : sommeil > détente > bien-être > projets.
- Le côté suit le DOMAINE (`utils/active_sides.dart`) : choix à la main `data/meta.activeSides {<domaine>: well|project}`
  (`AppLogic.setActiveSide`, `kBackupMetaKeys`), sinon la nature : travail, argent, entretien → projets, le reste → bien-être ; détente
  et nuit à part. Registre `wellActivityIds`, posé par `refreshLeisure` ; vide sur le web, qui ne montre que le total.
- Écrans (`widgets/active_sides_view.dart`) : `ActiveSidesBar` (25 crans, projets en vert puis bien-être en violet `kHoursWell`) en bas de la
  carte des 7 jours (`hours-sides`, à la place de la règle du jour `DayRuleBar`, supprimée) et dans la feuille des 7 jours (« Ranger mes
  domaines › ») ; tap = « Ce qui compte pour toi » (`showActiveSides`). Cadran, colonnes de la semaine et jour par jour en deux couleurs.
- Serveur aligné (`functions/src/rank_plan.ts`) : repas comptés, faits comme posés au programme (`postedActiveMin`).
Tests : `test/active_sides_test.dart` (`SHOT_DIR=<dossier>` y dépose des captures).

**Jauge ronde, partie verte éclaircie** (2026-12-30, retour user : « on ne sait plus à quoi correspondent les différents traits ») :
REMPLACE ce que les sections plus haut disent de cette partie du cadran. Le foncé ne veut dire qu'UNE chose : ce qui part demain si rien
(bout uni des heures actives, vert ou violet foncé, `GaugeLayout.idleAt`). Retirés du dessin : hachures, crans de rang et trait doré
(`rankMarks` supprimé), bande « demain à fond » et son trait, filet des 7 jours d'avant (`showPrev`). Rangs = barre du bas ; « demain à
fond » et les 7 jours d'avant = en texte dans la feuille. Couleurs, tirets du temps libre, aiguille et triangle inchangés.

**Deuxième barre, le reste de la semaine** (2026-12-30, maquette validée, demande user : que le temps passé à se faire plaisir soit tracé
et « pas juste perdu dans la nature ») : sous `ActiveSidesBar`, dans la carte des 7 jours seulement (`WeekHoursHero`, `hours-rest`, tap =
la feuille des 7 jours), `RestBar` = 168 − 100 = 68 h pour le SOMMEIL ET LA DÉTENTE ensemble (choix user), mêmes cases de 4 h (68 % de la
largeur de l'autre), « 82 % tracé » à droite, puis « Semaine tracée 98 h sur 168 h · 58 % ». `kRestHoursMin`, `restTracedPct` (100 au
plus), `weekTracedPct` (`utils/hours_rank.dart`). Rien ne change pour le rang. La carte gagne environ 105 px de haut.
Ordre de la carte (2026-12-30, demande user) : jauge ronde, les deux barres, PUIS la semaine jour par jour (`RankWeekChart`).

**Couleurs des domaines sur les jauges** (2026-12-30, demande user : « que l'utilisateur retrouve ses repères ») : chaque partie (projets,
bien-être, sommeil, détente) prend la couleur du DOMAINE qui y pèse le plus sur les 7 jours : cadran, deux barres, parts et légendes, jour par
jour, « Ce qui compte pour toi ». `weekHours(domainColors:)` → `WeekHours.topDomain` / `kindColors` ; lire `hoursKindColor(kind, h)` (dessin,
couleur exacte) ou `hoursKindInk(kind, h)` (texte, éclairci si trop sombre), jamais `kHoursActive` / `kHoursWell`… pour une partie. Rien de
tracé ou domaine absent = couleur d'origine. Le total des heures actives est en blanc. Ne changent pas : temps libre, rang doré, vert / ambre
d'un état (rang gardé, effort visé). Les couleurs vert / violet citées plus haut décrivent l'état d'avant.
**Couleurs adoucies : essayées puis retirées** (2026-12-30, décision user) : la jauge montre les couleurs exactes des domaines, sans dégradé.

**La jauge à aiguille = tout le temps tracé, et le reflet** (2026-12-30, demande user : les deux barres séparent déjà l'actif du reste) :
REMPLACE ce qui précède sur la place de l'aiguille et le grand chiffre. Chrono en cours : l'aiguille pointe le BOUT de la partie qui tourne
(retours user le même jour : sieste en cours, puis « pourquoi au milieu ? » ; sur un projet elle dit donc le total) ; sans chrono, le bout de TOUT ce qui est tracé sur 168 h (`GaugeLayout.needleAt`) ; le chiffre dit ce total (« 98 h sur 168 h », `hours-tile-tracked`), les heures actives suivent
(« Dont 42 h actives »). Triangle = au bout de la partie qui tournait il y a 7 jours, absent si rien n'était tracé. Gardés : le bout foncé
(actif qui part demain si rien), le tour de l'aiguille au changement de mode, « Demain si rien / à fond » en texte (« 55 h actives · … »).
**Reflet** (maquette validée, animation A) sur `ActiveSidesBar` et `RestBar` : chrono en cours = une lumière glisse dans SA partie (boucle
`kReflectLoop` 2,4 s) et le point de sa légende bat ; sans chrono rien ne bouge ; animations coupées = la partie est plus claire. Boucle sans
fin : un test avec un chrono en cours utilise `pump`, jamais `pumpAndSettle`.
**L'aiguille redescend et s'éteint** (2026-12-30, maquette validée) : REMPLACE sa place sans chrono. Rien ne tourne = GRISE (`kNeedleOff`), posée
au début de la partie foncée (`idleAt` : où les heures actives retombent demain ; sans heure active, au bout du tracé). Un chrono = au bout
de la partie qui tourne, à sa couleur, lisérée de blanc avec un halo (`hoursNeedleColor`). `kNeedleTravel` = 1,5 s (une minute avant).
Le triangle reste blanc, le chiffre reste le total tracé.
Sa pointe s'arrête au bord intérieur de la bande, sans la couvrir (`kNeedleLength`, 2026-12-31, demande user).

**Jauge plus grande, « il y a 7 jours » sous le rang** (2026-12-30, maquette validée) : dans la carte des 7 jours, la ligne « ▼ il y a 7 jours
Productivitwo » (`hours-tile-past`, tap = la feuille des 7 jours) n'est plus au-dessus de la jauge mais à gauche, sous les textes du rang ; la jauge
passe de 106 à 148 px. Rien d'autre au-dessus du cadran.

**Carte des 7 jours allégée, feuille à deux onglets** (2026-12-30, maquette validée « Allégée ») : la carte garde l'essentiel, le détail vit
dans la feuille. REMPLACE ce que ce fichier dit du trophée (`rank-tile-pill`, retiré), des légendes et pourcentages sous les deux barres, de la ligne
du jour touché et de « Ma semaine › » (`hero-said`, `hero-week`), de la feuille des 7 jours (jour par jour, zone d'accélération, bloc du rang) et de
l'échelle `ranksOnly`. Carte : « 7 JOURS · RANG n », nom, état du jour, jauge ; `ActiveSidesBar(compact: true)` (« rang 11 / 25 ») ;
`RestBar` = « Sommeil et détente 54 h » + barre ; la semaine en colonnes. Touchers : titre du rang = onglet des rangs · reste à gauche = « Monter de
rang » · un jour = « Monter de rang » sur ce jour · jauge et barres = onglet « Ma semaine ». Feuille `showWeekHoursSheet(ranks:)` : « Ma semaine »
(jauge, OÙ VA TON TEMPS = les cinq parts `week-part-<k>` avec leur domaine principal, Ranger mes domaines, DEMAIN À LA MÊME HEURE en heures et
rang, l'aiguille et le triangle, explication repliée) et « Les 25 rangs » (rangs découverts · record, « Ma progression › » =
`showHoursRankSheet(progressOnly: true)`, liste `RankRows` ouverte sur le rang du moment). Tout nouveau détail va dans la feuille, pas sur la carte.

**L'objectif du moment** (2026-12-30, règle d'Emeric, maquette validée) : en haut d'Aujourd'hui, À LA PLACE DE LA DATE (icône drapeau à la couleur de la partie + « 8 h 13 de projets », coche une fois tenu,
`WeekPriorityTitle`, `week-priority` ; tap = l'objectif en entier, `WeekPriorityLine`, puis les 5 activités qui le font avancer avec les lignes du lanceur : `ActivityLauncher(goal:)`, tri `goalRows` = au programme d'abord, puis le plus en manque sur 7 jours, puis les plus chronométrées, jamais un besoin de base ; sans objectif la date revient), une ligne dit quoi faire grandir (`utils/week_priority.dart`, `weekPriorityNow`). Deux règles : heures actives > sommeil seul, bien-être >
détente seule. Ordre : bien-être s'il ne dépasse pas la détente (il compte aussi dans l'actif), sinon projets, sinon « Objectif tenu, profite » avec
le temps de détente possible. Dormir moins ne fait pas gagner : le sommeil à dépasser a pour plancher 7 × (cible − 30 min) (`sleepToBeat`), trait
blanc sur la barre des heures actives. Titre = l'objectif chiffré, phrase = ce qu'on y gagne. Un conseil : ne bloque rien, ne touche ni le rang ni
les badges ; absent pendant Le minimum. Mobile seulement. Tests : `test/week_priority_test.dart`.
**La détente se gagne par jour** (2026-12-31, maquette validée ; retour user : 12 h de détente proposées d'un coup après une journée de projets) :
REMPLACE « Objectif tenu, profite ». Bien-être d'abord comme avant ; puis la détente = le plus petit de : avance sur le sommeil, part du jour
(`leisureDayShare` : un septième de 68 h − sommeil, plus ce qui n'a pas été pris les jours d'avant, 4 h au plus), 68 h − sommeil − détente,
bien-être − détente ; avance et part sont comptées moins la détente de la journée vécue (`leisureMinSince`). À 5 min ou moins : projets
jusqu'au rang suivant, ou le retard sur le sommeil s'il est plus grand ; à 100 h, « Cible tenue » (seul cas de la coche). Projets et bien-être
s'écrivent avec un moins (temps qui reste), la détente sans moins avec un canapé (une coche se lisait comme déjà prise).
**La détente en réserve** (2027-01-01, retour user : « 4 h de détente » affiché tout le temps se lisait comme une incitation à s'arrêter) : REMPLACE la
détente comme objectif. En grand, toujours quelque chose à construire (bien-être, sinon projets ; « Cible tenue » à 100 h) ; en petit dessous, « 4 h de
détente en réserve » (`WeekPriority.reserve`, `week-priority-reserve`) : un droit, jamais une consigne. Aussi dans la feuille.
**Un seul chiffre pour le rang** (même jour) : l'objectif de projets vise le rang de CE SOIR (`rankTonight`, même `DayRule` que la carte des 7 jours), plus
l'écart de l'instant : garder le sien, puis le suivant s'il est jouable aujourd'hui, sinon « Rang 15 gardé ce soir ». Le retard sur le sommeil prime s'il est plus grand.
**La détente suit le pourcentage de la cible** (même jour, idée d'Emeric : avec 68 h à droite et 100 h à gauche, la réserve restait bloquée à 4 h) :
REMPLACE le calcul par part du jour (`leisureDayShare`, `leisureMinSince`, plafond de 4 h, retirés). Dès que l'actif dépasse le sommeil : réserve =
actif / 100 h × (68 h − 7 nuits à la cible de sommeil) (`leisureEarned`) − détente des 7 jours, sans dépasser le bien-être. Nuits de 7 h, 65 h actives :
65 % de 19 h = 12 h 21, moins 8 h prises = 4 h 21. La feuille de l'objectif dit d'où vient le chiffre (`reserveWhy`).

**L'objectif en heures actives** (même jour, retour user : pendant une louange, « −3 h 34 de projets » descendait) : le rang compte projets ET
bien-être, donc l'objectif du rang dit « −3 h 34 actives » (en blanc, pas la couleur d'une partie) et sa liste propose les deux (`WeekPriority.countsFor`) ;
« de bien-être » reste quand la détente l'a rattrapé. Pendant un chrono qui le fait baisser, en petit : « Louange compte · bien-être »
(`running`, `week-priority-running`). L'app ne choisit pas entre projets et bien-être ; ni sommeil ni détente n'ont d'objectif chiffré.

**Quoi faire maintenant** (2027-01-01, maquette validée, À L'ESSAI ; retour user : le temps jusqu'au rang suivant faisait doublon avec la barre et « ne dit
pas sur quoi passer du temps ») : REMPLACE l'objectif affiché en haut d'Aujourd'hui. Une activité, une durée, une raison (`NowChoiceLine`, `now-line` ; choix
pur `chooseNow`, `utils/now_choice.dart` ; état `nowChoiceNow`, `lib/now_choice_now.dart`) : le programme (en cours ou dans 10 min) → une activité de
bien-être si la détente l'a rattrapé → la plus en manque sur 7 jours (minimum seulement, pas celles prévues plus tard) → la détente, tout est couvert. Rond =
lancer pour cette durée (l'alarme sonne au bout, le chrono continue), ou arrêter ; texte = les suivantes (`ActivityLauncher(goal:)`). Le rang ne se lit
plus que sur la carte des 7 jours ; la détente en réserve est à droite de « Sommeil et détente » (`RestBar(reserve:)`, `rest-reserve`).

**L'aiguille qui soude** (2027-01-01, maquette validée « Le cordon ») : pendant un chrono d'heures ACTIVES (projets, bien-être ; jamais sommeil ni
détente), la pointe soude le bout de la partie en cours : point lumineux, étincelles, l'anneau rougit puis reprend sa couleur
(`WeldPainter`, `widgets/weld.dart`, couche à part `hours-weld` : le cadran n'est pas redessiné). MÊME battement que le reflet des barres
(`reflectBeats`, 2,4 s, sur l'horloge des images) : la soudure part quand la lumière touche le bout de la partie (`kWeldFrom`). Rien tant que
l'aiguille bouge, ni animations coupées. Boucle sans fin : `pump`, jamais `pumpAndSettle`, dans un test où un chrono actif tourne.

**Bulles et lampe à lave** (2027-01-01, maquette validée, demande user : « directement dans la jauge ») : pendant un chrono de SOMMEIL, des bulles
remontent la partie sommeil et le reste du cadran baisse sa lumière ; pendant la DÉTENTE, des gouttes de lumière dérivent dans la partie détente
(`CalmPainter`, `widgets/calm_gauge.dart`, couche `hours-calm`, à la couleur de la partie). Jamais d'étincelles là, rien sans chrono, ni tant que
l'aiguille bouge, ni animations coupées. Boucle sans fin aussi : `pump`, jamais `pumpAndSettle`, dans un test où un chrono de sommeil ou de détente tourne.

**La carte de routine qui se soude** (2027-01-01, maquette validée « Accueil soudure », étape 1 sur 3 ; mobile) : REMPLACE la tuile Badges
d'Aujourd'hui (tap = l'album, comme avant) et, avec le mode du moment, passe EN TÊTE de la grille, juste sous la carte des 7 jours
(`DashboardTiles.weld`, `WeldCardTile`, `widgets/weld_card.dart`). Un jour tenu = un trait, 7 traits = carte finie (cadre cuivre) jusqu'à demain,
puis la suivante ; un jour manqué n'enlève rien ; rien de stocké (`utils/weld_cards.dart`, routines quotidiennes). Une seule carte à la fois
(`pickWeldCard`) : chrono sur l'activité liée (le point avance sur le trait du jour, au battement des barres), trait qui vient d'être gagné
(se soude sous les yeux, attend le retour d'une feuille), sinon la plus avancée encore à tenir. Dessin = catalogue, même sans lien si le nom est
le même (`CatalogArt.drawingFor`), sinon la flamme ; un nouveau dessin du catalogue n'utilise que path, circle, ellipse, rect (`weldShapes`). Sans
routine quotidienne = l'ancienne tuile. À venir : dessin surprise (heures actives cumulées, 10 / 25 / 50 h, jamais perdues), puis l'Udarnik
(25 pièces, une par rang). On écrit « Udarnik ». Tests : `test/weld_cards_test.dart` (un chrono en cours : `pump`, jamais `pumpAndSettle`).

**Cartes dessinées, soudées pièce par pièce** (2027-01-01, demande user : « des dessins plus élaborés ») : les 23 cartes du catalogue sont
redessinées (`lib/catalog/routine_drawings.dart`, fabriqué par script, skill « dessins-de-cartes » ; ne pas retoucher à la main). Chaque dessin a 7
pièces `<g data-j="1">` … `7` au premier niveau, `data-weld` sur les contours : un jour tenu = une pièce (REMPLACE « un trait »). `WeldPieces`
(`widgets/weld_card.dart`) : le contour de la pièce du jour se soude (`kPieceTrace`, 74 % du temps), puis ses couleurs arrivent ; pendant un
chrono, jamais de couleurs avant que le jour soit tenu. Les pièces posées sont une image préparée (80 petites et 2 grandes en mémoire). La
flamme (routine sans dessin) se soude toujours trait par trait. Nouveau dessin = ces 7 pièces, chacune avec au moins un contour (testé).

**Seule la prochaine pièce est en pointillés** (2027-01-01, demande user : voir tout le plan « spoile » la carte) : les pièces suivantes
restent cachées, sur la tuile, la page de la carte et dans l'atelier (`paintWeldPieces`, et la flamme `_strokes`).

**Une carte, quatre paliers : 3, 7, 21 et 66 jours D'AFFILÉE** (2027-01-01, idée et règle d'Emeric ; REMPLACE « 7 traits », « 7 pièces »,
« finie n fois » et « un jour manqué n'enlève rien » partout ci-dessus et ci-dessous) : UNE carte par routine. 3 jours = l'ancien dessin simple,
soudé trait par trait (cadre fer) ; 7 = le dessin élaboré, une pièce par jour (cuivre) ; 21 = ses objets autour (argent) ; 66 = la scène entière
(or, « Carte complète », qui le reste). La série compte depuis le premier jour (3 jours tenus = 3 pièces sur 7). Un palier atteint est
ACQUIS ; un jour manqué remet la série à zéro (`WeldCard.run`) et tout ce qui était dessiné, jusqu'au record (`record`), repasse en
POINTILLÉS à redessiner ; au record, seule la prochaine pièce est en pointillés. Série = celle de l'app : un jour RATTRAPÉ (rythmes « Rattrapable » et
« Sur 7 jours », dans les 7 jours) la recolle et rend tout le dessin, la page de la carte le propose (`card-catch-up`) ; un jour gelé ne casse rien ;
une routine de la semaine ou du mois compte ses jours faits, sans retour à zéro. Rien de stocké. Durées et nombre de pièces : `kWeldStages`,
`kStagePieces` (`utils/weld_cards.dart`, seul endroit à changer) ; `weldPiecesAt(jours)` : une pièce de plusieurs jours soude son contour un peu
chaque jour, ses couleurs au dernier. Dessins : `lib/catalog/routine_scenes.dart` (`kRoutineSketches`, `kRoutineScenes` : 23 pièces, cadre
100 × 140, `data-base` = place du sujet ; « feu » = routines sans dessin), fabriqués par script, ne pas retoucher à la main.
`kRoutineDrawings` (100 × 100) ne sert plus qu'au catalogue et aux badges. La tuile propose la carte la plus près de son palier.

**L'atelier** (2027-01-01, retour user : « je retrouve pas les autres images ») : toucher la carte de routine ouvre `showWorkshop`
(`widgets/workshop_sheet.dart`), plus l'album directement : « Mes badges et mes séries » en tête (= l'album), puis CARTES FINIES (une carte finie une fois y
reste entière, « finie n fois », `WeldCard.rounds`), EN COURS, À DÉCOUVRIR DANS LE CATALOGUE ; tap = la carte en grand, ou le catalogue. Logique pure
`weldWorkshop`. Les routines de la semaine ou du mois ont aussi leur carte (une pièce par jour où elles sont faites) mais la tuile ne les propose
que pendant leur chrono ou après leur coche (`WeldCard.daily`). **Toucher la tuile = SA carte en grand** (même jour, retour user) : `showLiveCard`
(`LiveWeldCard`) continue la soudure du chrono en direct et pose la pièce si le jour est tenu entre-temps ; « Toutes mes cartes » ouvre l'atelier.

**Chaque coche soude** (2027-01-01, demande d'Emeric : « le fait d'avoir coché dessine ») : une routine en plusieurs fois (4 verres sur 5) soude sa part
du contour de la pièce du jour à chaque coche, sans chrono, sur la page de la carte comme sur la tuile (qui la montre quelques secondes, même après une
coche faite ailleurs) ; les couleurs n'arrivent qu'une fois la cible du jour atteinte. `WeldCard.need` / `hits` → `part`, `weldedDays` = position
dessinée partout (jamais `drawn` seul). Un chrono part de ce qui est déjà coché. « Annuler » recule sans étincelles.

**La page d'une carte** (2027-01-01, maquette validée ; retour user : « une page d'accueil mais centrée sur la routine ») : toucher la carte
d'Aujourd'hui, ou une carte en cours de l'atelier, ouvre `showCardPage` (`widgets/card_page.dart` ; REMPLACE `showLiveCard`). En haut la jauge, le
rang et les deux barres ; au milieu la carte et ses chiffres ; en bas UN grand geste. « Commencer · 25 min » ne ferme RIEN : chrono et soudure sous
les yeux, puis « Arrêter · encore 12:57 » (`onStopQuiet` : sans la question « c'était pour quoi ? »). « C'est fait » complète ce qui manque ; une routine
en plusieurs fois sans chrono propose « +10 » (`cardStep`). « Repousser » écrit les mêmes états que le lanceur (`nowSkippedByYmd`,
`routinePushedByYmd`, `nowDoneByYmd`) ; dans la tuile, une carte repoussée passe après les autres (`laterCards`), une carte écartée n'y revient pas
(`pickWeldCard(skip:, later:)`). Tests : `test/card_page_test.dart`.

**Toucher le dessin = la carte sur tout l'écran** (2027-01-01, demande d'Emeric : voir le détail de ce qui se soude) : sur la page d'une carte,
`_zoom` (`card_page.dart`, `card-zoom`) montre la même `LiveWeldCard` en pleine largeur, la soudure du chrono continue ; deux doigts pour
s'approcher (×5), toucher pour revenir. Images des pièces en grand : 1280 px de large.

**Ce qui a déjà été dessiné reste, ÉTEINT** (2027-01-01, retour d'Emeric : les pointillés partout font brouillon, repartir d'une carte vide serait
dommage ; REMPLACE « repasse en pointillés » ci-dessus) : après une série cassée, les pièces jusqu'au record restent en gris sombre
(`_kCold`, `paintWeldPieces(known:)` ; le dessin simple garde son trait éteint) et chaque jour tenu en rallume une. Seule la prochaine pièce est en
pointillés.

**Une carte par activité** (2027-01-01, validé par Emeric, mobile) : les HEURES de chrono soudent la carte d'une activité, 10 h = dessin simple
(7 pièces, cuivre), 25 h (14, argent), 50 h = scène entière (23, or). Heures acquises, celles d'avant comptent, rien ne redevient gris ; rien de
stocké (`utils/activity_cards.dart`, seul endroit des paliers). Ni sommeil ni repas ; une activité sans dessin n'a pas de carte : le dessin se trouve par
les mots du nom (`_kWords`). Dessins `lib/catalog/activity_scenes.dart` (fabriqués par script, ne pas retoucher à la main). Écrans : MES ACTIVITÉS
en tête de l'atelier, SA CARTE dans la fiche d'activité, en grand au toucher ; soudure en direct pendant le chrono
(`widgets/activity_card_view.dart`). Ajouter un dessin = sa scène + ses mots. Tests : `test/activity_cards_test.dart`.
**La tuile d'Aujourd'hui suit le chrono** (même jour, bug user : Motivation relancée, « Lire la Bible » s'affichait) : chrono en cours = la routine
encore à tenir qu'il soude, sinon la carte de l'activité (`WeldCardTile.activity`, tap = en grand + « Toutes mes cartes »), sinon la routine liée même
déjà tenue (`pickWeldCard`) ; la prochaine routine à tenir seulement sans chrono, ou si rien n'est dessiné pour lui.

**L'Udarnik des rangs** (2027-01-01, maquette validée, étape 2 sur 3 ; mobile) : un rang = une pièce du même dessin (25 pièces, des bottes au regard, `lib/catalog/udarnik_drawing.dart`,
fabriqué par script, ne pas retoucher à la main). Il suit le rang : une pièce peut repartir, figé pendant Le minimum, rien de stocké. Jamais de plan
ni d'annonce de la suite ; il s'appelle « Qui est-ce ? » tant que le rang 25 n'a pas été atteint (`udarnikTitle`). Trois endroits seulement (`widgets/udarnik_view.dart`) : en
tête de l'atelier (`UdarnikRow`, module Analyse), à un rang GAGNÉ (`showRankPiece` : la nouvelle pièce se soude, REMPLACE le message « Promu » du bas ;
attend qu'on soit revenu sur Aujourd'hui), sur la carte du sommet. Un rang perdu garde son message. Peinture partagée avec les cartes :
`paintWeldPieces(plan: false)`. On écrit « Udarnik », jamais « Oudarnik ».

**L'histoire des 25 rangs, mise de côté** (2027-01-01, retour user : « j'aime pas les histoires finalement ») : `kRankStoryEnabled = false`
(`lib/gamification_flags.dart`) ; rien n'en est affiché, un rang gagné rouvre `showRankPiece` (la pièce de l'Udarnik). Dessins et textes gardés ; ne pas
la reproposer. Le paragraphe suivant décrit l'état d'avant.

**L'histoire des 25 rangs** (2027-01-01, idée d'Emeric ; mobile, module Analyse) : Micha part de la brouette où il fait la sieste et finit Udarnik. Un
rang = un épisode (dessin + deux phrases), cinq chapitres de cinq (`lib/catalog/rank_story.dart` ; dessins `rank_story_drawings.dart`, 7 pièces
`data-j` chacun, fabriqués par script, ne pas retoucher à la main). L'épisode du rang SUIVANT se construit au fil des 4 h qui y mènent et se soude
pendant un chrono d'heures actives. **Rang acquis** : tenu à la fin de 21 journées closes d'affilée (`keptRank`, `kRankKeepDays`, journées figées
comprises) ; son épisode et ceux d'avant ne repartent plus, cadre cuivre, retenu dans `data/meta.rankKept` (le plus grand gagne, annoncé une fois). Les
autres épisodes suivent le rang : un épisode perdu reste lisible, grisé, « À regagner ». Un titre ne se lit qu'une fois son rang atteint ; jamais
« Udarnik » avant le 25. Logique pure `utils/rank_story.dart`, état `rankStoryNow` (`lib/hours_rank_now.dart`), écrans
`widgets/rank_story_view.dart` : `RankStoryRow` en tête de l'atelier et de l'onglet « Les 25 rangs », `showRankStory` au toucher, et
`showRankEpisode` à un rang gagné (REMPLACE `showRankPiece` : l'épisode se finit en grand, la pièce de l'Udarnik se soude à côté). L'Udarnik continue
en parallèle, lui suit le rang du moment. Tests : `test/rank_story_test.dart`.

**Une carte dont le jour est fait quitte la page** (2027-01-01, demande user) : dans la tuile d'Aujourd'hui, une pièce gagnée se soude
(`kWeldGain`), reste quelques secondes (`kWeldStay`) puis laisse sa place à la prochaine routine à tenir ; toutes tenues = « Tout est soudé
aujourd'hui » sans carte (`weld-all-done`, tap = l'atelier). `pickWeldCard` rend null dans ce cas.

**La liste des 25 rangs** (2026-12-30, demande user) : à côté de « 7 JOURS · RANG n SUR 25 », un trophée doré (`rank-tile-pill`) porte le nombre
de rangs découverts ; toucher le titre ou le trophée ouvre `showHoursRankSheet(ranksOnly: true)` : les lignes de l'échelle SEULES, du sommet au
plancher (une grille de trois par ligne a été essayée puis retirée, décision user). L'échelle avec la semaine et le calendrier reste derrière
« Les rangs › » (feuille des 7 jours) et « Tous les rangs › » (stratégie).

**La barre des heures actives garde ses 25 rangs** (2026-12-31, retour user) : la version graduée sur le meilleur rang avec une case dorée a été
essayée une journée puis RETIRÉE (« trompeur » : plus longue que la barre du sommeil avec moins d'heures). `ActiveSidesBar` = 100 h, `RestBar` = 68 h :
une heure prend la même largeur sur les deux, ne jamais les mettre à des échelles différentes. « rang 11 / 25 » à droite ; une petite coupe
dorée (`active-sides-best`, demande user) marque la case du meilleur rang (`hoursRankTop`), le détail est dans l'onglet « Les 25 rangs ».

**Cacher une activité jusqu'à une date** (2026-12-30, demande user : « pas d'intervention avant lundi ») : appui long dans le lanceur (et la
feuille de l'objectif) → CACHER JUSQU'À : Demain · Lundi · Une date… = le jour où elle REVIENT. `AppLogic.hideActivityUntil` = `snoozedUntil`
(23:59 la veille) + un gel de la même durée (`withHideFreeze`, ajouté sans toucher aux gels déjà posés), donc rien n'est réclamé d'ici là ;
`clearSnooze` lève les deux. Confirmation avec « Annuler » dans la feuille même, puis « Cachées · n » repliée en bas du lanceur (« Remettre »).
La « pause jusqu'à » de la fiche masque toujours sans geler.

## Cinq onglets en bas, une bande et un petit ■ (2027-01-02, maquette validée, mobile)

Organisation · Projets · Routines · Activités · Aujourd'hui (toujours tout à droite ; Actions à la place de Projets avec `hideProjectsTab`). REMPLACE la
bascule « Aujourd'hui | Routines », la feuille du lanceur d'activités et tous les boutons flottants décrits ailleurs. ROUTINES (`RoutineLauncher`) et
ACTIVITÉS (`ActivityLauncher(asPage: true)`) sont des pages : lancer un chrono ou un minuteur n'en fait JAMAIS sortir ; une routine tenue garde son ✓ un
instant puis se replie. L'icône Routines porte ce qui reste à faire. Rester dans Routines est retenu, app fermée comprise (`RoutinesModeStore`, écrit
seulement par `_openTab` = un choix de la personne). Pendant un chrono : la BANDE en haut de tous les onglets dit
ce qui tourne et son temps (`RunningBand` ; le temps qui RESTE pendant un minuteur), et un petit ■ flottant l'arrête (`StopChronoButton`, sans nom,
trop de place), sauf dans Routines. Plus de choix Focus / Tout : ACTIVITÉS ne montre que ce qui reste à couvrir sur 7 jours, ROUTINES que ce qui reste à
faire, et un petit bouton flottant propre à l'onglet ouvre TOUTES les activités (▶, `AllActivitiesButton`, sous le ■, `_showAllActivities`) ou TOUTES les
routines (`AllRoutinesButton`, `_showAllRoutines`, `RoutineLauncher(everything: true)` ; à droite, choix d'Emeric : la marge basse de la liste laisse remonter la dernière ligne) en feuille. Ne pas remettre d'autre bouton flottant, ni de carte EN COURS dans Activités (elle reste dans la feuille de
l'objectif, qui cache la bande). Les anciens boutons : noter une idée = l'ampoule de la barre du haut ; une action du jour = la tuile
Actions / Parole d'Aujourd'hui, toujours là (« + Ajouter » quand rien n'est visé) ; action ou projet = le + de la barre de Projets. La feuille des
activités sert à ce ▶ et à l'objectif du moment (`_showGoalActivities`). Tests : `test/ui/routines_page_test.dart`, `test/stop_chrono_button_test.dart`.

## Aujourd'hui épuré : modes et ronds éteints (2027-01-02, demande d'Emeric, mobile et web)

Il épure l'app pour ceux qui la découvrent : on ÉTEINT, on ne supprime pas. Deux drapeaux dans `lib/gamification_flags.dart` :
`kMoodModesEnabled = false` (modes Flemme · Normal · En forme : l'app est toujours en Normal ; plus de pilule, de question d'élan, de carte
Recharge, de « malgré tout » / « à fond », ni de ligne d'élan dans Sommeil, Sport, la Revue, les badges du jour et le widget iOS) et
`kTodayLaunchersEnabled = false` (ronds Guérilla, Offensive et Planifier en bas à gauche). Les pointages restent en base. La tuile Sniper reste ;
Guérilla et Offensive s'ouvrent encore depuis un bloc de temps, un projet ou une session à reprendre ; Planifier depuis la routine « Planifier ma
journée » et la carte du coucher. Ce que ce fichier dit ailleurs des modes et de ces ronds décrit l'état d'avant. Un test qui porte sur
le mode met `kMoodModesEnabled = true`.
**Les deux jauges verticales du bord gauche sont retirées** (même jour, demande user : elles mangeaient la largeur) : le contenu prend 16 px de marge des
deux côtés. Les heures de la journée aux couleurs des domaines se lisent sur la pilule 24 h de la barre du haut (tap = le détail).

## Aujourd'hui, une chose à la fois (2027-01-02, maquette validée, mobile)

`kTodayFocusPage = true` (`lib/gamification_flags.dart`) REMPLACE la ligne du haut et la grille de tuiles d'Aujourd'hui : rien n'est supprimé, on éteint. Trois
cartes sur un écran, sans ligne de titre (`widgets/today_focus_cards.dart`) : **Maintenant** (`NowBigCard`, même choix que `nowChoiceNow` ; la carte qui se
soude à droite, `WeldCardTile(faceOnly:)`, Commencer / Arrêter · Autre · « Ensuite 14:00 · … »), **Aujourd'hui** en trois chiffres (`TodayFiguresCard` : temps
fait = programme, actions faites, routines à faire ; `dayFigures`) et **7 jours** (`WeekHoursHero(compact: true)`, la semaine en sept petites jauges).
Sniper = bouton rond en bas à droite avec sa vraie lunette (`SniperModeTile(fab: true)`) ; la droite des sept jauges lui reste libre. Discipline, Objectifs,
Badges et Parole n'ont plus de tuile ici. Fermer le Sniper n'affiche AUCUN message (il cacherait ce bouton) et, app ouverte, la fin d'un
tir sonne sans bannière (`AppDelegate`, titre « ◎ Touché »). Les cartes passagères restent dessous. La bande du chrono et le petit ■ ne s'affichent pas dans Aujourd'hui
(`showsNowCard`, la carte dit et arrête) ; pendant Le minimum, la date et la bande reviennent. Ne pas y remettre de liste d'activités.
Tests : `test/today_focus_cards_test.dart`.

## Petits sons de l'interface (2026-12-12, premier lot : trois sons, demande user « comme un jeu vidéo »)

On sonorise ce qui VALIDE quelque chose, jamais la navigation. `UiSounds.play(UiSound.check | plus | hit)` (`lib/ui_sounds.dart`) :
**coche** (action ou étape faite : le « Oui, c'est fait » de `confirmDone` — `sound: false` quand un autre son suit —, une étape cochée
dans `StepsSection`, la page focus, le projet déplié, l'écran bloc, Enchaîner, la séance, l'Offensive, « Action faite » d'un contenant
du Sniper, le glisser vers la droite de Projets et d'Actions ; jamais en décochant), **+1** (dans `AppLogic.incHabit` et `incHabitWithAssocEvent` — le lanceur de routines du bouton flottant et son compteur passent par le second, oublié au premier lot — quand `delta > 0`
posé à la main : pas les coches du chrono `hitIds`, ni `sound: false` = +1 automatique d'une séance de sport, fin d'un minuteur où
l'alarme sonne déjà, tir entier du Sniper), **Touché** (l'impact d'un tir entier du Sniper). Sur iPhone seulement : canal natif
`productivitwo/sounds` (`AppDelegate.playUiSound`) = un `AVAudioPlayer` par son, gardé, AU VOLUME DU TÉLÉPHONE. **Session audio** (le
package `alarm` la règle en `.playback` pour ses minuteurs, son réveil en dépend) : `UiSounds` lit `Alarm.hasAlarm()` avant chaque son —
aucun minuteur en attente → le natif passe la session en `.ambient` (le son se tait en mode silencieux et se mêle à la musique) ; un
minuteur en attente (ou le doute) → `keepSession`, on ne touche à rien, le son passe alors aussi en mode silencieux. Ne jamais changer
la catégorie pendant qu'un minuteur attend. Le premier essai par sons système d'iOS (`AudioServicesPlaySystemSound`) ne s'entendait
pas sur le téléphone de l'user (sonnerie à fond, silencieux éteint, cause non trouvée) : abandonné le jour même. Android et web : rien
pour l'instant. Réglage PAR APPAREIL : Paramètres › « Sons de l'app » (`UiSoundsSetting`, `widgets/ui_sounds_setting.dart`,
`settings-ui-sounds`, SharedPreferences `ui_sounds_on`, allumé par défaut, `UiSounds.load` au lancement) ; allumé, la ligne « Écouter :
Coche · +1 · Touché » (`settings-ui-sound-<nom>`) joue chaque son et affiche ce que l'appareil répond (`UiSounds.test` →
`uiSoundStatusLabel` : « Joué · volume du téléphone à 62 % », « Pas joué : … »).
**Palette choisie le 2026-12-12** (retour user : plus discret, moins aigu, surtout le +1 ; il a écouté 17 sons sur une page et pris
les trois suggérés) : coche = une note ronde, mi 659 Hz ; +1 = deux notes douces qui montent, sol → do (392 → 523 Hz), sans attaque ;
Touché = le coup sourd puis deux notes, sol → do. Tout est environ une octave sous le premier lot (do · si · mi aigus) et moins fort
(pic 0,28 à 0,36 au lieu de 0,45 à 0,5). Le haut-parleur d'un iPhone rend mal les sons très graves : ne pas descendre sous ≈ 350 Hz
pour une note qu'on doit entendre.
Fichiers `assets/audio/ui_check.wav` · `ui_plus.wav` · `ui_hit.wav` = sons de SYNTHÈSE fabriqués par `tool/make_ui_sounds.py` (aucun
droit tiers ; retoucher le script puis le relancer pour changer un son). Tests : `test/ui_sounds_test.dart` (`UiSounds.debugOnPlay`).
Nouveau son = une valeur de `UiSound` + son fichier + l'appel à l'endroit du geste ; ne pas sonoriser onglets, feuilles ni défilement.
**Rang gagné, rang perdu** (2026-12-16, demande user : « des bruitages quand on gagne, quand on perd un niveau ») : deux sons de
plus, `UiSound.rankUp` (`ui_rank_up.wav` : « Fanfare », ta-ta-taaa — do, do, puis sol tenu —, timbre de cuivre `BRASS`) et
`UiSound.rankDown` (`ui_rank_down.wav` : « Trombone », wah, wah, waaah — si bémol, la, puis la bémol qui glisse vers le bas, `glide`
du script), choisis par l'user le 2026-12-16 sur une page d'écoute de cinq propositions chacun (avant : un arpège et deux notes douces). Joués par
`_noteRank` (`today_view.dart`) au moment de l'annonce « Promu » / « Rétrogradé » (`rankChangeSound(from:, to:)`,
`lib/ui_sounds.dart`), donc une fois par changement vu sur l'appareil ; le sommet découvert joue le son du rang gagné avant sa
carte. Rien pendant Le minimum (rang figé), ni au premier passage. Paramètres › Sons de l'app : « Écouter : … · Rang gagné · Rang
perdu » (`settings-ui-sound-rankUp` / `-rankDown`), sous-titre « Coche, +1, tir du Sniper, rang ».

## Sniper allégé (2026-12-13, maquette validée « Sniper, plus simple »)

Retour user : trop de texte dans le Sniper, « tout ce qui se gagne, tout ce qui se perd ». Règle : **une cible = un nom, une
durée, un bouton** ; les lunettes, le chargeur, l'impact et le carton ne changent pas, seul le texte diminue. Ce qui suit
REMPLACE, pour l'affichage, ce que les sections Sniper plus haut disent des étiquettes de gains, des couleurs d'enjeu, des
listes « hors de portée » / « plus tard » et du bilan. Le calcul ne change pas : enjeux, ordre (ce qui se perd ce soir
d'abord), montants, badge.
- **Couleurs = le domaine** : `sniperTargetColor(t, domains)` (`widgets/sniper_scope.dart`) = la couleur du domaine de la
  cible (activité ou routine, sinon projet, porteuse, objectif ; bleu du mode sans domaine), sur son arc et son numéro,
  dans le viseur, le tir et la tuile du mode (`SniperModeTile(domains:)`). `sniperGainColor` et `SniperTargetDot` sont
  supprimés : plus aucune couleur ne désigne un enjeu.
- **Viseur** : plus d'étiquettes de gains sous une cible (`_chips` supprimé) ; UNE ligne grise (« il manque 20 min »,
  « estimé 15 min », « 0 / 20 aujourd'hui ») ; plus de titre « CE QUI TOMBE · … » (un titre seulement pour « CIBLES · DANS
  TON ORDRE » et « DANS LE BLOC · DANS SON ORDRE » ; les titres par moment restent) ; plus de lignes d'aide (pause de 2 min,
  appui long : elles sont dans le ⓘ). Hors de portée ET plus tard tiennent derrière UNE ligne fermée par défaut
  (`sniper-more`, remplace `sniper-later` : « Plus tard · 3 cet après-midi » quand il n'y a que ça, sinon « n autres
  possibles · plus tard ou hors de portée », « voir » / « replier ») ; les écartées restent visibles.
- **Tir** : plus de « CE TIR FAIT TOMBER ». **Touché** : plus de « VIENT DE TOMBER ».
- **Bilan** : sous le titre, « 39 min tirées pour 37 min visées · précision 95 % » (`sniper-precision`, « sur n tirs » quand
  une cible a été faite ailleurs) à la place des trois cases ; FAIT (ex-TOMBÉ) = le nom et ce que le tir a donné
  (`_resultOf` : « 20 min pile », « 17 min · +2 min », « +10 », « relevé noté », « faite ailleurs »), jamais les gains ; le
  bloc du badge devient une ligne « Session comptée · 3 sessions Sniper sur 5 » (`sniper-count-line`).
- ⓘ `kRuleSniper` : carte « Les couleurs », l'ordre et l'ajustement disent ce que les lignes d'aide disaient.
Tests : `test/ui/sniper_screen_test.dart`, `test/sniper_scope_test.dart`.

## Confirmation avant de cocher (2026-10-30)

Toute coche d'un SIMPLE TAP d'une action ou d'une tâche (rond d'une ligne d'Actions, feuille d'action, bouton « Fait », projet
déplié, fiche de tâche, fiche d'action, fiche d'activité, écran bloc) passe par `confirmDone(context, title:, task:)`
(`widgets/confirm_done.dart` : « Action faite ? / Tâche faite ? » · Annuler · « Oui, c'est fait »). Exceptions : le glisser vers la
droite dans Actions (geste délibéré qui propose déjà « Annuler », `_toggleDone(confirm: false)`), « Étape faite » et les écrans
d'exécution (page focus, Enchaîner, séance). Décocher ne demande jamais confirmation.

## Suppression : soft-delete partout

Ne jamais faire `delete()` direct sauf cas explicite.
Utiliser `deleted: true` (domaines, activités, routines) ou `status: archived/deleted`.
`FirestoreSync` merge par ID — un doc absent côté Firestore ne supprime rien côté local.

---

## Cloud Functions (`functions/src/index.ts`)

~18 Cloud Functions HTTP (Node 20, 2nd Gen), groupées par rôle (👤 = action user, 🔌 = webhook/cron/MCP, 🛠 = admin).
`markPlanItemDone` (dayPlan mort) et les 16 fonctions sociales/jeu de `social.ts` ont été **supprimées** (pivot productivité).
Auth `mcpHandler` : header `Authorization: Bearer <token>` recommandé (l'URL `/mcp/{uid}/{token}` reste supportée en legacy).
Secrets : toute comparaison passe par `secretsMatch()` (temps constant) — jamais `===` sur un secret brut.

**MCP & Gantt** — `mcpHandler` (MCP remote JSON-RPC, connecteur claude.ai) · `pushGantt`, `pushAssistantMessage` (endpoints du MCP local) · `structureProject`
**Coaching** (`coaching.ts` — ⚠️ la brique Espace Coach EXISTE, ne pas recréer de lien coach-coaché côté client) — `coachApi` 👤 (coach : listClients/createClient/updateClient/deleteClient/invite/consentLink/dashboard/message ; droit coach = doc `coaches/{uid}.active`, posé via admin) · `coachConsent` 🔌 (page web de consentement du coaché, lien 14 j révocable) · `coacheeApi` 👤 (coaché : getLink/updateSharing/revoke). Fiches `coaching/{id}` + journal `consent_log` = collections racine **server-only** (aucune règle Firestore). Le dashboard est composé côté serveur, minimisé au périmètre consenti (`sharing.domainIds` opt-in + granularité statuts/détail). **Granularité « état »** (2026-10, `sharing.state`, opt-in à part dans « Mon coach ») : l'élan de la semaine (`elan` du dashboard, via `functions/src/elan.ts`) n'est composé que si elle est accordée ; les **badges** (`badges`, depuis l'instantané `data/badges`, séries filtrées aux domaines partagés) sont des faits toujours joints. Rapport de pré-séance et console web 8a les affichent. UI : console web 8a (`lib/web/coach_console_screen.dart`, bouton 🎓) + pipeline fiches (`coaching_screen.dart`) · mobile coaché « Mon coach » (`lib/widgets/coach_space_sheet.dart`).
**ORION** — `orionWebhook` 👤 (cycle sur demande) · `orionCron` 🔌 (cycle auto) · `orionBrief`, `orionRunCount`, `orionSaveConfig`
**Auth & accès web** — `sendMagicLink` 👤 (**gaté** : allowlist / compte existant / acheteur formation) · `getCustomToken` · `getVisionAccess` (statut Vision/Pro)
**Pro / Entitlements** — `revenueCatWebhook` 🔌 (RevenueCat iOS+Android → écrit `subscriptionUntil`)
**Formation / Onboarding** — `generateFormationAccess` 🔌 (webhook systeme.io) · `applyFormationProfile` · `onboardingChat` (Vision)
**Admin / Dev** — `adminProductivitwo` 🛠 (UI `/admin.html` ; actions globales `listUsers`, `addAllowlist`, `removeAllowlist`, `deleteUser`, `checkAccess`, `setPro` + édition Gantt par uid) · `githubWebhook` 🔌 (notif PR)

**Fichiers Cloud Functions** :

| Fichier | Rôle |
|---------|------|
| `index.ts` | Tous les exports HTTP (MCP, ORION, auth, Pro, admin, webhooks) |
| `execute.ts` | Implémentation de chaque outil MCP |
| `tools.ts` | Définitions inputSchema des outils MCP |
| `models.ts` | Constantes `MODELS` (Haiku/Sonnet), `getModel(taskType)`, `logTokenUsage()` |
| `orion.ts` | Cycle ORION (boucle LLM + tools) |
| `orion_tasks.ts` | Tâches déterministes ORION (sans LLM) |
| `prompts.ts` | Prompts MCP et template HTML document |
| `db.ts` | Instance Firestore admin + helper **`effectivePro(data)`** (statut Pro) |
| `types.ts` | Types TypeScript partagés |

**Ajouter un outil MCP** = 4 étapes :
1. Définir `CONST_TOOL` dans `tools.ts` (inputSchema)
2. Écrire `executeXxx()` async dans `execute.ts` + l'ajouter au bloc `export {}`
3. Ajouter dans `tools/list` (tableau dans `mcpHandler` — `index.ts`)
4. Ajouter le `else if` dans `tools/call` (`index.ts`) + importer depuis `execute.ts`

Après modification : `npm test` dans `functions/` (compile puis teste) ; le déploiement se fait tout seul au merge.

**Trajectoire des objectifs** (2026-10, lot 1 = modèle + MCP + logique pure, rien de visible) : `StrategicObjective.metric
{label, unit, startValue, targetValue}` (version chiffrée de `kpiTarget`, qui reste le texte), `readings[] {id, date
YYYY-MM-DD, value, note}` (un par jour, le dernier remplace), `checkInEvery` (jours, défaut 7). Logique pure
`lib/utils/objective_trajectory.dart` ↔ `functions/src/objective_trajectory.ts` (**garder alignés**) : MOYENS = minutes
cumulées sur les activités engagées depuis le début (`startDate`, sinon `createdAt`) vs Σ `weeklyMin` × semaines écoulées ;
RÉSULTAT = dernier relevé vs droite `startValue → targetValue` sur [start, end] ; statut ≥ 110 % ahead · ≥ 85 % onTrack ·
sinon behind ; `readingDue` = dernier relevé (ou début) ≥ `checkInEvery` j. La jauge hebdo (`objective_progress.dart`) ne
change pas. MCP : `save_objective {metric | null, checkInEvery}`, `log_objective_reading(objectiveId, value, date?, note?)`,
`list_objectives` → `trajectory` + 12 derniers `readings`, résumé compact (`get_user_context`, `plan_day`) → `metric`
avec dernier relevé + `readingDue`, `weekly_review` (donc `plan_week` étape 0) liste les relevés dus. **Lot 2 (livré)** :
fiche objectif mobile `widgets/objective_trajectory_sheet.dart` (tap sur un objectif dans Objectifs) = jauge hebdo des
engagements, « Depuis le début · temps investi » (barre fait / total, repère « attendu aujourd'hui », avance / retard),
« Résultat » (graphe `fl_chart` : droite attendue pointillée, relevés, cible, trait aujourd'hui ; « Noter un relevé » =
valeur + date + note, `upsertReading`), Atteint / Archiver / Éditer ; les sessions sont relues depuis le début de
l'objectif (`fetchRecentSessions`). L'édition (`objective_edit_sheet.dart`, étape Mesurable) pose la métrique
(libellé, unité, aujourd'hui → cible) et le rythme de relevé (3 / 7 / 14 / 30 j) et conserve les relevés. **Lot 3 (livré)** :
carte « Relevé de la semaine · n » (`widgets/objective_readings_card.dart`, en tête d'Objectifs et sous la ligne Routines
d'Aujourd'hui, segment Actions) : objectifs dont un relevé est dû (`isReadingDue`), saisie en place (valeur + ✓ →
`upsertReading`, SnackBar avance / retard), tap sur le titre = fiche ; invisible quand rien n'est dû. La liste d'Objectifs
(`objectives_card.dart`) montre par objectif la **barre « temps investi »** (fait / total de l'horizon, repère vertical =
attendu aujourd'hui, écart « +1h05 / −2h18 » à droite ; sessions relues depuis le début le plus ancien) dès qu'il a un
engagement de temps, la jauge hebdo sinon. Pas de notification
en plus : le rappel côté Claude passe par `weekly_review` / `plan_week`.

**Interventions** (2026-10, handoff `docs/specs/interventions-2026-10/README.md`) : séance datée portée par le projet
(`Project.interventions[]`, `ProjectIntervention`) ; ses trois tâches 📝 / 🎯 / ✅ sont des `ProjectTask` taguées
`interventionId` + `interventionRole`. Outils `add_intervention` (génère les trois tâches depuis un modèle),
`update_intervention` (date → décalage des tâches ; bilan `debriefText` + `carryOver` → checklist « Adapter au bilan
précédent » de la séance suivante), `manage_intervention_templates` (`data/meta.interventionTemplates`),
`migrate_interventions` (triplets existants → natif, appariement temporel par jalon, dryRun), `delete_intervention` (détache par défaut), `update_task {interventionId, interventionRole}` (rattacher / détacher ; rôle principal unique, `extra` = secondaire), `update_intervention {mergeFrom}` (fusion), `plan_prep` (prépa dans les trous : veille au soir d'abord, impression sur place collée à la séance ; `apply:false` = proposition ; logique pure `functions/src/prep_planner.ts` ; bouton web « Planifier la prépa avec Claude » sur la 📝 dans Réalisation), `weekly_review` (revue des orphelins, ne modifie rien ; logique pure `functions/src/project_audit.ts` ; étape 0 de `plan_week` ; `archive_project` avertit des séances à venir, `push_gantt` signale un doublon probable). Logique pure `functions/src/interventions.ts` ; côté app
`lib/utils/interventions.dart` (natif d'abord, repli convention émojis + `groupLabel`) alimente le radar « Cette semaine » (web `projects_view.dart`, mobile `widgets/week_radar_card.dart` en tête de Projets). Mobile : écran « séance en cours » `widgets/session_player_screen.dart` (étape en cours, heure prévue, bilan → prépa suivante), ouvert depuis le jalon (fiche projet), le ▶ du radar ou un bloc du programme visant un jalon de séance.

**Titres lisibles + détail d'action** (A + B, 2026-10) : diagnostic = Claude écrivait des titres « cahier des charges »
(codes, coefs, consignes, parenthèses) affichés tels quels dans Aujourd'hui. Règle : **un titre = verbe + objet, ≤ 8 mots,
sans code ni parenthèse** ; le détail va dans **`TaskAction.note`** (nouveau, optionnel, ≤ 2000 car. ; affiché au tap dans
la feuille d'action mobile, l'écran bloc et l'espace Réalisation web, édité dans le dialog d'action web) ou
`ProjectTask.description` ; pas d'emoji / date dans le titre d'une tâche de séance (la structure les porte). Côté MCP :
`WRITING_RULES` (`functions/src/title_style.ts`) dans les descriptions de `push_gantt` / `add_task` / `update_task` /
`update_action` / `add_activity_action` / `schedule_day` ; `note` accepté sur les objets action (`normalizeTasks`),
`update_action {note | clearNote}` (`action_patch.ts`), `add_activity_action {note}` ; `checkTitle` / `titleAdvice` ajoutent
« ✍️ Titres à alléger » (4 lignes max) à la réponse des outils — **jamais de réécriture automatique**. Les tâches de séance
gardent leur émoji de rôle (📝 / 🎯 / ✅ : repère visuel de l'app) en forme courte « 📝 Préparer — Séance du 12 oct » ;
`isPrepTask` / `isClosureTask` / `isMilestoneTask` (`utils/interventions.dart`) lisent `interventionRole` d'abord, l'émoji
en repli. **D (livré)** : `BLOCK_RULES` (`functions/src/block_style.ts`) dans `schedule_day` et le workflow de `plan_day` —
bloc de travail ≥ 30 min, actions consécutives d'une même tâche = UN bloc nommé par la tâche (`actionId` = la première,
l'écran bloc enchaîne) ; routines, pauses, prep, rendez-vous exemptés ; `blockAdvice` ajoute « ⏱ Programme haché » à la
réponse de `schedule_day` (blocs courts, suites fusionnables). Nettoyage de données fait à la main sur « CM — Nombres et
calculs » (actions ouvertes : titres courts + `note`).

**Estimations par défaut** (2.4, 2026-10) : une action créée sans `estimatedMin` en reçoit une d'après son verbe / objet
(`functions/src/default_estimates.ts` côté MCP, `lib/utils/default_estimate.dart` côté app — **garder alignés**).
`ActionsSort.milestone` trie les projets par prochaine séance (`urgencyOf`), automatique avec un filtre « J'ai … ».
`estimateFactor` (`utils/time_spent.dart`) affiche « Réel ≈ n× l'estimé » dans Actions. B4 : `update_actions(updates[])`
(lot de 50) et rate limit MCP à 300 appels / h.

**Phases par libellé** (B1, 2026-10, `functions/src/phase_resolve.ts`) : `push_gantt` / `add_task` / `update_task` résolvent
`groupLabel` ou un `phaseId` égal au libellé d'une phase → vrai `phaseId` (mono-phase : tâche sans indication → la phase
unique). `mark_action_done` est idempotent (`done` omis = true, jamais de bascule).

**Attention** : `executePushGantt` dans `execute.ts` doit toujours appeler `normalizeTasks()`
pour convertir les actions `string[]` en `TaskAction` maps — ne pas faire de spread direct `{ ...t }`.

---

## Pro / Entitlements & Accès web

> **⚠️ Ouverture (sept. 2026, handoff `docs/specs/ouvrir-app-2026-09/README.md`)** : l'app n'est plus
> payante pour l'instant (outil des coachés, inclus dans le coaching). **Tout est ouvert par deux flags,
> rien n'est démonté** : `FREE_FOR_ALL = true` (`functions/src/entitlements.ts`, `effectivePro` renvoie
> true) et `kFreeForAll = true` (`lib/entitlements_flags.dart`, `ProManager.isPro` vaut true sans
> RevenueCat). Le paywall (`paywall_sheet.dart`) n'a plus d'appelant. Pour rallumer (phase 3) : serveur
> d'abord, puis app. Le reste de cette section décrit la mécanique **en sommeil**.

**Statut Pro** — source de vérité serveur : collection `formation_access/{uid}` (nom historique). 3 sources combinées par `effectivePro(data)` (`db.ts`) — l'une suffit, aucune n'écrase l'autre :
- `subscriptionUntil` (Timestamp) — abonné **RevenueCat**, posé par `revenueCatWebhook` (iOS+Android, un seul webhook ; `app_user_id` = Firebase uid via `Purchases.logIn`).
- `proUntil` (Timestamp) — **grant daté** (comp admin via `setPro`, ou formation). ⚠️ un grant ne pose QUE `proUntil` (jamais `isPro:true`, sinon il n'expirerait jamais).
- `isPro` (bool) — **legacy** / sans expiration. À éviter.

`isPro effectif = subscriptionUntil>now OU proUntil>now OU isPro===true`.

**Lecteurs** : `getVisionAccess` + `onboardingChat` (web/serveur) · **`ProManager`** mobile (`isPro = RevenueCat OU grant` ; lit `formation_access/{uid}.proUntil`, règle Firestore self-read) · `adminProductivitwo.listUsers` (affiche la source : Abo / Grant / Legacy).

> ⚠️ `ProManager.init()` lit le grant Firestore → **doit tourner APRÈS `Firebase.initializeApp()`** (sinon crash/écran blanc au démarrage). Ordre garanti dans `main.dart`.

**Limites ORION** : enforcées **côté serveur** dans `runOrionCycle` via `effectivePro` (free 1/j, pro 5/j) — pas seulement côté client.

**Accès web (beta)** : `sendMagicLink` n'envoie le lien que si l'email est autorisé = compte Firebase existant OU doc dans la collection **`allowlist`** (id = email minuscule). Inviter un beta = créer `allowlist/{email}` (via `/admin.html`). Inconnu → 403.

**Vision** : 1ʳᵉ session gratuite (tous) ; **révisions Vision = Pro** (gate serveur dans `onboardingChat` sur `effectivePro`).

**Offre** : Free (Vision 1ʳᵉ session, tracking, ORION 1/j) · Pro (Vision révisions, ORION 5/j, stats, rapport temps, app web) · Formation = cours premium + grant Pro. **Règle : une feature = un TIER, jamais un canal d'achat.**

---

## Model Routing (`functions/src/models.ts`)

Toujours importer depuis `models.ts` — ne jamais écrire les noms de modèle en dur.

```typescript
import { MODELS, getModel, logTokenUsage } from "./models";

// Routing par type de tâche
getModel("orion_cycle")       // → MODELS.HAIKU
getModel("structure_project") // → MODELS.OPUS  (création de projet — moment "wow", 5/j max)
getModel("structure_preview") // → MODELS.HAIKU (mindmap live onboarding, appels fréquents)
getModel("chat")              // → MODELS.SONNET
getModel("generate_document") // → MODELS.SONNET
// Haiku par défaut pour toute nouvelle tâche automatique
```

`logTokenUsage(taskType, model, usage)` — log JSON structuré dans Cloud Logging.
À appeler après chaque `client.messages.create()` ou équivalent.
Tâches automatiques (JSON structuré) → Haiku. Conversations / génération riche → Sonnet.
Exception : `structure_project` → Opus (feature vitrine payante, volume faible et plafonné).

---

## Publication sur les stores (2026-12-22)

- **Supprimer mon compte** (Paramètres et Mes données) = `deleteAccountAndExit` (`lib/widgets/delete_account.dart`) → `FirestoreSync.deleteAccount`
  → Cloud Function `deleteAccount` (`functions/src/account_deletion.ts`) : liens coach coupés, Google Agenda révoqué, collections racine, tout
  `users/{uid}`, puis le compte de connexion EN DERNIER. Échec = rien d'effacé sur l'appareil, message clair. Un coach actif ne se supprime
  pas lui-même (409). Toute nouvelle collection racine qui porte un uid s'ajoute à `deleteRootDocs`.
- **Accord IA** (règle Apple 5.1.2(i)) : `AiConsent.ensure(context, sync, auto:)` (`lib/ai_consent.dart`) AVANT tout envoi à une fonction qui appelle
  une IA ; `auto: true` quand l'écran part tout seul (un refus n'est pas redemandé). Réponse dans `data/meta.aiConsent`, retirable dans
  Paramètres « Assistant IA » ; côté serveur `aiConsentGiven` (`functions/src/ai_consent.ts`) pour tout envoi sans geste (rapport du dimanche).
- **Politique de confidentialité** : trois copies à changer ENSEMBLE, `docs/privacy.html`, `web/privacy.html`,
  `lib/widgets/privacy_policy_screen.dart`. Nouveau prestataire ou nouvelle donnée = la mettre à jour (et les fiches des stores).
- **Android** : `MainActivity` vit dans `com.madabinghy.productivitwo` (l'app ne se lançait pas avec l'ancien paquet) ; connexion Apple masquée ;
  `android-build.yml` compile l'APK sur les PR qui touchent `android/` ou le pubspec. Jamais de secret de signature dans le dépôt.

## Version iOS (pubspec = source de vérité)

`pubspec.yaml` `version: X.Y.Z+N` alimente `Runner` (`FLUTTER_BUILD_NAME/NUMBER`). L'extension
widget (`ProductivitwoWidgetExtension`) n'a pas de `Generated.xcconfig` : son `MARKETING_VERSION`
est **littéral** dans `ios/Runner.xcodeproj/project.pbxproj` et doit suivre — sinon
ITMS-90473 (« CFBundleShortVersionString Mismatch », vu sur la 1.0.6 build 510). Le script
`ios/ci_scripts/ci_pre_xcodebuild.sh` réaligne toutes les `MARKETING_VERSION` sur le pubspec avant
chaque build Xcode Cloud ; en montant la version, mettre quand même le pbxproj à jour (build locale).

## Cycle de vie iOS « UIScene » (2026-11-20, bug user : l'app se fermait dès le lancement après la mise à jour de l'iPhone)

À partir d'iOS 27, une app construite avec le SDK récent qui n'a pas adopté le cycle de vie UIScene ne se lance plus. L'outil
Flutter ne migre tout seul qu'un `AppDelegate.swift` d'origine ; le nôtre est sur mesure, donc migré à la main :
`ios/Runner/Info.plist` porte `UIApplicationSceneManifest` (délégué `FlutterSceneDelegate`, storyboard `Main`, une seule scène) et
`AppDelegate` est `FlutterImplicitEngineDelegate` — les plugins (`GeneratedPluginRegistrant.register(with:
engineBridge.pluginRegistry)`) et les deux canaux natifs (App Group des widgets, Live Activity) se branchent dans
`didInitializeImplicitFlutterEngine`, sur `engineBridge.applicationRegistrar.messenger()`. **Ne plus lire `window` ni
`window?.rootViewController` dans `didFinishLaunchingWithOptions`** (la fenêtre n'existe pas encore : plantage au lancement) ; il
n'y reste que le délégué des notifications et `SwiftAlarmPlugin.registerBackgroundTasks()`. `applicationDidBecomeActive` n'est plus
appelé : la pastille de l'icône est remise à zéro sur `UIApplication.didBecomeActiveNotification`. Demande Flutter ≥ 3.38 pour
construire l'app iOS (la CI web reste sur 3.35.6, elle ne compile pas iOS).

## Police Inter embarquée sur iPhone (2026-11-20, bug user : les textes paraissaient plus petits après iOS 27)

Sous iOS 27, la police du système ne rend plus les graisses demandées par Flutter : w700 / w800 s'affichaient en trait moyen (même
police, même taille, mesuré sur deux captures). L'app embarque donc **Inter** : six graisses statiques 400 → 900 dans `assets/fonts/`
(allégées au latin, à la ponctuation, aux flèches et aux maths, ≈ 160 Ko chacune ; licence OFL à côté), déclarées dans `pubspec.yaml`.
`kAppFont` (`lib/app_font.dart`) vaut `Inter` sur iPhone et `null` ailleurs : Android, le web et les tests gardent la police d'origine.
Branchée dans `_buildTheme` (`fontFamily`), mais **le thème ne suffit pas** — trois cas perdent la police et doivent la porter à la main :
un thème reconstruit (`ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: kAppFont)` des écrans Guérilla, Sniper,
Offensive, Enchaîner, Miracle Morning — plus de `ThemeData.dark()`), un libellé de bouton qui pose son style (`styleFrom(textStyle:
TextStyle(fontFamily: kAppFont, …))` : le style d'un bouton REMPLACE celui du thème), et un texte dessiné (`TextPainter` : axes des
graphiques Finances et Sommeil, ruban des badges). Tout nouveau bouton à `textStyle`, thème local ou `TextPainter` : mettre
`fontFamily: kAppFont`. Symboles et émojis (☀ ▶ ✓ 🔥) ne sont pas dans les fichiers : ils restent ceux du système. Pour un texte hors
latin ou un nouveau signe qui s'afficherait dans une autre police, refaire l'allègement avec `pyftsubset` depuis Inter 4.1.

## Mac (Apple Silicon, « Conçue pour iPhone »)

Le widget iPhone relayé sur le Mac ne peut pas ouvrir l'app en UE (Recopie de l'iPhone indisponible,
DMA). Réponse retenue : rendre le **même binaire iOS** installable sur Mac via App Store Connect
(Tarifs et disponibilité → « Apps iPhone et iPad sur Mac avec puce Apple », **déjà cochée**),
pas de cible Catalyst ni `flutter build macos`.
Procédure, test TestFlight Mac et audit des plugins : `docs/mac_designed_for_iphone.md`.
Sur Mac, `Platform.isIOS` reste vrai ; côté natif, tester `ProcessInfo.processInfo.isiOSAppOnMac`.

## Siri (App Intents, iOS 16+)

Raccourcis vocaux dans `ios/Runner/SiriIntents.swift` (target Runner — un
`AppShortcutsProvider` doit vivre dans le target app principal, pas le widget).
Pas de ré-auth : réutilise `mcp_uid` + `mcp_token` de l'App Group (posés par
`WidgetService.provisionAuth`). Lectures servies depuis l'App Group (hors-ligne) ;
écritures via `mcpHandler` (même endpoint que les boutons de widget).

- `TodayScheduleIntent` / `FocusTaskIntent` — lecture (programme, tâche du jour)
- `LogRoutineSiriIntent` (+ `RoutineAppEntity`/`RoutineEntityQuery`) — coche une routine par nom
- Bouton in-app : Paramètres → « Siri & Raccourcis » (`lib/siri_service.dart`)

Les intents du widget (`MarkRoutineDoneIntent`…) restent séparés (boutons de widget).
Détails et étapes Xcode : `docs/siri_integration.md`.

## Widgets iOS (refonte 2026-10-31, maquette validée « Widgets revus »)

Lot 1 (données) : `WidgetService.update` écrit en plus `today_json` dans l'App Group — UNE clé, calculée avec la logique de
l'app sur la journée vécue (`_todayJson`, helpers purs `utils/widget_payload.dart` : `widgetBlock`, `blockStartAt`,
`perfectCells`) : `blocks` (programme vécu, nuit comprise, `startMs` / `endMs` pour que le widget retrouve le bloc en cours
sans l'app, `doc` = le doc qui porte le bloc, action visée + étape en cours `itemId` pour « Étape faite »), `running` (chrono),
`perfect` (`perfectDayTile` : valeur, sous-ligne, cases), `embers`, `mode` (Flemme / Normal / En forme / Recharge + victoires),
`routines` (moment courant, ce qui reste `queue`, compte), `focused` (actions visées aujourd'hui), `watch` (Montre suisse),
`project` (projet du moment, briques, prochaine action). Faits du jour via `WidgetService.badges` (posé par l'écran racine).
Les anciennes clés restent tant que les anciens widgets existent.

---

**+1 posé ailleurs, vu en direct** (2026-11-06, bug user : un +1 depuis le widget Routines ne s'affichait pas dans l'app) : l'app ne relisait les hits qu'au lancement ; elle écoute désormais les hits des 2 derniers jours (`FirestoreSync.streamRecentHabitHits`, `_hitsSub` de main.dart : les nouveaux ids entrent dans l'état, `reconcileHabitStores`, `logic.onChange`) — widget, Siri, Claude. `HabitHit.from` relit `ts` en heure locale (le serveur écrit en UTC « …Z » : la journée vécue se trompait autour de la bascule).

## Widgets iOS — écrans (lot 2, 2026-10-31)

`ios/ProductivitwoWidget/ProductivitwoWidget.swift` réécrit sur `today_json` (thème vert sombre, `TodayProvider` : une entrée à
chaque début / fin de bloc sur 16 h, le bloc en cours est retrouvé par l'heure — `TodayData.current(at:)`). Widgets : Journée
parfaite (kind `ProductivitwoWidget` : petit, verrou rond + en ligne), Guérilla · Offensive (`LaunchersWidget`, `OpenURLIntent`
iOS 18, lien sinon), Maintenant (`NowWidget` : moyen + verrou rectangulaire, chrono `Text(style: .timer)`, « Étape faite » /
« Action faite » / « Bloc fait »), Programme (`ScheduleWidget`, journée vécue), Routines (`RoutinesWidget` : moment courant, +1 =
`AddRoutineHitIntent`), Visées aujourd'hui (kind `FocusTaskWidget`, `MarkActionIntent` projet ou activité), Montre suisse
(`WatchWidget`), Projet du moment (kind `ProjectsWidget`). Les intents écrivent d'abord `today_json` (optimiste) puis appellent
le MCP (`log_routine_hit`, `mark_block_done` avec le doc du bloc, `mark_checklist_item`, `mark_action_done`, `update_action`).
Liens de l'app (`_handleDeepLink`, main.dart) : `…://perfect` · `program` · `today` · `guerilla` · `offensive` (→
`TodayViewState.openRun`) · `project/<id>`. Pas de confirmation possible dans un widget : la coche est directe. ⚠️ `FlutterDeepLinkingEnabled = false` dans `ios/Runner/Info.plist` (2026-10-31, bug : depuis Flutter 3.27 le moteur poussait en plus une route vide `/perfect`… au-dessus de l'app — fond gris, page qui glisse) : les liens passent par `app_links` seul.

## Widget iOS « Mes domaines » (2026-11-05, maquette validée)

Les tuiles d'Organisation sur l'écran d'accueil, en trois tailles : petit = 1 domaine, moyen = 2 (un domaine d'entretien choisi
seul = sa grille routines × jours pleine largeur), grand = 4 en 2 × 2. Réglage (appui long › Modifier le widget,
`DomainsConfigIntent`) : « Choisir pour moi » (défaut : les domaines les plus en retard, `domainPace`, `utils/domain_widget.dart`)
ou Case 1 → 4 (`DomainEntity`, liste lue dans `domains_json`). **L'app dessine, le widget place** : `LifeView` (Organisation) rend
chaque tuile en image sans son pied (`_tile(forWidget: true)` → `_widgetCell`, cadre `_widgetFrame` : thème, localisations, texte
sans agrandissement) via `WidgetService.exportDomains` → `HomeWidget.renderFlutterWidget` (`home_widget/dom_<id>.png` de l'App Group,
170 × 170, et `dom_<id>_wide.png` 340 × 158, ×2,5) puis `domains_json {bg, at, domains:[{id, name, color, link, rank, wide, img,
imgWide?}]}` par le canal `setString` + `reload`. Export au plus toutes les 10 min (tout de suite si la liste change), au build
d'Organisation et toutes les 20 min même onglet caché (`Timer.periodic` + `setState`). Tap = `…://domain/<id>` → `_handleDeepLink`
(main.dart) passe sur Organisation et `LifeViewState.openDomain` rejoue le tap de la tuile (page du domaine, ou feuille Sommeil /
Sport / Repas / Finances). Les images ne sont construites que quand l'export est dû (closures dans `_exportWidget`). Organisation est une colonne construite une fois (`SingleChildScrollView` + `Column`, plus de `ListView` paresseuse : saccade en remontant, retour user 2026-11-05). Swift : `DomainsWidget` (`AppIntentConfiguration`, `contentMarginsDisabled`) en fin de
`ProductivitwoWidget.swift`. Pas de coche depuis le widget.

## MCP local (`mcp-server/index.js`)

Serveur stdio pour Claude Desktop. Variables d'env requises :
- `PRODUCTIVITWO_TOKEN` — token API Bearer
- `PRODUCTIVITWO_UID` — UID Firebase de l'utilisateur
- `PRODUCTIVITWO_API_URL` — (optionnel) override URL pushGantt
- `PRODUCTIVITWO_ASSISTANT_API_URL` — (optionnel) override URL pushAssistantMessage

---

## Assistant IA (`assistant_messages`)

Messages planifiés par Claude, évalués localement dans l'app web.

Schema Firestore :
```
{
  id, targetDate (YYYY-MM-DD), text, characterName,
  condition: { type, ...params },
  expiresAfterDays, priority, action?, status, createdAt, createdBy, shownAt
}
```

**20 types de conditions** (évalués côté Flutter le jour J) :
- `always` · `overdue_count(min)` · `day_plan_empty` · `day_plan_overloaded(min)`
- `project_inactive_days(projectId, days)` · `project_deadline_near(projectId, daysBefore)`
- `project_milestone_today(projectId)` · `activity_behind_target(activityId)`
- `activity_streak(activityId, minDays)` · `no_activity_logged_today`
- `goal_undone_actions(activityId, min)` · `goal_near_deadline(goalId, daysBefore)`
- `habit_streak_broken(habitId)` · `routine_completion_low(maxPercent)`
- `inbox_overflow(min)` · `no_now_focus(beforeHour)`
- `week_start` · `week_end` · `first_open_of_day` · `custom_date(date)`

> `day_plan_empty` et `day_plan_overloaded` sont définis mais **non évalués** (dayPlan supprimé).
> Idem pour `goal_undone_actions` et `goal_near_deadline` (modèle GTD `Goal` supprimé — Full Firestore).
> Ces conditions retournent `false` systématiquement dans `assistant_engine.dart`.

**Status cycle** : `pending` → `shown` → `dismissed` | `expired`

---

## App web (`lib/web/`)

Compilée séparément du mobile. Accès via token API + `getCustomToken`.
Affiche : projets Gantt, documents HTML, assistant IA.

**Build + deploy web** (automatique au merge sur `main` ; à la main seulement en secours) :
```
flutter build web --release --no-tree-shake-icons --pwa-strategy=none
firebase deploy --only hosting
```
**Sans service worker** depuis 2026-10 (`--pwa-strategy=none`, `web/flutter_bootstrap.js` :
`serviceWorkerSettings: null`) : Firebase Hosting sert `index.html` / bootstrap / `main.dart.js` sans cache,
chaque ouverture charge la version en ligne ; `index.html` désinscrit les anciens SW et vide leurs caches.
Version visible : dernière ligne du menu ⋯ (`kBuildLabel`, `lib/build_info.dart`, injectée par le CI).

---

## Mini-spec des tâches de développement Gantt

Les sous-actions (`actions[]`) d'une tâche Gantt de type dev doivent suivre ce format en **4 lignes** :

```
actions: [
  "Objectif : <ce que la tâche doit accomplir — 1 phrase>",
  "Fichiers : <chemins ou zones concernés, ex: lib/web/gantt_screen.dart, functions/src/execute.ts>",
  "Critères : <critères d'acceptation vérifiables, séparés par ' · '>",
  "Contraintes : <limites techniques, dépendances interdites, rétrocompatibilité requise>"
]
```

**Exemple concret :**
```
actions: [
  "Objectif : ajouter un filtre de recherche en temps réel sur la liste des projets",
  "Fichiers : lib/web/web_home_screen.dart, lib/web/gantt_screen.dart",
  "Critères : filtre réactif < 200ms · vide = affiche tout · insensible à la casse · résultat vide = message explicite",
  "Contraintes : pas de dépendance externe · utiliser TextField Flutter existant · ne pas casser l'état de navigation"
]
```

> Ce format s'applique uniquement aux tâches de développement logiciel.  
> Pour les tâches non-dev (séances sport, réunions, livrables…), utiliser 2-4 étapes courtes avec verbe d'action.

---

## Conventions de code

- Pas de commentaires sauf invariant non-évident
- Soft-delete systématique (jamais de `delete()` direct sur domains/activities)
- `YYYY-MM-DD` = format ISO pour tout (projets, sessions, MCP)
- Les documents HTML sont toujours liés à `projectId` + `taskId` quand applicable
- Routine = `Activity` `type: habit`, mesurable (`habitFreq` + `habitTarget`), rattachée à un domaine ; `activityId` (lien vers une activité temps) **optionnel** — full routines, plus de « recurring action »
- Les actions de tâches Gantt (`ProjectTask.actions`) sont des `TaskAction` maps en Firestore —
  `ProjectTask.from()` gère les deux formats (string et map) pour compatibilité ascendante
- **Contextes GTD d'une action** : `contexts` (multi) est la référence, `context` (mono, legacy) =
  `contexts[0]`. Lire via `allContexts` / `primaryContext` — **jamais `context` seul**. Les deux champs se
  complètent à la lecture (`TaskAction.from`) et à l'écriture MCP (`withBothContexts`, execute.ts) ;
  migration one-shot des données : `adminProductivitwo` action `migrateContexts` (`payload.uid?`, `dryRun?`).
- **Édition structurelle directe autorisée** (le dogme « tout par l'IA » est levé pour la
  structure) : déplacer une tâche entre projets, une action entre tâches, promouvoir une
  action en sous-projet. Helpers centralisés dans `FirestoreSync` (`moveTaskToProject`,
  `moveActionToTask`, `promoteActionToSubproject`, `setProjectParent`) — réutilisés par les
  fiches tâche web (`gantt_screen.dart`) et mobile (`project_sheet.dart`). L'IA (Orion
  autonome) **propose**, l'utilisateur dispose ; le chemin MCP/conversation à la demande
  garde le write direct.

---

## Backlog mémorisé (demandes user, à faire plus tard)

- **« Ma semaine » = routines d'objectifs** (décidé 2026-10-26) : la carte « Ma semaine » (mobile, web, dashboard coach)
  ne juge que les routines rattachées à un objectif en cours (`engagedRoutineIds`, `utils/engagement_stats.dart`) ; aucune
  → toutes. Engagement « tenu » dès 80 % de la cible (`kKeptRatio`), pourcentage = moyenne des parts faites.
  **Au prorata du jour** (2026-10, mobile) : la carte, les lignes de domaine et la fiche jugent sur l'attendu À CE JOUR
  (`expectedToDate` = cible × jour / 7, arrondi ; `WeekSummary.pct` / `kept` / `onTrack`), la semaine entière reste en
  rappel (`pctWeek`, `keptWeek`). La fiche « Ma semaine » est en sections repliables (`FicheTitle(onToggle:)`,
  `WeekDetailSection` nommées par `main.dart`, état `week_fiche_open`).
- **Objectifs archivés** (noté 2026-10-21) : « Archiver » dans la fiche objectif est la seule suppression (soft, sans
  confirmation) et aucun écran ne liste les archivés. À faire : liste « Archivés · n » repliée en bas de l'onglet Objectifs
  avec « Réactiver », et une confirmation sur « Archiver ».

- **Modes et coups tactiques** (noté 2026-10-27, handoff `docs/specs/modes-et-coups-2026-10/README.md`, maquette à valider) : mode Flemme / Normal / En forme changeable à tout moment (= pointage d'élan), ambiance par mode, chips « malgré tout » / « à fond » dérivés, coups = `StrategicObjective.horizon:"tactical"` (3–10 j, même fiche / graphe), veille de domaines `data/meta.restDomains`, budget de domaine sur 14 j, carte du moment pilotée par le mode, `plan_day` par jours de focus. Maquette validée le 2026-10-27. **Lot 0 livré** : `lib/utils/mode.dart` ↔ `functions/src/mode.ts` (`modeOf` = dernier élan du jour vécu, `malgreTout` / `aFond` dérivés, `isResting`, `parseBudgetWindowDays`), `StrategicObjective.horizon`, `AppLogic.mode` / `setMode` / `restDomains` / `budgetWindowDays`, MCP `set_mode`, `rest_domain`, `save_objective {horizon}`, `list_objectives.coups`, `get_user_context.mode`, règles `plan_day` par mode. **Lot 1 livré** : `ModePill` / `showModeSheet` / `modeChipFor` (`widgets/mode_sheet.dart`), `utils/mode_colors.dart` (thème par `AppLogic.modeNotifier`, `NowPalette.primary` sombre par mode), chips « malgré tout » / « à fond » (programme, actions faites, récap Enchaîner), badge « Deep work » (`deepWorkSessions(sessions, schedules)` : **strict depuis le 2026-10-27** — seul un bloc `kind:"deepwork"` posé par « Deep work 90 min » et couvert ≥ 60 min par un chrono de sa source compte ; jamais un chrono long seul). **Lot 2 livré** : `utils/mode_moves.dart` (`deepWorkCandidates`, `deepWorkBlock`, `smallChain`), feuille « Sur quoi ? » `widgets/deep_work_sheet.dart` (propose, jamais de chrono sans geste), MAINTENANT « 10 min, malgré tout » / « n petites choses » / « Deep work 90 min », `pickActionMoment(mode:, focusProjectId:)`, `rankObjectiveMoments(mode:)`, « Bloc de 90 min » sur la carte Objectif. **Lot 3 livré** : `utils/coups.dart` (`coupLabel`, `validateCoup`, `coupProjectIds`…), section « COUPS · n » + `widgets/coup_sheet.dart` (quoi · cible · jusqu'à quand · pour) + `widgets/rest_sheet.dart` (veille par domaine, `liftRest`), veille dans Stats (`domainWeeks(rest:)`), Actions (section « EN VEILLE »), Projets (`rankProjectMoments(priorityIds:)`), deep work et `plan_day` (`restLines`). **Lot 4 livré** : `utils/budget_window.dart` (`budgetWindowStart` 7 = lundi / 14 = quinzaine à départ fixe, `dailyMinutesByDomain`), `domainWeeks(windowDays:)`, Stats sur la fenêtre + section « Répartition sur n j » de la fiche Ma semaine, tuile Paramètres « Budget des minimums », `plan_day` jours de focus (`modeRules`) + `budgetRules`. **Lot 5 livré (web)** : `lib/web/mode_web.dart` (`moodMarkForMode`, `showWebModeDialog`, `WebModePill`, `webModeChip`), « Mode du jour » dans le menu ⋯ + pilule de la barre, chips sur les blocs faits d'Aujourd'hui, coups en tête de la carte Objectifs du jour et cartes « COUP » dans Projets. **Les 6 lots sont livrés.**
- **Ticket de caisse en photo DANS l'app** (noté 2026-11-02) : `record_receipt` couvre la photo envoyée à Claude dans la conversation ; reste la photo prise depuis l'app (envoi de l'image + lecture côté serveur, coût par ticket).
- **Cartes dessinées par Claude** (noté 2026-11-01, pas maintenant) : un outil MCP qui crée une carte personnalisée (dessin SVG) pour
  une routine créée à la main, dans la grammaire du catalogue de routines (`CatalogRoutine.svg` / `bg`).
- **Export / import des données** (noté 2026-07-19, **cadré 2026-07-24**) : handoff design + produit
  dans `docs/specs/export-import-donnees/README.md` (lot « Coffre » : sauvegarde .json complète +
  restauration Fusionner/Remplacer ; export CSV et import de migration **écartés**, ne pas les
  implémenter). Specs de tâches 4 lignes incluses (lot 1 = export seul, lot 2 = restauration).
  Calendrier : gel V1 levé le 2026-07-24. **Livré** (lots 1 et 2 : `utils/backup.dart`, `widgets/data_settings_sheet.dart`).
  **Mise à jour 2026-11-01** : le Coffre embarque aussi `mood_marks`, `chain_runs`, `weekly_reports` (`kBackupCollections` ;
  `dumpCollection` garde l'id du doc quand ses données ne le portent pas) et restaure les réglages / historiques du doc meta
  listés dans `kBackupMetaKeys` (journée vécue, moments, journée active, veilles, acquises, saisons, chasses, braises,
  paroles, miroirs, modèles d'intervention… ; jamais l'or ni la couche jeu) via `metaFieldsToRestore` (Fusionner = seulement
  les champs absents, Remplacer = tous) et `FirestoreSync.restoreMetaFields`. Tout nouveau champ meta à garder → l'ajouter là.

"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.MIGRATE_FOCUS_DATES_TOOL = exports.UPDATE_ACTIONS_TOOL = exports.WEEKLY_REVIEW_TOOL = exports.PLAN_PREP_TOOL = exports.DELETE_INTERVENTION_TOOL = exports.UPDATE_INTERVENTION_TOOL = exports.ADD_INTERVENTION_TOOL = exports.UPDATE_ACTION_TOOL = exports.MANAGE_CONTEXTS_TOOL = exports.ADD_ACTIVITY_ACTION_TOOL = exports.LINK_ACTION_TO_ACTIVITY_TOOL = exports.MARK_CHECKLIST_ITEM_TOOL = exports.MARK_ACTION_DONE_TOOL = exports.UPDATE_TASK_TOOL = exports.ADD_TASK_TOOL = exports.PUSH_GANTT_MCP_TOOL = exports.GET_PROJECT_TOOL = exports.LIST_PROJECTS_TOOL = exports.DELETE_PROJECT_TOOL = exports.ARCHIVE_PROJECT_TOOL = exports.GET_DAY_BLOCKS_TOOL = exports.DELETE_ROUTINE_TOOL = exports.UPDATE_ACTIVITY_TOOL = exports.DELETE_TASK_TOOL = exports.UPDATE_TASK_STATUS_TOOL = exports.UPDATE_PROJECT_TOOL = exports.DELETE_ACTIVITY_TOOL = exports.RESTORE_ITEM_TOOL = exports.GET_ARCHIVES_TOOL = exports.DELETE_DOCUMENT_TOOL = exports.GET_DOCUMENTS_TOOL = exports.SAVE_DOCUMENT_TOOL = exports.GET_DOCUMENT_TEMPLATE_TOOL = exports.DELETE_DOMAIN_TOOL = exports.PUSH_ASSISTANT_MESSAGE_TOOL = exports.UPDATE_DOMAIN_TOOL = exports.CREATE_DOMAIN_TOOL = exports.CREATE_ACTIVITY_TOOL = exports.CREATE_ROUTINE_TOOL = exports.PROPOSE_CHANGE_TOOL = exports.SWEEP_INBOX_TOOL = exports.UPDATE_SESSION_TOOL = exports.DELETE_SESSIONS_TOOL = exports.LIST_SESSIONS_TOOL = exports.COMPUTE_TIME_BUDGET_TOOL = exports.SET_ACTIVITY_TARGETS_TOOL = exports.UPDATE_ACTIVITY_GOAL_TOOL = exports.GET_USER_CONTEXT_TOOL = exports.DELETE_ASSISTANT_MESSAGE_TOOL = exports.GET_ASSISTANT_MESSAGES_TOOL = void 0;
exports.UPDATE_SESSION_TEMPLATE_TOOL = exports.CREATE_SESSION_TEMPLATE_TOOL = exports.LIST_SESSION_TEMPLATES_TOOL = exports.ADD_EVENT_TOOL = exports.ADD_PREP_BLOCK_TOOL = exports.SAVE_OBJECTIVE_TOOL = exports.LOG_OBJECTIVE_READING_TOOL = exports.LIST_OBJECTIVES_TOOL = exports.SAVE_DOMAIN_DEFINITION_TOOL = exports.SCHEDULE_DAY_TOOL = exports.GET_DAY_SCHEDULE_TOOL = exports.SYNC_CALENDAR_TOOL = exports.PLAN_WEEK_TOOL = exports.PLAN_DAY_TOOL = exports.UPDATE_EXPENSE_TOOL = exports.UPDATE_RECEIPT_TOOL = exports.DELETE_EXPENSES_TOOL = exports.LIST_EXPENSES_TOOL = exports.MANAGE_AISLES_TOOL = exports.PLAN_MEALS_TOOL = exports.GET_MEAL_OPTIONS_TOOL = exports.UPDATE_PANTRY_TOOL = exports.GET_PANTRY_TOOL = exports.RECORD_RECEIPT_TOOL = exports.CHECK_SHOPPING_ITEM_TOOL = exports.ADD_SHOPPING_ITEM_TOOL = exports.GET_SHOPPING_LIST_TOOL = exports.GENERATE_WEEKLY_REPORT_TOOL = exports.UPDATE_BLOCK_TOOL = exports.MARK_BLOCK_DONE_TOOL = exports.HUNT_BADGE_TOOL = exports.LIST_BADGES_TOOL = exports.REST_DOMAIN_TOOL = exports.SET_RANK_GOAL_TOOL = exports.GET_RANK_PLAN_TOOL = exports.SET_MODE_TOOL = exports.LOG_MOOD_TOOL = exports.LOG_ROUTINE_HIT_TOOL = exports.ESTIMATE_ACCURACY_TOOL = exports.MIGRATE_INTERVENTIONS_TOOL = exports.MANAGE_INTERVENTION_TEMPLATES_TOOL = void 0;
const title_style_1 = require("./title_style");
const block_style_1 = require("./block_style");
// Une sous-action de tâche Gantt : soit un simple titre (string), soit un
// objet permettant de poser directement le lien chrono (linkedActivityId) et
// les contextes GTD — même effet que link_action_to_activity, en un seul appel.
const TASK_ACTION_ITEM_SCHEMA = {
    anyOf: [
        { type: "string" },
        {
            type: "object",
            required: ["title"],
            properties: {
                title: { type: "string" },
                linkedActivityId: {
                    type: "string",
                    description: "id d'une activité-temps existante : le chrono lancé depuis cette " +
                        "action sera ciblé dessus (équivalent de link_action_to_activity).",
                },
                contexts: {
                    type: "array",
                    items: { type: "string" },
                    description: "Contextes GTD de l'action (ex: @maison, @bureau).",
                },
                estimatedMin: {
                    type: "integer",
                    description: "Durée estimée en minutes (optionnel).",
                },
                dueDate: {
                    type: "string",
                    description: "Échéance PROPRE de l'action (YYYY-MM-DD, optionnel) ; absente = la date de la tâche fait foi. " +
                        "Prime sur la tâche pour « En retard » / « Cette semaine ».",
                },
                note: {
                    type: "string",
                    description: "DÉTAIL de l'action (affiché au tap, jamais dans la liste) : consignes, quantités, fichiers, " +
                        "contraintes, rappels. C'est ICI que va tout ce qui alourdissait le titre.",
                },
                checklist: {
                    type: "array",
                    description: "Micro-actions de l'action (3ᵉ niveau), cochées pendant un bloc du programme — " +
                        "string simple, OU objet { title, done? } (id/done préservés au re-push).",
                    items: {
                        anyOf: [
                            { type: "string" },
                            {
                                type: "object",
                                required: ["title"],
                                properties: {
                                    id: { type: "string" },
                                    title: { type: "string" },
                                    done: { type: "boolean" },
                                },
                            },
                        ],
                    },
                },
            },
        },
    ],
};
const TASK_ESTIMATED_MIN_SCHEMA = {
    type: "integer",
    description: "Durée estimée en minutes (optionnel ; l'app compte 45 min si absent).",
};
const GET_USER_CONTEXT_TOOL = {
    name: "get_user_context",
    description: "APPELLE CET OUTIL EN PREMIER dans toute conversation liée à la productivité. " +
        "Retourne : domaines de vie, activités + objectifs quotidiens, routines actives, " +
        "objectifs GTD, ET l'activité réelle des 7 derniers jours. " +
        "\n\n" +
        "⚡ WORKFLOW OBLIGATOIRE — quelle que soit la demande de l'utilisateur :\n\n" +
        "⏱️ ANNONCE D'ABORD (avant tout tool call) :\n" +
        "  → Dire à l'utilisateur : \"Je prépare ton programme — ça prend environ 1-2 min. Je t'envoie une notification dès que c'est prêt.\"\n" +
        "  → Cela évite que l'utilisateur interrompe le process en pensant que rien ne se passe.\n\n" +
        "ÉTAPE 1 — Présenter le programme (AVANT de créer quoi que ce soit dans Productivitwo) :\n" +
        "  → Appeler get_document_template pour récupérer le template HTML de référence.\n" +
        "  → Générer un programme HTML complet en utilisant ce template (adapter couleur au domaine).\n" +
        "  → Le montrer à l'utilisateur et attendre sa validation explicite ('ok', 'c'est bon', 'crée ça').\n" +
        "  → NE PAS appeler save_document ni créer d'éléments Productivitwo avant validation.\n\n" +
        "📅 PROPOSITION AGENDA (juste après validation du programme, avant l'étape 2) :\n" +
        "  → Demander : \"Veux-tu que je vérifie ton agenda pour intégrer des créneaux concrets ?\"\n" +
        "  → Si oui : appeler list_events (Google Calendar), identifier les créneaux libres, les proposer clairement, puis create_event après accord.\n" +
        "  → Si non : passer directement à l'étape 2.\n\n" +
        "ÉTAPE 2 — Après validation, créer la structure dans cet ordre :\n" +
        "1. Identifier ou créer le domaine concerné.\n" +
        "2. Identifier ou créer UNE OU PLUSIEURS activités temps selon les dimensions de l'objectif. " +
        "   Ex: 'prendre de la masse' → Musculation (temps) + Nutrition (temps). " +
        "   Une routine pourra être liée à l'activité la plus pertinente (optionnel).\n" +
        "3. Créer le projet Gantt (push_gantt) couvrant AU MINIMUM la semaine en cours " +
        "   avec un jalon 'Bilan' le dimanche et un objectif KPI mesurable.\n" +
        "4. Sauvegarder le programme HTML avec save_document lié au projectId créé. " +
        "   Toujours renseigner domainId et subtitle. " +
        "   Si un document existe déjà pour ce projet (get_documents avant), passer son documentId pour éviter les doublons.\n" +
        "5. Créer les routines (create_routine) — mesurables (habitFreq + habitTarget), rattachées au domaine ; activityId facultatif.\n" +
        "6. Envoyer une push_notification : \"[Titre du programme] créé ✅\"\n\n" +
        "Structure garantie : Domaine → Activités temps → Projet Gantt (+ KPI + Bilan dim.) → Programme HTML sauvegardé → Routines mesurables.\n" +
        "Toute routine doit être mesurable (fréquence + cible) et rattachée à un domaine.",
    inputSchema: { type: "object", properties: {} },
};
exports.GET_USER_CONTEXT_TOOL = GET_USER_CONTEXT_TOOL;
const UPDATE_ACTIVITY_GOAL_TOOL = {
    name: "update_activity_goal",
    description: "Modifie l'objectif quotidien d'une activité (temps ou fréquence). " +
        "Utilise cet outil pour ajuster la charge de travail en fonction du Gantt ou de la réalité de l'utilisateur.",
    inputSchema: {
        type: "object",
        required: ["activityId"],
        properties: {
            activityId: { type: "string", description: "id de l'activité (obtenu via get_user_context)" },
            goalMin: { type: "number", description: "Nouvel objectif en minutes/jour (activités 'time'). 0 = plus de minimum (il remonte tout seul si l'activité revit, sauf pinGoal)" },
            pinGoal: { type: "boolean", description: "true = épingle goalMin comme un réglage fait à la main : la calibration automatique de l'app n'y touchera plus. Seulement si l'utilisateur le demande. false = rend la cible à la calibration automatique." },
            habitTarget: { type: "number", description: "Nouvelle cible de fréquence (activités 'habit')" },
            habitFreq: { type: "number", description: "0=daily, 1=weekly, 2=monthly" },
        },
    },
};
exports.UPDATE_ACTIVITY_GOAL_TOOL = UPDATE_ACTIVITY_GOAL_TOOL;
const SET_ACTIVITY_TARGETS_TOOL = {
    name: "set_activity_targets",
    description: "Pose ou ajuste l'INTENTION de temps quotidienne (goalMin, en minutes) de plusieurs activités 'time' en un seul appel. " +
        "Sert à (1) remplacer la valeur d'onboarding par défaut (30 min) par une cible réaliste dès le démarrage, " +
        "et (2) recalibrer dans la durée selon l'écart entre l'intention et le réalisé (timeLogged de get_user_context). " +
        "N'écrase JAMAIS une cible épinglée à la main par l'utilisateur (targetSource='user'). " +
        "N'affecte PAS le score de productivité — uniquement la jauge de temps. Sois conservateur (sous-engage au début, monte par paliers).",
    inputSchema: {
        type: "object",
        required: ["targets"],
        properties: {
            targets: {
                type: "array",
                description: "Liste des cibles à poser",
                items: {
                    type: "object",
                    required: ["activityId", "goalMin"],
                    properties: {
                        activityId: { type: "string", description: "id de l'activité time (via get_user_context)" },
                        goalMin: { type: "number", description: "Intention de minutes/jour (réaliste, conservatrice)" },
                    },
                },
            },
        },
    },
};
exports.SET_ACTIVITY_TARGETS_TOOL = SET_ACTIVITY_TARGETS_TOOL;
const COMPUTE_TIME_BUDGET_TOOL = {
    name: "compute_time_budget",
    description: "Analyse 12 semaines de sessions et retourne, par activité 'time', la cible quotidienne recommandée (recommendedGoalMin) : MÉDIANE des jours actifs si < 30 jours loggués (échantillon trop petit pour un p90 fiable), p90 si ≥ 30 jours. Sommeil découplé (8h par défaut). Retourne aussi un champ 'workflow'. À chaîner avec set_activity_targets pour appliquer les cibles.",
    inputSchema: { type: "object", properties: {}, required: [] },
};
exports.COMPUTE_TIME_BUDGET_TOOL = COMPUTE_TIME_BUDGET_TOOL;
const LIST_SESSIONS_TOOL = {
    name: "list_sessions",
    description: "Audite les sessions de temps loggées (chrono) sur une période : liste chaque session (id, activité, début → fin, durée), " +
        "le total par jour compté par les stats vs le temps réel sans chevauchement, et signale les anomalies : doublons " +
        "(même activité, mêmes heures), chevauchements, sessions anormalement longues, chronos restés ouverts. " +
        "À utiliser quand les stats dépassent 24 h/jour ou 168 h/semaine, ou pour vérifier une saisie. " +
        "Corriger ensuite avec delete_sessions / update_session APRÈS accord de l'utilisateur.",
    inputSchema: {
        type: "object",
        properties: {
            from: { type: "string", description: "Premier jour YYYY-MM-DD (inclus)" },
            to: { type: "string", description: "Dernier jour YYYY-MM-DD (inclus, défaut = from, période ≤ 62 jours)" },
            activityId: { type: "string", description: "Optionnel : limiter à une activité" },
            anomaliesOnly: { type: "boolean", description: "true = ne lister que les sessions suspectes (défaut false)" },
        },
        required: ["from"],
    },
};
exports.LIST_SESSIONS_TOOL = LIST_SESSIONS_TOOL;
const DELETE_SESSIONS_TOOL = {
    name: "delete_sessions",
    description: "Supprime des sessions de temps (suppression douce : retirées des stats, l'app les efface à sa prochaine synchro). " +
        "ids via list_sessions. Pour un groupe de doublons, garder une session et supprimer les autres. " +
        "Montre toujours la liste à l'utilisateur et attends son accord avant d'appeler.",
    inputSchema: {
        type: "object",
        properties: {
            sessionIds: { type: "array", items: { type: "string" }, description: "ids des sessions à supprimer (≤ 200)" },
        },
        required: ["sessionIds"],
    },
};
exports.DELETE_SESSIONS_TOOL = DELETE_SESSIONS_TOOL;
const UPDATE_SESSION_TOOL = {
    name: "update_session",
    description: "Corrige une session de temps : début, fin (ex : chrono oublié → remettre la vraie heure de fin) ou activité. " +
        "Heures au format YYYY-MM-DDTHH:mm, heure locale de l'utilisateur (comme affiché par list_sessions). " +
        "La session est remplacée par une nouvelle (nouvel id). Demande l'accord de l'utilisateur avant d'appeler.",
    inputSchema: {
        type: "object",
        properties: {
            sessionId: { type: "string", description: "id de la session (list_sessions)" },
            startAt: { type: "string", description: "Nouveau début YYYY-MM-DDTHH:mm" },
            endAt: { type: "string", description: "Nouvelle fin YYYY-MM-DDTHH:mm" },
            activityId: { type: "string", description: "Nouvelle activité (id via get_user_context)" },
            taskId: { type: "string", description: "Rattache la session à une tâche de projet après coup (son temps compte pour le bloc qui vise cette tâche) ; \"\" = détacher" },
            actionId: { type: "string", description: "Action précise de la tâche (chrono ciblé) ; \"\" = aucune" },
        },
        required: ["sessionId"],
    },
};
exports.UPDATE_SESSION_TOOL = UPDATE_SESSION_TOOL;
const SWEEP_INBOX_TOOL = {
    name: "sweep_inbox",
    description: "Balaie la boîte à idées (inbox) : les idées stratégiques deviennent des PROPOSITIONS de projets Gantt / de tâches sur un projet actif (file « À valider »), les idées ACTIONNABLES en un coup (corvée, course, appel) deviennent des DÉFIS 🔥 datés posés directement dans le programme des prochains jours (refusables d'un swipe), et les notes vagues sont laissées. " +
        "Force l'exécution même si déjà fait aujourd'hui (utile pour tester).",
    inputSchema: { type: "object", properties: {}, required: [] },
};
exports.SWEEP_INBOX_TOOL = SWEEP_INBOX_TOOL;
const PROPOSE_CHANGE_TOOL = {
    name: "propose_change",
    description: "Au lieu de modifier directement les projets, ENREGISTRE une proposition que l'utilisateur " +
        "validera dans la file « À valider » de la Revue de la semaine (accepter / refuser / rediriger). " +
        "Tu NE crées PAS le projet/la tâche/la phase/l'action toi-même — l'app applique la mutation à " +
        "l'acceptation. À utiliser pour TOUTE proposition issue d'une source externe (ex: mails) : créer " +
        "un projet, rattacher une idée comme tâche, créer un sous-projet, ajouter une phase à un projet, " +
        "ajouter une action à une tâche, ou archiver un projet inactif. Un appel = une proposition. " +
        "Mets dans 'title' un résumé humain court et dans 'rationale' la justification en 1 phrase " +
        "(cite l'objet/l'expéditeur du mail pour la traçabilité).",
    inputSchema: {
        type: "object",
        required: ["kind", "title", "rationale"],
        properties: {
            kind: {
                type: "string",
                enum: ["new_project", "attach_idea_as_task", "create_subproject", "archive_project", "add_phase", "attach_action_to_task", "add_own_action"],
                description: "new_project = nouveau projet · attach_idea_as_task = ajouter une tâche à un projet existant · " +
                    "create_subproject = sous-projet d'un projet existant · archive_project = archiver un projet inactif · " +
                    "add_phase = ajouter une phase à un projet existant · attach_action_to_task = ajouter une action (sous-étape) à une tâche existante · " +
                    "add_own_action = ajouter une action PROPRE (ownAction) à une activité-temps existante (action simple sans projet, GTD)",
            },
            title: { type: "string", description: "Résumé humain court, ex: 'Créer le projet « Refonte site »'" },
            rationale: { type: "string", description: "Pourquoi, en 1 phrase" },
            sourceCaptureId: { type: "string", description: "Optionnel : id de l'idée inbox d'origine (la capture passera en 'proposed')" },
            payload: {
                type: "object",
                description: "Données pour appliquer la mutation selon kind : " +
                    "new_project={projectTitle, domainId?, description?} · " +
                    "attach_idea_as_task={projectId, taskTitle, description?} · " +
                    "create_subproject={parentProjectId, projectTitle, domainId?} · " +
                    "archive_project={projectId} · " +
                    "add_phase={projectId, phaseLabel, startDate?, endDate?, color?} · " +
                    "attach_action_to_task={projectId, taskId, actionLabel, context?} · " +
                    "add_own_action={activityId, actionLabel, context?}",
                properties: {
                    projectId: { type: "string" },
                    parentProjectId: { type: "string" },
                    taskId: { type: "string" },
                    activityId: { type: "string", description: "add_own_action : activité-temps qui portera l'action" },
                    projectTitle: { type: "string" },
                    taskTitle: { type: "string" },
                    phaseLabel: { type: "string" },
                    actionLabel: { type: "string" },
                    context: { type: "string", description: "contexte GTD de l'action, ex: '@maison' (défauts + data/meta.customContexts)" },
                    domainId: { type: "string" },
                    description: { type: "string" },
                    startDate: { type: "string", description: "YYYY-MM-DD" },
                    endDate: { type: "string", description: "YYYY-MM-DD" },
                    color: { type: "string" },
                },
            },
        },
    },
};
exports.PROPOSE_CHANGE_TOOL = PROPOSE_CHANGE_TOOL;
const CREATE_ROUTINE_TOOL = {
    name: "create_routine",
    description: "Crée une **routine** : habitude mesurable trackée avec compteur ou fréquence (ex: Méditation, Gainage, Eau). " +
        "Liée à un domaine ; toujours mesurable (habitFreq + habitTarget). " +
        "⚠️ NE PAS confondre avec create_activity (tracking de temps/chrono).",
    inputSchema: {
        type: "object",
        required: ["name", "domainId"],
        properties: {
            name: { type: "string", description: "Nom de la routine (ex: Méditation, Gainage)" },
            domainId: { type: "string", description: "id du domaine (get_user_context)" },
            activityId: { type: "string", description: "id d'une activité temps à associer (OPTIONNEL — lien facultatif)" },
            unit: { type: "string", description: "Unité comptée (ex: fois, verres, séries)" },
            habitFreq: { type: "number", description: "Fréquence : 0=daily, 1=weekly, 2=monthly" },
            habitTarget: { type: "number", description: "Cible par période (ex: 3 fois/semaine)" },
            rolling: { type: "boolean", description: "Routine QUOTIDIENNE comptée SUR 7 JOURS glissants (true) au lieu de chaque jour (false) : ce qui est fait en plus rattrape d'abord un jour raté des 7 derniers jours (la série recolle), puis couvre les jours suivants (cible 10, 30 faites = deux jours d'avance) ; un jour raté ne s'ajoute pas à la cible. Pour les routines de volume qu'on peut faire d'avance (pompes, étirements, lecture). Trois rythmes en tout : chaque jour (rolling:false, catchUp:false : eau, prière, planifier) · rattrapable (catchUp:true) · sur 7 jours (rolling:true). Propose-le, applique-le quand l'utilisateur le demande ou l'accepte." },
            catchUp: { type: "boolean", description: "Routine QUOTIDIENNE « RATTRAPABLE » (true) : un jour raté se rattrape dans les 7 jours en faisant plus un autre jour (la série recolle, sans devenir une journée parfaite après coup), SANS avance sur les jours suivants. Pour ce qui s'entasse quand on ne le fait pas (vaisselle, rangement, lessive). Exclusif de rolling (« sur 7 jours », qui rattrape aussi et ajoute l'avance). false = plus de rattrapage. Propose-le, applique-le quand l'utilisateur le demande ou l'accepte." },
            autoTarget: { type: "boolean", description: "Routine QUOTIDIENNE à CIBLE AUTOMATIQUE (true) : la cible suit ce qui est vraiment fait — 120 % ou plus sur les 7 derniers jours clos = un cran de plus (10 % de la cible, 1 au moins, jamais au-dessus de la moyenne faite), moins de 50 % = un cran de moins, une fois par semaine au plus, jamais pendant un gel. Appliqué par l'app à son lancement ; une hausse ne casse pas la série. Refusé si la routine a un cap (finalTarget : les paliers pilotent déjà). false = la cible ne bouge plus seule. Seulement quand l'utilisateur le demande ou l'accepte." },
            minPerHit: { type: "number", description: "« Le chrono coche » : minutes de chrono sur l'activité liée (linkedActivityId) qui valent UNE coche de la routine (ex. 5 → 15 min de Rangement = 3 coches). 0 = éteindre (pose chronoOff). Sans réglage, l'app coche D'OFFICE au chrono une routine qui a une durée (onceMin) et qui est la SEULE routine liée à son activité ; quand plusieurs routines partagent l'activité, l'app demande à l'arrêt du chrono pour laquelle c'était. Demande une activité liée ; les coches sont posées par l'app. Seulement à la demande ou avec l'accord de l'utilisateur." },
            momentShares: { type: "object", description: "Parts RÉGLÉES d'une routine répartie : moment → part de la cible du jour, sur les moments de splitMoments. Ex. {\"miracle\": 1, \"morning\": 2, \"midday\": 2, \"afternoon\": 2, \"evening\": 1} pour 8 verres d'eau. Sans elle : parts égales. {} = revenir aux parts égales. Seulement quand l'utilisateur donne ses parts." },
            splitMoments: { type: "array", items: { type: "string" }, description: "Routine QUOTIDIENNE RÉPARTIE sur plusieurs moments : miracle|morning|midday|afternoon|evening (ou miracle morning, matin, midi, après-midi, soir ; miracle = le moment Miracle Morning, avant le matin, quand l'utilisateur l'a allumé), deux ou plus. La cible du jour se partage (20 pompes matin + soir = 10 et 10 ; le surplus va aux premiers moments) : la routine reste dans un moment jusqu'à sa part, puis passe d'elle-même au suivant. [] ou un seul moment = plus répartie. Propose-la pour une routine faite naturellement en plusieurs fois (repas midi + soir, pompes matin + soir) ; applique-la quand l'utilisateur la demande ou l'accepte." },
        },
    },
};
exports.CREATE_ROUTINE_TOOL = CREATE_ROUTINE_TOOL;
const CREATE_ACTIVITY_TOOL = {
    name: "create_activity",
    description: "Crée une **activité** : tracking de temps avec chrono (ex: Deep Work, Running, Lecture). " +
        "Utilise cet outil quand l'utilisateur veut mesurer le temps passé sur quelque chose. " +
        "⚠️ NE PAS utiliser pour tracker une fréquence/compteur → create_routine. " +
        "Demande confirmation avant de créer.",
    inputSchema: {
        type: "object",
        required: ["name", "domainId"],
        properties: {
            name: { type: "string", description: "Nom de l'activité (ex: Deep Work, Running)" },
            domainId: { type: "string", description: "id du domaine (get_user_context)" },
            goalMin: { type: "number", description: "Objectif en minutes/jour" },
        },
    },
};
exports.CREATE_ACTIVITY_TOOL = CREATE_ACTIVITY_TOOL;
const CREATE_DOMAIN_TOOL = {
    name: "create_domain",
    description: "Crée un nouveau domaine de vie dans Productivitwo (ex: Santé, Travail, Famille). " +
        "Utilise get_user_context pour vérifier qu'un domaine similaire n'existe pas déjà. " +
        "Demande confirmation avant de créer.",
    inputSchema: {
        type: "object",
        required: ["name"],
        properties: {
            name: { type: "string", description: "Nom du domaine (ex: Santé, Travail, Famille)" },
            goalMinDay: { type: "number", description: "Objectif quotidien en minutes (null = auto depuis les activités)" },
            autoGoal: { type: "boolean", description: "true = objectif calculé depuis les activités (défaut: true)" },
            colorValue: { type: "number", description: "Valeur entière Flutter Color.value (optionnel)" },
        },
    },
};
exports.CREATE_DOMAIN_TOOL = CREATE_DOMAIN_TOOL;
const PUSH_ASSISTANT_MESSAGE_TOOL = {
    name: "push_assistant_message",
    description: "Écrit un message pour l'assistant Productivitwo — visible dans le web app sous forme de conseil animé. " +
        "Utilise cet outil pour planifier des nudges proactifs sur des jours futurs. " +
        "Le message ne s'affiche QUE si sa condition est vraie le jour J. " +
        "Appelle get_user_context d'abord pour avoir les IDs nécessaires aux conditions.",
    inputSchema: {
        type: "object",
        required: ["targetDate", "text", "condition"],
        properties: {
            targetDate: {
                type: "string",
                description: "Date cible YYYY-MM-DD — jour où la condition sera évaluée",
            },
            text: {
                type: "string",
                description: "Texte affiché par l'assistant (style direct, 1-3 phrases max)",
            },
            condition: {
                type: "object",
                required: ["type"],
                description: "Condition d'activation évaluée localement dans l'app",
                properties: {
                    type: {
                        type: "string",
                        enum: [
                            "always",
                            "overdue_count",
                            "day_plan_empty",
                            "project_inactive_days",
                            "activity_behind_target",
                            "habit_streak_broken",
                            "inbox_overflow",
                            "project_deadline_near",
                            "no_now_focus",
                            "routine_completion_low",
                            "day_plan_overloaded",
                            "no_activity_logged_today",
                            "project_milestone_today",
                            "week_start",
                            "week_end",
                            "activity_streak",
                            "first_open_of_day",
                            "custom_date",
                        ],
                        description: "always · overdue_count(min) · day_plan_empty · project_inactive_days(projectId,days) · " +
                            "activity_behind_target(activityId) · habit_streak_broken(habitId) · " +
                            "inbox_overflow(min) · project_deadline_near(projectId,daysBefore) · no_now_focus(beforeHour) · " +
                            "routine_completion_low(maxPercent) · day_plan_overloaded(min) · no_activity_logged_today · " +
                            "project_milestone_today(projectId) · week_start · week_end · " +
                            "activity_streak(activityId,minDays) · " +
                            "first_open_of_day · custom_date(date)",
                    },
                    min: { type: "number", description: "Seuil minimum (overdue_count, inbox_overflow, day_plan_overloaded)" },
                    projectId: { type: "string", description: "ID projet (project_inactive_days, project_deadline_near, project_milestone_today)" },
                    days: { type: "number", description: "Jours d'inactivité (project_inactive_days)" },
                    daysBefore: { type: "number", description: "Jours avant deadline (project_deadline_near)" },
                    activityId: { type: "string", description: "ID activité (activity_behind_target, activity_streak)" },
                    habitId: { type: "string", description: "ID habitude (habit_streak_broken)" },
                    beforeHour: { type: "number", description: "Heure limite 0-23 (no_now_focus) — ex: 10 = avant 10h" },
                    maxPercent: { type: "number", description: "Taux de complétion max en % (routine_completion_low) — ex: 50 = moins de 50%" },
                    minDays: { type: "number", description: "Nombre de jours consécutifs minimum (activity_streak)" },
                    date: { type: "string", description: "Date exacte YYYY-MM-DD (custom_date)" },
                },
            },
            expiresAfterDays: {
                type: "number",
                description: "Expiration automatique si non vu après N jours (défaut: 2)",
            },
            characterName: {
                type: "string",
                description: "Nom affiché du personnage (défaut: ORION)",
            },
            priority: {
                type: "number",
                description: "Ordre d'affichage si plusieurs messages le même jour (1=plus prioritaire)",
            },
            action: {
                type: "object",
                description: "Bouton d'action optionnel affiché sous le texte",
                properties: {
                    type: {
                        type: "string",
                        enum: ["open_day_plan", "open_project", "open_gantt_task", "open_activity"],
                        description: "Deep link — open_gantt_task ouvre la fiche de la tâche directement (payload: { projectId, taskId })",
                    },
                    label: { type: "string", description: "Libellé du bouton (ex: 'Voir le plan')" },
                    payload: {
                        type: "object",
                        description: "Données complémentaires (ex: { projectId: 'abc' })",
                    },
                },
            },
        },
    },
};
exports.PUSH_ASSISTANT_MESSAGE_TOOL = PUSH_ASSISTANT_MESSAGE_TOOL;
const UPDATE_DOMAIN_TOOL = {
    name: "update_domain",
    description: "Modifie un domaine de vie existant : nom, objectif quotidien, couleur. Seuls les champs fournis changent. " +
        "Le renommage est sûr : activités, projets et objectifs référencent le domaine par id. " +
        "(La fiche intention / minimum vital se modifie via save_domain_definition.)",
    inputSchema: {
        type: "object",
        required: ["domainId"],
        properties: {
            domainId: { type: "string", description: "id du domaine (get_user_context)" },
            name: { type: "string", description: "Nouveau nom" },
            goalMinDay: { type: "number", description: "Objectif quotidien en minutes (0 = retirer)" },
            autoGoal: { type: "boolean", description: "true = objectif calculé depuis les activités" },
            colorValue: { type: "number", description: "Valeur entière Flutter Color.value" },
        },
    },
};
exports.UPDATE_DOMAIN_TOOL = UPDATE_DOMAIN_TOOL;
const DELETE_DOMAIN_TOOL = {
    name: "delete_domain",
    description: "Archive un domaine de vie et toutes ses activités + routines (cascade). " +
        "L'élément reste récupérable depuis les Archives — la suppression définitive " +
        "est réservée à l'utilisateur depuis le web app. " +
        "Demande toujours confirmation avant d'appeler.",
    inputSchema: {
        type: "object",
        required: ["domainId"],
        properties: {
            domainId: { type: "string", description: "id du domaine (get_user_context)" },
        },
    },
};
exports.DELETE_DOMAIN_TOOL = DELETE_DOMAIN_TOOL;
const GET_DOCUMENT_TEMPLATE_TOOL = {
    name: "get_document_template",
    description: "Retourne le template HTML de référence pour créer un programme Productivitwo. " +
        "TOUJOURS appeler cet outil avant de générer un programme HTML. " +
        "Adapter le template au contenu du programme et aux couleurs du domaine (variable --gold).",
    inputSchema: { type: "object", properties: {} },
};
exports.GET_DOCUMENT_TEMPLATE_TOOL = GET_DOCUMENT_TEMPLATE_TOOL;
const SAVE_DOCUMENT_TOOL = {
    name: "save_document",
    description: "Sauvegarde ou met à jour un document HTML dans Productivitwo (programme, plan, bilan, fiche, brief, livrable). " +
        "Pour MODIFIER un document existant : passer son documentId (obtenu via get_documents) — évite les doublons. " +
        "Pour CRÉER un nouveau document : ne pas passer documentId. " +
        "Toujours lier au projectId et taskId si disponibles — utilisés pour l'affichage dans l'app. " +
        "Renseigner category pour classer le document dans le bon dossier de la tâche. " +
        "Renseigner subtitle avec un résumé court (ex: 'Phase 1 · 4 séances/semaine · Mois 1-2'). " +
        "Après chaque save_document réussi, envoyer une push_notification pour informer l'utilisateur.",
    inputSchema: {
        type: "object",
        required: ["title", "content"],
        properties: {
            title: { type: "string", description: "Titre du document (ex: Programme Prise de Masse 6 mois)" },
            content: { type: "string", description: "Contenu du document. HTML complet pour les catégories classiques. Pour category 'playbook' : MARKDOWN interactif (voir la description de category)." },
            projectId: { type: "string", description: "id du projet Gantt associé (obtenu via list_projects ou get_project)" },
            taskId: { type: "string", description: "id de la tâche Gantt associée (obtenu via get_project → tasks[].id). Toujours renseigner si le document concerne une tâche spécifique." },
            category: { type: "string", enum: ["programme", "brief", "recherche", "livrable", "notes", "playbook"], description: "Catégorie du document : 'programme' = plan structuré, 'brief' = cahier des charges, 'recherche' = analyse/veille, 'livrable' = output final, 'notes' = notes de travail, 'playbook' = document de pilotage INTERACTIF affiché sous le Gantt du projet. Défaut : 'notes'.\n\nPour 'playbook' (MARKDOWN, JAMAIS de HTML, TOUJOURS passer projectId) : ⚠️ le playbook est un MIROIR AUTOMATIQUE du Gantt — l'app le crée et le resynchronise toute seule à chaque ouverture. La STRUCTURE (1 carte par tâche, 1 case par action, titres, état coché) vient du GANTT : pour ajouter/renommer/supprimer une étape, modifie le GANTT (push_gantt / add_task / update_task), PAS le document. Tu n'as normalement PAS besoin de créer un playbook à la main.\n\nÀ quoi sert save_document sur un playbook : enrichir la COUCHE DE NOTES que le Gantt n'a pas (objectif de bloc, points de vigilance, descriptions). L'app conserve ces notes PAR ID d'action lors du resync. Workflow : get_documents(category 'playbook') pour lire le content → ajoute/ajuste les notes sur les lignes voulues EN GARDANT leur ref '^task:TASKID/ACTIONID' → save_document avec le documentId. ⚠️ Une case SANS ref ^task: est SUPPRIMÉE au prochain resync (l'app ne réémet que les actions réelles du Gantt) — garde TOUJOURS la ref sur chaque case.\n\nConventions de rendu (style « hero » auto : bannière, barre de progression, cartes) :\n- '# Titre' (UN seul, en tête, avec emoji) = bannière hero ; la 1ʳᵉ ligne '> ...' juste après = sous-titre.\n- '## 🎬 Nom du bloc' = une CARTE (= une tâche Gantt ; au resync le titre est repris du Gantt).\n- '_texte en italique_' (ligne entière, juste sous un '##') = ligne « objectif » du bloc.\n- '- [ ] Titre — description ^task:TASKID/ACTIONID' = case LIÉE à une action (état coché synchronisé DANS LES DEUX SENS doc↔Gantt). Le ' — ' sépare un TITRE gras et une DESCRIPTION grise. '- [x]' = cochée.\n- une ligne INDENTÉE de 2 espaces juste sous un item = note de cet item, colorée selon l'emoji de tête ('  ⚠️' orange, '  ★' or, '  ✅' vert). Sers-t'en pour les points de vigilance par étape.\n- '> ⚠️/✅/💡 texte' (non indenté) = bloc « point d'attention » pleine largeur.\nRécupère TASKID via tasks[].id et ACTIONID via tasks[].actions[].id avec get_project. Ex d'item enrichi : '- [ ] Brancher Claude — connecter le connecteur MCP ^task:abc-123/def-456\\n  ⚠️ nécessite Claude Pro'." },
            documentId: { type: "string", description: "id du document existant à mettre à jour — obtenu via get_documents. NE PAS passer pour une création." },
            domainId: { type: "string", description: "id du domaine (obtenu via get_user_context) — utilisé pour la couleur de la carte dans l'app" },
            subtitle: { type: "string", description: "Résumé court affiché sur la carte preview (ex: 'Phase 1 · 4 séances/semaine · Mois 1-2')" },
        },
    },
};
exports.SAVE_DOCUMENT_TOOL = SAVE_DOCUMENT_TOOL;
const GET_DOCUMENTS_TOOL = {
    name: "get_documents",
    description: "Récupère les documents sauvegardés (programmes, plans, bilans, briefs, livrables). " +
        "Utilise cet outil pour relire un document et le comparer à l'état actuel, ou pour vérifier si un document existe avant d'en créer un nouveau. " +
        "Retourne la liste avec titres, catégories et dates.",
    inputSchema: {
        type: "object",
        properties: {
            projectId: { type: "string", description: "Filtrer par projet (optionnel)" },
            taskId: { type: "string", description: "Filtrer par tâche Gantt (optionnel) — retourne uniquement les documents associés à cette tâche" },
        },
    },
};
exports.GET_DOCUMENTS_TOOL = GET_DOCUMENTS_TOOL;
const DELETE_DOCUMENT_TOOL = {
    name: "delete_document",
    description: "Supprime définitivement un document sauvegardé (programme, bilan, fiche). " +
        "Utilise get_documents pour obtenir le documentId avant d'appeler cet outil. " +
        "Demande confirmation à l'utilisateur avant de supprimer.",
    inputSchema: {
        type: "object",
        required: ["documentId"],
        properties: {
            documentId: { type: "string", description: "id du document à supprimer (obtenu via get_documents)" },
        },
    },
};
exports.DELETE_DOCUMENT_TOOL = DELETE_DOCUMENT_TOOL;
const GET_ARCHIVES_TOOL = {
    name: "get_archives",
    description: "Liste tous les éléments archivés (deleted:true) : domaines, activités, routines. " +
        "Utilise cet outil pour voir ce qui a été supprimé et pouvoir restaurer en cas d'erreur.",
    inputSchema: { type: "object", properties: {} },
};
exports.GET_ARCHIVES_TOOL = GET_ARCHIVES_TOOL;
const RESTORE_ITEM_TOOL = {
    name: "restore_item",
    description: "Restaure un élément archivé (annule la suppression). " +
        "Utilise get_archives pour obtenir l'id. " +
        "collection: 'domains' ou 'activities'.",
    inputSchema: {
        type: "object",
        required: ["collection", "itemId"],
        properties: {
            collection: {
                type: "string",
                enum: ["domains", "activities"],
                description: "La collection Firestore",
            },
            itemId: { type: "string", description: "id de l'élément à restaurer" },
        },
    },
};
exports.RESTORE_ITEM_TOOL = RESTORE_ITEM_TOOL;
const DELETE_ACTIVITY_TOOL = {
    name: "delete_activity",
    description: "Archive une activité et ses routines liées (cascade). " +
        "L'élément reste récupérable depuis les Archives — la suppression définitive " +
        "est réservée à l'utilisateur depuis le web app. " +
        "Demande toujours confirmation avant d'appeler.",
    inputSchema: {
        type: "object",
        required: ["activityId"],
        properties: {
            activityId: { type: "string", description: "id de l'activité (get_user_context)" },
        },
    },
};
exports.DELETE_ACTIVITY_TOOL = DELETE_ACTIVITY_TOOL;
const UPDATE_PROJECT_TOOL = {
    name: "update_project",
    description: "Modifie les métadonnées d'un projet Gantt existant sans toucher aux tâches/phases. " +
        "Utilise cet outil pour changer le domaine, le titre, la description, le statut ou le projet parent " +
        "(parentProjectId : rattacher un projet sous un projet « client/dossier », \"\" pour détacher), ou l'activité-temps " +
        "liée (linkedActivityId : le chrono du projet et la file des blocs d'activité passent par elle ; \"\" pour délier). " +
        "Utilise list_projects pour obtenir le projectId.",
    inputSchema: {
        type: "object",
        required: ["projectId"],
        properties: {
            projectId: { type: "string", description: "id du projet (list_projects)" },
            domainId: { type: "string", description: "id du domaine (get_user_context)" },
            title: { type: "string" },
            description: { type: "string", description: "CONCIS : 2-3 phrases (~300 caractères max) — le cap et le contexte essentiel. JAMAIS d'audit, de spec ou d'historique ici : ce détail va dans un DOCUMENT du projet (save_document, category 'notes' ou 'brief'). La fiche mobile tronque au-delà de 4 lignes." },
            status: { type: "string", enum: ["active", "archived", "done"] },
            parentProjectId: { type: "string", description: "id du projet parent (client / dossier) ; chaîne vide = détacher (projet racine)" },
            linkedActivityId: { type: "string", description: "id d'une activité-temps (get_user_context, type time) : le projet est lié à cette activité — chrono ciblé, et un bloc de cette activité propose sa prochaine action ; chaîne vide = délier" },
            phases: {
                type: "array",
                description: "Retouche UNITAIRE de phases existantes (par id, get_project → phases[].id) : seuls les champs fournis changent, les autres phases ne bougent pas. Pour ajouter / supprimer des phases, passer par push_gantt.",
                items: {
                    type: "object",
                    required: ["id"],
                    properties: {
                        id: { type: "string" },
                        label: { type: "string" },
                        color: { type: "string", description: "hex, ex. #0F766E" },
                        startDate: { type: "string", description: "YYYY-MM-DD" },
                        endDate: { type: "string", description: "YYYY-MM-DD" },
                    },
                },
            },
        },
    },
};
exports.UPDATE_PROJECT_TOOL = UPDATE_PROJECT_TOOL;
const UPDATE_TASK_STATUS_TOOL = {
    name: "update_task_status",
    description: "Met à jour le statut d'une tâche Gantt (pending → done, skipped, etc.). " +
        "Utilise list_projects + get_project pour obtenir projectId et taskId. " +
        "Beaucoup plus rapide que de recréer tout le projet.",
    inputSchema: {
        type: "object",
        required: ["projectId", "taskId", "status"],
        properties: {
            projectId: { type: "string", description: "id du projet (list_projects)" },
            taskId: { type: "string", description: "id de la tâche (get_project)" },
            status: { type: "string", enum: ["pending", "done", "skipped"], description: "Nouveau statut" },
        },
    },
};
exports.UPDATE_TASK_STATUS_TOOL = UPDATE_TASK_STATUS_TOOL;
const DELETE_TASK_TOOL = {
    name: "delete_task",
    description: "Supprime UNE tâche d'un projet (et ses actions), comme « Supprimer la tâche » dans l'app. Les blocs du programme " +
        "encore à venir qui la visent sont libérés ; le vécu (blocs faits ou passés, chronos) ne bouge pas. Pour une tâche " +
        "abandonnée mais qu'on veut garder en trace, préférer update_task_status skipped. Une tâche principale d'une séance " +
        "(📝 / 🎯 / ✅) est refusée sans force:true (sinon delete_intervention ou update_task pour la détacher). " +
        "Demande toujours confirmation à l'utilisateur avant d'appeler.",
    inputSchema: {
        type: "object",
        required: ["projectId", "taskId"],
        properties: {
            projectId: { type: "string", description: "id du projet (list_projects)" },
            taskId: { type: "string", description: "id de la tâche (get_project)" },
            force: { type: "boolean", description: "supprimer même une tâche principale de séance" },
        },
    },
};
exports.DELETE_TASK_TOOL = DELETE_TASK_TOOL;
const UPDATE_ACTIVITY_TOOL = {
    name: "update_activity",
    description: "Modifie une activité existante (nom, domaine, type, objectif, unité, contexte horaire, répartition d'une routine sur plusieurs moments). " +
        "Utilise get_user_context pour obtenir l'activityId. " +
        "Ne modifie que les champs fournis, laisse les autres inchangés.",
    inputSchema: {
        type: "object",
        required: ["activityId"],
        properties: {
            activityId: { type: "string", description: "id de l'activité (get_user_context)" },
            name: { type: "string" },
            domainId: { type: "string" },
            goalMin: { type: "number", description: "minutes/jour d'une activité 'time' ; 0 = plus de minimum" },
            pinGoal: { type: "boolean", description: "true = épingle goalMin comme un réglage fait à la main : la calibration automatique de l'app n'y touchera plus. Seulement si l'utilisateur le demande. false = rend la cible à la calibration automatique." },
            unit: { type: "string" },
            habitFreq: { type: "number", description: "0=daily, 1=weekly, 2=monthly" },
            habitTarget: { type: "number", description: "cible par période — avec finalTarget, c'est le PALIER courant" },
            finalTarget: { type: "number", description: "cap de progression d'une routine quotidienne (ex: 50 pompes/j) — habitTarget devient le palier courant, démarré bas, ajusté chaque lundi selon les hits réels. 0 = retirer la progression" },
            rolling: { type: "boolean", description: "Routine QUOTIDIENNE comptée SUR 7 JOURS glissants (true) au lieu de chaque jour (false) : ce qui est fait en plus rattrape d'abord un jour raté des 7 derniers jours (la série recolle), puis couvre les jours suivants (cible 10, 30 faites = deux jours d'avance) ; un jour raté ne s'ajoute pas à la cible. Pour les routines de volume qu'on peut faire d'avance (pompes, étirements, lecture). Trois rythmes en tout : chaque jour (rolling:false, catchUp:false : eau, prière, planifier) · rattrapable (catchUp:true) · sur 7 jours (rolling:true). Propose-le, applique-le quand l'utilisateur le demande ou l'accepte." },
            catchUp: { type: "boolean", description: "Routine QUOTIDIENNE « RATTRAPABLE » (true) : un jour raté se rattrape dans les 7 jours en faisant plus un autre jour (la série recolle, sans devenir une journée parfaite après coup), SANS avance sur les jours suivants. Pour ce qui s'entasse quand on ne le fait pas (vaisselle, rangement, lessive). Exclusif de rolling (« sur 7 jours », qui rattrape aussi et ajoute l'avance). false = plus de rattrapage. Propose-le, applique-le quand l'utilisateur le demande ou l'accepte." },
            autoTarget: { type: "boolean", description: "Routine QUOTIDIENNE à CIBLE AUTOMATIQUE (true) : la cible suit ce qui est vraiment fait — 120 % ou plus sur les 7 derniers jours clos = un cran de plus (10 % de la cible, 1 au moins, jamais au-dessus de la moyenne faite), moins de 50 % = un cran de moins, une fois par semaine au plus, jamais pendant un gel. Appliqué par l'app à son lancement ; une hausse ne casse pas la série. Refusé si la routine a un cap (finalTarget : les paliers pilotent déjà). false = la cible ne bouge plus seule. Seulement quand l'utilisateur le demande ou l'accepte." },
            minPerHit: { type: "number", description: "« Le chrono coche » : minutes de chrono sur l'activité liée (linkedActivityId) qui valent UNE coche de la routine (ex. 5 → 15 min de Rangement = 3 coches). 0 = éteindre (pose chronoOff). Sans réglage, l'app coche D'OFFICE au chrono une routine qui a une durée (onceMin) et qui est la SEULE routine liée à son activité ; quand plusieurs routines partagent l'activité, l'app demande à l'arrêt du chrono pour laquelle c'était. Demande une activité liée ; les coches sont posées par l'app. Seulement à la demande ou avec l'accord de l'utilisateur." },
            linkedActivityId: { type: "string", description: "id de l'activité de TEMPS liée à la routine (son chrono ; requise pour minPerHit). Chaîne vide = délier." },
            timeContext: { type: "string", description: "contexte horaire de la routine : miracle|morning|midday|afternoon|evening|meal|day|allday|any (miracle = le moment Miracle Morning, avant le matin) — fenêtre naturelle (hygiène du soir=evening, boire de l'eau=allday). Vide = revenir à l'auto (catalogue)" },
            momentShares: { type: "object", description: "Parts RÉGLÉES d'une routine répartie : moment → part de la cible du jour, sur les moments de splitMoments. Ex. {\"miracle\": 1, \"morning\": 2, \"midday\": 2, \"afternoon\": 2, \"evening\": 1} pour 8 verres d'eau. Sans elle : parts égales. {} = revenir aux parts égales. Seulement quand l'utilisateur donne ses parts." },
            splitMoments: { type: "array", items: { type: "string" }, description: "Routine QUOTIDIENNE RÉPARTIE sur plusieurs moments : miracle|morning|midday|afternoon|evening (ou miracle morning, matin, midi, après-midi, soir ; miracle = le moment Miracle Morning, avant le matin, quand l'utilisateur l'a allumé), deux ou plus. La cible du jour se partage (20 pompes matin + soir = 10 et 10 ; le surplus va aux premiers moments) : la routine reste dans un moment jusqu'à sa part, puis passe d'elle-même au suivant. [] ou un seul moment = plus répartie. Propose-la pour une routine faite naturellement en plusieurs fois (repas midi + soir, pompes matin + soir) ; applique-la quand l'utilisateur la demande ou l'accepte." },
        },
    },
};
exports.UPDATE_ACTIVITY_TOOL = UPDATE_ACTIVITY_TOOL;
const DELETE_ROUTINE_TOOL = {
    name: "delete_routine",
    description: "Archive une routine. L'élément reste récupérable depuis les Archives — " +
        "la suppression définitive est réservée à l'utilisateur depuis le web app. " +
        "Demande toujours confirmation avant d'appeler.",
    inputSchema: {
        type: "object",
        required: ["routineId"],
        properties: {
            routineId: { type: "string", description: "id de la routine (obtenu via get_user_context)" },
        },
    },
};
exports.DELETE_ROUTINE_TOOL = DELETE_ROUTINE_TOOL;
const GET_DAY_BLOCKS_TOOL = {
    name: "get_day_blocks",
    description: "Retourne les blocs de journée (Miracle Morning, Matinée, Midi, Soir…) avec horaires. " +
        "Utile avant schedule_day pour adapter les blocs horaires à la structure de la journée.",
    inputSchema: { type: "object", properties: {} },
};
exports.GET_DAY_BLOCKS_TOOL = GET_DAY_BLOCKS_TOOL;
const ARCHIVE_PROJECT_TOOL = {
    name: "archive_project",
    description: "Met un projet Gantt en veille (archived) ou le réactive (active). " +
        "Un projet en veille reste visible dans la section 'En veille' du web app " +
        "mais n'apparaît plus dans le focus principal. " +
        "Utilise cet outil plutôt que delete_project pour les projets à reprendre plus tard.",
    inputSchema: {
        type: "object",
        required: ["projectId"],
        properties: {
            projectId: { type: "string", description: "id du projet" },
            restore: {
                type: "boolean",
                description: "true = réactiver le projet, false/absent = mettre en veille",
            },
        },
    },
};
exports.ARCHIVE_PROJECT_TOOL = ARCHIVE_PROJECT_TOOL;
const DELETE_PROJECT_TOOL = {
    name: "delete_project",
    description: "Supprime définitivement un projet Gantt et son objectif stratégique associé. " +
        "Utilise list_projects pour trouver l'id avant de supprimer. " +
        "Demande toujours confirmation à l'utilisateur avant d'appeler cet outil.",
    inputSchema: {
        type: "object",
        required: ["projectId"],
        properties: {
            projectId: { type: "string", description: "id du projet à supprimer" },
            deleteObjective: {
                type: "boolean",
                description: "Si true, supprime aussi l'objectif stratégique lié (défaut: false)",
            },
        },
    },
};
exports.DELETE_PROJECT_TOOL = DELETE_PROJECT_TOOL;
const LIST_PROJECTS_TOOL = {
    name: "list_projects",
    description: "Liste les projets Gantt existants dans Productivitwo. " +
        "Appelle cet outil avant de modifier un projet afin de récupérer son id.",
    inputSchema: { type: "object", properties: {} },
};
exports.LIST_PROJECTS_TOOL = LIST_PROJECTS_TOOL;
const GET_PROJECT_TOOL = {
    name: "get_project",
    description: "Retourne le détail complet d'un projet Gantt (phases, tâches, jalons). " +
        "Utilise cet outil pour lire un projet avant de le modifier.",
    inputSchema: {
        type: "object",
        required: ["projectId"],
        properties: {
            projectId: { type: "string", description: "L'id du projet (obtenu via list_projects)" },
        },
    },
};
exports.GET_PROJECT_TOOL = GET_PROJECT_TOOL;
const PUSH_GANTT_MCP_TOOL = {
    name: "push_gantt",
    description: "Crée ou met à jour un projet Gantt dans Productivitwo. " +
        "Pour modifier un projet existant, fournis son id (obtenu via list_projects + get_project) " +
        "avec le contenu complet mis à jour. Pour créer un nouveau projet, omets l'id." + " " + title_style_1.WRITING_RULES,
    inputSchema: {
        type: "object",
        required: ["project"],
        properties: {
            project: {
                type: "object",
                required: ["title", "startDate"],
                properties: {
                    id: { type: "string", description: "id du projet existant à mettre à jour (obtenu via list_projects). Omets pour créer un nouveau projet." },
                    title: { type: "string" },
                    description: { type: "string", description: "CONCIS : 2-3 phrases (~300 caractères max) — le cap et le contexte essentiel. JAMAIS d'audit, de spec ou d'historique ici : ce détail va dans un DOCUMENT du projet (save_document, category 'notes' ou 'brief'). La fiche mobile tronque au-delà de 4 lignes." },
                    domainId: { type: "string", description: "id du domaine (get_user_context)" },
                    startDate: { type: "string", description: "YYYY-MM-DD" },
                    endDate: { type: "string", description: "YYYY-MM-DD" },
                    phases: {
                        type: "array",
                        items: {
                            type: "object",
                            required: ["label", "startDate", "endDate"],
                            properties: {
                                label: { type: "string" },
                                color: { type: "string" },
                                startDate: { type: "string" },
                                endDate: { type: "string" },
                            },
                        },
                    },
                    tasks: {
                        type: "array",
                        items: {
                            type: "object",
                            required: ["title", "startDate"],
                            properties: {
                                title: { type: "string" },
                                groupLabel: { type: "string", description: "Libellé de la phase (= phases[].label) : la tâche y est rattachée automatiquement (phaseId posé par le serveur)" },
                                phaseId: { type: "string", description: "id de phase (re-push d'un projet existant) — ou libellé, résolu comme groupLabel" },
                                startDate: { type: "string" },
                                endDate: { type: "string" },
                                isMilestone: { type: "boolean" },
                                color: { type: "string" },
                                barLabel: { type: "string" },
                                estimatedMin: TASK_ESTIMATED_MIN_SCHEMA,
                                status: { type: "string", enum: ["pending", "done", "skipped"] },
                                actions: {
                                    type: "array",
                                    items: TASK_ACTION_ITEM_SCHEMA,
                                    description: "Sous-actions opérationnelles — string simple, OU objet " +
                                        "{ title, linkedActivityId?, contexts?, estimatedMin?, dueDate?, focusDate?, note? } pour lier l'action à une " +
                                        "activité-temps (chrono ciblé) dès la création. " +
                                        "Pour une tâche de développement, utiliser le format mini-spec en 4 lignes :\n" +
                                        "  1. \"Objectif : <ce que la tâche doit accomplir>\"\n" +
                                        "  2. \"Fichiers : <fichiers ou zones concernés, ex: lib/web/gantt_screen.dart, functions/src/execute.ts>\"\n" +
                                        "  3. \"Critères : <liste des critères d'acceptation vérifiables>\"\n" +
                                        "  4. \"Contraintes : <limites techniques, libs interdites, rétrocompatibilité…>\"\n" +
                                        "Pour une tâche non-dev : 2 à 4 étapes courtes avec verbe d'action.",
                                },
                            },
                        },
                    },
                },
            },
            strategicObjective: {
                type: "object",
                properties: {
                    title: { type: "string" },
                    kpiTarget: { type: "string" },
                    horizonLabel: { type: "string" },
                },
            },
        },
    },
};
exports.PUSH_GANTT_MCP_TOOL = PUSH_GANTT_MCP_TOOL;
exports.GET_ASSISTANT_MESSAGES_TOOL = {
    name: "get_assistant_messages",
    description: "Retourne les messages ORION déjà programmés (pending) et les 10 derniers affichés (shown). " +
        "APPELLE CET OUTIL AVANT push_assistant_message pour éviter les doublons et voir ce qui est déjà planifié. " +
        "Utilise-le aussi pour auditer, mettre à jour ou supprimer des messages existants.",
    inputSchema: { type: "object", properties: {} },
};
exports.DELETE_ASSISTANT_MESSAGE_TOOL = {
    name: "delete_assistant_message",
    description: "Supprime ou expire un message ORION existant. " +
        "Utilise get_assistant_messages pour obtenir le messageId. " +
        "Utile pour retirer un message obsolète ou incorrect avant d'en créer un nouveau.",
    inputSchema: {
        type: "object",
        required: ["messageId"],
        properties: {
            messageId: { type: "string", description: "id du message (obtenu via get_assistant_messages)" },
        },
    },
};
const ADD_TASK_TOOL = {
    name: "add_task",
    description: "Ajoute une seule tâche à un projet Gantt existant sans réécrire tout le projet. " +
        "Utilise list_projects + get_project pour obtenir projectId et les phaseId. " +
        "Préférer cet outil à push_gantt quand on ajoute une tâche isolée." + " " + title_style_1.WRITING_RULES,
    inputSchema: {
        type: "object",
        required: ["projectId", "title", "startDate"],
        properties: {
            projectId: { type: "string", description: "id du projet (list_projects)" },
            title: { type: "string" },
            phaseId: { type: "string", description: "id de la phase (get_project) — ou son libellé exact, résolu par le serveur" },
            groupLabel: { type: "string" },
            startDate: { type: "string", description: "YYYY-MM-DD" },
            endDate: { type: "string", description: "YYYY-MM-DD" },
            isMilestone: { type: "boolean" },
            color: { type: "string" },
            barLabel: { type: "string" },
            estimatedMin: TASK_ESTIMATED_MIN_SCHEMA,
            status: { type: "string", enum: ["pending", "done", "skipped"] },
            actions: {
                type: "array",
                items: TASK_ACTION_ITEM_SCHEMA,
                description: "Sous-actions opérationnelles — string simple, OU objet " +
                    "{ title, linkedActivityId?, contexts?, estimatedMin?, dueDate?, focusDate?, note? } pour lier l'action à une " +
                    "activité-temps (chrono ciblé) dès la création. " +
                    "Pour une tâche de développement, utiliser le format mini-spec en 4 lignes :\n" +
                    "  1. \"Objectif : <ce que la tâche doit accomplir>\"\n" +
                    "  2. \"Fichiers : <fichiers ou zones concernés, ex: lib/web/gantt_screen.dart, functions/src/execute.ts>\"\n" +
                    "  3. \"Critères : <liste des critères d'acceptation vérifiables>\"\n" +
                    "  4. \"Contraintes : <limites techniques, libs interdites, rétrocompatibilité…>\"\n" +
                    "Pour une tâche non-dev : 2 à 4 étapes courtes avec verbe d'action.",
            },
        },
    },
};
exports.ADD_TASK_TOOL = ADD_TASK_TOOL;
const UPDATE_TASK_TOOL = {
    name: "update_task",
    description: "Modifie les champs d'une tâche Gantt existante (titre, dates, actions, phase…). " +
        "Ne modifie que les champs fournis, laisse les autres inchangés. " +
        "Utilise list_projects + get_project pour obtenir projectId et taskId." + " " + title_style_1.WRITING_RULES,
    inputSchema: {
        type: "object",
        required: ["projectId", "taskId"],
        properties: {
            projectId: { type: "string", description: "id du projet" },
            taskId: { type: "string", description: "id de la tâche (get_project)" },
            title: { type: "string" },
            description: { type: "string", description: "Description / notes de la tâche (chaîne vide = effacer)" },
            phaseId: { type: "string" },
            groupLabel: { type: "string" },
            startDate: { type: "string", description: "YYYY-MM-DD" },
            endDate: { type: "string", description: "YYYY-MM-DD" },
            isMilestone: { type: "boolean" },
            color: { type: "string" },
            barLabel: { type: "string" },
            estimatedMin: TASK_ESTIMATED_MIN_SCHEMA,
            status: { type: "string", enum: ["pending", "done", "skipped"] },
            interventionId: { type: "string", description: "Rattache la tâche à une intervention du projet (get_project → interventions[]) ; \"\" = détacher. Dates, statut et actions intacts." },
            interventionRole: { type: "string", enum: ["prep", "session", "closure", "extra"], description: "Obligatoire avec interventionId. Un seul prep / session / closure par intervention (refus nommant la tâche en place) ; extra = tâche secondaire (évaluation le jour de la séance…)" },
            actions: {
                type: "array",
                items: TASK_ACTION_ITEM_SCHEMA,
                description: "Remplace toutes les sous-actions (l'état done des titres conservés est préservé). " +
                    "Un item peut être un objet { title, linkedActivityId?, contexts?, estimatedMin?, dueDate?, focusDate?, note? } pour poser le lien chrono.",
            },
        },
    },
};
exports.UPDATE_TASK_TOOL = UPDATE_TASK_TOOL;
const MARK_ACTION_DONE_TOOL = {
    name: "mark_action_done",
    description: "Coche/décoche une sous-action individuelle d'une tâche Gantt sans toucher au reste. " +
        "Idempotent : done:true ⇒ faite (déjà faite = inchangée), done:false ⇒ rouverte ; jamais de bascule. " +
        "Préfère cet outil à update_task quand l'utilisateur progresse sur une action précise. " +
        "Récupère projectId, taskId et actionId via get_project.",
    inputSchema: {
        type: "object",
        required: ["projectId", "taskId", "actionId", "done"],
        properties: {
            projectId: { type: "string", description: "id du projet (list_projects)" },
            taskId: { type: "string", description: "id de la tâche (get_project)" },
            actionId: { type: "string", description: "id de la sous-action (get_project)" },
            done: { type: "boolean", description: "true pour marquer faite, false pour rouvrir (omis = true)" },
        },
    },
};
exports.MARK_ACTION_DONE_TOOL = MARK_ACTION_DONE_TOOL;
const MARK_CHECKLIST_ITEM_TOOL = {
    name: "mark_checklist_item",
    description: "Coche/décoche une micro-action (item de checklist) d'une sous-action de tâche Gantt. " +
        "Tous les items cochés → la sous-action passe faite ; décocher un item d'une sous-action " +
        "faite la rouvre. Récupère projectId, taskId, actionId et l'id de l'item via get_project.",
    inputSchema: {
        type: "object",
        required: ["projectId", "taskId", "actionId", "itemId", "done"],
        properties: {
            projectId: { type: "string", description: "id du projet (list_projects)" },
            taskId: { type: "string", description: "id de la tâche (get_project)" },
            actionId: { type: "string", description: "id de la sous-action (get_project)" },
            itemId: { type: "string", description: "id de l'item de checklist (get_project)" },
            done: { type: "boolean", description: "true pour cocher, false pour décocher" },
        },
    },
};
exports.MARK_CHECKLIST_ITEM_TOOL = MARK_CHECKLIST_ITEM_TOOL;
const ESTIMATE_ACCURACY_TOOL = {
    name: "estimate_accuracy",
    description: "Estimé vs réel : compare l'estimation (estimatedMin) au temps RÉELLEMENT passé, mesuré par le chrono " +
        "ciblé sur l'action (sessions avec actionId ; les tâches via taskId). Renvoie le facteur médian réel/estimé " +
        "(ex. ×1,4 = tu sous-estimes de 40 %), le détail par contexte et par projet/activité, les mesures récentes, " +
        "les actions en cours déjà au-delà de leur estimation et celles travaillées sans estimation (avec leurs ids " +
        "pour update_action). À utiliser AVANT d'estimer des durées : applique le facteur à ta première intuition. " +
        "plan_day en inclut déjà un résumé.",
    inputSchema: {
        type: "object",
        properties: {
            days: { type: "integer", description: "Période analysée en jours (défaut 90, 7 à 365)" },
            limit: { type: "integer", description: "Nombre max de lignes par liste (défaut 15)" },
        },
    },
};
exports.ESTIMATE_ACCURACY_TOOL = ESTIMATE_ACCURACY_TOOL;
// ── Interventions (brief 2026-10, § 2.2) ─────────────────────────────────────
const INTERVENTION_ACTION_SCHEMA = {
    type: "object",
    required: ["title"],
    properties: {
        title: { type: "string" },
        contexts: { type: "array", items: { type: "string" }, description: "ex. [\"@ordinateur\"], [\"@impression\"]" },
        estimatedMin: { type: "number" },
    },
};
const ADD_INTERVENTION_TOOL = {
    name: "add_intervention",
    description: "Crée une INTERVENTION (séance datée : cours, journée client, module) dans un projet et génère ses trois tâches : " +
        "📝 Préparer (J-7 → J-1), 🎯 Séance (jalon le jour J, action « Dérouler la séance » avec le déroulé en étapes cochables) " +
        "et ✅ Clôturer (J → J+2). Les actions de prépa / clôture viennent du modèle (manage_intervention_templates ; " +
        "« default » = adapter au bilan précédent, produire les supports, fiche de séquence, imprimer @impression / fiche de " +
        "séquence, report, dépôt) ou de prepActions / closureActions. Préfère cet outil à add_task pour toute séance. " +
        "FENÊTRE : pour des séances récurrentes (cours, formation), ne crée que celles de cette semaine et de la suivante " +
        "(jusqu'au dimanche de la semaine prochaine), jamais toute une période d'avance ; chaque lundi, ajoute celles de la " +
        "semaine qui entre. Au-delà, seulement si l'utilisateur le demande.",
    inputSchema: {
        type: "object",
        required: ["projectId", "title", "date"],
        properties: {
            projectId: { type: "string" },
            title: { type: "string", description: "ex. « Séance — 12 oct : contrôle + problèmes du tout »" },
            date: { type: "string", description: "YYYY-MM-DD" },
            startTime: { type: "string", description: "HH:mm (défaut : celui du modèle)" },
            endTime: { type: "string", description: "HH:mm (défaut : celui du modèle)" },
            place: { type: "string" },
            templateId: { type: "string", description: "id d'un modèle (manage_intervention_templates list) ; omis = default" },
            docUrl: { type: "string", description: "lien vers le dossier de séance / fiche de séquence" },
            steps: { type: "array", items: { type: "string" }, description: "déroulé de la séance, une étape par ligne (« 13h15 Ramasser le DM »)" },
            prepActions: { type: "array", items: INTERVENTION_ACTION_SCHEMA, description: "remplace les actions de prépa du modèle" },
            closureActions: { type: "array", items: INTERVENTION_ACTION_SCHEMA, description: "remplace les actions de clôture du modèle" },
        },
    },
};
exports.ADD_INTERVENTION_TOOL = ADD_INTERVENTION_TOOL;
const UPDATE_INTERVENTION_TOOL = {
    name: "update_intervention",
    description: "Modifie une intervention existante (get_project → interventions[]). Changer la date décale ses trois tâches ; " +
        "status \"cancelled\" annule les tâches restantes ; le BILAN (debriefText + carryOver) est enregistré et les points " +
        "à reprendre deviennent la checklist de l'action « Adapter au bilan précédent » de la séance suivante.",
    inputSchema: {
        type: "object",
        required: ["projectId", "interventionId"],
        properties: {
            projectId: { type: "string" },
            interventionId: { type: "string" },
            title: { type: "string" },
            date: { type: "string", description: "YYYY-MM-DD" },
            startTime: { type: "string" },
            endTime: { type: "string" },
            place: { type: "string" },
            docUrl: { type: "string" },
            status: { type: "string", enum: ["planned", "done", "cancelled"] },
            debriefText: { type: "string", description: "bilan libre de la séance" },
            carryOver: { type: "array", items: { type: "string" }, description: "points à reprendre à la séance suivante" },
            mergeFrom: { type: "string", description: "id d'une autre intervention du projet à FUSIONNER dans celle-ci : ses tâches sont rattachées (un rôle principal déjà tenu → extra), les bilans concaténés, puis elle est retirée" },
        },
    },
};
exports.UPDATE_INTERVENTION_TOOL = UPDATE_INTERVENTION_TOOL;
const PLAN_PREP_TOOL = {
    name: "plan_prep",
    description: "Planifie la PRÉPARATION d'une intervention : pousse les actions ouvertes de sa tâche 📝 dans les trous du " +
        "programme — la veille au soir de préférence, puis les soirs précédents, puis les journées ; l'impression " +
        "(@impression / « Imprimer ») est posée SUR PLACE, collée au début du créneau de la séance (jamais le matin à " +
        "la maison) ; rendez-vous Google Agenda, blocs existants et journée active respectés. apply:false (défaut) = " +
        "proposition à faire valider ; apply:true = pose les blocs via schedule_day(mode:\"fill\") avec chrono ciblé " +
        "(projectId + taskId + actionId). Une action sans trou est signalée avec deux créneaux de repli.",
    inputSchema: {
        type: "object",
        required: ["projectId", "interventionId"],
        properties: {
            projectId: { type: "string" },
            interventionId: { type: "string", description: "get_project → interventions[]" },
            apply: { type: "boolean", description: "true = écrire les blocs (après validation de l'utilisateur)" },
            eveningFrom: { type: "string", description: "début du « soir », HH:mm (défaut 18:00)" },
        },
    },
};
exports.PLAN_PREP_TOOL = PLAN_PREP_TOOL;
const WEEKLY_REVIEW_TOOL = {
    name: "weekly_review",
    description: "Revue hebdo des orphelins (à lancer le dimanche, avant plan_week) : tâches sans phase ou hors des dates de leur " +
        "phase, jalons passés non cochés, clôtures non faites, projets en veille / archivés qui portent encore des séances à " +
        "venir, projets actifs sans séance à 14 jours (mise en veille à proposer), doublons de projets (titre proche + même " +
        "période), triplets 📝 / 🎯 / ✅ non migrés. Ne modifie RIEN : chaque point vient avec l'appel qui le corrige, à " +
        "soumettre à l'utilisateur.",
    inputSchema: {
        type: "object",
        properties: {
            horizonDays: { type: "number", description: "horizon « sans séance » (défaut 14)" },
        },
    },
};
exports.WEEKLY_REVIEW_TOOL = WEEKLY_REVIEW_TOOL;
const DELETE_INTERVENTION_TOOL = {
    name: "delete_intervention",
    description: "Supprime une intervention SANS toucher à ses tâches par défaut (tasks:\"detach\" : elles perdent le lien et restent " +
        "telles quelles, un jalon redevient un jalon simple). tasks:\"cancel\" passe les tâches restantes en skipped ; " +
        "tasks:\"delete\" les supprime (à n'utiliser que sur demande explicite). Retourne la liste des tâches touchées.",
    inputSchema: {
        type: "object",
        required: ["projectId", "interventionId"],
        properties: {
            projectId: { type: "string" },
            interventionId: { type: "string" },
            tasks: { type: "string", enum: ["detach", "cancel", "delete"], description: "défaut : detach" },
        },
    },
};
exports.DELETE_INTERVENTION_TOOL = DELETE_INTERVENTION_TOOL;
const MANAGE_INTERVENTION_TEMPLATES_TOOL = {
    name: "manage_intervention_templates",
    description: "Modèles d'intervention (« séance Chérubins », « journée SOF 7 h »…) : créneau par défaut, lieu, contexte de la " +
        "séance, actions de prépa (fenêtre J-n) et de clôture (J+n) avec contextes et estimations. " +
        "action: list | add (template) | update (templateId + template partiel) | delete (templateId).",
    inputSchema: {
        type: "object",
        required: ["action"],
        properties: {
            action: { type: "string", enum: ["list", "add", "update", "delete"] },
            templateId: { type: "string" },
            template: {
                type: "object",
                properties: {
                    id: { type: "string", description: "slug stable, ex. « cherubins »" },
                    name: { type: "string" },
                    startTime: { type: "string" },
                    endTime: { type: "string" },
                    place: { type: "string" },
                    sessionContext: { type: "string", description: "contexte de « Dérouler la séance », ex. @Chérubins" },
                    prep: {
                        type: "object",
                        properties: {
                            daysBefore: { type: "number" }, endDaysBefore: { type: "number" },
                            actions: { type: "array", items: INTERVENTION_ACTION_SCHEMA },
                        },
                    },
                    closure: {
                        type: "object",
                        properties: {
                            daysAfter: { type: "number" },
                            actions: { type: "array", items: INTERVENTION_ACTION_SCHEMA },
                        },
                    },
                },
            },
        },
    },
};
exports.MANAGE_INTERVENTION_TEMPLATES_TOOL = MANAGE_INTERVENTION_TEMPLATES_TOOL;
const MIGRATE_INTERVENTIONS_TOOL = {
    name: "migrate_interventions",
    description: "Convertit les triplets existants en interventions natives : par groupLabel, chaque jalon 🎯 est apparié à la 📝 " +
        "qui le précède au plus près et à la ✅ qui le suit au plus près (un repère de titre commun — « J3 », « 15 oct » — " +
        "prime) ; un 🏁 le même jour qu'un 🎯 devient une tâche extra de la séance ; un jalon sans 📝 ni ✅ est ignoré sauf " +
        "includeOrphans:true. Créneau : toutes les plages du titre (8h30–12h30 + 13h30–16h30 → 8h30–16h30, pause stockée), " +
        "sinon la description du projet, sinon defaultStart/defaultEnd. dryRun (défaut true) liste ce qui serait créé et " +
        "signale les 📝 / ✅ sans partenaire et les jours à deux interventions ; relance avec dryRun:false pour appliquer.",
    inputSchema: {
        type: "object",
        properties: {
            projectId: { type: "string", description: "omis = tous les projets actifs" },
            dryRun: { type: "boolean" },
            defaultStart: { type: "string" },
            defaultEnd: { type: "string" },
            includeOrphans: { type: "boolean", description: "migrer aussi les jalons sans 📝 ni ✅ (défaut false)" },
        },
    },
};
exports.MIGRATE_INTERVENTIONS_TOOL = MIGRATE_INTERVENTIONS_TOOL;
const MIGRATE_FOCUS_DATES_TOOL = {
    name: "migrate_focus_dates",
    description: "Jour visé : déplace l'échéance propre (dueDate) des actions ouvertes vers focusDate (le jour visé, une intention), " +
        "sauf dans les tâches de séance (📝 / 🎯 / ✅ : leur date est une vraie échéance) ; les actions propres des activités " +
        "aussi. dryRun (défaut true) liste ce qui bougerait ; relance avec dryRun:false pour appliquer. Les dates des tâches " +
        "ne changent pas.",
    inputSchema: {
        type: "object",
        properties: {
            projectId: { type: "string", description: "omis = tous les projets actifs (+ activités)" },
            dryRun: { type: "boolean" },
            includeActivities: { type: "boolean", description: "actions propres des activités aussi (défaut true)" },
        },
    },
};
exports.MIGRATE_FOCUS_DATES_TOOL = MIGRATE_FOCUS_DATES_TOOL;
const UPDATE_ACTION_TOOL = {
    name: "update_action",
    description: "Modifie UNE action existante sans toucher au reste : action propre d'une activité (activityId + actionId, " +
        "ids via get_user_context) ou sous-action d'une tâche de projet (projectId + taskId + actionId, ids via get_project). " +
        "Champs modifiables : title, contexts (remplace tout ; [] = aucun), addContexts / removeContexts (ajuste sans " +
        "tout réécrire), estimatedMin (clearEstimate=true pour effacer), dueDate (échéance PROPRE de l'action, YYYY-MM-DD, " +
        "prime sur la date de la tâche ; clearDueDate=true ou '' pour revenir à la date de la tâche), focusDate (JOUR VISÉ, " +
        "YYYY-MM-DD : quand l'utilisateur veut l'action sous la main — la date par défaut ; clearFocusDate=true ou '' pour " +
        "retirer), linkedActivityId " +
        "(sous-action de projet ; '' pour délier), done (true coche aussi toutes les étapes de la checklist), delete=true " +
        "pour supprimer l'action, note (détail affiché au tap ; clearNote=true pour effacer). " +
        "Préférer cet outil à update_task pour retoucher une action (update_task remplace toutes les sous-actions). " +
        title_style_1.WRITING_RULES,
    inputSchema: {
        type: "object",
        required: ["actionId"],
        properties: {
            activityId: { type: "string", description: "Action propre d'une activité : id de l'activité" },
            projectId: { type: "string", description: "Sous-action de projet : id du projet" },
            taskId: { type: "string", description: "Sous-action de projet : id de la tâche" },
            actionId: { type: "string", description: "id de l'action" },
            title: { type: "string" },
            contexts: { type: "array", items: { type: "string" }, description: "Remplace tous les contextes ([] = aucun)" },
            addContexts: { type: "array", items: { type: "string" } },
            removeContexts: { type: "array", items: { type: "string" } },
            estimatedMin: { type: "integer", description: "Durée estimée en minutes" },
            clearEstimate: { type: "boolean", description: "Efface l'estimation" },
            dueDate: { type: "string", description: "Échéance propre de l'action (YYYY-MM-DD) ; '' pour effacer" },
            clearDueDate: { type: "boolean", description: "Efface l'échéance propre (la date de la tâche fait foi à nouveau)" },
            focusDate: { type: "string", description: "Jour visé (YYYY-MM-DD) : intention, jamais en retard, jamais un bloc ; '' pour retirer" },
            clearFocusDate: { type: "boolean", description: "Retire le jour visé" },
            note: { type: "string", description: "Détail de l'action (consignes, fichiers, contraintes) — affiché au tap, jamais dans la liste" },
            clearNote: { type: "boolean", description: "Efface le détail" },
            linkedActivityId: { type: "string", description: "Activité-temps liée (chrono ciblé) ; '' pour délier. Sous-actions de projet uniquement" },
            done: { type: "boolean" },
            delete: { type: "boolean", description: "Supprime l'action" },
        },
    },
};
exports.UPDATE_ACTION_TOOL = UPDATE_ACTION_TOOL;
const UPDATE_ACTIONS_TOOL = {
    name: "update_actions",
    description: "Lot de retouches d'actions en UN appel (B4 : ne compte qu'une fois dans le rate limit). updates[] = 1 à 50 " +
        "entrées avec les mêmes champs qu'update_action (activityId | projectId + taskId, actionId, title, contexts, " +
        "addContexts, removeContexts, estimatedMin, clearEstimate, dueDate, clearDueDate, linkedActivityId, done, delete). Les entrées sont " +
        "appliquées dans l'ordre ; une erreur n'arrête pas le lot. Idéal pour poser des estimations ou des contextes en série.",
    inputSchema: {
        type: "object",
        required: ["updates"],
        properties: {
            updates: {
                type: "array",
                minItems: 1,
                maxItems: 50,
                items: {
                    type: "object",
                    required: ["actionId"],
                    properties: {
                        activityId: { type: "string" },
                        projectId: { type: "string" },
                        taskId: { type: "string" },
                        actionId: { type: "string" },
                        title: { type: "string" },
                        contexts: { type: "array", items: { type: "string" } },
                        addContexts: { type: "array", items: { type: "string" } },
                        removeContexts: { type: "array", items: { type: "string" } },
                        estimatedMin: { type: "integer" },
                        note: { type: "string" },
                        clearNote: { type: "boolean" },
                        clearEstimate: { type: "boolean" },
                        dueDate: { type: "string" },
                        clearDueDate: { type: "boolean" },
                        focusDate: { type: "string" },
                        clearFocusDate: { type: "boolean" },
                        linkedActivityId: { type: "string" },
                        done: { type: "boolean" },
                        delete: { type: "boolean" },
                    },
                },
            },
        },
    },
};
exports.UPDATE_ACTIONS_TOOL = UPDATE_ACTIONS_TOOL;
const MANAGE_CONTEXTS_TOOL = {
    name: "manage_contexts",
    description: "Contextes GTD (@maison, @bureau, @ordinateur, @courses, @extérieur, @téléphone + personnalisés) : " +
        "action 'list' (défauts + personnalisés, avec le nombre d'actions ouvertes / faites qui portent chacun), " +
        "'add' (crée un contexte personnalisé ; le @ est ajouté si absent), " +
        "'rename' (renomme un contexte personnalisé ET le remplace sur toutes les actions des projets et des activités ; " +
        "renommer vers un contexte existant fusionne), " +
        "'delete' (retire un contexte personnalisé de la liste ; par défaut les actions qui le portaient le gardent comme " +
        "simple tag, detach=true le retire aussi des actions). Les six contextes par défaut ne se renomment ni ne se suppriment. " +
        "Le contexte du moment (« Je suis @… ») est un réglage local de l'app, hors de portée de cet outil.",
    inputSchema: {
        type: "object",
        properties: {
            action: { type: "string", enum: ["list", "add", "rename", "delete"], description: "Opération" },
            context: { type: "string", description: "Contexte visé (add / rename / delete), ex. @atelier ou atelier" },
            newContext: { type: "string", description: "Nouveau nom (rename)" },
            detach: { type: "boolean", description: "delete : retirer aussi le contexte des actions qui le portent (défaut false)" },
        },
        required: ["action"],
    },
};
exports.MANAGE_CONTEXTS_TOOL = MANAGE_CONTEXTS_TOOL;
const LINK_ACTION_TO_ACTIVITY_TOOL = {
    name: "link_action_to_activity",
    description: "Associe une sous-action d'une tâche Gantt à une activité-temps (pose linkedActivityId). " +
        "Le chrono lancé depuis cette action sera alors ciblé (le temps est loggué sur l'activité). " +
        "À PROPOSER quand une action n'est PAS déjà liée à une activité et qu'une activité-temps du même " +
        "domaine existe (vois activities + leur domainId via get_user_context). Ne ré-associe pas une action déjà liée.",
    inputSchema: {
        type: "object",
        required: ["projectId", "taskId", "actionId", "activityId"],
        properties: {
            projectId: { type: "string", description: "id du projet (list_projects)" },
            taskId: { type: "string", description: "id de la tâche (get_project)" },
            actionId: { type: "string", description: "id de la sous-action à lier (get_project)" },
            activityId: { type: "string", description: "id de l'activité-temps cible (get_user_context, même domaine de préférence)" },
        },
    },
};
exports.LINK_ACTION_TO_ACTIVITY_TOOL = LINK_ACTION_TO_ACTIVITY_TOOL;
const ADD_ACTIVITY_ACTION_TOOL = {
    name: "add_activity_action",
    description: "Crée une action PROPRE sur une activité-temps : une sous-action qui appartient directement à " +
        "l'activité (sans tâche/projet). Utile pour matérialiser une action récurrente ou ponctuelle liée " +
        "à une activité, puis la PROGRAMMER via schedule_day (activityId + actionId retourné). " +
        "N'utilise PAS cet outil pour une action qui relève d'un projet Gantt (utilise add_task/update_task). " + title_style_1.WRITING_RULES,
    inputSchema: {
        type: "object",
        required: ["activityId", "title"],
        properties: {
            activityId: { type: "string", description: "id de l'activité-temps propriétaire (get_user_context)" },
            title: { type: "string", description: "intitulé court et actionnable de l'action" },
            context: { type: "string", description: "contexte GTD optionnel, ex: '@maison', '@ordinateur'" },
            contexts: { type: "array", items: { type: "string" }, description: "multi-contextes GTD (le premier devient `context`)" },
            estimatedMin: { type: "integer", description: "Durée estimée en minutes (voir estimate_accuracy pour calibrer)" },
            dueDate: { type: "string", description: "Vraie échéance de l'action (YYYY-MM-DD, optionnel) — seulement s'il y a une date butoir" },
            focusDate: { type: "string", description: "Jour visé (YYYY-MM-DD, optionnel) : quand l'utilisateur veut la faire — la date par défaut" },
            note: { type: "string", description: "Détail de l'action (consignes, fichiers) — affiché au tap, jamais dans la liste" },
        },
    },
};
exports.ADD_ACTIVITY_ACTION_TOOL = ADD_ACTIVITY_ACTION_TOOL;
const LOG_ROUTINE_HIT_TOOL = {
    name: "log_routine_hit",
    description: "Incrémente (ou décrémente) d'une unité une routine (habit) pour aujourd'hui : ajoute ou " +
        "retire un HabitHit et ajuste la progression du jour. Utilisé notamment par le widget iOS " +
        "quand l'utilisateur coche/décoche une routine depuis l'écran d'accueil. " +
        "Récupère activityId via get_user_context.",
    inputSchema: {
        type: "object",
        required: ["activityId"],
        properties: {
            activityId: { type: "string", description: "id de l'activité routine (type habit)" },
            delta: { type: "number", description: "+1 (défaut) pour cocher, -1 pour décocher (retire un hit)" },
        },
    },
};
exports.LOG_ROUTINE_HIT_TOOL = LOG_ROUTINE_HIT_TOOL;
const LOG_MOOD_TOOL = {
    name: "log_mood",
    description: "Pointe l'ÉTAT de la personne (lot 2 badges) : élan AVANT de faire (1 Flemme · 2 Mou · 3 Moyen · " +
        "4 En forme · 5 Lancé, un par créneau matin / après-midi / soir du jour vécu, 3 par jour au plus), " +
        "effort APRÈS un bloc (0 Facile · 1 Juste · 2 Dur, blockId conseillé) ou humeur du jour (0 Bas · " +
        "1 Neutre · 2 Bon, le soir). Même donnée que les pointages faits dans l'app (collection mood_marks) ; " +
        "nourrit les cartes « Élan & discipline » et les badges Discipline (victoires sur la flemme). " +
        "À utiliser quand l'utilisateur DIT son état (« j'ai la flemme », « c'était dur ») — jamais deviné, " +
        "jamais demandé deux fois de suite. Un nouveau pointage sur le même créneau / bloc / jour remplace l'ancien.",
    inputSchema: {
        type: "object",
        required: ["kind", "value"],
        properties: {
            kind: { type: "string", enum: ["elan", "effort", "mood"], description: "elan (avant) · effort (après un bloc) · mood (humeur du jour)" },
            value: { type: "number", description: "elan 1–5 · effort 0–2 · mood 0–2" },
            moment: { type: "string", enum: ["matin", "aprem", "soir"], description: "élan seulement ; défaut = créneau de l'heure courante" },
            blockId: { type: "string", description: "effort : bloc du programme concerné (get_day_schedule) ; élan : bloc qui va commencer (facultatif)" },
            date: { type: "string", description: "YYYY-MM-DD du jour vécu ; défaut = aujourd'hui" },
        },
    },
};
exports.LOG_MOOD_TOOL = LOG_MOOD_TOOL;
const GET_RANK_PLAN_TOOL = {
    name: "get_rank_plan",
    description: "« Monter de rang » : le rang du moment (un rang = 4 h ACTIVES sur les 7 derniers jours), ce qu'il faut aujourd'hui pour le garder " +
        "ou gagner le suivant, et la stratégie jusqu'au dimanche visé — par jour : effort actif visé, le même jour la semaine passée, déjà " +
        "posé au programme, rang du soir. À appeler quand l'utilisateur parle de son rang, de l'effort de sa semaine, ou avant de l'aider à " +
        "remplir ses journées (ensuite schedule_day mode:\"fill\"). `goal` = simuler un autre rang SANS l'enregistrer. " +
        "Cite les rangs par leur numéro seulement : leurs noms se découvrent dans l'app.",
    inputSchema: {
        type: "object",
        properties: { goal: { type: "number", description: "Rang à simuler, 1 à 25 ; absent = la stratégie de l'utilisateur" } },
    },
};
exports.GET_RANK_PLAN_TOOL = GET_RANK_PLAN_TOOL;
const SET_RANK_GOAL_TOOL = {
    name: "set_rank_goal",
    description: "Enregistre la stratégie « Monter de rang » (la même que dans l'app) : rang visé le dimanche, et effort actif réglé pour certains " +
        "jours. Seulement quand l'utilisateur le demande ou l'accepte. Changer de rang remet les jours à parts égales. Ne pose AUCUN bloc : " +
        "pour le programme, schedule_day. Rend la stratégie mise à jour.",
    inputSchema: {
        type: "object",
        properties: {
            goal: { type: "number", description: "Rang visé, 1 à 25" },
            days: {
                type: "array",
                description: "Jours à régler à la main, d'aujourd'hui au dimanche visé",
                items: {
                    type: "object",
                    required: ["date", "minutes"],
                    properties: {
                        date: { type: "string", description: "YYYY-MM-DD" },
                        minutes: { type: ["number", "null"], description: "Minutes actives visées ce jour (0 à 1020) ; null = revenir à la part égale" },
                    },
                },
            },
            even: { type: "boolean", description: "true = effacer les jours réglés à la main, tout à parts égales" },
        },
    },
};
exports.SET_RANK_GOAL_TOOL = SET_RANK_GOAL_TOOL;
const SET_MODE_TOOL = {
    name: "set_mode",
    description: "Pose le MODE du jour (modes et coups, 2026-10) : low = Flemme · normal · high = En forme. Zéro double saisie : " +
        "c'est un pointage d'élan (mood_marks, kind elan, valeur 2 / 3 / 4) sur le créneau courant ; le mode courant = " +
        "dernier pointage d'élan de la journée vécue. Seulement quand l'utilisateur DIT son état (« j'ai la flemme », " +
        "« je suis en forme ») ; changeable autant de fois qu'il le veut. Effets : get_user_context.mode, règles de plan_day " +
        "(Flemme = blocs courts, rien de nouveau ; En forme = un bloc de deep work ≥ 90 min sur le rush en cours).",
    inputSchema: {
        type: "object",
        required: ["kind"],
        properties: {
            kind: { type: "string", enum: ["low", "normal", "high"], description: "low = Flemme · normal · high = En forme" },
        },
    },
};
exports.SET_MODE_TOOL = SET_MODE_TOOL;
const REST_DOMAIN_TOOL = {
    name: "rest_domain",
    description: "Met un domaine EN VEILLE jusqu'à une date incluse (modes et rushs, 2026-10 : pendant un rush, on cesse de " +
        "réclamer les autres domaines) ou lève la veille (clear). Un domaine en veille : ses minimums ne comptent plus " +
        "dans la semaine, ses actions sortent de la carte du moment, plan_day ne programme rien dessus ; les routines " +
        "« toute la journée » restent ; les séries de ses routines sont GELÉES (un jour en veille ne casse rien et ne compte pas, " +
        "historique data/meta.restPeriods). Jamais rétroactive. Jamais sans accord explicite de l'utilisateur. data/meta.restDomains {domainId: YYYY-MM-DD}.",
    inputSchema: {
        type: "object",
        required: ["domainId"],
        properties: {
            domainId: { type: "string", description: "id du domaine (get_user_context)" },
            until: { type: "string", description: "YYYY-MM-DD, dernier jour de veille inclus (≤ 30 j) ; requis sauf clear" },
            clear: { type: "boolean", description: "true = lever la veille" },
        },
    },
};
exports.REST_DOMAIN_TOOL = REST_DOMAIN_TOOL;
const LIST_BADGES_TOOL = {
    name: "list_badges",
    description: "Le deck de badges de l'utilisateur (calculé par l'app, instantané data/badges) : par famille, chaque badge " +
        "avec son id, ses paliers, son avancement (« 64 / 66 j »), sa date d'obtention, et les chasses en cours. " +
        "Un badge est un FAIT (série de routine, journées solides, actions faites, temps investi, élan…) : cite-le, " +
        "ne le commente pas. Sert à répondre « où j'en suis », à repérer un palier proche et à proposer une chasse (hunt_badge).",
    inputSchema: { type: "object", properties: {} },
};
exports.LIST_BADGES_TOOL = LIST_BADGES_TOOL;
const HUNT_BADGE_TOOL = {
    name: "hunt_badge",
    description: "Chasse aux badges : viser un palier d'un badge (action set) ou retirer une chasse (action remove). " +
        "Trois chasses au plus ; le palier visé doit rester à atteindre. Une chasse est une INTENTION de l'utilisateur : " +
        "propose-la quand un palier est proche ou qu'il le demande, n'en pose jamais sans son accord explicite. " +
        "L'app montre la chasse dans le deck (« En chasse ») et dans Aujourd'hui → Objectifs (« Badges visés », avec le " +
        "levier du jour). Ids via list_badges.",
    inputSchema: {
        type: "object",
        required: ["action", "badgeId"],
        properties: {
            action: { type: "string", enum: ["set", "remove"] },
            badgeId: { type: "string", description: "id du badge (list_badges)" },
            tier: { type: "number", description: "palier visé (1-based) ; défaut = le prochain" },
            targetDate: { type: "string", description: "YYYY-MM-DD, échéance facultative" },
        },
    },
};
exports.HUNT_BADGE_TOOL = HUNT_BADGE_TOOL;
const MARK_BLOCK_DONE_TOOL = {
    name: "mark_block_done",
    description: "Marque (ou démarque) un bloc du programme horaire du jour comme fait, sans toucher au reste " +
        "du programme. Préfère cet outil à schedule_day quand l'utilisateur valide un seul bloc. " +
        "Récupère blockId via get_day_schedule.",
    inputSchema: {
        type: "object",
        required: ["date", "blockId"],
        properties: {
            date: { type: "string", description: "jour du programme, format YYYY-MM-DD" },
            blockId: { type: "string", description: "id du bloc (get_day_schedule)" },
            done: { type: "boolean", description: "true (défaut) pour marquer fait, false pour démarquer" },
        },
    },
};
exports.MARK_BLOCK_DONE_TOOL = MARK_BLOCK_DONE_TOOL;
const UPDATE_BLOCK_TOOL = {
    name: "update_block",
    description: "Retouche UN bloc du programme horaire (titre, heure, durée, catégorie, liens projet / tâche / activité / action, cibles suivantes extraTargets) " +
        "sans toucher au reste du programme. Préfère cet outil à schedule_day pour renommer ou déplacer un seul bloc. " +
        "Récupère blockId via get_day_schedule. Pour marquer fait : mark_block_done ; un bloc passé NON fait qui bloque un créneau : " +
        "status \"skipped\" (+ skipReason) ou delete:true ; pour le déplacer en un appel : moveTo {date, startTime}. " +
        "Sauté / déplacé = hors de la vue du programme, tracé pour le check-in du soir.",
    inputSchema: {
        type: "object",
        required: ["date", "blockId"],
        properties: {
            date: { type: "string", description: "jour du programme, format YYYY-MM-DD" },
            blockId: { type: "string", description: "id du bloc (get_day_schedule)" },
            title: { type: "string" },
            startTime: { type: "string", description: "HH:mm" },
            durationMin: { type: "number" },
            category: { type: "string", enum: ["project", "routine", "personal", "break"] },
            status: { type: "string", enum: ["pending", "done", "skipped", "deleted"], description: "skipped = a sauté (libère le créneau, nourrit le check-in du soir) ; deleted = retiré" },
            skipReason: { type: "string", description: "pourquoi le bloc a sauté (avec status skipped)" },
            delete: { type: "boolean", description: "true = retirer le bloc (équivaut à status deleted)" },
            moveTo: {
                type: "object",
                description: "Déplacement ATOMIQUE : copie le bloc à cette date / heure (statut pending) et marque l'origine déplacée (hors de la vue, tracée). Refusé si le créneau de destination est occupé (le message nomme l'occupant). Un bloc 📅 agenda ne se déplace que dans l'agenda.",
                required: ["date", "startTime"],
                properties: {
                    date: { type: "string", description: "YYYY-MM-DD (peut être le même jour)" },
                    startTime: { type: "string", description: "HH:mm" },
                },
            },
            projectId: { type: "string", description: "cible principale ; chaîne vide = retirer le lien (si le bloc a des cibles suivantes, la première devient la principale)" },
            taskId: { type: "string", description: "chaîne vide = retirer le lien" },
            activityId: { type: "string", description: "chaîne vide = retirer le lien" },
            actionId: { type: "string", description: "chaîne vide = retirer le lien" },
            extraTargets: {
                type: "array",
                description: "Cibles SUIVANTES du bloc (5 au plus), après la principale projectId / taskId / actionId. REMPLACE toute la liste : pour en ajouter, retirer, modifier ou réordonner une, relis le bloc (get_day_schedule, « aussi projet:… ») et renvoie la liste complète voulue. [] = les retirer toutes. Absent = elles ne bougent pas.",
                items: {
                    type: "object",
                    properties: {
                        projectId: { type: "string", description: "id du projet" },
                        taskId: { type: "string", description: "id de la tâche ou séance (absent = tout le projet)" },
                        actionId: { type: "string", description: "action par laquelle commencer (facultatif, avec taskId)" },
                    },
                    required: ["projectId"],
                },
            },
        },
    },
};
exports.UPDATE_BLOCK_TOOL = UPDATE_BLOCK_TOOL;
const GENERATE_WEEKLY_REPORT_TOOL = {
    name: "generate_weekly_report",
    description: "(Ré)génère le rapport hebdo d'une semaine : agrégats 100 % déterministes (engagements, vital " +
        "par domaine — séances ET heures logguées —, motifs, hygiène) + narratif. Écrase le doc " +
        "weekly_reports/{lundi} existant. Utile pour recalculer un rapport après correction des " +
        "données ou du calcul. Max 3 générations/jour.",
    inputSchema: {
        type: "object",
        properties: {
            weekStart: {
                type: "string",
                description: "Lundi de la semaine, format YYYY-MM-DD (défaut : semaine courante). " +
                    "Une date en milieu de semaine est ramenée à son lundi.",
            },
        },
    },
};
exports.GENERATE_WEEKLY_REPORT_TOOL = GENERATE_WEEKLY_REPORT_TOOL;
// ── Liste de courses générale (data/meta.groceries, 2026-11-02) ─────────────
const GET_SHOPPING_LIST_TOOL = {
    name: "get_shopping_list",
    description: "Lit la liste de courses générale de l'utilisateur, rangée par endroit " +
        "(Supermarché, Bricolage…), avec le domaine de vie et le projet de chaque " +
        "ligne, et ce qui est déjà dans le panier. Les ingrédients du menu de la " +
        "semaine s'y ajoutent dans l'app et ne sont pas listés ici.",
    inputSchema: { type: "object", properties: {} },
};
exports.GET_SHOPPING_LIST_TOOL = GET_SHOPPING_LIST_TOOL;
const ADD_SHOPPING_ITEM_TOOL = {
    name: "add_shopping_item",
    description: "Ajoute un article à la liste de courses générale. Donne le domaine de vie " +
        "(par son nom, ex. « Intendance », « Santé ») pour que la dépense soit " +
        "rangée au bon domaine au passage en caisse ; sans domaine, celui retenu " +
        "pour ce mot s'applique. Un mot déjà sur la liste n'est pas doublé.",
    inputSchema: {
        type: "object",
        required: ["label"],
        properties: {
            label: { type: "string", description: "L'article (ex: 'lessive')" },
            qty: { type: "string", description: "Quantité optionnelle (ex: '×2', '500 g')" },
            domain: { type: "string", description: "Domaine de vie : nom (ou id) d'un domaine existant" },
            projectId: { type: "string", description: "Projet servi (optionnel, id via list_projects)" },
            store: { type: "string", description: "Où ça s'achète : Supermarché (défaut), Bricolage, Pharmacie, Marché…" },
            aisle: { type: "string", description: "Rayon (Épicerie, Frais, Fruits et légumes, Surgelés, Boissons, Ménager, Hygiène, Autre, ou un rayon ajouté) ; sinon retenu pour le mot ou deviné" },
        },
    },
};
exports.ADD_SHOPPING_ITEM_TOOL = ADD_SHOPPING_ITEM_TOOL;
const RECORD_RECEIPT_TOOL = {
    name: "record_receipt",
    description: "Enregistre un ticket de caisse que tu as LU (photo envoyée par l'utilisateur) : une dépense par domaine de " +
        "vie (et projet) dans Finances, enveloppe Courses, avec les vrais prix ; chaque article retient son prix exact " +
        "(coût des plats) ; les articles de la liste de courses couverts quittent la liste ; la journée compte comme " +
        "suivie. Workflow : 1) lis chaque ligne et son prix (en euros), donne à chaque ligne un domaine de vie (nom " +
        "d'un domaine existant : alimentation → Santé, ménage → Intendance…) et, si elle correspond à un article de la " +
        "liste (get_shopping_list), son libellé exact en listLabel ; donne aussi un nom simple (name : « Pâtes » pour « PATES " +
        "FARFALLE 500G ») et un rayon (aisle : Épicerie, Frais, Fruits et légumes, Surgelés, Boissons, Ménager, Hygiène, Autre " +
        "ou un rayon ajouté, voir manage_aisles) — à l'enregistrement chaque produit passe « j'en ai » dans les placards " +
        "(get_pantry) et la dépense garde son montant par rayon ; relève aussi le magasin, le lieu, l'heure et le numéro du " +
        "ticket (store, place, time, ref) : le ticket est conservé ligne par ligne dans Finances ; 2) appelle avec apply:false et MONTRE la " +
        "répartition ; 3) après accord, rappelle avec apply:true. Ne devine pas un prix illisible : demande-le.",
    inputSchema: {
        type: "object",
        required: ["lines"],
        properties: {
            lines: {
                type: "array",
                description: "Les lignes du ticket",
                items: {
                    type: "object",
                    required: ["label", "price"],
                    properties: {
                        label: { type: "string", description: "Libellé tel qu'imprimé (ou lisible)" },
                        price: { type: "number", description: "Prix payé pour la ligne, en euros (ex. 3.49)" },
                        domain: { type: "string", description: "Domaine de vie (nom ou id)" },
                        projectId: { type: "string", description: "Projet servi (optionnel)" },
                        listLabel: { type: "string", description: "Libellé exact de l'article de la liste de courses couvert (optionnel)" },
                        name: { type: "string", description: "Nom simple du produit pour les placards (ex. « Pâtes », « Lait »)" },
                        aisle: { type: "string", description: "Rayon du produit (ex. Épicerie, Frais, Ménager)" },
                        family: { type: "string", description: "Famille pour composer les repas, seulement si elle ne va pas de soi par le nom : proteines · feculents · fibres (légumes, fruits) · accompagnement (ail, oignon, sauce, épices, desserts) ; deux possibles : « feculents,proteines » (lentilles)" },
                    },
                },
            },
            total: { type: "number", description: "Total payé (euros) ; un écart avec la somme des lignes (remise) est réparti au prorata" },
            store: { type: "string", description: "Magasin (ex. Lidl)" },
            place: { type: "string", description: "Lieu imprimé sur le ticket (ex. « Rennes Cléunay »)" },
            ref: { type: "string", description: "Numéro du ticket imprimé (ex. 4521)" },
            time: { type: "string", description: "Heure imprimée HH:MM" },
            date: { type: "string", description: "Date du ticket YYYY-MM-DD (défaut : aujourd'hui)" },
            envelope: { type: "string", description: "Enveloppe Finances (défaut : Courses)" },
            apply: { type: "boolean", description: "false (défaut) = proposer la répartition sans rien écrire ; true = enregistrer" },
        },
    },
};
exports.RECORD_RECEIPT_TOOL = RECORD_RECEIPT_TOOL;
// ── Repas en 3 familles (data/meta.meals, 2026-11-04) ─────────────────────
const GET_MEAL_OPTIONS_TOOL = {
    name: "get_meal_options",
    description: "Pour composer un repas avec l'utilisateur (« qu'est-ce que je mange ce soir ? », « prévois mes repas jusqu'à " +
        "dimanche ») : ce qui est déjà prévu sur le créneau, ce qu'il a au placard rangé par famille (protéines · féculents · " +
        "fibres · accompagnements), ce qui est à finir, et ses derniers repas composés. Un repas = une brique par famille, " +
        "2 familles sur 3 suffisent. Ensuite : propose, puis plan_meals.",
    inputSchema: {
        type: "object",
        properties: {
            date: { type: "string", description: "YYYY-MM-DD (défaut : aujourd'hui)" },
            moment: { type: "string", description: "petit-dej · midi · soir (défaut : les trois)" },
        },
    },
};
exports.GET_MEAL_OPTIONS_TOOL = GET_MEAL_OPTIONS_TOOL;
const PLAN_MEALS_TOOL = {
    name: "plan_meals",
    description: "Pose des repas COMPOSÉS dans le menu de la semaine de l'app (créneaux petit-dej · midi · soir) : chaque repas = des " +
        "briques (« Côte de porc », « Riz », « Haricots verts »), au moins 2 familles sur 3 parmi protéines · féculents · " +
        "fibres ; les accompagnements (ail, oignon, sauce) peuvent s'ajouter. La famille de chaque brique est celle retenue " +
        "pour le mot, sinon devinée ; précise family seulement si elle ne va pas de soi. Workflow : get_meal_options, " +
        "propose, plan_meals apply:false (aperçu), puis apply:true après accord. clear:true vide un créneau.",
    inputSchema: {
        type: "object",
        required: ["meals"],
        properties: {
            meals: {
                type: "array",
                description: "Repas (21 au plus)",
                items: {
                    type: "object",
                    required: ["moment"],
                    properties: {
                        date: { type: "string", description: "YYYY-MM-DD (défaut : aujourd'hui)" },
                        moment: { type: "string", description: "petit-dej · midi · soir" },
                        components: {
                            type: "array",
                            description: "Briques : un libellé, ou {label, family}",
                            items: {
                                anyOf: [
                                    { type: "string" },
                                    {
                                        type: "object",
                                        required: ["label"],
                                        properties: {
                                            label: { type: "string" },
                                            family: { type: "string", description: "proteines · feculents · fibres · accompagnement (ou « feculents,proteines »)" },
                                        },
                                    },
                                ],
                            },
                        },
                        clear: { type: "boolean", description: "true = vider ce créneau" },
                    },
                },
            },
            apply: { type: "boolean", description: "false (défaut) = aperçu ; true = enregistrer" },
        },
    },
};
exports.PLAN_MEALS_TOOL = PLAN_MEALS_TOOL;
// ── Mes placards (data/meta.groceries.pantry, 2026-11-03) ──────────────────
const GET_PANTRY_TOOL = {
    name: "get_pantry",
    description: "Lit « Mes placards » : ce que l'utilisateur a chez lui, rangé par rayon, avec l'état de chaque produit (j'en ai · " +
        "bientôt fini · plus rien) et ce qui est habituel. À utiliser pour « qu'est-ce que j'ai pour cuisiner ce soir ? », " +
        "« il me reste du riz ? », ou avant de proposer un menu. Sans filtre, la réponse range aussi ce qu'on a par famille " +
        "(protéines · féculents · fibres · accompagnements) : un repas = 2 familles sur 3.",
    inputSchema: {
        type: "object",
        properties: {
            aisle: { type: "string", description: "Un seul rayon (ex. Épicerie)" },
            state: { type: "string", description: "have · low · out (filtre)" },
        },
    },
};
exports.GET_PANTRY_TOOL = GET_PANTRY_TOOL;
const UPDATE_PANTRY_TOOL = {
    name: "update_pantry",
    description: "Met à jour « Mes placards » quand l'utilisateur DIT ce qu'il a ou ce qui manque (« plus de lait », « il reste peu de " +
        "riz », « j'ai acheté des œufs ») : état, rayon, produit habituel (revient sur la liste dès qu'il n'y en a plus), ou " +
        "retrait. Un produit inconnu est créé. « Bientôt fini » et « Plus rien » sont proposés sur la liste de courses dans " +
        "l'app. Un ticket de caisse passe par record_receipt, pas par cet outil.",
    inputSchema: {
        type: "object",
        required: ["items"],
        properties: {
            items: {
                type: "array",
                description: "Produits (60 au plus)",
                items: {
                    type: "object",
                    required: ["label"],
                    properties: {
                        label: { type: "string", description: "Le produit (ex. « Lait »)" },
                        state: { type: "string", description: "have (j'en ai) · low (bientôt fini) · out (plus rien)" },
                        aisle: { type: "string", description: "Rayon (existant, voir manage_aisles)" },
                        staple: { type: "boolean", description: "Produit habituel" },
                        remove: { type: "boolean", description: "true = le retirer du placard" },
                        family: { type: "string", description: "Famille pour les repas : proteines · feculents · fibres · accompagnement, ou deux « feculents,proteines » ; \"\" = revenir à l'automatique" },
                    },
                },
            },
        },
    },
};
exports.UPDATE_PANTRY_TOOL = UPDATE_PANTRY_TOOL;
const MANAGE_AISLES_TOOL = {
    name: "manage_aisles",
    description: "Gère les rayons des courses et des placards (Épicerie, Frais, Fruits et légumes, Surgelés, Boissons, Ménager, " +
        "Hygiène, Autre par défaut) : list (avec le nombre de produits), add (nouveau rayon, placé avant « Autre »), rename " +
        "(partout : placards, liste, mots retenus ; un nom existant = fusion), delete (ses produits passent dans « Autre » ; " +
        "« Autre » ne se retire pas). N'ajoute, ne renomme ou ne retire un rayon que si l'utilisateur le demande.",
    inputSchema: {
        type: "object",
        properties: {
            action: { type: "string", enum: ["list", "add", "rename", "delete"], description: "Défaut : list" },
            aisle: { type: "string", description: "Le rayon visé (add : son nom)" },
            newName: { type: "string", description: "rename : le nouveau nom" },
        },
    },
};
exports.MANAGE_AISLES_TOOL = MANAGE_AISLES_TOOL;
// ── Dépenses (finances.expenses, 2026-11-03) ───────────────────────────────
const LIST_EXPENSES_TOOL = {
    name: "list_expenses",
    description: "Liste les dépenses notées dans Finances sur une période (défaut : le mois en cours jusqu'à aujourd'hui), les plus " +
        "récentes d'abord, chacune avec son id, son montant, sa note, son enveloppe, son domaine de vie, ses articles et son " +
        "ticket conservé s'il y en a un. Sert avant delete_expenses (doublon, erreur de saisie).",
    inputSchema: {
        type: "object",
        properties: {
            from: { type: "string", description: "YYYY-MM-DD (défaut : le 1er du mois de to)" },
            to: { type: "string", description: "YYYY-MM-DD (défaut : aujourd'hui)" },
        },
    },
};
exports.LIST_EXPENSES_TOOL = LIST_EXPENSES_TOOL;
const DELETE_EXPENSES_TOOL = {
    name: "delete_expenses",
    description: "Retire des dépenses de Finances, à la demande de l'utilisateur seulement (doublon, erreur). Par ids (list_expenses) " +
        "ou par ticket entier (receiptIds : le ticket conservé et toutes ses dépenses). Une dépense d'un ticket retirée seule " +
        "laisse le ticket ; wholeReceipt:true retire le ticket entier. apply:false (défaut) = montre ce qui partirait, " +
        "apply:true = retire. Retrait définitif : nomme bien ce qui part avant d'appliquer.",
    inputSchema: {
        type: "object",
        properties: {
            expenseIds: { type: "array", items: { type: "string" }, description: "Ids des dépenses (list_expenses)" },
            receiptIds: { type: "array", items: { type: "string" }, description: "Ids de tickets conservés à retirer entiers" },
            wholeReceipt: { type: "boolean", description: "Une dépense d'un ticket emporte tout le ticket" },
            apply: { type: "boolean", description: "false (défaut) = aperçu ; true = retirer" },
        },
    },
};
exports.DELETE_EXPENSES_TOOL = DELETE_EXPENSES_TOOL;
const UPDATE_RECEIPT_TOOL = {
    name: "update_receipt",
    description: "Corrige un ticket de caisse déjà enregistré (record_receipt), à la demande de l'utilisateur : magasin, lieu, heure, " +
        "référence, date. \"\" retire le champ (sauf la date). Les prix, articles, domaines et placards ne bougent pas ; les " +
        "dépenses du ticket suivent (note « Courses · magasin », date). receiptId = « ticket … » dans list_expenses.",
    inputSchema: {
        type: "object",
        properties: {
            receiptId: { type: "string", description: "Id du ticket (list_expenses)" },
            store: { type: "string", description: "Magasin (\"\" = retirer)" },
            place: { type: "string", description: "Lieu, ville (\"\" = retirer)" },
            time: { type: "string", description: "HH:MM (\"\" = retirer)" },
            ref: { type: "string", description: "N° du ticket (\"\" = retirer)" },
            date: { type: "string", description: "YYYY-MM-DD" },
        },
        required: ["receiptId"],
    },
};
exports.UPDATE_RECEIPT_TOOL = UPDATE_RECEIPT_TOOL;
const UPDATE_EXPENSE_TOOL = {
    name: "update_expense",
    description: "Corrige UNE dépense de Finances, à la demande de l'utilisateur : note (\"Courses · K-Market\"…), montant en euros, " +
        "enveloppe (nom), domaine de vie (nom ou id, \"\" = retirer), projet (id, \"\" = retirer), date. Le montant et la date " +
        "d'une part de ticket ne se changent pas ici (update_receipt pour la date ; retirer et réenregistrer le ticket pour les prix).",
    inputSchema: {
        type: "object",
        properties: {
            expenseId: { type: "string", description: "Id de la dépense (list_expenses)" },
            note: { type: "string" },
            amount: { type: "number", description: "Montant en euros (ex. 12.67)" },
            envelope: { type: "string", description: "Nom de l'enveloppe" },
            domain: { type: "string", description: "Domaine de vie (nom ou id ; \"\" = retirer)" },
            projectId: { type: "string", description: "\"\" = retirer" },
            date: { type: "string", description: "YYYY-MM-DD" },
        },
        required: ["expenseId"],
    },
};
exports.UPDATE_EXPENSE_TOOL = UPDATE_EXPENSE_TOOL;
const CHECK_SHOPPING_ITEM_TOOL = {
    name: "check_shopping_item",
    description: "Met un article de la liste de courses dans le panier (ou l'en sort avec " +
        "checked:false), par son libellé (insensible à la casse et aux accents). " +
        "En cas d'ambiguïté, l'outil liste les candidats au lieu de deviner. Le " +
        "passage en caisse (total du ticket réparti par domaine) se fait dans l'app.",
    inputSchema: {
        type: "object",
        required: ["label"],
        properties: {
            label: { type: "string", description: "Libellé (ou fragment) de l'article" },
            checked: {
                type: "boolean",
                description: "true = dans le panier (défaut), false = à prendre",
            },
        },
    },
};
exports.CHECK_SHOPPING_ITEM_TOOL = CHECK_SHOPPING_ITEM_TOOL;
exports.PLAN_DAY_TOOL = {
    name: "plan_day",
    description: "Agrège tout le contexte nécessaire pour planifier une journée : contexte utilisateur, " +
        "programme existant, et détail de tous les projets Gantt actifs avec leurs tâches. " +
        "Retourne le contexte consolidé + les instructions de workflow à suivre pour générer " +
        "le programme et le synchroniser dans Google Calendar.\n\n" +
        "Workflow attendu après cet appel :\n" +
        "1. Les rendez-vous Google Agenda sont DÉJÀ dans le programme (blocs 📅) : planifier autour, ne jamais les recréer\n" +
        "2. Générer les blocs horaires en tenant compte des tâches Gantt, routines et pauses\n" +
        "3. Appeler schedule_day(date, blocks[])\n" +
        "4. Seulement si syncToCalendar=true : créer les events dans Google Calendar (jamais les blocs 📅)",
    inputSchema: {
        type: "object",
        properties: {
            date: { type: "string", description: "YYYY-MM-DD (défaut: aujourd'hui)" },
            startHour: { type: "number", description: "Heure de début (défaut : journée active réglée dans l'app, sinon 7)" },
            endHour: { type: "number", description: "Heure de fin (défaut : journée active réglée dans l'app, sinon 20)" },
            syncToCalendar: { type: "boolean", description: "Écrire aussi les blocs dans Google Calendar via le connecteur (défaut: false — l'app synchronise déjà l'agenda)" },
        },
    },
};
exports.PLAN_WEEK_TOOL = {
    name: "plan_week",
    description: "Agrège le contexte complet pour planifier une semaine de 5 jours ouvrés : contexte utilisateur, " +
        "programmes existants pour chaque jour, et tous les projets Gantt actifs. " +
        "Retourne le contexte consolidé + les instructions pour répartir les tâches sur la semaine " +
        "et synchroniser dans Google Calendar.\n\n" +
        "Workflow attendu : générer 5 programmes via schedule_day(), un par jour, " +
        "en répartissant les tâches Gantt (deadline proche = priorité, max ~6h/jour).",
    inputSchema: {
        type: "object",
        properties: {
            startDate: { type: "string", description: "YYYY-MM-DD du lundi de début (défaut: lundi prochain, ou aujourd'hui si lundi)" },
            syncToCalendar: { type: "boolean", description: "Écrire aussi les blocs dans Google Calendar via le connecteur (défaut: false — l'app synchronise déjà l'agenda)" },
        },
    },
};
exports.SYNC_CALENDAR_TOOL = {
    name: "sync_calendar",
    description: "Lit le programme Productivitwo d'une journée et retourne les instructions exactes " +
        "pour synchroniser ce programme dans Google Calendar (sans regénérer le programme). " +
        "Utile quand le programme a été modifié manuellement dans l'app Flutter.\n\n" +
        "Workflow attendu :\n" +
        "1. Trouver le calendrier 'Productivitwo' via list_calendars()\n" +
        "2. Supprimer les events existants avec 'source: productivitwo' dans la description\n" +
        "3. Créer les events listés dans la réponse de cet outil (les rendez-vous importés de l'agenda, blocs 📅, n'y figurent pas)",
    inputSchema: {
        type: "object",
        properties: {
            date: { type: "string", description: "YYYY-MM-DD (défaut: aujourd'hui)" },
        },
    },
};
exports.GET_DAY_SCHEDULE_TOOL = {
    name: "get_day_schedule",
    description: "Retourne le programme horaire d'une journée (généré par Claude ou ORION). " +
        "Appelle cet outil avant schedule_day pour vérifier si un programme existe déjà.",
    inputSchema: {
        type: "object",
        required: ["date"],
        properties: {
            date: { type: "string", description: "YYYY-MM-DD" },
        },
    },
};
exports.SCHEDULE_DAY_TOOL = {
    name: "schedule_day",
    description: "Génère ou remplace le programme horaire d'une journée dans Productivitwo. " +
        "Chaque bloc est un créneau horaire avec une action concrète. Titre de bloc = verbe + objet " +
        "(≤ 8 mots, sans code ni parenthèse : « Corriger les contrôles », pas « ✍️ Corriger le contrôle " +
        "additions (coef. 2, sans ligue) + saisir les notes ») — le bloc est lié par taskId / actionId, " +
        "l'app affiche le reste. " + block_style_1.BLOCK_RULES + " " +
        "⚠️ Ne JAMAIS recréer un rendez-vous Google Agenda déjà présent comme bloc 📅 : il serait écarté. " +
        "⚠️ Pour la date du JOUR, ne JAMAIS créer de blocs à des heures déjà passées " +
        "(planifie à partir de l'heure actuelle) ; les blocs passés existants restent intacts. " +
        "Un bloc peut porter uniquement activityId (sans projet/tâche) → temps bloqué " +
        "sur une activité, chrono ciblé au lancement. " +
        "⚠️ Un bloc = UNE SEULE routine/activité avec SON activityId — ne JAMAIS " +
        "regrouper plusieurs routines dans un bloc (« Ménage + hygiène » interdit : " +
        "ça casse le chrono ciblé et le ✓ par routine). Deux routines = deux blocs. " +
        "Étapes recommandées : (1) get_user_context pour récupérer projets et routines actifs, " +
        "(2) get_day_schedule pour vérifier si un programme existe déjà, " +
        "(3) schedule_day pour créer ou remplacer le programme. " +
        "mode:'fill' = COMPLÉTER sans rien remplacer (programme existant gardé tel quel, " +
        "entrants posés uniquement dans les trous) — obligatoire pour la routine de " +
        "programmation automatique, avec generatedBy:'auto'.",
    inputSchema: {
        type: "object",
        required: ["date", "blocks"],
        properties: {
            date: { type: "string", description: "YYYY-MM-DD — date du programme" },
            mode: { type: "string", enum: ["replace", "fill"], description: "défaut 'replace' (remplace le programme, miroirs/preps/défis conservés). 'fill' : garde TOUT l'existant et n'ajoute que les blocs qui ne chevauchent aucun bloc occupé (fait/en attente)." },
            generatedBy: { type: "string", enum: ["claude", "auto"], description: "défaut 'claude'. 'auto' = écrit par la routine de programmation automatique (affiché dans l'app)." },
            blocks: {
                type: "array",
                description: "Liste des blocs horaires dans l'ordre chronologique",
                items: {
                    type: "object",
                    required: ["startTime", "durationMin", "title", "category"],
                    properties: {
                        startTime: { type: "string", description: "Heure de début HH:mm (ex: '09:30')" },
                        durationMin: { type: "integer", description: "Durée en minutes" },
                        title: { type: "string", description: "Intitulé court et actionnable (verbe d'action)" },
                        category: {
                            type: "string",
                            enum: ["project", "routine", "personal", "break"],
                            description: "project = tâche Gantt · routine = activité trackée · personal = perso/maison · break = pause",
                        },
                        projectId: { type: "string", description: "id du projet Gantt lié (si category=project, obtenu via list_projects)" },
                        taskId: { type: "string", description: "id de la tâche Gantt liée (obtenu via get_project)" },
                        activityId: { type: "string", description: "id de l'activité liée (si category=routine, ou activité-temps d'une action propre)" },
                        actionId: { type: "string", description: "id de l'action ciblée — action PROPRE d'une activité (avec son activityId) OU sous-action d'une tâche de projet (avec projectId+taskId). Le chrono lancé depuis ce bloc pointera sur cette action." },
                        extraTargets: {
                            type: "array",
                            description: "Cibles SUIVANTES du bloc quand il en porte plusieurs (5 au plus) : la principale reste projectId / taskId / actionId, celles-ci s'ajoutent dans l'ordre. À poser seulement quand l'utilisateur veut plusieurs tâches, séances ou projets dans UN même bloc ; le chrono de chacune compte pour le bloc. Un Deep work peut en porter (l'Offensive ne prend alors que ces cibles).",
                            items: {
                                type: "object",
                                properties: {
                                    projectId: { type: "string", description: "id du projet" },
                                    taskId: { type: "string", description: "id de la tâche ou séance (absent = tout le projet)" },
                                    actionId: { type: "string", description: "action par laquelle commencer (facultatif, avec taskId)" },
                                },
                                required: ["projectId"],
                            },
                        },
                        timeBlock: { type: "string", enum: ["deep", "small", "morning", "leisure", "buffer"], description: "Bloc de TEMPS, sans projectId / taskId / activityId / actionId : deep = Deep work (titre « Deep work »), small = Petites choses (« Petites choses »), morning = Miracle morning (« Miracle morning », category routine) : réserve le moment Miracle Morning pour CE jour-là, à l'heure du bloc ; pendant le bloc, le Sniper de l'app déroule les routines du moment (timeContext \"miracle\"), sinon celles du matin, dans l'ordre de l'utilisateur — à poser seulement quand l'utilisateur le demande, leisure = Détente (« Détente », category personal : du temps pour souffler, s'amuser, se reposer ; au lancement l'utilisateur choisit de quoi se détendre ; ce bloc ne compte ni pour la Journée parfaite ni pour Cap tenu — pose-le quand l'utilisateur demande du temps pour lui, jamais pour remplir un trou), buffer = Tampon (« Tampon »). L'utilisateur choisit quoi faire au lancement ; le bloc est fait dès que le chrono, toutes activités, couvre 60 % de son créneau. Un Deep work peut VISER un projet (projectId seul, sans taskId) ou une activité (activityId seul) : titre « Deep work · <nom> », l'Offensive part sur ce projet (ou les projets de cette activité) ; il reste un bloc de temps (tout chrono du créneau compte)." },
                        sessionTemplateId: { type: "string", description: "id d'un déroulé réutilisable (séance, via list_session_templates) — à poser AVEC l'activityId du déroulé : ▶ lance le chrono sur l'activité et ouvre le player d'étapes sur cette séance." },
                        kind: { type: "string", enum: ["normal", "prep"], description: "défaut 'normal'. 'prep' = mini-bloc de préparation la veille lié à un bloc du lendemain (préfère l'outil add_prep_block pour ajouter une prep sans remplacer le programme)." },
                        prepForDate: { type: "string", description: "si kind=prep : YYYY-MM-DD du bloc cible préparé (souvent J+1)" },
                        prepForBlockId: { type: "string", description: "si kind=prep : id du bloc cible dans le programme de prepForDate" },
                        skipReason: { type: "string", description: "pourquoi l'engagement a sauté (écrit par le check-in du soir — ne pas remplir à la planification)" },
                    },
                },
            },
        },
    },
};
exports.SAVE_DOMAIN_DEFINITION_TOOL = {
    name: "save_domain_definition",
    description: "Écrit la définition d'un domaine de vie (intention, minimum vital, modalités, artefacts voulus) " +
        "sur la collection domains EXISTANTE — appelé par la session de définition à CHAQUE élément validé " +
        "par l'utilisateur (jamais en bloc à la fin : la fiche doit refléter l'état réel, « reprendre plus " +
        "tard » doit être gratuit). L'intention est LES MOTS DE L'UTILISATEUR, jamais reformulée. " +
        "vitalMinimum : uniquement du mesurable (metric/target/period) — omettre les vœux invérifiables. " +
        "Upsert : domainId si connu, sinon match par nom (insensible à la casse), sinon création en draft. " +
        "finalize:true à la fin de session → definitionStatus:'active' + definedAt.",
    inputSchema: {
        type: "object",
        required: ["name"],
        properties: {
            domainId: { type: "string", description: "id du domaine si connu (sinon match par nom / création)" },
            name: { type: "string", description: "nom du domaine, ex: 'Santé'" },
            intention: { type: "string", description: "l'intention, une phrase, dans les mots exacts de l'utilisateur" },
            vitalMinimum: {
                type: "array",
                description: "le plancher non négociable, traduit en métriques mesurables",
                items: {
                    type: "object",
                    required: ["label"],
                    properties: {
                        label: { type: "string", description: "ex: '2 séances / sem'" },
                        metric: { type: "string", description: "sessions_week | sessions_day | hours_week | hours_day | minutes_week | minutes_day — omettre si non mesurable (sessions* = nb de séances ≥ 10 min ; hours*/minutes* = temps réel loggué sur les activités du domaine)" },
                        target: { type: "number" },
                        period: { type: "string", enum: ["week", "day"] },
                    },
                },
            },
            modalities: {
                type: "array", items: { type: "string" },
                description: "créneaux/fréquences concrets — ce que la renégociation fera évoluer, ex: 'séances le matin 7h15 (prep la veille)'",
            },
            wantedArtifacts: {
                type: "array", items: { type: "string" },
                description: "artefacts à générer ensuite, ex: 'Plan de reprise — 6 semaines'",
            },
            tracking: {
                type: "string", enum: ["timed", "declared"],
                description: "suivi du vital : 'timed' (défaut — sessions/blocs mesurés) ou 'declared' (vie privée : pas de chrono, pas de blocs, pas de score — le vital est demandé en 1-2 questions binaires au rapport hebdo, c'est tout)",
            },
            protectedSlots: {
                type: "array", items: { type: "string" },
                description: "territoire défendu — créneaux où la proposition ne pose JAMAIS rien, quel que soit le retard ailleurs. Codes '{mon|tue|wed|thu|fri|sat|sun}_{morning|afternoon|evening|day}', ex: ['fri_evening','sat_evening','sun_day']",
            },
            finalize: { type: "boolean", description: "true en fin de session → domaine actif + definedAt" },
        },
    },
};
exports.LIST_OBJECTIVES_TOOL = {
    name: "list_objectives",
    description: "Liste les objectifs stratégiques ACTIFS avec leur progression hebdomadaire : pour chaque objectif, " +
        "le résultat visé (kpiTarget), l'horizon, et l'avancement de chaque engagement opérationnel " +
        "(minutes loggées vs engagement temps hebdo, hits vs cible de routine, onTrack). " +
        "Appelle-le au début d'une session de définition/révision d'objectifs, ou quand l'utilisateur " +
        "demande « où j'en suis sur mes objectifs ». Chaque objectif porte aussi sa TRAJECTOIRE : " +
        "trajectory.means (minutes engagées cumulées depuis le début vs attendues à ce jour, totalMin sur l'horizon) " +
        "et trajectory.result (dernier relevé de la métrique vs valeur attendue aujourd'hui sur la droite " +
        "startValue → targetValue, delta signé, status ahead/onTrack/behind) ; readingDue = un relevé est attendu. " +
        "Les RUSHS (dits « rush » à l'utilisateur, ex-« coups » : objectifs tactiques, horizon tactical, 3–10 j) sont listés à part dans `coups` (nom de champ historique).",
    inputSchema: { type: "object", properties: {} },
};
exports.LOG_OBJECTIVE_READING_TOOL = {
    name: "log_objective_reading",
    description: "Note un RELEVÉ de la métrique chiffrée d'un objectif (un point de la courbe réelle : « 42 clients au 19/10 »). " +
        "Exige que l'objectif ait une metric (save_objective). Un seul relevé par jour (le dernier remplace). " +
        "Retourne la valeur attendue aujourd'hui et l'écart. À proposer quand list_objectives / weekly_review / " +
        "plan_week signalent readingDue, ou dès que l'utilisateur cite un chiffre de résultat.",
    inputSchema: {
        type: "object",
        required: ["objectiveId", "value"],
        properties: {
            objectiveId: { type: "string", description: "id de l'objectif (list_objectives)" },
            value: { type: "number", description: "valeur mesurée, dans l'unité de la métrique" },
            date: { type: "string", description: "YYYY-MM-DD du relevé (défaut : aujourd'hui ; jamais dans le futur)" },
            note: { type: "string", description: "contexte court, ex: 'après le webinaire'" },
        },
    },
};
exports.SAVE_OBJECTIVE_TOOL = {
    name: "save_objective",
    description: "Crée ou met à jour un objectif stratégique (SMART) relié à ses moyens opérationnels. " +
        "Appelé par la session de définition à CHAQUE élément validé par l'utilisateur (jamais en bloc à la fin). " +
        "Un objectif complet exige : un titre SPÉCIFIQUE dans les mots de l'utilisateur, un kpiTarget MESURABLE " +
        "(chiffre + unité, ex: '100 clients payants · MRR 500€'), une échéance (endDate ou horizonLabel), " +
        "et AU MOINS un moyen opérationnel : timeCommitment (engagement de minutes/semaine sur une activité-temps " +
        "existante — ids via get_user_context) et/ou routineCommitment (routine dont la cible vit déjà sur " +
        "habitFreq/habitTarget) et/ou projectIds (projets Gantt). weeklyMin RÉALISTE : sous-engager au début, " +
        "la révision est gratuite. Upsert : objectiveId si connu, sinon match par titre (insensible à la casse), " +
        "sinon création. status:'archived' = suppression (soft) — jamais de suppression physique.",
    inputSchema: {
        type: "object",
        required: ["title"],
        properties: {
            objectiveId: { type: "string", description: "id de l'objectif si connu (sinon match par titre / création)" },
            title: { type: "string", description: "résultat visé, spécifique, dans les mots de l'utilisateur" },
            description: { type: "string", description: "pourquoi cet objectif compte (motivation, contexte)" },
            domainId: { type: "string", description: "domaine de vie rattaché (ids via get_user_context)" },
            kpiTarget: { type: "string", description: "indicateur MESURABLE du succès, ex: '100 payants · MRR 500€'" },
            horizonLabel: { type: "string", description: "horizon lisible, ex: '3 mois', 'Q2 2026'" },
            startDate: { type: "string", description: "YYYY-MM-DD — début de l'objectif" },
            endDate: { type: "string", description: "YYYY-MM-DD — échéance" },
            status: { type: "string", enum: ["active", "done", "archived"], description: "archived = suppression soft ; done = objectif atteint" },
            metric: {
                type: "object",
                description: "version CHIFFRÉE de kpiTarget pour suivre la trajectoire : startValue au début (startDate), targetValue à l'échéance (endDate). Propose-la dès que le KPI est un nombre (clients, €, kg, pages…). null = retirer",
                properties: {
                    label: { type: "string", description: "ce qu'on mesure, ex: 'Clients payants', 'MRR'" },
                    unit: { type: "string", description: "unité courte, ex: 'clients', '€', 'kg'" },
                    startValue: { type: "number", description: "valeur au début de l'objectif (défaut 0)" },
                    targetValue: { type: "number", description: "valeur visée à l'échéance (peut être < startValue : on fait baisser)" },
                },
                required: ["label", "targetValue"],
            },
            checkInEvery: { type: "integer", description: "jours entre deux relevés attendus (défaut 7 ; 1..90)" },
            horizon: { type: "string", enum: ["strategic", "tactical"], description: "tactical = un RUSH (dire « rush », jamais « coup ») : 3 à 10 jours, UNE cible (metric ou timeCommitments), endDate obligatoire ; même fiche et même graphe qu'un objectif, listé à part (coups). Défaut strategic" },
            projectIds: { type: "array", items: { type: "string" }, description: "projets Gantt rattachés (arrayUnion — n'enlève jamais)" },
            timeCommitments: {
                type: "array",
                description: "engagements de temps hebdo sur des activités type 'time' — REMPLACE la liste existante si fourni",
                items: {
                    type: "object",
                    required: ["activityId", "weeklyMin"],
                    properties: {
                        activityId: { type: "string", description: "id d'une activité-temps existante" },
                        weeklyMin: { type: "integer", description: "minutes par semaine (1..3000) — réaliste, révisable" },
                    },
                },
            },
            routineCommitments: {
                type: "array",
                description: "routines suivies par cet objectif (leur cible reste habitFreq/habitTarget) — REMPLACE la liste existante si fourni",
                items: {
                    type: "object",
                    required: ["activityId"],
                    properties: {
                        activityId: { type: "string", description: "id d'une routine (activité type 'habit') existante" },
                    },
                },
            },
        },
    },
};
exports.ADD_PREP_BLOCK_TOOL = {
    name: "add_prep_block",
    description: "Ajoute UN bloc de préparation la veille (kind:'prep') au programme d'une journée SANS remplacer " +
        "le reste (contrairement à schedule_day). Sert à armer un bloc matinal du lendemain qui exige du " +
        "matériel ou de la logistique (sport, déplacement, cuisine) : le user coche la prep le soir en un " +
        "tap, et le lendemain matin le système peut affirmer un fait tracké (« affaires prêtes depuis hier »). " +
        "Idempotent : si un bloc prep non supprimé pointant déjà vers (prepForDate, prepForBlockId) existe, " +
        "il n'est pas dupliqué. Crée le doc du jour au besoin.",
    inputSchema: {
        type: "object",
        required: ["date", "startTime", "title", "prepForDate", "prepForBlockId"],
        properties: {
            date: { type: "string", description: "YYYY-MM-DD — jour où placer le bloc de prep (souvent la veille du bloc cible)" },
            startTime: { type: "string", description: "Heure de début HH:mm (défaut recommandé : 21:45)" },
            durationMin: { type: "integer", description: "Durée en minutes (défaut : 5)" },
            title: { type: "string", description: "Intitulé, ex: 'Préparer les affaires de sport'" },
            prepForDate: { type: "string", description: "YYYY-MM-DD du bloc cible préparé (souvent J+1)" },
            prepForBlockId: { type: "string", description: "id du bloc cible dans le programme de prepForDate (via get_day_schedule)" },
        },
    },
};
exports.ADD_EVENT_TOOL = {
    name: "add_event",
    description: "Pose un ÉVÉNEMENT daté dans le programme du jour concerné (« J'accompagne maman le 12 à son RDV " +
        "à 14h ») SANS remplacer le reste. ⚠️ La durée est un fait utilisateur : si durationMin manque, " +
        "l'outil refuse — demande « Combien de temps estimes-tu ? » PUIS rappelle l'outil. La réponse " +
        "inclut les instructions Google Calendar (connecteur GCal) si syncToCalendar n'est pas false. " +
        "Idempotent : même titre à la même heure le même jour → rien ajouté. Crée le doc du jour au besoin.",
    inputSchema: {
        type: "object",
        required: ["date", "startTime", "title"],
        properties: {
            date: { type: "string", description: "YYYY-MM-DD — jour de l'événement" },
            startTime: { type: "string", description: "Heure de début HH:mm" },
            title: { type: "string", description: "Intitulé, ex: 'Accompagner maman — RDV médecin'" },
            durationMin: { type: "integer", description: "Durée estimée en minutes — TOUJOURS demandée à l'utilisateur, jamais inventée" },
            syncToCalendar: { type: "boolean", description: "false = pas d'instructions Google Calendar (défaut : true)" },
        },
    },
};
// ── Déroulés réutilisables (session_templates) ────────────────────────────────
const SESSION_STEPS_SCHEMA = {
    type: "array",
    description: "Étapes dans l'ordre d'exécution de la séance",
    items: {
        type: "object",
        required: ["title"],
        properties: {
            title: { type: "string", description: "Intitulé de l'étape" },
            routineId: {
                type: "string",
                description: "id d'une routine existante (via get_user_context) → étape-routine : son compteur, son palier et son streak restent chez elle",
            },
            checklist: {
                type: "array",
                items: { type: "string" },
                description: "sous-items d'une étape simple (ex: 'ranger le matos' → ['vider le bac', 'nettoyer la lame'])",
            },
        },
    },
};
exports.LIST_SESSION_TEMPLATES_TOOL = {
    name: "list_session_templates",
    description: "Liste les déroulés réutilisables (séances) : la playlist ordonnée d'étapes d'une séance sur une activité-temps. " +
        "Utilise leurs ids pour update_session_template, ou pose un bloc schedule_day avec sessionTemplateId + activityId → ▶ = chrono + player d'étapes.",
    inputSchema: { type: "object", properties: {} },
};
exports.CREATE_SESSION_TEMPLATE_TOOL = {
    name: "create_session_template",
    description: "Crée un déroulé réutilisable (séance) sur une activité-temps : le chrono trace le temps sur l'activité pendant que le player de Maintenant égrène les étapes. " +
        "Étape simple = titre (+ checklist optionnelle) ; étape-routine = routineId (compteur − / +, palier, streak). " +
        "Idéal pour construire des programmes d'entraînement (Séance A / Séance B…) ou des procédures (Couper les herbes : préparer → couper → souffler → ranger).",
    inputSchema: {
        type: "object",
        required: ["activityId", "title", "steps"],
        properties: {
            activityId: { type: "string", description: "id de l'activité-temps propriétaire du chrono (via get_user_context)" },
            title: { type: "string", description: "Nom de la séance (ex: 'Séance A — haut du corps')" },
            steps: SESSION_STEPS_SCHEMA,
        },
    },
};
exports.UPDATE_SESSION_TEMPLATE_TOOL = {
    name: "update_session_template",
    description: "Modifie un déroulé existant : titre, remplacement COMPLET des étapes, ou archivage (soft-delete). id via list_session_templates.",
    inputSchema: {
        type: "object",
        required: ["templateId"],
        properties: {
            templateId: { type: "string" },
            title: { type: "string" },
            steps: SESSION_STEPS_SCHEMA,
            archived: { type: "boolean", description: "true = archiver la séance" },
        },
    },
};
//# sourceMappingURL=tools.js.map
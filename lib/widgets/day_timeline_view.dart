import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:productivitwo_v1/widgets/activity_picker.dart';
import 'package:productivitwo_v1/utils/lived_day.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/challenge_reminders.dart';
import 'package:productivitwo_v1/utils/domain_colors.dart';
import 'package:productivitwo_v1/utils/routine_match.dart';
import 'package:productivitwo_v1/utils/schedule_suggest.dart';
import 'package:productivitwo_v1/widgets/gcal_settings_sheet.dart';
import 'package:productivitwo_v1/widgets/plan_day_screen.dart';
import 'package:productivitwo_v1/widgets/renegotiate_sheet.dart';

// ─── TIMELINE 24 H ÉDITABLE (façon Calendar) ─────────────────────────────────
//
// Le programme du jour comme un agenda : journée complète 00-24 h, trait rouge
// « maintenant », blocs positionnés à leur heure. Gestes :
//   · appui long dans le VIDE  → ajouter un bloc à ce créneau (snap 15 min) ;
//   · tap ou appui long sur un BLOC → mode édition : poignées haut/bas pour la
//     durée, glisser le corps pour déplacer l'heure (snap 15 min), barre
//     d'actions (heure · ✓ · ▶ · fiche · renégocier · 🗑) ;
//   · tap ailleurs → désélection. Heure/durée = LIBRES (jamais un report).
// Les MIROIRS Google Agenda s'éditent ici aussi (WYSIWYG bidirectionnel, en
// test) : chaque modif est poussée sur le vrai rendez-vous via gcalApi
// updateEvent ; la suppression demande « partout ou masquer ici ? ». Les blocs
// faits sont grisés. Les écritures des blocs Productivitwo passent par les
// chemins existants → la sync agenda suit via le trigger. La proposition
// (« ✨ Étoffer ») reste le moteur pour remplir une journée creuse.

class DayTimelineView extends StatefulWidget {
  final String date; // YYYY-MM-DD
  final AppLogic logic;
  final void Function(ScheduleBlock block)? onLaunch;
  final void Function(ScheduleBlock block)? onOpenSource;
  // Onglet réellement affiché ? L'IndexedStack construit la vue dès le
  // lancement : sans ce flag, l'auto-scroll « maintenant » (one-shot) se
  // consumait hors écran et l'ouverture de l'onglet n'y arrivait plus jamais.
  final bool visible;
  /// Planifier une journée : un simple toucher dans le vide pose un bloc à cette heure (minute au quart d'heure ;
  /// `writeTitle` ouvre la saisie habituelle, titre ou tâche). Null = l'appui long seulement.
  final void Function(int minute, Future<void> Function() writeTitle)? onEmptyTap;

  const DayTimelineView({
    super.key,
    required this.date,
    required this.logic,
    this.onLaunch,
    this.onOpenSource,
    this.visible = true,
    this.onEmptyTap,
  });

  @override
  State<DayTimelineView> createState() => _DayTimelineViewState();
}

class _DayTimelineViewState extends State<DayTimelineView> {
  // 1 h = 100 px : plus de profondeur = plus de précision d'affichage (un bloc
  // de 10 min reste distinct du suivant), quitte à scroller davantage.
  static const double _hourH = 100;
  static const double _leftGutter = 46; // colonne des heures
  // Hauteur plancher d'un bloc (lisibilité du titre). Le layout en tient
  // compte : deux blocs proches dans le temps mais dont les RENDUS se
  // chevaucheraient passent en colonnes au lieu de se repeindre l'un l'autre.
  static const double _minBlockH = 24;
  static const int _snapMin = 15;
  static const _red = Color(0xFFE53935);

  final _sync = FirestoreSync();
  DailySchedule? _schedule;
  StreamSubscription<DailySchedule?>? _sub;
  Timer? _nowTick;
  final _nowKey = GlobalKey();
  bool _scrolledToNow = false;

  String? _selectedId;
  // Pendant un drag : valeurs LOCALES (affichage fluide), écrites au relâcher.
  int? _dragStartMin;
  int? _dragDurationMin;
  double _dragAccum = 0;
  // Séances réutilisables — proposées par le picker d'ajout (« Séance · X »).
  List<SessionTemplate> _templates = const [];

  /// Journée vécue (voir `AppLogic.livedToday`).
  bool get _isToday => widget.logic.isLivedToday(widget.date);

  @override
  void initState() {
    super.initState();
    _sub = _sync.streamDailySchedule(widget.date).listen((s) {
      if (mounted) {
        setState(() => _schedule = s);
        if (_isToday) widget.logic.todayBlocks = s?.blocks ?? [];
      }
    });
    // Un chrono lancé / arrêté redessine aussitôt le bloc en cours (bug user
    // 2026-11-02 : dans la feuille Programme, rien ne bougeait avant la minute).
    widget.logic.addListener(_onLogic);
    if (_isToday) {
      _nowTick = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
    _sync.fetchSessionTemplates().then((t) {
      if (mounted) setState(() => _templates = t);
    });
  }

  void _onLogic() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.logic.removeListener(_onLogic);
    _nowTick?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  int _toMin(String hm) =>
      (int.tryParse(hm.substring(0, 2)) ?? 0) * 60 +
      (int.tryParse(hm.substring(3, 5)) ?? 0);

  String _toHm(int min) {
    final m = min.clamp(0, 24 * 60 - 1);
    return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  }

  int _snap(int min) =>
      ((min / _snapMin).round() * _snapMin).clamp(0, 24 * 60 - _snapMin);

  Color _categoryColor(String category, ColorScheme cs) => switch (category) {
        'project' => cs.primary,
        'routine' => Colors.teal,
        'break' => Colors.orange,
        _ => cs.tertiary,
      };

  // WYSIWYG bidirectionnel (test) : les MIROIRS Google Agenda s'éditent ici
  // aussi — chaque modif est poussée sur le vrai événement (_pushMirror).
  bool _editable(ScheduleBlock b) => b.status != 'done' && !b.isPrep;

  /// Pousse l'état courant d'un miroir modifié vers son événement Google.
  /// L'app fait foi : en cas d'échec réseau, le bloc reste marqué (`gcalDirty`)
  /// et la prochaine synchro pousse vers l'agenda (app → agenda).
  Future<void> _pushMirror(ScheduleBlock b, {String? title}) async {
    if (b.gcalEventId == null) return;
    final ok = await gcalUpdateEvent(
      _sync,
      eventId: b.gcalEventId!,
      date: widget.date,
      startTime: b.startTime,
      durationMin: b.durationMin,
      title: title,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showClosingSnackBar(const SnackBar(
          content: Text(
              'Modifié ici — Google Agenda suivra à la prochaine synchro.')));
    }
  }

  ScheduleBlock? get _selected {
    if (_selectedId == null) return null;
    for (final b in _schedule?.blocks ?? const <ScheduleBlock>[]) {
      if (b.id == _selectedId) return b;
    }
    return null;
  }

  /// Heure/durée AFFICHÉES : celles du drag en cours pour le bloc sélectionné.
  int _startOf(ScheduleBlock b) => b.id == _selectedId && _dragStartMin != null
      ? _dragStartMin!
      : _toMin(b.startTime);

  int _durOf(ScheduleBlock b) =>
      b.id == _selectedId && _dragDurationMin != null
          ? _dragDurationMin!
          : b.durationMin;

  /// Accumulateur de drag → nombre de pas de 15 min consommés.
  int _dragSteps(double dy) {
    _dragAccum += dy;
    final deltaMin = _dragAccum / _hourH * 60;
    if (deltaMin.abs() < _snapMin) return 0;
    final steps = (deltaMin / _snapMin).truncate();
    _dragAccum -= steps * _snapMin / 60 * _hourH;
    return steps;
  }

  // ── Écritures (déplacement/durée = LIBRES, jamais un report) ────────────────

  Future<void> _commitDrag(ScheduleBlock b) async {
    final st = _dragStartMin;
    final dur = _dragDurationMin;
    _dragStartMin = null;
    _dragDurationMin = null;
    _dragAccum = 0;
    final newStart = st != null ? _toHm(st) : null;
    if ((newStart == null || newStart == b.startTime) &&
        (dur == null || dur == b.durationMin)) {
      setState(() {});
      return;
    }
    // Optimiste — le stream confirme.
    final oldStart = b.startTime;
    if (newStart != null) b.startTime = newStart;
    if (dur != null) b.durationMin = dur;
    setState(() {});
    try {
      await _sync.updateScheduleBlockTime(widget.date, b.id,
          startTime: newStart, durationMin: dur);
      // Bloc-défi : l'alarme et les rappels suivent la nouvelle heure/durée.
      await rescheduleChallengeNotifications(
          block: b,
          date: widget.date,
          oldStartTime: oldStart,
          alarmSoundKey: widget.logic.state.alarmSound);
      // Miroir agenda : le vrai rendez-vous suit (WYSIWYG).
      await _pushMirror(b);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showClosingSnackBar(const SnackBar(
            content: Text('Échec réseau — le bloc reprendra sa place.')));
      }
    }
  }

  Future<void> _toggleDone(ScheduleBlock b) async {
    final to = b.status == 'done' ? 'pending' : 'done';
    b.status = to;
    b.noAutoWin = to == 'pending';
    setState(() => _selectedId = null);
    await _sync.updateBlockStatus(widget.date, b.id, to, manual: true);
    // Défi coché → plus rien à rappeler.
    if (to == 'done') await cancelChallengeNotifications(b);
  }

  Future<void> _deleteSelected(ScheduleBlock b) async {
    // Miroir agenda : supprimer un VRAI rendez-vous mérite un choix explicite
    // — partout (WYSIWYG) ou juste masqué ici (l'agenda le garde).
    if (b.gcalEventId != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('« ${b.title} »'),
          content: const Text(
              'Ce bloc vient de Google Agenda. Supprimer aussi le rendez-vous, '
              'ou seulement le masquer ici ?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Annuler')),
            TextButton(
                onPressed: () => Navigator.pop(d, 'hide'),
                child: const Text('Masquer ici')),
            FilledButton(
                onPressed: () => Navigator.pop(d, 'both'),
                child: const Text('Supprimer partout')),
          ],
        ),
      );
      if (choice == null) return;
      setState(() => _selectedId = null);
      await _sync.updateBlockStatus(widget.date, b.id, 'deleted');
      if (choice == 'both') {
        final ok = await gcalDeleteEvent(_sync, b.gcalEventId!);
        if (mounted) {
          ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
              content: Text(ok
                  ? '« ${b.title} » supprimé — ici et dans Google Agenda.'
                  : 'Masqué ici — la suppression dans l\'agenda a échoué.')));
        }
      }
      return;
    }
    setState(() => _selectedId = null);
    await _sync.updateBlockStatus(widget.date, b.id, 'deleted');
    await cancelChallengeNotifications(b);
    if (mounted) {
      ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
        content: Text('« ${b.title} » retiré du programme.'),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  Future<void> _rename(ScheduleBlock b) async {
    final ctrl = TextEditingController(text: b.title);
    ctrl.selection =
        TextSelection(baseOffset: 0, extentOffset: b.title.length);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Renommer le bloc'),
        content: TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => Navigator.pop(d, ctrl.text.trim())),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(d, ctrl.text.trim()),
              child: const Text('OK')),
        ],
      ),
    );
    if (v == null || v.isEmpty) return;
    b.title = v;
    setState(() {});
    await _sync.updateBlockTitle(widget.date, b.id, v);
    // Miroir agenda : le titre du vrai rendez-vous suit (WYSIWYG).
    await _pushMirror(b, title: v);
  }

  // ── Édition précise heure + durée (tap sur « HH:mm · X min ») ────────────────
  //
  // Les poignées snappent à 15 min — impossible d'obtenir 20 ou 25 min au
  // doigt. Le label de la barre d'actions ouvre l'édition EXACTE : heure
  // libre (time picker) + durée fine (chips + pas de 5 min).
  Future<void> _editTime(ScheduleBlock b) async {
    var startMin = _startOf(b);
    var dur = _durOf(b);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        final cs = Theme.of(ctx).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Heure et durée — ${b.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Row(children: [
                Text('Début',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(.7))),
                const Spacer(),
                FilledButton.tonal(
                  onPressed: () async {
                    final t = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay(
                            hour: startMin ~/ 60, minute: startMin % 60));
                    if (t != null) {
                      setSheet(() => startMin = t.hour * 60 + t.minute);
                    }
                  },
                  child: Text(_toHm(startMin),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Text('Durée',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(.7))),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: dur > 5
                      ? () => setSheet(() => dur = dur - 5)
                      : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 68,
                  child: Text('$dur min',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setSheet(() => dur = dur + 5),
                  icon: const Icon(Icons.add_rounded),
                ),
              ]),
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in const [5, 10, 15, 20, 25, 30, 45, 60, 90])
                  ChoiceChip(
                    label: Text('$m'),
                    visualDensity: VisualDensity.compact,
                    selected: dur == m,
                    onSelected: (_) => setSheet(() => dur = m),
                  ),
              ]),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Valider'),
                ),
              ),
            ],
          ),
        );
      }),
    );
    if (ok != true) return;
    final newStart = _toHm(startMin.clamp(0, 24 * 60 - 1));
    if (newStart == b.startTime && dur == b.durationMin) return;
    final oldStart = b.startTime;
    b.startTime = newStart;
    b.durationMin = dur;
    setState(() {});
    try {
      await _sync.updateScheduleBlockTime(widget.date, b.id,
          startTime: newStart, durationMin: dur);
      // Bloc-défi : l'alarme et les rappels suivent la nouvelle heure/durée.
      await rescheduleChallengeNotifications(
          block: b,
          date: widget.date,
          oldStartTime: oldStart,
          alarmSoundKey: widget.logic.state.alarmSound);
      // Miroir agenda : le vrai rendez-vous suit (WYSIWYG).
      await _pushMirror(b);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showClosingSnackBar(const SnackBar(
            content: Text('Échec réseau — le bloc reprendra sa place.')));
      }
    }
  }

  // ── Ajout au créneau (appui long dans le vide) ───────────────────────────────

  Future<void> _addAt(int minute) async {
    final startMin = _snap(minute);
    final ctrl = TextEditingController();
    var duration = 30;
    // Suggestion choisie au tap → le bloc naît LIÉ (activité/routine/tâche/
    // action Gantt) ; retaper dans le champ délie.
    ScheduleSuggestion? picked;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        final cs = Theme.of(ctx).colorScheme;
        final suggestions = picked == null
            ? scheduleSuggestions(ctrl.text,
                activities: widget.logic.state.activities,
                projects: widget.logic.currentProjects,
                templates: _templates,
                max: 5)
            : const <ScheduleSuggestion>[];
        IconData iconOf(String kind) => switch (kind) {
              'routine' => Icons.repeat_rounded,
              'activity' => Icons.av_timer_rounded,
              'task' => Icons.rocket_launch_outlined,
              'template' => Icons.playlist_play_rounded,
              _ => Icons.check_circle_outline,
            };
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              left: 20,
              right: 20,
              top: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nouveau bloc à ${_toHm(startMin)}',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    hintText: 'Titre (tape pour lier une routine, tâche…)'),
                onChanged: (v) => setSheet(() {
                  if (picked != null && v.trim() != picked!.title) {
                    picked = null; // retaper = délier
                  }
                }),
                onSubmitted: (_) => Navigator.pop(ctx, true),
              ),
              // Ce qui existe déjà et correspond à la saisie — un tap = lié.
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final s in suggestions)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setSheet(() {
                      picked = s;
                      ctrl.text = s.title;
                      ctrl.selection = TextSelection.collapsed(
                          offset: s.title.length);
                      if (s.durationMin != null) duration = s.durationMin!;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 7),
                      child: Row(children: [
                        Icon(iconOf(s.kind),
                            size: 16, color: cs.primary.withOpacity(.8)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 8),
                        Text(s.sublabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurface.withOpacity(.5))),
                      ]),
                    ),
                  ),
              ],
              // Créer une ACTION PROPRE depuis la saisie : « Étirer le dos »
              // devient une action de Musculation, et le bloc naît ciblé
              // (activityId + actionId → chrono ciblé au ▶).
              if (picked == null && ctrl.text.trim().length >= 2)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final t = ctrl.text.trim();
                    final acts = widget.logic.state.activities
                        .where((a) => !a.isHabit && !a.deleted)
                        .toList()
                      ..sort((a, b) => a.name.compareTo(b.name));
                    if (acts.isEmpty) return;
                    final chosenId = await showActivityPicker(ctx,
                        activities: acts,
                        domains: widget.logic.state.activeDomains,
                        title: '« $t » — action de quelle activité ?');
                    final chosen = acts.where((a) => a.id == chosenId).firstOrNull;
                    if (chosen == null) return;
                    final action = widget.logic.addOwnAction(chosen.id, t);
                    if (action == null) return;
                    setSheet(() {
                      picked = ScheduleSuggestion(
                        title: t,
                        sublabel: 'Action · ${chosen.name}',
                        kind: 'action',
                        category: 'personal',
                        activityId: chosen.id,
                        actionId: action.id,
                      );
                    });
                  },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: Row(children: [
                      Icon(Icons.add_task_rounded,
                          size: 16, color: cs.tertiary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            'Créer « ${ctrl.text.trim()} » comme action d\'une activité…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: cs.tertiary)),
                      ),
                    ]),
                  ),
                ),
              if (picked != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Icon(Icons.link_rounded, size: 15, color: cs.tertiary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Lié — ${picked!.sublabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.tertiary)),
                    ),
                    InkWell(
                      onTap: () => setSheet(() => picked = null),
                      child: Icon(Icons.close_rounded,
                          size: 16, color: cs.onSurface.withOpacity(.5)),
                    ),
                  ]),
                ),
              const SizedBox(height: 12),
              Text('Durée',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withOpacity(.7))),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in const [5, 10, 15, 20, 25, 30, 45, 60, 90, 120])
                  ChoiceChip(
                    label: Text('$m min'),
                    selected: duration == m,
                    onSelected: (_) => setSheet(() => duration = m),
                  ),
              ]),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Ajouter'),
                ),
              ),
            ],
          ),
        );
      }),
    );
    final title = ctrl.text.trim();
    if (ok != true || title.isEmpty) return;
    if (picked != null && title == picked!.title) {
      // Suggestion choisie → lien EXPLICITE vers l'objet existant.
      await _sync.addScheduleBlock(
          widget.date,
          ScheduleBlock(
            startTime: _toHm(startMin),
            durationMin: duration,
            title: title,
            category: picked!.category,
            activityId: picked!.activityId,
            projectId: picked!.projectId,
            taskId: picked!.taskId,
            actionId: picked!.actionId,
            sessionTemplateId: picked!.sessionTemplateId,
          ));
      return;
    }
    // Lien routine par titre — même règle déterministe que partout : match
    // UNIQUE, sinon pas de lien deviné.
    final matched = routineForBlockTitle(title, widget.logic.state.activities);
    await _sync.addScheduleBlock(
        widget.date,
        ScheduleBlock(
          startTime: _toHm(startMin),
          durationMin: duration,
          title: title,
          category: matched != null ? 'routine' : 'personal',
          activityId: matched?.id,
        ));
  }

  // ── Couche « réalisé » : sessions loggées du jour ────────────────────────────

  /// Sessions du jour affiché (terminées + chrono en cours), bornées à la
  /// journée. Le réel MESURÉ, jamais estimé — une session sur une activité
  /// supprimée disparaît avec elle.
  List<({int start, int end, String title, Color color, bool running})>
      _daySessions(DateTime now) {
    final p = widget.date.split('-');
    final y = int.tryParse(p[0]);
    final mo = p.length > 1 ? int.tryParse(p[1]) : null;
    final da = p.length > 2 ? int.tryParse(p[2]) : null;
    if (y == null || mo == null || da == null) return const [];
    final day = DateTime(y, mo, da);
    final dayEnd = day.add(const Duration(days: 1));

    final out =
        <({int start, int end, String title, Color color, bool running})>[];
    for (final s in widget.logic.state.sessions) {
      final running = s.endAt == null;
      final end = s.endAt ?? now;
      if (running && !_isToday) continue;
      if (!end.isAfter(day) || !s.startAt.isBefore(dayEnd)) continue;
      Activity? a;
      for (final x in widget.logic.state.activities) {
        if (x.id == s.activityId) { a = x; break; }
      }
      if (a == null || a.deleted) continue;
      final startMin =
          s.startAt.isBefore(day) ? 0 : s.startAt.difference(day).inMinutes;
      final endMin =
          end.isAfter(dayEnd) ? 1440 : end.difference(day).inMinutes;
      if (endMin - startMin < 1) continue;
      out.add((
        start: startMin,
        end: endMin,
        title: a.name,
        color: domainColor(a.domainId, widget.logic.state.activeDomains) ??
            Colors.teal,
        running: running,
      ));
    }
    return out;
  }

  Widget _sessionWidget(
    ColorScheme cs,
    ({int start, int end, String title, Color color, bool running}) s,
  ) {
    final top = s.start / 60 * _hourH + 6;
    final height =
        ((s.end - s.start) / 60 * _hourH).clamp(3.0, 24 * _hourH);
    return Positioned(
      top: top,
      left: _leftGutter + 2,
      right: 2,
      height: height,
      child: IgnorePointer(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: s.color.withOpacity(.6),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: Container(
                alignment: Alignment.topRight,
                padding: const EdgeInsets.only(right: 6, top: 1),
                decoration: BoxDecoration(
                  color: s.color.withOpacity(.09),
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(6),
                    bottomRight: Radius.circular(6),
                  ),
                ),
                child: height >= 15
                    ? Text(
                        '⏱ ${s.title}${s.running ? ' · en cours' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withOpacity(.45),
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Layout : clusters de blocs qui se chevauchent → colonnes ─────────────────

  /// Durée d'ENCOMBREMENT visuel : un bloc court est dessiné à la hauteur
  /// plancher (_minBlockH) — pour le layout il « occupe » donc au moins ces
  /// minutes-là, sinon il repeindrait le bloc suivant (Hygiène 20:00-20:10
  /// par-dessus Lecture 20:15).
  int _footprintOf(ScheduleBlock b) {
    final minMin = (_minBlockH / _hourH * 60).ceil();
    final d = _durOf(b);
    return d < minMin ? minMin : d;
  }

  List<({ScheduleBlock b, int col, int cols})> _layout(
      List<ScheduleBlock> blocks) {
    final sorted = [...blocks]
      ..sort((a, b) => _startOf(a).compareTo(_startOf(b)));
    final out = <({ScheduleBlock b, int col, int cols})>[];
    var i = 0;
    while (i < sorted.length) {
      final cluster = <ScheduleBlock>[sorted[i]];
      var clusterEnd = _startOf(sorted[i]) + _footprintOf(sorted[i]);
      var j = i + 1;
      while (j < sorted.length && _startOf(sorted[j]) < clusterEnd) {
        cluster.add(sorted[j]);
        final e = _startOf(sorted[j]) + _footprintOf(sorted[j]);
        if (e > clusterEnd) clusterEnd = e;
        j++;
      }
      final colEnds = <int>[];
      final cols = <ScheduleBlock, int>{};
      for (final b in cluster) {
        var placed = false;
        for (var c = 0; c < colEnds.length; c++) {
          if (_startOf(b) >= colEnds[c]) {
            cols[b] = c;
            colEnds[c] = _startOf(b) + _footprintOf(b);
            placed = true;
            break;
          }
        }
        if (!placed) {
          cols[b] = colEnds.length;
          colEnds.add(_startOf(b) + _footprintOf(b));
        }
      }
      for (final b in cluster) {
        out.add((b: b, col: cols[b]!, cols: colEnds.length));
      }
      i = j;
    }
    return out;
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final blocks = (_schedule?.blocks ?? const <ScheduleBlock>[])
        .where((b) => b.status != 'deleted' && b.status != 'skipped')
        .toList();
    final now = DateTime.now();
    // Minute vécue : après minuit, au-delà de 24 h (le trait sort de la frise,
    // on ne le dessine plus).
    final nowMin = livedNowMin(now, widget.logic.dayStartMin);

    // Auto-scroll vers « maintenant » à la première ouverture VISIBLE du
    // jour (le build hors écran de l'IndexedStack ne compte pas).
    if (widget.visible && _isToday && !_scrolledToNow && _schedule != null) {
      _scrolledToNow = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _nowKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(ctx,
              alignment: .35, duration: const Duration(milliseconds: 300));
        }
      });
    }

    final laid = _layout(blocks);
    final selected = _selected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (blocks.length < 3 && widget.onEmptyTap == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ActionChip(
              avatar: const Icon(Icons.auto_awesome, size: 16),
              label: Text(blocks.isEmpty
                  ? '✨ Proposer un programme'
                  : '✨ Étoffer ma journée'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => PlanDayScreen(
                      logic: widget.logic,
                      targetDate: widget.date,
                      rattrapage: _isToday,
                      onLaunchBlock: widget.onLaunch))),
            ),
          ),
        Text(
          widget.onEmptyTap != null
              ? 'Touche l\'heure voulue pour poser un bloc · touche un bloc pour l\'ajuster'
              : 'Appui long dans le vide : ajouter · tap sur un bloc : ajuster',
          style: TextStyle(
              fontSize: 11, color: cs.onSurface.withOpacity(.4)),
        ),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (context, constraints) {
          final laneW = constraints.maxWidth - _leftGutter - 6;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              // Un bloc en cours de réglage : le toucher referme d'abord ses poignées.
              if (_selectedId != null || widget.onEmptyTap == null) {
                setState(() => _selectedId = null);
                return;
              }
              final min = _snap(((d.localPosition.dy - 6) / _hourH * 60).round());
              widget.onEmptyTap!(min, () => _addAt(min));
            },
            onLongPressStart: (d) {
              final min = ((d.localPosition.dy - 6) / _hourH * 60).round();
              _addAt(min.clamp(0, 24 * 60 - _snapMin));
            },
            child: SizedBox(
              height: 24 * _hourH + 12,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Grille des heures.
                  for (var h = 0; h < 24; h++) ...[
                    Positioned(
                      top: h * _hourH,
                      left: 0,
                      child: SizedBox(
                        width: _leftGutter - 8,
                        child: Text('${h.toString().padLeft(2, '0')}:00',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                                fontSize: 10.5,
                                color: cs.onSurface.withOpacity(.35))),
                      ),
                    ),
                    Positioned(
                      top: h * _hourH + 6,
                      left: _leftGutter,
                      right: 0,
                      child: Container(
                          height: 1, color: cs.onSurface.withOpacity(.08)),
                    ),
                  ],
                  // ── Couche « réalisé » : les sessions LOGGUÉES du jour
                  // (dont le chrono en cours) en sous-couche translucide —
                  // le prévu se compare au réel d'un coup d'œil, même quand
                  // rien n'était programmé. Lecture seule, sous les blocs.
                  for (final s in _daySessions(now)) _sessionWidget(cs, s),
                  // Blocs (le sélectionné en dernier = au-dessus).
                  for (final e in laid.where((e) => e.b.id != _selectedId))
                    _blockWidget(cs, e, laneW),
                  for (final e in laid.where((e) => e.b.id == _selectedId))
                    _blockWidget(cs, e, laneW),
                  // Trait « maintenant ».
                  if (_isToday && nowMin < 24 * 60)
                    Positioned(
                      key: _nowKey,
                      top: nowMin / 60 * _hourH + 5,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                                color: _red,
                                borderRadius: BorderRadius.circular(999)),
                            child: Text(_toHm(nowMin),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800)),
                          ),
                          Expanded(
                              child: Container(height: 2, color: _red)),
                        ]),
                      ),
                    ),
                  // Barre d'actions du bloc sélectionné — au niveau timeline
                  // (hors des limites du bloc, sinon intouchable).
                  if (selected != null) _actionBarPositioned(cs, selected),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _blockWidget(
      ColorScheme cs, ({ScheduleBlock b, int col, int cols}) e, double laneW) {
    final b = e.b;
    final isSel = b.id == _selectedId;
    final start = _startOf(b);
    final dur = _durOf(b);
    final isDone = b.status == 'done';
    final isMirror = b.gcalEventId != null;
    final color = isMirror
        ? Colors.blueGrey
        : b.challenge
            ? const Color(0xFFB8860B)
            : _categoryColor(b.category, cs);

    final top = start / 60 * _hourH + 6;
    // Un bloc qui passe minuit (Sommeil 22:00 → 05:00) s'arrête au bord de
    // la frise : la pile n'est pas rognée (poignées), il déborderait sous
    // les cartes suivantes. Sa vraie fin est rappelée dans le libellé.
    final cut = start + dur > 24 * 60;
    final shownDur = cut ? 24 * 60 - start : dur;
    final height = (shownDur / 60 * _hourH).clamp(_minBlockH, 24 * _hourH);
    final colW = laneW / e.cols;
    final left = _leftGutter + 2 + e.col * colW;

    final body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        _selectedId = isSel ? null : b.id;
        _dragStartMin = null;
        _dragDurationMin = null;
        _dragAccum = 0;
      }),
      onLongPress: () => setState(() => _selectedId = b.id),
      // Glisser le corps = déplacer l'heure (bloc sélectionné éditable).
      onVerticalDragUpdate: isSel && _editable(b)
          ? (d) {
              final steps = _dragSteps(d.delta.dy);
              if (steps == 0) return;
              setState(() {
                _dragStartMin =
                    ((_dragStartMin ?? _toMin(b.startTime)) + steps * _snapMin)
                        .clamp(0, 24 * 60 - _durOf(b));
              });
            }
          : null,
      onVerticalDragEnd: isSel && _editable(b) ? (_) => _commitDrag(b) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withOpacity(isDone
              ? .10
              : isSel
                  ? .38
                  : .20),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: color.withOpacity(isSel ? 1 : .5),
              width: isSel ? 1.6 : 1),
        ),
        child: Align(
          alignment: Alignment.topLeft,
          child: Text(
            '${isDone ? '✓ ' : ''}${b.challenge ? '🔥 ' : ''}${b.title}'
            '${isMirror ? ' · Agenda' : ''}'
            '${cut ? ' · → ${_toHm((start + dur) % (24 * 60))}' : ''}',
            maxLines: height > 40 ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              decoration: isDone ? TextDecoration.lineThrough : null,
              color: cs.onSurface.withOpacity(isDone ? .45 : .95),
            ),
          ),
        ),
      ),
    );

    return Positioned(
      top: top,
      left: left,
      width: colW - 4,
      height: height,
      child: !isSel || !_editable(b)
          ? body
          : Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: body),
                // Poignée HAUT — change le début (la fin ne bouge pas).
                Positioned(top: -12, right: 10, child: _handle(color, (dy) {
                  final steps = _dragSteps(dy);
                  if (steps == 0) return;
                  setState(() {
                    final st0 = _dragStartMin ?? _toMin(b.startTime);
                    final dur0 = _dragDurationMin ?? b.durationMin;
                    final newSt = (st0 + steps * _snapMin)
                        .clamp(0, st0 + dur0 - _snapMin);
                    _dragDurationMin = dur0 + (st0 - newSt);
                    _dragStartMin = newSt;
                  });
                }, () => _commitDrag(b))),
                // Poignée BAS — change la durée.
                Positioned(bottom: -12, left: 10, child: _handle(color, (dy) {
                  final steps = _dragSteps(dy);
                  if (steps == 0) return;
                  setState(() {
                    _dragDurationMin =
                        ((_dragDurationMin ?? b.durationMin) +
                                steps * _snapMin)
                            .clamp(_snapMin, 24 * 60);
                  });
                }, () => _commitDrag(b))),
              ],
            ),
    );
  }

  Widget _handle(
          Color color, void Function(double dy) onDy, VoidCallback onEnd) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (d) => onDy(d.delta.dy),
        onVerticalDragEnd: (_) => onEnd(),
        child: SizedBox(
          width: 28,
          height: 28,
          child: Center(
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 3),
              ),
            ),
          ),
        ),
      );

  /// Barre d'actions du bloc sélectionné, posée SOUS lui au niveau timeline
  /// (au-dessus si le bloc touche le bas de la journée).
  Widget _actionBarPositioned(ColorScheme cs, ScheduleBlock b) {
    final start = _startOf(b);
    final dur = _durOf(b);
    final blockH = (dur / 60 * _hourH).clamp(_minBlockH, 24 * _hourH);
    final below = start / 60 * _hourH + 6 + blockH + 16;
    final fitsBelow = below < 24 * _hourH - 44;
    final top = fitsBelow ? below : start / 60 * _hourH + 6 - 52;

    Widget btn(IconData icon, String tip, VoidCallback? onTap) => IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(),
          padding: const EdgeInsets.all(6),
          iconSize: 18,
          onPressed: onTap,
          icon: Icon(icon),
        );

    return Positioned(
      top: top,
      left: _leftGutter,
      right: 0,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Material(
          color: cs.surfaceContainerHighest,
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            // WYSIWYG (test) : les miroirs ont la barre complète — leurs
            // modifs sont poussées sur le vrai rendez-vous (_pushMirror).
            child: Row(mainAxisSize: MainAxisSize.min, children: [
                    // Tap sur le label → édition EXACTE heure + durée (les
                    // poignées snappent à 15 min, ici tout est libre).
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: _editable(b) ? () => _editTime(b) : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('${_toHm(start)} · $dur min',
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800)),
                          if (_editable(b)) ...[
                            const SizedBox(width: 3),
                            Icon(Icons.edit_outlined,
                                size: 12,
                                color: cs.onSurface.withOpacity(.55)),
                          ],
                        ]),
                      ),
                    ),
                    btn(
                        b.status == 'done'
                            ? Icons.check_circle
                            : Icons.check_circle_outline,
                        'Fait',
                        () => _toggleDone(b)),
                    if (_isToday &&
                        widget.onLaunch != null &&
                        (b.activityId != null || b.projectId != null))
                      btn(Icons.play_arrow_rounded, 'Lancer', () {
                        setState(() => _selectedId = null);
                        widget.onLaunch!(b);
                      }),
                    if (widget.onOpenSource != null &&
                        (b.activityId != null || b.projectId != null))
                      btn(Icons.open_in_new_rounded, 'Fiche',
                          () => widget.onOpenSource!(b)),
                    btn(Icons.edit_outlined, 'Renommer', () => _rename(b)),
                    if (_isToday)
                      btn(Icons.tune_rounded, 'Renégocier', () {
                        setState(() => _selectedId = null);
                        showRenegotiateSheet(context,
                            logic: widget.logic,
                            block: b,
                            date: widget.date,
                            onLaunch: widget.onLaunch);
                      }),
                    btn(Icons.delete_outline, 'Retirer',
                        () => _deleteSelected(b)),
                  ]),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/utils/work_split.dart';
import 'package:productivitwo_v1/widgets/status_row.dart' show ListSectionTitle;

/// Onglet Projets en deux côtés (maquette validée 2026-12-09, lot 2, `utils/work_split.dart`).

/// La bascule « Mes projets | Mon travail » : ce qui a un but et une fin d'un côté, ce qui revient de séance en
/// séance de l'autre.
class ProjectSideSwitch extends StatelessWidget {
  final ProjectSide side;
  final int ownCount, sessionCount;
  final ValueChanged<ProjectSide> onChanged;
  const ProjectSideSwitch({super.key, required this.side, required this.ownCount, required this.sessionCount, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget pill(ProjectSide s, String label, String count, String key) {
      final on = side == s;
      return Expanded(
        child: Material(
          color: on ? cs.surfaceContainerHighest : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: ValueKey(key),
            borderRadius: BorderRadius.circular(10),
            onTap: () => onChanged(s),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: label),
                  TextSpan(text: ' · $count', style: TextStyle(fontWeight: FontWeight.w500, color: cs.onSurface.withValues(alpha: .5))),
                ]),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: on ? cs.onSurface : cs.onSurface.withValues(alpha: .6)),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .06), borderRadius: BorderRadius.circular(13)),
        child: Row(children: [
          pill(ProjectSide.own, 'Mes projets', '$ownCount', 'projects-side-own'),
          const SizedBox(width: 4),
          pill(ProjectSide.work, 'Mon travail', '$sessionCount séance${sessionCount > 1 ? 's' : ''}', 'projects-side-work'),
        ]),
      ),
    );
  }
}

const _weekdays = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _ok = Color(0xFF3DDC84), _amber = Color(0xFFF5B041);

/// Les séances des 14 jours par client, chacune avec l'état de sa préparation ; la première qui n'est pas prête
/// est cerclée, et le bouton du bas ouvre sa préparation.
class WorkSessionsSection extends StatelessWidget {
  final List<WorkSession> sessions;
  final ValueChanged<WorkSession> onOpen;
  const WorkSessionsSection({super.key, required this.sessions, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final toPrepare = sessions.where((s) => !s.prepared).length;
    final next = nextToPrepare(sessions);
    Widget chip(String text, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
          decoration: BoxDecoration(color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(99)),
          child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
        );
    Widget row(WorkSession s) {
      final it = s.session;
      final first = next != null && identical(s, next);
      final state = s.prepared ? _ok : (s.daysTo <= 2 ? _amber : mute);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: cs.surfaceContainerHighest.withValues(alpha: .45),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: ValueKey('work-session-${it.milestone.id}'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => onOpen(s),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: first ? Border.all(color: _amber.withValues(alpha: .55)) : null),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 58,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_weekdays[it.date.weekday - 1]} ${it.date.day}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    if (it.native != null && it.native!.startTime.isNotEmpty) Text(it.native!.startTime, style: TextStyle(fontSize: 11.5, color: mute)),
                  ]),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(it.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Wrap(spacing: 6, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      chip(s.whenLabel, s.late ? _amber : (s.daysTo <= 1 ? cs.onSurface : mute)),
                      Text(s.prepLabel, key: ValueKey('work-prep-${it.milestone.id}'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: state)),
                      if (s.client.id != s.project.id && s.project.title != it.title) Text('· ${s.project.title}', style: TextStyle(fontSize: 12, color: mute)),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListSectionTitle('SÉANCES · ${sessions.length}', action: toPrepare > 0 ? '$toPrepare à préparer' : null),
      if (sessions.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Aucune séance dans les 14 jours.', style: TextStyle(fontSize: 13, color: mute)),
        ),
      for (final (client, list) in sessionsByClient(sessions)) ...[
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Row(children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 8),
            Expanded(child: Text(client.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
            Text('${list.length} séance${list.length > 1 ? 's' : ''}', style: TextStyle(fontSize: 12, color: mute)),
          ]),
        ),
        for (final s in list) row(s),
      ],
      if (next != null)
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 6),
          child: FilledButton.icon(
            key: const ValueKey('work-prepare-next'),
            onPressed: () => onOpen(next),
            icon: const Icon(Icons.edit_note_rounded, size: 20),
            label: Text('Préparer · ${next.session.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
    ]);
  }
}

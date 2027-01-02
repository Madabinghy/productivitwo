import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/interventions.dart';
import 'package:productivitwo_v1/utils/projects_in_progress.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/web/theme_tokens.dart' show kBLine, kBSurface;

/// « Un projet en cours à la fois » (2027-01-01, maquette validée) : la grande carte, les petites lignes et l'écran
/// « Reprendre mes projets ». La logique vit dans `utils/projects_in_progress.dart`.

Color _surface(ColorScheme cs) => cs.brightness == Brightness.dark ? kBSurface : cs.surface;
Color _line(ColorScheme cs) => cs.brightness == Brightness.dark ? kBLine : cs.outlineVariant.withValues(alpha: .4);
TextStyle _btn(double size) => TextStyle(fontFamily: kAppFont, fontSize: size, fontWeight: FontWeight.w800);

/// Le projet en cours, en grand : où il en est, et UNE petite action pour s'y mettre.
class CurrentProjectCard extends StatelessWidget {
  final String title, sub;
  final Widget bricks;
  final String? starter, next;
  final int minutes;
  final bool running;
  final VoidCallback? onStart, onDone, onOther;
  final VoidCallback onOpen, onLongPress, onLater;
  final Widget? footer;

  /// « Quand ? » : la ligne qui place le projet dans une journée.
  final Widget? placing;
  const CurrentProjectCard(
      {super.key,
      required this.title,
      required this.sub,
      required this.bricks,
      required this.onOpen,
      required this.onLongPress,
      required this.onLater,
      this.starter,
      this.next,
      this.minutes = 0,
      this.running = false,
      this.onStart,
      this.onDone,
      this.onOther,
      this.placing,
      this.footer});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text3 = cs.onSurface.withValues(alpha: .62);
    return Material(
      key: const ValueKey('current-project'),
      color: Color.alphaBlend(cs.primary.withValues(alpha: .06), _surface(cs)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: cs.primary.withValues(alpha: .6), width: 1.2)),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onOpen,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2)),
                ),
              ),
              PopupMenuButton<VoidCallback>(
                key: const ValueKey('current-more'),
                tooltip: 'Autres gestes',
                padding: EdgeInsets.zero,
                icon: Icon(Icons.more_horiz_rounded, color: text3),
                onSelected: (f) => f(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: onOpen, child: const Text('Ouvrir le projet')),
                  PopupMenuItem(value: onLongPress, child: const Text('Sa fiche')),
                  PopupMenuItem(value: onLater, child: const Text('Plus tard')),
                ],
              ),
            ]),
            const SizedBox(height: 2),
            Text(sub, style: TextStyle(fontSize: 13.5, color: text3)),
            const SizedBox(height: 12),
            bricks,
            if (starter != null) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(6, 10, 12, 12),
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: .1), borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    IconButton(
                      key: const ValueKey('current-done'),
                      tooltip: 'Fait',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.radio_button_unchecked, color: text3),
                      onPressed: onDone,
                    ),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${running ? 'En route' : 'Pour démarrer'} · ${spanExact(minutes)}', style: TextStyle(fontSize: 13, color: text3)),
                        const SizedBox(height: 2),
                        Text(starter!, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, height: 1.25)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Row(children: [
                      Expanded(
                        flex: 3,
                        child: FilledButton.icon(
                          key: const ValueKey('current-start'),
                          onPressed: onStart,
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 8), textStyle: _btn(15.5)),
                          icon: Icon(running ? Icons.timer_outlined : Icons.play_arrow_rounded, size: 21),
                          label: FittedBox(child: Text(running ? 'Reprendre' : 'Commencer')),
                        ),
                      ),
                      if (onOther != null && !running) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: OutlinedButton(
                            key: const ValueKey('current-other'),
                            onPressed: onOther,
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 8), textStyle: _btn(14.5)),
                            child: const FittedBox(child: Text('Une autre')),
                          ),
                        ),
                      ],
                    ]),
                  ),
                ]),
              ),
            ],
            if (placing != null) Padding(padding: const EdgeInsets.only(top: 12), child: placing),
            if (next != null) ...[
              const SizedBox(height: 12),
              Text(next!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: text3)),
            ],
            if (footer != null) Padding(padding: const EdgeInsets.only(top: 10), child: footer),
          ]),
        ),
      ),
    );
  }
}

/// Une ligne courte : le projet, un mot dessous, un seul geste à droite.
class ProjectLineCard extends StatelessWidget {
  final String title, sub, label;
  final IconData? icon;
  final VoidCallback onLabel, onTap, onLongPress;
  const ProjectLineCard(
      {super.key, required this.title, required this.sub, required this.label, required this.onLabel, required this.onTap, required this.onLongPress, this.icon});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: _surface(cs),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: _line(cs))),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .6))),
                ]),
              ),
              TextButton(
                onPressed: onLabel,
                style: TextButton.styleFrom(textStyle: _btn(14)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[Icon(icon, size: 19), const SizedBox(width: 2)],
                  Text(label),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class ResumeBanner extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const ResumeBanner({super.key, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: cs.primary.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const ValueKey('resume-projects'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
            child: Row(children: [
              Icon(Icons.refresh_rounded, color: cs.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Reprendre mes projets', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  Text(count == 1 ? '1 projet a des dates dépassées' : '$count projets ont des dates dépassées',
                      style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .65))),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: cs.primary),
            ]),
          ),
        ),
      ),
    );
  }
}

/// « Reprendre mes projets » : un projet à la fois, trois réponses, puis les séances passées. Chaque réponse est écrite
/// tout de suite et rend de quoi revenir en arrière.
class ResumeProjectsScreen extends StatefulWidget {
  final List<Project> projects;
  final List<Intervention> sessions;
  final DateTime today;
  final VoidCallback Function(Project p) onResume, onLater, onDone;
  final VoidCallback Function(List<Intervention> sessions) onClose;
  const ResumeProjectsScreen(
      {super.key,
      required this.projects,
      required this.sessions,
      required this.today,
      required this.onResume,
      required this.onLater,
      required this.onDone,
      required this.onClose});

  @override
  State<ResumeProjectsScreen> createState() => _ResumeProjectsScreenState();
}

class _ResumeProjectsScreenState extends State<ResumeProjectsScreen> {
  final List<VoidCallback?> _undos = [];
  bool _choosing = false;
  late final Set<Intervention> _picked = {...widget.sessions};

  int get _steps => widget.projects.length + (widget.sessions.isEmpty ? 0 : 1);
  int get _step => _undos.length;

  void _answer(VoidCallback? undo) => setState(() => _undos.add(undo));

  void _back() {
    _undos.last?.call();
    setState(() {
      _undos.removeLast();
      _choosing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text2 = cs.onSurface.withValues(alpha: .66);
    final over = _step >= _steps;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.projects.isEmpty ? 'Séances passées' : 'Reprendre mes projets'),
        centerTitle: false,
        actions: [if (_step > 0) TextButton(key: const ValueKey('resume-back'), onPressed: _back, child: const Text('Revenir'))],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          if (_steps > 1) ...[
            Text('Un projet à la fois. Plus rien en retard à la fin.', style: TextStyle(fontSize: 14.5, color: text2)),
            const SizedBox(height: 14),
            Row(children: [
              for (var i = 0; i < _steps; i++)
                Expanded(
                  child: Container(
                    height: 8,
                    margin: EdgeInsets.only(right: i == _steps - 1 ? 0 : 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: i < _step ? cs.primary : cs.onSurface.withValues(alpha: .1),
                      border: i == _step ? Border.all(color: cs.primary, width: 1.4) : null,
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            Text('${over ? _steps : _step + 1} sur $_steps', style: TextStyle(fontSize: 13, color: text2)),
            const SizedBox(height: 14),
          ],
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: KeyedSubtree(
              key: ValueKey('$_step$_choosing'),
              child: over
                  ? _end(cs, text2)
                  : _step < widget.projects.length
                      ? _project(cs, text2, widget.projects[_step])
                      : _sessions(cs, text2),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _card(ColorScheme cs, List<Widget> children) => Material(
        color: _surface(cs),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: _line(cs))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(width: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
        ),
      );

  Widget _project(ColorScheme cs, Color text2, Project p) {
    final n = openActionCount(p);
    final late = oldestLate(p, widget.today);
    return _card(cs, [
      Text(p.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2)),
      const SizedBox(height: 4),
      Text([if (late != null) 'Prévu pour le ${dayMonth(late)}', n == 0 ? 'aucune action ouverte' : '$n action${n > 1 ? 's' : ''} ouverte${n > 1 ? 's' : ''}'].join(' · '),
          style: TextStyle(fontSize: 13.5, color: text2)),
      const SizedBox(height: 16),
      _choice(cs, 'resume-go', 'Je le reprends', 'Les dates repartent d\'aujourd\'hui', () => _answer(widget.onResume(p)), filled: true),
      _choice(cs, 'resume-later', 'Plus tard', 'Il attend dans Prochains projets, sans retard', () => _answer(widget.onLater(p))),
      _choice(cs, 'resume-done', 'C\'est terminé', 'Il rejoint les projets finis', () => _answer(widget.onDone(p))),
    ]);
  }

  Widget _choice(ColorScheme cs, String key, String title, String sub, VoidCallback onTap, {bool filled = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: filled ? cs.primary : Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18), side: filled ? BorderSide.none : BorderSide(color: cs.onSurface.withValues(alpha: .28))),
          child: InkWell(
            key: ValueKey(key),
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              child: SizedBox(
                width: double.infinity,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: filled ? cs.onPrimary : null)),
                  const SizedBox(height: 2),
                  Text(sub, style: TextStyle(fontSize: 13, color: filled ? cs.onPrimary.withValues(alpha: .8) : cs.onSurface.withValues(alpha: .62))),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _sessions(ColorScheme cs, Color text2) {
    final list = widget.sessions, n = list.length;
    final style = ButtonStyle(minimumSize: const WidgetStatePropertyAll(Size(0, 48)), textStyle: WidgetStatePropertyAll(_btn(15)));
    final shown = _choosing ? _picked.length : n;
    final first = monthsOf(list)[0];
    return _card(cs, [
      Text('$n séance${n > 1 ? 's' : ''} ${'ao'.contains(first) ? "d'" : 'de '}${monthsOf(list)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text('${n > 1 ? 'Déjà passées, jamais clôturées. Elles comptent' : 'Déjà passée, jamais clôturée. Elle compte'} encore comme du retard.',
          style: TextStyle(fontSize: 13.5, color: text2)),
      if (_choosing)
        for (final i in list)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: _picked.contains(i),
            onChanged: (v) => setState(() => v == true ? _picked.add(i) : _picked.remove(i)),
            title: Text(i.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: Text('${dayMonth(i.date)} · ${i.project.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: text2)),
          ),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          key: const ValueKey('sessions-close'),
          style: style,
          onPressed: shown == 0 ? null : () => _answer(widget.onClose(_choosing ? [for (final i in list) if (_picked.contains(i)) i] : list)),
          child: Text(_choosing ? 'Clôturer · $shown' : 'Tout clôturer'),
        ),
      ),
      const SizedBox(height: 4),
      Row(children: [
        if (!_choosing && n > 1)
          Expanded(child: TextButton(key: const ValueKey('sessions-choose'), style: style, onPressed: () => setState(() => _choosing = true), child: const Text('Choisir'))),
        Expanded(child: TextButton(key: const ValueKey('sessions-skip'), style: style, onPressed: () => _answer(null), child: const Text('Pas maintenant'))),
      ]),
    ]);
  }

  Widget _end(ColorScheme cs, Color text2) => _card(cs, [
        Icon(Icons.check_circle_rounded, color: cs.primary, size: 44),
        const SizedBox(height: 10),
        const Text('C\'est à jour', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(widget.projects.isEmpty ? 'Tu peux passer à la suite.' : 'Ton projet en cours t\'attend, avec une petite action pour démarrer.', style: TextStyle(fontSize: 14, color: text2)),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const ValueKey('resume-end'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 50), textStyle: _btn(15.5)),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Voir mes projets'),
          ),
        ),
      ]);
}

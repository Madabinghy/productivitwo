import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/objective_end.dart';

const _accent = Color(0xFF00897B);
const _gold = Color(0xFFE0A526);

/// En tête de la fiche d'un objectif dont l'échéance est passée : le chemin
/// parcouru en grand, puis la suite à choisir.
class ObjectiveEndCard extends StatelessWidget {
  final ObjectivePath path;
  final VoidCallback onDone;
  final ValueChanged<DateTime> onExtend;
  final VoidCallback onArchive;
  const ObjectiveEndCard({super.key, required this.path, required this.onDone, required this.onExtend, required this.onArchive});

  Future<void> _extend(BuildContext context) async {
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day);
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Continuer jusqu’à quand ?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
          for (final (label, end) in [
            ('4 semaines de plus', DateTime(d.year, d.month, d.day + 28)),
            ('8 semaines de plus', DateTime(d.year, d.month, d.day + 56)),
            ('12 semaines de plus', DateTime(d.year, d.month, d.day + 84)),
          ])
            ListTile(
              title: Text(label),
              trailing: Text('${end.day.toString().padLeft(2, '0')}/${end.month.toString().padLeft(2, '0')}'),
              onTap: () => Navigator.pop(c, end),
            ),
          ListTile(
            title: const Text('Une date…'),
            trailing: const Icon(Icons.event, size: 18),
            onTap: () async {
              final p = await showDatePicker(
                  context: c, initialDate: DateTime(d.year, d.month, d.day + 28), firstDate: d, lastDate: DateTime(d.year + 3));
              if (p != null && c.mounted) Navigator.pop(c, p);
            },
          ),
        ]),
      ),
    );
    if (picked != null) onExtend(picked);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = path.reached ? _gold : _accent;
    final soft = TextStyle(fontSize: 13.5, height: 1.35, color: cs.onSurface.withValues(alpha: .7));
    final primary = FilledButton.styleFrom(
        backgroundColor: color, foregroundColor: path.reached ? Colors.black : Colors.white, minimumSize: const Size.fromHeight(48),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w800));
    return Container(
      key: const ValueKey('objective-end-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: .45)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(path.reached ? Icons.emoji_events_rounded : Icons.flag_rounded, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(path.headline, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
        ]),
        if (path.pct != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: path.pct! / 100),
              duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                  value: v, minHeight: 10, backgroundColor: cs.onSurface.withValues(alpha: .1), valueColor: AlwaysStoppedAnimation(color)),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (path.metricLine != null) Text(path.metricLine!, style: soft),
        if (path.timeLine != null) Text(path.timeLine!, style: soft),
        Text('L’échéance est passée : à toi de choisir la suite.', style: soft),
        const SizedBox(height: 14),
        if (path.reached)
          FilledButton(key: const ValueKey('objective-end-done'), onPressed: onDone, style: primary, child: const Text('Objectif atteint'))
        else
          FilledButton(
              key: const ValueKey('objective-end-extend'), onPressed: () => _extend(context), style: primary, child: const Text('Continuer')),
        Wrap(alignment: WrapAlignment.center, children: [
          if (path.reached)
            TextButton(key: const ValueKey('objective-end-extend'), onPressed: () => _extend(context), child: const Text('Continuer'))
          else
            TextButton(key: const ValueKey('objective-end-done'), onPressed: onDone, child: const Text('C’est atteint')),
          TextButton(key: const ValueKey('objective-end-archive'), onPressed: onArchive, child: const Text('Archiver')),
        ]),
      ]),
    );
  }
}

/// La ligne qui mène à un objectif à conclure (liste des objectifs, Organisation).
class ObjectiveEndRow extends StatelessWidget {
  final StrategicObjective objective;
  final ObjectivePath path;
  final VoidCallback onTap;
  const ObjectiveEndRow({super.key, required this.objective, required this.path, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = path.reached ? _gold : _accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: color.withValues(alpha: .1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: color.withValues(alpha: .45))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('objective-ended-${objective.id}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(children: [
              Icon(path.reached ? Icons.emoji_events_rounded : Icons.flag_rounded, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(objective.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('${path.headline} · choisis la suite', style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .65))),
                ]),
              ),
              Icon(Icons.chevron_right, size: 20, color: cs.onSurface.withValues(alpha: .5)),
            ]),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/hours_rank_now.dart' show weekHoursNow;
import 'package:productivitwo_v1/utils/leisure.dart' show leisureActivityIds;
import 'package:productivitwo_v1/utils/progress_weeks.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact, spanLabel;
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart' show showHoursRankSheet;
import 'package:productivitwo_v1/widgets/week_hours_card.dart' show kHoursActive;

/// En tête d'Organisation : mes heures actives, semaine après semaine. Toucher = Ma progression (rangs, mois).
class ProgressCard extends StatelessWidget {
  final AppLogic logic;
  final DateTime now;
  const ProgressCard({super.key, required this.logic, required this.now});

  static const _h = 54.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mute = cs.onSurface.withValues(alpha: .6);
    final st = logic.state;
    final p = progressWeeks(sessions: st.sessions, activities: st.activities, now: now, leisureIds: leisureActivityIds);
    final top = p.weeks.fold<int>(1, (m, w) => w != null && w > m ? w : m);
    final minimum = logic.minimumNow != null;
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: .35),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: const ValueKey('progress-card'),
        borderRadius: BorderRadius.circular(18),
        onTap: () => showHoursRankSheet(context, logic, weekHoursNow(logic, now), progressOnly: true),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('MA PROGRESSION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: mute))),
              Icon(Icons.chevron_right_rounded, size: 18, color: mute),
            ]),
            const SizedBox(height: 4),
            Text(progressHeadline(p, minimum: minimum), key: const ValueKey('progress-headline'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cs.onSurface)),
            const SizedBox(height: 10),
            Semantics(
              label: 'Heures actives par semaine : ${[for (final w in p.weeks) w == null ? 'pas suivie' : spanLabel(w)].join(', ')}',
              child: ExcludeSemantics(
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final (i, w) in p.weeks.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (w != null)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(spanLabel(w),
                                maxLines: 1,
                                style: TextStyle(fontSize: 11, fontWeight: i == p.weeks.length - 1 ? FontWeight.w800 : FontWeight.w600, color: i == p.weeks.length - 1 ? cs.onSurface : mute)),
                          ),
                        const SizedBox(height: 3),
                        Container(
                          key: ValueKey('progress-week-$i'),
                          height: w == null ? 3 : 3 + (_h - 3) * w / top,
                          decoration: BoxDecoration(
                            color: w == null ? cs.onSurface.withValues(alpha: .1) : kHoursActive.withValues(alpha: i == p.weeks.length - 1 ? 1 : .4),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ]),
                    ),
                  ],
                ]),
              ),
            ),
            const SizedBox(height: 5),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text('il y a ${p.weeks.length - 1} semaines', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: mute))),
              const SizedBox(width: 8),
              Text('7 derniers jours', style: TextStyle(fontSize: 11, color: mute)),
            ]),
            if (p.risers.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text.rich(
                key: const ValueKey('progress-risers'),
                TextSpan(children: [
                  TextSpan(text: 'Ce qui monte : ', style: TextStyle(color: mute)),
                  TextSpan(text: [for (final r in p.risers.take(2)) '${r.activity.name} +${spanExact(r.gainMin)}'].join(' · '), style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                style: const TextStyle(fontSize: 12.5),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

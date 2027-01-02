import 'package:flutter/material.dart';
import 'package:productivitwo_v1/utils/day_flow.dart';
import 'package:productivitwo_v1/web/theme_tokens.dart';

/// La carte « Ma journée » d'Aujourd'hui : le fil de la journée. Toucher = le programme.
class DayFlowCard extends StatefulWidget {
  final DayFlow flow;
  final VoidCallback? onTap;
  const DayFlowCard({super.key, required this.flow, this.onTap});

  @override
  State<DayFlowCard> createState() => _DayFlowCardState();
}

enum _At { done, now, next }

class _DayFlowCardState extends State<DayFlowCard> {
  /// Deux lignes de fait, deux à venir ; un peu plus quand il n'y a que ça.
  static const _few = 2, _alone = 4;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final f = widget.flow;
    final doneMax = f.now == null && f.next.isEmpty ? _alone : _few;
    final nextMax = f.done.isEmpty ? _alone - 1 : _few;
    final earlier = _all ? 0 : (f.done.length - doneMax).clamp(0, f.done.length);
    final done = f.done.skip(earlier).toList(), next = f.next.take(nextMax).toList();
    final rows = <(_At, FlowItem)>[
      for (final x in done) (_At.done, x),
      if (f.now != null) (_At.now, f.now!),
      for (final x in next) (_At.next, x),
    ];
    return Material(
      key: const ValueKey('day-flow'),
      color: kBSurface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBLine)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(
                  child: Text('MA JOURNÉE',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, height: 1.2, letterSpacing: .9, fontWeight: FontWeight.w800, color: kBText3))),
              if (f.count != null) Text(f.count!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kBPrimary)),
            ]),
            const SizedBox(height: 4),
            if (f.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('Rien de prévu. Touche pour ajouter un bloc.', style: TextStyle(fontSize: 14, color: kBText2)),
              ),
            if (earlier > 0 || (_all && f.done.length > doneMax))
              InkWell(
                key: const ValueKey('day-flow-earlier'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _all = !_all),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(84, 8, 0, 8),
                  child: Text(_all ? 'Réduire' : '+ $earlier plus tôt', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kBPrimary)),
                ),
              ),
            for (final (i, r) in rows.indexed) _row(i, r.$1, r.$2, first: i == 0, last: i == rows.length - 1),
            if (f.next.length > next.length)
              Padding(
                padding: const EdgeInsets.fromLTRB(84, 4, 0, 4),
                child: Text('+ ${f.next.length - next.length} ensuite', style: const TextStyle(fontSize: 13, color: kBText3)),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _row(int i, _At at, FlowItem x, {required bool first, required bool last}) {
    final now = at == _At.now;
    final Widget dot = switch (at) {
      _At.done => const CircleAvatar(radius: 9, backgroundColor: kBPrimary, child: Icon(Icons.check_rounded, size: 13, color: kBSurface)),
      _ => Container(
          width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: now ? kBPrimary : kBText4, width: now ? 4.5 : 2))),
    };
    // Le fil : plein jusqu'à maintenant, discret ensuite.
    Widget thread(bool on, Color c) => SizedBox(width: 2, child: on ? ColoredBox(color: c) : null);
    return Container(
      key: ValueKey('day-flow-${at.name}-$i'),
      decoration: now ? BoxDecoration(color: kBPrimary.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)) : null,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 50,
            child: Padding(
              padding: const EdgeInsets.only(left: 6, top: 8),
              child: Text(x.clock,
                  maxLines: 1,
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
                  style: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: now ? kBPrimary : kBText3, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          SizedBox(
            width: 24,
            child: Column(children: [
              SizedBox(height: 8, child: thread(!first, at == _At.next ? kBRaised : kBPrimary)),
              dot,
              Expanded(child: thread(!last, at == _At.done ? kBPrimary : kBRaised)),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 7, bottom: 7, right: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.title,
                    maxLines: now ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: now ? 16 : 14.5, height: 1.3, fontWeight: now ? FontWeight.w800 : FontWeight.w700, color: at == _At.next ? kBText2 : kBText)),
                if (x.sub.isNotEmpty) Text(x.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.35, color: kBText3)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

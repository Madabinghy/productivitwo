import 'package:flutter/material.dart';
import 'package:productivitwo_v1/utils/now_choice.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;

/// Le chrono en cours, lu en haut d'Aujourd'hui : avec un minuteur, ce qu'il reste ; sinon le temps passé.
class NowRunning {
  final String name;
  final int doneMin;
  final String since;
  final int? leftMin, totalMin;

  /// [name] est le titre d'une action.
  final bool action;
  const NowRunning({required this.name, required this.doneMin, required this.since, this.leftMin, this.totalMin, this.action = false});

  String get span => leftMin == null ? spanExact(doneMin) : 'encore ${spanExact(leftMin!)}';
  String get why => leftMin == null || totalMin == null ? 'en cours depuis $since' : 'sur ${spanExact(totalMin!)}';
}

/// « ▶ Lecture 25 min · pas touchée depuis 3 jours » (maquette validée 2027-01-01) : une chose à faire maintenant. Le rond
/// lance (ou arrête), le texte ouvre les suivantes.
class NowChoiceLine extends StatelessWidget {
  final NowChoice? choice;
  final NowRunning? running;
  final Color color;

  /// Le rond : lancer, ou arrêter pendant un chrono ; null = rien à lancer, le rond ouvre aussi la liste.
  final VoidCallback? onRound;
  final VoidCallback? onOpen;
  const NowChoiceLine({super.key, this.choice, this.running, required this.color, this.onRound, this.onOpen}) : assert(choice != null || running != null);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    var ink = color;
    while (dark && ink.computeLuminance() < .24) {
      ink = Color.lerp(ink, Colors.white, .12)!;
    }
    final c = choice, r = running;
    final free = r == null && c!.kind == NowKind.free;
    final name = r?.name ?? c!.title;
    final span = r?.span ?? (c!.minutes > 0 ? spanExact(c.minutes) : '');
    final why = r?.why ?? c!.why;
    // « 4 h de détente » : la durée d'abord, c'est elle l'information.
    final first = free && span.isNotEmpty;
    final onColor = ThemeData.estimateBrightnessForColor(ink) == Brightness.dark ? Colors.white : const Color(0xFF0D1A12);
    final Widget round;
    if (r != null) {
      round = SizedBox.square(
        dimension: 30,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(
            child: CircularProgressIndicator(
              value: r.leftMin == null || (r.totalMin ?? 0) <= 0 ? 1 : (1 - r.leftMin! / r.totalMin!).clamp(0.0, 1.0),
              strokeWidth: 3.5,
              color: ink,
              backgroundColor: ink.withValues(alpha: .25),
            ),
          ),
          Icon(Icons.stop_rounded, size: 18, color: ink),
        ]),
      );
    } else if (onRound == null) {
      round = SizedBox.square(
        dimension: 30,
        child: Icon(!free ? Icons.event_rounded : first ? Icons.weekend_rounded : Icons.check_circle_rounded, size: 27, color: ink),
      );
    } else {
      round = Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
        child: Icon(Icons.play_arrow_rounded, size: 22, color: onColor),
      );
    }
    const big = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -.3, height: 1.2);
    final nameText = Text(name, key: const ValueKey('now-name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: big.copyWith(color: first ? ink : cs.onSurface));
    final spanText = Text(span, key: const ValueKey('now-span'), maxLines: 1, style: big.copyWith(color: first ? cs.onSurface : ink));
    final whyStyle = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3, color: cs.onSurface.withValues(alpha: .65));
    final action = r?.action ?? c!.action != null;
    return Row(children: [
      Semantics(
        button: true,
        label: r != null ? 'Arrêter $name' : onRound == null ? 'Voir la suite' : 'Lancer $name',
        excludeSemantics: true,
        child: InkResponse(
          key: const ValueKey('now-round'),
          radius: 24,
          onTap: onRound ?? onOpen,
          child: SizedBox(width: 40, height: 48, child: Align(alignment: Alignment.centerLeft, child: round)),
        ),
      ),
      Flexible(
        child: Semantics(
          button: onOpen != null,
          label: '${first ? '$span $name' : '$name $span'.trim()}. $why',
          excludeSemantics: true,
          child: InkWell(
            key: const ValueKey('now-open'),
            borderRadius: BorderRadius.circular(10),
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (action) ...[
                  // Le titre d'une action est une phrase : deux lignes, la durée dessous.
                  Text(name, key: const ValueKey('now-name'), maxLines: 2, overflow: TextOverflow.ellipsis, style: big.copyWith(fontSize: 18, letterSpacing: -.2)),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: span, style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
                      TextSpan(text: ' · $why'),
                    ]),
                    key: const ValueKey('now-why'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: whyStyle,
                  ),
                ] else ...[
                // Un nom long rapetisse un peu, puis se coupe : la durée reste toujours lisible.
                LayoutBuilder(
                  builder: (context, box) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (first) ...[spanText, const SizedBox(width: 6)],
                      ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * .9), child: nameText),
                      if (!first && span.isNotEmpty) ...[const SizedBox(width: 7), spanText],
                    ]),
                  ),
                ),
                Text(why,
                    key: const ValueKey('now-why'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: whyStyle),
                ],
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}

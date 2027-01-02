import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/web/theme_tokens.dart';

const _stop = Color(0xFFE6685C);

/// « Maintenant » (2027-01-02) : une seule chose à faire, sa carte, un grand bouton, et ce qui vient après.
class NowBigCard extends StatelessWidget {
  final bool running;

  /// « jusqu’à 11:15 », « depuis 10:30 » ; null = rien après le titre de la carte.
  final String? when;
  final String title;

  /// « 45 min », ou « encore 33 min » pendant le chrono.
  final String? span;
  final String? detail;

  /// La carte qui se soude.
  final Widget? card;

  /// Lancer, ou arrêter ; null = rien à lancer.
  final VoidCallback? onMain;
  final VoidCallback? onOther, onOpen, onNext;

  /// Le bloc suivant : heure, titre, durée.
  final ({String at, String title, int min})? next;
  const NowBigCard({super.key, this.running = false, this.when, required this.title, this.span, this.detail, this.card, this.onMain, this.onOther, this.onOpen, this.onNext, this.next});

  @override
  Widget build(BuildContext context) {
    final n = next;
    final label = [running ? 'EN COURS' : 'MAINTENANT', if (when != null) when!.toUpperCase()].join(running ? ' ' : ' · ');
    final text = TextStyle(fontFamily: kAppFont, fontSize: 16.5, fontWeight: FontWeight.w800);
    return Container(
      key: const ValueKey('now-card'),
      padding: const EdgeInsets.fromLTRB(15, 11, 15, 0),
      decoration: BoxDecoration(color: const Color(0xFF0F241B), borderRadius: BorderRadius.circular(18), border: Border.all(color: kBPrimary.withValues(alpha: .5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: InkWell(
              key: const ValueKey('now-open'),
              onTap: onOpen,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, height: 1.3, letterSpacing: .8, fontWeight: FontWeight.w800, color: kBPrimary)),
                const SizedBox(height: 6),
                Text(title,
                    key: const ValueKey('now-name'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 23, height: 1.17, fontWeight: FontWeight.w800, color: kBText)),
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(children: [
                    if (span != null) TextSpan(text: span, style: running ? const TextStyle(fontWeight: FontWeight.w800, color: kBPrimary) : null),
                    if (detail != null) TextSpan(text: span == null ? detail : ' · $detail'),
                  ]),
                  key: const ValueKey('now-span'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, height: 1.25, color: kBText2),
                ),
              ]),
            ),
          ),
          if (card != null) ...[const SizedBox(width: 12), card!],
        ]),
        const SizedBox(height: 12),
        Row(children: [
          if (onMain != null)
            Expanded(
              child: SizedBox(
                height: 46,
                child: FilledButton.icon(
                  key: const ValueKey('now-round'),
                  onPressed: onMain,
                  style: FilledButton.styleFrom(
                      backgroundColor: running ? _stop : kBPrimary, foregroundColor: running ? Colors.white : const Color(0xFF04150D), shape: const StadiumBorder(), textStyle: text),
                  icon: Icon(running ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 24),
                  label: Text(running ? 'Arrêter' : 'Commencer'),
                ),
              ),
            ),
          if (onMain != null && onOther != null) const SizedBox(width: 8),
          if (onOther != null) onMain == null ? Expanded(child: _other('Choisir quoi faire')) : SizedBox(width: 92, child: _other('Autre')),
        ]),
        if (n == null)
          const SizedBox(height: 14)
        else ...[
          const SizedBox(height: 9),
          const Divider(height: 1, thickness: 1, color: kBLine),
          InkWell(
            key: const ValueKey('now-next'),
            onTap: onNext,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 9, 0, 11),
              child: Row(children: [
                const Text('Ensuite', style: TextStyle(fontSize: 14, color: kBText2)),
                const SizedBox(width: 10),
                Expanded(child: Text('${n.at} · ${n.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kBText))),
                const SizedBox(width: 8),
                Text(spanExact(n.min), style: const TextStyle(fontSize: 13.5, color: kBText2)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _other(String label) => SizedBox(
        height: 46,
        child: OutlinedButton(
          key: const ValueKey('now-other'),
          onPressed: onOther,
          style: OutlinedButton.styleFrom(
              foregroundColor: kBText,
              padding: EdgeInsets.zero,
              side: BorderSide(color: Colors.white.withValues(alpha: .18)),
              shape: const StadiumBorder(),
              textStyle: TextStyle(fontFamily: kAppFont, fontSize: 14.5, fontWeight: FontWeight.w700)),
          child: Text(label),
        ),
      );
}

/// La journée en trois chiffres : le temps fait, les actions cochées, les routines qui restent. Jamais ce qui est raté.
class TodayFiguresCard extends StatelessWidget {
  /// Minutes : faites, encore à faire dans le bloc en cours, prévues ensuite.
  final int done, left, ahead;
  final int actions, routinesLeft;
  final VoidCallback? onTime, onActions, onRoutines;
  const TodayFiguresCard({super.key, required this.done, this.left = 0, this.ahead = 0, required this.actions, required this.routinesLeft, this.onTime, this.onActions, this.onRoutines});

  @override
  Widget build(BuildContext context) {
    Widget figure(String key, String value, String label, VoidCallback? onTap) => Expanded(
          child: Semantics(
            button: onTap != null,
            label: '$value $label',
            excludeSemantics: true,
            child: InkWell(
              key: ValueKey(key),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 5, 4, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(
                      fit: BoxFit.scaleDown, child: Text(value, maxLines: 1, style: const TextStyle(fontSize: 20, height: 1.15, fontWeight: FontWeight.w800, color: kBText))),
                  const SizedBox(height: 2),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: const TextStyle(fontSize: 12.5, height: 1.2, color: kBText2))),
                ]),
              ),
            ),
          ),
        );
    final bar = [(done, kBPrimary), (left, kBPrimary.withValues(alpha: .5)), (ahead, Colors.white.withValues(alpha: .07))];
    return Container(
      key: const ValueKey('today-figures'),
      padding: const EdgeInsets.fromLTRB(15, 11, 15, 0),
      decoration: BoxDecoration(color: kBSurface, borderRadius: BorderRadius.circular(16), border: Border.all(color: kBLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('AUJOURD’HUI', style: TextStyle(fontSize: 11, height: 1.3, letterSpacing: .8, fontWeight: FontWeight.w800, color: kBText3)),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          figure('today-time', spanExact(done), 'de fait', onTime),
          figure('today-actions', '$actions', actions > 1 ? 'actions faites' : 'action faite', onActions),
          figure('today-routines', routinesLeft == 0 ? '✓' : '$routinesLeft', routinesLeft == 0 ? 'routines tenues' : 'routine${routinesLeft > 1 ? 's' : ''} à faire', onRoutines),
        ]),
        InkWell(
          key: const ValueKey('today-bar'),
          onTap: onTime,
          child: Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 11),
            child: Row(children: [
              if (done + left + ahead == 0)
                Expanded(child: _piece(Colors.white.withValues(alpha: .07)))
              else
                for (final (min, color) in bar)
                  if (min > 0) Expanded(flex: min, child: Padding(padding: const EdgeInsets.only(right: 2), child: _piece(color))),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _piece(Color c) => Container(height: 8, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)));
}

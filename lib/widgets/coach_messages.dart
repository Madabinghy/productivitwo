import 'dart:async';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/utils/coach_messages.dart';
import 'package:productivitwo_v1/widgets/coach_step_card.dart' show kCoachAccent;

/// En tête d'Aujourd'hui : le dernier message du coach pas encore lu, en entier. Aucun module à allumer.
class CoachMessageCard extends StatefulWidget {
  /// « Tous ses messages » = « Mon coach ».
  final VoidCallback onOpen;

  /// Tests ; null = Firestore.
  final Stream<List<CoachMessage>>? stream;
  final Future<void> Function(String id)? onRead;
  const CoachMessageCard({super.key, required this.onOpen, this.stream, this.onRead});

  @override
  State<CoachMessageCard> createState() => _CoachMessageCardState();
}

class _CoachMessageCardState extends State<CoachMessageCard> {
  late final StreamSubscription<List<CoachMessage>> _sub;
  List<CoachMessage> _all = const [];

  @override
  void initState() {
    super.initState();
    _sub = (widget.stream ?? FirestoreSync().streamCoachMessages()).listen((l) {
      if (mounted) setState(() => _all = l);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final unread = unreadCoachMessages(_all, now);
    if (unread.isEmpty) return const SizedBox.shrink();
    final m = unread.first;
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('coach-message'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: kCoachAccent.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kCoachAccent.withValues(alpha: .45), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${m.coachName.toUpperCase()} · TON COACH',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: kCoachAccent)),
        const SizedBox(height: 8),
        Text(m.text, style: TextStyle(fontSize: 16, height: 1.4, color: cs.onSurface)),
        const SizedBox(height: 6),
        Text(coachMessageWhen(m.createdAt, now), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        Wrap(spacing: 4, children: [
          TextButton(
            key: const ValueKey('coach-message-read'),
            onPressed: () => (widget.onRead ?? FirestoreSync().markCoachMessageRead)(m.id),
            child: const Text('J’ai lu'),
          ),
          TextButton(
            key: const ValueKey('coach-message-all'),
            onPressed: widget.onOpen,
            child: Text(unread.length > 1 ? 'Voir les ${unread.length} messages ›' : 'Tous ses messages ›'),
          ),
        ]),
      ]),
    );
  }
}

/// « Mon coach » : ses messages, du plus récent au plus ancien. Les afficher les marque lus.
class CoachMessagesSection extends StatefulWidget {
  final Stream<List<CoachMessage>>? stream;
  final Future<void> Function(String id)? onRead;
  const CoachMessagesSection({super.key, this.stream, this.onRead});

  @override
  State<CoachMessagesSection> createState() => _CoachMessagesSectionState();
}

class _CoachMessagesSectionState extends State<CoachMessagesSection> {
  static const _short = 5;
  late final StreamSubscription<List<CoachMessage>> _sub;
  final Set<String> _new = {};
  List<CoachMessage> _shown = const [];
  bool _allOpen = false;

  @override
  void initState() {
    super.initState();
    _sub = (widget.stream ?? FirestoreSync().streamCoachMessages()).listen(_onMessages, onError: (_) {});
  }

  void _onMessages(List<CoachMessage> all) {
    if (!mounted) return;
    setState(() => _shown = visibleCoachMessages(all, DateTime.now()));
    for (final m in _shown.where((m) => m.unread)) {
      if (_new.add(m.id)) unawaited((widget.onRead ?? FirestoreSync().markCoachMessageRead)(m.id));
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_shown.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final list = _allOpen ? _shown : _shown.take(_short).toList();
    return Column(key: const ValueKey('coach-messages'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 18),
      Text('SES MESSAGES',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: cs.onSurfaceVariant)),
      for (final m in list)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _new.contains(m.id)
                ? kCoachAccent.withValues(alpha: .10)
                : cs.surfaceContainerHighest.withValues(alpha: .35),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                '${m.coachName} · ${coachMessageWhen(m.createdAt, now)}${_new.contains(m.id) ? ' · nouveau' : ''}',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(m.text, style: TextStyle(fontSize: 14.5, height: 1.4, color: cs.onSurface)),
          ]),
        ),
      if (_shown.length > _short && !_allOpen)
        TextButton(
          onPressed: () => setState(() => _allOpen = true),
          child: Text('Voir les ${_shown.length - _short} plus anciens'),
        ),
    ]);
  }
}

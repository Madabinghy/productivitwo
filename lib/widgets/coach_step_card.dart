import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:productivitwo_v1/coach_link_api.dart';
import 'package:productivitwo_v1/utils/coach_invite.dart';

const kCoachAccent = Color(0xFF7FD1AE);

/// En tête d'Aujourd'hui, ce qui reste à faire avec son coach : répondre à l'invitation, relier ce compte, choisir ce
/// qu'on partage. Une lecture par lancement ; invisible sans coach ou quand tout est fait.
class CoachStepCard extends StatefulWidget {
  final VoidCallback onOpen;

  /// Lecture du lien (tests) ; null = le serveur.
  final Future<(CoachStep, String)?> Function()? read;
  const CoachStepCard({super.key, required this.onOpen, this.read});

  @override
  State<CoachStepCard> createState() => _CoachStepCardState();
}

class _CoachStepCardState extends State<CoachStepCard> {
  (CoachStep, String)? _step;

  @override
  void initState() {
    super.initState();
    coachLinkChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    coachLinkChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    (CoachStep, String)? step;
    try {
      step = await (widget.read ?? _read)();
    } catch (_) {
      return; // hors connexion : on ne montre rien, on relira au prochain lancement
    }
    if (mounted) setState(() => _step = step);
  }

  static Future<(CoachStep, String)?> _read() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || await CoachInviteStore.isLater(DateTime.now())) return null;
    final stored = await CoachInviteStore.load();
    if (stored == null && user.isAnonymous) return null;
    final invite = stored == null ? null : await coacheeCall({'action': 'invitePreview', ...stored.params});
    final link = user.isAnonymous ? null : await coacheeCall({'action': 'getLink'});
    final step = coachStepOf(invite: invite, link: link);
    if (step == null) return null;
    return (step, (invite?['coachName'] ?? link?['coachName'] ?? 'Ton coach') as String);
  }

  @override
  Widget build(BuildContext context) {
    final step = _step;
    if (step == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final (what, name) = step;
    final (title, body, button) = switch (what) {
      CoachStep.answer => (
          '$name te propose de t’accompagner',
          'Accepter ne partage rien : tu choisis ensuite ce que tu montres.',
          'Voir l’invitation'
        ),
      CoachStep.connect => (
          'Relie ton app à $name',
          'Tu as accepté son accompagnement. Il reste à relier ce compte.',
          'Relier mon compte'
        ),
      CoachStep.share => (
          'Choisis ce que $name peut voir',
          'Le lien est actif, mais ton coach ne voit encore rien.',
          'Choisir ce que je partage'
        ),
    };
    return Container(
      key: const ValueKey('coach-step'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCoachAccent.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kCoachAccent.withValues(alpha: .45), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('TON COACH',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: kCoachAccent)),
        const SizedBox(height: 8),
        Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.25, color: cs.onSurface)),
        const SizedBox(height: 6),
        Text(body, style: TextStyle(fontSize: 13, height: 1.35, color: cs.onSurfaceVariant)),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('coach-step-open'),
          style: FilledButton.styleFrom(
              backgroundColor: kCoachAccent, foregroundColor: const Color(0xFF07261B), minimumSize: const Size.fromHeight(48)),
          onPressed: widget.onOpen,
          child: Text(button, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        Center(
          child: TextButton(
            key: const ValueKey('coach-step-later'),
            onPressed: () {
              CoachInviteStore.later(DateTime.now());
              setState(() => _step = null);
            },
            child: const Text('Plus tard'),
          ),
        ),
      ]),
    );
  }
}

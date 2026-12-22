import 'package:flutter/material.dart';

/// Le contrat du coaché dans la console : tout est composé et filtré par le
/// serveur (`functions/src/coach_contract.ts`), l'écran ne fait qu'afficher.

String coachMinutes(num min) {
  final m = min.round();
  if (m < 60) return '$m min';
  return m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${'${m % 60}'.padLeft(2, '0')}';
}

/// « 3 h sur 5 h » · « 4 / 7 » · « tenu » quand le temps n'est pas partagé.
String coachEngagementValue(Map<String, dynamic> e) {
  final done = e['done'], target = e['target'];
  if (done is! num || target is! num) return e['kept'] == true ? 'tenu' : 'en retard';
  return e['kind'] == 'time' ? '${coachMinutes(done)} sur ${coachMinutes(target)}' : '$done / $target';
}

/// État d'un objectif : le résultat d'abord s'il est mesuré, sinon le temps investi.
({String label, Color color}) coachObjectiveState(Map<String, dynamic> o) {
  final result = o['resultStatus'];
  final status = result == null || result == 'unknown' ? o['meansStatus'] : result;
  return switch (status) {
    'ahead' => (label: 'en avance', color: const Color(0xFF5FD39A)),
    'onTrack' => (label: 'au rythme', color: const Color(0xFF5FD39A)),
    'behind' => (label: 'en retard', color: const Color(0xFFF2B45A)),
    _ => (label: 'pas encore mesuré', color: const Color(0xFF9AA8A2)),
  };
}

class CoachObjectiveCard extends StatelessWidget {
  final Map<String, dynamic> objective;
  const CoachObjectiveCard(this.objective, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final state = coachObjectiveState(objective);
    final end = (objective['endDate'] as String?)?.split('-').reversed.join('/');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(.12)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text('${objective['title']}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Text(state.label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: state.color)),
        ]),
        if (end != null || objective['rush'] == true)
          Text([if (objective['rush'] == true) 'rush', if (end != null) 'jusqu’au $end'].join(' · '),
              style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(.5))),
        for (final l in (objective['lines'] as List?) ?? const [])
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('$l', style: TextStyle(fontSize: 13, height: 1.35, color: cs.onSurface.withOpacity(.75))),
          ),
      ]),
    );
  }
}

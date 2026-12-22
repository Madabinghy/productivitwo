/// Le lien avec un coach, côté coaché (logique pure) : invitation reçue par lien ou par code, état du lien, et la carte
/// à montrer en tête d'Aujourd'hui. Le serveur décide (`functions/src/coach_link.ts`), l'app affiche.
library;

/// Invitation en attente : le jeton du lien, ou le code recopié.
class CoachInvite {
  final String token;
  final String code;
  const CoachInvite.link(this.token) : code = '';
  const CoachInvite.code(this.code) : token = '';

  Map<String, dynamic> get params => token.isNotEmpty ? {'token': token} : {'code': code};

  /// Forme gardée sur l'appareil.
  String get stored => token.isNotEmpty ? 't:$token' : 'c:$code';

  static CoachInvite? parse(String? stored) => switch (stored) {
        final s? when s.startsWith('t:') && s.length > 2 => CoachInvite.link(s.substring(2)),
        final s? when s.startsWith('c:') && s.length > 2 => CoachInvite.code(s.substring(2)),
        _ => null,
      };

  /// `com.madabinghy.productivitwo://coach?token=…`
  static CoachInvite? fromLink(Uri uri) {
    final t = (uri.queryParameters['token'] ?? '').trim();
    return uri.host == 'coach' && RegExp(r'^[A-Za-z0-9-]{16,64}$').hasMatch(t) ? CoachInvite.link(t) : null;
  }
}

/// « abcd efgh » → « ABCDEFGH » ; null si ce n'est pas un code de 8 caractères.
String? cleanInviteCode(String raw) {
  final s = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return s.length == 8 ? s : null;
}

/// Pourquoi l'invitation n'a pas abouti, en clair.
String coachRefusalText(String? reason) => switch (reason) {
      'invalid_invite' => 'Cette invitation n’est plus valable. Demande un nouveau lien à ton coach.',
      'sign_in_required' => 'Connecte-toi d’abord : ton coach est relié à ton compte.',
      'already_linked' =>
        'Cette invitation est déjà utilisée par un autre compte. Connecte-toi avec ce compte, ou demande un nouveau lien à ton coach.',
      'other_coach' => 'Tu as déjà un coach. Coupe d’abord ce lien avant d’en accepter un autre.',
      _ => 'Ça n’a pas marché. Réessaie dans un instant.',
    };

/// Ce que la carte « Ton coach » d'Aujourd'hui demande de faire.
enum CoachStep {
  /// Répondre à l'invitation.
  answer,

  /// Lien accepté sur le web : relier ce compte.
  connect,

  /// Lien actif, rien de partagé : choisir les domaines.
  share,
}

/// L'étape qui reste, d'après l'invitation gardée ([invite] = réponse d'aperçu) et le lien connu ([link]).
CoachStep? coachStepOf({Map<String, dynamic>? invite, Map<String, dynamic>? link}) {
  if (invite != null && invite['ok'] == true) {
    final granted = invite['consent'] == 'granted';
    if (!granted) return CoachStep.answer;
    if (invite['mine'] != true) return CoachStep.connect;
  }
  if (link == null || link['linked'] != true) return null;
  if (link['consent'] == 'pending') return CoachStep.answer;
  if (link['consent'] != 'granted') return null;
  final ids = (link['sharing'] as Map?)?['domainIds'];
  return ids is List && ids.isNotEmpty ? null : CoachStep.share;
}

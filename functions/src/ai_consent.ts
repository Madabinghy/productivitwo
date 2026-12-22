/** Accord donné dans l'app (`data/meta.aiConsent`) pour l'envoi de données à
 *  l'IA (Anthropic) — sans réponse, c'est non. Voir `lib/ai_consent.dart`. */
export function aiConsentGiven(meta: Record<string, unknown> | undefined): boolean {
  const c = meta?.aiConsent as { granted?: unknown } | undefined;
  return c?.granted === true;
}

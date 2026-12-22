"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.aiConsentGiven = aiConsentGiven;
/** Accord donné dans l'app (`data/meta.aiConsent`) pour l'envoi de données à
 *  l'IA (Anthropic) — sans réponse, c'est non. Voir `lib/ai_consent.dart`. */
function aiConsentGiven(meta) {
    const c = meta === null || meta === void 0 ? void 0 : meta.aiConsent;
    return (c === null || c === void 0 ? void 0 : c.granted) === true;
}
//# sourceMappingURL=ai_consent.js.map
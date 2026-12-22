/**
 * Règles des notifications push ORION / coach (2026-10-30). Pures.
 */

/** Titre selon l'expéditeur : un coach signe de son nom, ORION reste ORION. */
export type PushSender = "coach" | "coach_alert" | "orion";

export function pushTitleFor(sender: PushSender | undefined, characterName?: string): string {
  const name = (characterName ?? "").trim();
  if (sender === "coach" || sender === "coach_alert") return `🎓 ${name || "Ton coach"}`;
  return `◉ ${name || "ORION"}`;
}

/** Données du push. Le `type` ne change pas : une app d'avant ouvre toujours Orion. */
export function pushData(sender: PushSender | undefined): Record<string, string> {
  return { type: "orion_message", sender: sender ?? "orion" };
}

/** Un message daté d'un jour à venir ne part pas tout de suite (il s'affiche le jour venu dans l'app). */
export function shouldPushNow(targetDate: string, todayYmd: string): boolean {
  return targetDate <= todayYmd;
}

/** Interrupteur « Messages ORION / coach » : absent = activé. */
export function pushAllowed(config: Record<string, unknown> | undefined): boolean {
  return config?.pushEnabled !== false;
}

export function todayParis(d: Date = new Date()): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/Paris",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(d);
}

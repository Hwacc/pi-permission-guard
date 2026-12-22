import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { decide, LINK_NAME } from "./guard.mjs";

// Read through the same Symbol.for slot @gotgenes/pi-permission-system publishes into
// (docs/cross-extension-api.md): avoids a second copy of that package in node_modules.
const SESSION_SERVICES_KEY = Symbol.for("@gotgenes/pi-permission-system:session-services");

interface PermissionsServiceLike {
  registerAuthorizer?: (
    name: string,
    authorize: (details: unknown, query: unknown, log: unknown) => Promise<{ kind: string }>,
  ) => () => void;
}

function getService(sessionId: string): PermissionsServiceLike | undefined {
  const store = globalThis as Record<symbol, unknown>;
  const services = store[SESSION_SERVICES_KEY];
  if (!(services instanceof Map)) return undefined;
  return services.get(sessionId) as PermissionsServiceLike | undefined;
}

export default function allowBenignFloor(pi: ExtensionAPI): void {
  const disposers = new Map<string, () => void>();

  pi.events.on("permissions:ready", (data: unknown) => {
    const sessionId = (data as { sessionId?: string | null } | undefined)?.sessionId;
    if (!sessionId || disposers.has(sessionId)) return;
    const service = getService(sessionId);
    if (!service?.registerAuthorizer) return;
    try {
      disposers.set(
        sessionId,
        service.registerAuthorizer(LINK_NAME, async (details) => decide(details)),
      );
    } catch {
      // a duplicate registration for this session stays with the first link
    }
  });

  pi.on("session_shutdown", () => {
    for (const dispose of disposers.values()) dispose();
    disposers.clear();
  });
}

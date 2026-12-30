// Sends one notification through Apple.
// https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns
export type Key = { id: string; pem: string };
/** Apple's new keys work with only one of its two services: "sandbox" is for apps installed from Xcode */
export type Keys = { team: string; production?: Key; sandbox?: Key };
export type Push = {
  id: string; token: string; sandbox: boolean | null; title: string; body: string;
  trip: string; page: string; payment: string | null; replaces: string | null;
};
/** "gone": the app isn't on that phone anymore. "later": worth another try. */
export type Result = { state: "sent" | "gone" | "refused" | "later"; sandbox?: boolean; why?: string };

const APP = "com.roopesh.togetherwhere";
const HOST = { production: "https://api.push.apple.com", sandbox: "https://api.sandbox.push.apple.com" };

const base64 = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const part = (value: unknown) => base64(new TextEncoder().encode(JSON.stringify(value)));

/** A pass, signed with our key, that Apple takes for an hour */
export async function pass(team: string, key: Key, now = Date.now()): Promise<string> {
  // The key may be stored on one line, with \n written out
  const body = key.pem.replaceAll("\\n", "\n").replace(/-----[^-]+-----/g, "").replace(/\s/g, "");
  const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  const signer = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const text = `${part({ alg: "ES256", kid: key.id })}.${part({ iss: team, iat: Math.floor(now / 1000) })}`;
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, signer, new TextEncoder().encode(text));
  return `${text}.${base64(new Uint8Array(signature))}`;
}

// Apple wants the same pass used for at least 20 minutes
const passes = new Map<string, { text: string; made: number }>();
async function currentPass(team: string, key: Key): Promise<string> {
  const kept = passes.get(key.id);
  if (kept && Date.now() - kept.made < 40 * 60_000) return kept.text;
  const text = await pass(team, key);
  passes.set(key.id, { text, made: Date.now() });
  return text;
}

export function payload(push: Push) {
  return {
    aps: {
      alert: { title: push.title, body: push.body },
      sound: "default",
      "thread-id": push.trip,
      category: push.payment ? "payment" : "trip",
    },
    trip: push.trip,
    page: push.page,
    ...(push.payment && { payment: push.payment }),
  };
}

async function ask(service: "production" | "sandbox", team: string, key: Key, push: Push): Promise<{ status: number; reason: string }> {
  const answer = await fetch(`${HOST[service]}/3/device/${push.token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${await currentPass(team, key)}`,
      "apns-topic": APP,
      "apns-push-type": "alert",
      "apns-priority": "10",
      "apns-expiration": String(Math.floor(Date.now() / 1000) + 86_400),
      // The same on every try, so that a second one doesn't show twice
      "apns-collapse-id": push.replaces ?? push.id,
    },
    body: JSON.stringify(payload(push)),
    signal: AbortSignal.timeout(10_000),
  });
  if (answer.ok) { await answer.body?.cancel(); return { status: 200, reason: "" }; }
  const { reason } = await answer.json().catch(() => ({}));
  return { status: answer.status, reason: reason ?? "" };
}

/** Tries the service that worked for this phone before. For a new phone, one and then the other. */
export async function send(keys: Keys, push: Push): Promise<Result> {
  const all = ["production", "sandbox"] as const;
  const order = push.sandbox === null ? all : push.sandbox ? [all[1], all[0]] : all;
  let wrong = 0, why = "";
  for (const service of order) {
    const key = keys[service];
    if (!key) continue;
    let answer;
    try { answer = await ask(service, keys.team, key, push); } catch (error) { return { state: "later", why: String(error) }; }
    if (answer.status === 200) return { state: "sent", sandbox: service === "sandbox" };
    why = `${service} ${answer.status} ${answer.reason}`;
    if (answer.reason === "BadDeviceToken") { wrong += 1; continue; }   // a phone of the other service
    if (answer.status === 410) return { state: "gone", why };
    return { state: answer.status === 429 || answer.status >= 500 || answer.reason === "ExpiredProviderToken" ? "later" : "refused", why };
  }
  // Only sure when both were asked
  return { state: wrong === 2 ? "gone" : "refused", why: why || "no key" };
}

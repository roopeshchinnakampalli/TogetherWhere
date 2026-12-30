// Runs against a stand-in for Apple: deno test supabase/functions/notify
import { type Keys, pass, payload, type Push, send } from "./apns.ts";

const same = (a: unknown, b: unknown) => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${JSON.stringify(a)} is not ${JSON.stringify(b)}`); };

const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
const pem = btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey))));
const keys: Keys = { team: "TEAM", production: { id: "PROD", pem }, sandbox: { id: "SAND", pem: `-----BEGIN PRIVATE KEY-----\\n${pem}\\n-----END PRIVATE KEY-----` } };
const push: Push = { id: "1", token: "abc", sandbox: null, title: "Lake days", body: "Dev says they paid you back.", trip: "t", page: "settle", payment: "p", replaces: null };

/** Answers as Apple would, and keeps the addresses that were asked */
function apple(answers: Record<string, [number, string?]>) {
  const asked: string[] = [];
  globalThis.fetch = ((url: string) => {
    const host = new URL(url).host;
    asked.push(host);
    const [status, reason] = answers[host.includes("sandbox") ? "sandbox" : "production"];
    return Promise.resolve(new Response(status === 200 ? null : JSON.stringify({ reason }), { status }));
  }) as typeof fetch;
  return asked;
}

Deno.test("the pass is signed with our key", async () => {
  const [head, claims, signature] = (await pass("TEAM", keys.production!, 1_800_000_000_000)).split(".");
  const read = (s: string) => atob(s.replaceAll("-", "+").replaceAll("_", "/"));
  same(JSON.parse(read(head)), { alg: "ES256", kid: "PROD" });
  same(JSON.parse(read(claims)), { iss: "TEAM", iat: 1_800_000_000 });
  same(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, pair.publicKey,
    Uint8Array.from(read(signature), (c) => c.charCodeAt(0)), new TextEncoder().encode(`${head}.${claims}`)), true);
});

Deno.test("only a payment can be answered", () => {
  same(payload(push).aps.category, "payment");
  same(payload({ ...push, payment: null }).aps.category, "trip");
  same("payment" in payload({ ...push, payment: null }), false);
});

Deno.test("a new phone is looked for in both services", async () => {
  const asked = apple({ production: [400, "BadDeviceToken"], sandbox: [200] });
  same(await send(keys, push), { state: "sent", sandbox: true });
  same(asked.length, 2);
});

Deno.test("a known phone goes straight to its own", async () => {
  const asked = apple({ production: [500], sandbox: [200] });
  same((await send(keys, { ...push, sandbox: true })).state, "sent");
  same(asked, ["api.sandbox.push.apple.com"]);
});

Deno.test("a phone is forgotten only when that's certain", async () => {
  apple({ production: [400, "BadDeviceToken"], sandbox: [400, "BadDeviceToken"] });
  same((await send(keys, push)).state, "gone");
  same((await send({ team: "TEAM", production: keys.production }, push)).state, "refused");
  apple({ production: [410, "Unregistered"], sandbox: [200] });
  same((await send(keys, push)).state, "gone");
});

Deno.test("busy means later, a wrong key doesn't", async () => {
  apple({ production: [503, "ServiceUnavailable"], sandbox: [200] });
  same((await send(keys, push)).state, "later");
  apple({ production: [403, "InvalidProviderToken"], sandbox: [200] });
  same((await send(keys, push)).state, "refused");
});

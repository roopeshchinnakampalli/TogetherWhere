// Runs against a stand-in for Apple: deno test supabase/functions/revoke-apple
import { clientSecret, revoke } from "./apple.ts";

const same = (a: unknown, b: unknown) => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${JSON.stringify(a)} is not ${JSON.stringify(b)}`); };
const read = (text: string) => Uint8Array.from(atob(text.replaceAll("-", "+").replaceAll("_", "/")), (c) => c.charCodeAt(0));

const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]) as CryptoKeyPair;
const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
const pem = `-----BEGIN PRIVATE KEY-----\\n${btoa(String.fromCharCode(...der))}\\n-----END PRIVATE KEY-----`;
const keys = { team: "TEAM", key: "KEY", pem };

Deno.test("the pass is signed with our key and says who we are", async () => {
  const [head, body, signature] = (await clientSecret(keys, 1_000_000)).split(".");
  same(JSON.parse(new TextDecoder().decode(read(head))), { alg: "ES256", kid: "KEY" });
  same(JSON.parse(new TextDecoder().decode(read(body))), { iss: "TEAM", iat: 1000, exp: 1300, aud: "https://appleid.apple.com", sub: "com.roopesh.togetherwhere" });
  same(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, pair.publicKey, read(signature), new TextEncoder().encode(`${head}.${body}`)), true);
});

/** Apple, answering these in turn. Gives back what it was sent. */
async function withApple(answers: Response[], work: () => Promise<void>) {
  const real = globalThis.fetch, sent: string[][] = [];
  globalThis.fetch = (url, init) => {
    const form = init!.body as URLSearchParams;
    sent.push([String(url), form.get("code") ?? form.get("token") ?? ""]);
    return Promise.resolve(answers.shift()!);
  };
  try { await work(); } finally { globalThis.fetch = real; }
  return sent;
}

Deno.test("the code becomes a token, which is given up", async () => {
  const sent = await withApple([Response.json({ refresh_token: "r1" }), new Response(null)], () => revoke(keys, "c1"));
  same(sent, [["https://appleid.apple.com/auth/token", "c1"], ["https://appleid.apple.com/auth/revoke", "r1"]]);
});

Deno.test("a refusal from Apple is an error", async () => {
  let said = "";
  await withApple([Response.json({ error: "invalid_grant" }, { status: 400 })], () => revoke(keys, "old").catch((e) => { said = e.message; }));
  same(said, "/auth/token 400 invalid_grant");
});

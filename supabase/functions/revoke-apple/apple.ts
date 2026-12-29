// Talks to Apple. https://developer.apple.com/documentation/signinwithapplerestapi/revoke-tokens
export type Keys = { team: string; key: string; pem: string };

const APP = "com.roopesh.togetherwhere";
const APPLE = "https://appleid.apple.com";

const base64 = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const part = (value: unknown) => base64(new TextEncoder().encode(JSON.stringify(value)));

/** A short-lived pass, signed with our key, that proves to Apple who is asking */
export async function clientSecret({ team, key, pem }: Keys, now = Date.now()): Promise<string> {
  // The key may be stored on one line, with \n written out
  const body = pem.replaceAll("\\n", "\n").replace(/-----[^-]+-----/g, "").replace(/\s/g, "");
  const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  const signer = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const iat = Math.floor(now / 1000);
  const text = `${part({ alg: "ES256", kid: key })}.${part({ iss: team, iat, exp: iat + 300, aud: APPLE, sub: APP })}`;
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, signer, new TextEncoder().encode(text));
  return `${text}.${base64(new Uint8Array(signature))}`;
}

async function ask(path: string, form: Record<string, string>): Promise<Response> {
  const answer = await fetch(APPLE + path, { method: "POST", body: new URLSearchParams(form), signal: AbortSignal.timeout(10_000) });
  if (!answer.ok) {
    const { error } = await answer.json().catch(() => ({}));
    throw new Error(`${path} ${answer.status} ${error ?? ""}`);
  }
  return answer;
}

/** Trades the code from a fresh sign-in for a token, then gives that token up, which ends the app's access */
export async function revoke(keys: Keys, code: string): Promise<void> {
  const us = { client_id: APP, client_secret: await clientSecret(keys) };
  const { refresh_token } = await (await ask("/auth/token", { ...us, code, grant_type: "authorization_code" })).json();
  if (typeof refresh_token !== "string") throw new Error("/auth/token gave no refresh token");
  await ask("/auth/revoke", { ...us, token: refresh_token, token_type_hint: "refresh_token" });
}

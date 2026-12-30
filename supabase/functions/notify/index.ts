// Sends the notifications that are waiting in the database. The database calls this itself, with a
// key that only the two of them know, so nobody else can start it. What to say to whom is decided
// in the migration "push_notifications".
//
// Secrets needed: APPLE_TEAM_ID, and one or both of these pairs, where the key is the text of the .p8 file:
//   APNS_KEY_ID and APNS_PRIVATE_KEY                   for the App Store and TestFlight ("Production")
//   APNS_SANDBOX_KEY_ID and APNS_SANDBOX_PRIVATE_KEY   for apps installed from Xcode ("Sandbox")
import { createClient } from "@supabase/supabase-js";
import { type Key, type Push, type Result, send } from "./apns.ts";

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")!).default,
  { auth: { persistSession: false, autoRefreshToken: false } },
);
const refuse = (error: string, status: number) => Response.json({ error }, { status });

function key(name: string): Key | undefined {
  const id = Deno.env.get(`${name}_KEY_ID`)?.trim(), pem = Deno.env.get(`${name}_PRIVATE_KEY`);
  return id && pem ? { id, pem } : undefined;
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return refuse("not_allowed", 405);
  const word = request.headers.get("x-push-key");
  if (!word) return refuse("not_allowed", 401);
  const team = Deno.env.get("APPLE_TEAM_ID")?.trim(), production = key("APNS"), sandbox = key("APNS_SANDBOX");
  if (!team || !(production || sandbox)) {
    console.error("notify: a secret is missing");
    return refuse("not_set_up", 503);
  }
  const { data, error } = await db.rpc("claim_pushes", { p_key: word });
  if (error) {
    if (error.message.includes("not_allowed")) return refuse("not_allowed", 401);
    console.error("claim_pushes", error.code);
    return refuse("failed", 500);
  }
  const pushes = data as Push[];
  const results: [Push, Result][] = [];
  // A few at a time
  for (let i = 0; i < pushes.length; i += 20) {
    results.push(...await Promise.all(pushes.slice(i, i + 20).map(async (p): Promise<[Push, Result]> =>
      [p, await send({ team, production, sandbox }, p).catch((e): Result => ({ state: "refused", why: String(e) }))])));
  }
  if (results.length) {
    const tokens = (test: (r: Result) => boolean) => [...new Set(results.filter(([, r]) => test(r)).map(([p]) => p.token))];
    const { error: unmarked } = await db.rpc("pushes_done", {
      p_ids: results.filter(([, r]) => r.state !== "later").map(([p]) => p.id),
      p_sandbox: tokens((r) => r.state === "sent" && r.sandbox === true),
      p_production: tokens((r) => r.state === "sent" && r.sandbox === false),
      p_gone: tokens((r) => r.state === "gone"),
    });
    if (unmarked) console.error("pushes_done", unmarked.code);
  }
  // Never who or what, only how it went
  const count = (state: string) => results.filter(([, r]) => r.state === state).length;
  for (const why of new Set(results.map(([, r]) => r.why).filter(Boolean))) console.error("apple", why);
  return Response.json({ sent: count("sent"), gone: count("gone"), refused: count("refused"), later: count("later") });
});

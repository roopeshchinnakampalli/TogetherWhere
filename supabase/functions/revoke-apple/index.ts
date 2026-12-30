// Ends the app's access to someone's Apple account, just before they delete their account here.
// The app asks Apple for a fresh code, so no Apple token is ever stored. The account is deleted
// even when this fails: Apple requires that.
//
// Secrets needed: APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY (the text of the .p8 file).
import { createClient } from "@supabase/supabase-js";
import { revoke } from "./apple.ts";

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")!).default,
  { auth: { persistSession: false, autoRefreshToken: false } },
);
const refuse = (error: string, status: number) => Response.json({ error }, { status });

Deno.serve(async (request) => {
  if (request.method !== "POST") return refuse("not_allowed", 405);
  const token = request.headers.get("Authorization")?.replace(/^Bearer /i, "") ?? "";
  const { data: { user } } = await db.auth.getUser(token);
  if (!user) return refuse("not_signed_in", 401);
  // A connected AI assistant has a token with a client_id. It only gets its own tools, in the "mcp" function.
  if (JSON.parse(atob(token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/"))).client_id) return refuse("not_allowed", 403);

  const { code } = await request.json().catch(() => ({}));
  if (typeof code !== "string" || !code || code.length > 1000) return refuse("not_allowed", 400);

  const team = Deno.env.get("APPLE_TEAM_ID"), key = Deno.env.get("APPLE_KEY_ID"), pem = Deno.env.get("APPLE_PRIVATE_KEY");
  if (!team || !key || !pem) {
    console.error("revoke-apple: a secret is missing");
    return refuse("not_set_up", 503);
  }
  try {
    await revoke({ team, key, pem }, code);
    return new Response(null, { status: 204 });
  } catch (error) {
    console.error("revoke-apple", String(error));
    return refuse("failed", 502);
  }
});

// Starts a matchmaker search and stores what Claude suggests. The app gets its answer straight
// away and watches match_searches for the result, which takes a minute or two.
//
// The database decides who may search and what is sent: start_match_search returns only answers
// from people who agreed to share them, without names. Secret needed: ANTHROPIC_API_KEY.
import Anthropic from "@anthropic-ai/sdk";
import { createClient } from "@supabase/supabase-js";
import { outOfCredits, type Search, suggest } from "./suggest.ts";

declare const EdgeRuntime: { waitUntil(work: Promise<unknown>): void };

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")!).default,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

// What the apps have words for. Anything else is our fault, and stays in the log.
const EXPECTED = [
  "not_a_member",
  "answer_first",
  "matchmaker_paused",
  "no_place",
  "already_searching",
  "no_searches_left",
  "too_many_today",
];
const refuse = (error: string, status: number) => Response.json({ error }, { status });

Deno.serve(async (request) => {
  if (request.method !== "POST") return refuse("not_allowed", 405);
  const token = request.headers.get("Authorization")?.replace(/^Bearer /i, "") ?? "";
  const { data: { user } } = await db.auth.getUser(token);
  if (!user) return refuse("not_signed_in", 401);
  // A connected AI assistant has a token with a client_id. It only gets its own tools, in the "mcp" function.
  if (JSON.parse(atob(token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/"))).client_id) return refuse("not_allowed", 403);

  const { trip, kind } = await request.json().catch(() => ({}));
  if (typeof trip !== "string" || !/^[0-9a-f-]{36}$/i.test(trip) || (kind !== "places" && kind !== "activities")) {
    return refuse("not_allowed", 400);
  }
  if (!Deno.env.get("ANTHROPIC_API_KEY")) return refuse("matchmaker_paused", 409);

  const { data, error } = await db.rpc("start_match_search", { p_user: user.id, p_trip: trip, p_kind: kind });
  if (error) {
    if (EXPECTED.includes(error.message)) return refuse(error.message, 409);
    console.error("start_match_search", error.code);
    return refuse("failed", 500);
  }
  EdgeRuntime.waitUntil(run(kind, data as Search));
  return Response.json({ search: data.search }, { status: 202 });
});

async function run(kind: "places" | "activities", search: Search) {
  try {
    // The whole function is stopped at 150 seconds, so stop first and say it failed
    const ideas = await suggest(new Anthropic(), kind, search, AbortSignal.timeout(130_000));
    const { error } = await db.rpc("finish_match_search", { p_search: search.search, p_ideas: ideas });
    if (error) throw new Error(`finish_match_search ${error.code}`);
  } catch (error) {
    // Only the kind of error: messages could repeat what people wrote
    console.error("search failed", error instanceof Anthropic.APIError ? `${error.status} ${error.type}` : String(error));
    const { error: unsaved } = await db.rpc("fail_match_search", { p_search: search.search, p_pause: outOfCredits(error) });
    if (unsaved) console.error("fail_match_search", unsaved.code);
  }
}

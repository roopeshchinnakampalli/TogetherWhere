// Emails support@togetherwhere.com that reports came in. The app calls this after sending one.
// It covers every report nobody was told about yet, so one that failed goes out with the next.
//
// Secret needed: RESEND_API_KEY (one that may only send is enough).
import { createClient } from "@supabase/supabase-js";

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")!).default,
  { auth: { persistSession: false, autoRefreshToken: false } },
);
const refuse = (error: string, status: number) => Response.json({ error }, { status });
const SUPPORT = "support@togetherwhere.com";

Deno.serve(async (request) => {
  if (request.method !== "POST") return refuse("not_allowed", 405);
  const token = request.headers.get("Authorization")?.replace(/^Bearer /i, "") ?? "";
  const { data: { user } } = await db.auth.getUser(token);
  if (!user) return refuse("not_signed_in", 401);

  const key = Deno.env.get("RESEND_API_KEY");
  if (!key) {
    console.error("report-alert: RESEND_API_KEY is missing");
    return refuse("not_set_up", 503);
  }
  const { data, error } = await db.rpc("reports_to_email");
  if (error) {
    console.error("reports_to_email", error.code);
    return refuse("failed", 500);
  }
  const { people, suggestions } = data as { people: string[]; suggestions: string[] };
  const ids = [...people, ...suggestions];
  if (!ids.length) return new Response(null, { status: 204 });

  const lines = [
    people.length && `${people.length} about a person: table "reports"`,
    suggestions.length && `${suggestions.length} about an AI suggestion: table "suggestion_reports"`,
  ].filter(Boolean);
  const sent = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from: `Togetherwhere <${SUPPORT}>`,
      to: [SUPPORT],
      subject: ids.length === 1 ? "New report in Togetherwhere" : `${ids.length} new reports in Togetherwhere`,
      text: `New reports to look at:\n\n${lines.join("\n")}\n\nThey are in the Supabase project, under Table Editor, newest last.\n\n${ids.join("\n")}`,
    }),
    signal: AbortSignal.timeout(10_000),
  }).catch(() => null);
  if (!sent?.ok) {
    console.error("resend", sent?.status ?? "no answer");
    return refuse("failed", 502);
  }
  const { error: unmarked } = await db.rpc("reports_emailed", { p_ids: ids });
  if (unmarked) console.error("reports_emailed", unmarked.code);
  return new Response(null, { status: 204 });
});

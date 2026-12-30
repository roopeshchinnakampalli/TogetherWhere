// Runs against a stand-in for Claude, so it costs nothing: deno test supabase/functions/matchmaker
import Anthropic from "@anthropic-ai/sdk";
import { outOfCredits, type Search, short, suggest } from "./suggest.ts";

const search: Search = {
  search: "s1",
  members: ["member-a", "member-b"],
  trip: { first_day: "2030-04-15", last_day: "2030-04-18", nights: 3, currency: "USD", group_size: 3, place: null },
  answers: [
    { person: 1, moods: ["Hiking"], leaving_from: "Boston", avoid: "" },
    { person: 2, moods: ["Beach"], leaving_from: "Chicago", avoid: "Boats" },
  ],
  already_suggested: ["Acadia"],
};
const place = (name: string, more = {}) => ({
  name, region: "Maine, United States", cover: "lake", cost_each: 410, good_to_know: "Cold nights.",
  reasons: [{ reason: "Long trails", people: [1, 1, 9] }], ...more,
});
const activity = (name: string, website: string | null) => ({
  name, town: "Beacon", duration: "2 hours", price: "Free", why: "Views.", on_dates: "Open every day.", website, cover: "city", people: [2],
});
const page = "https://example.com/open";
const results = "https://www.example.com/search?find_desc=Bars&find_loc=Here";
const answer = (ideas: unknown[]) => [
  { type: "server_tool_use", id: "t1", name: "web_search", input: {} },
  { type: "web_search_tool_result", tool_use_id: "t1", content: [{ type: "web_search_result", url: page, title: "x", encrypted_content: "x", page_age: null }, { type: "web_search_result", url: results, title: "x", encrypted_content: "x", page_age: null }] },
  { type: "text", text: "Looking.", citations: null },
  { type: "text", text: JSON.stringify({ ideas }), citations: null },
];

/** A Claude that streams these replies in turn, and keeps what it was sent. */
function standIn(...replies: { content?: unknown[]; stop?: string; status?: number; error?: unknown }[]) {
  // deno-lint-ignore no-explicit-any
  const sent: any[] = [];
  const claude = new Anthropic({
    apiKey: "test",
    maxRetries: 0,
    fetch: (_url, init) => {
      sent.push(JSON.parse(String(init?.body)));
      const { content = [], stop = "end_turn", status, error } = replies[sent.length - 1];
      if (status) return Promise.resolve(Response.json({ type: "error", error }, { status }));
      const events = [
        { type: "message_start", message: { id: "m", type: "message", role: "assistant", model: "claude-sonnet-5-6", content: [], stop_reason: null, stop_sequence: null, usage: { input_tokens: 1, output_tokens: 1 } } },
        ...content.flatMap((content_block, index) => [{ type: "content_block_start", index, content_block }, { type: "content_block_stop", index }]),
        { type: "message_delta", delta: { stop_reason: stop, stop_sequence: null }, usage: { output_tokens: 9 } },
        { type: "message_stop" },
      ];
      const body = events.map((e) => `event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`).join("");
      return Promise.resolve(new Response(body, { headers: { "content-type": "text/event-stream" } }));
    },
  });
  return { claude, sent };
}
const signal = new AbortController().signal;
const same = (got: unknown, want: unknown) => {
  if (JSON.stringify(got) !== JSON.stringify(want)) throw new Error(`got ${JSON.stringify(got)}, wanted ${JSON.stringify(want)}`);
};
const failure = async (work: Promise<unknown>) => {
  try { await work; } catch (error) { return error; }
  throw new Error("it should have failed");
};

Deno.test("places: three new ones, with people turned back into members", async () => {
  const { claude, sent } = standIn({ content: answer([place("acadia"), place("Portland"), place("Camden", { cost_each: -5 }), place("Portland"), place("Bath"), place("Rockland")]) });
  const ideas = await suggest(claude, "places", search, signal);
  same(ideas.map((i) => i.name), ["Portland", "Camden", "Bath"]);
  same(ideas[0], { name: "Portland", region: "Maine, United States", cover: "lake", cost_cents: 41000, know: "Cold nights.", reasons: [{ text: "Long trails", members: ["member-a"] }] });
  same((ideas[1] as { cost_cents: number | null }).cost_cents, null);
  same(JSON.stringify(sent[0]).includes("member-"), false);
  same([sent[0].model, sent[0].output_config.effort], ["claude-sonnet-5-6", "medium"]);
});

Deno.test("things to do: links only to pages the search returned, never to search results", async () => {
  const { claude } = standIn({ content: answer([activity("A", page), activity("B", "https://made-up.example"), activity("C", null), activity("D", results)]) });
  const ideas = await suggest(claude, "activities", search, signal);
  same(ideas.map((i) => (i as { website: string | null }).website), [page, null, null, null]);
  same((ideas[0] as { members: string[] }).members, ["member-b"]);
});

Deno.test("a paused search carries on", async () => {
  const { claude, sent } = standIn({ content: answer([]).slice(0, 2), stop: "pause_turn" }, { content: answer([place("A"), place("B"), place("C")]) });
  same((await suggest(claude, "places", search, signal)).length, 3);
  same(sent[1].messages.map((m: { role: string }) => m.role), ["user", "assistant"]);
});

Deno.test("unusable answers fail and don't pause matching", async () => {
  for (const stop of ["refusal", "max_tokens", "schema_enforcement_failed"]) {
    same(outOfCredits(await failure(suggest(standIn({ content: answer([]), stop }).claude, "places", search, signal))), false);
  }
  same(outOfCredits(await failure(suggest(standIn({ content: answer([place("A")]) }).claude, "places", search, signal))), false);
  same(outOfCredits(await failure(suggest(standIn({ status: 429, error: { type: "rate_limit_error", message: "slow down" } }).claude, "places", search, signal))), false);
});

Deno.test("running out of credits pauses matching", async () => {
  same(outOfCredits(await failure(suggest(standIn({ status: 402, error: { type: "billing_error", message: "x" } }).claude, "places", search, signal))), true);
});

Deno.test("long text is cut at a word", () => same(short("one  two three", 9), "one two…"));

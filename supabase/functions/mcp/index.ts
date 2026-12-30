// The address people add to Claude, ChatGPT and other AI assistants to use their Togetherwhere trips there.
//
// Supabase Auth signs the person in and gives the assistant its token. Every tool runs one assistant_*
// function in the database as that person, and the database refuses that token everything else.
// People type https://www.togetherwhere.com/mcp, which the website passes on to here. MCP_URL is only for testing.
// No secrets, and no AI runs here: the person's own assistant does the thinking.
import { createMcpHandler } from "@modelcontextprotocol/server";
import { pipeline } from "@supabase/middleware";
import { fromSupabaseUrl, withOAuthProtectedResource, withSupabase } from "@supabase/server";
import { tripServer } from "./tools.ts";

const address = Deno.env.get("MCP_URL") ?? "https://www.togetherwhere.com/mcp";

Deno.serve(pipeline(
  [withOAuthProtectedResource({ resourceServer: address, authorizationServer: fromSupabaseUrl(Deno.env.get("SUPABASE_URL")!) }), withSupabase({ auth: "user" })],
  (request, { supabase }) =>
    createMcpHandler(
      () =>
        tripServer(async (name, args) => {
          // deno-lint-ignore no-explicit-any
          const { data, error } = await (supabase as any).rpc(name, args);
          return { data, error: error && { code: error.code, message: error.message } };
        }),
      // Only the kind of error: messages could repeat what people wrote
      { onerror: (error) => console.error("mcp", error.name) },
    ).fetch(request),
));

// Tells iPhones that invite links (/join/ABC234) open in the app when it's installed.
// Served at /.well-known/apple-app-site-association, see vercel.json.
//
// Kept in Vercel, never here: APPLE_TEAM_ID
export function GET() {
  const team = process.env.APPLE_TEAM_ID;
  if (!team) return new Response('Not set up', { status: 404 });
  return Response.json({
    applinks: { details: [{ appIDs: [`${team}.com.roopesh.togetherwhere`], components: [{ '/': '/join/??????' }] }] },
  });
}

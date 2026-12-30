# Togetherwhere

An iPhone and Android app that helps a group of friends plan a trip: invite everyone, agree on dates and a place, and split the costs. Togetherwhere keeps track of who owes what. It never moves money.

## What's here

- `supabase/migrations`: the database, including the rules on who can see and change what
- `supabase/tests`: checks for those rules
- `supabase/functions/matchmaker`: asks Claude for places and things to do
- `supabase/functions/notify`: sends notifications through Apple. Who hears about what is in the `push_notifications` migration
- `supabase/spots`: the places people can search for, and the script that makes the list
- `map`: the script that makes the world map inside both apps, and the map's style
- `website`: togetherwhere.com, as plain web pages. `vercel.json` says how it's served
- `api`: a small step on togetherwhere.com that forwards mail sent to support@togetherwhere.com
- `ios`: the iPhone app (SwiftUI, iOS 26 and later)
- `android`: the Android app (Kotlin and Jetpack Compose, Android 9 and later)

Every push builds and tests both apps on GitHub, and takes a picture of each screen with a made-up trip. The newest pictures are on the `iphone-screens` and `android-screens` branches.

## Build the iPhone app

You need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.45.1 or later.

```sh
brew install xcodegen
cd ios
cp Togetherwhere/Config/Secrets.example.xcconfig Togetherwhere/Config/Secrets.xcconfig   # then fill it in
xcodegen
open Togetherwhere.xcodeproj
```

Run `xcodegen` again whenever files are added or removed.

## Build the Android app

```sh
cd android
cp local.properties.example local.properties   # then fill it in
./gradlew installDebug
```

## Change the website

Edit the files in `website`. There's nothing to build. Vercel puts every branch on its own private preview, and whatever is on `main` goes live at togetherwhere.com.

Invite links look like `togetherwhere.com/join/ABC234`. The page shows the code and a button that opens the app.

## Set up sign-in

In Supabase, under Authentication, then Sign In / Providers:

- **Apple** (iPhone): switch it on and add `com.roopesh.togetherwhere` as a client ID.
- **Google** (Android): switch it on and add the web client ID that is also in `local.properties`. Google needs an Android client too, for `com.roopesh.togetherwhere` and each signing certificate.
- **Anonymous sign-ins**: only while testing with the debug apps' test button. Switch it off before launch.

## Try the screens without a server

Debug builds can show a made-up trip. On iPhone, add `-demo -screen dates` to the scheme's launch arguments. On Android, run `adb shell am start -n com.roopesh.togetherwhere/.MainActivity --es demo dates`.

## Test the database rules

You need Postgres 16 or later running locally. Pass your `psql` connection options:

```sh
supabase/tests/run_local.sh -h localhost -U postgres
```

This drops and recreates a local database called `togetherwhere_test`. It never touches the live project.

## Test the matchmaker

You need [Deno](https://deno.com). The tests use a stand-in for Claude, so they cost nothing.

```sh
cd supabase/functions/matchmaker && deno test --allow-env
```

The live function needs a Claude API key, saved in Supabase under Edge Functions, then Secrets, as `ANTHROPIC_API_KEY`. Until it is there, the apps say that matching is paused.

## Notifications

The database calls `notify` itself. The live project needs the function's address, once: `update private.push_setup set url = 'https://<project>.supabase.co/functions/v1/notify'`. The keys that the function needs from Apple are listed at the top of its `index.ts`.

## AI assistants (MCP)

The `mcp` function lets people use their trips from Claude, ChatGPT and other assistants. Supabase Auth's OAuth server signs them in, `website/connect.html` asks them to allow it, and `website/connections.html` disconnects it. An assistant's token only opens the `assistant_*` database functions: see `20261230210000_assistants.sql`, which must be live before the OAuth server is switched on. Every new table needs that file's `not_for_assistants` rule.

The live project needs, in this order: the migration, the `mcp`, `matchmaker` and `revoke-apple` functions, the secret `MCP_URL` set to `https://www.togetherwhere.com/mcp`, the website pages, the Services ID `com.roopesh.togetherwhere.web` added to the Apple provider's client IDs, then the OAuth server with dynamic registration, the site URL `https://www.togetherwhere.com` and the path `/connect`.

## Update the map or the place list

`map/build_map.py` and `supabase/spots/build_spots.py` say what they need at the top. After changing the place list, load it into the `spots` table:

```sql
\copy public.spots (name, region, lat, lon, rank, cover) from 'supabase/spots/spots.tsv'
```

The map is made from [Natural Earth](https://www.naturalearthdata.com) (public domain). Place names come from [GeoNames](https://www.geonames.org) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)) and Natural Earth. The apps draw the map with [MapLibre](https://maplibre.org).

## Secrets

This repository is public. Keys, signing files and passwords stay out of it.

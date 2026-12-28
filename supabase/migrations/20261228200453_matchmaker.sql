-- Trip matchmaker and things to do. Friends say what they are in the mood for, Claude suggests
-- three places, and once a place is picked, things to do there.
--
-- Nothing is sent to Claude for a person until they agree in the app. Their answer only exists
-- with that agreement, and deleting the answer withdraws it. Names, costs and votes are never sent.
-- The apps can only read these tables. Writing goes through the functions below, and the
-- "matchmaker" edge function is the only thing that talks to Claude.
-- Needs the place list ("spots") and the pin columns on places from the migration before this one.

alter table public.places
  add column cost_cents integer check (cost_cents between 0 and 100000000),  -- rough price for each person
  add column matched boolean not null default false;                         -- came from the matchmaker

create table public.match_answers (
  trip_id      uuid not null references public.trips (id) on delete cascade,
  member_id    uuid primary key,
  moods        text[] not null check (cardinality(moods) between 1 and 3 and moods <@ array
                 ['Beach','Hiking','Good food','City','Slow days','Nightlife','Nature','Adventure']),
  leaving_from text not null check (char_length(btrim(leaving_from)) between 1 and 60),
  avoid        text not null default '' check (char_length(avoid) <= 200),
  agreed_at    timestamptz not null default now(),   -- when they agreed to share it with Claude
  foreign key (member_id, trip_id) references public.trip_members (id, trip_id) on delete cascade
);
create index match_answers_trip_idx on public.match_answers (trip_id);

create table public.match_searches (
  id          uuid primary key default gen_random_uuid(),
  trip_id     uuid not null references public.trips (id) on delete cascade,
  kind        text not null check (kind in ('places', 'activities')),
  place_id    uuid,   -- for activities: the place they are for
  status      text not null default 'running' check (status in ('running', 'done', 'failed')),
  started_by  uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),
  finished_at timestamptz,
  foreign key (place_id, trip_id) references public.places (id, trip_id) on delete cascade
);
create index match_searches_trip_idx on public.match_searches (trip_id, created_at desc);
create index match_searches_person_idx on public.match_searches (started_by, created_at);
create index match_searches_place_idx on public.match_searches (place_id, trip_id);

create table public.place_ideas (
  id         uuid primary key default gen_random_uuid(),
  trip_id    uuid not null references public.trips (id) on delete cascade,
  search_id  uuid not null references public.match_searches (id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 60),
  region     text not null check (char_length(region) <= 60),
  cover      text not null,
  cost_cents integer check (cost_cents between 0 and 100000000),
  know       text not null check (char_length(know) <= 200),
  reasons    jsonb not null default '[]',   -- [{"text": "...", "members": ["<member id>"]}]
  lat        double precision check (lat between -90 and 90),
  lon        double precision check (lon between -180 and 180),
  position   integer not null,
  place_id   uuid,   -- set once somebody puts it in the vote
  foreign key (place_id, trip_id) references public.places (id, trip_id) on delete set null (place_id)
);
create index place_ideas_trip_idx on public.place_ideas (trip_id);
create index place_ideas_search_idx on public.place_ideas (search_id);
create index place_ideas_place_idx on public.place_ideas (place_id, trip_id);

create table public.activities (
  id         uuid primary key default gen_random_uuid(),
  trip_id    uuid not null references public.trips (id) on delete cascade,
  place_id   uuid not null,
  added_by   uuid,   -- empty when it was suggested by AI
  name       text not null check (char_length(btrim(name)) between 1 and 60),
  town       text not null default '' check (char_length(town) <= 60),
  duration   text not null default '' check (char_length(duration) <= 40),
  price      text not null default '' check (char_length(price) <= 40),
  why        text not null default '' check (char_length(why) <= 240),
  on_dates   text not null default '' check (char_length(on_dates) <= 240),
  website    text check (website ~ '^https://' and char_length(website) <= 500),
  cover      text not null default 'camping',
  fits       uuid[] not null default '{}',   -- the members it suits
  created_at timestamptz not null default now(),
  unique (id, trip_id),
  foreign key (place_id, trip_id) references public.places (id, trip_id) on delete cascade,
  foreign key (added_by, trip_id) references public.trip_members (id, trip_id) on delete cascade
);
create index activities_trip_idx on public.activities (trip_id);
create index activities_place_idx on public.activities (place_id, trip_id);
create index activities_added_by_idx on public.activities (added_by, trip_id);

create table public.activity_votes (
  trip_id     uuid not null,
  activity_id uuid not null,
  member_id   uuid not null,
  primary key (activity_id, member_id),
  foreign key (activity_id, trip_id) references public.activities (id, trip_id) on delete cascade,
  foreign key (member_id, trip_id) references public.trip_members (id, trip_id) on delete cascade
);
create index activity_votes_trip_idx on public.activity_votes (trip_id);
create index activity_votes_member_idx on public.activity_votes (member_id, trip_id);

-- What people reported. We read these in the Supabase dashboard.
create table public.suggestion_reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid references public.profiles (id) on delete set null,
  suggestion  jsonb not null,
  created_at  timestamptz not null default now()
);
create index suggestion_reports_reporter_idx on public.suggestion_reports (reporter_id);

-- One row. "paused_until" is set when the credits run out; "monthly_searches" is our own ceiling.
create table private.matchmaker (
  only_row         boolean primary key default true check (only_row),
  paused_until     timestamptz,
  monthly_searches integer not null default 300
);
insert into private.matchmaker default values;

-- ---------------------------------------------------------------------------
-- Security rules
-- ---------------------------------------------------------------------------

alter table public.match_answers      enable row level security;
alter table public.match_searches     enable row level security;
alter table public.place_ideas        enable row level security;
alter table public.activities         enable row level security;
alter table public.activity_votes     enable row level security;
alter table public.suggestion_reports enable row level security;
alter table private.matchmaker        enable row level security;

revoke all on public.match_answers, public.match_searches, public.place_ideas, public.activities,
  public.activity_votes, public.suggestion_reports from anon, authenticated;

-- Friends see each other's moods. Where someone leaves from and what they avoid stays theirs:
-- those columns are not granted, and my_match_answer() returns only your own.
grant select (trip_id, member_id, moods) on public.match_answers to authenticated;
grant select on public.match_searches, public.place_ideas, public.activities, public.activity_votes to authenticated;
grant insert (trip_id, activity_id, member_id), delete on public.activity_votes to authenticated;
grant delete on public.activities to authenticated;

create policy match_answers_read on public.match_answers for select to authenticated using (private.is_member(trip_id));
create policy match_searches_read on public.match_searches for select to authenticated using (private.is_member(trip_id));
create policy place_ideas_read on public.place_ideas for select to authenticated using (private.is_member(trip_id));
create policy activities_read on public.activities for select to authenticated using (private.is_member(trip_id));
create policy activities_remove on public.activities for delete to authenticated
  using (added_by = private.my_member(trip_id) or private.is_organizer(trip_id));
create policy activity_votes_read on public.activity_votes for select to authenticated using (private.is_member(trip_id));
create policy activity_votes_add on public.activity_votes for insert to authenticated
  with check (member_id = private.my_member(trip_id));
create policy activity_votes_remove on public.activity_votes for delete to authenticated
  using (member_id = private.my_member(trip_id));

-- ---------------------------------------------------------------------------
-- Answers
-- ---------------------------------------------------------------------------

-- Saving is the agreement: the apps call this only after "Agree and share".
create function public.save_match_answer(p_trip uuid, p_moods text[], p_from text, p_avoid text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.my_member(p_trip);
begin
  if me is null then raise exception 'not_a_member'; end if;
  insert into public.match_answers (trip_id, member_id, moods, leaving_from, avoid)
    values (p_trip, me, p_moods, btrim(p_from), btrim(coalesce(p_avoid, '')))
    on conflict (member_id) do update
      set moods = excluded.moods, leaving_from = excluded.leaving_from, avoid = excluded.avoid;
end;
$$;

create function public.my_match_answer(p_trip uuid)
returns table (moods text[], leaving_from text, avoid text)
language sql stable security definer set search_path = '' as $$
  select a.moods, a.leaving_from, a.avoid from public.match_answers a where a.member_id = private.my_member(p_trip);
$$;

-- Forget what somebody said, including where suggestions mention them
create function private.forget_answer(p_member uuid, p_trip uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.match_answers where member_id = p_member;
  update public.place_ideas i set reasons = coalesce((
      select jsonb_agg(jsonb_set(r, '{members}', (r -> 'members') - p_member::text) order by ord)
      from jsonb_array_elements(i.reasons) with ordinality as x (r, ord)
      where (r -> 'members') - p_member::text <> '[]'::jsonb), '[]'::jsonb)
    where i.trip_id = p_trip and i.reasons::text like '%' || p_member || '%';
  update public.activities set fits = array_remove(fits, p_member) where trip_id = p_trip and p_member = any (fits);
end;
$$;

create function public.delete_match_answer(p_trip uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.my_member(p_trip);
begin
  if me is null then raise exception 'not_a_member'; end if;
  perform private.forget_answer(me, p_trip);
end;
$$;

create function private.on_member_left_match() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.forget_answer(new.id, new.trip_id);
  delete from public.activity_votes where member_id = new.id;
  return null;
end;
$$;
create trigger on_member_left_match after update on public.trip_members
  for each row when (old.left_at is null and new.left_at is not null)
  execute function private.on_member_left_match();

-- ---------------------------------------------------------------------------
-- Searches
-- ---------------------------------------------------------------------------

-- A search the server gave up on without saying so counts as failed after five minutes
create function private.searches_left(p_trip uuid, p_kind text) returns integer
language sql stable security definer set search_path = '' as $$
  select greatest(0, case p_kind when 'places' then 3 else 2 end - count(*))::integer
  from public.match_searches s
  where s.trip_id = p_trip and s.kind = p_kind
    and (p_kind = 'places' or s.place_id = (select place_id from public.trips where id = p_trip))
    and (s.status = 'done' or (s.status = 'running' and s.created_at > now() - interval '5 minutes'));
$$;

create function private.matchmaker_paused() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(m.paused_until > now(), false) or m.monthly_searches <=
    (select count(*) from public.match_searches where created_at >= date_trunc('month', now()))
  from private.matchmaker m;
$$;

create function public.matchmaker_status(p_trip uuid)
returns table (paused boolean, places_left integer, activities_left integer)
language sql stable security definer set search_path = '' as $$
  select private.matchmaker_paused(), private.searches_left(p_trip, 'places'), private.searches_left(p_trip, 'activities')
  where private.is_member(p_trip);
$$;

-- Only the edge function calls this, for the person it has checked is signed in. It returns
-- everything that will be sent to Claude. People are numbered: the numbers turn back into members here.
create function public.start_match_search(p_user uuid, p_trip uuid, p_kind text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid;
  t public.trips;
  best record;
  search uuid;
  first_day date;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  select * into t from public.trips where id = p_trip for update;   -- one search at a time for each trip
  me := private.my_member(p_trip);
  if me is null then raise exception 'not_a_member'; end if;
  if not exists (select 1 from public.match_answers where member_id = me) then raise exception 'answer_first'; end if;
  if private.matchmaker_paused() then raise exception 'matchmaker_paused'; end if;
  if p_kind = 'activities' and t.place_id is null then raise exception 'no_place'; end if;
  if exists (select 1 from public.match_searches where trip_id = p_trip and status = 'running'
             and created_at > now() - interval '5 minutes') then raise exception 'already_searching'; end if;
  if private.searches_left(p_trip, p_kind) = 0 then raise exception 'no_searches_left'; end if;
  if (select count(*) from public.match_searches where started_by = p_user and created_at > now() - interval '1 day') >= 10 then
    raise exception 'too_many_today'; end if;

  insert into public.match_searches (trip_id, kind, place_id, started_by)
    values (p_trip, p_kind, case when p_kind = 'activities' then t.place_id end, p_user) returning id into search;
  first_day := t.start_date;
  if first_day is null then
    select start_date into best from public.trip_best_dates(p_trip) limit 1;
    if found then first_day := best.start_date; end if;
  end if;

  return jsonb_build_object(
    'search', search,
    'members', (select jsonb_agg(member_id order by member_id) from public.match_answers where trip_id = p_trip),
    'trip', jsonb_build_object(
      'first_day', first_day, 'last_day', first_day + t.nights, 'nights', t.nights, 'currency', t.currency,
      'group_size', (select count(*) from public.trip_members where trip_id = p_trip and left_at is null),
      'place', (select name from public.places where id = t.place_id and p_kind = 'activities')),
    'answers', (select jsonb_agg(jsonb_build_object('person', n, 'moods', moods, 'leaving_from', leaving_from, 'avoid', avoid) order by n)
      from (select a.*, row_number() over (order by member_id) as n from public.match_answers a where trip_id = p_trip) x),
    'already_suggested', (select coalesce(jsonb_agg(name), '[]'::jsonb) from (
      select name from public.place_ideas where trip_id = p_trip and p_kind = 'places'
      union select name from public.activities
        where trip_id = p_trip and place_id = t.place_id and added_by is null and p_kind = 'activities') y));
end;
$$;

-- Keep only people whose answer still exists, in case somebody withdrew while the search ran
create function private.still_sharing(p_trip uuid, p_members jsonb) returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(member_id order by member_id), '{}') from public.match_answers
  where trip_id = p_trip and p_members ? member_id::text;
$$;

create function public.finish_match_search(p_search uuid, p_ideas jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s public.match_searches;
begin
  update public.match_searches set status = 'done', finished_at = now()
    where id = p_search and status = 'running' returning * into s;
  if not found then return; end if;
  if s.kind = 'places' then
    insert into public.place_ideas (trip_id, search_id, name, region, cover, cost_cents, know, reasons, lat, lon, position)
      select s.trip_id, s.id, i ->> 'name', i ->> 'region', i ->> 'cover', (i ->> 'cost_cents')::integer, i ->> 'know',
        coalesce((select jsonb_agg(jsonb_build_object('text', r ->> 'text', 'members', m.ids) order by k)
          from jsonb_array_elements(i -> 'reasons') with ordinality as x (r, k)
          cross join lateral (select to_jsonb(private.still_sharing(s.trip_id, r -> 'members')) as ids) m
          where m.ids <> '[]'::jsonb), '[]'::jsonb),
        spot.lat, spot.lon, n
      from jsonb_array_elements(p_ideas) with ordinality as y (i, n)
      -- The pin comes from our own list of places, never from Claude. No match means no pin.
      left join lateral (select sp.lat, sp.lon from public.spots sp
        where sp.key = private.spot_key((i ->> 'name') || ' ' || (i ->> 'region'))
          -- City-states such as Singapore have no region of their own
          or (sp.region = '' and sp.key = private.spot_key(i ->> 'name')
            and strpos(private.spot_key(i ->> 'region'), sp.key) > 0)
        order by sp.rank desc limit 1) spot on true;
  else
    insert into public.activities (trip_id, place_id, name, town, duration, price, why, on_dates, website, cover, fits)
      select s.trip_id, s.place_id, i ->> 'name', i ->> 'town', i ->> 'duration', i ->> 'price', i ->> 'why',
        i ->> 'on_dates', i ->> 'website', i ->> 'cover', private.still_sharing(s.trip_id, i -> 'members')
      from jsonb_array_elements(p_ideas) i;
  end if;
end;
$$;

-- A failed search doesn't use up one of the trip's searches
create function public.fail_match_search(p_search uuid, p_pause boolean default false) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.match_searches set status = 'failed', finished_at = now() where id = p_search and status = 'running';
  -- Try again tomorrow: we can't see when the credits renew
  if p_pause then update private.matchmaker set paused_until = now() + interval '1 day' where only_row; end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Using the suggestions
-- ---------------------------------------------------------------------------

-- Put a suggested place in the normal vote. Unlike add_place, this doesn't vote for it.
create function public.add_place_idea(p_idea uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  i public.place_ideas;
  me uuid;
  p uuid;
begin
  select * into i from public.place_ideas where id = p_idea for update;
  me := private.my_member(i.trip_id);
  if me is null then raise exception 'not_a_member'; end if;
  if i.place_id is not null then return; end if;
  select id into p from public.places where trip_id = i.trip_id and lower(name) = lower(i.name) limit 1;
  if p is null then
    if (select count(*) from public.places where trip_id = i.trip_id) >= 50 then raise exception 'too_many_places'; end if;
    insert into public.places (trip_id, name, suggested_by, cost_cents, matched, region, cover, lat, lon)
      values (i.trip_id, i.name, me, i.cost_cents, true, i.region, i.cover, i.lat, i.lon) returning id into p;
  end if;
  update public.place_ideas set place_id = p where id = p_idea;
end;
$$;

-- Your own idea of something to do there. You're in for it from the start.
create function public.add_activity(p_trip uuid, p_name text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.my_member(p_trip);
  place uuid := (select place_id from public.trips where id = p_trip);
  a uuid;
begin
  if me is null then raise exception 'not_a_member'; end if;
  if place is null then raise exception 'no_place'; end if;
  if (select count(*) from public.activities where trip_id = p_trip) >= 100 then raise exception 'too_many_activities'; end if;
  insert into public.activities (trip_id, place_id, added_by, name) values (p_trip, place, me, btrim(p_name)) returning id into a;
  insert into public.activity_votes (trip_id, activity_id, member_id) values (p_trip, a, me);
end;
$$;

-- Report an AI suggestion. We keep a copy, so it can still be read if the trip is deleted.
create function public.report_suggestion(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  copy jsonb;
begin
  select to_jsonb(i) - 'reasons' into copy from public.place_ideas i where id = p_id and private.is_member(trip_id);
  if copy is null then
    select to_jsonb(a) - 'fits' into copy from public.activities a
      where id = p_id and added_by is null and private.is_member(trip_id);
  end if;
  if copy is null then raise exception 'not_allowed'; end if;
  insert into public.suggestion_reports (reporter_id, suggestion) values ((select auth.uid()), copy);
end;
$$;

revoke execute on function public.save_match_answer(uuid, text[], text, text), public.my_match_answer(uuid),
  public.delete_match_answer(uuid), public.matchmaker_status(uuid), public.start_match_search(uuid, uuid, text),
  public.finish_match_search(uuid, jsonb), public.fail_match_search(uuid, boolean), public.add_place_idea(uuid),
  public.add_activity(uuid, text), public.report_suggestion(uuid), private.forget_answer(uuid, uuid),
  private.on_member_left_match(), private.searches_left(uuid, text), private.matchmaker_paused(),
  private.still_sharing(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.save_match_answer(uuid, text[], text, text), public.my_match_answer(uuid),
  public.delete_match_answer(uuid), public.matchmaker_status(uuid), public.add_place_idea(uuid),
  public.add_activity(uuid, text), public.report_suggestion(uuid) to authenticated;
grant execute on function public.start_match_search(uuid, uuid, text), public.finish_match_search(uuid, jsonb),
  public.fail_match_search(uuid, boolean) to service_role;

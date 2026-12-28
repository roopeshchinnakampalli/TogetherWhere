-- Place search, and places that can be shown on the map.
--
-- The list of places is loaded from supabase/spots/spots.tsv (GeoNames, CC BY 4.0, and Natural Earth).

create extension if not exists unaccent with schema extensions;

create table public.spots (
  id       bigint generated always as identity primary key,
  name     text not null,
  region   text not null default '',   -- "Maine, United States". Empty for city-states.
  lat      double precision not null,
  lon      double precision not null,
  rank     integer not null,           -- higher is better known
  cover    text not null,
  name_key text collate "C" not null,  -- the name as people type it, see private.spot_key
  key      text collate "C" not null   -- the name and region
);
create index spots_key_idx on public.spots (key);
alter table public.spots enable row level security;   -- no rules: people reach it through search_spots only
revoke all on public.spots from anon, authenticated;

-- Lower case without accents, punctuation or a leading "the", so "sao paulo" finds São Paulo
create function private.spot_key(t text) returns text
language sql stable set search_path = '' as $$
  select regexp_replace(btrim(regexp_replace(regexp_replace(
    lower(extensions.unaccent('extensions.unaccent', t)), '[''’`]', '', 'g'), '[^[:alnum:]]+', ' ', 'g')), '^the ', '');
$$;

create function private.on_spot_added() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.name_key := private.spot_key(new.name);
  new.key := private.spot_key(new.name || ' ' || new.region);
  return new;
end;
$$;
create trigger on_spot_added before insert or update on public.spots
  for each row execute function private.on_spot_added();

-- Places that start with what someone has typed so far, best known first
create function public.search_spots(p_query text)
returns table (id bigint, name text, region text, lat double precision, lon double precision, cover text)
language sql stable security definer set search_path = '' as $$
  with q as (select private.spot_key(left(p_query, 80)) as k)
  select s.id, s.name, s.region, s.lat, s.lon, s.cover
  from q join public.spots s on s.key >= q.k and s.key < q.k || chr(1114109)
  where char_length(q.k) >= 2 and (select auth.uid()) is not null
  order by s.rank + case when s.name_key = q.k then 25 else 0 end desc, char_length(s.name), s.name, s.id
  limit 6;
$$;

-- A place picked from the search has a spot on the map. One typed by hand doesn't, but can win all the same.
alter table public.places
  add column region text,
  add column lat double precision,
  add column lon double precision,
  add column cover text;

drop function public.add_place(uuid, text);
create function public.add_place(p_trip uuid, p_name text, p_spot bigint default null) returns public.places
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.my_member(p_trip);
  s public.spots;
  p public.places;
begin
  if me is null then raise exception 'not_a_member'; end if;
  if (select count(*) from public.places where trip_id = p_trip) >= 50 then raise exception 'too_many_places'; end if;
  if p_spot is not null then
    select * into s from public.spots where id = p_spot;   -- if it has gone, the name still works
  end if;
  insert into public.places (trip_id, name, suggested_by, region, lat, lon, cover)
    values (p_trip, coalesce(left(s.name, 60), btrim(p_name)), me, nullif(s.region, ''), s.lat, s.lon, s.cover)
    returning * into p;
  insert into public.place_votes (trip_id, place_id, member_id) values (p_trip, p.id, me);
  return p;
end;
$$;

revoke execute on function private.spot_key(text), private.on_spot_added(), public.search_spots(text),
  public.add_place(uuid, text, bigint) from public, anon, authenticated;
grant execute on function public.search_spots(text), public.add_place(uuid, text, bigint) to authenticated;

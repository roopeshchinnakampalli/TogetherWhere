-- A place in the vote can be a venue or a street address from Apple Maps. We keep what it's called and its address,
-- as text. Each phone asks Apple Maps where that is, so no map data of Apple's is kept here.

alter table public.places add column address text check (address is null or char_length(address) between 1 and 200);

-- Anything typed is checked, and an address can be typed by a changed app
drop trigger check_words on public.places;
create trigger check_words before insert on public.places
  for each row when (new.lat is null) execute function private.refuse_blocked_words('name', 'address');
create trigger check_address before update on public.places
  for each row when (new.address is distinct from old.address) execute function private.refuse_blocked_words('address');

-- As before, with an address. Older apps leave it out.
drop function public.add_place(uuid, text, bigint);
create function public.add_place(p_trip uuid, p_name text, p_spot bigint default null, p_address text default null) returns public.places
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
  insert into public.places (trip_id, name, suggested_by, region, lat, lon, cover, address)
    values (p_trip, coalesce(left(s.name, 60), left(btrim(p_name), 60)), me, nullif(s.region, ''), s.lat, s.lon, s.cover,
      case when s.id is null then nullif(left(btrim(p_address), 200), '') end)
    returning * into p;
  insert into public.place_votes (trip_id, place_id, member_id) values (p_trip, p.id, me);
  return p;
end;
$$;

-- Says where a place is that was only typed in. Its name and its votes stay. For the one who suggested it and the organizer.
create function public.locate_place(p_place uuid, p_spot bigint default null, p_address text default null) returns public.places
language plpgsql security definer set search_path = '' as $$
declare
  p public.places;
  s public.spots;
  me uuid;
begin
  select * into p from public.places where id = p_place;
  if p.id is null then raise exception 'not_found'; end if;
  me := private.my_member(p.trip_id);
  if me is null then raise exception 'not_a_member'; end if;
  if p.suggested_by is distinct from me and not private.is_organizer(p.trip_id) then raise exception 'not_allowed'; end if;
  if p_spot is not null then
    select * into s from public.spots where id = p_spot;
    if s.id is null then raise exception 'not_found'; end if;
    update public.places set region = nullif(s.region, ''), lat = s.lat, lon = s.lon, cover = s.cover, address = null where id = p_place returning * into p;
  elsif nullif(btrim(p_address), '') is not null then
    update public.places set address = left(btrim(p_address), 200), region = null, lat = null, lon = null where id = p_place returning * into p;
  else
    raise exception 'nothing_given';
  end if;
  return p;
end;
$$;

revoke execute on function public.add_place(uuid, text, bigint, text), public.locate_place(uuid, bigint, text) from public, anon, authenticated;
grant execute on function public.add_place(uuid, text, bigint, text), public.locate_place(uuid, bigint, text) to authenticated;

-- Lets someone connect an AI assistant, such as Claude or ChatGPT, to their Togetherwhere account.
--
-- Supabase's OAuth server gives an assistant a token that can do everything the person can. So this
-- closes every door for those tokens (they carry a "client_id") except the assistant_* functions below:
--
--   1. the API runs public.only_assistant_tools() before each request and refuses the rest.
--   2. a rule on every table does the same where that check doesn't run, such as live updates.
--
-- The assistant_* functions leave out invite codes, chat and photo links, booking confirmation codes and
-- matchmaker answers. None of them deletes a trip, records money, invites or removes anyone, or picks the
-- final dates or place.
-- A NEW TABLE NEEDS THE "not_for_assistants" RULE TOO. assistants_test.sql fails without it.

create function public.only_assistant_tools() returns void
language plpgsql stable set search_path = '' as $$
begin
  if nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'client_id' is not null
    and ltrim(coalesce(current_setting('request.path', true), ''), '/') !~ '^rpc/assistant_[a-z_]+$' then
    raise insufficient_privilege using message = 'not_for_assistants';
  end if;
end;
$$;
revoke execute on function public.only_assistant_tools() from public;
grant execute on function public.only_assistant_tools() to anon, authenticated, service_role;
alter role authenticator set pgrst.db_pre_request = 'public.only_assistant_tools';
notify pgrst, 'reload config';

do $$
declare
  t text;
begin
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' loop
    execute format('create policy not_for_assistants on public.%I as restrictive for all to authenticated
      using ((select auth.jwt() ->> ''client_id'') is null)', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- The assistant must still be connected (a token outlives "Disconnect" by up to an hour, its session
-- doesn't) and the person must have set up their account in the app, where they confirm their age.
create function private.check_assistant() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if (select auth.jwt() ->> 'client_id') is null
    or not exists (select 1 from auth.sessions
      where id = (select auth.jwt() ->> 'session_id')::uuid and user_id = (select auth.uid())) then
    raise exception 'not_connected'; end if;
  if not exists (select 1 from public.age_checks where user_id = (select auth.uid())) then raise exception 'finish_in_app'; end if;
end;
$$;

-- The caller's own membership of a trip, or an error
create function private.assistant_member(p_trip uuid) returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid;
begin
  perform private.check_assistant();
  me := private.my_member(p_trip);
  if me is null then raise exception 'not_a_member'; end if;
  return me;
end;
$$;

-- What people you blocked add is hidden, as it is in the apps
create function private.blocked_member(p_member uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.trip_members m join public.blocks b on b.blocked_id = m.user_id
    where m.id = p_member and b.user_id = (select auth.uid()));
$$;

create function private.member_name(p_member uuid) returns text
language sql stable security definer set search_path = '' as $$
  select name from public.trip_members where id = p_member;
$$;

create function private.short_name(p_name text) returns text
language plpgsql immutable set search_path = '' as $$
begin
  if char_length(btrim(coalesce(p_name, ''))) not between 1 and 60 then raise exception 'bad_name'; end if;
  return btrim(p_name);
end;
$$;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

create function public.assistant_trips() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.check_assistant();
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'trip_id', t.id, 'name', t.name, 'nights', t.nights,
      'first_day', t.start_date, 'last_day', t.start_date + t.nights,
      'place', (select p.name from public.places p where p.id = t.place_id),
      'you_are_organizer', me.role = 'organizer',
      'people', (select jsonb_agg(m.name order by m.joined_at, m.id) from public.trip_members m
        where m.trip_id = t.id and m.left_at is null)) order by t.start_date nulls last, t.created_at desc), '[]'::jsonb)
    from public.trips t join public.trip_members me on me.trip_id = t.id
    where me.user_id = (select auth.uid()) and me.left_at is null);
end;
$$;

create function public.assistant_trip(p_trip uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := private.assistant_member(p_trip);
begin
  return (select jsonb_build_object(
    'trip_id', t.id, 'name', t.name, 'nights', t.nights,
    'first_day', t.start_date, 'last_day', t.start_date + t.nights,
    'place', (select p.name from public.places p where p.id = t.place_id),
    'people', (select jsonb_agg(jsonb_build_object('name', m.name, 'you', m.id = me, 'organizer', m.role = 'organizer',
        'free_days', (select coalesce(jsonb_agg(f.day order by f.day), '[]'::jsonb) from public.free_days f
          where f.member_id = m.id and f.day >= current_date)) order by m.joined_at, m.id)
      from public.trip_members m where m.trip_id = t.id and m.left_at is null),
    'best_dates', (select coalesce(jsonb_agg(jsonb_build_object('first_day', b.start_date, 'last_day', b.end_date,
        'free', (select jsonb_agg(private.member_name(f) order by private.member_name(f)) from unnest(b.free_members) f))
        order by cardinality(b.free_members) desc, b.start_date), '[]'::jsonb) from public.trip_best_dates(t.id) b),
    'places', (select coalesce(jsonb_agg(jsonb_build_object('place_id', p.id, 'name', p.name, 'region', p.region,
        'suggested_by', private.member_name(p.suggested_by), 'chosen', p.id = t.place_id, 'you_voted', exists
          (select 1 from public.place_votes v where v.place_id = p.id and v.member_id = me),
        'votes', (select coalesce(jsonb_agg(private.member_name(v.member_id) order by private.member_name(v.member_id)), '[]'::jsonb)
          from public.place_votes v where v.place_id = p.id)) order by p.created_at, p.id), '[]'::jsonb)
      from public.places p where p.trip_id = t.id and (p.id = t.place_id or not private.blocked_member(p.suggested_by))),
    'things_to_do', (select coalesce(jsonb_agg(jsonb_build_object('thing_id', a.id, 'name', a.name, 'town', a.town,
        'duration', a.duration, 'price', a.price, 'suggested_by', coalesce(private.member_name(a.added_by), 'AI suggestion'),
        'you_voted', exists (select 1 from public.activity_votes v where v.activity_id = a.id and v.member_id = me),
        'votes', (select coalesce(jsonb_agg(private.member_name(v.member_id) order by private.member_name(v.member_id)), '[]'::jsonb)
          from public.activity_votes v where v.activity_id = a.id)) order by a.created_at, a.id), '[]'::jsonb)
      from public.activities a where a.trip_id = t.id and a.place_id = t.place_id and not private.blocked_member(a.added_by)),
    'packing_list', (select coalesce(jsonb_agg(jsonb_build_object('item_id', i.id, 'name', i.name,
        'brought_by', private.member_name(i.brought_by), 'you_bring_it', i.brought_by is not distinct from me)
        order by i.created_at, i.id), '[]'::jsonb)
      from public.packing_items i where i.trip_id = t.id and not private.blocked_member(i.added_by)))
  from public.trips t where t.id = p_trip);
end;
$$;

create function public.assistant_bookings(p_trip uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := private.assistant_member(p_trip);
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('kind', b.kind, 'name', b.name, 'first_day', b.start_day,
      'time', to_char(b.start_time, 'HH24:MI'), 'last_day', b.end_day, 'address', b.address,
      'added_by', private.member_name(b.added_by), 'only_you_see_it', not b.everyone)
      order by b.start_day, b.start_time nulls first, b.id), '[]'::jsonb)
    from public.bookings b
    where b.trip_id = p_trip and (b.added_by = me or (b.everyone and not private.blocked_member(b.added_by))));
end;
$$;

-- Amounts are in dollars or rupees, not cents
create function public.assistant_costs(p_trip uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assistant_member(p_trip);
  return jsonb_build_object(
    'currency', (select currency from public.trips where id = p_trip),
    'costs', (select coalesce(jsonb_agg(jsonb_build_object('what', c.what, 'amount', round(c.amount_cents / 100.0, 2),
        'paid_by', private.member_name(c.paid_by), 'split', (select jsonb_agg(jsonb_build_object(
          'name', private.member_name(s.member_id), 'share', round(s.share_cents / 100.0, 2)) order by private.member_name(s.member_id))
          from public.cost_shares s where s.cost_id = c.id)) order by c.created_at, c.id), '[]'::jsonb)
      from public.costs c where c.trip_id = p_trip),
    'balances', (select coalesce(jsonb_agg(jsonb_build_object('name', b.name, 'is_owed', round(b.net_cents / 100.0, 2))), '[]'::jsonb)
      from public.trip_balances(p_trip) b),
    'who_pays_whom', (select coalesce(jsonb_agg(jsonb_build_object('from', private.member_name(s.from_member),
        'to', private.member_name(s.to_member), 'amount', round(s.amount_cents / 100.0, 2))), '[]'::jsonb)
      from public.trip_settlements(p_trip) s),
    'waiting_to_be_confirmed', (select coalesce(jsonb_agg(jsonb_build_object('from', private.member_name(p.from_member),
        'to', private.member_name(p.to_member), 'amount', round(p.amount_cents / 100.0, 2)) order by p.created_at, p.id), '[]'::jsonb)
      from public.payments p where p.trip_id = p_trip and p.confirmed_at is null and p.declined_at is null));
end;
$$;

-- ---------------------------------------------------------------------------
-- Small additions, always as the person themselves
-- ---------------------------------------------------------------------------

create function public.assistant_set_free_days(p_trip uuid, p_days date[], p_free boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.assistant_member(p_trip);
begin
  if p_free is null or coalesce(cardinality(p_days), 0) not between 1 and 100
    or exists (select 1 from unnest(p_days) d where d is null or d < current_date - 1 or d > current_date + 730) then
    raise exception 'bad_days'; end if;
  if p_free then
    insert into public.free_days (trip_id, member_id, day) select distinct p_trip, me, d from unnest(p_days) d on conflict do nothing;
  else
    delete from public.free_days where member_id = me and day = any (p_days);
  end if;
end;
$$;

-- "Banff" or "Banff, Alberta, Canada" gets a pin when we know the place, as it does in the apps
create function public.assistant_suggest_place(p_trip uuid, p_name text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.assistant_member(p_trip);
  wanted text := private.short_name(p_name);
  k text := private.spot_key(wanted);
  spot record;
  p public.places;
begin
  select s.id, s.name into spot from public.search_spots(wanted) s
    where k in (private.spot_key(s.name), private.spot_key(s.name || ' ' || s.region)) limit 1;
  if exists (select 1 from public.places where trip_id = p_trip and lower(name) = lower(coalesce(left(spot.name, 60), wanted))) then
    raise exception 'already_there'; end if;
  p := public.add_place(p_trip, wanted, spot.id);
  return jsonb_build_object('place_id', p.id, 'name', p.name, 'region', p.region);
end;
$$;

create function public.assistant_vote_place(p_place uuid, p_vote boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  trip uuid := (select trip_id from public.places where id = p_place);
  me uuid := private.assistant_member(trip);
begin
  if p_vote then insert into public.place_votes (trip_id, place_id, member_id) values (trip, p_place, me) on conflict do nothing;
  else delete from public.place_votes where place_id = p_place and member_id = me; end if;
end;
$$;

create function public.assistant_suggest_thing(p_trip uuid, p_name text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  wanted text := private.short_name(p_name);
begin
  perform private.assistant_member(p_trip);
  if exists (select 1 from public.activities a join public.trips t on t.id = a.trip_id and t.place_id = a.place_id
      where t.id = p_trip and lower(a.name) = lower(wanted)) then raise exception 'already_there'; end if;
  perform public.add_activity(p_trip, wanted);
end;
$$;

create function public.assistant_vote_thing(p_thing uuid, p_vote boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  trip uuid := (select trip_id from public.activities where id = p_thing);
  me uuid := private.assistant_member(trip);
begin
  if p_vote then insert into public.activity_votes (trip_id, activity_id, member_id) values (trip, p_thing, me) on conflict do nothing;
  else delete from public.activity_votes where activity_id = p_thing and member_id = me; end if;
end;
$$;

create function public.assistant_add_packing_item(p_trip uuid, p_name text, p_i_bring_it boolean default false) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.assistant_member(p_trip);
  wanted text := private.short_name(p_name);
begin
  if exists (select 1 from public.packing_items where trip_id = p_trip and lower(name) = lower(wanted)) then
    raise exception 'already_there'; end if;
  insert into public.packing_items (trip_id, added_by, name, brought_by) values (p_trip, me, wanted, case when p_i_bring_it then me end);
end;
$$;

-- You can take what nobody is bringing, or put back what you took
create function public.assistant_bring_item(p_item uuid, p_bring boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.assistant_member((select trip_id from public.packing_items where id = p_item));
begin
  update public.packing_items set brought_by = case when p_bring then me end
    where id = p_item and (brought_by is null or brought_by = me);
  if not found then raise exception 'someone_else_brings_it'; end if;
end;
$$;

revoke execute on function private.check_assistant(), private.assistant_member(uuid), private.blocked_member(uuid),
  private.member_name(uuid), private.short_name(text), public.assistant_trips(), public.assistant_trip(uuid),
  public.assistant_bookings(uuid), public.assistant_costs(uuid), public.assistant_set_free_days(uuid, date[], boolean),
  public.assistant_suggest_place(uuid, text), public.assistant_vote_place(uuid, boolean),
  public.assistant_suggest_thing(uuid, text), public.assistant_vote_thing(uuid, boolean),
  public.assistant_add_packing_item(uuid, text, boolean), public.assistant_bring_item(uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.assistant_trips(), public.assistant_trip(uuid), public.assistant_bookings(uuid),
  public.assistant_costs(uuid), public.assistant_set_free_days(uuid, date[], boolean),
  public.assistant_suggest_place(uuid, text), public.assistant_vote_place(uuid, boolean),
  public.assistant_suggest_thing(uuid, text), public.assistant_vote_thing(uuid, boolean),
  public.assistant_add_packing_item(uuid, text, boolean), public.assistant_bring_item(uuid, boolean) to authenticated;

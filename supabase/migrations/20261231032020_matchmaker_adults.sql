-- The matchmaker is only for people who say they are 18 or older, wherever they live.
-- Answers from before this stay, but nothing more is sent to Claude for someone until they confirm.
-- In India the whole app is for adults, so confirming your age there counts here too.
alter table public.age_checks add column adult_at timestamptz;   -- when they said they are 18 or older
update public.age_checks set adult_at = confirmed_at where country = 'IN';

create or replace function public.confirm_age(p_country text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null then raise exception 'not_signed_in'; end if;
  insert into public.age_checks as c (user_id, country, adult_at)
    values ((select auth.uid()), p_country, case when p_country = 'IN' then now() end)
    on conflict (user_id) do update
      set country = excluded.country, confirmed_at = now(), adult_at = coalesce(c.adult_at, excluded.adult_at);
end;
$$;

create function public.confirm_adult() returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.age_checks set adult_at = coalesce(adult_at, now()) where user_id = (select auth.uid());
  if not found then raise exception 'age_first'; end if;
end;
$$;
revoke execute on function public.confirm_adult() from public, anon, authenticated;
grant execute on function public.confirm_adult() to authenticated;

create function private.is_adult(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.age_checks where user_id = p_user and adult_at is not null);
$$;
create function private.is_adult_member(p_member uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_adult(user_id) from public.trip_members where id = p_member;
$$;
revoke execute on function private.is_adult(uuid), private.is_adult_member(uuid) from public, anon, authenticated;

-- The same as before, apart from the lines about adults
create or replace function public.save_match_answer(p_trip uuid, p_moods text[], p_from text, p_avoid text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.my_member(p_trip);
begin
  if me is null then raise exception 'not_a_member'; end if;
  if not private.is_adult((select auth.uid())) then raise exception 'adults_only'; end if;
  insert into public.match_answers (trip_id, member_id, moods, leaving_from, avoid)
    values (p_trip, me, p_moods, btrim(p_from), btrim(coalesce(p_avoid, '')))
    on conflict (member_id) do update
      set moods = excluded.moods, leaving_from = excluded.leaving_from, avoid = excluded.avoid;
end;
$$;

create or replace function public.start_match_search(p_user uuid, p_trip uuid, p_kind text) returns jsonb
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
  if not private.is_adult(p_user) then raise exception 'adults_only'; end if;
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
    'members', (select jsonb_agg(member_id order by member_id) from public.match_answers a where trip_id = p_trip and private.is_adult_member(a.member_id)),
    'trip', jsonb_build_object(
      'first_day', first_day, 'last_day', first_day + t.nights, 'nights', t.nights, 'currency', t.currency,
      'group_size', (select count(*) from public.trip_members where trip_id = p_trip and left_at is null),
      'place', (select name from public.places where id = t.place_id and p_kind = 'activities')),
    'answers', (select jsonb_agg(jsonb_build_object('person', n, 'moods', moods, 'leaving_from', leaving_from, 'avoid', avoid) order by n)
      from (select a.*, row_number() over (order by member_id) as n from public.match_answers a where trip_id = p_trip and private.is_adult_member(a.member_id)) x),
    'already_suggested', (select coalesce(jsonb_agg(name), '[]'::jsonb) from (
      select name from public.place_ideas where trip_id = p_trip and p_kind = 'places'
      union select name from public.activities
        where trip_id = p_trip and place_id = t.place_id and added_by is null and p_kind = 'activities') y));
end;
$$;

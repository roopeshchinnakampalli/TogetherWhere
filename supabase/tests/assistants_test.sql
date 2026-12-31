-- Checks what a connected AI assistant can see and do. Everything is rolled back.
begin;
create function pg_temp.act(who int, assistant boolean default false) returns void language sql as $$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', '00000000-0000-4000-8000-00000000000' || who, 'role', 'authenticated')
    || case when assistant then jsonb_build_object('client_id', 'c1', 'session_id', '00000000-0000-4000-9000-00000000000' || who) else '{}' end)::text, true) $$;
create function pg_temp.ok(good boolean, what text) returns void language plpgsql as $$
  begin if good is not true then raise exception 'FAILED: %', what; end if; raise notice 'ok  %', what; end $$;
create function pg_temp.fails(q text, why text, what text) returns void language plpgsql as $$
  begin
    begin execute q;
    exception when others then
      if sqlerrm not like '%' || why || '%' then raise exception 'FAILED: % (%)', what, sqlerrm; end if;
      raise notice 'ok  %', what; return; end;
    raise exception 'FAILED: % (it was allowed)', what;
  end $$;
create temp table ids (k text primary key, v uuid);
grant all on ids to authenticated;
create function pg_temp.id(key text) returns uuid language sql as $$ select v from ids where k = key $$;

-- One entry of a trip's list, found by name. Everything here is added at the same instant, so the order can't be relied on.
create function pg_temp.entry(list text, name text) returns jsonb language sql as $$
  select e from jsonb_array_elements(public.assistant_trip((select v from ids where k = 'trip')) -> list) e where e ->> 'name' = entry.name $$;

insert into auth.users (id, raw_user_meta_data) select ('00000000-0000-4000-8000-00000000000' || i)::uuid,
  json_build_object('full_name', (array['Ana','Maya','Dev','Stranger'])[i])::jsonb from generate_series(1, 4) i;
insert into auth.sessions select ('00000000-0000-4000-9000-00000000000' || i)::uuid, ('00000000-0000-4000-8000-00000000000' || i)::uuid from generate_series(1, 4) i;
insert into public.spots (name, region, lat, lon, rank, cover) values ('Banff', 'Alberta, Canada', 51.2, -115.6, 50, 'mountains');

-- Every table is closed to assistants
select pg_temp.ok(not exists (select 1 from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
  and not exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'not_for_assistants' and not p.polpermissive)),
  'every table has the not_for_assistants rule');
select pg_temp.ok(not exists (select 1 from pg_class where relnamespace = 'public'::regnamespace and relkind in ('v', 'm')), 'no views go around it');
select pg_temp.ok(array(select proname::text from pg_proc where pronamespace = 'public'::regnamespace and proname like 'assistant%' order by 1)
  = array['assistant_add_packing_item','assistant_bookings','assistant_bring_item','assistant_costs','assistant_set_free_days','assistant_suggest_place',
  'assistant_suggest_thing','assistant_trip','assistant_trips','assistant_vote_place','assistant_vote_thing'], 'these are all the tools');

set local role authenticated;
select pg_temp.act(1); select public.confirm_age('US');
insert into ids select 'trip', id from public.create_trip('Spring getaway', 'lake', 2);
select public.set_chat_link(pg_temp.id('trip'), 'https://chat.whatsapp.com/SECRETCHAT');
insert into ids select 'lake', id from public.add_place(pg_temp.id('trip'), 'The lake');
create temp table code as select invite_code c from public.trips;
grant select on code to authenticated;
select pg_temp.act(2); select public.confirm_age('US'); select public.join_trip((select c from code));
select pg_temp.act(3); select public.join_trip((select c from code));
insert into ids select lower(name), id from public.trip_members;
insert into public.bookings (trip_id, added_by, kind, name, start_day, confirmation, everyone) values
  (pg_temp.id('trip'), pg_temp.id('dev'), 'stay', 'Dev secret stay', '2027-04-15', 'CODE111', false),
  (pg_temp.id('trip'), pg_temp.id('dev'), 'car', 'Shared car', '2027-04-15', 'CODE222', true);
insert into public.packing_items (trip_id, added_by, name, brought_by) values (pg_temp.id('trip'), pg_temp.id('dev'), 'Tent', pg_temp.id('dev'));
insert into ids select 'tent', id from public.packing_items;
select public.confirm_age('US'); select public.confirm_adult();
select public.save_match_answer(pg_temp.id('trip'), array['Beach'], 'SECRETHOME', 'SECRETAVOID');
reset role;
delete from public.age_checks where user_id = (select user_id from public.trip_members where id = pg_temp.id('dev'));   -- Dev is asked again below
set local role authenticated;
select pg_temp.act(1);
select public.add_cost(pg_temp.id('trip'), 'Cabin', 10001, pg_temp.id('ana'), array[pg_temp.id('ana'), pg_temp.id('maya')]);
select pg_temp.act(4); select public.confirm_age('US');
insert into ids select 'other', id from public.create_trip('Private trip', 'city', 2);
insert into ids select 'otherplace', id from public.add_place(pg_temp.id('other'), 'Paris');

-- The check before each request
select set_config('request.path', '/trips', true); select pg_temp.act(2);
select public.only_assistant_tools(); select pg_temp.ok(true, 'the apps are not held back');
select set_config('request.jwt.claims', '', true); select public.only_assistant_tools(); select pg_temp.ok(true, 'nor is a request without a sign-in');
select pg_temp.act(2, true);
select pg_temp.fails('select public.only_assistant_tools()', 'not_for_assistants', 'an assistant can''t read tables');
select set_config('request.path', '/rpc/delete_my_account', true);
select pg_temp.fails('select public.only_assistant_tools()', 'not_for_assistants', 'or delete the account');
select set_config('request.path', '/rpc/assistant_trips/../delete_my_account', true);
select pg_temp.fails('select public.only_assistant_tools()', 'not_for_assistants', 'or go around the check');
select set_config('request.path', '', true);
select pg_temp.fails('select public.only_assistant_tools()', 'not_for_assistants', 'an unknown path is refused');
select set_config('request.path', '/rpc/assistant_trips', true); select public.only_assistant_tools();
select pg_temp.ok(true, 'its own tools pass');

-- The rule on the tables
select pg_temp.ok((select count(*) = 0 from public.trips) and (select count(*) = 0 from public.trip_members) and (select count(*) = 0 from public.profiles),
  'tables look empty to an assistant');
select pg_temp.fails($q$insert into public.blocks (blocked_id) values ('00000000-0000-4000-8000-000000000003')$q$, 'row-level security', 'and take nothing');

-- Reading
select pg_temp.ok((select jsonb_array_length(public.assistant_trips()) = 1), 'only your own trips');
create temp table seen as select public.assistant_trips()::text || public.assistant_trip(pg_temp.id('trip')) || public.assistant_bookings(pg_temp.id('trip'))
  || public.assistant_costs(pg_temp.id('trip')) as t;
select pg_temp.ok((select t not like '%SECRET%' and t not like '%CODE%' and t not like '%secret%' and strpos(t, (select c from code)) = 0 from seen),
  'no invite code, chat link, confirmation code, private booking or matchmaker answer');
select pg_temp.ok((select t like '%Shared car%' and t like '%The lake%' and t like '%Tent%' from seen), 'the trip itself is there');
select pg_temp.ok((select public.assistant_costs(pg_temp.id('trip')) -> 'who_pays_whom' = '[{"from": "Maya", "to": "Ana", "amount": 50.00}]'), 'who owes whom');
select pg_temp.fails($q$select public.assistant_trip(pg_temp.id('other'))$q$, 'not_a_member', 'not a stranger''s trip');
select pg_temp.fails($q$select public.assistant_bookings(pg_temp.id('other'))$q$, 'not_a_member', 'nor its bookings');
select pg_temp.fails($q$select public.assistant_costs(pg_temp.id('other'))$q$, 'not_a_member', 'nor its costs');

-- Changing
select public.assistant_set_free_days(pg_temp.id('trip'), array[current_date + 10, current_date + 11, current_date + 12], true);
select pg_temp.ok((select public.assistant_trip(pg_temp.id('trip')) -> 'best_dates' -> 0 -> 'free' = '["Maya"]'), 'free days count towards the best dates');
select public.assistant_set_free_days(pg_temp.id('trip'), array[current_date + 11], false);
select pg_temp.ok((select jsonb_array_length(public.assistant_trip(pg_temp.id('trip')) -> 'best_dates') = 0), 'and can be taken back');
select pg_temp.fails($q$select public.assistant_set_free_days(pg_temp.id('trip'), array['2020-01-01']::date[], true)$q$, 'bad_days', 'not in the past');
select pg_temp.ok((select public.assistant_suggest_place(pg_temp.id('trip'), 'banff, alberta, canada') ->> 'region' = 'Alberta, Canada'), 'a known place gets its region');
select pg_temp.fails($q$select public.assistant_suggest_place(pg_temp.id('trip'), 'Banff')$q$, 'already_there', 'once');
select pg_temp.fails($q$select public.assistant_suggest_place(pg_temp.id('trip'), '  ')$q$, 'bad_name', 'with a name');
select public.assistant_suggest_place(pg_temp.id('trip'), 'Aunt Rosa''s farm');
select public.assistant_vote_place(pg_temp.id('lake'), true); select public.assistant_vote_place(pg_temp.id('lake'), true);
select pg_temp.ok((select pg_temp.entry('places', 'The lake') -> 'votes' = '["Ana", "Maya"]'), 'your vote counts once');
select public.assistant_vote_place(pg_temp.id('lake'), false);
select pg_temp.ok((select pg_temp.entry('places', 'The lake') -> 'votes' = '["Ana"]'), 'and only yours is taken back');
select pg_temp.fails($q$select public.assistant_vote_place(pg_temp.id('otherplace'), true)$q$, 'not_a_member', 'no votes on a stranger''s trip');
select pg_temp.fails($q$select public.assistant_vote_place(gen_random_uuid(), true)$q$, 'not_a_member', 'or on nothing');
select pg_temp.fails($q$select public.assistant_suggest_thing(pg_temp.id('trip'), 'Kayaking')$q$, 'no_place', 'things to do wait for a place');
select pg_temp.fails($q$select public.assistant_bring_item(pg_temp.id('tent'), true)$q$, 'someone_else', 'a friend''s item stays theirs');
select public.assistant_add_packing_item(pg_temp.id('trip'), 'Stove', true);
select pg_temp.ok((select pg_temp.entry('packing_list', 'Stove') ->> 'brought_by' = 'Maya'), 'you can add an item and bring it');
select pg_temp.act(1); update public.trips set place_id = pg_temp.id('lake');
select pg_temp.act(2, true); select public.assistant_suggest_thing(pg_temp.id('trip'), 'Kayaking');
insert into ids select 'kayak', (public.assistant_trip(pg_temp.id('trip')) -> 'things_to_do' -> 0 ->> 'thing_id')::uuid;
select public.assistant_vote_thing(pg_temp.id('kayak'), false);
select pg_temp.ok((select public.assistant_trip(pg_temp.id('trip')) -> 'things_to_do' -> 0 -> 'votes' = '[]'), 'things to do can be suggested and voted on');

-- Blocking, setting up and disconnecting
select pg_temp.act(2); insert into public.blocks (blocked_id) values ('00000000-0000-4000-8000-000000000003');
select pg_temp.act(2, true);
select pg_temp.ok((select public.assistant_trip(pg_temp.id('trip'))::text not like '%Tent%' and public.assistant_bookings(pg_temp.id('trip')) = '[]'),
  'what someone you blocked added is hidden');
select pg_temp.act(3, true);
select pg_temp.fails('select public.assistant_trips()', 'finish_in_app', 'the age question comes first');
select pg_temp.act(2);
select pg_temp.fails('select public.assistant_trips()', 'not_connected', 'the tools are only for assistants');
reset role; delete from auth.sessions where user_id = '00000000-0000-4000-8000-000000000002'; set local role authenticated;
select pg_temp.act(2, true);
select pg_temp.fails('select public.assistant_trips()', 'not_connected', 'disconnecting works at once');
rollback;

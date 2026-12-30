-- Checks the word filter with stand-in words. The real list is only on the live database. Everything is rolled back.
begin;
create function pg_temp.act(who int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-00000000000' || who, 'role', 'authenticated')::text, true) $$;
create function pg_temp.ok(good boolean, what text) returns void language plpgsql as $$
  begin if good is not true then raise exception 'FAILED: %', what; end if; raise notice 'ok  %', what; end $$;
-- Passes only when the statement fails with this message
create function pg_temp.fails(q text, why text, what text) returns void language plpgsql as $$
  begin
    begin execute q;
    exception when others then
      if sqlerrm not like '%' || why || '%' then raise exception 'FAILED: % (%)', what, sqlerrm; end if;
      raise notice 'ok  %', what; return; end;
    raise exception 'FAILED: % (it was allowed)', what;
  end $$;
-- Passes when the statement runs but touches nothing
create function pg_temp.nothing(q text, what text) returns void language plpgsql as $$
  declare n int; begin execute q; get diagnostics n = row_count; perform pg_temp.ok(n = 0, what); end $$;
create temp table ids (k text primary key, v uuid);
grant all on ids to authenticated;
create function pg_temp.id(key text) returns uuid language sql as $$ select v from ids where k = key $$;

insert into auth.users (id, raw_user_meta_data) select ('00000000-0000-4000-8000-00000000000' || i)::uuid,
  json_build_object('full_name', (array['Ana','Maya','Dev','Stranger'])[i])::jsonb from generate_series(1, 4) i;
set local role authenticated;
select pg_temp.act(1);
insert into ids select 'trip', id from public.create_trip('Spring getaway', 'lake', 3);
insert into ids select 'ana', id from public.trip_members;
reset role;
insert into private.blocked_words values ('blorp'), ('zoot'), ('go blip yourself');
create function pg_temp.bad(t text) returns boolean language sql as $$ select private.has_blocked_word(t) $$;
select pg_temp.ok(bool_and(pg_temp.bad(t)), 'caught however it is written') from unnest(array[
  'blorp', 'Beach BLORP!', 'bl0rp', 'b l o r p', 'b.l.o.r.p', 'bloooorp', 'blörp', 'blorp-week', 'z00t', 'zoooot', 'Go  blip, yourself']) t;
select pg_temp.ok(not bool_or(pg_temp.bad(t)), 'ordinary text passes') from unnest(array[
  'Spring getaway', 'Blorpington', 'zot', 'Room 2007', '4 5 6', 'O''Hare to JFK', 'a b c', '', 'go blip', 'Hôtel de Ville', 'गोवा']) t;
select pg_temp.ok(not pg_temp.bad(null), 'nothing typed passes');

set local role authenticated;
select pg_temp.act(1);
select pg_temp.fails($q$ select * from private.blocked_words $q$, 'permission denied', 'nobody can read the list');
select pg_temp.fails($q$ select private.has_blocked_word('x') $q$, 'permission denied', 'nobody can try words against it');
select pg_temp.fails($q$ select public.create_trip('blorp trip', 'lake', 3) $q$, 'blocked_word', 'trip name');
select pg_temp.fails($q$ update public.trips set name = 'blorp' $q$, 'blocked_word', 'new trip name');
update public.trips set nights = 4;
select pg_temp.fails($q$ update public.profiles set display_name = 'Blorp' where id = auth.uid() $q$, 'blocked_word', 'your name');
select pg_temp.fails($q$ select public.add_place(pg_temp.id('trip'), 'blorp') $q$, 'blocked_word', 'a place someone typed');
select pg_temp.fails($q$ select public.add_activity(pg_temp.id('trip'), 'blorp') $q$, 'no_place', 'things to do need a place first');
select pg_temp.fails($q$ select public.add_cost(pg_temp.id('trip'), 'blorp', 100, pg_temp.id('ana'), array[pg_temp.id('ana')]) $q$, 'blocked_word', 'what a cost was for');
select pg_temp.fails($q$ insert into public.packing_items (trip_id, added_by, name) values (pg_temp.id('trip'), pg_temp.id('ana'), 'blorp') $q$, 'blocked_word', 'packing');
select pg_temp.fails($q$ insert into public.photo_links (trip_id, added_by, name, url) values (pg_temp.id('trip'), pg_temp.id('ana'), 'blorp', 'https://x.example') $q$, 'blocked_word', 'album name');
select pg_temp.fails($q$ insert into public.bookings (trip_id, added_by, kind, name, start_day, everyone) values (pg_temp.id('trip'), pg_temp.id('ana'), 'other', 'blorp', '2030-01-01', true) $q$, 'blocked_word', 'a shared booking');
insert into public.bookings (trip_id, added_by, kind, name, start_day, everyone) values (pg_temp.id('trip'), pg_temp.id('ana'), 'other', 'blorp', '2030-01-01', false);
select pg_temp.ok((select count(*) = 1 from public.bookings), 'a private booking is not checked');
select pg_temp.fails($q$ update public.bookings set everyone = true $q$, 'blocked_word', 'until it is shared');

reset role;
insert into public.spots (name, region, lat, lon, rank, cover) values ('Blorp', 'Maine, United States', 44, -68, 1, 'lake');
set local role authenticated;
select public.add_place(pg_temp.id('trip'), 'Blorp', (select id from public.search_spots('blorp')));
select pg_temp.ok((select count(*) = 1 from public.places), 'a real place with that name passes');
update public.trips set place_id = (select id from public.places);
select pg_temp.fails($q$ select public.add_activity(pg_temp.id('trip'), 'blorp') $q$, 'blocked_word', 'a thing to do someone typed');

reset role;
insert into auth.users (id, raw_user_meta_data) values ('00000000-0000-4000-8000-000000000009', '{"full_name": "Blorp"}');
select pg_temp.ok((select display_name = 'Traveler' from public.profiles where id = '00000000-0000-4000-8000-000000000009'), 'signing in always works');
rollback;

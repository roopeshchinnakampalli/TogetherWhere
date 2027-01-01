-- Checks venues and addresses in the vote. Everything is rolled back.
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
insert into private.blocked_words values ('blorp') on conflict do nothing;
insert into public.spots (name, region, lat, lon, rank, cover) values ('Testville', 'Maryland, United States', 38.78, -77.01, 1, 'city');
create temp table spot as select id from public.spots where name = 'Testville';
grant select on spot to authenticated;
set local role authenticated;
select pg_temp.act(1);
insert into ids select 'trip', id from public.create_trip('Casino visit', 'city', 0);
create temp table code as select invite_code c from public.trips;
grant select on code to authenticated;
select pg_temp.act(2); select public.join_trip((select c from code));
select pg_temp.act(3); select public.join_trip((select c from code));

-- A venue from Apple Maps: its name and its address, no spot of ours
select pg_temp.act(2);
insert into ids select 'venue', id from public.add_place(pg_temp.id('trip'), 'Live! Casino & Hotel Maryland', null, '  Live! Casino & Hotel Maryland, 7002 Arundel Mills Cir, Hanover, MD  ');
select pg_temp.ok((select address = 'Live! Casino & Hotel Maryland, 7002 Arundel Mills Cir, Hanover, MD' and lat is null from public.places where id = pg_temp.id('venue')), 'a venue keeps its address, trimmed');
select pg_temp.ok((select count(*) = 1 from public.place_votes where place_id = pg_temp.id('venue')), 'and gets its suggester''s vote');
-- The call older apps make still works
insert into ids select 'typed', id from public.add_place(pg_temp.id('trip'), 'Live Casino');
select pg_temp.ok((select address is null and lat is null from public.places where id = pg_temp.id('typed')), 'a typed name has no address');
insert into ids select 'town', id from public.add_place(pg_temp.id('trip'), 'x', (select id from spot), 'ignored');
select pg_temp.ok((select address is null and lat is not null and name = 'Testville' from public.places where id = pg_temp.id('town')), 'a place from our list takes no address');
select pg_temp.fails($q$ select public.add_place(pg_temp.id('trip'), 'Fine name', null, '1 Blorp Street') $q$, 'blocked_word', 'an address is checked for words');
insert into ids select 'long', id from public.add_place(pg_temp.id('trip'), 'Long', null, repeat('a', 10) || repeat(' b', 200));
select pg_temp.ok((select char_length(address) <= 200 from public.places where id = pg_temp.id('long')), 'a long address is cut');

-- Saying where a typed place is
select pg_temp.act(3);
select pg_temp.fails($q$ select public.locate_place(pg_temp.id('typed'), null, 'Somewhere 1') $q$, 'not_allowed', 'someone else on the trip can''t move a suggestion');
select pg_temp.act(4);
select pg_temp.fails($q$ select public.locate_place(pg_temp.id('typed'), null, 'Somewhere 1') $q$, 'not_', 'a stranger can''t either');
select pg_temp.act(2);
select pg_temp.fails($q$ select public.locate_place(pg_temp.id('typed')) $q$, 'nothing_given', 'it needs a spot or an address');
select pg_temp.fails($q$ select public.locate_place(pg_temp.id('typed'), null, 'Blorp Avenue 3') $q$, 'blocked_word', 'the new address is checked for words');
select public.locate_place(pg_temp.id('typed'), null, 'Live! Casino, Hanover, MD');
select pg_temp.ok((select address = 'Live! Casino, Hanover, MD' and name = 'Live Casino' from public.places where id = pg_temp.id('typed')), 'the suggester says where it is, and the name stays');
select pg_temp.ok((select count(*) = 1 from public.place_votes where place_id = pg_temp.id('typed')), 'its votes stay');
select pg_temp.act(1);
select public.locate_place(pg_temp.id('typed'), (select id from spot));
select pg_temp.ok((select address is null and lat = 38.78 and region = 'Maryland, United States' and name = 'Live Casino' from public.places where id = pg_temp.id('typed')), 'the organizer can put it on a town of ours instead');
select pg_temp.fails($q$ update public.places set address = 'x' where id = pg_temp.id('typed') $q$, 'permission denied', 'nobody writes the address directly');
reset role;
rollback;

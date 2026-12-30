-- Checks the trip tools as real sign-ins would meet them. Everything is rolled back.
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
create temp table code as select invite_code c from public.trips;
grant select on code to authenticated;
select pg_temp.act(2); select public.join_trip((select c from code));
select pg_temp.act(3); select public.join_trip((select c from code));
insert into ids select lower(name), id from public.trip_members;

-- Chat link
select pg_temp.act(2);
select public.set_chat_link(pg_temp.id('trip'), ' https://chat.whatsapp.com/abc ');
select pg_temp.ok((select chat_url = 'https://chat.whatsapp.com/abc' from public.trips), 'any friend can add the chat link');
select pg_temp.fails($q$ select public.set_chat_link(pg_temp.id('trip'), 'javascript:alert(1)') $q$, 'check constraint', 'only web links');
select pg_temp.fails($q$ update public.trips set chat_url = 'https://x.example' where false; select 1/0 $q$, 'permission denied', 'the link is only set through its function');
select pg_temp.act(4);
select pg_temp.fails($q$ select public.set_chat_link(pg_temp.id('trip'), 'https://x.example') $q$, 'not_a_member', 'a stranger cannot set the chat link');
select pg_temp.act(3);
select public.set_chat_link(pg_temp.id('trip'), '');
select pg_temp.ok((select chat_url is null from public.trips), 'the link can be taken away');

-- Photo albums
insert into public.photo_links (trip_id, added_by, name, url) values (pg_temp.id('trip'), pg_temp.id('dev'), 'Beach day', 'https://photos.app.goo.gl/x');
select pg_temp.fails($q$ insert into public.photo_links (trip_id, added_by, name, url) values (pg_temp.id('trip'), pg_temp.id('maya'), 'x', 'https://a.example') $q$, 'row-level security', 'you cannot add an album as someone else');
select pg_temp.fails($q$ insert into public.photo_links (trip_id, added_by, name, url) values (pg_temp.id('trip'), pg_temp.id('dev'), 'x', 'http://a.example') $q$, 'check constraint', 'albums need a secure link');
select pg_temp.act(2);
select pg_temp.ok((select count(*) = 1 from public.photo_links), 'friends see the album');
select pg_temp.nothing($q$ delete from public.photo_links $q$, 'a friend cannot remove your album');

-- Bookings
insert into public.bookings (trip_id, added_by, kind, name, start_day, start_time, confirmation, everyone)
  values (pg_temp.id('trip'), pg_temp.id('maya'), 'flight', 'Flight home', '2030-04-18', '08:05', 'SECRET', false);
insert into public.bookings (trip_id, added_by, kind, name, start_day, end_day, confirmation, everyone)
  values (pg_temp.id('trip'), pg_temp.id('maya'), 'stay', 'Cabin', '2030-04-15', '2030-04-18', 'HMQ4TX', true);
select pg_temp.ok((select count(*) = 2 from public.bookings), 'you see your own bookings');
select pg_temp.fails($q$ insert into public.bookings (trip_id, added_by, kind, name, start_day, end_day, everyone) values (pg_temp.id('trip'), pg_temp.id('maya'), 'stay', 'x', '2030-04-15', '2030-04-14', true) $q$, 'check constraint', 'a stay cannot end before it starts');
select pg_temp.act(1);
select pg_temp.ok((select count(*) = 1 and min(name) = 'Cabin' from public.bookings), 'even the organizer cannot see a booking kept private');
select pg_temp.nothing($q$ update public.bookings set everyone = true $q$, 'nobody can edit or open up your booking');
select pg_temp.nothing($q$ delete from public.bookings where not everyone $q$, 'nobody can remove a private booking');
select pg_temp.act(2);
update public.bookings set address = '12 Lake Rd, Lake Placid, NY' where name = 'Cabin';
select pg_temp.ok((select address = '12 Lake Rd, Lake Placid, NY' from public.bookings where name = 'Cabin') and (select address = '' from public.bookings where name = 'Flight home'), 'a booking can have an address, and has none until then');
select pg_temp.fails($q$ update public.bookings set address = repeat('x', 201) where name = 'Cabin' $q$, 'check constraint', 'an address has a limit');
update public.bookings set confirmation = 'NEW123' where name = 'Cabin';
select pg_temp.ok((select confirmation = 'NEW123' from public.bookings where name = 'Cabin'), 'you can edit your own');
select pg_temp.fails($q$ update public.bookings set added_by = pg_temp.id('dev') $q$, 'permission denied', 'a booking cannot be handed to someone else');

-- Who brings what
insert into public.packing_items (trip_id, added_by, name) values (pg_temp.id('trip'), pg_temp.id('maya'), 'Cooler');
select pg_temp.fails($q$ insert into public.packing_items (trip_id, added_by, name, brought_by) values (pg_temp.id('trip'), pg_temp.id('maya'), 'x', pg_temp.id('dev')) $q$, 'row-level security', 'you cannot sign a friend up for something');
select pg_temp.act(3);
update public.packing_items set brought_by = pg_temp.id('dev');
select pg_temp.ok((select brought_by = pg_temp.id('dev') from public.packing_items), 'anyone can take an item');
select pg_temp.act(2);
select pg_temp.nothing($q$ update public.packing_items set brought_by = pg_temp.id('maya') $q$, 'you cannot take over what a friend is bringing');
select pg_temp.act(3);
select pg_temp.fails($q$ update public.packing_items set brought_by = pg_temp.id('ana') $q$, 'row-level security', 'you cannot pass it to a friend');
select pg_temp.nothing($q$ delete from public.packing_items $q$, 'only whoever added it, or the organizer, removes it');

-- How friends pay you
update public.profiles set venmo = 'dev-99', paypal = 'devpays', upi = 'dev.k-1@okhdfcbank' where id = '00000000-0000-4000-8000-000000000003';
select pg_temp.fails($q$ update public.profiles set venmo = 'a/b?x=1' where id = '00000000-0000-4000-8000-000000000003' $q$, 'check constraint', 'a payment name cannot carry a link');
select pg_temp.fails($q$ update public.profiles set upi = 'dev@bank&am=1' where id = '00000000-0000-4000-8000-000000000003' $q$, 'check constraint', 'nor can a UPI ID');
select pg_temp.act(1);
select pg_temp.ok((select venmo = 'dev-99' and upi = 'dev.k-1@okhdfcbank' from public.profiles where display_name = 'Dev'), 'friends on a trip see it');
select pg_temp.nothing($q$ update public.profiles set venmo = 'mine' where display_name = 'Dev' $q$, 'nobody can change where your money goes');

-- Dollars or rupees
select pg_temp.ok((select currency = 'USD' from public.trips), 'a trip made without a currency is in dollars');
update public.trips set currency = 'INR';
select pg_temp.ok((select currency = 'INR' from public.trips), 'the organizer can switch to rupees');
select pg_temp.fails($q$ update public.trips set currency = 'EUR' $q$, 'check constraint', 'only dollars or rupees');
select public.add_cost(pg_temp.id('trip'), 'Van', 180000, pg_temp.id('ana'), array[pg_temp.id('ana'), pg_temp.id('maya')]);
select pg_temp.fails($q$ update public.trips set currency = 'USD' $q$, 'has_costs', 'the currency is fixed once there are costs');
update public.trips set name = 'Goa' where currency = 'INR';
select pg_temp.ok((select name = 'Goa' from public.trips), 'the rest of the trip can still change');
select pg_temp.act(4);
select pg_temp.ok((select currency = 'INR' from public.create_trip('Goa', 'beach', 3, 'INR')), 'a trip can start in rupees');
select public.leave_trip((select id from public.trips));

-- Strangers
select pg_temp.act(4);
select pg_temp.ok((select count(*) = 0 from public.photo_links) and (select count(*) = 0 from public.bookings)
  and (select count(*) = 0 from public.packing_items) and (select count(*) = 1 from public.profiles), 'a stranger sees nothing');
select pg_temp.fails($q$ insert into public.packing_items (trip_id, added_by, name) values (pg_temp.id('trip'), pg_temp.id('dev'), 'x') $q$, 'row-level security', 'a stranger cannot add anything');

-- Leaving
select pg_temp.act(3);
insert into public.bookings (trip_id, added_by, kind, name, start_day, confirmation, everyone) values (pg_temp.id('trip'), pg_temp.id('dev'), 'flight', 'Dev flies', '2030-04-15', 'SECRET2', false);
select public.delete_my_account();   -- the same as leaving, and more
select pg_temp.act(2);
select pg_temp.ok((select brought_by is null from public.packing_items), 'what someone was bringing is needed again when they go');
reset role;
select pg_temp.ok(not exists (select 1 from public.bookings where confirmation = 'SECRET2'), 'deleting an account deletes private bookings');
set local role authenticated;
select public.leave_trip(pg_temp.id('trip'));
select pg_temp.ok((select count(*) = 0 from public.bookings), 'after leaving you see no bookings');
reset role;
select pg_temp.ok((select count(*) = 1 and min(name) = 'Cabin' from public.bookings), 'leaving deletes private bookings and keeps shared ones');

-- Limits
set local role authenticated;
select pg_temp.act(1);
insert into public.packing_items (trip_id, added_by, name) select pg_temp.id('trip'), pg_temp.id('ana'), 'Item ' || i from generate_series(1, 99) i;
select pg_temp.fails($q$ insert into public.packing_items (trip_id, added_by, name) values (pg_temp.id('trip'), pg_temp.id('ana'), 'One more') $q$, 'too_many_items', 'a trip holds up to 100 things');
rollback;

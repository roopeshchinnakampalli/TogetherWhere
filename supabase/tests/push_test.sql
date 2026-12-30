-- Checks who is told about what. Everything is rolled back.
begin;
create function pg_temp.act(who int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-00000000000' || who, 'role', 'authenticated')::text, true) $$;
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
-- "Ana: words | Maya: words" for everything since the last look
create function pg_temp.told() returns text language plpgsql security definer as $$
  declare t text; begin
    select string_agg(left(d.token, 3) || ': ' || p.body, ' | ' order by d.token, p.body) into t from private.pushes p join public.devices d using (token);
    delete from private.pushes; return coalesce(t, 'nobody'); end $$;
create function pg_temp.hears(want text, what text) returns void language plpgsql as $$
  declare got text := pg_temp.told(); begin if got <> want then raise exception 'FAILED: % (%)', what, got; end if; raise notice 'ok  %', what; end $$;

insert into auth.users (id, raw_user_meta_data) select ('00000000-0000-4000-8000-00000000000' || i)::uuid,
  json_build_object('full_name', (array['Ana','Maya','Dev','Zed'])[i])::jsonb from generate_series(1, 4) i;
set local role authenticated;
select pg_temp.act(1); select public.register_device('ana' || repeat('0', 61), 'ios', 'America/New_York');
select pg_temp.act(2); select public.register_device('may' || repeat('0', 61), 'ios', 'Asia/Kolkata');
select pg_temp.act(3); select public.register_device('dev' || repeat('0', 61), 'ios', 'Nowhere/Land');
select pg_temp.ok((select tz = 'UTC' from public.devices), 'an unknown time zone is UTC, and only your own phone shows');
select pg_temp.fails($$select public.register_device('short', 'ios')$$, 'bad_token', 'a token has to look like one');

select pg_temp.act(1);
insert into ids select 'trip', id from public.create_trip('Spring getaway', 'lake', 3);
create temp table code as select invite_code c from public.trips;
grant select on code to authenticated;
select pg_temp.hears('nobody', 'starting a trip tells nobody');
select pg_temp.act(2); select public.join_trip((select c from code));
select pg_temp.hears('ana: Maya joined the trip.', 'a friend joins');
select public.join_trip((select c from code));
select pg_temp.hears('nobody', 'joining twice is told once');
select pg_temp.act(3); select public.join_trip((select c from code));
select pg_temp.hears('ana: Dev joined the trip. | may: Dev joined the trip.', 'everyone but the one who joined');
insert into ids select lower(name), id from public.trip_members;

-- Dates and place
select pg_temp.act(1);
update public.trips set start_date = '2027-04-15';
select pg_temp.hears('dev: Ana set the dates: April 15 to 18. | may: Ana set the dates: April 15 to 18.', 'the dates are set');
update public.trips set start_date = '2027-04-29';
select pg_temp.hears('dev: Ana changed the dates: April 29 to May 2. | may: Ana changed the dates: April 29 to May 2.', 'and changed');
update public.trips set nights = 0;
select pg_temp.hears('dev: Ana changed the dates: April 29. | may: Ana changed the dates: April 29.', 'a day trip has one day');
update public.trips set name = 'Lake days', start_date = '2027-04-29';
select pg_temp.hears('nobody', 'a new name or the same dates are not news');
update public.trips set start_date = null;
select pg_temp.hears('nobody', 'nor are cleared dates');
select pg_temp.act(3);
insert into ids select 'tahoe', id from public.add_place(pg_temp.id('trip'), 'Lake Tahoe');
select pg_temp.hears('ana: Dev suggested Lake Tahoe. | may: Dev suggested Lake Tahoe.', 'a place is suggested');
select pg_temp.act(2); insert into public.blocks (blocked_id) values ('00000000-0000-4000-8000-000000000003');
select pg_temp.act(3); select public.add_place(pg_temp.id('trip'), 'Banff');
select pg_temp.hears('ana: Dev suggested Banff.', 'not to someone who blocked them');
select pg_temp.act(2); delete from public.blocks;
insert into public.place_votes (trip_id, place_id, member_id) values (pg_temp.id('trip'), pg_temp.id('tahoe'), pg_temp.id('maya'));
select pg_temp.hears('nobody', 'votes are silent');
select pg_temp.act(1);
update public.trips set place_id = pg_temp.id('tahoe');
select pg_temp.hears('dev: You’re going to Lake Tahoe. | may: You’re going to Lake Tahoe.', 'the place is picked');

-- Costs and payments
select public.add_cost(pg_temp.id('trip'), 'Cabin', 10000, pg_temp.id('ana'), array[pg_temp.id('ana'), pg_temp.id('dev')]);
select pg_temp.hears('dev: Ana added a cost you share: Cabin.', 'only those who share a cost');
select public.add_cost(pg_temp.id('trip'), 'Boat', 4000, pg_temp.id('maya'), array[pg_temp.id('dev')]);
select pg_temp.hears('dev: Ana added a cost you share: Boat. | may: Ana added a cost you paid: Boat.', 'and whoever paid it');
select pg_temp.act(3);
insert into public.payments (trip_id, from_member, to_member, amount_cents, recorded_by) values (pg_temp.id('trip'), pg_temp.id('dev'), pg_temp.id('ana'), 5000, pg_temp.id('dev'));
reset role;
select pg_temp.ok((select payment_id is not null and page = 'settle' from private.pushes), 'a payment to answer carries its id');
set local role authenticated;
select pg_temp.hears('ana: Dev says they paid you back.', 'a payment is marked');
select pg_temp.act(1); select public.answer_payment((select id from public.payments), false);
select pg_temp.hears('dev: Ana hasn’t received your payment yet.', 'it did not arrive');
select public.answer_payment((select id from public.payments), false);
select pg_temp.hears('nobody', 'saying so twice is told once');
select pg_temp.act(3);
insert into public.payments (trip_id, from_member, to_member, amount_cents, recorded_by) values (pg_temp.id('trip'), pg_temp.id('dev'), pg_temp.id('ana'), 5000, pg_temp.id('dev'));
select pg_temp.told();
select pg_temp.act(1); select public.answer_payment((select id from public.payments where declined_at is null), true);
select pg_temp.hears('dev: Ana got your payment.', 'it arrived');
select pg_temp.act(2); select public.leave_trip(pg_temp.id('trip'));
select pg_temp.hears('nobody', 'leaving is silent');
select pg_temp.act(3);
insert into public.payments (trip_id, from_member, to_member, amount_cents, recorded_by) values (pg_temp.id('trip'), pg_temp.id('dev'), pg_temp.id('maya'), 4000, pg_temp.id('dev'));
select pg_temp.hears('ana: Dev says they paid Maya back.', 'the organizer answers for someone who left');
select pg_temp.act(2); select public.join_trip((select c from code));
select pg_temp.hears('ana: Maya joined the trip. | dev: Maya joined the trip.', 'coming back is joining');

-- Choices
insert into public.notification_choices (plans, reminder) values (false, false);
select pg_temp.fails($$insert into public.notification_choices (user_id) values ('00000000-0000-4000-8000-000000000001')$$, 'row-level security', 'nobody chooses for a friend');
select pg_temp.act(1);
update public.trips set start_date = '2027-04-15', nights = 3;
select pg_temp.hears('dev: Ana set the dates: April 15 to 18.', 'switched off is off');
select pg_temp.act(2); update public.notification_choices set plans = true, reminder = true;

-- The day before, at 9 where each phone is
reset role;
select private.push_round('2027-04-14 03:35+00');
select pg_temp.hears('may: Your trip to Lake Tahoe starts tomorrow.', '9 in the morning in India');
select private.push_round('2027-04-14 09:00+00'); select private.push_round('2027-04-14 09:05+00');
select pg_temp.hears('dev: Your trip to Lake Tahoe starts tomorrow.', 'once, not every round');
select private.push_round('2027-04-14 13:59+00');
select pg_temp.hears('ana: Your trip to Lake Tahoe starts tomorrow.', 'then in New York');
select private.push_round('2027-04-15 13:30+00');
select pg_temp.hears('nobody', 'and not on the day itself');

-- Handing over
select pg_temp.act(1);
select public.add_cost(pg_temp.id('trip'), 'Dinner', 3000, pg_temp.id('ana'), array[pg_temp.id('maya'), pg_temp.id('dev')]);
select pg_temp.fails($$select public.claim_pushes('guess')$$, 'not_allowed', 'a call without the key gets nothing');
create temp table got as select public.claim_pushes((select key from private.push_setup)) j;
select pg_temp.ok((select jsonb_array_length(j) = 2 from got), 'both are handed over');
select pg_temp.ok(public.claim_pushes((select key from private.push_setup)) = '[]', 'only once');
update private.pushes set claimed_at = now() - interval '3 minutes';
select public.pushes_done(array[(select (j->0->>'id')::uuid from got)], array[(select j->0->>'token' from got)], '{}', '{}');
select pg_temp.ok(jsonb_array_length(public.claim_pushes((select key from private.push_setup))) = 1, 'one that was not heard of goes again');
select pg_temp.ok((select count(*) = 1 from public.devices where sandbox), 'the right service is remembered');
update private.pushes set claimed_at = null, done_at = null;
update public.devices set user_id = '00000000-0000-4000-8000-000000000004' where token like 'may%';
select pg_temp.ok(jsonb_array_length(public.claim_pushes((select key from private.push_setup))) = 1, 'a phone that changed hands gets nothing meant for the last person');
select public.pushes_done('{}', '{}', '{}', array(select token from public.devices where token like 'dev%'));
select pg_temp.ok((select count(*) = 2 from public.devices), 'a phone without the app is forgotten');
set local role authenticated;
select pg_temp.fails('select * from private.push_setup', 'permission denied', 'the key stays hidden');
select pg_temp.fails($$select public.claim_pushes('x')$$, 'permission denied', 'the app cannot take them');
select pg_temp.fails('select private.push_round()', 'permission denied', 'nor start a round');

-- No flood
select pg_temp.act(1);
do $$ begin for i in 1..45 loop perform public.add_cost(pg_temp.id('trip'), 'Snack', 100, pg_temp.id('ana'), array[pg_temp.id('ana')]); end loop; end $$;
select pg_temp.act(4); select public.join_trip((select c from code)); select pg_temp.told();
insert into ids select 'zed', id from public.trip_members where name = 'Zed';
do $$ begin for i in 1..45 loop perform public.add_cost(pg_temp.id('trip'), 'Snack', 100, pg_temp.id('ana'), array[pg_temp.id('ana')]); end loop; end $$;
reset role;
select pg_temp.ok((select count(*) = 30 from private.pushes), 'thirty an hour at most');
rollback;

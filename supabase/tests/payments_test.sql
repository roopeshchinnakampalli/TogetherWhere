-- Checks that a payment counts once the person who was owed confirms it. Everything is rolled back.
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


select pg_temp.act(1);
select public.add_cost(pg_temp.id('trip'), 'Cabin', 10000, pg_temp.id('ana'), array[pg_temp.id('ana'), pg_temp.id('dev')]);
create function pg_temp.pay(a text, b text, cents int, me text) returns text language sql as $$
  select format('insert into public.payments (trip_id, from_member, to_member, amount_cents, recorded_by) values (%L, %L, %L, %s, %L)',
    pg_temp.id('trip'), pg_temp.id(a), pg_temp.id(b), cents, pg_temp.id(me)) $$;
create function pg_temp.answer(arrived boolean) returns text language sql as $$
  select format('select public.answer_payment(%L, %L)', (select id from public.payments order by created_at desc limit 1), arrived) $$;
create function pg_temp.dev() returns bigint language sql as $$ select net_cents from public.trip_balances(pg_temp.id('trip')) where name = 'Dev' $$;
create function pg_temp.owed() returns bigint language sql as $$ select count(*) from public.trip_settlements(pg_temp.id('trip')) $$;

-- Marking
select pg_temp.fails(pg_temp.pay('ana', 'dev', 5000, 'ana'), 'already_settled', 'nobody can pay what they do not owe');
select pg_temp.fails(pg_temp.pay('dev', 'ana', 5001, 'ana'), 'already_settled', 'or more than they owe');
select pg_temp.act(2);
select pg_temp.fails(pg_temp.pay('dev', 'ana', 5000, 'maya'), 'not_your_payment', 'a friend cannot mark it for them');
select pg_temp.act(3);
do $$ begin execute pg_temp.pay('dev', 'ana', 5000, 'dev'); end $$;
select pg_temp.ok(pg_temp.dev() = -5000, 'the balance stays while it waits');
select pg_temp.ok(pg_temp.owed() = 0, 'but it is off the list to settle');
select pg_temp.fails(pg_temp.pay('dev', 'ana', 5000, 'dev'), 'already_settled', 'so it cannot be marked twice');
select pg_temp.fails(pg_temp.answer(true), 'not_your_payment', 'the payer cannot confirm it');
select pg_temp.fails('update public.payments set confirmed_at = now()', 'permission denied', 'not even directly');
select pg_temp.act(2);
select pg_temp.fails(pg_temp.answer(true), 'not_your_payment', 'nor can a friend');
select pg_temp.nothing('delete from public.payments', 'a friend cannot take it back');
select pg_temp.act(1);
select pg_temp.fails(pg_temp.pay('dev', 'ana', 5000, 'ana'), 'already_settled', 'the person who was owed answers it instead of adding another');
select pg_temp.nothing('delete from public.payments', 'they cannot make it vanish without an answer');

-- Not received
do $$ begin execute pg_temp.answer(false); end $$;
select pg_temp.ok(pg_temp.owed() = 1 and pg_temp.dev() = -5000, 'not received: it is owed again');
select pg_temp.ok((select count(*) = 1 from public.payments where declined_at is not null), 'and the payer can see why');
select pg_temp.fails(pg_temp.answer(true), 'already_answered', 'the answer stands');
select pg_temp.act(3);
do $$ begin execute pg_temp.pay('dev', 'ana', 5000, 'dev'); end $$;
select pg_temp.ok((select count(*) = 1 from public.payments where declined_at is null), 'marking it paid again replaces the old one');

-- Taking it back
delete from public.payments;
select pg_temp.ok((select count(*) = 0 from public.payments) and pg_temp.owed() = 1, 'the payer can take it back while it waits');
do $$ begin execute pg_temp.pay('dev', 'ana', 5000, 'dev'); end $$;

-- Confirmed
select pg_temp.act(1);
do $$ begin execute pg_temp.answer(true); execute pg_temp.answer(true); end $$;
select pg_temp.ok(pg_temp.dev() = 0 and pg_temp.owed() = 0, 'confirmed: everyone is square, and confirming twice is fine');
select pg_temp.act(3);
select pg_temp.nothing('delete from public.payments', 'the payer cannot undo it now');
select pg_temp.act(1);
delete from public.payments;
select pg_temp.ok(pg_temp.dev() = -5000, 'the person who was paid can undo it');
do $$ begin execute pg_temp.pay('dev', 'ana', 5000, 'ana'); end $$;
select pg_temp.ok(pg_temp.dev() = 0, 'they can also say they got it before anyone marks it');
delete from public.payments;
select pg_temp.act(3);
insert into public.payments (trip_id, from_member, to_member, amount_cents, recorded_by, cash)
  values (pg_temp.id('trip'), pg_temp.id('dev'), pg_temp.id('ana'), 5000, pg_temp.id('dev'), true);
select pg_temp.ok((select cash and confirmed_at is null from public.payments), 'cash waits to be confirmed too');
select pg_temp.act(1);
do $$ begin execute pg_temp.answer(true); end $$;

-- Someone who left
select public.add_cost(pg_temp.id('trip'), 'Boat', 4000, pg_temp.id('maya'), array[pg_temp.id('maya'), pg_temp.id('dev')]);
select pg_temp.fails(pg_temp.pay('dev', 'maya', 2000, 'ana'), 'not_your_payment', 'the organizer cannot answer for a friend');
select pg_temp.act(2);
select public.leave_trip(pg_temp.id('trip'));
select pg_temp.act(3);
do $$ begin execute pg_temp.pay('dev', 'maya', 2000, 'dev'); end $$;
select pg_temp.ok(pg_temp.dev() = -2000, 'a payment to someone who left waits too');
select pg_temp.act(4);
select pg_temp.fails(format('select public.answer_payment(%L, true)', gen_random_uuid()), 'not_your_payment', 'a stranger cannot answer');
select pg_temp.act(1);
do $$ declare p uuid := (select id from public.payments where confirmed_at is null); begin perform public.answer_payment(p, true); end $$;
select pg_temp.ok(pg_temp.dev() = 0, 'and the organizer confirms it for them');
rollback;

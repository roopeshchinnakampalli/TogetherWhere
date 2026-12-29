-- Checks the age check. Everything is rolled back.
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


-- Age check
select pg_temp.act(1);
select pg_temp.ok((select count(*) = 0 from public.age_checks), 'nobody has confirmed at first');
select pg_temp.fails($q$ select public.confirm_age('FR') $q$, 'check constraint', 'only the three answers');
select public.confirm_age('IN');
select public.confirm_age('US');
select pg_temp.ok((select count(*) = 1 and min(country) = 'US' from public.age_checks), 'the last answer counts');
select pg_temp.fails($q$ update public.age_checks set country = 'IN' $q$, 'permission denied', 'it only changes through its function');
select pg_temp.act(2);
select pg_temp.ok((select count(*) = 0 from public.age_checks), 'friends on the trip cannot see it');
select public.confirm_age('other');
select public.delete_my_account();
reset role;
select pg_temp.ok((select count(*) = 1 from public.age_checks), 'deleting an account deletes it');
set local role authenticated;

rollback;

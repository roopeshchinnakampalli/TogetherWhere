-- Push notifications. Triggers write down who should hear about what, one row per phone, and the
-- "notify" function sends the rows through Apple. A problem here never gets in the way of what
-- someone was doing: the cost is added even if nobody can be told.

do $$ begin
  -- Not there on the plain Postgres that the tests use
  if exists (select 1 from pg_available_extensions where name = 'pg_net') then create extension if not exists pg_net with schema extensions; end if;
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then create extension if not exists pg_cron; end if;
end $$;

-- Which ones someone wants. No row means all of them.
create table public.notification_choices (
  user_id  uuid primary key default auth.uid() references public.profiles (id) on delete cascade,
  plans    boolean not null default true,   -- dates and place
  people   boolean not null default true,   -- friends joining
  money    boolean not null default true,   -- costs and payments
  reminder boolean not null default true    -- the day before
);
alter table public.notification_choices enable row level security;
revoke all on public.notification_choices from anon, authenticated;
grant select, insert, update on public.notification_choices to authenticated;
create policy choices_read on public.notification_choices for select to authenticated using (user_id = (select auth.uid()));
create policy choices_add on public.notification_choices for insert to authenticated with check (user_id = (select auth.uid()));
create policy choices_edit on public.notification_choices for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

alter table public.devices
  add column tz text not null default 'UTC',   -- for reminders in the morning where the phone is
  add column sandbox boolean;                  -- Apple has a separate service for apps installed from Xcode. Null until one of them took a notification.

-- The new last argument has a default, so a call without it still works
drop function public.register_device(text, text);
create function public.register_device(p_token text, p_platform text, p_tz text default 'UTC') returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := (select auth.uid());
  zone text := coalesce((select name from pg_catalog.pg_timezone_names where name = p_tz), 'UTC');
begin
  if me is null then raise exception 'not_signed_in'; end if;
  if p_token is null or char_length(p_token) not between 32 and 400 then raise exception 'bad_token'; end if;
  insert into public.devices (token, user_id, platform, tz) values (p_token, me, p_platform, zone)
    on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, tz = excluded.tz, updated_at = now();
  -- Ten phones are plenty, and old ones go first
  delete from public.devices where user_id = me and token in (
    select token from public.devices where user_id = me order by updated_at desc, token offset 10);
end;
$$;

create table private.pushes (
  id         uuid primary key default gen_random_uuid(),
  token      text not null references public.devices (token) on delete cascade,
  user_id    uuid not null,           -- the phone may change hands before this is sent
  kind       text not null check (kind in ('plans', 'people', 'money', 'reminder')),
  title      text not null,
  body       text not null,
  trip_id    uuid not null references public.trips (id) on delete cascade,
  page       text not null,           -- what a tap opens
  payment_id uuid,                    -- one that can be answered from the Lock Screen
  replaces   text,                    -- a newer one with the same name takes the place of the older one on the phone
  created_at timestamptz not null default now(),
  tries      integer not null default 0,
  claimed_at timestamptz,
  done_at    timestamptz
);
create index pushes_token_idx on private.pushes (token, created_at);
create index pushes_trip_idx on private.pushes (trip_id);
create index pushes_waiting_idx on private.pushes (created_at) where done_at is null;
create unique index pushes_one_reminder_idx on private.pushes (token, replaces) where kind = 'reminder';

-- Where the function is, and the word that proves a call comes from here. The address is filled in on the live database only.
create table private.push_setup (
  one boolean primary key default true check (one),
  url text,
  key text not null default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
);
insert into private.push_setup default values;
alter table private.pushes enable row level security;
alter table private.push_setup enable row level security;
revoke all on private.pushes, private.push_setup from public, anon, authenticated;

-- Wakes the function. The call goes out after the change is saved, and doesn't wait for an answer.
create function private.send_pushes() returns void
language plpgsql security definer set search_path = '' as $$
declare
  s private.push_setup;
begin
  select * into s from private.push_setup;
  if s.url is null then return; end if;
  perform net.http_post(url := s.url, headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-key', s.key), body := '{}'::jsonb);
end;
$$;

-- Writes down one notification for each phone of these members, leaving out whoever did it,
-- anyone who left, and anyone who switched this kind off
create function private.push(p_trip uuid, p_kind text, p_to uuid[], p_body text, p_page text,
  p_replaces text default null, p_payment uuid default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.pushes (token, user_id, kind, title, body, trip_id, page, payment_id, replaces)
    select d.token, m.user_id, p_kind, t.name, p_body, t.id, p_page, p_payment, p_replaces
    from public.trip_members m
    join public.trips t on t.id = m.trip_id
    join public.devices d on d.user_id = m.user_id and d.platform = 'ios'
    left join public.notification_choices c on c.user_id = m.user_id
    where m.trip_id = p_trip and m.id = any (p_to) and m.left_at is null
      and m.user_id is distinct from (select auth.uid())
      and coalesce(case p_kind when 'plans' then c.plans when 'people' then c.people else c.money end, true)
      -- One friend can't flood another
      and (select count(*) from private.pushes o where o.token = d.token and o.created_at > now() - interval '1 hour') < 30;
  if found then perform private.send_pushes(); end if;
exception when others then
  raise warning 'push: %', sqlerrm;
end;
$$;

-- Everyone on the trip. With p_quiet, without the people who blocked whoever did it.
create function private.everyone(p_trip uuid, p_quiet boolean default false) returns uuid[]
language sql stable security definer set search_path = '' as $$
  select array_agg(m.id) from public.trip_members m
  where m.trip_id = p_trip and m.left_at is null
    and not (p_quiet and exists (select 1 from public.blocks b where b.user_id = m.user_id and b.blocked_id = (select auth.uid())));
$$;

-- The name of whoever is doing this
create function private.my_name(p_trip uuid) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce((select name from public.trip_members where id = private.my_member(p_trip)), 'Someone');
$$;

-- "April 15 to 18", "April 29 to May 2", or "April 15" for a day trip
create function private.day_words(p_start date, p_nights integer) returns text
language sql immutable set search_path = '' as $$
  select to_char(p_start, 'FMMonth FMDD') || case
    when p_nights = 0 then ''
    when date_trunc('month', p_start) = date_trunc('month', p_start + p_nights) then ' to ' || to_char(p_start + p_nights, 'FMDD')
    else ' to ' || to_char(p_start + p_nights, 'FMMonth FMDD') end;
$$;

create function private.tell_plans() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.start_date is not null and (new.start_date is distinct from old.start_date or new.nights <> old.nights) then
    perform private.push(new.id, 'plans', private.everyone(new.id), private.my_name(new.id)
      || case when old.start_date is null then ' set the dates: ' else ' changed the dates: ' end
      || private.day_words(new.start_date, new.nights) || '.', 'dates', 'dates:' || new.id);
  end if;
  if new.place_id is not null and new.place_id is distinct from old.place_id then
    perform private.push(new.id, 'plans', private.everyone(new.id),
      'You’re going to ' || (select name from public.places where id = new.place_id) || '.', 'places', 'place:' || new.id);
  end if;
  return null;
end;
$$;
create trigger tell_plans after update of start_date, nights, place_id on public.trips
  for each row execute function private.tell_plans();

create function private.tell_place() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.push(new.trip_id, 'plans', private.everyone(new.trip_id, true),
    private.my_name(new.trip_id) || ' suggested ' || new.name || '.', 'places', 'idea:' || new.suggested_by);
  return null;
end;
$$;
create trigger tell_place after insert on public.places for each row execute function private.tell_place();

create function private.tell_joined() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.push(new.trip_id, 'people', private.everyone(new.trip_id, true), new.name || ' joined the trip.', 'people', 'joined:' || new.id);
  return null;
end;
$$;
create trigger tell_joined after insert on public.trip_members
  for each row when (new.role <> 'organizer') execute function private.tell_joined();
create trigger tell_rejoined after update on public.trip_members
  for each row when (old.left_at is not null and new.left_at is null) execute function private.tell_joined();

-- Once for all the shares of a cost. The amount stays out, since others may see the screen.
create function private.tell_cost() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  c record;
begin
  for c in select k.id, k.trip_id, k.what, k.paid_by, array_agg(s.member_id) as sharing
      from added s join public.costs k on k.id = s.cost_id group by k.id loop
    perform private.push(c.trip_id, 'money', c.sharing, private.my_name(c.trip_id) || ' added a cost you share: ' || c.what || '.', 'costs');
    if not c.paid_by = any (c.sharing) then
      perform private.push(c.trip_id, 'money', array[c.paid_by], private.my_name(c.trip_id) || ' added a cost you paid: ' || c.what || '.', 'costs');
    end if;
  end loop;
  return null;
end;
$$;
create trigger tell_cost after insert on public.cost_shares referencing new table as added
  for each statement execute function private.tell_cost();

create function private.tell_payment() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  payer text := (select name from public.trip_members where id = new.from_member);
  paid public.trip_members;
begin
  select * into paid from public.trip_members where id = new.to_member;
  if new.confirmed_at is not null then
    perform private.push(new.trip_id, 'money', array[new.from_member], paid.name || ' got your payment.', 'settle', 'pay:' || new.id);
  elsif new.declined_at is not null then
    perform private.push(new.trip_id, 'money', array[new.from_member], paid.name || ' hasn’t received your payment yet.', 'settle', 'pay:' || new.id);
  elsif paid.left_at is null then
    perform private.push(new.trip_id, 'money', array[new.to_member], payer || ' says they paid you back.', 'settle', 'pay:' || new.id, new.id);
  else
    -- The organizer answers for someone who left
    perform private.push(new.trip_id, 'money', (select array_agg(id) from public.trip_members where trip_id = new.trip_id and role = 'organizer'),
      payer || ' says they paid ' || paid.name || ' back.', 'settle', 'pay:' || new.id, new.id);
  end if;
  return null;
end;
$$;
create trigger tell_payment after insert on public.payments for each row execute function private.tell_payment();
create trigger tell_answer after update on public.payments
  for each row when (old.confirmed_at is distinct from new.confirmed_at or old.declined_at is distinct from new.declined_at)
  execute function private.tell_payment();

-- Every few minutes: the reminder at 9 in the morning on the day before, and anything that didn't get through
create function private.push_round(p_now timestamptz default now()) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.pushes where created_at < p_now - interval '7 days';
  insert into private.pushes (token, user_id, kind, title, body, trip_id, page, replaces, created_at)
    select d.token, m.user_id, 'reminder', t.name,
      'Your trip' || coalesce(' to ' || p.name, '') || ' starts tomorrow.', t.id, 'trip', 'soon:' || t.id, p_now
    from public.devices d
    join public.trip_members m on m.user_id = d.user_id and m.left_at is null
    join public.trips t on t.id = m.trip_id
    left join public.places p on p.id = t.place_id
    left join public.notification_choices c on c.user_id = d.user_id
    where d.platform = 'ios' and coalesce(c.reminder, true)
      and extract(hour from p_now at time zone d.tz) = 9
      and t.start_date = (p_now at time zone d.tz)::date + 1
    on conflict do nothing;
  if exists (select 1 from private.pushes where done_at is null and tries < 3 and created_at > p_now - interval '6 hours') then
    perform private.send_pushes();
  end if;
end;
$$;

-- What the function calls. It hands over each row once, and again if nothing was heard for two minutes.
create function public.claim_pushes(p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  found_rows jsonb;
begin
  if not exists (select 1 from private.push_setup where key = p_key) then raise exception 'not_allowed'; end if;
  with due as (
    select p.id from private.pushes p join public.devices d on d.token = p.token and d.user_id = p.user_id
    where p.done_at is null and p.tries < 3 and p.created_at > now() - interval '6 hours'
      and (p.claimed_at is null or p.claimed_at < now() - interval '2 minutes')
    order by p.created_at limit 200 for update of p skip locked
  ), taken as (
    update private.pushes p set claimed_at = now(), tries = p.tries + 1 from due where p.id = due.id returning p.*
  )
  select jsonb_agg(jsonb_build_object('id', t.id, 'token', t.token, 'sandbox', d.sandbox, 'title', t.title, 'body', t.body,
      'trip', t.trip_id, 'page', t.page, 'payment', t.payment_id, 'replaces', t.replaces) order by t.created_at)
    into found_rows from taken t join public.devices d on d.token = t.token;
  return coalesce(found_rows, '[]');
end;
$$;

-- p_sandbox and p_production: phones that took one from that service. p_gone: phones that Apple says no longer have the app.
create function public.pushes_done(p_ids uuid[], p_sandbox text[], p_production text[], p_gone text[]) returns void
language sql security definer set search_path = '' as $$
  update private.pushes set done_at = now() where id = any (p_ids);
  update public.devices set sandbox = true where token = any (p_sandbox) and sandbox is distinct from true;
  update public.devices set sandbox = false where token = any (p_production) and sandbox is distinct from false;
  delete from public.devices where token = any (p_gone);
$$;

revoke execute on function public.register_device(text, text, text), public.claim_pushes(text),
  public.pushes_done(uuid[], text[], text[], text[]), private.send_pushes(), private.push(uuid, text, uuid[], text, text, text, uuid),
  private.everyone(uuid, boolean), private.my_name(uuid), private.day_words(date, integer), private.tell_plans(), private.tell_place(),
  private.tell_joined(), private.tell_cost(), private.tell_payment(), private.push_round(timestamptz) from public, anon, authenticated;
grant execute on function public.register_device(text, text, text) to authenticated;
grant execute on function public.claim_pushes(text), public.pushes_done(uuid[], text[], text[], text[]) to service_role;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('push-round', '*/5 * * * *', 'select private.push_round()');
    -- pg_cron writes a line for every round and never throws one away
    perform cron.schedule('push-round-log', '30 4 * * *', 'delete from cron.job_run_details where end_time < now() - interval ''3 days''');
  end if;
end $$;

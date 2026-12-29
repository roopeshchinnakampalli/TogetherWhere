-- A payment counts once the person who was owed says it arrived. Until then it waits: the balance
-- stays as it was, but the same debt can't be marked paid again.
--
--   waiting    neither date is set
--   confirmed  confirmed_at is set, and only these change what people owe
--   declined   declined_at is set: "I haven't received it". The debt is back on the list.

alter table public.payments
  add column confirmed_at timestamptz,
  add column declined_at timestamptz,
  add column cash boolean not null default false,   -- handed over in person
  add check (confirmed_at is null or declined_at is null);

grant insert (cash) on public.payments to authenticated;

-- Everything recorded so far was counted straight away
update public.payments set confirmed_at = created_at;

-- What each person is up or down. "p_waiting" also counts payments that nobody confirmed yet.
create function private.trip_net(p_trip uuid, p_waiting boolean)
returns table (member_id uuid, name text, net_cents bigint, here boolean, joined_at timestamptz)
language sql stable security definer set search_path = '' as $$
  with paid as (
    select from_member, to_member, amount_cents from public.payments
    where trip_id = p_trip and declined_at is null and (p_waiting or confirmed_at is not null)
  )
  select m.id, m.name, (
      coalesce((select sum(amount_cents) from public.costs where paid_by = m.id), 0)
    - coalesce((select sum(share_cents) from public.cost_shares s where s.member_id = m.id), 0)
    + coalesce((select sum(amount_cents) from paid where from_member = m.id), 0)
    - coalesce((select sum(amount_cents) from paid where to_member = m.id), 0))::bigint,
    m.left_at is null, m.joined_at
  from public.trip_members m
  where m.trip_id = p_trip and private.is_member(p_trip);
$$;

create or replace function public.trip_balances(p_trip uuid)
returns table (member_id uuid, name text, net_cents bigint)
language sql stable security definer set search_path = '' as $$
  select n.member_id, n.name, n.net_cents from private.trip_net(p_trip, false) n
  where n.here or n.net_cents <> 0 order by n.joined_at, n.member_id;
$$;

-- A short list of payments that makes everyone square, leaving out what is waiting to be confirmed
create or replace function public.trip_settlements(p_trip uuid)
returns table (from_member uuid, to_member uuid, amount_cents bigint)
language plpgsql stable security definer set search_path = '' as $$
declare
  ids uuid[];
  net bigint[];
  lo integer;
  hi integer;
begin
  select array_agg(n.member_id order by n.member_id), array_agg(n.net_cents order by n.member_id)
    into ids, net from private.trip_net(p_trip, true) n;
  loop
    select i into lo from generate_subscripts(net, 1) i order by net[i], i limit 1;
    select i into hi from generate_subscripts(net, 1) i order by net[i] desc, i limit 1;
    exit when lo is null or net[lo] >= 0 or net[hi] <= 0;
    from_member := ids[lo];
    to_member := ids[hi];
    amount_cents := least(-net[lo], net[hi]);
    net[lo] := net[lo] + amount_cents;
    net[hi] := net[hi] - amount_cents;
    return next;
  end loop;
end;
$$;

-- Who can say that money arrived: the person it was for. Once they've left the trip, the organizer.
create function private.may_confirm(p_trip uuid, p_to uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.my_member(p_trip) = p_to
    or (private.is_organizer(p_trip) and exists (select 1 from public.trip_members where id = p_to and left_at is not null));
$$;

-- A payment can only settle what is owed, so marking the same one twice doesn't count it twice.
-- Locking the trip makes the second one wait and see the first.
create or replace function private.on_payment_added() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.trips where id = new.trip_id for no key update;
  if (select count(*) from private.trip_net(new.trip_id, true) n
      where (n.member_id = new.from_member and n.net_cents <= -new.amount_cents)
         or (n.member_id = new.to_member and n.net_cents >= new.amount_cents)) < 2 then
    raise exception 'already_settled';
  end if;
  new.declined_at := null;
  new.confirmed_at := case when private.may_confirm(new.trip_id, new.to_member) then now() end;
  if new.confirmed_at is null and new.recorded_by <> new.from_member then raise exception 'not_your_payment'; end if;
  -- A new try takes the place of the one that didn't arrive
  delete from public.payments where trip_id = new.trip_id and from_member = new.from_member
    and to_member = new.to_member and declined_at is not null;
  return new;
end;
$$;

-- Says whether a waiting payment arrived. Saying it twice is fine, changing your mind isn't:
-- undo a confirmed payment, or have a declined one marked paid again.
create function public.answer_payment(p_payment uuid, p_arrived boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  p public.payments;
begin
  select * into p from public.payments where id = p_payment;
  if p.id is null or private.may_confirm(p.trip_id, p.to_member) is not true then raise exception 'not_your_payment'; end if;
  update public.payments
    set confirmed_at = case when p_arrived then now() end, declined_at = case when not p_arrived then now() end
    where id = p_payment and confirmed_at is null and declined_at is null;
  if not found and not exists (select 1 from public.payments where id = p_payment
      and case when p_arrived then confirmed_at else declined_at end is not null) then
    raise exception 'already_answered';
  end if;
end;
$$;

-- The payer can take back what isn't confirmed. After that, only whoever may confirm it can undo it.
drop policy payments_remove on public.payments;
create policy payments_remove on public.payments for delete to authenticated
  using (case when confirmed_at is null then private.my_member(trip_id) = from_member else private.may_confirm(trip_id, to_member) end);

revoke execute on function private.trip_net(uuid, boolean), private.may_confirm(uuid, uuid),
  public.answer_payment(uuid, boolean) from public, anon, authenticated;
grant execute on function private.may_confirm(uuid, uuid), public.answer_payment(uuid, boolean) to authenticated;

-- Where someone lives and when they said they're old enough. No birth date, and an answer that is too young is never kept.
-- It has its own table because friends on a trip can read each other's profiles.
create table public.age_checks (
  user_id      uuid primary key references public.profiles (id) on delete cascade,
  country      text not null check (country in ('US', 'IN', 'other')),
  confirmed_at timestamptz not null default now()
);
alter table public.age_checks enable row level security;
revoke all on public.age_checks from anon, authenticated;
grant select on public.age_checks to authenticated;
create policy age_checks_read on public.age_checks for select to authenticated using (user_id = (select auth.uid()));

create function public.confirm_age(p_country text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null then raise exception 'not_signed_in'; end if;
  insert into public.age_checks (user_id, country) values ((select auth.uid()), p_country)
    on conflict (user_id) do update set country = excluded.country, confirmed_at = now();
end;
$$;
revoke execute on function public.confirm_age(text) from public, anon, authenticated;
grant execute on function public.confirm_age(text) to authenticated;

-- A payment can only settle what is owed, so two people marking the same one paid doesn't count it twice.
-- Locking the trip makes the second one wait and see the first.
create function private.on_payment_added() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.trips where id = new.trip_id for no key update;
  if (select count(*) from public.trip_balances(new.trip_id) b
      where (b.member_id = new.from_member and b.net_cents <= -new.amount_cents)
         or (b.member_id = new.to_member and b.net_cents >= new.amount_cents)) < 2 then
    raise exception 'already_settled';
  end if;
  return new;
end;
$$;
revoke execute on function private.on_payment_added() from public, anon, authenticated;
create trigger on_payment_added before insert on public.payments
  for each row execute function private.on_payment_added();

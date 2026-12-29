-- Trip tools: the group's chat link, photo albums, bookings, who brings what, and how friends pay you.
-- For the US and India: a trip counts its money in dollars or rupees.
--
-- Only links are kept, never photos or messages. Togetherwhere still never moves money. Venmo and
-- PayPal names let the apps open the right page there. A UPI ID is only shown, to be copied.

alter table public.trips
  add column chat_url text check (chat_url ~ '^https://[^[:space:]]+$' and char_length(chat_url) <= 1000),
  drop constraint trips_currency_check,
  add constraint trips_currency_check check (currency in ('USD', 'INR'));

alter table public.profiles
  add column venmo  text check (venmo ~ '^[A-Za-z0-9_-]{1,30}$'),
  add column paypal text check (paypal ~ '^[A-Za-z0-9]{1,20}$'),
  add column upi    text check (upi ~ '^[A-Za-z0-9._-]{2,80}@[A-Za-z0-9.-]{2,40}$');

create table public.photo_links (
  id         uuid primary key default gen_random_uuid(),
  trip_id    uuid not null references public.trips (id) on delete cascade,
  added_by   uuid not null,
  name       text not null check (char_length(btrim(name)) between 1 and 60),
  url        text not null check (url ~ '^https://[^[:space:]]+$' and char_length(url) <= 1000),
  created_at timestamptz not null default now(),
  foreign key (added_by, trip_id) references public.trip_members (id, trip_id) on delete cascade
);
create index photo_links_trip_idx on public.photo_links (trip_id);
create index photo_links_added_by_idx on public.photo_links (added_by, trip_id);

-- "everyone" is false for a booking that only the person who added it can see.
-- Days and times are as printed on the booking, wherever that is, so they have no time zone.
create table public.bookings (
  id           uuid primary key default gen_random_uuid(),
  trip_id      uuid not null references public.trips (id) on delete cascade,
  added_by     uuid not null,
  kind         text not null check (kind in ('stay', 'flight', 'car', 'other')),
  name         text not null check (char_length(btrim(name)) between 1 and 60),
  start_day    date not null,
  start_time   time,
  end_day      date check (end_day >= start_day),
  confirmation text not null default '' check (char_length(confirmation) <= 40),
  everyone     boolean not null,
  created_at   timestamptz not null default now(),
  foreign key (added_by, trip_id) references public.trip_members (id, trip_id) on delete cascade
);
create index bookings_trip_idx on public.bookings (trip_id);
create index bookings_added_by_idx on public.bookings (added_by, trip_id);

create table public.packing_items (
  id         uuid primary key default gen_random_uuid(),
  trip_id    uuid not null references public.trips (id) on delete cascade,
  added_by   uuid not null,
  name       text not null check (char_length(btrim(name)) between 1 and 60),
  brought_by uuid,   -- empty while nobody has said they'll bring it
  created_at timestamptz not null default now(),
  foreign key (added_by, trip_id)   references public.trip_members (id, trip_id) on delete cascade,
  foreign key (brought_by, trip_id) references public.trip_members (id, trip_id) on delete set null (brought_by)
);
create index packing_items_trip_idx on public.packing_items (trip_id);
create index packing_items_added_by_idx on public.packing_items (added_by, trip_id);
create index packing_items_brought_by_idx on public.packing_items (brought_by, trip_id);

-- ---------------------------------------------------------------------------
-- Security rules
-- ---------------------------------------------------------------------------

alter table public.photo_links   enable row level security;
alter table public.bookings      enable row level security;
alter table public.packing_items enable row level security;

revoke all on public.photo_links, public.bookings, public.packing_items from anon, authenticated;
grant select, delete on public.photo_links, public.bookings, public.packing_items to authenticated;
grant insert (trip_id, added_by, name, url) on public.photo_links to authenticated;
grant insert (trip_id, added_by, kind, name, start_day, start_time, end_day, confirmation, everyone),
  update (kind, name, start_day, start_time, end_day, confirmation, everyone) on public.bookings to authenticated;
grant insert (trip_id, added_by, name, brought_by), update (brought_by) on public.packing_items to authenticated;
grant update (currency) on public.trips to authenticated;
grant update (venmo, paypal, upi) on public.profiles to authenticated;

create policy photo_links_read on public.photo_links for select to authenticated using (private.is_member(trip_id));
create policy photo_links_add on public.photo_links for insert to authenticated
  with check (added_by = private.my_member(trip_id));
create policy photo_links_remove on public.photo_links for delete to authenticated
  using (added_by = private.my_member(trip_id) or private.is_organizer(trip_id));

create policy bookings_read on public.bookings for select to authenticated
  using (added_by = private.my_member(trip_id) or (everyone and private.is_member(trip_id)));
create policy bookings_add on public.bookings for insert to authenticated
  with check (added_by = private.my_member(trip_id));
create policy bookings_edit on public.bookings for update to authenticated
  using (added_by = private.my_member(trip_id)) with check (added_by = private.my_member(trip_id));
create policy bookings_remove on public.bookings for delete to authenticated
  using (added_by = private.my_member(trip_id) or (everyone and private.is_organizer(trip_id)));

-- You can take something nobody is bringing, or put back what you took. You can't take over a friend's.
create policy packing_read on public.packing_items for select to authenticated using (private.is_member(trip_id));
create policy packing_add on public.packing_items for insert to authenticated
  with check (added_by = private.my_member(trip_id) and (brought_by is null or brought_by = added_by));
create policy packing_claim on public.packing_items for update to authenticated
  using (private.is_member(trip_id) and (brought_by is null or brought_by = private.my_member(trip_id)))
  with check (private.is_member(trip_id) and (brought_by is null or brought_by = private.my_member(trip_id)));
create policy packing_remove on public.packing_items for delete to authenticated
  using (added_by = private.my_member(trip_id) or private.is_organizer(trip_id));

-- ---------------------------------------------------------------------------
-- Functions
-- ---------------------------------------------------------------------------

-- The new last argument has a default, so apps from before it still work
drop function public.create_trip(text, text, integer);
create function public.create_trip(p_name text, p_cover text default 'beach', p_nights integer default 3, p_currency text default 'USD')
returns public.trips
language plpgsql security definer set search_path = '' as $$
declare
  t public.trips;
begin
  if (select auth.uid()) is null then raise exception 'not_signed_in'; end if;
  insert into public.trips (name, cover, nights, currency, invite_code)
    values (btrim(p_name), p_cover, p_nights, p_currency, private.new_invite_code()) returning * into t;
  insert into public.trip_members (trip_id, user_id, name, role)
    select t.id, id, display_name, 'organizer' from public.profiles where id = (select auth.uid());
  return t;
end;
$$;

-- Nothing is converted, so the currency can only change while there is nothing to count
create function private.on_currency_changing() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.costs where trip_id = new.id) or exists (select 1 from public.payments where trip_id = new.id) then
    raise exception 'has_costs';
  end if;
  return new;
end;
$$;
create trigger on_currency_changing before update on public.trips
  for each row when (old.currency is distinct from new.currency) execute function private.on_currency_changing();

-- Anyone on the trip can add or change the chat link. Trips themselves stay the organizer's to edit.
create function public.set_chat_link(p_trip uuid, p_url text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_member(p_trip) then raise exception 'not_a_member'; end if;
  update public.trips set chat_url = nullif(btrim(p_url), '') where id = p_trip;
end;
$$;

-- A trip holds up to 100 of each
create function private.limit_trip_rows() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  n integer;
begin
  perform 1 from public.trips where id = new.trip_id for update;   -- one at a time, so that two can't slip past
  execute format('select count(*) from public.%I where trip_id = $1', tg_table_name) into n using new.trip_id;
  if n >= 100 then raise exception 'too_many_items'; end if;
  return new;
end;
$$;
create trigger limit_photo_links before insert on public.photo_links for each row execute function private.limit_trip_rows();
create trigger limit_bookings before insert on public.bookings for each row execute function private.limit_trip_rows();
create trigger limit_packing_items before insert on public.packing_items for each row execute function private.limit_trip_rows();

-- When someone goes, what only they could see goes too, and what they were bringing is needed again.
-- Bookings and albums they shared with everyone stay.
create function private.on_member_left_tools() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.bookings where added_by = new.id and not everyone;
  update public.packing_items set brought_by = null where brought_by = new.id;
  return null;
end;
$$;
create trigger on_member_left_tools after update on public.trip_members
  for each row when (old.left_at is null and new.left_at is not null)
  execute function private.on_member_left_tools();

revoke execute on function public.create_trip(text, text, integer, text), private.on_currency_changing(),
  public.set_chat_link(uuid, text), private.limit_trip_rows(), private.on_member_left_tools()
  from public, anon, authenticated;
grant execute on function public.create_trip(text, text, integer, text), public.set_chat_link(uuid, text) to authenticated;

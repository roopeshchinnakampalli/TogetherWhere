-- Refuses text with words we don't allow, wherever friends would see it.
--
-- The list itself is loaded on the live database only, because this repository is public.
-- Private text isn't checked: bookings only you see, confirmation codes and matchmaker answers.

-- Words are in small letters without accents. An entry with spaces is a phrase.
create table private.blocked_words (
  word text primary key check (word ~ '^[a-z]+( [a-z]+)*$')
);
alter table private.blocked_words enable row level security;
revoke all on private.blocked_words from public, anon, authenticated;

-- Only whole words count, so Scunthorpe is fine. Also looks through swapped symbols (sh1t), dots or spaces
-- between letters (s h i t) and stretched letters (shiiiit).
create function private.has_blocked_word(t text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare
  plain text := lower(extensions.unaccent('extensions.unaccent', coalesce(t, '')));
  spaced text := ' ' || btrim(regexp_replace(regexp_replace(plain, '[''’`]', '', 'g'), '[^[:alpha:]]+', ' ', 'g')) || ' ';
begin
  return exists (
    with seen as (
      select regexp_split_to_table(btrim(spaced), ' ') as w
      union
      -- Symbols that stand for letters. A piece with no letter, such as a price or a room number, is left alone.
      select regexp_replace(translate(btrim(piece, '.,;:!?()[]{}"''*#-_'), '013457@$!|', 'oieastasii'), '[^a-z]+', '', 'g')
        from regexp_split_to_table(plain, '\s+') as piece where piece ~ '[a-z]'
      union
      -- Single letters in a row
      select regexp_replace(run[1], '[^a-z]+', '', 'g')
        from regexp_matches(plain, '(?:^|[^[:alnum:]])((?:[a-z][^[:alnum:]]+){2,}[a-z])(?![[:alnum:]])', 'g') as run
    ), tried as (
      select w from seen
      union select regexp_replace(w, '(.)\1{2,}', '\1', 'g') from seen
      union select regexp_replace(w, '(.)\1{2,}', '\1\1', 'g') from seen
    )
    select 1 from private.blocked_words b
    where b.word in (select w from tried) or (b.word like '% %' and position(' ' || b.word || ' ' in spaced) > 0)
  );
end;
$$;

-- The columns to check are the trigger's arguments
create function private.refuse_blocked_words() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  col text;
begin
  foreach col in array tg_argv loop
    if private.has_blocked_word(to_jsonb(new) ->> col) then raise exception 'blocked_word'; end if;
  end loop;
  return new;
end;
$$;

create trigger check_words before insert on public.trips
  for each row execute function private.refuse_blocked_words('name');
create trigger check_words_edit before update of name on public.trips
  for each row when (old.name is distinct from new.name) execute function private.refuse_blocked_words('name');
create trigger check_words before update of display_name on public.profiles
  for each row when (old.display_name is distinct from new.display_name) execute function private.refuse_blocked_words('display_name');
-- Places from our own list have a spot on the map, and are real however odd they sound
create trigger check_words before insert on public.places
  for each row when (new.lat is null) execute function private.refuse_blocked_words('name');
create trigger check_words before insert on public.activities
  for each row when (new.added_by is not null) execute function private.refuse_blocked_words('name');
create trigger check_words before insert on public.costs
  for each row execute function private.refuse_blocked_words('what');
create trigger check_words before insert on public.photo_links
  for each row execute function private.refuse_blocked_words('name');
create trigger check_words before insert on public.packing_items
  for each row execute function private.refuse_blocked_words('name');
-- Sharing a booking that was private checks it too
create trigger check_words before insert or update of name, address, everyone on public.bookings
  for each row when (new.everyone) execute function private.refuse_blocked_words('name', 'address');

-- The name that Apple or Google gives us must never stop a sign-in, so a refused one becomes "Traveler"
create or replace function private.on_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  given text := nullif(left(btrim(new.raw_user_meta_data ->> 'full_name'), 40), '');
begin
  insert into public.profiles (id, display_name)
  values (new.id, case when given is null or private.has_blocked_word(given) then 'Traveler' else given end);
  return new;
end;
$$;

revoke execute on function private.has_blocked_word(text), private.refuse_blocked_words() from public, anon, authenticated;

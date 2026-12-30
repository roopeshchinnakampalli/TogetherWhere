-- Where a booking is: the address of a stay, the airport of a flight. The app shows it on a map and gives directions.
-- It is text the person typed or picked, never a location the phone measured. Older apps leave it empty.
alter table public.bookings add column address text not null default '' check (char_length(address) <= 200);
grant insert (address), update (address) on public.bookings to authenticated;

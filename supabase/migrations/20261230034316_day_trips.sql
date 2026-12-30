-- A day trip has no night: out and back the same day. Best dates already work for it,
-- since a run of free days then needs only one day.

alter table public.trips
  drop constraint trips_nights_check,
  add constraint trips_nights_check check (nights between 0 and 30);

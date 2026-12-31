-- Payment names (Venmo, PayPal, UPI) are no longer kept, as the privacy policy says. Android and the first
-- iPhone builds still send them along with someone's name, so they are ignored rather than refused.
-- The columns stay, because Android still reads them.
create function private.forget_payment_names() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.venmo := null;
  new.paypal := null;
  new.upi := null;
  return new;
end;
$$;
revoke execute on function private.forget_payment_names() from public, anon, authenticated;
create trigger forget_payment_names before insert or update on public.profiles
  for each row execute function private.forget_payment_names();

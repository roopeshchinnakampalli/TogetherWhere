-- Tells us by email that a report came in. The email says only how many there are and where to
-- look, so nothing people wrote leaves the database. The report-alert function sends it.

alter table public.reports            add column emailed_at timestamptz;
alter table public.suggestion_reports add column emailed_at timestamptz;

-- How many reports nobody has been told about. Nothing after 20 emails in a day: they share a
-- daily limit with the support address, and the next email includes them.
create function public.reports_to_email() returns jsonb
language sql stable security definer set search_path = '' as $$
  with told as (
    select emailed_at from public.reports where emailed_at > now() - interval '1 day'
    union select emailed_at from public.suggestion_reports where emailed_at > now() - interval '1 day'
  )
  select case when (select count(*) from told) >= 20 then '{"people": [], "suggestions": []}'::jsonb
    else jsonb_build_object(
      'people', (select coalesce(jsonb_agg(id), '[]') from public.reports where emailed_at is null),
      'suggestions', (select coalesce(jsonb_agg(id), '[]') from public.suggestion_reports where emailed_at is null))
    end;
$$;

create function public.reports_emailed(p_ids uuid[]) returns void
language sql security definer set search_path = '' as $$
  update public.reports set emailed_at = now() where id = any (p_ids) and emailed_at is null;
  update public.suggestion_reports set emailed_at = now() where id = any (p_ids) and emailed_at is null;
$$;

revoke execute on function public.reports_to_email(), public.reports_emailed(uuid[]) from public, anon, authenticated;
grant execute on function public.reports_to_email(), public.reports_emailed(uuid[]) to service_role;

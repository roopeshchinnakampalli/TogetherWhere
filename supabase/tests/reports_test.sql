-- Which reports still need an email. Prints a line for each check that passes.
begin;
create temp table t (k text primary key, v uuid);
insert into auth.users (id) values ('00000000-0000-0000-0000-0000000000e1'), ('00000000-0000-0000-0000-0000000000e2');
with r as (insert into public.reports (reporter_id, reported_id, reason)
  values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000e2', 'Rude') returning id) insert into t select 'person', id from r;
with r as (insert into public.suggestion_reports (suggestion) values ('{}') returning id) insert into t select 'idea', id from r;
do $$
declare waiting jsonb := public.reports_to_email();
begin
  assert waiting = jsonb_build_object('people', jsonb_build_array((select v from t where k = 'person')), 'suggestions', jsonb_build_array((select v from t where k = 'idea'))), 'both are waiting';
  perform public.reports_emailed(array[(select v from t where k = 'person')]);
  waiting := public.reports_to_email();
  assert waiting -> 'people' = '[]' and jsonb_array_length(waiting -> 'suggestions') = 1, 'only the other one is left';
  assert not has_function_privilege('authenticated', 'public.reports_to_email()', 'execute') and not has_function_privilege('anon', 'public.reports_emailed(uuid[])', 'execute'), 'only the server may ask';
  assert not has_column_privilege('authenticated', 'public.reports', 'emailed_at', 'insert') and not has_column_privilege('authenticated', 'public.reports', 'emailed_at', 'update'), 'nobody can mark their own report as sent';
  insert into public.reports (reporter_id, emailed_at) select null, now() - i * interval '1 minute' from generate_series(1, 20) i;
  assert public.reports_to_email() -> 'suggestions' = '[]', 'no more after 20 emails in a day';
  raise notice 'ok: report emails';
end $$;
rollback;

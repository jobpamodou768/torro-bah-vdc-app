-- Minimal disposable catalogue fixture for the search_path migration test.
create or replace function public.publish_vdc_officer_vacancy(uuid)
returns text language sql security definer
as $$ select 'open'::text $$;

create or replace function public.review_vdc_officer_position_application(uuid, text, text)
returns text language sql security definer
as $$ select 'under_review'::text $$;

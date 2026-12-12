-- Pin the remaining officer-vacancy SECURITY DEFINER RPCs to an empty
-- search_path. Their object references are schema-qualified in the function
-- bodies, so they do not need public or pg_temp on the execution path.
begin;

alter function public.publish_vdc_officer_vacancy(uuid)
  set search_path = '';

alter function public.review_vdc_officer_position_application(uuid, text, text)
  set search_path = '';

commit;

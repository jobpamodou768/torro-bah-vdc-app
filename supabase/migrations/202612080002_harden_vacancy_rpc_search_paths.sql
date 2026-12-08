-- Remove mutable schemas from SECURITY DEFINER vacancy workflow search paths.
-- Both functions use schema-qualified application objects, so an empty search_path
-- preserves their intended behavior while preventing public/temporary shadowing.

alter function public.publish_vdc_officer_vacancy(uuid)
  set search_path = '';

alter function public.review_vdc_officer_position_application(uuid, text, text)
  set search_path = '';

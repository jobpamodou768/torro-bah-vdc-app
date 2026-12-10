-- Preserve the indicator family while any other approved version remains active.
begin;

create or replace function public.research_indicator_retire(
 p_vdc_id uuid,p_version_id uuid,p_note text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  or public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_RETIRE_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_note is null or length(btrim(p_note)) not between 5 and 2000 then
  raise exception using errcode='22023',message='INDICATOR_RETIRE_REASON_REQUIRED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='approved' for update;
 if not found then raise exception using errcode='22023',message='APPROVED_INDICATOR_VERSION_NOT_FOUND'; end if;

 update public.research_indicator_versions
 set status='retired',review_note=btrim(p_note),updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id;

 update public.research_indicator_definitions d
 set retired_at=coalesce(d.retired_at,now())
 where d.id=v_item.indicator_id and d.vdc_id=p_vdc_id
  and not exists(
   select 1 from public.research_indicator_versions active
   where active.indicator_id=d.id and active.vdc_id=d.vdc_id
    and active.id<>p_version_id and active.status='approved'
  );

 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_retired',
  jsonb_build_object('reason',btrim(p_note)));
 return p_version_id;
end;
$function$;

revoke all on function public.research_indicator_retire(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.research_indicator_retire(uuid,uuid,text) to authenticated;

commit;

-- Allow the Chairperson to revoke a previously granted fieldwork authorization.
begin;

alter table public.research_fieldwork_authorizations
  add column if not exists revocation_reason text;

create or replace function public.research_revoke_fieldwork(
 p_vdc_id uuid,p_authorization_id uuid,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_request public.research_fieldwork_authorizations%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('authorize_research_fieldwork',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_REVOCATION_NOT_AUTHORISED';
 end if;
 if p_reason is null or length(btrim(p_reason)) not between 5 and 2000 then
  raise exception using errcode='22023',message='FIELDWORK_REVOCATION_REASON_REQUIRED';
 end if;
 select * into v_request from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and status='authorized' for update;
 if not found then
  raise exception using errcode='22023',message='FIELDWORK_AUTHORIZATION_NOT_ACTIVE';
 end if;
 update public.research_fieldwork_authorizations
 set status='revoked',revocation_reason=btrim(p_reason),decided_by=v_actor,decided_at=now()
 where id=p_authorization_id and vdc_id=p_vdc_id;
 insert into public.research_fieldwork_authorization_events(vdc_id,authorization_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authorization_id,v_actor,'revoked',jsonb_build_object('reason',btrim(p_reason)));
 return p_authorization_id;
end;$function$;

revoke all on function public.research_revoke_fieldwork(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.research_revoke_fieldwork(uuid,uuid,text) to authenticated;

commit;

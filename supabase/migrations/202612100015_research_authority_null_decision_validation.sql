-- Reject NULL and oversized authority-decision inputs explicitly.
-- Keeps the existing VDC scope and independent approval rules unchanged.
begin;

create or replace function public.research_governance_authority_decide(
 p_vdc_id uuid,p_authority_id uuid,p_approve boolean,p_reason text default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); proposer uuid; delegate uuid; state text;
begin
 if a is null or not public.has_vdc_permission('manage_delegations',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_DECISION_NOT_AUTHORISED';
 end if;
 if p_approve is null
  or (not p_approve and length(btrim(coalesce(p_reason,''))) not between 5 and 2000)
  or (p_approve and p_reason is not null and length(p_reason)>2000) then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_DECISION_INPUT_INVALID';
 end if;
 select granted_by,delegated_to,status into proposer,delegate,state
 from public.research_governance_authorities
 where id=p_authority_id and vdc_id=p_vdc_id for update;
 if not found or state<>'pending_approval' then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_NOT_PENDING';
 end if;
 if a=proposer or a=delegate then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_SEPARATION_OF_DUTIES_REQUIRED';
 end if;
 update public.research_governance_authorities set
  status=case when p_approve then 'active' else 'rejected' end,
  approved_by=case when p_approve then a else null end,
  approved_at=case when p_approve then now() else null end,
  rejection_reason=case when p_approve then null else btrim(p_reason) end
 where id=p_authority_id and vdc_id=p_vdc_id;
 insert into public.research_governance_authority_events(vdc_id,authority_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authority_id,a,case when p_approve then 'approved' else 'rejected' end,
  jsonb_build_object('reason',nullif(btrim(p_reason),'')));
 return p_authority_id;
end; $$;

revoke all on function public.research_governance_authority_decide(uuid,uuid,boolean,text) from public,anon;
grant execute on function public.research_governance_authority_decide(uuid,uuid,boolean,text) to authenticated;

commit;

-- Allow only an independently approved, active VDC member to use their
-- explicitly granted research-administration capability. No broad role permission.
begin;
create or replace function public.research_governance_record_admin_decision_v2(
 p_vdc_id uuid,p_authority_id uuid,p_decision_code text,p_title text,p_decision_text text,
 p_rationale text default null,p_evidence jsonb default '[]'::jsonb,
 p_effective_from date default null,p_effective_until date default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); authority_row public.research_governance_authorities%rowtype; id_out uuid;
begin
 if a is null then
  raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_NOT_AUTHORISED';
 end if;
 -- The approved authority is the narrowly-scoped capability. Still require
 -- the delegate to be an active, approved member of this exact VDC.
 if not exists (
  select 1 from public.members m
  join public.user_accounts ua on ua.member_id=m.id
  where m.user_id=a and m.vdc_id=p_vdc_id and m.status='approved'
    and ua.account_status='active'
 ) then
  raise exception using errcode='42501',message='RESEARCH_ADMIN_DELEGATE_NOT_ACTIVE_VDC_MEMBER';
 end if;
 select * into authority_row from public.research_governance_authorities
 where id=p_authority_id and vdc_id=p_vdc_id for share;
 if not found or authority_row.status<>'active' or authority_row.action_code<>'record_research_admin_decision'
  or authority_row.delegated_to<>a or current_date not between authority_row.starts_on and authority_row.ends_on
  or authority_row.approved_by is null or authority_row.approved_by in (authority_row.granted_by,authority_row.delegated_to) then
  raise exception using errcode='42501',message='RESEARCH_ADMIN_RECORD_AUTHORITY_NOT_VALID';
 end if;
 if p_decision_code is null or p_decision_code !~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'
  or p_title is null or length(btrim(p_title)) not between 3 and 180
  or p_decision_text is null or length(btrim(p_decision_text)) not between 10 and 10000
  or coalesce(jsonb_typeof(p_evidence),'null')<>'array'
  or (p_effective_from is not null and p_effective_until is not null and p_effective_until<p_effective_from) then
  raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_INPUT_INVALID';
 end if;
 insert into public.research_governance_decisions(
  vdc_id,decision_code,title,decision_text,rationale,evidence,status,decision_class,
  authority_basis,decision_scope,proposed_by,recorded_by,recorded_at,effective_from,effective_until
 ) values(
  p_vdc_id,p_decision_code,btrim(p_title),btrim(p_decision_text),nullif(btrim(p_rationale),''),
  p_evidence,'recorded','administrative',
  authority_row.authority_reference||': '||authority_row.authority_basis,
  authority_row.decision_scope,a,a,now(),p_effective_from,p_effective_until
 ) returning id into id_out;
 insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,id_out,a,'administrative_recorded',
  jsonb_build_object('authority_id',p_authority_id,'authority_reference',authority_row.authority_reference));
 return id_out;
end; $$;

revoke all on function public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date) from public,anon;
grant execute on function public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date) to authenticated;
commit;

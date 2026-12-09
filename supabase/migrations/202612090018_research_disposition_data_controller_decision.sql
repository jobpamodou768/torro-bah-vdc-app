-- Separate data-controller proposal and independent endorsement for withdrawal disposition.
-- Both stages are append-only. No option executes anonymisation or deletion.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('propose_research_response_disposition','Propose Research Response Disposition',
  'Secretary General proposes a reasoned, non-destructive data-controller disposition after Auditor review.'),
 ('approve_research_response_disposition','Approve Research Response Disposition',
  'Chairperson independently endorses or rejects a non-destructive data-controller disposition proposal.')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where (r.role_code='secretary_general' and p.permission_code='propose_research_response_disposition')
   or (r.role_code='chairperson' and p.permission_code='approve_research_response_disposition')
on conflict do nothing;

create table if not exists public.research_response_disposition_controller_proposals (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 case_id uuid not null,
 proposed_by uuid not null references auth.users(id),
 proposed_at timestamptz not null default now(),
 decision text not null check(decision in (
  'retain_restricted',
  'request_legal_ethics_review_before_anonymisation',
  'request_legal_ethics_review_before_deletion',
  'request_further_information'
 )),
 rationale text not null check(length(btrim(rationale)) between 20 and 2000),
 unique(vdc_id,case_id),
 unique(id,vdc_id),
 foreign key(case_id,vdc_id) references public.research_response_disposition_cases(id,vdc_id) on delete restrict
);

create table if not exists public.research_response_disposition_controller_endorsements (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 proposal_id uuid not null,
 decided_by uuid not null references auth.users(id),
 outcome text not null check(outcome in ('endorsed','rejected')),
 rationale text not null check(length(btrim(rationale)) between 5 and 2000),
 decided_at timestamptz not null default now(),
 unique(vdc_id,proposal_id),
 foreign key(proposal_id,vdc_id)
  references public.research_response_disposition_controller_proposals(id,vdc_id) on delete restrict
);

alter table public.research_response_disposition_events
 drop constraint if exists research_response_disposition_events_event_type_check;
alter table public.research_response_disposition_events
 add constraint research_response_disposition_events_event_type_check
 check(event_type in (
  'withdrawal_review_opened','auditor_review_recorded',
  'controller_decision_proposed','controller_decision_endorsed','controller_decision_rejected'
 ));

alter table public.research_response_disposition_controller_proposals enable row level security;
alter table public.research_response_disposition_controller_endorsements enable row level security;

drop policy if exists research_response_disposition_controller_proposals_read
 on public.research_response_disposition_controller_proposals;
create policy research_response_disposition_controller_proposals_read
 on public.research_response_disposition_controller_proposals for select to authenticated
 using(
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.has_vdc_permission('propose_research_response_disposition',vdc_id)
  or public.has_vdc_permission('approve_research_response_disposition',vdc_id)
 );

drop policy if exists research_response_disposition_controller_endorsements_read
 on public.research_response_disposition_controller_endorsements;
create policy research_response_disposition_controller_endorsements_read
 on public.research_response_disposition_controller_endorsements for select to authenticated
 using(
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.has_vdc_permission('propose_research_response_disposition',vdc_id)
  or public.has_vdc_permission('approve_research_response_disposition',vdc_id)
 );

-- Governance decision-makers may read the pseudonymous case and Auditor recommendation
-- needed for their limited controller role; this does not grant raw response access.
drop policy if exists research_response_disposition_cases_read on public.research_response_disposition_cases;
create policy research_response_disposition_cases_read on public.research_response_disposition_cases
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.has_vdc_permission('propose_research_response_disposition',vdc_id)
  or public.has_vdc_permission('approve_research_response_disposition',vdc_id)
 );
drop policy if exists research_response_disposition_reviews_read on public.research_response_disposition_reviews;
create policy research_response_disposition_reviews_read
 on public.research_response_disposition_reviews for select to authenticated
 using(
  public.has_vdc_permission('audit_research_history',vdc_id)
  or public.has_vdc_permission('propose_research_response_disposition',vdc_id)
  or public.has_vdc_permission('approve_research_response_disposition',vdc_id)
 );

revoke all on public.research_response_disposition_controller_proposals,
 public.research_response_disposition_controller_endorsements from public,anon,authenticated;
grant select on public.research_response_disposition_controller_proposals,
 public.research_response_disposition_controller_endorsements to authenticated;

create or replace function public.research_response_disposition_controller_proposal_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_CONTROLLER_DISPOSITION_PROPOSAL_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_response_disposition_controller_proposal_immutable() from public,anon,authenticated;
drop trigger if exists research_response_disposition_controller_proposals_immutable
 on public.research_response_disposition_controller_proposals;
create trigger research_response_disposition_controller_proposals_immutable
before update or delete on public.research_response_disposition_controller_proposals
for each row execute function public.research_response_disposition_controller_proposal_immutable();

create or replace function public.research_response_disposition_controller_endorsement_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_CONTROLLER_DISPOSITION_ENDORSEMENT_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_response_disposition_controller_endorsement_immutable() from public,anon,authenticated;
drop trigger if exists research_response_disposition_controller_endorsements_immutable
 on public.research_response_disposition_controller_endorsements;
create trigger research_response_disposition_controller_endorsements_immutable
before update or delete on public.research_response_disposition_controller_endorsements
for each row execute function public.research_response_disposition_controller_endorsement_immutable();

create or replace function public.research_propose_response_disposition(
 p_vdc_id uuid,p_case_id uuid,p_decision text,p_rationale text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_case public.research_response_disposition_cases%rowtype;
 v_auditor uuid;
 v_proposal_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('propose_research_response_disposition',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_DISPOSITION_CONTROLLER_PROPOSAL_PERMISSION_REQUIRED';
 end if;
 if p_decision not in (
  'retain_restricted',
  'request_legal_ethics_review_before_anonymisation',
  'request_legal_ethics_review_before_deletion',
  'request_further_information'
 ) or length(btrim(coalesce(p_rationale,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_DISPOSITION_CONTROLLER_PROPOSAL_INPUT_INVALID';
 end if;
 select * into v_case from public.research_response_disposition_cases
 where id=p_case_id and vdc_id=p_vdc_id for update;
 if not found or v_case.status<>'pending_review' then
  raise exception using errcode='22023',message='RESEARCH_DISPOSITION_CASE_NOT_REVIEWABLE';
 end if;
 select reviewer_user_id into v_auditor
 from public.research_response_disposition_reviews
 where case_id=p_case_id and vdc_id=p_vdc_id;
 if not found then
  raise exception using errcode='22023',message='RESEARCH_DISPOSITION_AUDITOR_REVIEW_REQUIRED';
 end if;
 if v_actor in (v_case.opened_by,v_auditor) then
  raise exception using errcode='42501',message='RESEARCH_DISPOSITION_INDEPENDENT_CONTROLLER_REQUIRED';
 end if;
 insert into public.research_response_disposition_controller_proposals(
  vdc_id,case_id,proposed_by,decision,rationale
 ) values(p_vdc_id,p_case_id,v_actor,p_decision,btrim(p_rationale))
 returning id into v_proposal_id;
 insert into public.research_response_disposition_events(vdc_id,case_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_case_id,v_actor,'controller_decision_proposed',
  jsonb_build_object('proposal_id',v_proposal_id,'decision',p_decision));
 return v_proposal_id;
end;$function$;

create or replace function public.research_decide_response_disposition(
 p_vdc_id uuid,p_proposal_id uuid,p_outcome text,p_rationale text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_proposal public.research_response_disposition_controller_proposals%rowtype;
 v_case public.research_response_disposition_cases%rowtype;
 v_auditor uuid;
 v_endorsement_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('approve_research_response_disposition',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_DISPOSITION_CONTROLLER_APPROVAL_PERMISSION_REQUIRED';
 end if;
 if p_outcome not in ('endorsed','rejected')
  or length(btrim(coalesce(p_rationale,''))) not between 5 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_DISPOSITION_CONTROLLER_DECISION_INPUT_INVALID';
 end if;
 select * into v_proposal from public.research_response_disposition_controller_proposals
 where id=p_proposal_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='RESEARCH_DISPOSITION_CONTROLLER_PROPOSAL_NOT_FOUND'; end if;
 select * into v_case from public.research_response_disposition_cases
 where id=v_proposal.case_id and vdc_id=p_vdc_id for update;
 select reviewer_user_id into v_auditor from public.research_response_disposition_reviews
 where case_id=v_proposal.case_id and vdc_id=p_vdc_id;
 if v_actor in (v_proposal.proposed_by,v_case.opened_by,v_auditor) then
  raise exception using errcode='42501',message='RESEARCH_DISPOSITION_INDEPENDENT_ENDORSEMENT_REQUIRED';
 end if;
 insert into public.research_response_disposition_controller_endorsements(
  vdc_id,proposal_id,decided_by,outcome,rationale
 ) values(p_vdc_id,p_proposal_id,v_actor,p_outcome,btrim(p_rationale))
 returning id into v_endorsement_id;
 insert into public.research_response_disposition_events(vdc_id,case_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_proposal.case_id,v_actor,
  case when p_outcome='endorsed' then 'controller_decision_endorsed' else 'controller_decision_rejected' end,
  jsonb_build_object('proposal_id',p_proposal_id,'endorsement_id',v_endorsement_id,'outcome',p_outcome));
 return v_endorsement_id;
end;$function$;

revoke all on function public.research_propose_response_disposition(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_decide_response_disposition(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_propose_response_disposition(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_decide_response_disposition(uuid,uuid,text,text) to authenticated;

commit;

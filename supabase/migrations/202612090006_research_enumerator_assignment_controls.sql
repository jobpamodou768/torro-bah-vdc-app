-- Enumerator assignment, eligibility, suspension and revocation controls.
begin;

insert into public.permissions(permission_code,permission_name,description)
values ('manage_research_enumerator_assignments','Manage Research Enumerator Assignments',
 'Assign, verify eligibility, suspend, reinstate and revoke enumerators for authorized research fieldwork.')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where r.role_code='secretary_general'
 and p.permission_code='manage_research_enumerator_assignments'
on conflict do nothing;

create table if not exists public.research_enumerator_assignments (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 enumerator_user_id uuid not null references auth.users(id),
 assigned_by uuid not null references auth.users(id),
 assignment_start date not null,
 assignment_end date not null,
 training_evidence_ref text not null,
 safeguarding_check_ref text not null,
 status text not null default 'active' check(status in ('active','suspended','revoked')),
 status_reason text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(vdc_id,fieldwork_authorization_id,enumerator_user_id),
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id),
 foreign key(fieldwork_authorization_id,vdc_id) references public.research_fieldwork_authorizations(id,vdc_id),
 check(assignment_end>=assignment_start),
 check(length(btrim(training_evidence_ref)) between 3 and 160),
 check(length(btrim(safeguarding_check_ref)) between 3 and 160)
);

create table if not exists public.research_enumerator_assignment_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 assignment_id uuid not null,
 actor_user_id uuid not null references auth.users(id),
 event_type text not null check(event_type in ('assigned','suspended','reinstated','revoked')),
 event_data jsonb not null default '{}'::jsonb,
 occurred_at timestamptz not null default now(),
 foreign key(assignment_id,vdc_id) references public.research_enumerator_assignments(id,vdc_id) on delete restrict
);

drop policy if exists research_participant_consents_read on public.research_participant_consents;
create policy research_participant_consents_read on public.research_participant_consents
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
   where a.vdc_id=research_participant_consents.vdc_id
    and a.study_id=research_participant_consents.study_id
    and a.fieldwork_authorization_id=research_participant_consents.fieldwork_authorization_id
    and a.enumerator_user_id=auth.uid() and a.status='active')
 );
drop policy if exists research_participant_consent_events_read on public.research_participant_consent_events;
create policy research_participant_consent_events_read on public.research_participant_consent_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_participant_consents c
   join public.research_enumerator_assignments a
    on a.vdc_id=c.vdc_id and a.study_id=c.study_id
    and a.fieldwork_authorization_id=c.fieldwork_authorization_id
   where c.id=research_participant_consent_events.consent_id
    and c.vdc_id=research_participant_consent_events.vdc_id
    and a.enumerator_user_id=auth.uid() and a.status='active')
 );

alter table public.research_enumerator_assignments enable row level security;
alter table public.research_enumerator_assignment_events enable row level security;

drop policy if exists research_enumerator_assignments_read on public.research_enumerator_assignments;
create policy research_enumerator_assignments_read on public.research_enumerator_assignments
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or enumerator_user_id=auth.uid()
 );
drop policy if exists research_enumerator_assignment_events_read on public.research_enumerator_assignment_events;
create policy research_enumerator_assignment_events_read on public.research_enumerator_assignment_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
    where a.id=research_enumerator_assignment_events.assignment_id and a.vdc_id=research_enumerator_assignment_events.vdc_id and a.enumerator_user_id=auth.uid())
 );

revoke all on public.research_enumerator_assignments,public.research_enumerator_assignment_events from public,anon,authenticated;
grant select on public.research_enumerator_assignments,public.research_enumerator_assignment_events to authenticated;

create or replace function public.research_enumerator_assignment_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_ENUMERATOR_ASSIGNMENT_HISTORY_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_enumerator_assignment_event_immutable() from public,anon,authenticated;
drop trigger if exists research_enumerator_assignment_events_immutable on public.research_enumerator_assignment_events;
create trigger research_enumerator_assignment_events_immutable
before update or delete on public.research_enumerator_assignment_events
for each row execute function public.research_enumerator_assignment_event_immutable();

create or replace function public.research_manage_enumerator_assignment(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_enumerator_user_id uuid,
 p_start date,p_end date,p_training_ref text,p_safeguarding_ref text,
 p_action text,p_reason text default null
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_member public.members%rowtype;
 v_assignment public.research_enumerator_assignments%rowtype;
 v_id uuid;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_ENUMERATOR_ASSIGNMENT_NOT_AUTHORISED';
 end if;
 if p_action is null or p_action not in ('assign','suspend','reinstate','revoke') then
  raise exception using errcode='22023',message='RESEARCH_ENUMERATOR_ACTION_INVALID';
 end if;
 if p_action='assign' then
  if p_enumerator_user_id is null or p_start is null or p_end is null or p_end<p_start
   or length(btrim(coalesce(p_training_ref,''))) not between 3 and 160
   or length(btrim(coalesce(p_safeguarding_ref,''))) not between 3 and 160 then
   raise exception using errcode='22023',message='RESEARCH_ENUMERATOR_ELIGIBILITY_EVIDENCE_REQUIRED';
  end if;
  select * into v_auth from public.research_fieldwork_authorizations
  where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id
   and status='authorized' and current_date between fieldwork_start and fieldwork_end
   and p_start>=fieldwork_start and p_end<=fieldwork_end for update;
  if not found then raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED'; end if;
  select m.* into v_member from public.user_accounts ua
  join public.members m on m.id=ua.member_id
  where ua.id=p_enumerator_user_id and ua.account_status='active'
   and m.user_id=ua.id and m.status='approved' and m.vdc_id=p_vdc_id;
  if not found then raise exception using errcode='42501',message='ENUMERATOR_MUST_HAVE_ACTIVE_APPROVED_VDC_MEMBERSHIP'; end if;
  insert into public.research_enumerator_assignments(
   vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,assigned_by,
   assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status
  ) values(
   p_vdc_id,p_study_id,p_authorization_id,p_enumerator_user_id,v_actor,
   p_start,p_end,btrim(p_training_ref),btrim(p_safeguarding_ref),'active'
  ) returning id into v_id;
  v_event:='assigned';
 else
  select * into v_assignment from public.research_enumerator_assignments
  where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id for update;
  if not found then raise exception using errcode='22023',message='RESEARCH_ENUMERATOR_ASSIGNMENT_NOT_FOUND'; end if;
  if p_action in ('suspend','revoke') and length(btrim(coalesce(p_reason,''))) not between 5 and 2000 then
   raise exception using errcode='22023',message='ENUMERATOR_STATUS_REASON_REQUIRED';
  end if;
  if (p_action='suspend' and v_assignment.status<>'active')
   or (p_action='reinstate' and v_assignment.status<>'suspended')
   or (p_action='revoke' and v_assignment.status='revoked') then
   raise exception using errcode='22023',message='ENUMERATOR_ASSIGNMENT_STATUS_TRANSITION_INVALID';
  end if;
  if p_action='reinstate' then
   select * into v_auth from public.research_fieldwork_authorizations
   where id=v_assignment.fieldwork_authorization_id and vdc_id=p_vdc_id
    and status='authorized' and current_date between fieldwork_start and fieldwork_end;
   if not found or current_date not between v_assignment.assignment_start and v_assignment.assignment_end then
    raise exception using errcode='42501',message='FIELDWORK_OR_ASSIGNMENT_NOT_CURRENTLY_VALID';
   end if;
  end if;
  update public.research_enumerator_assignments
  set status=case p_action when 'suspend' then 'suspended' when 'revoke' then 'revoked' else 'active' end,
   status_reason=case when p_action='reinstate' then null else nullif(btrim(p_reason),'') end,
   updated_at=now()
  where id=v_assignment.id and vdc_id=p_vdc_id returning id into v_id;
  v_event:=case p_action when 'suspend' then 'suspended' when 'revoke' then 'revoked' else 'reinstated' end;
 end if;
 insert into public.research_enumerator_assignment_events(vdc_id,assignment_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,v_event,jsonb_build_object('reason',nullif(btrim(coalesce(p_reason,'')),'')));
 return v_id;
end;$function$;

create or replace function public.research_record_participant_consent(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_participant_ref text,
 p_protocol_ref text,p_consent_version text,p_decision text,p_method text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_id uuid;
begin
 if v_actor is null or p_participant_ref is null or p_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
  or p_protocol_ref is null or length(btrim(p_protocol_ref)) not between 3 and 160
  or p_consent_version is null or length(btrim(p_consent_version)) not between 1 and 40
  or p_decision not in ('agreed','declined')
  or p_method not in ('written','verbal','accessible_format') then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_INPUT_INVALID';
 end if;
 select * into v_auth from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id
  and status='authorized' and current_date between fieldwork_start and fieldwork_end
 for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED'; end if;
 if coalesce(v_auth.safeguards->>'consent_protocol_ref','')<>btrim(p_protocol_ref) then
  raise exception using errcode='22023',message='CONSENT_PROTOCOL_REFERENCE_MISMATCH';
 end if;
 if not exists(select 1 from public.research_enumerator_assignments a
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id and a.fieldwork_authorization_id=p_authorization_id
   and a.enumerator_user_id=v_actor and a.status='active'
   and current_date between a.assignment_start and a.assignment_end) then
  raise exception using errcode='42501',message='ENUMERATOR_NOT_CURRENTLY_ASSIGNED_TO_THIS_FIELDWORK';
 end if;
 if not exists(select 1 from public.research_studies s
  where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='approved') then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED';
 end if;
 if exists(select 1 from public.research_participant_consents
  where vdc_id=p_vdc_id and study_id=p_study_id and participant_ref=upper(btrim(p_participant_ref))) then
  raise exception using errcode='23505',message='PARTICIPANT_CONSENT_REFERENCE_ALREADY_EXISTS';
 end if;
 insert into public.research_participant_consents(
  vdc_id,study_id,fieldwork_authorization_id,participant_ref,consent_protocol_ref,
  consent_version,consent_decision,consent_method,recorded_by
 ) values(
  p_vdc_id,p_study_id,p_authorization_id,upper(btrim(p_participant_ref)),btrim(p_protocol_ref),
  btrim(p_consent_version),p_decision,p_method,v_actor
 ) returning id into v_id;
 insert into public.research_participant_consent_events(vdc_id,consent_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,case when p_decision='agreed' then 'consent_agreed' else 'consent_declined' end,
  jsonb_build_object('protocol_ref',btrim(p_protocol_ref),'consent_version',btrim(p_consent_version),'method',p_method));
 return v_id;
end;$function$;

create or replace function public.research_withdraw_participant_consent(
 p_vdc_id uuid,p_consent_id uuid,p_scope text,p_channel text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_consent public.research_participant_consents%rowtype;
begin
 if v_actor is null or not (
  public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
   join public.research_participant_consents c on c.fieldwork_authorization_id=a.fieldwork_authorization_id
    and c.study_id=a.study_id and c.vdc_id=a.vdc_id
   where c.id=p_consent_id and c.vdc_id=p_vdc_id and a.enumerator_user_id=v_actor and a.status='active')
 ) then raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_NOT_AUTHORISED'; end if;
 if p_scope not in ('future_collection_only','future_and_existing_data_review')
  or p_channel not in ('participant','guardian','authorized_representative') then
  raise exception using errcode='22023',message='RESEARCH_WITHDRAWAL_INPUT_INVALID';
 end if;
 select * into v_consent from public.research_participant_consents
 where id=p_consent_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_CONSENT_NOT_FOUND'; end if;
 if v_consent.consent_decision<>'agreed' or v_consent.withdrawn_at is not null then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_NOT_ACTIVE'; end if;
 update public.research_participant_consents
 set withdrawn_at=now(),withdrawal_scope=p_scope,withdrawal_channel=p_channel,updated_at=now()
 where id=p_consent_id and vdc_id=p_vdc_id;
 insert into public.research_participant_consent_events(vdc_id,consent_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_consent_id,v_actor,'withdrawal_recorded',jsonb_build_object('scope',p_scope,'channel',p_channel));
 return p_consent_id;
end;$function$;

revoke all on function public.research_manage_enumerator_assignment(uuid,uuid,uuid,uuid,date,date,text,text,text,text) from public,anon,authenticated;
grant execute on function public.research_manage_enumerator_assignment(uuid,uuid,uuid,uuid,date,date,text,text,text,text) to authenticated;
revoke all on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) to authenticated;
revoke all on function public.research_withdraw_participant_consent(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_withdraw_participant_consent(uuid,uuid,text,text) to authenticated;

commit;

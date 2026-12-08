-- Research project separation of duties.
-- Secretary General submits projects; Chairperson independently approves;
-- Auditor has read-only visibility. No fieldwork permissions are granted here.
begin;

insert into public.permissions(permission_code, permission_name, description)
values
  ('create_research_projects','Create Research Projects','Create and submit VDC research projects for independent approval.'),
  ('approve_research_projects','Approve Research Projects','Review and approve research projects submitted by another authorised officer.'),
  ('audit_research_history','Audit Research History','Read research project records and immutable project event history.')
on conflict (permission_code) do nothing;

-- Grant only the role-level permissions required for this workflow.
insert into public.role_permissions(role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code='create_research_projects'
where r.role_code='secretary_general'
  and not exists (
    select 1 from public.role_permissions rp
    where rp.role_id=r.id and rp.permission_id=p.id
  );

insert into public.role_permissions(role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code='approve_research_projects'
where r.role_code='chairperson'
  and not exists (
    select 1 from public.role_permissions rp
    where rp.role_id=r.id and rp.permission_id=p.id
  );

insert into public.role_permissions(role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code='audit_research_history'
where r.role_code='auditor'
  and not exists (
    select 1 from public.role_permissions rp
    where rp.role_id=r.id and rp.permission_id=p.id
  );

alter table public.research_studies
  drop constraint if exists research_studies_status_check;
alter table public.research_studies
  add constraint research_studies_status_check
  check (status in ('draft','draft','pending_approval','approved','rejected','active','paused','completed','archived'));
alter table public.research_studies
  alter column status set default 'pending_approval';

alter table public.research_study_events
  drop constraint if exists research_study_events_event_type_check;
alter table public.research_study_events
  add constraint research_study_events_event_type_check
  check (event_type in
    ('study_created','study_submitted','study_approved','study_rejected',
     'study_updated','instrument_attached','study_activated','study_paused',
     'study_completed','study_archived'));

drop policy if exists research_studies_read on public.research_studies;
create policy research_studies_read on public.research_studies
  for select to authenticated using (
    public.has_vdc_permission('create_research_projects', vdc_id)
    or public.has_vdc_permission('approve_research_projects', vdc_id)
    or public.has_vdc_permission('audit_research_history', vdc_id)
  );

drop policy if exists research_study_events_read on public.research_study_events;
create policy research_study_events_read on public.research_study_events
  for select to authenticated using (
    public.has_vdc_permission('create_research_projects', vdc_id)
    or public.has_vdc_permission('approve_research_projects', vdc_id)
    or public.has_vdc_permission('audit_research_history', vdc_id)
  );

create or replace function public.research_list_studies(p_vdc_id uuid)
returns table (
  id uuid, study_code text, title text, purpose text, methodology text,
  start_date date, end_date date, status text, created_by uuid,
  created_at timestamptz, updated_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null or not (
    public.has_vdc_permission('create_research_projects', p_vdc_id)
    or public.has_vdc_permission('approve_research_projects', p_vdc_id)
    or public.has_vdc_permission('audit_research_history', p_vdc_id)
  ) then
    raise exception using errcode='42501', message='RESEARCH_PROJECT_ACCESS_NOT_AUTHORISED';
  end if;
  return query
    select s.id, s.study_code, s.title, s.purpose, s.methodology,
      s.start_date, s.end_date, s.status, s.created_by, s.created_at, s.updated_at
    from public.research_studies s
    where s.vdc_id=p_vdc_id
    order by s.created_at desc, s.id;
end;
$function$;

create or replace function public.research_create_study(
  p_vdc_id uuid,
  p_study_code text,
  p_title text,
  p_purpose text,
  p_methodology text default null,
  p_start_date date default null,
  p_end_date date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_id uuid;
begin
  if v_actor is null
    or not public.has_vdc_permission('create_research_projects', p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_PROJECT_CREATION_NOT_AUTHORISED';
  end if;

  if p_study_code is null
    or p_study_code !~ '^[A-Z0-9][A-Z0-9_-]{2,39}$'
    or p_title is null or length(btrim(p_title)) not between 3 and 160
    or p_purpose is null or length(btrim(p_purpose)) not between 10 and 4000
    or (p_methodology is not null and length(p_methodology)>4000)
    or (p_start_date is not null and p_end_date is not null and p_end_date<p_start_date) then
    raise exception using errcode='22023', message='RESEARCH_STUDY_INPUT_INVALID';
  end if;

  insert into public.research_studies(
    vdc_id, study_code, title, purpose, methodology, start_date, end_date,
    status, created_by
  )
  values (
    p_vdc_id, p_study_code, btrim(p_title), btrim(p_purpose),
    nullif(btrim(p_methodology),''), p_start_date, p_end_date,
    'pending_approval', v_actor
  )
  returning id into v_id;

  insert into public.research_study_events(
    vdc_id, study_id, actor_user_id, event_type, event_data
  )
  values (
    p_vdc_id, v_id, v_actor, 'study_submitted',
    jsonb_build_object('study_code',p_study_code,'title',btrim(p_title))
  );

  return v_id;
end;
$function$;

create or replace function public.research_reject_study(
  p_vdc_id uuid,
  p_study_id uuid,
  p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_creator uuid;
begin
  if v_actor is null
    or not public.has_vdc_permission('approve_research_projects', p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_PROJECT_REJECTION_NOT_AUTHORISED';
  end if;

  if p_reason is null or length(btrim(p_reason)) not between 5 and 2000 then
    raise exception using errcode='22023', message='RESEARCH_REJECTION_REASON_REQUIRED';
  end if;

  select s.created_by into v_creator
  from public.research_studies s
  where s.id=p_study_id and s.vdc_id=p_vdc_id
    and s.status='pending_approval'
  for update;

  if not found then
    raise exception using errcode='22023', message='RESEARCH_PROJECT_NOT_PENDING_APPROVAL';
  end if;

  if v_creator = v_actor then
    raise exception using errcode='42501', message='RESEARCH_SELF_DECISION_NOT_ALLOWED';
  end if;

  update public.research_studies
  set status='rejected', updated_at=now()
  where id=p_study_id and vdc_id=p_vdc_id;

  insert into public.research_study_events(
    vdc_id, study_id, actor_user_id, event_type, event_data
  )
  values (
    p_vdc_id, p_study_id, v_actor, 'study_rejected',
    jsonb_build_object('reason',btrim(p_reason),'rejected_creator',v_creator)
  );

  return p_study_id;
end;
$function$;

create or replace function public.research_approve_study(
  p_vdc_id uuid,
  p_study_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_creator uuid;
begin
  if v_actor is null
    or not public.has_vdc_permission('approve_research_projects', p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_PROJECT_APPROVAL_NOT_AUTHORISED';
  end if;

  select s.created_by into v_creator
  from public.research_studies s
  where s.id=p_study_id and s.vdc_id=p_vdc_id
    and s.status='pending_approval'
  for update;

  if not found then
    raise exception using errcode='22023', message='RESEARCH_PROJECT_NOT_PENDING_APPROVAL';
  end if;

  if v_creator = v_actor then
    raise exception using errcode='42501', message='RESEARCH_SELF_APPROVAL_NOT_ALLOWED';
  end if;

  update public.research_studies
  set status='approved', updated_at=now()
  where id=p_study_id and vdc_id=p_vdc_id;

  insert into public.research_study_events(
    vdc_id, study_id, actor_user_id, event_type, event_data
  )
  values (
    p_vdc_id, p_study_id, v_actor, 'study_approved',
    jsonb_build_object('approved_creator',v_creator)
  );

  return p_study_id;
end;
$function$;

revoke all on function public.research_list_studies(uuid) from public, anon, authenticated;
revoke all on function public.research_create_study(uuid,text,text,text,text,date,date)
  from public, anon, authenticated;
revoke all on function public.research_approve_study(uuid,uuid) from public, anon, authenticated;\nrevoke all on function public.research_reject_study(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.research_list_studies(uuid) to authenticated;
grant execute on function public.research_create_study(uuid,text,text,text,text,date,date) to authenticated;
grant execute on function public.research_approve_study(uuid,uuid) to authenticated;\ngrant execute on function public.research_reject_study(uuid,uuid,text) to authenticated;

commit;

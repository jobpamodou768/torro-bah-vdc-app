-- Research governance decision register.
-- Secretary General proposes and submits; Chairperson independently endorses/rejects;
-- Auditor receives read-only history access. This does not authorise fieldwork.
begin;

insert into public.permissions(permission_code,permission_name,description)
values ('manage_research_governance','Manage Research Governance Register',
'Create and submit research governance decision proposals; does not grant endorsement authority.')
on conflict (permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where r.role_code='secretary_general' and p.permission_code='manage_research_governance'
on conflict do nothing;

create table if not exists public.research_governance_decisions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 decision_code text not null check(decision_code ~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'),
 title text not null check(length(btrim(title)) between 3 and 180),
 decision_text text not null check(length(btrim(decision_text)) between 10 and 10000),
 rationale text,
 evidence jsonb not null default '[]'::jsonb check(jsonb_typeof(evidence)='array'),
 status text not null default 'draft' check(status in ('draft','submitted','endorsed','rejected','superseded')),
 version_no integer not null default 1 check(version_no>0),
 proposed_by uuid not null references auth.users(id) on delete restrict,
 submitted_at timestamptz,
 endorsed_by uuid references auth.users(id) on delete restrict,
 endorsed_at timestamptz,
 endorsement_note text,
 rejection_reason text,
 effective_from date,
 effective_until date,
 supersedes_id uuid references public.research_governance_decisions(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(vdc_id,decision_code,version_no),
 check(effective_until is null or effective_from is null or effective_until>=effective_from),
 check(status<>'endorsed' or (endorsed_by is not null and endorsed_at is not null))
);

create index if not exists research_governance_decisions_vdc_status_idx
 on public.research_governance_decisions(vdc_id,status,decision_code);

create table if not exists public.research_governance_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 decision_id uuid not null references public.research_governance_decisions(id) on delete restrict,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 event_type text not null check(event_type in ('created','updated','submitted','endorsed','rejected','superseded')),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now()
);

create index if not exists research_governance_events_decision_idx
 on public.research_governance_events(decision_id,occurred_at);

alter table public.research_governance_decisions enable row level security;
alter table public.research_governance_events enable row level security;

drop policy if exists research_governance_decisions_read on public.research_governance_decisions;
create policy research_governance_decisions_read on public.research_governance_decisions
for select to authenticated using (
 public.has_vdc_permission('manage_research_governance',vdc_id)
 or public.has_vdc_permission('create_research_projects',vdc_id)
 or public.has_vdc_permission('approve_research_projects',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
);

drop policy if exists research_governance_events_read on public.research_governance_events;
create policy research_governance_events_read on public.research_governance_events
for select to authenticated using (
 public.has_vdc_permission('manage_research_governance',vdc_id)
 or public.has_vdc_permission('create_research_projects',vdc_id)
 or public.has_vdc_permission('approve_research_projects',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
);

create or replace function public.research_governance_create(
 p_vdc_id uuid,p_decision_code text,p_title text,p_decision_text text,
 p_rationale text default null,p_evidence jsonb default '[]'::jsonb,
 p_effective_from date default null,p_effective_until date default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare v_actor uuid:=auth.uid(); v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_governance',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_CREATE_NOT_AUTHORISED';
 end if;
 if p_decision_code is null or p_decision_code !~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'
  or p_title is null or length(btrim(p_title)) not between 3 and 180
  or p_decision_text is null or length(btrim(p_decision_text)) not between 10 and 10000
  or coalesce(jsonb_typeof(p_evidence),'null')<>'array'
  or (p_effective_from is not null and p_effective_until is not null and p_effective_until<p_effective_from) then
  raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_INPUT_INVALID';
 end if;
 insert into public.research_governance_decisions(vdc_id,decision_code,title,decision_text,rationale,evidence,proposed_by,effective_from,effective_until)
 values(p_vdc_id,p_decision_code,btrim(p_title),btrim(p_decision_text),nullif(btrim(p_rationale),''),p_evidence,v_actor,p_effective_from,p_effective_until)
 returning id into v_id;
 insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,'created',jsonb_build_object('decision_code',p_decision_code));
 return v_id;
end; $$;

create or replace function public.research_governance_submit(p_vdc_id uuid,p_decision_id uuid)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_actor uuid:=auth.uid();
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_governance',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_SUBMIT_NOT_AUTHORISED';
 end if;
 update public.research_governance_decisions set status='submitted',submitted_at=now(),updated_at=now()
 where id=p_decision_id and vdc_id=p_vdc_id and proposed_by=v_actor and status='draft';
 if not found then raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_DRAFT_NOT_FOUND'; end if;
 insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type)
 values(p_vdc_id,p_decision_id,v_actor,'submitted');
 return p_decision_id;
end; $$;

create or replace function public.research_governance_endorse(p_vdc_id uuid,p_decision_id uuid,p_note text default null)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_actor uuid:=auth.uid(); v_proposer uuid;
begin
 if v_actor is null or not public.has_vdc_permission('approve_research_projects',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_ENDORSE_NOT_AUTHORISED';
 end if;
 select proposed_by into v_proposer from public.research_governance_decisions
 where id=p_decision_id and vdc_id=p_vdc_id and status='submitted' for update;
 if not found then raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_NOT_PENDING'; end if;
 if v_proposer=v_actor then raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_SELF_ENDORSEMENT_NOT_ALLOWED'; end if;
 update public.research_governance_decisions set status='endorsed',endorsed_by=v_actor,endorsed_at=now(),
 endorsement_note=nullif(btrim(p_note),''),updated_at=now() where id=p_decision_id and vdc_id=p_vdc_id;
 insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_decision_id,v_actor,'endorsed',jsonb_build_object('note',p_note));
 return p_decision_id;
end; $$;

create or replace function public.research_governance_reject(p_vdc_id uuid,p_decision_id uuid,p_reason text)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_actor uuid:=auth.uid(); v_proposer uuid;
begin
 if v_actor is null or not public.has_vdc_permission('approve_research_projects',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_REJECT_NOT_AUTHORISED';
 end if;
 if p_reason is null or length(btrim(p_reason))<5 or length(p_reason)>2000 then
  raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_REJECTION_REASON_REQUIRED';
 end if;
 select proposed_by into v_proposer from public.research_governance_decisions
 where id=p_decision_id and vdc_id=p_vdc_id and status='submitted' for update;
 if not found then raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_NOT_PENDING'; end if;
 if v_proposer=v_actor then raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_SELF_REJECTION_NOT_ALLOWED'; end if;
 update public.research_governance_decisions set status='rejected',rejection_reason=btrim(p_reason),updated_at=now()
 where id=p_decision_id and vdc_id=p_vdc_id;
 insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_decision_id,v_actor,'rejected',jsonb_build_object('reason',btrim(p_reason)));
 return p_decision_id;
end; $$;

revoke all on public.research_governance_decisions,public.research_governance_events from anon,authenticated;
grant select on public.research_governance_decisions,public.research_governance_events to authenticated;
revoke all on function public.research_governance_create(uuid,text,text,text,text,jsonb,date,date) from public,anon;
revoke all on function public.research_governance_submit(uuid,uuid) from public,anon;
revoke all on function public.research_governance_endorse(uuid,uuid,text) from public,anon;
revoke all on function public.research_governance_reject(uuid,uuid,text) from public,anon;
grant execute on function public.research_governance_create(uuid,text,text,text,text,jsonb,date,date) to authenticated;
grant execute on function public.research_governance_submit(uuid,uuid) to authenticated;
grant execute on function public.research_governance_endorse(uuid,uuid,text) to authenticated;
grant execute on function public.research_governance_reject(uuid,uuid,text) to authenticated;
commit;

-- VDC-scoped, independently approved authority for administrative research records.
-- Free-text authority_basis is no longer sufficient. This migration does not
-- authorise collective resolutions, questionnaire approval, or fieldwork.
begin;

create table if not exists public.research_governance_authorities (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  action_code text not null check (action_code = 'record_research_admin_decision'),
  granted_by uuid not null references auth.users(id) on delete restrict,
  delegated_to uuid not null references auth.users(id) on delete restrict,
  authority_reference text not null check (length(btrim(authority_reference)) between 3 and 200),
  authority_basis text not null check (length(btrim(authority_basis)) between 10 and 2000),
  decision_scope text not null check (length(btrim(decision_scope)) between 5 and 2000),
  starts_on date not null,
  ends_on date not null,
  status text not null default 'pending_approval'
    check (status in ('pending_approval','active','rejected','revoked','expired')),
  approved_by uuid references auth.users(id) on delete restrict,
  approved_at timestamptz,
  rejection_reason text,
  revoked_by uuid references auth.users(id) on delete restrict,
  revoked_at timestamptz,
  revocation_reason text,
  created_at timestamptz not null default now(),
  check (delegated_to <> granted_by),
  check (ends_on >= starts_on),
  check ((status <> 'active') or (approved_by is not null and approved_at is not null)),
  check ((status <> 'revoked') or (revoked_by is not null and revoked_at is not null))
);

create index if not exists research_governance_authorities_active_idx
on public.research_governance_authorities(vdc_id,delegated_to,action_code,status,starts_on,ends_on);

alter table public.research_governance_authorities enable row level security;
drop policy if exists research_governance_authorities_read on public.research_governance_authorities;
create policy research_governance_authorities_read on public.research_governance_authorities
for select to authenticated using (
  public.has_vdc_permission('manage_delegations',vdc_id)
  or public.has_vdc_permission('manage_research_governance',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

create table if not exists public.research_governance_authority_events (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  authority_id uuid not null references public.research_governance_authorities(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  event_type text not null check(event_type in ('proposed','approved','rejected','revoked')),
  event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
  occurred_at timestamptz not null default now(),
  foreign key(authority_id,vdc_id)
    references public.research_governance_authorities(id,vdc_id) deferrable initially immediate
);
create unique index if not exists research_governance_authorities_id_vdc_uidx
on public.research_governance_authorities(id,vdc_id);
alter table public.research_governance_authority_events
  drop constraint if exists research_governance_authority_events_authority_id_fkey;
alter table public.research_governance_authority_events
  add constraint research_governance_authority_events_authority_vdc_fkey
  foreign key(authority_id,vdc_id)
  references public.research_governance_authorities(id,vdc_id) on delete restrict;

alter table public.research_governance_authority_events enable row level security;
create policy research_governance_authority_events_read on public.research_governance_authority_events
for select to authenticated using (
  public.has_vdc_permission('manage_delegations',vdc_id)
  or public.has_vdc_permission('manage_research_governance',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

create or replace function public.research_governance_authority_event_immutable()
returns trigger language plpgsql set search_path=''
as $$ begin
 raise exception using errcode='55000',message='RESEARCH_GOVERNANCE_AUTHORITY_EVENTS_APPEND_ONLY';
end; $$;
create trigger research_governance_authority_events_immutable
before update or delete on public.research_governance_authority_events
for each row execute function public.research_governance_authority_event_immutable();

create or replace function public.research_governance_authority_propose(
 p_vdc_id uuid,p_delegated_to uuid,p_authority_reference text,p_authority_basis text,
 p_decision_scope text,p_starts_on date,p_ends_on date
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); id_out uuid;
begin
 if a is null or not public.has_vdc_permission('manage_delegations',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_PROPOSAL_NOT_AUTHORISED';
 end if;
 if p_delegated_to is null or p_delegated_to=a
  or length(btrim(coalesce(p_authority_reference,''))) not between 3 and 200
  or length(btrim(coalesce(p_authority_basis,''))) not between 10 and 2000
  or length(btrim(coalesce(p_decision_scope,''))) not between 5 and 2000
  or p_starts_on is null or p_ends_on is null or p_ends_on<p_starts_on then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_INPUT_INVALID';
 end if;
 insert into public.research_governance_authorities(
  vdc_id,action_code,granted_by,delegated_to,authority_reference,authority_basis,
  decision_scope,starts_on,ends_on
 ) values(p_vdc_id,'record_research_admin_decision',a,p_delegated_to,
  btrim(p_authority_reference),btrim(p_authority_basis),btrim(p_decision_scope),p_starts_on,p_ends_on)
 returning id into id_out;
 insert into public.research_governance_authority_events(vdc_id,authority_id,actor_user_id,event_type)
 values(p_vdc_id,id_out,a,'proposed');
 return id_out;
end; $$;

create or replace function public.research_governance_authority_decide(
 p_vdc_id uuid,p_authority_id uuid,p_approve boolean,p_reason text default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); proposer uuid; delegate uuid; state text;
begin
 if a is null or not public.has_vdc_permission('manage_delegations',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_DECISION_NOT_AUTHORISED';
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
 if not p_approve and length(btrim(coalesce(p_reason,'')))<5 then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_REJECTION_REASON_REQUIRED';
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

create or replace function public.research_governance_authority_revoke(
 p_vdc_id uuid,p_authority_id uuid,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid();
begin
 if a is null or not public.has_vdc_permission('manage_delegations',p_vdc_id)
  or length(btrim(coalesce(p_reason,'')))<5 then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_REVOCATION_NOT_AUTHORISED';
 end if;
 update public.research_governance_authorities set status='revoked',revoked_by=a,
  revoked_at=now(),revocation_reason=btrim(p_reason)
 where id=p_authority_id and vdc_id=p_vdc_id and status='active';
 if not found then raise exception using errcode='22023',message='ACTIVE_RESEARCH_AUTHORITY_NOT_FOUND'; end if;
 insert into public.research_governance_authority_events(vdc_id,authority_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authority_id,a,'revoked',jsonb_build_object('reason',btrim(p_reason)));
 return p_authority_id;
end; $$;

-- Disable the old free-text-only entry point. Clients must migrate to the
-- authority-id version; a cited string alone can never confer authority.
create or replace function public.research_governance_record_admin_decision(
 p_vdc_id uuid,p_decision_code text,p_title text,p_decision_text text,
 p_authority_basis text,p_decision_scope text,p_rationale text default null,
 p_evidence jsonb default '[]'::jsonb,p_effective_from date default null,p_effective_until date default null
) returns uuid language plpgsql security definer set search_path=''
as $$ begin
 raise exception using errcode='42501',message='RESEARCH_ADMIN_RECORD_REQUIRES_VERIFIED_AUTHORITY_ID';
end; $$;

create or replace function public.research_governance_record_admin_decision_v2(
 p_vdc_id uuid,p_authority_id uuid,p_decision_code text,p_title text,p_decision_text text,
 p_rationale text default null,p_evidence jsonb default '[]'::jsonb,
 p_effective_from date default null,p_effective_until date default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); authority_row public.research_governance_authorities%rowtype; id_out uuid;
begin
 if a is null or not public.has_vdc_permission('manage_research_governance',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_NOT_AUTHORISED';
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

revoke all on public.research_governance_authorities,public.research_governance_authority_events from anon,authenticated;
grant select on public.research_governance_authorities,public.research_governance_authority_events to authenticated;
revoke all on function public.research_governance_authority_propose(uuid,uuid,text,text,text,date,date) from public,anon;
revoke all on function public.research_governance_authority_decide(uuid,uuid,boolean,text) from public,anon;
revoke all on function public.research_governance_authority_revoke(uuid,uuid,text) from public,anon;
revoke all on function public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date) from public,anon;
grant execute on function public.research_governance_authority_propose(uuid,uuid,text,text,text,date,date) to authenticated;
grant execute on function public.research_governance_authority_decide(uuid,uuid,boolean,text) to authenticated;
grant execute on function public.research_governance_authority_revoke(uuid,uuid,text) to authenticated;
grant execute on function public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date) to authenticated;

commit;

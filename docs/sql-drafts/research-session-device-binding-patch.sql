-- Research session-bound device access patch.
-- Apply in disposable PostgreSQL/Supabase test only, after the Research schema draft
-- and before the Research RPC draft. This is a draft patch, not a hosted migration.

begin;

-- An enrolment challenge is tied to the exact Auth session that requested it.
-- Auth session rows may be deleted at logout, so retain the UUID without an FK.
alter table public.research_device_enrolment_challenges
 add column session_id uuid;
alter table public.research_device_enrolment_challenges
 add column challenge_purpose text not null default 'new_device'
 check (challenge_purpose in ('new_device','session_rebind'));
alter table public.research_device_enrolment_challenges
 alter column session_id set not null;

create index research_device_challenges_session_idx
 on public.research_device_enrolment_challenges(session_id);

-- A session is bound to one proof-verified device. Device approval remains a
-- separate gate: access is granted only while the linked registration is active.
-- No direct client grants are made on this table.
create table public.research_device_session_bindings (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 user_id uuid not null references auth.users(id) on delete restrict,
 device_registration_id uuid not null,
 session_id uuid not null,
 created_at timestamptz not null default now(),
 foreign key (device_registration_id,vdc_id)
  references public.research_device_registrations(id,vdc_id) on delete restrict,
 unique (session_id,vdc_id)
);

create index research_device_session_bindings_device_idx
 on public.research_device_session_bindings(device_registration_id);

alter table public.research_device_session_bindings enable row level security;
revoke all on public.research_device_session_bindings from public,anon,authenticated;

-- Return the caller's current Auth session id, rejecting absent/malformed claims.
create or replace function public.research_current_auth_session_id()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
 v_session_id uuid;
begin
 if auth.uid() is null then return null; end if;
 begin
  v_session_id := nullif(auth.jwt()->>'session_id','')::uuid;
 exception when others then
  return null;
 end;
 if v_session_id is null then return null; end if;
 if not exists (
  select 1 from auth.sessions s
  where s.id=v_session_id and s.user_id=auth.uid()
 ) then return null; end if;
 return v_session_id;
end;
$function$;
revoke execute on function public.research_current_auth_session_id() from public,anon,authenticated;

-- Common fail-closed guard for every protected Research RLS access path.
-- It does not grant Research permissions; each policy/RPC must still enforce them.
create or replace function public.research_active_device_session(p_vdc_id uuid)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $function$
declare
 v_device_id uuid;
begin
 if auth.uid() is null then return false; end if;
 -- Read the current session, membership and device state on every protected
 -- request. An operation already in flight when a revocation commits may finish;
 -- every subsequent request observes the new state and fails closed.
 select d.id into v_device_id
 from public.research_device_session_bindings b
 join auth.sessions s
  on s.id=b.session_id and s.user_id=b.user_id
 join public.research_device_registrations d
  on d.id=b.device_registration_id and d.vdc_id=b.vdc_id
   and d.user_id=b.user_id
 join public.user_accounts ua
  on ua.id=b.user_id and ua.account_status='active'
 join public.members m
  on m.user_id=ua.id and m.vdc_id=b.vdc_id and m.status='approved'
 where b.vdc_id=p_vdc_id
  and b.user_id=auth.uid()
  and b.session_id=public.research_current_auth_session_id()
  and d.status='active';
 return found;
end;
$function$;
revoke execute on function public.research_active_device_session(uuid) from public,anon;
grant execute on function public.research_active_device_session(uuid) to authenticated;

-- Research RPCs use this wrapper instead of the platform-wide permission helper.
-- Device/session validity and the existing VDC permission are both mandatory.
create or replace function public.research_has_vdc_permission(
 p_permission_code text,p_vdc_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $function$
begin
 return public.research_active_device_session(p_vdc_id)
  and public.has_vdc_permission(p_permission_code,p_vdc_id);
end;
$function$;
revoke execute on function public.research_has_vdc_permission(text,uuid) from public,anon;
grant execute on function public.research_has_vdc_permission(text,uuid) to authenticated;

-- Add the device/session guard to each existing Research policy's USING and/or
-- WITH CHECK expression. This preserves the existing policy logic and combines
-- the guard with AND; it does not create a permissive policy that could broaden access.
-- Apply research-session-device-policy-guard-patch.sql after every Research table policy is created.
-- This authenticated helper is called from assignment RLS policies and is also
-- directly executable by authenticated clients. Keep its own permission check
-- behind the same live session/device guard, not only the outer RLS policy.
create or replace function public.research_has_active_assignment_for_version(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid
)
returns boolean
language sql
security definer
volatile
set search_path = ''
as $function$
 select exists (
  select 1
  from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  join public.research_study_instruments si on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=si.vdc_id
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and si.questionnaire_version_id=p_questionnaire_version_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and st.status='active' and qv.status='published'
   and public.research_has_vdc_permission('collect_research',p_vdc_id)
 );
$function$;

-- RPC integration requirements:
-- 1. In the Research RPC draft, use research_has_vdc_permission(permission,vdc)
--    for every authenticated Research operation that currently calls has_vdc_permission.
-- 2. The initial enrolment request is the sole bootstrap exception: it must require
--    has_vdc_permission('collect_research',vdc) AND a non-null
--    research_current_auth_session_id(), because the device is not yet approved.
-- 3. Store research_current_auth_session_id() on the challenge.
-- 4. The service-only proof-completion RPC must verify the stored session still exists
--    for the challenge user, then insert a binding row for that exact session/device/VDC.
-- 5. Keep proof verification and device approval separate. A pending device cannot
--    pass research_active_device_session().
-- 6. Revoke/suspend operations take effect immediately because the common guard
--    reads the current device status on every protected request.
-- 7. Re-test every Research RLS policy and authenticated RPC. Service-role jobs
--    remain separately allowlisted and must never become user-originated bypasses.

commit;

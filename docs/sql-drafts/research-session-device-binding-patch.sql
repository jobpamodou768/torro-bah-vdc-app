-- Research session-bound device access patch.
-- Apply in disposable PostgreSQL/Supabase test only, after the Research schema draft
-- and before the Research RPC draft. This is a draft patch, not a hosted migration.

begin;

-- An enrolment challenge is tied to the exact Auth session that requested it.
-- Auth session rows may be deleted at logout, so retain the UUID without an FK.
alter table public.research_device_enrolment_challenges
 add column session_id uuid;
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
language sql
stable
security definer
set search_path = ''
as $function$
 select exists (
  select 1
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
   and d.status='active'
 );
$function$;
revoke execute on function public.research_active_device_session(uuid) from public,anon;
grant execute on function public.research_active_device_session(uuid) to authenticated;

-- Research RPCs use this wrapper instead of the platform-wide permission helper.
-- Device/session validity and the existing VDC permission are both mandatory.
create or replace function public.research_has_vdc_permission(
 p_permission_code text,p_vdc_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
 select public.research_active_device_session(p_vdc_id)
  and public.has_vdc_permission(p_permission_code,p_vdc_id);
$function$;
revoke execute on function public.research_has_vdc_permission(text,uuid) from public,anon;
grant execute on function public.research_has_vdc_permission(text,uuid) to authenticated;

-- Add the device/session guard to each existing Research policy's USING and/or
-- WITH CHECK expression. This preserves the existing policy logic and combines
-- the guard with AND; it does not create a permissive policy that could broaden access.
do $policy_guard$
declare
 r record;
 v_sql text;
begin
 for r in
  select schemaname,tablename,policyname,qual,with_check
  from pg_catalog.pg_policies
  where schemaname='public'
   and tablename like 'research\_%' escape '\'
   and tablename<>'research_device_session_bindings'
 loop
  v_sql := format('alter policy %I on %I.%I',
   r.policyname,r.schemaname,r.tablename);
  if r.qual is not null then
   v_sql := v_sql || format(
    ' using ((%s) and public.research_active_device_session(vdc_id))',r.qual);
  end if;
  if r.with_check is not null then
   v_sql := v_sql || format(
    ' with check ((%s) and public.research_active_device_session(vdc_id))',r.with_check);
  end if;
  execute v_sql;
 end loop;
end;
$policy_guard$;

commit;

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

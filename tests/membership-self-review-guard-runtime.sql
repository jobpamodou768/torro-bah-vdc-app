\set ON_ERROR_STOP on
-- Disposable PostgreSQL 17 regression fixture; no hosted data is used.
create schema if not exists auth;
create or replace function auth.uid()
returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

create table public.membership_applications (
  id uuid primary key,
  vdc_id uuid not null,
  applicant_user_id uuid,
  application_status text not null default 'pending',
  rejection_reason text,
  reviewed_by uuid,
  reviewed_at timestamptz,
  decision_date timestamptz
);
create table public.membership_verifications (
  id bigint generated always as identity primary key,
  application_id uuid not null references public.membership_applications(id),
  officer_role text not null,
  decision text not null,
  comments text,
  verified_by uuid not null,
  verification_method text not null,
  unique (application_id, officer_role)
);
create or replace function public.has_vdc_role(p_role text, p_vdc_id uuid)
returns boolean language sql stable
as $$ select current_setting('test.vdc_role', true) = p_role $$;
create or replace function public.has_vdc_permission(p_permission text, p_vdc_id uuid)
returns boolean language sql stable
as $$ select p_permission = 'approve_members' $$;

-- Placeholder for the already-existing production function signature.
create or replace function public.record_membership_verification(
  p_application_id uuid, p_decision text, p_comments text default null
) returns text language sql security definer set search_path to ''
as $$ select 'pending'::text $$;

insert into public.membership_applications(id,vdc_id,applicant_user_id) values
('00000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001'),
('00000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001',null),
('00000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001');

\i supabase/migrations/20261214100200_guard_membership_application_self_review.sql

do $$
begin
  perform set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000001',false);
  perform set_config('test.vdc_role','secretary_general',false);
  begin
    perform public.record_membership_verification(
      '00000000-0000-0000-0000-000000000001','approved',null
    );
    raise exception 'FAIL: applicant self-verification was allowed';
  exception when others then
    if sqlerrm <> 'You cannot verify your own membership application' then
      raise;
    end if;
  end;
  if exists (select 1 from public.membership_verifications where application_id='00000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL: self-verification wrote a verification row';
  end if;

  -- Secretary approval alone must leave the application pending.
  perform set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000001',false);
  if public.record_membership_verification('00000000-0000-0000-0000-000000000003','approved',null) <> 'pending' then
    raise exception 'FAIL: first approval bypassed the second officer';
  end if;

  -- A distinct Chairperson supplies the second approval.
  perform set_config('request.jwt.claim.sub','50000000-0000-0000-0000-000000000001',false);
  perform set_config('test.vdc_role','chairperson',false);
  if public.record_membership_verification('00000000-0000-0000-0000-000000000003','approved',null) <> 'approved' then
    raise exception 'FAIL: independent two-officer approval did not complete';
  end if;

  -- Null applicant identity supports a legitimate representative-submitted record.
  perform set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000001',false);
  perform set_config('test.vdc_role','secretary_general',false);
  if public.record_membership_verification('00000000-0000-0000-0000-000000000002','approved',null) <> 'pending' then
    raise exception 'FAIL: proxy-submitted application with null applicant ID was blocked';
  end if;
end $$;

select 'PASS: applicant self-review blocked; independent dual approval and null-applicant proxy submission preserved' as result;

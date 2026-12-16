# Preview ledger SQL supplement — part 4

> **ARCHIVAL EVIDENCE ONLY — NOT A MIGRATION FILE.** These statements were read from the hosted Supabase migration ledger. Do not execute this document, replay it, or copy its SQL blocks into `supabase/migrations/`. It is not a canonical migration chain. Review each statement against the live schema and repository history before any future forward-only change. No hosted database was modified by this export.

## 20261214120645 — bind_financial_permissions_to_member_identity

Source: hosted preview project migration ledger. Stored statement payload; character count: 1542.

````sql
-- Bind financial permissions to the same authenticated identity stored on the member.
-- This is defense in depth: user_accounts.id must equal members.user_id.
create or replace function public.has_vdc_financial_permission(
  target_vdc_id uuid,
  requested_permission text
)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m
      on m.id = ua.member_id
     and m.user_id = ua.id
    join public.member_role_assignments mra
      on mra.member_id = ua.member_id
     and mra.vdc_id = m.vdc_id
    join public.roles r
      on r.id = mra.role_id
    join public.role_permissions rp
      on rp.role_id = r.id
    join public.permissions p
      on p.id = rp.permission_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.status = 'approved'
      and m.vdc_id = target_vdc_id
      and mra.vdc_id = target_vdc_id
      and mra.is_active = true
      and (mra.start_date is null or mra.start_date <= current_date)
      and (mra.end_date is null or mra.end_date >= current_date)
      and r.is_active = true
      and p.permission_code = requested_permission
  );
$function$;

-- Keep the existing API boundary: authenticated clients and service_role only.
revoke all on function public.has_vdc_financial_permission(uuid, text)
  from public, anon, authenticated;
grant execute on function public.has_vdc_financial_permission(uuid, text)
  to authenticated, service_role;

````

## 20261214120646 — lock_legacy_financial_approval_workflow

Source: hosted preview project migration ledger. Stored statement payload; character count: 9645.

````sql
-- Close the legacy payment-request approval bypass.
-- All client decisions must go through record_financial_approval(); the trigger
-- independently enforces request state and verifier/approver separation.
revoke insert on table public.financial_approvals from public, anon, authenticated;
drop policy if exists financial_approvals_insert on public.financial_approvals;

create or replace function public.record_financial_approval(
  p_payment_request_id uuid,
  p_approval_stage text,
  p_decision text,
  p_comments text default null,
  p_delegation_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_request public.financial_payment_requests%rowtype;
  v_approval_id uuid;
  v_delegated boolean;
  v_required_permission text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required.';
  end if;

  select *
    into v_request
  from public.financial_payment_requests
  where id = p_payment_request_id
  for update;

  if not found then
    raise exception 'Payment request not found.';
  end if;

  if v_request.requested_by = auth.uid() then
    raise exception 'You cannot approve your own request.';
  end if;

  if p_decision = 'rejected'
     and nullif(btrim(p_comments), '') is null then
    raise exception 'A written reason is required for rejection.';
  end if;

  v_delegated := p_delegation_id is not null;

  if p_approval_stage = 'verification' then
    if v_request.status <> 'pending_verification'
       or p_decision not in ('verified', 'rejected')
       or v_delegated
       or not public.has_vdc_financial_permission(
         v_request.vdc_id, 'verify_payments'
       ) then
      raise exception 'Verification not authorised or request is not awaiting verification.';
    end if;

  elsif p_approval_stage = 'final_approval' then
    if v_request.status <> 'pending_approval'
       or p_decision not in ('approved', 'rejected') then
      raise exception 'Request is not awaiting final approval.';
    end if;

    if v_request.verified_by is null then
      raise exception 'A separate verification record is required first.';
    end if;
    if v_request.verified_by = auth.uid() then
      raise exception 'The verifier cannot make the final decision on the same request.';
    end if;

    if p_decision = 'approved' then
      v_required_permission := 'approve_payments';
    else
      v_required_permission := 'reject_payments';
    end if;

    if v_delegated then
      if not public.can_use_financial_delegation_for_action(
        v_request.vdc_id, v_request.id, p_delegation_id,
        auth.uid(), v_required_permission
      ) then
        raise exception 'Valid delegation required for this decision.';
      end if;
    else
      if not public.has_vdc_financial_permission(
        v_request.vdc_id, v_required_permission
      ) then
        raise exception 'Required final decision permission is missing.';
      end if;

      if p_decision = 'approved' and not exists (
        select 1
        from public.financial_approval_limits l
        where l.vdc_id = v_request.vdc_id
          and l.approved_by = auth.uid()
          and l.currency = v_request.currency
          and l.maximum_amount >= v_request.amount
          and l.effective_from <= current_date
          and (l.effective_until is null or l.effective_until >= current_date)
      ) then
        raise exception 'No valid approval limit covers this payment.';
      end if;
    end if;
  else
    raise exception 'Invalid approval stage.';
  end if;

  insert into public.financial_approvals (
    vdc_id, payment_request_id, approval_stage, decision, officer_id,
    acted_under_delegation, delegation_id, comments, decision_date
  ) values (
    v_request.vdc_id, v_request.id, p_approval_stage, p_decision, auth.uid(),
    v_delegated, p_delegation_id, p_comments, now()
  )
  returning id into v_approval_id;

  if p_approval_stage = 'verification' then
    if p_decision = 'verified' then
      update public.financial_payment_requests
      set status = 'pending_approval',
          verified_by = auth.uid(),
          verified_at = now(),
          verification_notes = p_comments,
          updated_at = now()
      where id = v_request.id;
    else
      update public.financial_payment_requests
      set status = 'rejected',
          rejected_by = auth.uid(),
          rejected_at = now(),
          rejection_reason = p_comments,
          updated_at = now()
      where id = v_request.id;
    end if;
  else
    if p_decision = 'approved' then
      update public.financial_payment_requests
      set status = 'approved',
          approved_by = auth.uid(),
          approved_at = now(),
          approval_notes = p_comments,
          updated_at = now()
      where id = v_request.id;
    else
      update public.financial_payment_requests
      set status = 'rejected',
          rejected_by = auth.uid(),
          rejected_at = now(),
          rejection_reason = p_comments,
          updated_at = now()
      where id = v_request.id;
    end if;
  end if;

  return v_approval_id;
end;
$function$;

create or replace function public.validate_financial_approval()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_required_permission text;
  v_request_status text;
  v_verified_by uuid;
begin
  if new.officer_id is distinct from auth.uid() then
    raise exception 'Approval officer must be the logged-in user.';
  end if;

  if new.acted_under_delegation is distinct from (new.delegation_id is not null) then
    raise exception 'Delegation details are inconsistent.';
  end if;

  if new.decision = 'rejected'
     and nullif(btrim(new.comments), '') is null then
    raise exception 'A written rejection reason is required.';
  end if;

  select pr.status, pr.verified_by
    into v_request_status, v_verified_by
  from public.financial_payment_requests pr
  where pr.id = new.payment_request_id
    and pr.vdc_id = new.vdc_id
  for update;

  if not found then
    raise exception 'Payment request not found in the specified VDC.';
  end if;

  if new.approval_stage = 'verification' then
    if v_request_status <> 'pending_verification' then
      raise exception 'Only requests awaiting verification may be verified.';
    end if;
    if new.acted_under_delegation
       or not public.has_vdc_financial_permission(new.vdc_id, 'verify_payments')
       or new.decision not in ('verified', 'rejected') then
      raise exception 'Unauthorised verification action.';
    end if;

  elsif new.approval_stage = 'final_approval' then
    if v_request_status <> 'pending_approval' then
      raise exception 'Only verified requests awaiting final approval may receive a final decision.';
    end if;
    if v_verified_by is null then
      raise exception 'A separate verification record is required first.';
    end if;
    if v_verified_by = new.officer_id then
      raise exception 'The verifier cannot make the final decision on the same request.';
    end if;
    if not exists (
      select 1
      from public.financial_approvals a
      where a.payment_request_id = new.payment_request_id
        and a.vdc_id = new.vdc_id
        and a.approval_stage = 'verification'
        and a.decision = 'verified'
        and a.officer_id = v_verified_by
    ) then
      raise exception 'A matching verification approval record is required.';
    end if;

    if new.decision not in ('approved', 'rejected') then
      raise exception 'Invalid final approval decision.';
    end if;

    if new.decision = 'approved' then
      v_required_permission := 'approve_payments';
    else
      v_required_permission := 'reject_payments';
    end if;

    if new.acted_under_delegation then
      if not public.can_use_financial_delegation_for_action(
        new.vdc_id, new.payment_request_id, new.delegation_id,
        new.officer_id, v_required_permission
      ) then
        raise exception 'No valid delegation for this decision.';
      end if;
    else
      if not public.has_vdc_financial_permission(new.vdc_id, v_required_permission) then
        raise exception 'Required final decision permission is missing.';
      end if;

      if new.decision = 'approved' and not exists (
        select 1
        from public.financial_payment_requests pr
        join public.financial_approval_limits l on l.vdc_id = pr.vdc_id
        where pr.id = new.payment_request_id
          and pr.vdc_id = new.vdc_id
          and l.approved_by = new.officer_id
          and l.currency = pr.currency
          and l.maximum_amount >= pr.amount
          and l.effective_from <= current_date
          and (l.effective_until is null or l.effective_until >= current_date)
      ) then
        raise exception 'No valid approval limit in the request currency covers this payment.';
      end if;
    end if;
  else
    raise exception 'Invalid approval stage.';
  end if;

  if exists (
    select 1
    from public.financial_payment_requests pr
    where pr.id = new.payment_request_id
      and pr.vdc_id = new.vdc_id
      and pr.requested_by = new.officer_id
  ) then
    raise exception 'An officer cannot approve their own request.';
  end if;

  return new;
end;
$function$;

-- Keep the RPC callable by authenticated clients; table INSERT is deliberately
-- unavailable to them and is performed only inside the protected definer RPC.
revoke all on function public.record_financial_approval(uuid, text, text, text, uuid)
  from public, anon;
grant execute on function public.record_financial_approval(uuid, text, text, text, uuid)
  to authenticated, service_role;

````

## 20261214120648 — lock_financial_debt_direct_writes

Source: hosted preview project migration ledger. Stored statement payload; character count: 1476.

````sql
-- Financial debt records have no authenticated approval/update workflow yet.
-- Permit clients to create draft proposals only; prevent direct status promotion,
-- retrospective amendment, or deletion until a separately tested workflow exists.
revoke update, delete on table public.financial_debts from public, anon, authenticated;
drop policy if exists financial_debts_update on public.financial_debts;

create or replace function public.protect_financial_debt_record()
returns trigger
language plpgsql
set search_path to ''
as $function$
begin
  if current_user in ('postgres', 'service_role') then
    if tg_op = 'DELETE' then
      return old;
    end if;
    return new;
  end if;

  if tg_op = 'INSERT' then
    if auth.uid() is null
       or new.created_by is distinct from auth.uid()
       or new.status is distinct from 'draft' then
      raise exception 'Authenticated users may create only their own draft debt records.';
    end if;
    return new;
  end if;

  raise exception 'Financial debt records cannot be changed or deleted directly. Use an authorised debt workflow.';
end;
$function$;

drop trigger if exists protect_financial_debt_record_trigger on public.financial_debts;
create trigger protect_financial_debt_record_trigger
before insert or update or delete on public.financial_debts
for each row execute function public.protect_financial_debt_record();

revoke all on function public.protect_financial_debt_record() from public, anon, authenticated;

````

## 20261214122057 — revoke_anon_postgres_public_defaults

Source: hosted preview project migration ledger. Stored statement payload; character count: 534.

````sql
-- Close the remaining postgres-owned default privilege gap in Preview.
-- The existing public QR verifier's explicit EXECUTE grant is unchanged.
-- Supabase-managed supabase_admin defaults are outside this project's role authority.
begin;
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke all on sequences from anon;
alter default privileges for role postgres in schema public revoke execute on functions from anon;
commit;

````

## 20261215080955 — lock_member_role_assignment_direct_writes

Source: hosted preview project migration ledger. Stored statement payload; character count: 1772.

````sql
-- Prevent membership managers from directly granting or changing application roles.
-- Built-in role assignments must be created only by the protected officer-appointment
-- approval RPC. Existing assignments and all records are preserved.
begin;

revoke insert, update on table public.member_role_assignments from authenticated;

drop policy if exists role_assignments_vdc_insert
  on public.member_role_assignments;
drop policy if exists role_assignments_vdc_update
  on public.member_role_assignments;

-- Keep authenticated read access subject to the existing VDC-scoped SELECT policy.
-- The SECURITY DEFINER appointment-decision RPC remains the controlled write path.
do $verify$
begin
  if has_table_privilege('authenticated', 'public.member_role_assignments', 'INSERT') then
    raise exception 'Security check failed: authenticated still has INSERT on member_role_assignments';
  end if;
  if has_table_privilege('authenticated', 'public.member_role_assignments', 'UPDATE') then
    raise exception 'Security check failed: authenticated still has UPDATE on member_role_assignments';
  end if;
  if not has_table_privilege('authenticated', 'public.member_role_assignments', 'SELECT') then
    raise exception 'Compatibility check failed: authenticated lost SELECT on member_role_assignments';
  end if;
  if not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'record_officer_appointment_decision'
      and p.prosecdef = true
      and pg_get_userbyid(p.proowner) = 'postgres'
  ) then
    raise exception 'Compatibility check failed: protected officer-appointment decision RPC is missing or not SECURITY DEFINER-owned by postgres';
  end if;
end;
$verify$;

commit;
````

## 20261215081433 — block_officer_candidate_self_approval

Source: hosted preview project migration ledger. Stored statement payload; character count: 2843.

````sql
-- An officer candidate must not approve their own appointment, even when
-- another authorised manager submitted the appointment request.
begin;

create or replace function public.record_officer_appointment_decision(
  p_appointment_id uuid,
  p_decision text,
  p_comments text default null
)
returns text
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_appointment public.vdc_officer_appointments%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Invalid appointment decision'; end if;

  select * into v_appointment
  from public.vdc_officer_appointments
  where id=p_appointment_id
  for update;

  if not found then raise exception 'Appointment request not found'; end if;
  if not public.has_vdc_permission('approve_members',v_appointment.vdc_id) then
    raise exception 'You are not authorised to approve officer appointments';
  end if;
  if v_appointment.status <> 'pending' then raise exception 'This appointment is no longer pending'; end if;
  if v_appointment.appointed_by=auth.uid() then
    raise exception 'You cannot approve your own appointment request';
  end if;
  if exists (
    select 1
    from public.user_accounts ua
    where ua.member_id = v_appointment.member_id
      and ua.id = auth.uid()
  ) then
    raise exception 'The appointed candidate cannot approve their own appointment';
  end if;
  if p_decision='rejected' and length(btrim(coalesce(p_comments,'')))=0 then
    raise exception 'A written rejection reason is required';
  end if;

  update public.vdc_officer_appointments
  set status=p_decision, approved_by=auth.uid(), approved_at=now(),
      approval_notes=nullif(btrim(p_comments),''), updated_at=now()
  where id=p_appointment_id;

  if p_decision='approved'
     and v_appointment.role_id is not null
     and v_appointment.record_scope='official' then
    insert into public.member_role_assignments
      (member_id,role_id,vdc_id,start_date,end_date,is_active,notes)
    values
      (v_appointment.member_id,v_appointment.role_id,v_appointment.vdc_id,
       v_appointment.start_date,v_appointment.end_date,true,
       concat_ws(E'\\n',nullif(v_appointment.notes,''),'Approved appointment: '||v_appointment.id::text));
  end if;
  return p_decision;
end;
$function$;

do $verify$
begin
  if not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
      and p.proname='record_officer_appointment_decision'
      and p.prosecdef
      and pg_get_userbyid(p.proowner)='postgres'
      and coalesce(array_to_string(p.proconfig,','),'') like '%search_path=%'
  ) then
    raise exception 'Security verification failed for appointment decision RPC';
  end if;
end;
$verify$;

commit;
````

## 20261215081506 — revalidate_officer_appointment_at_approval

Source: hosted preview project migration ledger. Stored statement payload; character count: 4119.

````sql
-- Revalidate the candidate and selected position at decision time.
-- This prevents a pending request becoming effective after a member or position
-- has been suspended, moved, or deactivated.
begin;

create or replace function public.record_officer_appointment_decision(
  p_appointment_id uuid,
  p_decision text,
  p_comments text default null
)
returns text
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_appointment public.vdc_officer_appointments%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Invalid appointment decision'; end if;

  select * into v_appointment
  from public.vdc_officer_appointments
  where id=p_appointment_id
  for update;

  if not found then raise exception 'Appointment request not found'; end if;
  if not public.has_vdc_permission('approve_members',v_appointment.vdc_id) then
    raise exception 'You are not authorised to approve officer appointments';
  end if;
  if v_appointment.status <> 'pending' then raise exception 'This appointment is no longer pending'; end if;
  if v_appointment.appointed_by=auth.uid() then
    raise exception 'You cannot approve your own appointment request';
  end if;
  if exists (
    select 1 from public.user_accounts ua
    where ua.member_id=v_appointment.member_id and ua.id=auth.uid()
  ) then
    raise exception 'The appointed candidate cannot approve their own appointment';
  end if;

  if p_decision='approved' then
    if not exists (
      select 1 from public.members m
      where m.id=v_appointment.member_id
        and m.vdc_id=v_appointment.vdc_id
        and m.status='approved'
    ) then
      raise exception 'The candidate is no longer an approved member of this VDC';
    end if;

    if v_appointment.role_id is not null and not exists (
      select 1 from public.roles r
      where r.id=v_appointment.role_id
        and r.is_active=true
        and r.role_code <> 'system_admin'
    ) then
      raise exception 'The selected application role is no longer eligible for appointment';
    end if;

    if v_appointment.custom_position_id is not null and not exists (
      select 1 from public.vdc_custom_positions cp
      where cp.id=v_appointment.custom_position_id
        and cp.vdc_id=v_appointment.vdc_id
        and cp.is_active=true
    ) then
      raise exception 'The selected custom position is no longer active in this VDC';
    end if;
  end if;

  if p_decision='rejected' and length(btrim(coalesce(p_comments,'')))=0 then
    raise exception 'A written rejection reason is required';
  end if;

  update public.vdc_officer_appointments
  set status=p_decision, approved_by=auth.uid(), approved_at=now(),
      approval_notes=nullif(btrim(p_comments),''), updated_at=now()
  where id=p_appointment_id;

  if p_decision='approved'
     and v_appointment.role_id is not null
     and v_appointment.record_scope='official' then
    insert into public.member_role_assignments
      (member_id,role_id,vdc_id,start_date,end_date,is_active,notes)
    values
      (v_appointment.member_id,v_appointment.role_id,v_appointment.vdc_id,
       v_appointment.start_date,v_appointment.end_date,true,
       concat_ws(E'\\n',nullif(v_appointment.notes,''),'Approved appointment: '||v_appointment.id::text));
  end if;
  return p_decision;
end;
$function$;

do $verify$
begin
  if not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
      and p.proname='record_officer_appointment_decision'
      and p.prosecdef
      and pg_get_userbyid(p.proowner)='postgres'
      and coalesce(array_to_string(p.proconfig,','),'') like '%search_path=%'
      and position('The candidate is no longer an approved member of this VDC' in pg_get_functiondef(p.oid)) > 0
      and position('The selected custom position is no longer active in this VDC' in pg_get_functiondef(p.oid)) > 0
  ) then
    raise exception 'Security verification failed for appointment decision revalidation';
  end if;
end;
$verify$;

commit;
````

## 20261215081639 — 20261215100000_restrict_member_identity_column_updates

Source: hosted preview project migration ledger. Stored statement payload; character count: 1917.

````sql
BEGIN;

-- Keep member profile maintenance available while removing direct control
-- over immutable identity and VDC-linkage fields.
REVOKE UPDATE ON TABLE public.members FROM authenticated;

GRANT UPDATE (
  full_name,
  phone,
  email,
  category,
  status,
  residential_status,
  current_residence,
  rejection_reason,
  status_reason,
  photo_path,
  photo_uploaded_at,
  village_connection,
  residence_country,
  residence_region,
  residence_district,
  updated_at
) ON TABLE public.members TO authenticated;

DO $verify$
BEGIN
  IF has_table_privilege('authenticated', 'public.members', 'UPDATE') THEN
    RAISE EXCEPTION 'Unexpected table-level UPDATE remains on public.members';
  END IF;

  IF has_column_privilege('authenticated', 'public.members', 'vdc_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'user_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'source_application_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'membership_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'created_at', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'registration_date', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'status_changed_at', 'UPDATE') THEN
    RAISE EXCEPTION 'A protected member identity/linkage column remains directly updateable';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.members', 'full_name', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'phone', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'status', 'UPDATE') THEN
    RAISE EXCEPTION 'Expected member profile/status editing privileges were not retained';
  END IF;
END
$verify$;

COMMIT;
````

## 20261215081758 — 20261215110000_bind_document_upload_paths_to_uploader

Source: hosted preview project migration ledger. Stored statement payload; character count: 1605.

````sql
BEGIN;

DROP POLICY IF EXISTS vdc_documents_storage_insert ON storage.objects;

CREATE POLICY vdc_documents_storage_insert
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'vdc-documents'
  AND array_length(storage.foldername(name), 1) >= 3
  AND (storage.foldername(name))[3] = (select auth.uid())::text
  AND (
    has_vdc_financial_permission(
      ((storage.foldername(name))[1])::uuid,
      'manage_documents'
    )
    OR (
      (storage.foldername(name))[2] = ANY (
        ARRAY[
          'invoice','quotation','payment_voucher','receipt',
          'delivery_note','completion_certificate','bank_deposit_slip',
          'withdrawal_evidence','transfer_confirmation','approval_evidence'
        ]::text[]
      )
      AND (
        has_vdc_financial_permission(
          ((storage.foldername(name))[1])::uuid,
          'manage_finances'
        )
        OR has_vdc_financial_permission(
          ((storage.foldername(name))[1])::uuid,
          'create_payment_requests'
        )
      )
    )
  )
);

DO $verify$
DECLARE
  policy_check text;
BEGIN
  SELECT with_check INTO policy_check
  FROM pg_policies
  WHERE schemaname='storage'
    AND tablename='objects'
    AND policyname='vdc_documents_storage_insert';

  IF policy_check IS NULL
     OR policy_check NOT LIKE '%foldername(name))[3]%'
     OR policy_check NOT LIKE '%auth.uid()%'
     OR policy_check NOT LIKE '%manage_documents%'
     OR policy_check NOT LIKE '%create_payment_requests%' THEN
    RAISE EXCEPTION 'Document storage upload policy verification failed';
  END IF;
END
$verify$;

COMMIT;
````

## 20261215082136 — bind_document_metadata_to_storage_identity

Source: hosted preview project migration ledger. Stored statement payload; character count: 2238.

````sql
BEGIN;

CREATE OR REPLACE FUNCTION public.validate_vdc_document_links()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    path_parts text[];
BEGIN
    path_parts := string_to_array(NEW.storage_path, '/');

    IF array_length(path_parts, 1) < 4
       OR path_parts[1] <> NEW.vdc_id::text
       OR path_parts[2] <> NEW.document_category
       OR path_parts[3] <> NEW.uploaded_by::text THEN
        RAISE EXCEPTION 'Document storage path must match its VDC, category, and uploader';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM storage.objects o
        WHERE o.bucket_id = 'vdc-documents'
          AND o.name = NEW.storage_path
          AND o.owner_id = NEW.uploaded_by::text
    ) THEN
        RAISE EXCEPTION 'Document storage object must exist and belong to the registered uploader';
    END IF;

    IF NEW.payment_request_id IS NOT NULL
       AND NOT EXISTS (
           SELECT 1
           FROM public.financial_payment_requests p
           WHERE p.id = NEW.payment_request_id
             AND p.vdc_id = NEW.vdc_id
       ) THEN
        RAISE EXCEPTION 'Payment request must belong to the same VDC';
    END IF;

    IF NEW.financial_transaction_id IS NOT NULL
       AND NOT EXISTS (
           SELECT 1
           FROM public.financial_transactions t
           WHERE t.id = NEW.financial_transaction_id
             AND t.vdc_id = NEW.vdc_id
       ) THEN
        RAISE EXCEPTION 'Financial transaction must belong to the same VDC';
    END IF;

    RETURN NEW;
END;
$function$;

DO $verify$
DECLARE
    bad_count bigint;
BEGIN
    SELECT count(*) INTO bad_count
    FROM public.vdc_documents d
    LEFT JOIN storage.objects o
      ON o.bucket_id = 'vdc-documents'
     AND o.name = d.storage_path
    WHERE (string_to_array(d.storage_path, '/'))[1] <> d.vdc_id::text
       OR (string_to_array(d.storage_path, '/'))[2] <> d.document_category
       OR (string_to_array(d.storage_path, '/'))[3] <> d.uploaded_by::text
       OR o.id IS NULL
       OR o.owner_id <> d.uploaded_by::text;

    IF bad_count <> 0 THEN
        RAISE EXCEPTION 'Document metadata integrity verification failed for % existing rows', bad_count;
    END IF;
END;
$verify$;

COMMIT;
````

## 20261215082606 — 20261215130000_bind_approval_limit_approver_to_actor

Source: hosted preview project migration ledger. Stored statement payload; character count: 2019.

````sql

create or replace function public.protect_financial_approval_limits()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if tg_op = 'UPDATE' or tg_op = 'DELETE' then
    raise exception 'Approval limits cannot be edited or deleted. Record a new formal resolution.';
  end if;

  if new.recorded_by is distinct from auth.uid() then
    raise exception 'The recording officer must be the logged-in user.';
  end if;

  if new.approved_by is distinct from auth.uid() then
    raise exception 'The approving Chairperson must be the logged-in user recording this approval limit.';
  end if;

  if not exists (
       select 1 from public.vdc_enabled_currencies ec
       where ec.vdc_id = new.vdc_id
         and ec.currency_code = new.currency
         and ec.is_enabled = true
     )
     or new.maximum_amount <= 0
     or new.resolution_date > new.effective_from
     or btrim(coalesce(new.resolution_reference, '')) = ''
     or btrim(coalesce(new.decision_summary, '')) = '' then
    raise exception 'Invalid financial approval limit, currency or resolution details.';
  end if;

  if not exists (
    select 1
    from public.members m
    join public.user_accounts ua on ua.member_id = m.id
    join public.member_role_assignments mra on mra.member_id = m.id and mra.vdc_id = m.vdc_id
    join public.roles r on r.id = mra.role_id
    join public.role_permissions rp on rp.role_id = r.id
    join public.permissions p on p.id = rp.permission_id
    where m.user_id = new.approved_by
      and m.vdc_id = new.vdc_id
      and m.status = 'approved'
      and ua.account_status = 'active'
      and mra.is_active = true
      and mra.start_date <= new.effective_from
      and (mra.end_date is null or mra.end_date >= new.effective_from)
      and r.role_code = 'chairperson'
      and p.permission_code = 'approve_payments'
  ) then
    raise exception 'The approving officer must be an active, authorised Chairperson of this VDC.';
  end if;

  return new;
end;
$function$;

````

## 20261215082751 — 20261215140000_align_global_permission_check_with_active_membership

Source: hosted preview project migration ledger. Stored statement payload; character count: 937.

````sql

create or replace function public.has_permission(requested_permission text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m
      on m.id = ua.member_id
     and m.user_id = ua.id
    join public.member_role_assignments mra
      on mra.member_id = m.id
     and mra.vdc_id = m.vdc_id
    join public.roles r
      on r.id = mra.role_id
    join public.role_permissions rp
      on rp.role_id = r.id
    join public.permissions p
      on p.id = rp.permission_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.status = 'approved'
      and mra.is_active = true
      and mra.start_date <= current_date
      and (mra.end_date is null or mra.end_date >= current_date)
      and r.is_active = true
      and p.permission_code = requested_permission
  );
$function$;

````

## 20261215082957 — 20261215150000_add_controlled_officer_appointment_termination

Source: hosted preview project migration ledger. Stored statement payload; character count: 7455.

````sql

create table if not exists public.vdc_officer_termination_requests (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete cascade,
  appointment_id uuid not null references public.vdc_officer_appointments(id),
  request_type text not null check (request_type in ('resignation','removal')),
  reason text not null check (length(btrim(reason)) >= 10),
  original_appointment_end_date date,
  requested_by uuid not null references auth.users(id),
  requested_at timestamptz not null default now(),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  decided_by uuid references auth.users(id),
  decided_at timestamptz,
  decision_reason text,
  constraint vdc_officer_termination_decision_consistency check (
    (status = 'pending' and decided_by is null and decided_at is null)
    or
    (status in ('approved','rejected') and decided_by is not null and decided_at is not null)
  )
);

create index if not exists vdc_officer_termination_requests_vdc_status_idx
 on public.vdc_officer_termination_requests(vdc_id,status,requested_at desc);
create index if not exists vdc_officer_termination_requests_appointment_idx
 on public.vdc_officer_termination_requests(appointment_id,requested_at desc);

alter table public.vdc_officer_termination_requests enable row level security;
revoke all on public.vdc_officer_termination_requests from anon, authenticated;
grant select on public.vdc_officer_termination_requests to authenticated;

drop policy if exists vdc_officer_termination_requests_select on public.vdc_officer_termination_requests;
create policy vdc_officer_termination_requests_select
on public.vdc_officer_termination_requests
for select to authenticated
using (
 requested_by = (select auth.uid())
 or public.has_vdc_permission('view_members',vdc_id)
);

create or replace function public.request_officer_appointment_termination(
 p_appointment_id uuid,
 p_request_type text,
 p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_appointment public.vdc_officer_appointments%rowtype;
 v_request_id uuid;
 v_is_candidate boolean;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_request_type not in ('resignation','removal') then
   raise exception 'Invalid termination request type.';
 end if;
 if length(btrim(coalesce(p_reason,''))) < 10 then
   raise exception 'Please provide a meaningful written reason of at least 10 characters.';
 end if;

 select * into v_appointment
 from public.vdc_officer_appointments
 where id=p_appointment_id
 for update;

 if not found then raise exception 'Officer appointment not found.'; end if;
 if v_appointment.record_scope <> 'official' then
   raise exception 'Only official officer appointments can use this termination workflow.';
 end if;
 if v_appointment.status <> 'approved' then
   raise exception 'Only an active approved appointment can be ended.';
 end if;

 select exists (
   select 1 from public.user_accounts ua
   where ua.id=auth.uid()
     and ua.member_id=v_appointment.member_id
     and ua.account_status='active'
 ) into v_is_candidate;

 if p_request_type='resignation' then
   if not v_is_candidate then
     raise exception 'A resignation request must be submitted by the appointed officer.';
   end if;
 else
   if v_is_candidate then
     raise exception 'The appointed officer cannot submit a removal request against their own appointment.';
   end if;
   if not public.has_vdc_permission('manage_members',v_appointment.vdc_id) then
     raise exception 'You are not authorised to request an officer removal.';
   end if;
 end if;

 if exists (
   select 1 from public.vdc_officer_termination_requests tr
   where tr.appointment_id=v_appointment.id and tr.status='pending'
 ) then
   raise exception 'A termination request is already awaiting a decision.';
 end if;

 insert into public.vdc_officer_termination_requests(
   vdc_id,appointment_id,request_type,reason,original_appointment_end_date,requested_by
 ) values (
   v_appointment.vdc_id,v_appointment.id,p_request_type,btrim(p_reason),
   v_appointment.end_date,auth.uid()
 ) returning id into v_request_id;

 return v_request_id;
end;
$function$;

create or replace function public.decide_officer_appointment_termination(
 p_request_id uuid,
 p_decision text,
 p_decision_reason text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_request public.vdc_officer_termination_requests%rowtype;
 v_appointment public.vdc_officer_appointments%rowtype;
 v_candidate_user uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_decision not in ('approved','rejected') then
   raise exception 'Invalid termination decision.';
 end if;
 if p_decision='rejected' and length(btrim(coalesce(p_decision_reason,''))) < 10 then
   raise exception 'A written reason of at least 10 characters is required for rejection.';
 end if;

 select * into v_request
 from public.vdc_officer_termination_requests
 where id=p_request_id
 for update;
 if not found then raise exception 'Termination request not found.'; end if;
 if v_request.status <> 'pending' then
   raise exception 'This termination request has already been decided.';
 end if;

 select * into v_appointment
 from public.vdc_officer_appointments
 where id=v_request.appointment_id
 for update;
 if not found or v_appointment.status <> 'approved' then
   raise exception 'The officer appointment is no longer active.';
 end if;
 if not public.has_vdc_permission('approve_members',v_request.vdc_id) then
   raise exception 'You are not authorised to decide officer termination requests.';
 end if;

 select ua.id into v_candidate_user
 from public.user_accounts ua
 where ua.member_id=v_appointment.member_id
   and ua.account_status='active'
 limit 1;

 if v_request.requested_by=auth.uid() then
   raise exception 'The person who submitted the request cannot decide it.';
 end if;
 if v_candidate_user=auth.uid() then
   raise exception 'The appointed officer cannot decide their own termination.';
 end if;

 update public.vdc_officer_termination_requests
 set status=p_decision,
     decided_by=auth.uid(),
     decided_at=now(),
     decision_reason=nullif(btrim(coalesce(p_decision_reason,'')),'')
 where id=v_request.id and status='pending';

 if p_decision='approved' then
   update public.vdc_officer_appointments
   set status='ended',updated_at=now()
   where id=v_appointment.id and status='approved';

   if v_appointment.role_id is not null then
     update public.member_role_assignments mra
     set is_active=false
     where mra.member_id=v_appointment.member_id
       and mra.vdc_id=v_appointment.vdc_id
       and mra.role_id=v_appointment.role_id
       and mra.is_active=true
       and position(('Approved appointment: ' || v_appointment.id::text) in coalesce(mra.notes,'')) > 0;
   end if;
 end if;

 return p_decision;
end;
$function$;

revoke all on function public.request_officer_appointment_termination(uuid,text,text) from public,anon;
revoke all on function public.decide_officer_appointment_termination(uuid,text,text) from public,anon;
grant execute on function public.request_officer_appointment_termination(uuid,text,text) to authenticated;
grant execute on function public.decide_officer_appointment_termination(uuid,text,text) to authenticated;

````

## 20261215083032 — 20261215151000_reject_null_officer_termination_inputs

Source: hosted preview project migration ledger. Stored statement payload; character count: 5033.

````sql

create or replace function public.request_officer_appointment_termination(
 p_appointment_id uuid,p_request_type text,p_reason text
)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_appointment public.vdc_officer_appointments%rowtype;
 v_request_id uuid;
 v_is_candidate boolean;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_request_type is null or p_request_type not in ('resignation','removal') then
   raise exception 'Invalid termination request type.';
 end if;
 if length(btrim(coalesce(p_reason,''))) < 10 then
   raise exception 'Please provide a meaningful written reason of at least 10 characters.';
 end if;
 select * into v_appointment from public.vdc_officer_appointments where id=p_appointment_id for update;
 if not found then raise exception 'Officer appointment not found.'; end if;
 if v_appointment.record_scope <> 'official' then raise exception 'Only official officer appointments can use this termination workflow.'; end if;
 if v_appointment.status <> 'approved' then raise exception 'Only an active approved appointment can be ended.'; end if;
 select exists(select 1 from public.user_accounts ua where ua.id=auth.uid() and ua.member_id=v_appointment.member_id and ua.account_status='active') into v_is_candidate;
 if p_request_type='resignation' then
   if not v_is_candidate then raise exception 'A resignation request must be submitted by the appointed officer.'; end if;
 else
   if v_is_candidate then raise exception 'The appointed officer cannot submit a removal request against their own appointment.'; end if;
   if not public.has_vdc_permission('manage_members',v_appointment.vdc_id) then raise exception 'You are not authorised to request an officer removal.'; end if;
 end if;
 if exists(select 1 from public.vdc_officer_termination_requests tr where tr.appointment_id=v_appointment.id and tr.status='pending') then
   raise exception 'A termination request is already awaiting a decision.';
 end if;
 insert into public.vdc_officer_termination_requests(vdc_id,appointment_id,request_type,reason,original_appointment_end_date,requested_by)
 values(v_appointment.vdc_id,v_appointment.id,p_request_type,btrim(p_reason),v_appointment.end_date,auth.uid())
 returning id into v_request_id;
 return v_request_id;
end;
$function$;

create or replace function public.decide_officer_appointment_termination(
 p_request_id uuid,p_decision text,p_decision_reason text default null
)
returns text language plpgsql security definer set search_path=''
as $function$
declare
 v_request public.vdc_officer_termination_requests%rowtype;
 v_appointment public.vdc_officer_appointments%rowtype;
 v_candidate_user uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_decision is null or p_decision not in ('approved','rejected') then raise exception 'Invalid termination decision.'; end if;
 if p_decision='rejected' and length(btrim(coalesce(p_decision_reason,''))) < 10 then
   raise exception 'A written reason of at least 10 characters is required for rejection.';
 end if;
 select * into v_request from public.vdc_officer_termination_requests where id=p_request_id for update;
 if not found then raise exception 'Termination request not found.'; end if;
 if v_request.status <> 'pending' then raise exception 'This termination request has already been decided.'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=v_request.appointment_id for update;
 if not found or v_appointment.status <> 'approved' then raise exception 'The officer appointment is no longer active.'; end if;
 if not public.has_vdc_permission('approve_members',v_request.vdc_id) then raise exception 'You are not authorised to decide officer termination requests.'; end if;
 select ua.id into v_candidate_user from public.user_accounts ua where ua.member_id=v_appointment.member_id and ua.account_status='active' limit 1;
 if v_request.requested_by=auth.uid() then raise exception 'The person who submitted the request cannot decide it.'; end if;
 if v_candidate_user=auth.uid() then raise exception 'The appointed officer cannot decide their own termination.'; end if;
 update public.vdc_officer_termination_requests set status=p_decision,decided_by=auth.uid(),decided_at=now(),decision_reason=nullif(btrim(coalesce(p_decision_reason,'')),'') where id=v_request.id and status='pending';
 if p_decision='approved' then
   update public.vdc_officer_appointments set status='ended',updated_at=now() where id=v_appointment.id and status='approved';
   if v_appointment.role_id is not null then
     update public.member_role_assignments mra set is_active=false
     where mra.member_id=v_appointment.member_id and mra.vdc_id=v_appointment.vdc_id
       and mra.role_id=v_appointment.role_id and mra.is_active=true
       and position(('Approved appointment: ' || v_appointment.id::text) in coalesce(mra.notes,'')) > 0;
   end if;
 end if;
 return p_decision;
end;
$function$;

````

## 20261215083206 — 20261215152000_allow_termination_reviewers_to_read_requests

Source: hosted preview project migration ledger. Stored statement payload; character count: 388.

````sql

drop policy if exists vdc_officer_termination_requests_select on public.vdc_officer_termination_requests;
create policy vdc_officer_termination_requests_select
on public.vdc_officer_termination_requests
for select to authenticated
using (
 requested_by = (select auth.uid())
 or public.has_vdc_permission('view_members',vdc_id)
 or public.has_vdc_permission('approve_members',vdc_id)
);

````

## 20261215083437 — 20261215153000_link_officer_appointments_to_role_assignments

Source: hosted preview project migration ledger. Stored statement payload; character count: 7944.

````sql

alter table public.vdc_officer_appointments add column if not exists role_assignment_id uuid;
do $$ begin
 if not exists(select 1 from pg_constraint where conrelid='public.vdc_officer_appointments'::regclass and conname='vdc_officer_appointments_role_assignment_id_fkey') then
  alter table public.vdc_officer_appointments add constraint vdc_officer_appointments_role_assignment_id_fkey foreign key(role_assignment_id) references public.member_role_assignments(id) on delete restrict;
 end if;
end $$;
create unique index if not exists vdc_officer_appointments_role_assignment_id_uidx on public.vdc_officer_appointments(role_assignment_id) where role_assignment_id is not null;
with matches as (
 select a.id appointment_id,(array_agg(mra.id))[1] role_assignment_id,count(*) match_count
 from public.vdc_officer_appointments a join public.member_role_assignments mra
 on mra.member_id=a.member_id and mra.role_id=a.role_id and mra.vdc_id=a.vdc_id
 and position(('Approved appointment: '||a.id::text) in coalesce(mra.notes,''))>0
 where a.record_scope='official' and a.status='approved' and a.role_id is not null and a.role_assignment_id is null
 group by a.id having count(*)=1
)
update public.vdc_officer_appointments a set role_assignment_id=m.role_assignment_id from matches m where a.id=m.appointment_id;

create or replace function public.record_officer_appointment_decision(p_appointment_id uuid,p_decision text,p_comments text default null)
returns text language plpgsql security definer set search_path=''
as $function$
declare v_appointment public.vdc_officer_appointments%rowtype; v_role_assignment_id uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_decision is null or p_decision not in ('approved','rejected') then raise exception 'Invalid appointment decision'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=p_appointment_id for update;
 if not found then raise exception 'Appointment request not found'; end if;
 if not public.has_vdc_permission('approve_members',v_appointment.vdc_id) then raise exception 'You are not authorised to approve officer appointments'; end if;
 if v_appointment.status<>'pending' then raise exception 'This appointment is no longer pending'; end if;
 if v_appointment.appointed_by=auth.uid() then raise exception 'You cannot approve your own appointment request'; end if;
 if exists(select 1 from public.user_accounts ua where ua.member_id=v_appointment.member_id and ua.id=auth.uid()) then raise exception 'The appointed candidate cannot approve their own appointment'; end if;
 if p_decision='approved' then
  if not exists(select 1 from public.members m where m.id=v_appointment.member_id and m.vdc_id=v_appointment.vdc_id and m.status='approved') then raise exception 'The candidate is no longer an approved member of this VDC'; end if;
  if v_appointment.role_id is not null and not exists(select 1 from public.roles r where r.id=v_appointment.role_id and r.is_active=true and r.role_code<>'system_admin') then raise exception 'The selected application role is no longer eligible for appointment'; end if;
  if v_appointment.custom_position_id is not null and not exists(select 1 from public.vdc_custom_positions cp where cp.id=v_appointment.custom_position_id and cp.vdc_id=v_appointment.vdc_id and cp.is_active=true) then raise exception 'The selected custom position is no longer active in this VDC'; end if;
 end if;
 if p_decision='rejected' and length(btrim(coalesce(p_comments,'')))=0 then raise exception 'A written rejection reason is required'; end if;
 update public.vdc_officer_appointments set status=p_decision,approved_by=auth.uid(),approved_at=now(),approval_notes=nullif(btrim(p_comments),''),updated_at=now() where id=p_appointment_id;
 if p_decision='approved' and v_appointment.role_id is not null and v_appointment.record_scope='official' then
  insert into public.member_role_assignments(member_id,role_id,vdc_id,start_date,end_date,is_active,notes)
  values(v_appointment.member_id,v_appointment.role_id,v_appointment.vdc_id,v_appointment.start_date,v_appointment.end_date,true,
   concat_ws(E'\\n',nullif(v_appointment.notes,''),'Approved appointment: '||v_appointment.id::text))
  returning id into v_role_assignment_id;
  update public.vdc_officer_appointments set role_assignment_id=v_role_assignment_id,updated_at=now() where id=v_appointment.id;
 end if;
 return p_decision;
end;
$function$;

create or replace function public.decide_officer_appointment_termination(p_request_id uuid,p_decision text,p_decision_reason text default null)
returns text language plpgsql security definer set search_path=''
as $function$
declare v_request public.vdc_officer_termination_requests%rowtype; v_appointment public.vdc_officer_appointments%rowtype; v_candidate_user uuid; v_updated_rows integer;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_decision is null or p_decision not in ('approved','rejected') then raise exception 'Invalid termination decision.'; end if;
 if p_decision='rejected' and length(btrim(coalesce(p_decision_reason,'')))<10 then raise exception 'A written reason of at least 10 characters is required for rejection.'; end if;
 select * into v_request from public.vdc_officer_termination_requests where id=p_request_id for update;
 if not found then raise exception 'Termination request not found.'; end if;
 if v_request.status<>'pending' then raise exception 'This termination request has already been decided.'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=v_request.appointment_id for update;
 if not found or v_appointment.status<>'approved' then raise exception 'The officer appointment is no longer active.'; end if;
 if not public.has_vdc_permission('approve_members',v_request.vdc_id) then raise exception 'You are not authorised to decide officer termination requests.'; end if;
 select ua.id into v_candidate_user from public.user_accounts ua where ua.member_id=v_appointment.member_id and ua.account_status='active' limit 1;
 if v_request.requested_by=auth.uid() then raise exception 'The person who submitted the request cannot decide it.'; end if;
 if v_candidate_user=auth.uid() then raise exception 'The appointed officer cannot decide their own termination.'; end if;
 if p_decision='approved' then
  if v_appointment.role_id is not null then
   if v_appointment.role_assignment_id is null then raise exception 'The linked role assignment is missing. An administrator must reconcile the appointment before it can be ended.'; end if;
   update public.member_role_assignments set is_active=false,end_date=least(coalesce(end_date,current_date),current_date)
   where id=v_appointment.role_assignment_id and member_id=v_appointment.member_id and role_id=v_appointment.role_id and vdc_id=v_appointment.vdc_id;
   get diagnostics v_updated_rows=row_count;
   if v_updated_rows<>1 then raise exception 'The linked role assignment could not be safely deactivated. No termination was recorded.'; end if;
  end if;
  update public.vdc_officer_appointments set status='ended',end_date=least(coalesce(end_date,current_date),current_date),updated_at=now() where id=v_appointment.id and status='approved';
 end if;
 update public.vdc_officer_termination_requests set status=p_decision,decided_by=auth.uid(),decided_at=now(),decision_reason=nullif(btrim(coalesce(p_decision_reason,'')),'') where id=v_request.id and status='pending';
 return p_decision;
end;
$function$;

revoke all on function public.record_officer_appointment_decision(uuid,text,text) from public,anon;
grant execute on function public.record_officer_appointment_decision(uuid,text,text) to authenticated;
revoke all on function public.decide_officer_appointment_termination(uuid,text,text) from public,anon;
grant execute on function public.decide_officer_appointment_termination(uuid,text,text) to authenticated;

````

## 20261215083456 — 20261215154000_harden_termination_candidate_identity_check

Source: hosted preview project migration ledger. Stored statement payload; character count: 3241.

````sql

create or replace function public.decide_officer_appointment_termination(
 p_request_id uuid,p_decision text,p_decision_reason text default null
)
returns text language plpgsql security definer set search_path=''
as $function$
declare
 v_request public.vdc_officer_termination_requests%rowtype;
 v_appointment public.vdc_officer_appointments%rowtype;
 v_updated_rows integer;
begin
 if auth.uid() is null then raise exception 'Authentication required.'; end if;
 if p_decision is null or p_decision not in ('approved','rejected') then raise exception 'Invalid termination decision.'; end if;
 if p_decision='rejected' and length(btrim(coalesce(p_decision_reason,'')))<10 then
  raise exception 'A written reason of at least 10 characters is required for rejection.';
 end if;
 select * into v_request from public.vdc_officer_termination_requests where id=p_request_id for update;
 if not found then raise exception 'Termination request not found.'; end if;
 if v_request.status<>'pending' then raise exception 'This termination request has already been decided.'; end if;
 select * into v_appointment from public.vdc_officer_appointments where id=v_request.appointment_id for update;
 if not found or v_appointment.status<>'approved' then raise exception 'The officer appointment is no longer active.'; end if;
 if not public.has_vdc_permission('approve_members',v_request.vdc_id) then raise exception 'You are not authorised to decide officer termination requests.'; end if;
 if v_request.requested_by=auth.uid() then raise exception 'The person who submitted the request cannot decide it.'; end if;
 if exists(select 1 from public.user_accounts ua where ua.member_id=v_appointment.member_id and ua.id=auth.uid() and ua.account_status='active') then
  raise exception 'The appointed officer cannot decide their own termination.';
 end if;
 if p_decision='approved' then
  if v_appointment.role_id is not null then
   if v_appointment.role_assignment_id is null then raise exception 'The linked role assignment is missing. An administrator must reconcile the appointment before it can be ended.'; end if;
   update public.member_role_assignments set is_active=false,end_date=least(coalesce(end_date,current_date),current_date)
   where id=v_appointment.role_assignment_id and member_id=v_appointment.member_id and role_id=v_appointment.role_id and vdc_id=v_appointment.vdc_id;
   get diagnostics v_updated_rows=row_count;
   if v_updated_rows<>1 then raise exception 'The linked role assignment could not be safely deactivated. No termination was recorded.'; end if;
  end if;
  update public.vdc_officer_appointments set status='ended',end_date=least(coalesce(end_date,current_date),current_date),updated_at=now()
  where id=v_appointment.id and status='approved';
 end if;
 update public.vdc_officer_termination_requests set status=p_decision,decided_by=auth.uid(),decided_at=now(),decision_reason=nullif(btrim(coalesce(p_decision_reason,'')),'')
 where id=v_request.id and status='pending';
 return p_decision;
end;
$function$;
revoke all on function public.decide_officer_appointment_termination(uuid,text,text) from public,anon;
grant execute on function public.decide_officer_appointment_termination(uuid,text,text) to authenticated;

````

## 20261215092236 — revoke_direct_member_status_writes

Source: hosted preview project migration ledger. Stored statement payload; character count: 1407.

````sql
-- Prevent authenticated member managers from bypassing the separate
-- Secretary General and Chairperson membership-application decision workflow.
-- Profile editing remains available; membership status and decision-reason fields
-- are maintained only by trusted database workflows or service administration.

BEGIN;

REVOKE UPDATE (status, rejection_reason, status_reason, updated_at)
ON TABLE public.members
FROM authenticated;

DO $verify$
BEGIN
  IF has_column_privilege('authenticated', 'public.members', 'status', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'rejection_reason', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'status_reason', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'updated_at', 'UPDATE') THEN
    RAISE EXCEPTION 'Authenticated users retain direct update access to protected membership decision fields';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.members', 'full_name', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'phone', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'email', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'photo_path', 'UPDATE') THEN
    RAISE EXCEPTION 'Expected member profile editing privileges were not retained';
  END IF;
END
$verify$;

COMMIT;
````

## 20261215200339 — research_device_enrolment_collect_permission

Source: hosted preview project migration ledger. Stored statement payload; character count: 959.

````sql
BEGIN;

INSERT INTO public.permissions (permission_code, permission_name, description)
VALUES (
  'collect_research',
  'Collect Research Responses',
  'Allows an approved VDC member to submit Research responses only while an approved study and instrument, active enumerator assignment, valid fieldwork authorization, participant consent and approved device are all in force. This permission alone never authorizes collection.'
)
ON CONFLICT (permission_code) DO NOTHING;

DO $$
DECLARE
  permission_uuid uuid;
BEGIN
  SELECT id INTO permission_uuid
  FROM public.permissions
  WHERE permission_code = 'collect_research';

  IF permission_uuid IS NULL THEN
    RAISE EXCEPTION 'RESEARCH_COLLECTION_PERMISSION_CATALOG_ENTRY_MISSING';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.role_permissions
    WHERE permission_id = permission_uuid
  ) THEN
    RAISE EXCEPTION 'RESEARCH_COLLECTION_PERMISSION_MUST_REMAIN_UNASSIGNED';
  END IF;
END;
$$;

COMMIT;
````


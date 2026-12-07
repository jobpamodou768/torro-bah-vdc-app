-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203160539
-- Ledger name: member_governance_document_access
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Approved members may read general governance documents only.
-- Operational, financial and individual disciplinary records remain role-restricted.

insert into public.permissions (permission_code, permission_name, description)
values (
  'view_member_governance_documents',
  'View Member Governance Documents',
  'Read approved general governance documents as an approved VDC member; no upload or modification rights.'
)
on conflict (permission_code) do update
set permission_name = excluded.permission_name,
    description = excluded.description;

create or replace function public.is_approved_vdc_member(target_vdc_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.user_id = ua.id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.status = 'approved'
      and m.vdc_id = target_vdc_id
  );
$function$;

revoke all on function public.is_approved_vdc_member(uuid) from public;
grant execute on function public.is_approved_vdc_member(uuid) to authenticated;

create or replace function public.get_my_vdc_permissions(target_vdc_id uuid)
returns table(permission_code text)
language sql
stable
security definer
set search_path = ''
as $function$
  select distinct p.permission_code
  from public.user_accounts ua
  join public.members m on m.id = ua.member_id
  join public.member_role_assignments a on a.member_id = m.id
  join public.roles r on r.id = a.role_id
  join public.role_permissions rp on rp.role_id = r.id
  join public.permissions p on p.id = rp.permission_id
  where ua.id = (select auth.uid())
    and ua.account_status = 'active'
    and m.user_id = ua.id
    and m.status = 'approved'
    and m.vdc_id = target_vdc_id
    and a.vdc_id = target_vdc_id
    and a.is_active = true
    and a.start_date <= current_date
    and (a.end_date is null or a.end_date >= current_date)
    and r.is_active = true

  union

  select 'view_member_governance_documents'::text
  from public.user_accounts ua
  join public.members m on m.user_id = ua.id
  where ua.id = (select auth.uid())
    and ua.account_status = 'active'
    and m.status = 'approved'
    and m.vdc_id = target_vdc_id;
$function$;

alter table public.vdc_documents
  drop constraint if exists vdc_documents_category_check;

alter table public.vdc_documents
  add constraint vdc_documents_category_check
  check (document_category = any (array[
    'invoice','quotation','payment_voucher','receipt','delivery_note',
    'completion_certificate','bank_deposit_slip','withdrawal_evidence',
    'transfer_confirmation','approval_evidence','construction_document',
    'code_of_conduct','other','constitution','governance_policy',
    'meeting_minutes','meeting_attendance','resolution',
    'correspondence_incoming','correspondence_outgoing','project_proposal',
    'project_agreement','project_report','project_supporting',
    'procurement_document','asset_record','stakeholder_document',
    'general_record','disciplinary_procedure'
  ]::text[]));

drop policy if exists vdc_documents_select on public.vdc_documents;
create policy vdc_documents_select
on public.vdc_documents
for select
to authenticated
using (
  has_vdc_financial_permission(vdc_id, 'view_documents')
  or has_vdc_financial_permission(vdc_id, 'manage_documents')
  or (
    document_category = any (array[
      'constitution','code_of_conduct','governance_policy',
      'resolution','disciplinary_procedure'
    ]::text[])
    and public.is_approved_vdc_member(vdc_id)
  )
  or (
    document_category = any (array[
      'invoice','quotation','payment_voucher','receipt','delivery_note',
      'completion_certificate','bank_deposit_slip','withdrawal_evidence',
      'transfer_confirmation','approval_evidence'
    ]::text[])
    and (
      has_vdc_financial_permission(vdc_id, 'manage_finances')
      or has_vdc_financial_permission(vdc_id, 'approve_payments')
      or has_vdc_financial_permission(vdc_id, 'reject_payments')
      or has_vdc_financial_permission(vdc_id, 'audit_records')
      or (
        has_vdc_financial_permission(vdc_id, 'verify_payments')
        and payment_request_id is not null
      )
      or (
        uploaded_by = auth.uid()
        and has_vdc_financial_permission(vdc_id, 'create_payment_requests')
      )
    )
  )
);

drop policy if exists vdc_documents_storage_select on storage.objects;
create policy vdc_documents_storage_select
on storage.objects
for select
to authenticated
using (
  bucket_id = 'vdc-documents'
  and exists (
    select 1
    from public.vdc_documents d
    where d.storage_path = objects.name
      and d.vdc_id::text = (storage.foldername(objects.name))[1]
      and (
        has_vdc_financial_permission(d.vdc_id, 'view_documents')
        or has_vdc_financial_permission(d.vdc_id, 'manage_documents')
        or (
          d.document_category = any (array[
            'constitution','code_of_conduct','governance_policy',
            'resolution','disciplinary_procedure'
          ]::text[])
          and public.is_approved_vdc_member(d.vdc_id)
        )
        or (
          d.document_category = any (array[
            'invoice','quotation','payment_voucher','receipt','delivery_note',
            'completion_certificate','bank_deposit_slip','withdrawal_evidence',
            'transfer_confirmation','approval_evidence'
          ]::text[])
          and (
            has_vdc_financial_permission(d.vdc_id, 'manage_finances')
            or has_vdc_financial_permission(d.vdc_id, 'approve_payments')
            or has_vdc_financial_permission(d.vdc_id, 'reject_payments')
            or has_vdc_financial_permission(d.vdc_id, 'audit_records')
            or (
              has_vdc_financial_permission(d.vdc_id, 'verify_payments')
              and d.payment_request_id is not null
            )
            or (
              d.uploaded_by = auth.uid()
              and has_vdc_financial_permission(d.vdc_id, 'create_payment_requests')
            )
          )
        )
      )
  )
);


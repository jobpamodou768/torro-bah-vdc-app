-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203154854
-- Ledger name: document_view_only_chairperson
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Separate document viewing from document management.
insert into public.permissions (permission_code, permission_name, description)
values ('view_documents', 'View Documents', 'View and retrieve registered VDC documents without uploading or changing records.')
on conflict (permission_code) do update
set permission_name = excluded.permission_name,
    description = excluded.description;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code = 'view_documents'
where r.role_code = 'chairperson'
on conflict do nothing;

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


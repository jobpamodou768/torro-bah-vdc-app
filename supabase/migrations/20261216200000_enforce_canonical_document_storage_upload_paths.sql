-- PR-branch-only hardening: enforce the same canonical path shape at upload time
-- that the vdc_documents metadata constraint enforces at registration time.

drop policy if exists vdc_documents_storage_insert on storage.objects;
create policy vdc_documents_storage_insert
on storage.objects
for insert to authenticated
with check (
  bucket_id = 'vdc-documents'
  and array_length(storage.foldername(name), 1) = 3
  and (storage.foldername(name))[1] <> ''
  and (storage.foldername(name))[2] = any (array[
    'invoice','quotation','payment_voucher','receipt','delivery_note',
    'completion_certificate','bank_deposit_slip','withdrawal_evidence',
    'transfer_confirmation','approval_evidence','construction_document',
    'code_of_conduct','other','constitution','governance_policy',
    'meeting_minutes','meeting_attendance','resolution',
    'correspondence_incoming','correspondence_outgoing','project_proposal',
    'project_agreement','project_report','project_supporting',
    'procurement_document','asset_record','stakeholder_document',
    'general_record','disciplinary_procedure'
  ])
  and (storage.foldername(name))[3] = auth.uid()::text
  and split_part(name, '/', 4) not in ('', '.', '..')
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}
      (storage.foldername(name))[2] = any (array[
        'invoice','quotation','payment_voucher','receipt','delivery_note',
        'completion_certificate','bank_deposit_slip','withdrawal_evidence',
        'transfer_confirmation','approval_evidence'
      ])
      and (
        has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_finances')
        or has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'create_payment_requests')
      )
      )
    )
    else false
  end
);

drop policy if exists vdc_documents_storage_delete_unregistered on storage.objects;
create policy vdc_documents_storage_delete_unregistered
on storage.objects
for delete to authenticated
using (
  bucket_id = 'vdc-documents'
  and array_length(storage.foldername(name), 1) = 3
  and (storage.foldername(name))[1] <> ''
  and (storage.foldername(name))[2] = any (array[
    'invoice','quotation','payment_voucher','receipt','delivery_note',
    'completion_certificate','bank_deposit_slip','withdrawal_evidence',
    'transfer_confirmation','approval_evidence','construction_document',
    'code_of_conduct','other','constitution','governance_policy',
    'meeting_minutes','meeting_attendance','resolution',
    'correspondence_incoming','correspondence_outgoing','project_proposal',
    'project_agreement','project_report','project_supporting',
    'procurement_document','asset_record','stakeholder_document',
    'general_record','disciplinary_procedure'
  ])
  and (storage.foldername(name))[3] = auth.uid()::text
  and split_part(name, '/', 4) not in ('', '.', '..')
  and case
    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}
    select 1 from public.vdc_documents d where d.storage_path = objects.name
  )
);

    then (
      has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_documents')
      or (
      (storage.foldername(name))[2] = any (array[
        'invoice','quotation','payment_voucher','receipt','delivery_note',
        'completion_certificate','bank_deposit_slip','withdrawal_evidence',
        'transfer_confirmation','approval_evidence'
      ])
      and (
        has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_finances')
        or has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'create_payment_requests')
      )
    )
  )
);

drop policy if exists vdc_documents_storage_delete_unregistered on storage.objects;
create policy vdc_documents_storage_delete_unregistered
on storage.objects
for delete to authenticated
using (
  bucket_id = 'vdc-documents'
  and array_length(storage.foldername(name), 1) = 3
  and (storage.foldername(name))[1] <> ''
  and (storage.foldername(name))[2] = any (array[
    'invoice','quotation','payment_voucher','receipt','delivery_note',
    'completion_certificate','bank_deposit_slip','withdrawal_evidence',
    'transfer_confirmation','approval_evidence','construction_document',
    'code_of_conduct','other','constitution','governance_policy',
    'meeting_minutes','meeting_attendance','resolution',
    'correspondence_incoming','correspondence_outgoing','project_proposal',
    'project_agreement','project_report','project_supporting',
    'procurement_document','asset_record','stakeholder_document',
    'general_record','disciplinary_procedure'
  ])
  and (storage.foldername(name))[3] = auth.uid()::text
  and split_part(name, '/', 4) not in ('', '.', '..')
  and has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_documents')
  and not exists (
    select 1 from public.vdc_documents d where d.storage_path = objects.name
  )
);

    then has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_documents')
    else false
  end
  and not exists (
    select 1 from public.vdc_documents d where d.storage_path = objects.name
  )
);

    then (
      has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_documents')
      or (
      (storage.foldername(name))[2] = any (array[
        'invoice','quotation','payment_voucher','receipt','delivery_note',
        'completion_certificate','bank_deposit_slip','withdrawal_evidence',
        'transfer_confirmation','approval_evidence'
      ])
      and (
        has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_finances')
        or has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'create_payment_requests')
      )
    )
  )
);

drop policy if exists vdc_documents_storage_delete_unregistered on storage.objects;
create policy vdc_documents_storage_delete_unregistered
on storage.objects
for delete to authenticated
using (
  bucket_id = 'vdc-documents'
  and array_length(storage.foldername(name), 1) = 3
  and (storage.foldername(name))[1] <> ''
  and (storage.foldername(name))[2] = any (array[
    'invoice','quotation','payment_voucher','receipt','delivery_note',
    'completion_certificate','bank_deposit_slip','withdrawal_evidence',
    'transfer_confirmation','approval_evidence','construction_document',
    'code_of_conduct','other','constitution','governance_policy',
    'meeting_minutes','meeting_attendance','resolution',
    'correspondence_incoming','correspondence_outgoing','project_proposal',
    'project_agreement','project_report','project_supporting',
    'procurement_document','asset_record','stakeholder_document',
    'general_record','disciplinary_procedure'
  ])
  and (storage.foldername(name))[3] = auth.uid()::text
  and split_part(name, '/', 4) not in ('', '.', '..')
  and has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_documents')
  and not exists (
    select 1 from public.vdc_documents d where d.storage_path = objects.name
  )
);

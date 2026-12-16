-- Permit trusted Edge Function document ingestion while retaining the
-- uploader identity in metadata and the canonical VDC/category/uploader path.
-- Supabase Storage does not assign owner_id to service-key uploads; the
-- authenticated caller is independently verified by the Edge Function and
-- supplied as uploaded_by. Never accept ownerless objects from client roles.

create or replace function public.validate_vdc_document_links()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
    path_parts text[];
begin
    path_parts := string_to_array(new.storage_path, '/');

    if array_length(path_parts, 1) <> 4
       or path_parts[1] <> new.vdc_id::text
       or path_parts[2] <> new.document_category
       or path_parts[3] <> new.uploaded_by::text
       or path_parts[4] = '' then
        raise exception 'Document storage path must match its VDC, category, uploader, and file';
    end if;

    if not exists (
        select 1
        from storage.objects o
        where o.bucket_id = 'vdc-documents'
          and o.name = new.storage_path
          and (
              o.owner_id = new.uploaded_by::text
              or (o.owner_id is null and auth.role() = 'service_role')
          )
    ) then
        raise exception 'Document storage object must exist and match the authenticated uploader or trusted ingestion service';
    end if;

    if new.payment_request_id is not null
       and not exists (
           select 1
           from public.financial_payment_requests p
           where p.id = new.payment_request_id
             and p.vdc_id = new.vdc_id
       ) then
        raise exception 'Payment request must belong to the same VDC';
    end if;

    if new.financial_transaction_id is not null
       and not exists (
           select 1
           from public.financial_transactions t
           where t.id = new.financial_transaction_id
             and t.vdc_id = new.vdc_id
       ) then
        raise exception 'Financial transaction must belong to the same VDC';
    end if;

    return new;
end;
$function$;

revoke all on function public.validate_vdc_document_links() from public, anon, authenticated;
grant execute on function public.validate_vdc_document_links() to service_role;

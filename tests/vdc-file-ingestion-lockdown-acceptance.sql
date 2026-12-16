-- Run after the VDC file-ingestion lockdown migrations on a disposable/approved DB.
do $acceptance$
declare
  trigger_definition text;
begin
  if has_table_privilege('authenticated', 'public.vdc_documents', 'INSERT') then
    raise exception 'authenticated still has direct vdc_documents INSERT';
  end if;
  if has_table_privilege('anon', 'public.vdc_documents', 'INSERT') then
    raise exception 'anon still has direct vdc_documents INSERT';
  end if;
  if not has_table_privilege('service_role', 'public.vdc_documents', 'INSERT') then
    raise exception 'service_role cannot register validated document metadata';
  end if;


  if has_table_privilege('authenticated', 'public.vdc_file_cleanup_queue', 'SELECT')
     or has_table_privilege('authenticated', 'public.vdc_file_cleanup_queue', 'INSERT')
     or has_table_privilege('anon', 'public.vdc_file_cleanup_queue', 'SELECT')
     or has_table_privilege('anon', 'public.vdc_file_cleanup_queue', 'INSERT') then
    raise exception 'untrusted roles can access the private file cleanup queue';
  end if;
  if not has_table_privilege('service_role', 'public.vdc_file_cleanup_queue', 'INSERT') then
    raise exception 'service_role cannot record failed file cleanup';
  end if;

  if exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname in (
        'vdc_member_photos_upload',
        'vdc_member_photos_update',
        'vdc_member_photos_delete',
        'vdc_documents_storage_insert',
        'vdc_documents_storage_delete_unregistered'
      )
  ) then
    raise exception 'a legacy direct-write Storage policy remains enabled';
  end if;

  trigger_definition := pg_get_functiondef('public.validate_vdc_document_links()'::regprocedure);
  if position('auth.role() = ''service_role''' in trigger_definition) = 0 then
    raise exception 'document-link trigger does not recognise trusted service-role ingestion';
  end if;
end;
$acceptance$;

do $test$
declare
  v_oid regprocedure := 'private.member_photo_object_allowed(uuid,uuid,text,text,boolean)'::regprocedure;
  v_security_definer boolean;
  v_config text[];
begin
  select p.prosecdef,p.proconfig into v_security_definer,v_config
  from pg_proc p where p.oid=v_oid;
  if not coalesce(v_security_definer,false) then
    raise exception 'FAIL: member photo helper must be SECURITY DEFINER';
  end if;
  if not coalesce(v_config @> array['search_path=""'],false) then
    raise exception 'FAIL: member photo helper must pin an empty search_path';
  end if;
  if has_function_privilege('anon',v_oid,'EXECUTE') then
    raise exception 'FAIL: anon must not execute member photo helper';
  end if;
  if not has_function_privilege('authenticated',v_oid,'EXECUTE') then
    raise exception 'FAIL: authenticated must execute member photo helper for RLS checks';
  end if;
end
$test$;

do $test$
begin
 begin
  insert into public.vdc_documents(id,vdc_id,document_category,storage_path,uploaded_by)
  values('50000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','receipt',
  '30000000-0000-0000-0000-000000000001/general_record/10000000-0000-0000-0000-000000000001/file.pdf',
  '10000000-0000-0000-0000-000000000001');
  raise exception 'FAIL: mismatched document category path was accepted';
 exception when check_violation then null;
 end;
end
$test$;
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000001',false);
select set_config('test.vdc_id','30000000-0000-0000-0000-000000000001',false);
select set_config('test.manage_members','true',false);
select set_config('test.view_members','true',false);
set role authenticated;
do $test$
declare n integer;
begin
 select count(*) into n from storage.objects where bucket_id='vdc-member-photos';
 if n<>1 then raise exception 'FAIL: only the linked same-VDC photo should be readable; got %',n; end if;
 -- A manager without view_members must still be able to upload a member photo.
 perform set_config('test.view_members','false',false);
 insert into storage.objects(bucket_id,name) values('vdc-member-photos','30000000-0000-0000-0000-000000000001/20000000-0000-0000-0000-000000000002/new.jpg');
 begin
  insert into storage.objects(bucket_id,name) values('vdc-member-photos','30000000-0000-0000-0000-000000000001/90000000-0000-0000-0000-000000000099/forged.jpg');
  raise exception 'FAIL: object for unknown member was accepted';
 exception when insufficient_privilege then null;
 end;
 begin
  insert into storage.objects(bucket_id,name) values('vdc-member-photos','30000000-0000-0000-0000-000000000002/20000000-0000-0000-0000-000000000003/forged.jpg');
  raise exception 'FAIL: cross-VDC object was accepted';
 exception when insufficient_privilege then null;
 end;
end
$test$;
reset role;
select 'PASS: document category path identity and member-photo record/VDC binding' as result;

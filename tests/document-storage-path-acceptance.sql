select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000001',false);
select set_config('test.vdc_id','30000000-0000-0000-0000-000000000001',false);
select set_config('test.manage_documents','true',false);
select set_config('test.manage_finances','false',false);
set role authenticated;

do $test$
begin
  -- Valid canonical path and allowed category.
  insert into storage.objects(bucket_id,name)
  values('vdc-documents','30000000-0000-0000-0000-000000000001/general_record/10000000-0000-0000-0000-000000000001/valid.pdf');

  -- Malformed VDC folder identifiers must be denied, not raise an invalid UUID cast.
  begin
    insert into storage.objects(bucket_id,name)
    values('vdc-documents','not-a-uuid/general_record/10000000-0000-0000-0000-000000000001/malformed.pdf');
    raise exception 'FAIL: malformed VDC folder was accepted';
  exception when insufficient_privilege then null;
  end;

  -- Wrong uploader identity must be rejected.
  begin
    insert into storage.objects(bucket_id,name)
    values('vdc-documents','30000000-0000-0000-0000-000000000001/general_record/90000000-0000-0000-0000-000000000099/forged.pdf');
    raise exception 'FAIL: mismatched uploader path was accepted';
  exception when insufficient_privilege then null;
  end;

  -- Unknown category must be rejected.
  begin
    insert into storage.objects(bucket_id,name)
    values('vdc-documents','30000000-0000-0000-0000-000000000001/private_unknown/10000000-0000-0000-0000-000000000001/forged.pdf');
    raise exception 'FAIL: unknown document category was accepted';
  exception when insufficient_privilege then null;
  end;

  -- A path with an extra segment must be rejected.
  begin
    insert into storage.objects(bucket_id,name)
    values('vdc-documents','30000000-0000-0000-0000-000000000001/general_record/10000000-0000-0000-0000-000000000001/subdir/forged.pdf');
    raise exception 'FAIL: non-canonical path was accepted';
  exception when insufficient_privilege then null;
  end;

  -- Finance permission can upload a financial evidence category.
  perform set_config('test.manage_documents','false',false);
  perform set_config('test.manage_finances','true',false);
  insert into storage.objects(bucket_id,name)
  values('vdc-documents','30000000-0000-0000-0000-000000000001/receipt/10000000-0000-0000-0000-000000000001/receipt.pdf');

  -- Finance-only permission must not upload a non-financial category.
  begin
    insert into storage.objects(bucket_id,name)
    values('vdc-documents','30000000-0000-0000-0000-000000000001/general_record/10000000-0000-0000-0000-000000000001/unauthorised.pdf');
    raise exception 'FAIL: finance-only permission uploaded a general document';
  exception when insufficient_privilege then null;
  end;
end
$test$;
reset role;
select 'PASS: canonical document storage upload path enforcement' as result;

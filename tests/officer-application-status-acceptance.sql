-- Active applicant: direct table SELECT is denied; status RPC returns only allowlisted fields.
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000001',false);
set role authenticated;
do $test$
declare n integer; cols text;
begin
 select count(*) into n from public.vdc_officer_position_applications;
 if n<>0 then raise exception 'FAIL: applicant can read base application row'; end if;
 select count(*) into n from public.get_my_vdc_officer_application_status();
 if n<>1 then raise exception 'FAIL: active applicant status RPC should return exactly one own application'; end if;
 select string_agg(column_name,',') into cols
 from information_schema.columns
 where table_schema='public' and table_name='get_my_vdc_officer_application_status';
 if cols ilike '%review_notes%' then raise exception 'FAIL: reviewer notes exposed by status RPC'; end if;
end;
$test$;
reset role;
update public.user_accounts set account_status='suspended'
where id='10000000-0000-0000-0000-000000000001';
set role authenticated;
do $test$
declare n integer;
begin
 select count(*) into n from public.vdc_officer_position_applications;
 if n<>0 then raise exception 'FAIL: suspended account can read base application row'; end if;
 select count(*) into n from public.get_my_vdc_officer_application_status();
 if n<>0 then raise exception 'FAIL: suspended account can read status RPC'; end if;
end;
$test$;
reset role;
select 'PASS: base row hidden; active applicant gets limited status; suspended account gets no status' as result;

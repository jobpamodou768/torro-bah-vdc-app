-- Run after the fixture and privacy migration in a disposable PostgreSQL database.
do $test$
declare
  v_names text[];
  v_definition text;
begin
  select p.proargnames[2:5], pg_get_functiondef(p.oid)
    into v_names, v_definition
    from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
   where n.nspname='public'
     and p.proname='verify_vdc_membership_card'
     and p.pronargs=1;

  if v_names is distinct from array['card_serial','vdc_name','verification_status','issued_at']::text[] then
    raise exception 'Unexpected public verification return fields: %', v_names;
  end if;
  if position('full_name' in v_definition) > 0
     or position('membership_id' in v_definition) > 0 then
    raise exception 'Public verification function references member identity fields';
  end if;
  if not has_function_privilege('anon','public.verify_vdc_membership_card(text)','EXECUTE') then
    raise exception 'Anonymous QR verification must remain executable';
  end if;
  if exists (
    select 1
      from pg_proc p
      cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
     where p.oid='public.verify_vdc_membership_card(text)'::regprocedure
       and a.grantee=0
       and a.privilege_type='EXECUTE'
  ) then
    raise exception 'PUBLIC must not receive blanket EXECUTE';
  end if;
  if not (select prosecdef and coalesce(proconfig, array[]::text[]) @> array['search_path=""']::text[]
            from pg_proc where oid='public.verify_vdc_membership_card(text)'::regprocedure) then
    raise exception 'SECURITY DEFINER or pinned empty search_path invariant failed';
  end if;
end
$test$;

set role anon;
do $test$
declare
  v_payload jsonb;
begin
  select to_jsonb(result_row)
    into v_payload
    from public.verify_vdc_membership_card('40000000-0000-0000-0000-000000000004') as result_row;
  if v_payload is null then
    raise exception 'Synthetic card token did not resolve';
  end if;
  if v_payload ? 'member_name' or v_payload ? 'membership_number' then
    raise exception 'Public payload contains a member identity field: %', v_payload;
  end if;
  if v_payload->>'card_serial' <> 'SYNTH-CARD-001'
     or v_payload->>'vdc_name' <> 'Synthetic VDC'
     or v_payload->>'verification_status' <> 'VALID'
     or v_payload->>'issued_at' is null then
    raise exception 'Public verification payload is incomplete or incorrect: %', v_payload;
  end if;
end
$test$;
reset role;

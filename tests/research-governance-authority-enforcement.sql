-- Acceptance checks for VDC-scoped administrative research authority.
begin;
set local role authenticated;
do $$
declare
  v_vdc uuid := '20000000-0000-4000-8000-000000000002';
  v_actor uuid := '10000000-0000-4000-8000-000000000001';
  v_denied boolean := false;
begin
  perform set_config('request.jwt.claim.sub',v_actor::text,true);
  begin
    perform public.research_governance_record_admin_decision(
      v_vdc,'LEGACY-ADMIN-001','Legacy route must be disabled',
      'This request must fail because it provides only free-text authority.',
      'A text reference alone is not proof of delegated authority.',
      'No scope is verified by the legacy entry point.',
      null,'[]'::jsonb,null,null
    );
  exception when insufficient_privilege then
    v_denied := true;
  end;
  if not v_denied then
    raise exception 'Legacy free-text-only administrative recording was not disabled';
  end if;
end $$;
reset role;

do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from information_schema.columns
  where table_schema='public' and table_name='research_governance_authorities'
    and column_name in ('vdc_id','granted_by','delegated_to','authority_reference',
      'authority_basis','decision_scope','starts_on','ends_on','status','approved_by','approved_at');
  if v_count <> 11 then raise exception 'VDC-scoped authority register schema is incomplete'; end if;

  if not has_function_privilege('authenticated',
    'public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date)',
    'EXECUTE') then
    raise exception 'Authenticated role cannot call the verified-authority RPC';
  end if;
  if has_function_privilege('anon',
    'public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date)',
    'EXECUTE') then
    raise exception 'Anonymous role must not execute verified-authority RPC';
  end if;
end $$;
rollback;

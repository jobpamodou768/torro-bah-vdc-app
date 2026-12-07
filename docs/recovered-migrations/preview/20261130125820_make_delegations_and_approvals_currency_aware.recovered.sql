-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130125820
-- Ledger name: make_delegations_and_approvals_currency_aware
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

begin;

do $$
declare
  v_oid regprocedure;
  v_def text;
  v_new text;
begin
  v_oid := 'public.can_use_financial_delegation(uuid,uuid,uuid,uuid)'::regprocedure;
  v_def := pg_get_functiondef(v_oid);
  v_new := regexp_replace(v_def,
    'AND[[:space:]]+d\.currency[[:space:]]*=[[:space:]]*''GMD''[[:space:]]+AND[[:space:]]+pr\.currency[[:space:]]*=[[:space:]]*''GMD''',
    'AND d.currency = pr.currency', 'gi');
  v_new := regexp_replace(v_new, 'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''',
    'AND l.currency = d.currency', 'gi');
  if v_new = v_def or position('GMD' in v_new) > 0 then
    raise exception 'Unexpected currency replacement result for can_use_financial_delegation.';
  end if;
  execute v_new;

  v_oid := 'public.can_use_financial_delegation_for_action(uuid,uuid,uuid,uuid,text)'::regprocedure;
  v_def := pg_get_functiondef(v_oid);
  v_new := regexp_replace(v_def,
    'AND[[:space:]]+d\.currency[[:space:]]*=[[:space:]]*''GMD''[[:space:]]+AND[[:space:]]+pr\.currency[[:space:]]*=[[:space:]]*''GMD''',
    'AND d.currency = pr.currency', 'gi');
  v_new := regexp_replace(v_new, 'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''',
    'AND l.currency = d.currency', 'gi');
  if v_new = v_def or position('GMD' in v_new) > 0 then
    raise exception 'Unexpected currency replacement result for can_use_financial_delegation_for_action.';
  end if;
  execute v_new;

  v_oid := 'public.can_use_financial_transaction_delegation(uuid,uuid,uuid,uuid,text)'::regprocedure;
  v_def := pg_get_functiondef(v_oid);
  v_new := regexp_replace(v_def, 'AND[[:space:]]+t\.currency[[:space:]]*=[[:space:]]*''GMD''', '', 'gi');
  v_new := regexp_replace(v_new, 'AND[[:space:]]+d\.currency[[:space:]]*=[[:space:]]*''GMD''',
    'AND d.currency = t.currency', 'gi');
  v_new := regexp_replace(v_new, 'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''',
    'AND l.currency = d.currency', 'gi');
  if v_new = v_def or position('GMD' in v_new) > 0 then
    raise exception 'Unexpected currency replacement result for can_use_financial_transaction_delegation.';
  end if;
  execute v_new;

  v_oid := 'public.record_financial_approval(uuid,text,text,text,uuid)'::regprocedure;
  v_def := pg_get_functiondef(v_oid);
  v_new := regexp_replace(v_def,
    'IF[[:space:]]+v_request\.currency[[:space:]]*<>[[:space:]]*''GMD''[[:space:]]+THEN[[:space:]]+RAISE[[:space:]]+EXCEPTION[[:space:]]+''Only GMD requests are supported\.'';[[:space:]]+END IF;',
    '', 'gi');
  v_new := regexp_replace(v_new, 'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''',
    'AND l.currency = v_request.currency', 'gi');
  if v_new = v_def or position('GMD' in v_new) > 0 then
    raise exception 'Unexpected currency replacement result for record_financial_approval.';
  end if;
  execute v_new;

  v_oid := 'public.record_financial_transaction_decision(uuid,text,text,uuid)'::regprocedure;
  v_def := pg_get_functiondef(v_oid);
  v_new := regexp_replace(v_def, 'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''',
    'AND l.currency = (SELECT t.currency FROM public.financial_transactions t WHERE t.id = target_transaction_id)', 'gi');
  v_new := replace(v_new, 'No valid GMD approval limit covers this transaction.',
    'No valid approval limit covers this transaction in its currency.');
  if v_new = v_def or position('GMD' in v_new) > 0 then
    raise exception 'Unexpected currency replacement result for record_financial_transaction_decision.';
  end if;
  execute v_new;
end;
$$;

commit;


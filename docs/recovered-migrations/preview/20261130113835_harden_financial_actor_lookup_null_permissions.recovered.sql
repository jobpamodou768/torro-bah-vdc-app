-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130113835
-- Ledger name: harden_financial_actor_lookup_null_permissions
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
CREATE OR REPLACE FUNCTION public.get_financial_actor_labels(
  target_vdc_id uuid,
  target_user_ids uuid[]
)
RETURNS TABLE (
  user_id uuid,
  full_name text,
  role_names text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  finance_reviewer boolean;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign-in required';
  END IF;

  finance_reviewer := COALESCE(
    public.has_vdc_financial_permission(target_vdc_id, 'manage_finances')
    OR public.has_vdc_financial_permission(target_vdc_id, 'verify_payments')
    OR public.has_vdc_financial_permission(target_vdc_id, 'approve_payments')
    OR public.has_vdc_financial_permission(target_vdc_id, 'reject_payments')
    OR public.has_vdc_financial_permission(target_vdc_id, 'audit_records'),
    false
  );

  IF NOT finance_reviewer AND NOT EXISTS (
    SELECT 1
    FROM public.financial_action_receipts r
    WHERE r.vdc_id = target_vdc_id
      AND (r.actor_user_id = auth.uid() OR r.recipient_user_id = auth.uid())
      AND (
        r.actor_user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
        OR r.recipient_user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
      )
  ) THEN
    RAISE EXCEPTION 'Not authorised to view financial actor details for this VDC';
  END IF;

  RETURN QUERY
  WITH allowed_users AS (
    SELECT unnest(COALESCE(target_user_ids, ARRAY[]::uuid[])) AS id
    WHERE finance_reviewer
    UNION
    SELECT r.actor_user_id
    FROM public.financial_action_receipts r
    WHERE NOT finance_reviewer
      AND r.vdc_id = target_vdc_id
      AND (r.actor_user_id = auth.uid() OR r.recipient_user_id = auth.uid())
      AND r.actor_user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
    UNION
    SELECT r.recipient_user_id
    FROM public.financial_action_receipts r
    WHERE NOT finance_reviewer
      AND r.vdc_id = target_vdc_id
      AND (r.actor_user_id = auth.uid() OR r.recipient_user_id = auth.uid())
      AND r.recipient_user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
  )
  SELECT
    m.user_id,
    m.full_name,
    COALESCE(
      string_agg(DISTINCT ro.role_name, ', ' ORDER BY ro.role_name),
      'VDC role not available'
    )
  FROM public.members m
  LEFT JOIN public.member_role_assignments a
    ON a.member_id = m.id
   AND a.vdc_id = m.vdc_id
   AND a.is_active = true
   AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
  LEFT JOIN public.roles ro ON ro.id = a.role_id AND ro.is_active = true
  WHERE m.vdc_id = target_vdc_id
    AND m.user_id IN (SELECT allowed_users.id FROM allowed_users)
    AND m.user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
  GROUP BY m.user_id, m.full_name;
END;
$function$;

REVOKE ALL PRIVILEGES ON FUNCTION public.get_financial_actor_labels(uuid, uuid[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_financial_actor_labels(uuid, uuid[]) TO authenticated;


-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201001346
-- Ledger name: add_single_call_vdc_permission_list
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
CREATE OR REPLACE FUNCTION public.get_my_vdc_permissions(target_vdc_id uuid)
RETURNS TABLE(permission_code text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT DISTINCT p.permission_code
  FROM public.user_accounts ua
  JOIN public.members m ON m.id = ua.member_id
  JOIN public.member_role_assignments a ON a.member_id = m.id
  JOIN public.roles r ON r.id = a.role_id
  JOIN public.role_permissions rp ON rp.role_id = r.id
  JOIN public.permissions p ON p.id = rp.permission_id
  WHERE ua.id = (SELECT auth.uid())
    AND ua.account_status = 'active'
    AND m.user_id = ua.id
    AND m.status = 'approved'
    AND m.vdc_id = target_vdc_id
    AND a.vdc_id = target_vdc_id
    AND a.is_active = true
    AND a.start_date <= CURRENT_DATE
    AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
    AND r.is_active = true;
$function$;
REVOKE ALL ON FUNCTION public.get_my_vdc_permissions(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_vdc_permissions(uuid) TO authenticated;

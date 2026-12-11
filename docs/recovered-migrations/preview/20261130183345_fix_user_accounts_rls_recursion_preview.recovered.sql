-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130183345
-- Ledger name: fix_user_accounts_rls_recursion_preview
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
CREATE OR REPLACE FUNCTION public.can_view_pending_user_account(target_member_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.members m
    WHERE m.id = target_member_id
      AND public.has_vdc_permission('approve_accounts', m.vdc_id)
  );
$function$;

REVOKE ALL ON FUNCTION public.can_view_pending_user_account(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.can_view_pending_user_account(uuid) TO authenticated;

DROP POLICY IF EXISTS authorised_officers_can_view_pending_accounts ON public.user_accounts;

CREATE POLICY authorised_officers_can_view_pending_accounts
ON public.user_accounts
FOR SELECT
TO authenticated
USING (
  id = (SELECT auth.uid())
  OR (
    account_status = 'pending'
    AND public.can_view_pending_user_account(member_id)
  )
);

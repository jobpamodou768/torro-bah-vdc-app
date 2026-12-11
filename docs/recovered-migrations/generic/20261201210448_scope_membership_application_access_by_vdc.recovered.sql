-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261201210448
-- Ledger name: scope_membership_application_access_by_vdc
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

DROP POLICY IF EXISTS applicants_and_officers_can_view_applications
ON public.membership_applications;

CREATE POLICY applicants_and_authorised_officers_can_view_applications
ON public.membership_applications
FOR SELECT
TO authenticated
USING (
  applicant_user_id = (SELECT auth.uid())
  OR has_vdc_permission('view_members', vdc_id)
  OR has_vdc_permission('approve_members', vdc_id)
);

DROP POLICY IF EXISTS officers_can_review_applications
ON public.membership_applications;

CREATE POLICY authorised_officers_can_review_applications
ON public.membership_applications
FOR UPDATE
TO authenticated
USING (has_vdc_permission('approve_members', vdc_id))
WITH CHECK (has_vdc_permission('approve_members', vdc_id));


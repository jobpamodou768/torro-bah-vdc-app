-- Add the permission code already required by the Research device-enrolment
-- gateway. It is deliberately not assigned to any role in this migration.
-- A VDC governance decision is required before any role receives it.

BEGIN;

INSERT INTO public.permissions(permission_code, permission_name, description)
VALUES (
  'collect_research',
  'Collect Research Responses',
  'Allows an approved VDC member to submit Research responses only while an active enumerator assignment, approved study and instrument, authorized fieldwork window, valid consent and approved device are all in force. This permission alone never authorizes collection.'
)
ON CONFLICT (permission_code) DO NOTHING;

DO $verify$
DECLARE
  v_permission_id uuid;
BEGIN
  SELECT id INTO v_permission_id
  FROM public.permissions
  WHERE permission_code = 'collect_research';

  IF v_permission_id IS NULL THEN
    RAISE EXCEPTION 'RESEARCH_COLLECTION_PERMISSION_CATALOG_ENTRY_MISSING';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.role_permissions rp
    WHERE rp.permission_id = v_permission_id
  ) THEN
    RAISE EXCEPTION 'RESEARCH_COLLECTION_PERMISSION_MUST_REMAIN_UNASSIGNED';
  END IF;
END
$verify$;

COMMIT;

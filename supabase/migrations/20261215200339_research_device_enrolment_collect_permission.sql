-- Add the permission code required by the Research device-enrolment gateway.
-- Deliberately do not grant this permission to any role. VDC governance approval
-- is required before any enumerator or other role can receive collection access.

BEGIN;

INSERT INTO public.permissions (permission_code, permission_name, description)
VALUES (
  'collect_research',
  'Collect Research Responses',
  'Allows an approved VDC member to submit Research responses only while an approved study and instrument, active enumerator assignment, valid fieldwork authorization, participant consent and approved device are all in force. This permission alone never authorizes collection.'
)
ON CONFLICT (permission_code) DO NOTHING;

DO $$
DECLARE
  permission_uuid uuid;
BEGIN
  SELECT id INTO permission_uuid
  FROM public.permissions
  WHERE permission_code = 'collect_research';

  IF permission_uuid IS NULL THEN
    RAISE EXCEPTION 'RESEARCH_COLLECTION_PERMISSION_CATALOG_ENTRY_MISSING';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.role_permissions
    WHERE permission_id = permission_uuid
  ) THEN
    RAISE EXCEPTION 'RESEARCH_COLLECTION_PERMISSION_MUST_REMAIN_UNASSIGNED';
  END IF;
END;
$$;

COMMIT;

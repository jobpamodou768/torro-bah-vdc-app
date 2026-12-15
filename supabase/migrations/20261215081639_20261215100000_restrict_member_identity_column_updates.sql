-- Restrict direct member updates to profile and controlled status fields.
-- Authenticated managers retain RLS-scoped member maintenance, but cannot
-- rewrite member identity, VDC linkage, or application provenance.

BEGIN;

REVOKE UPDATE ON TABLE public.members FROM authenticated;

GRANT UPDATE (
  full_name,
  phone,
  email,
  category,
  status,
  residential_status,
  current_residence,
  rejection_reason,
  status_reason,
  photo_path,
  photo_uploaded_at,
  village_connection,
  residence_country,
  residence_region,
  residence_district,
  updated_at
) ON TABLE public.members TO authenticated;

DO $verify$
BEGIN
  IF has_table_privilege('authenticated', 'public.members', 'UPDATE') THEN
    RAISE EXCEPTION 'Unexpected table-level UPDATE remains on public.members';
  END IF;

  IF has_column_privilege('authenticated', 'public.members', 'vdc_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'user_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'source_application_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'membership_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'created_at', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'registration_date', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'status_changed_at', 'UPDATE') THEN
    RAISE EXCEPTION 'A protected member identity/linkage column remains directly updateable';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.members', 'full_name', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'phone', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'status', 'UPDATE') THEN
    RAISE EXCEPTION 'Expected member profile/status editing privileges were not retained';
  END IF;
END
$verify$;

COMMIT;

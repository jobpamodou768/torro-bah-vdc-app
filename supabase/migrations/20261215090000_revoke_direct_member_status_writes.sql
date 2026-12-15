-- Prevent authenticated member managers from bypassing the separate
-- Secretary General and Chairperson membership-application decision workflow.
-- Profile editing remains available; membership status and decision-reason fields
-- are maintained only by trusted database workflows or service administration.

BEGIN;

REVOKE UPDATE (status, rejection_reason, status_reason, updated_at)
ON TABLE public.members
FROM authenticated;

DO $verify$
BEGIN
  IF has_column_privilege('authenticated', 'public.members', 'status', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'rejection_reason', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'status_reason', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.members', 'updated_at', 'UPDATE') THEN
    RAISE EXCEPTION 'Authenticated users retain direct update access to protected membership decision fields';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.members', 'full_name', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'phone', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'email', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.members', 'photo_path', 'UPDATE') THEN
    RAISE EXCEPTION 'Expected member profile editing privileges were not retained';
  END IF;
END
$verify$;

COMMIT;

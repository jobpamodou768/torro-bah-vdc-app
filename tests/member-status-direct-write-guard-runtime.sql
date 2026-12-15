\\set ON_ERROR_STOP on

DO $role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
END
$role$;

CREATE TABLE public.members (
  id uuid PRIMARY KEY,
  vdc_id uuid NOT NULL,
  full_name text NOT NULL,
  phone text,
  email text,
  category text,
  status text NOT NULL DEFAULT 'pending',
  rejection_reason text,
  status_reason text,
  updated_at timestamptz DEFAULT now(),
  photo_path text
);

GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT ON public.members TO authenticated;
GRANT UPDATE (full_name, phone, email, category, status, rejection_reason,
              status_reason, updated_at, photo_path)
ON public.members TO authenticated;

ALTER TABLE public.members ENABLE ROW LEVEL SECURITY;
CREATE POLICY members_vdc_update ON public.members
  FOR UPDATE TO authenticated USING (true) WITH CHECK (true);

INSERT INTO public.members(id,vdc_id,full_name,status)
VALUES ('00000000-0000-0000-0000-000000000001',
        '10000000-0000-0000-0000-000000000001',
        'Synthetic member','pending');

\\i supabase/migrations/20261215090000_revoke_direct_member_status_writes.sql

DO $verify$
BEGIN
  IF has_table_privilege('authenticated','public.members','UPDATE') THEN
    RAISE EXCEPTION 'FAIL: authenticated retains table-level UPDATE';
  END IF;
  IF has_column_privilege('authenticated','public.members','status','UPDATE')
     OR has_column_privilege('authenticated','public.members','rejection_reason','UPDATE')
     OR has_column_privilege('authenticated','public.members','status_reason','UPDATE')
     OR has_column_privilege('authenticated','public.members','updated_at','UPDATE') THEN
    RAISE EXCEPTION 'FAIL: protected member status/decision fields remain directly updateable';
  END IF;
  IF NOT has_column_privilege('authenticated','public.members','full_name','UPDATE')
     OR NOT has_column_privilege('authenticated','public.members','phone','UPDATE')
     OR NOT has_column_privilege('authenticated','public.members','email','UPDATE')
     OR NOT has_column_privilege('authenticated','public.members','photo_path','UPDATE') THEN
    RAISE EXCEPTION 'FAIL: expected profile-editing privileges were removed';
  END IF;
  IF NOT has_column_privilege('postgres','public.members','status','UPDATE') THEN
    RAISE EXCEPTION 'FAIL: trusted database workflow owner lost status-update capability';
  END IF;
END
$verify$;

BEGIN;
SET LOCAL ROLE authenticated;
UPDATE public.members SET full_name='Profile edit retained', phone='00000000'
WHERE id='00000000-0000-0000-0000-000000000001';

DO $blocked$
BEGIN
  BEGIN
    UPDATE public.members SET status='approved'
    WHERE id='00000000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'FAIL: direct member approval unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$blocked$;
ROLLBACK;

SELECT 'PASS: direct membership-status writes blocked; profile editing and trusted workflow privileges retained' AS result;

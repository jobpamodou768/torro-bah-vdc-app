-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203203803
-- Ledger name: preserve_membership_applications_on_auth_user_deletion
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
alter table public.membership_applications alter column applicant_user_id drop not null;
alter table public.membership_applications drop constraint membership_applications_applicant_user_id_fkey;
alter table public.membership_applications add constraint membership_applications_applicant_user_id_fkey foreign key (applicant_user_id) references auth.users(id) on delete set null;

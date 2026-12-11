-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203203550
-- Ledger name: allow_auth_user_deletion_preserve_account_history
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
alter table public.account_status_history alter column user_id drop not null;
alter table public.account_status_history drop constraint account_status_history_user_id_fkey;
alter table public.account_status_history add constraint account_status_history_user_id_fkey foreign key (user_id) references auth.users(id) on delete set null;

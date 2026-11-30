# Torro Bah VDC production-to-preview schema reconstruction plan

**Status:** catalog extraction preserved; reconstruction not yet applied  
**Production project:** `epijlomphuouyrucwcqg`  
**Preview project:** `vnzqwjzqbijilppzanod`  
**Captured:** 30 November 2026

## Confirmed source inventory

- 32 public tables; all 32 currently have RLS enabled.
- 348 table columns.
- 185 constraints, 71 indexes, 57 RLS policies, 23 non-internal public triggers, 36 public functions.
- 719 table/sequence grant rows, one sequence, five installed extensions.
- No public views or materialized views.
- No public enum or domain types were found; the 32 composite types are table row types.
- Five public tables have no RLS policies: `account_status_history`, `delegations`, `membership_categories`, `membership_status_history`, and `test_table`. `test_table` was recently secured by enabling RLS; it remains inaccessible through ordinary API roles because it has no policy. The other four no-policy tables require a separate access-model review before exposure.
- All public tables are owned by `postgres`; none currently uses FORCE ROW LEVEL SECURITY.
- Production has five extensions: `pg_stat_statements`, `pgcrypto`, `plpgsql`, `supabase_vault`, and `uuid-ossp`. These must not all be blindly recreated: some are platform-managed or live in managed schemas. Determine which extension functions the public schema actually depends on and provision only what the preview platform needs.

## Supabase-managed dependencies

Public tables reference `auth.users` for user identity and audit fields. The preview project's Supabase Auth schema is platform-provided and should be used as-is. Do not create or copy `auth.users`, auth identities, sessions, MFA records, tokens, or credentials.

The app's `vdc_documents` records include storage paths; Storage buckets and object metadata are platform-managed configuration/data and must be reviewed separately. Do not clone production Storage objects or credentials into preview. Configure a separate preview bucket only if required by the app's test flow.

## Recommended migration order

1. **Platform prerequisites:** confirm preview Auth is active; inspect required extension functions/schemas; decide whether a separate preview Storage bucket is needed. Do not alter managed `auth`, `storage`, `vault`, or extension-owned objects.
2. **Base public tables:** create the 32 application tables without foreign keys/triggers/policies first, preserving exact column types, nullability, defaults, identity/generated attributes. Review circular references and table creation order.
3. **Constraints and indexes:** apply primary/unique/check constraints and indexes, then foreign keys in dependency order. Add FKs to `auth.users` only after confirming the managed Auth schema is present.
4. **Functions:** create helper/validation/business functions in dependency order, preserving signatures and function settings. Manually review body-level dependencies that PostgreSQL does not record in catalog dependency tables.
5. **Triggers:** attach the 23 non-internal public triggers only after their target functions and tables exist.
6. **RLS and policies:** enable RLS on all public tables before creating policies. Review the five no-policy tables explicitly; do not invent permissive policies to make the app work.
7. **Privileges and ownership:** apply required table/sequence/function grants and owners. Recheck effective ACLs. Avoid broad EXECUTE grants to `anon`, especially on SECURITY DEFINER functions.
8. **Synthetic test fixtures:** if role-based browser tests need data, create clearly synthetic preview-only VDC/member/officer records and test auth users. Never copy production member identities, finance requests, bank details, or transaction rows.
9. **Validation:** compare object counts and definitions, run Supabase security/performance advisors, test RLS as anon/authenticated and each officer role, and run the finance UI workflow without real payments.

## Security items requiring review before preview sign-off

- Production catalog metadata shows SECURITY DEFINER functions with EXECUTE privileges for `anon`; the production Security Advisor previously reported nine anon-executable SECURITY DEFINER functions and 21 authenticated-executable SECURITY DEFINER functions. The exact owners, settings and ACLs are preserved in `function-security-acl.txt`. Do not silently reproduce broad grants; assess each function's caller requirements and restrict privileges where safe, then test all policies/triggers that depend on it.
- Four membership functions previously had mutable `search_path` warnings. Their exact function definitions/settings are preserved. Review and pin a safe search_path before preview sign-off.
- Leaked password protection remains a separate Auth configuration issue; database schema replay does not enable it.
- The five no-policy tables are not to be made publicly readable simply to clear an advisor warning. Determine intended access and leave them inaccessible until a justified policy exists.

## Safety boundaries

- Production is the source of truth and has not been modified by this reconstruction work.
- Preview remains empty (zero public relations) at this stage.
- No production application rows, auth records, passwords, secrets, bank details, payment requests, receipts, or financial transaction data have been exported.
- No migration has yet been applied to preview.
- The finance UI PR remains separate from production deployment; role-based manual testing is still required.

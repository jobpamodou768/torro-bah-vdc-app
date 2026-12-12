# Canonical hosted schema baseline recovery plan

**Status:** Prepared; not executed. Requires explicit owner approval before any workflow uses a hosted database connection.

## Why this is necessary

The hosted preview has 96 migration-ledger entries, while the repository has 40 SQL migration files. Only 27 normalized filenames match; 69 hosted entries have no matching repository filename and 13 repository files have no hosted filename match. Filename matching is not SQL equivalence.

Read-only catalog inspection also found important schema drift: the hosted Research instrument digest and relational binding fields are missing, the older full participant-reference uniqueness constraint remains, and hosted consent/authorization RLS policies and functions do not yet contain the stricter branch safeguards.

The repository migration set is incomplete and depends on core VDC objects not created by the repository migrations. It must not be replayed wholesale or used to reset the preview database.

## Proposed read-only recovery method

1. Add a **manual-only** GitHub Actions workflow. It must not run automatically on pushes or pull requests.
2. Use one protected GitHub repository secret named `SUPABASE_DB_URL`, containing the preview project's Session Pooler connection string. Do not paste the connection string or password into ChatGPT or commit it to the repository.
3. Use the pinned Supabase CLI and `supabase db dump --db-url "$SUPABASE_DB_URL" -f /tmp/preview-schema.sql`. The CLI dump defaults to schema-only and excludes Supabase-managed schemas such as Auth, Storage and extension schemas; no table data is requested.
4. Keep the SQL dump only on the ephemeral GitHub runner. Do not upload an artifact, create a branch containing the dump, print DDL or function bodies, or expose the connection string in logs.
5. Produce only a sanitized report: schema/object counts, object names and definition hashes needed to compare the hosted schema with the repository. Remove the temporary dump in an unconditional cleanup step.
6. Run catalog-only follow-up queries for custom Storage policies and any managed-schema details that the CLI dump excludes.
7. Review the sanitized differences before proposing any migration baseline or deployment plan.

## Explicit exclusions

- No `supabase db pull` or migration-history repair command.
- No `db push`, migration replay, schema reset, table writes, Auth-user creation, Storage changes or Edge Function deployment on the hosted project.
- No data-only dump, Auth user records, Storage object contents, Vault values, passwords, tokens or secret values.
- No automatic workflow trigger.
- No public artifact containing schema DDL.

## Approval gate

This workflow must not be created or run until the project owner explicitly authorizes this read-only connection method and confirms that the GitHub repository can hold the protected `SUPABASE_DB_URL` secret. If the owner does not authorize it, continue with catalog-only inspection and keep the baseline marked incomplete.


## 2026-12-12 status refresh

A fresh repository listing shows 42 SQL migration files on `main`; the hosted preview ledger remains at 96 entries and latest version `20261209173116`. This count refresh does not reduce the need for a canonical schema-only export. The mainline consent and Research security migrations merged on 2026-12-12 remain unapplied to the hosted preview.

Read-only inspection also confirmed the existing enabled membership-approval trigger and its SECURITY DEFINER function with empty search_path. No trigger-creation migration is being added to the live preview because the trigger already exists there; its original core-schema provenance must be captured in the canonical baseline.

Approval remains required before creating or running any manual-only workflow that uses a protected hosted database connection. No secret has been requested in chat, and no hosted migration or write has been performed.

# Research Indicator Integrity Acceptance Matrix v0.1

## Purpose

Verify that protected indicator records cannot be modified through direct authenticated table access or by bypassing database immutability safeguards.

## Automated acceptance checks

The disposable PostgreSQL 17 runtime test verifies:

- Authenticated clients have no direct INSERT, UPDATE, or DELETE privileges on indicator definitions, versions, source bindings, lifecycle events, validation receipts, or the immutable metadata rule-set catalogue.
- Lifecycle events reject UPDATE and DELETE, including when attempted by the disposable database owner.
- Validation receipts reject UPDATE and DELETE.
- Submitted/final indicator version content cannot be rewritten.
- Source bindings for a submitted or retired indicator version cannot be updated or deleted.
- The pinned `metadata-rules-v1` rule-set record rejects UPDATE and DELETE.
- Earlier acceptance checks continue to verify exact metadata validation, source lineage, VDC isolation, author/reviewer separation, self-review denial, and auditor read-only boundaries.

## Security interpretation

Application users receive read access through VDC-scoped row-level security. Mutations are expected to pass through the permission-checked database functions. Database triggers provide a second integrity boundary for append-only evidence and finalised records. The tests inspect database privileges and execute mutation attempts; they do not rely on disabled UI controls.

## Scope and limits

- All records and users are synthetic and exist only in disposable PostgreSQL 17 CI.
- This stage adds tests and documentation only; it does not alter production migrations or grants.
- No hosted Supabase migration, production role grant, or deployment is performed.
- No respondent-response tables, collection endpoints, real-data fieldwork, cross-VDC aggregation, or publication activation is introduced.
- Passing this matrix does not replace independent review of migration deployment, backup/restore, operational monitoring, or production configuration.

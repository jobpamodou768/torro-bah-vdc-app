# Research Indicator Role-Boundary Acceptance Matrix v0.1

## Purpose

Verify that indicator catalogue actions enforce distinct authoring, independent review, and read-only audit capabilities using the existing VDC-scoped permission engine.

## Automated negative tests

The disposable PostgreSQL runtime test verifies:

- An author with management permission but without review permission cannot approve or reject a submitted indicator.
- A user with audit-only authority cannot create or edit definitions.
- An audit-only user cannot change source bindings, validate or submit a draft, approve or reject a version, or retire an approved version.
- Existing tests continue to verify that a creator cannot approve their own submission even if authoring and review capabilities overlap.
- A Chairperson with review permission can independently decide a submitted version.

## Security interpretation

Permissions are scoped to a VDC and checked inside the database RPCs. The test does not rely on hiding buttons in the user interface. A user who lacks a required permission must be rejected by the database function.

The test role assignments are synthetic CI fixtures only. Production role grants remain unchanged.

## Scope and limits

- Synthetic users and records in disposable PostgreSQL 17 CI only.
- No hosted Supabase migration or deployment.
- No new permission codes or production role grants.
- No respondent-response tables or collection endpoints.
- No real-data fieldwork, cross-VDC aggregation, or publication activation.
- A passing test covers the listed indicator catalogue RPC paths; it does not certify every module or production configuration.

# Phone-first preview schema inventory supplement — 2026-12-10

## Purpose

The project maintainer is working from an Android phone and does not have access to a desktop computer or local Docker runtime. This note records a safe alternative workstream: use the connected Supabase SQL interface for narrowly scoped, read-only PostgreSQL catalog queries, then review and document the resulting metadata in GitHub.

This is an interim inspection method, **not a substitute for a canonical Supabase CLI schema dump**. It cannot by itself prove that a reconstructed baseline is complete or safely replayable.

## Read-only inspection performed

Target: Supabase preview project **Torro Bah Finance Preview**.

The query inspected object metadata and definitions only. It did not read application rows, Auth users, storage object contents, access tokens, passwords, Vault values, or encryption keys. No DDL, DML, grants, policy changes, migration application, deployment, or other hosted mutation was performed.

### Private schema

- No tables, views, materialized views, or sequences were found in the `private` schema.
- Two functions were found:
  - `private.is_approved_vdc_member(uuid)`: stable SQL SECURITY DEFINER helper. It checks the authenticated account is active and the linked member is approved in the requested VDC.
  - `private.notify_approved_members_of_officer_vacancy()`: trigger function that creates vacancy notifications for active accounts linked to approved members of the vacancy's VDC when a vacancy becomes open.
- Both functions set an empty search_path. Their full definitions were inspected; no secrets or application records were queried.
- The vacancy notification function is trigger-oriented and should not be exposed as a direct API action. Its trigger attachment and EXECUTE ACL should be confirmed in the full object inventory.

### Custom Storage policies

Seven custom policies were observed on `storage.objects`, all for the `authenticated` role:

| Policy | Command | Purpose / scope |
| --- | --- | --- |
| `vdc_documents_storage_insert` | INSERT | Allows uploads into the VDC documents bucket when the account has the relevant document-management or finance/payment-request permission. |
| `vdc_documents_storage_select` | SELECT | Resolves access through the registered VDC document record and its category/permission rules. Approved members may read the designated governance-document categories; financial categories require the corresponding finance permissions. |
| `vdc_documents_storage_delete_unregistered` | DELETE | Restricts deletion to eligible document managers and unregistered document objects in the expected VDC/user path. |
| `vdc_member_photos_upload` | INSERT | Requires the member-photo bucket, a VDC-scoped path, and `manage_members`. |
| `vdc_member_photos_view` | SELECT | Requires `view_members` for the VDC encoded in the object path. |
| `vdc_member_photos_update` | UPDATE | Requires `manage_members` for the VDC encoded in the object path. |
| `vdc_member_photos_delete` | DELETE | Requires `manage_members` for the VDC encoded in the object path. |

The exact policy expressions were captured from `pg_policies` for later comparison. This list corrects the earlier preliminary count of six custom Storage policies: the read-only catalog query returned **seven**.

### Storage triggers

The catalog also returned standard Storage-managed triggers on `storage.buckets` and `storage.objects`, including bucket-name/versioning checks, lifecycle protection, delete protection, and object timestamp maintenance.

These are managed Storage internals. They must not be recreated from this abbreviated inventory. A canonical baseline must preserve only project-owned customisations using the supported Supabase workflow and must avoid replaying managed internals.

## What this inspection does and does not establish

Established:
- The private schema has no user-defined tables/views/sequences in the inspected catalog.
- Two project private helper functions exist, with their definitions recorded.
- Seven custom authenticated Storage object policies exist, including governance-document and financial-document access distinctions.
- Managed Storage triggers are present and must be treated separately from project-owned objects.

Not established:
- A complete schema-only export, including every table, type, index, constraint, trigger, function, grant, default privilege, policy, and dependency.
- Correctness of the policies under real Supabase Auth JWTs or Storage API requests.
- A fresh-install migration sequence or a safe replayable baseline.
- Runtime cross-VDC isolation, negative authorization, or concurrency behaviour.

## Phone-first continuation plan

1. Continue using read-only catalog SQL to capture missing definitions in bounded sections: table columns/defaults, constraints, indexes, enum/domain types, triggers, function definitions and ACLs, policies, grants, and dependencies.
2. Store each reviewed result as documentation or test expectations on a feature branch; never store credentials, keys, tokens, user records, or Storage object data.
3. Reconcile every object against the preview migration ledger and repository SQL by definition, not filename alone.
4. Keep all hosted operations read-only. Do not use `apply_migration`, `db push`, branch reset/merge, or deployment as a workaround for the missing local computer.
5. If a canonical dump is later needed, consider a browser-based cloud development workspace only after its availability, cost, credential handling, and session security are assessed. No such workspace has been provisioned or authorised in this work.
6. Do not create respondent-response tables, answer-capture endpoints/RPCs, Edge Functions, response UI, offline queues, or enable fieldwork until the separate consent, identity, authorisation, key-custody, and security gates are reviewed and explicitly approved.

## Safety status

- Read-only preview inspection only.
- No hosted database changes.
- No secrets or personal/application data accessed.
- No production deployment.
- No PR merged.
- No respondent-response schema or fieldwork activated.

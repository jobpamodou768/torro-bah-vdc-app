# Research & Statistics RPC security review — 8 December 2026

**Review branch:** `work/research-integration-reconciliation-2026-12-08`  
**Reviewed source:** `feature/research-community-intelligence-foundation`  
**Status:** Static source review only; not a release approval.

## Scope

Reviewed the core research RPC draft, core schema/RLS/grant draft, external-statistics register and lifecycle RPC drafts, comparison RPCs, and aggregate review RPCs. This review is intended to identify integration conditions before any selected files are ported. It does not replace isolated Supabase execution, live permission-engine tests, or independent security review.

## Controls present in the drafts

- SECURITY DEFINER RPCs generally set an empty `search_path` and qualify database objects with `public.` or `auth.`.
- User-facing RPCs generally derive the acting user from `auth.uid()`; several explicitly reject a null actor.
- VDC permission checks are routed through the existing `public.has_vdc_permission(permission_code, target_vdc_id)` helper.
- Row-targeted operations commonly load the target row first and derive its `vdc_id` before checking permission.
- Core interview, respondent identity, sensitive-response and lifecycle history tables have deliberately limited direct authenticated grants; controlled RPCs are intended to perform protected writes.
- The device proof completion/failure functions are restricted to `service_role`, and also check `auth.role()`. The client-facing enrolment request only creates a pending-proof device; it does not itself activate the device.
- The external-statistics RPC draft revokes execution from `public`, `anon` and `authenticated` before granting the intended authenticated execution rights.

These are positive design controls, not proof that every function is correct.

## Reconciliation findings and required actions

### R1 — Permission catalogue must be deployed without role mappings

The source drafts define fourteen candidate permission codes: ten core research codes and four external-statistics codes. The connected Preview baseline has 26 existing permission definitions and zero research-related role links. The integration must preserve that baseline and must not create any role-permission assignment. A separate VDC-approved role-to-permission matrix is required before any role receives these capabilities.

### R2 — Caller-supplied VDC identifiers require target-row binding tests

Some RPCs accept `p_vdc_id`; others accept a row identifier and derive the VDC from the row. The existing helper is expected to reject users without active approved membership and a valid assignment for the supplied VDC. Every RPC accepting both a VDC ID and a target ID must be tested with:
- a valid row and correct VDC;
- a valid row paired with another VDC's ID;
- a guessed/nonexistent row ID;
- a user from another VDC;
- inactive account, unapproved member, expired assignment and revoked permission.

A client-supplied VDC ID must never be treated as the sole tenant boundary. The row's stored VDC and composite foreign keys must agree with it.

### R3 — Device trust remains a hard field-collection blocker

The SQL includes service-role-only proof completion/failure endpoints and a pending-proof enrolment path. The trusted Edge verifier, cryptographic proof validation, key custody, device-bound session/lease, revocation enforcement, secure offline storage and recovery lifecycle are not delivered as a complete operational system. Do not enable real field collection or offline protected data on the strength of these SQL functions alone.

### R4 — Encryption is not yet an operational guarantee

The encrypted-response RPC accepts ciphertext and metadata from the client. The source comments explicitly state that this draft does not authenticate device keys or prove end-to-end encryption. Until client key generation, secure storage, backup/recovery, rotation, revocation and lost-device handling are implemented and tested, encrypted columns must not be represented as proof that respondents' information is safely protected in actual field use.

### R5 — Aggregate snapshot creation is not a trusted calculation pipeline

The schema/RPC TODOs state that snapshot RPCs validate supplied cells but do not calculate aggregate statistics from verified response data. The client must not be trusted to supply authoritative counts or percentages. A server-side calculation pipeline tied to verified, consent-eligible data and a VDC-approved disclosure policy is required before publication.

### R6 — Repeated-query disclosure risk is unresolved

A minimum cell-size rule of five is only a provisional floor. It does not stop differencing across overlapping snapshots or repeated queries. Publication remains disabled until a cross-snapshot query policy, disclosure review and adversarial tests demonstrate protection against differencing and rare-category disclosure.

### R7 — Audit/event write paths must remain controlled

The schema grants authenticated users read access to the review, finding, snapshot and access event tables, while controlled RPCs are intended to append lifecycle and access events. Preserve that read-only direct grant pattern. Do not add direct authenticated INSERT/UPDATE/DELETE grants to event tables during integration. Event rows must be written atomically with the corresponding state transition or restricted-data access.

### R8 — Separation of duties requires explicit negative tests

The workflow has separate permissions for collection, review, verification, finding approval and publication. The code review alone does not establish that the same person cannot perform conflicting stages when they hold multiple permissions. The VDC must approve the separation policy, and tests must reject self-review/self-verification/self-approval combinations where required. Role overlap must be evaluated against actual assignments, not merely permission names.

### R9 — Function ACL and ownership audit remains mandatory

Before a migration is prepared, enumerate every created/replaced function and verify:
- exact function signature and owner;
- SECURITY DEFINER status and empty search path where required;
- object qualification and safe dynamic SQL;
- EXECUTE rights for `PUBLIC`, `anon`, `authenticated` and `service_role`;
- no unintended overload left executable;
- no untrusted schema or owner with unsafe privileges;
- no accidental bypass of RLS or the existing VDC permission helper.

The draft's revoke/grant statements are not a substitute for checking the resulting catalog ACLs after installation.

## Integration decision

**Do not port or deploy the complete research SQL set yet.** Continue with selective reconciliation and isolated test hardening. No changes have been made to the hosted Preview database, the production schema, existing permissions or role mappings. No real respondent information should be entered.

## Next engineering sequence

1. Build a complete function inventory with signatures, permission checks, row/VDC binding, actor checks, SECURITY DEFINER status, search path and EXECUTE grants.
2. Add adversarial tests for every row-targeted and VDC-parameterised RPC.
3. Resolve workflow separation and audit append-only guarantees.
4. Complete the trusted device and key-management implementation.
5. Implement server-derived aggregate calculation and cross-snapshot disclosure controls.
6. Only then prepare a reviewed migration and integrate the authenticated research UI.

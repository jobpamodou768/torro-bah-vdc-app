# Research RPC tenant-isolation review — dual-identifier operations

**Date:** 8 December 2026  
**Source reviewed:** `feature/research-community-intelligence-foundation`  
**Review scope:** 23 selected RPCs accepting a VDC identifier plus a record/study/assignment/respondent/snapshot identifier, or using the VDC identifier to create VDC-scoped records.  
**Status:** Static source review only. Runtime adversarial tests remain required.

## 1. Review outcome

The selected source functions consistently use the supplied `p_vdc_id` in their target-record lookup or parent-record validation before they proceed. For the functions that mutate an existing record, the reviewed source generally uses `FOR UPDATE` when reading the target state, then repeats both the row ID and VDC ID in the UPDATE predicate. Read-only lookups are VDC-qualified as well.

This is a positive static control, not a proof that every path is safe. It does not establish runtime behaviour under hostile inputs, all foreign-key constraints, function grants, concurrency, or the exact deployed database version.

## 2. Positive row/VDC binding patterns observed

| Operation group | Observed binding |
|---|---|
| Interview creation | Existing idempotency lookup uses `client_submission_id` and `vdc_id`; assignment and study are checked against the same VDC; questionnaire version is checked against the same VDC and linked study instrument. |
| Private respondent creation | Study/instrument and active assignment are checked within `p_vdc_id`; respondent idempotency lookup is also VDC- and study-scoped. |
| Private respondent read | Respondent lookup binds respondent key and `p_vdc_id`; permission is checked against the VDC read from the selected row. |
| Consent withdrawal | Respondent is selected by `p_vdc_id` and respondent key under `FOR UPDATE`; dependent interviews, responses, batches and final updates are constrained by the selected respondent's VDC. |
| Retention scheduling/anonymisation | Respondent lookup is VDC-qualified and locked; subsequent updates and related interview operations use the selected row's VDC. |
| Finding creation | Study existence check requires both study ID and VDC ID before insert. |
| Aggregate snapshot creation | Study, linked instrument and published questionnaire version must all match the supplied VDC and study before insert. |
| External source transition/metadata | Source lookup uses both source ID and VDC ID, locks the row, and updates with both identifiers. |
| External observation submission | Source must be active in the supplied VDC; a superseded observation must also match the VDC and indicator before its revision is accepted. |
| External observation workflow | Target observation is selected by observation ID and VDC ID, generally under `FOR UPDATE`; updates repeat both identifiers. |
| External comparison | Both observation IDs are independently looked up within the same supplied VDC. |
| Aggregate snapshot listing/events | Snapshot rows and event rows are filtered by the supplied VDC; event listing also verifies the snapshot belongs to that VDC. |

## 3. Specific controls to preserve

1. Never replace a predicate such as `row.id = p_record_id AND row.vdc_id = p_vdc_id` with a record-ID-only lookup.
2. Where a row has already been selected, use its stored `vdc_id` for the subsequent permission decision rather than trusting a second caller-supplied tenant value.
3. For state transitions, lock the target row, validate its current state and actor separation, then update using the same tenant-qualified key.
4. For records linked through parents, validate every relationship in the same tenant (for example study → instrument → questionnaire version).
5. Keep event writes in the controlled RPC transaction and do not grant ordinary clients direct event-table write access.

## 4. Remaining gaps and required adversarial tests

Static review does not replace tests. Add local PostgreSQL and local Supabase Auth/PostgREST tests for each dual-identifier RPC:

- Caller authorised only in VDC A submits VDC A plus a real row ID from VDC B.
- Caller authorised only in VDC B submits VDC B plus a real row ID from VDC A.
- Correct row ID paired with the wrong VDC ID.
- Guessed/nonexistent row ID, including an ID from a different resource table.
- Parent-child substitution: valid child ID with a parent/study/assignment ID from another VDC.
- Expired/inactive assignment, pending or inactive account, unapproved membership, revoked permission.
- Concurrent transition while another session changes the row's state.
- Verify rejected calls make no data or event-history changes.

The matrix must include all VDC-targeted RPCs, including row-ID-only RPCs where the VDC is derived from the selected row. The 23-function review is not a complete inventory of every possible tenant boundary in the whole schema.

## 5. Issues not closed by this review

- No runtime adversarial test was executed in this review.
- No live Preview function, schema, grant, permission or data was changed.
- No VDC role-to-permission matrix has been approved.
- Device proof, encryption/key custody, offline replay, retention policy, aggregate calculation trust, repeated-query differencing, full function ownership/ACL validation and frontend integration remain separate release gates.
- The aggregate snapshot creation RPC still accepts aggregate JSON supplied by the caller in the reviewed draft; this row-binding review does not make that input a trusted server-calculated statistic.

## 6. Release decision

**Do not deploy these drafts to hosted Preview or production on the strength of this review.** Continue with disposable PostgreSQL/local Supabase adversarial tests, then reconcile the tested source against the current Preview catalog before any separately authorised migration proposal.

No hosted database, existing VDC permissions, role assignments, live research records or application deployment was changed.

# Research & Statistics permission catalogue review — 8 December 2026

**Branch:** `work/research-integration-reconciliation-2026-12-08`  
**Status:** Candidate permission definitions only. No VDC role assignments approved or created.

## Existing database baseline

The connected Preview database currently has 26 permission definitions and no research-related role-permission links. This document records fourteen additional candidate codes found in the research source drafts. It does not alter the Preview database or authorise any officer to use them.

## Candidate catalogue

| Code | Intended capability | Risk / boundary |
|---|---|---|
| `manage_research` | Configure studies, questionnaires, versions, assignments and prepare findings/snapshots. | Broad operational control; must not automatically include restricted identity access or publication. |
| `collect_research` | Conduct assigned interviews and submit respondent information/answers. | Enumerator-scoped; must not grant broad access to other enumerators' interviews or private identity. |
| `review_research` | Quality-review submissions and return them with reasons. | Must be independent of the enumerator/preparer. |
| `verify_research` | Independently verify submissions/findings and perform disclosure review where explicitly allowed. | Must be independent of collection and review; disclosure review is a separate recorded event. |
| `approve_research_findings` | Approve or reject verified findings and aggregate snapshots. | Must not be combined operationally with preparation, review or verification of the same item. |
| `publish_research_statistics` | Publish approved findings and disclosure-reviewed aggregate snapshots. | Highest disclosure impact; publication must remain blocked until differencing controls pass. |
| `view_research_aggregates` | View approved/published aggregate statistics. | Aggregate-only access; no respondent-level data or private identity. |
| `view_restricted_research` | Access respondent identity and restricted/sensitive response ciphertext through audited RPCs. | Highly restricted; purpose required, access logged, never granted by implication from aggregate access. |
| `audit_research_history` | Inspect research lifecycle and restricted-data access history. | Read/audit capability; must not allow alteration or fabrication of audit events. |
| `manage_research_devices` | Approve, suspend, reactivate and revoke device registrations. | Device administration; must not bypass trusted proof verification or grant key access. |
| `manage_external_statistics` | Register source metadata and submit/update external statistical observations. | Source/provenance stewardship; must not approve own submissions. |
| `review_external_statistics` | Review source provenance, methodology, geography and quality. | Reviewer cannot be creator/submitter of the observation. |
| `approve_external_statistics` | Approve or reject reviewed external observations. | Approver cannot be creator/submitter or reviewer. |
| `view_external_statistics` | View approved external statistical observations and permitted comparison metadata. | Read-only; should not expose draft/rejected observations or grant research respondent access. |

## Separation-of-duties model to take to VDC approval

The following is a workflow separation proposal, not a role assignment:

1. **Study administration:** configure studies, instruments, questionnaires and assignments.
2. **Field collection:** collect only assigned interviews, using an approved device and valid consent.
3. **Quality review:** a different officer reviews submitted records and records corrections.
4. **Independent verification:** a different officer verifies data quality and evidence.
5. **Findings approval:** a separate authorised officer approves or rejects findings.
6. **Disclosure review:** a qualified independent reviewer checks aggregate disclosure risk.
7. **Publication:** a separate authorised officer publishes only after approval and disclosure review.
8. **Restricted identity access:** separately authorised, purpose-limited and audited.
9. **Audit:** read-only inspection of immutable history.
10. **Device administration:** controlled approval/revocation, separate from proof verification.

External statistics use a similar prepare → review → approve sequence, with the creator/submitter, reviewer and approver separated.

## Assignment status

| Item | Status |
|---|---|
| Fourteen candidate codes inventoried from source drafts | <strong>Completed — source review</strong> |
| Existing 26 Preview permission definitions preserved | <strong>Confirmed — read-only inspection</strong> |
| Research role-permission links in Preview | <strong>Zero observed</strong> |
| VDC-approved role-to-permission matrix | <strong>Not yet approved</strong> |
| Any actual role assignments or grants | <strong>None created</strong> |

Do not assume that Secretary General, Chairperson, Treasurer, Auditor, Organisers or any other existing VDC role automatically receives a research permission. The VDC must explicitly approve a role matrix, and the matrix must preserve separation of duties and the existing governance constitution.

## Acceptance tests required before role mapping

- No unauthorised or inactive user can exercise any research capability.
- Each permission is scoped to the user's active VDC and active/date-valid role assignment.
- A user cannot access another VDC's records by guessing UUIDs or supplying another VDC ID.
- Collectors can access only their assigned work and cannot inspect private identity records.
- Restricted identity access requires a dedicated permission, a purpose and an immutable audit event.
- Review, verification, approval, disclosure review and publication reject prohibited self-actions and role-overlap combinations.
- Audit access cannot mutate event history or create fabricated events.
- Device administration cannot verify proof, bypass revocation or release cryptographic keys.
- Aggregate viewers cannot see respondent-level or restricted information.
- External-statistics viewers cannot read draft/rejected observations or change source records.
- All permission grants and revocations are effective immediately and are tested for stale sessions/cached authorisation.



## Additive permission-catalogue migration preparation

A reviewable migration now exists at `supabase/migrations/202612080001_research_permissions_catalog.sql`. It inserts the 14 candidate Research permission definitions only, uses conflict-safe insertion, and verifies that any pre-existing definition matches the expected name and description. It intentionally creates no role mappings, member assignments, VDC grants or records. The migration is executed only in disposable CI databases; it has not been applied to the hosted Preview or production project. Role-to-permission mapping remains blocked pending an explicit VDC-approved authority matrix.

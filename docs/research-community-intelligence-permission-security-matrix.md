# Research module — permission and workflow security matrix

**Status:** Design draft for review; not approved for production deployment.  
**Branch:** `feature/research-community-intelligence-foundation`  
**Role assignment:** Deliberately blank. No role is granted a research permission by this work.

## 1. Existing integration points confirmed

The Preview database already contains:

- `public.vdcs` as the tenant/VDC parent table.
- `public.members`, `public.user_accounts`, `public.member_role_assignments`, `public.roles`, `public.role_permissions` and `public.permissions`.
- `public.has_vdc_permission(permission_code, target_vdc_id)`, which checks active account, approved membership, VDC membership, active role assignment, date validity and role permission.
- `public.get_my_vdc_permissions(target_vdc_id)` for the user's effective permission list.

The research design reuses this permission engine. It does not create duplicate member, user, role or VDC tables.

## 2. Permission capability matrix

| Permission | Intended capability | Data boundary |
|---|---|---|
| `manage_research` | Configure studies, instruments, questionnaire versions, rules and field assignments | Only the VDC for which the permission is held |
| `collect_research` | Conduct and submit assigned interviews; edit own draft/returned work | Only assigned interviews; never unrestricted respondent identity |
| `review_research` | Review submitted records and return them with reasons | VDC submissions; no final approval or publication |
| `verify_research` | Independently verify evidence and data quality | VDC submissions; cannot approve own work |
| `approve_research_findings` | Approve verified findings for official use | Findings only; cannot publish |
| `publish_research_statistics` | Publish approved, disclosure-reviewed aggregate snapshots | Aggregates only; never raw respondent records |
| `view_research_aggregates` | View approved/published aggregate results | Aggregate data only |
| `view_restricted_research` | Access restricted respondent identity/contact records | Explicitly authorised VDC only; access must be logged |
| `audit_research_history` | Inspect lifecycle and access history | Audit events; does not imply identity-data access |

No default role mapping is proposed. A future role-mapping proposal must be reviewed separately and must not bundle identity access into ordinary collection or aggregate viewing.

## 3. Required workflow controls

| Transition | Required authority | Mandatory control |
|---|---|---|
| Draft → Submitted | Assigned enumerator with `collect_research` | Consent, required-field and version checks; idempotent client submission ID |
| Submitted → Under review | `review_research` | Reviewer cannot be the submitting enumerator |
| Under review → Returned | `review_research` | Written correction reason; preserve prior submission |
| Under review → Verified | `verify_research` | Verifier must be independent of enumerator and reviewer |
| Verified → Approved | `approve_research_findings` | Approver cannot be the preparer or verifier where the same person created the finding |
| Approved → Published | `publish_research_statistics` | Separate publication decision; disclosure review and small-cell suppression |
| Any permitted stage → Withdrawn | Study policy and authorised RPC | Preserve event history; apply withdrawal/retention rules |

The database must reject skipped stages, self-review, self-verification and self-approval. Returning an item must never overwrite or erase earlier review events.

## 4. Table access model

| Data class | Direct authenticated access | Required control |
|---|---|---|
| Study and instrument configuration | Permission-gated | `manage_research` plus VDC RLS |
| Assignments | Manager sees VDC assignments; enumerator sees own | `manage_research` / assigned user with `collect_research` |
| Interview metadata | Assigned enumerator and authorised reviewers | VDC scope plus assignment ownership |
| Responses | Assigned enumerator and authorised review/verification roles | VDC scope, interview ownership, sensitive-field restrictions |
| Respondent identity/contact | No direct authenticated table grant in draft | Audited security-definer RPC; `view_restricted_research` and purpose logging |
| Review history | Read by reviewer/verifier/approver/auditor; append only | No update/delete grant |
| Findings | Draft and review workflow only | Enforced lifecycle RPCs |
| Aggregate snapshots | Approved/published aggregates for aggregate viewers | Disclosure review, denominator, methodology and publication gate |
| Access history | Audit permission | Append only |

## 5. Critical implementation gates before any deployment

The SQL in `docs/sql-drafts/research-community-intelligence-schema-draft.sql` is a structural design draft, not a production-ready migration. The following are blockers, not optional enhancements:

1. Replace direct lifecycle writes with narrowly scoped security-definer RPCs. Revoke direct authenticated updates to interview status, review decisions, findings status, approvals and publication fields.
2. Add immutable/append-only triggers for review and access events. Add questionnaire-version immutability after publication or first interview use.
3. Implement respondent creation/linking through audited RPCs only. The private identity table has no direct authenticated table grant in the draft.
4. Add explicit sensitive-response controls. A question marked sensitive must not be exposed by broad response reads to ordinary enumerators or general reviewers.
5. Enforce assignment ownership against the assignment row, not just a client-supplied enumerator ID. Confirm study and instrument eligibility at submission.
6. Add server-side consent checks and withdrawal/retention handling; no consent means no interview submission.
7. Enforce independent review, verification and approval at the database layer, not merely by hiding buttons in the UI.
8. Enforce small-cell suppression and disclosure review server-side before an aggregate can be published.
9. Test all grants and RLS policies using multiple authenticated test users across at least two VDCs, including negative tests for guessed UUIDs and cross-VDC foreign keys.
10. Validate schema privileges, sequences, RPC EXECUTE grants, storage access and any views separately. Views must not accidentally bypass RLS.
11. Confirm the project's current Data API exposure/grant configuration before migration. RLS does not itself grant table privileges, and table grants do not replace RLS.
12. Test offline encryption, device/session key expiry, sign-out wipe, lost-device response, idempotent sync and conflict handling before field use.

## 6. Important limitation of the current draft

The draft SQL establishes a candidate relational structure, composite VDC foreign keys, indexes, RLS scaffolding and a conservative initial grant model. It intentionally does **not** claim to complete the RPC state machine, event immutability, fine-grained sensitive answer access, offline encryption, or the full ethical retention workflow. Those controls must be implemented and tested before a deployable migration is prepared.

## 7. Acceptance test plan

- User from VDC A cannot read, insert, update or link any VDC B row.
- Enumerator sees only assigned work and cannot read private identity data directly.
- Enumerator cannot change a submitted interview or insert a review/approval event.
- Reviewer cannot verify or approve; verifier cannot approve; preparer cannot approve own finding.
- No stage can be skipped, repeated improperly or silently overwritten.
- Questionnaire version cannot change after publication or first use.
- Sensitive responses are inaccessible to roles without explicit restricted access.
- Withdrawal and correction preserve history and respect the study's retention rules.
- No aggregate can publish without approval, denominator/methodology, disclosure review and suppression checks.
- Duplicate offline submissions are idempotent; sync conflicts do not overwrite server revisions.
- All restricted identity reads and exports create an audit event.

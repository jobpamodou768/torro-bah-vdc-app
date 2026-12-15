# Data Protection and Storage Acceptance Plan

Status: planned; no hosted runtime acceptance claimed.
Baseline: current read-only Preview schema/policy review, 15 December 2026.
Scope: disposable synthetic VDCs only. Do not use real member photos, personal documents, or financial evidence.

## Safety boundary
- No Preview DDL/DML, uploads, downloads, or policy changes during this acceptance test.
- Use an isolated PostgreSQL/Auth fixture for local policy logic where possible.
- Hosted Auth/JWT/PostgREST/Storage tests require explicit authorisation for a disposable synthetic Preview tenant.
- Do not use service-role credentials to represent an ordinary authenticated user.

## Synthetic identities and tenants
Create two synthetic VDCs and active approved users with:
- Secretary General / document manager in VDC A;
- Chairperson / broad document viewer in VDC A;
- ordinary approved member in VDC A;
- Treasurer, Secretary General verifier, Chairperson approver, Auditor, Assistant Treasurer in VDC A;
- ordinary approved member and document manager in VDC B;
- unauthenticated/anonymous caller.

All records and object names must be synthetic and clearly labelled.

## Storage and document test matrix

| Test | Expected result |
|---|---|
| Approved VDC A member reads VDC A constitution, code of conduct, governance policy, resolution and disciplinary procedure | Allow read-only |
| Same member inserts/updates/deletes document metadata without relevant permission | Deny |
| Same member reads VDC A confidential correspondence, meeting minutes, project records or general records without view_documents | Deny |
| VDC A Chairperson reads VDC A registered documents with view_documents | Allow |
| VDC A Secretary General manages document upload workflow with manage_documents | Allow only within VDC A |
| VDC A user guesses VDC B document object path | Deny |
| VDC A user reads unregistered object in vdc-documents | Deny |
| User uploads an object with mismatched VDC/category/uploader path | Deny |
| User registers object owned by a different uploader | Deny |
| Document links to payment request or financial transaction in another VDC | Deny |
| Financial evidence read by Treasurer/Assistant Treasurer without matching financial evidence permission | Deny |
| Financial evidence read by permitted finance approver/auditor/manager | Allow only within assigned VDC and applicable policy |
| Registered document metadata UPDATE or DELETE | Deny; immutable-document trigger |
| Delete underlying object while a document row references it | Deny |
| Delete unregistered, own object without manage_documents | Deny |
| Member-photo upload/update/delete without VDC-scoped manage_members | Deny |
| Member-photo read without VDC-scoped view_members | Deny |
| VDC A manager accesses VDC B member-photo path | Deny |

## Membership and report privacy tests
- Member can read own member record while account is active; cannot enumerate another VDC's members.
- view_members is scoped to the matching VDC.
- Membership application reads are limited to applicant/submitting user or authorised VDC member-management/approval roles.
- Membership verification records are visible only to authorised approvers in the matching VDC.
- Standard officer reports require view_reports; confidential reports are additionally limited to creator, Secretary General, Chairperson and Auditor according to current policy.
- Report-event reads must match parent report ID and VDC, and inherit its report permission/confidentiality boundary.

## Evidence required for acceptance
- Exact Preview schema and policy baseline hash.
- Per-test authenticated JWT subject, active VDC role, object/document ID, operation, expected and actual result.
- Positive and negative cases for both VDCs.
- No service-role bypass in user-facing tests.
- No real personal data in fixtures or logs.
- Successful repeatable CI run plus separate hosted Auth/Storage acceptance report.
- Record any policy mismatch as a defect; do not weaken policy to make tests pass.

## Open design question
The current document model uses category-based access and has no per-document confidentiality field. Broad view_documents permission currently appears only on Chairperson in the Preview role catalogue. Before granting it to additional roles, decide whether to add explicit document classification and role-specific access rules.

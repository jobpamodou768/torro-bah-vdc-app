# Security remediation batch — 16 December 2026

## Scope and deployment boundary

This branch contains two reviewed SQL remediation proposals. They are intentionally **not applied** to either hosted Supabase project. The migrations must be tested in disposable PostgreSQL/Supabase environments, reviewed, and deployed to the correct project only after acceptance.

## Included

1. `202612160001_enforce_independent_financial_limit_officers.sql`
   - Requires the officer recording a financial approval limit to differ from the approving Chairperson.
   - Uses a validated check constraint; does not rewrite existing records.
   - Initial live inspection found zero existing approval-limit rows in the main project.

2. `docs/preview-migrations/202612160002_require_officer_report_clarification_reason.sql` (Preview-only; intentionally outside the main migration chain)
   - Requires a non-empty explanation for Secretary General or Chairperson clarification requests.
   - Preserves same-author exclusion, VDC membership validation, the Secretary General first-review step, Chairperson second-review step, and reviewer independence.
   - Target is the secondary Preview project, subject to confirming migration history and schema compatibility.

## Remaining security and governance decisions (not changed in this batch)

These findings remain visible release gates; this branch deliberately does not broaden access or invent VDC authority:

1. **Research device approval permission:** `manage_research_devices` has no standard role mapping in Preview, while device registration/key-rotation decisions require it. Do not grant it to the Secretary General, Chairperson, or another role by assumption. Define a VDC-approved delegation/permission route and test it before enabling real device onboarding.
2. **Finance account-detail visibility:** the Secretary General's `verify_payments` permission is not currently included in the read policies for the bank-account and cashbook tables. This may obstruct full transaction verification, but adding access would expand visibility. Confirm the intended minimum account fields and VDC authority before changing the policies.
3. **Participant withdrawal identity:** the research withdrawal RPC checks consent and enumerator/fieldwork authority, but does not itself prove that the participant, guardian, or authorised representative is the person requesting withdrawal. Define a documented identity/authority confirmation and audit trail before live participant data is used.
4. **Public card-verification privacy:** the public verifier is intentionally retained for QR checks and returns a limited identity payload. Confirm the exact fields that should be publicly visible (especially member name and membership number) through a privacy review; do not silently disable the public verification route or broaden its response.

No permission mapping, bank-account read policy, participant identity claim, or public-verifier response was changed in this remediation batch.

## Financial approval-limit separation regression

An isolated PostgreSQL test now applies the proposed main-project constraint to a disposable fixture. It verifies that a valid distinct recorder/approver pair is preserved, the same account cannot fill both fields, and a separate pair remains accepted. The hosted main database has not been modified.

## Preview membership-card QR token migration

The Preview project has a separate card schema from the main project. The proposed Preview-only migration now aligns its token handling with the established main-project pattern:

- New issuance creates a 32-byte cryptographically random token (64 lowercase hexadecimal characters).
- Only the SHA-256 digest is stored in `membership_card_issues.token_hash`; the legacy UUID column is set to NULL for new cards.
- The raw token is returned once by the issuance RPC so the client can generate the QR.
- Existing UUID cards remain verifiable through a compatibility branch. They are not invalidated by the migration.
- The card-details RPC exposes a legacy QR token only to a VDC membership manager and only while that legacy card remains active. Audit-only access receives metadata without the QR token. New hashed-token cards never expose their token through card-detail/history RPCs.
- The active Preview client renders and offers printing when it has the one-time token or an eligible active legacy token. For new hashed cards, a later reprint requires a formal replacement/reissue with a written reason. If QR generation fails after issuance, the client clearly reports that partial outcome and does not offer printing.
- The public verifier supports both legacy UUID and new hashed tokens, retaining its current limited verification response.

The migration and application change are still proposals on the draft branch. No hosted Preview migration has been applied and no existing card has been altered.

## Required acceptance tests

### Financial approval limits
- Separate recorder and Chairperson succeeds.
- Same account as recorder and approver is rejected by the database constraint.
- A different VDC's officer cannot create a limit.
- Existing immutability and Chairperson authority checks remain effective.
- No finance transaction, ledger or account records are changed by the migration.

### Officer reports
- Empty/whitespace clarification comments are rejected for both reviewers.
- Non-empty clarification comments are stored in the correct reviewer note field and event history.
- Secretary General review still precedes Chairperson acknowledgement.
- Same user cannot author and review, or perform both review stages.
- Cross-VDC report access remains denied.

### Membership-card QR security
- Existing UUID card verifies before and after migration; it becomes NOT VALID only after formal replacement.
- New issue returns a 64-character token generated from 32 random bytes.
- Database stores only the 32-byte SHA-256 hash for new cards; plaintext UUID token column remains NULL.
- New token verifies successfully; invalid token returns no card.
- Secretary General can view/reprint an active legacy card, but cannot retrieve a new hashed token after the one-time issuance response.
- Auditor can view permitted metadata but receives no QR token.
- Users without the required VDC permission and users from another VDC are denied.
- Reissue requires a written reason and supersedes the previous active card.
- Client does not offer printing when no QR credential is available and reports QR-generation failure honestly.

### Release gates
- Verify exact project migration history before applying the main migration or either Preview-only proposal.
- Run tests against disposable databases with synthetic users/VDCs only.
- Complete hosted authenticated JWT/PostgREST/RLS acceptance and cross-VDC tests.
- Obtain independent review.
- Keep finance runtime PR #186 draft and unmerged until all gates pass.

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


## Follow-up review — finance verification and participant withdrawal

### Finance verification: preserve separation while supplying the minimum evidence

A read-only review of the main NEXUS policies and Preview client confirms:

- `financial_payment_requests` SELECT policy explicitly includes `verify_payments`. The Secretary General can read the request fields used by that workflow (request title/number, amount, dates, purpose, budget reference, requester, and decision history) and can record verification through the dedicated RPC. This does not require access to bank account numbers or cashbook master records.
- `financial_transactions` and the transaction approval/posting history also include `verify_payments` in their read policies. The bank-account and cashbook master-table SELECT policies intentionally do not.
- The current Preview transaction UI attempts to obtain safe account labels through `get_financial_account_labels` and otherwise has incomplete account context for a verifier. Do not solve this by granting direct table access to all bank/cashbook columns.

**Recommended remediation (not implemented):** provide a narrowly scoped, VDC-filtered, read-only RPC/view for transaction reviewers that returns only account type, account display name, institution label where applicable, currency, and active/inactive status. It must not return account numbers, credentials, balances, or unrelated account metadata. Enforce `verify_payments` (and existing authorised approval/audit roles as appropriate), same-VDC filtering, and tests proving that Treasurer write access is unchanged and cross-VDC access is denied. The Secretary General remains unable to create, approve, reject, or post merely by receiving this display metadata.

### Participant withdrawal: identity and authority confirmation

The Preview withdrawal RPC currently verifies that the consent exists and is active, constrains ordinary enumerators to their own currently assigned fieldwork record, and records the withdrawal scope/channel in an event. It does **not** independently establish that the person communicating the request is the participant, guardian, or authorised representative. The `p_channel` value is a channel label, not proof of identity or authority.

**Required protocol before live fieldwork:**

1. Accept withdrawal through accessible channels (in person, written, verbal, or an approved accessible format); do not make a government ID or smartphone a universal prerequisite.
2. The receiving trained enumerator records only a pseudonymous participant reference, request date/time, requested scope, channel, and a minimal verification method/basis. Do not put names, identity-document numbers, phone numbers, or sensitive evidence into general event JSON.
3. For a participant's own request, record how the participant was reasonably matched to the study record using the approved consent protocol. For a guardian or representative, record the relationship/authority basis and the protocol-approved check; for minors or participants needing supported decision-making, follow the approved ethics/consent protocol.
4. A designated VDC research-governance manager reviews the attestation when the claimant is not the participant, when authority is uncertain, or when the request is received outside the assigned enumerator's active fieldwork. Keep the decision and rationale in a restricted audit trail.
5. Make withdrawal effective promptly for future collection once the request is reasonably authenticated; do not delay cessation while a secondary review is pending. Handle already-collected data according to the consent form, ethics approval, law, and the participant's selected scope; do not promise deletion where anonymisation, aggregation, or legal retention prevents it.
6. Record who received the request, who confirmed authority (if a second review was needed), the method, timestamps, scope, and outcome. Do not store copies of identity documents unless the approved protocol specifically requires them and defines restricted retention/deletion.

**Technical gate (not implemented):** add a structured withdrawal-attestation workflow with explicit `received_by`, claimant type, verification method/basis, and (where required) `confirmed_by`/decision fields. Keep sensitive evidence outside broadly readable research tables; use a restricted reference if evidence must be retained. The database must prevent an enumerator from claiming to have independently verified a guardian/representative merely by selecting that channel. Add isolated tests for participant, guardian, representative, unverified claimant, expired enumerator assignment, post-fieldwork request, manager override, duplicate withdrawal, and cross-VDC denial.

No hosted policies, permissions, research records, or consent records were changed during this follow-up review.

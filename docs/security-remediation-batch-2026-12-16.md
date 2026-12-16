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


## Follow-up review — public card verification and research-device authority

### Public membership-card QR verification

The two hosted projects expose different verifier payloads:

- **Main NEXUS:** anonymous execution is enabled for `verify_vdc_membership_card(text)`. The verifier checks the supplied token against a SHA-256 digest and returns VDC name, member name, membership number, membership status, card serial, issue timestamp, and a status that distinguishes `REPLACED`, `REVOKED`, `MEMBER_NOT_APPROVED`, and `VALID`.
- **Preview:** anonymous execution is enabled for the same function name, but it checks a legacy UUID token against the stored UUID column and returns card serial, VDC name, member name, membership number, a binary `VALID`/`NOT VALID` result, and issue timestamp. The proposed Preview QR migration preserves legacy verification and adds hash verification for newly issued cards.

The strong hashed token in Main protects against guessing, but it is still a bearer credential: anyone who photographs, copies, or forwards the QR can query the response. The public endpoint therefore exposes personal membership data to whoever obtains the card QR. The current Main response is more revealing than Preview because it exposes detailed membership status reasons.

**Recommended privacy-minimised response (not implemented):**

1. For a valid card, return only a generic `VALID` result, VDC name, and the member display name if the VDC explicitly decides that name is necessary for physical card checking. Prefer not to return the full membership number, internal membership status, or exact issue timestamp.
2. For any invalid, revoked, replaced, expired, or non-approved case, return one generic `NOT VALID` result. Do not disclose the reason, member status, or whether a matching member record exists.
3. Keep card serial optional; if retained, consider a non-sensitive public serial or short suffix. Never return internal row IDs, token hashes, raw tokens, private contact details, date of birth, addresses, or other member profile fields.
4. Keep the QR token high-entropy, stored as a hash, and rotate/reissue on suspected exposure. Add rate limiting/abuse monitoring at the API or edge layer without making the verifier unusable for legitimate offline/poor-connectivity checks.
5. Confirm the intended public fields through a recorded VDC privacy decision and test both anonymous and authenticated calls, including invalid tokens and cross-VDC attempts.

Do not simply revoke anonymous execution: the public verifier is a legitimate card-authenticity feature. Reduce the returned data while retaining verification. No verifier function, grant, token, or membership record was changed in this review.

### Research-device approval authority

The Preview database confirms `manage_research_devices` exists in the permission catalogue but has **no standard role mapping**. Both `research_decide_device_registration` and `research_decide_device_key_rotation` require this exact VDC-scoped permission through `has_vdc_permission`. The helper requires an active account, approved member, active role assignment in the same VDC, active role, and a matching role-permission row. There is no custom per-user permission bypass in this check. This is why device decisions currently fail closed for ordinary standard roles.

The existing research-governance authority workflow is not a ready-made device grant: its proposal/decision functions create a fixed `record_research_admin_decision` authority. It cannot safely be repurposed as a device-management capability without changing its action model and tests. Its current `manage_delegations` permission is held by Secretary General and Chairperson, and its decision function prevents the proposer and delegate from approving their own proposal.

**Recommended device-authority route (not implemented):**

1. Secretary General records a formal VDC resolution/proposal identifying the named officer/member, exact VDC, purpose, scope (registration decisions, key rotation, revocation), start/end dates, and operational safeguards. The proposal itself grants no access.
2. Chairperson independently endorses the resolution under the VDC's approved governance process. If the Chairperson is the proposed delegate or proposer, require another authorised independent VDC approval path rather than self-approval.
3. The platform records the approved resolution reference and creates a narrowly scoped, time-limited capability for the named account and VDC. Do not grant the permission to an entire role by default.
4. The database decision functions must check that active capability on every decision, confirm the device belongs to the same VDC and approved active fieldwork assignment, block self-approval, require proof verification, and log every approval/rejection/revocation and reason.
5. Expiry or revocation immediately blocks new device decisions. Existing approved devices remain subject to separate revocation/incident controls; expiry of an officer's authority must not silently delete research records or erase event history.
6. Test separation of duties, VDC isolation, expiry, revocation, role changes, inactive accounts, compromised devices, key rotation, and the case where no eligible independent approver exists. Until this is built and approved, device registration/key rotation stays blocked for roles without the explicit permission.

**Governance rule:** no continuity override, administrator shortcut, or platform-owner intervention may substitute for the VDC's own approval. If no authorised approver is available, the request remains pending; it is not auto-approved.

No role mapping, user-specific grant, device state, or hosted database policy was changed during this review.


## Consolidated security release-gate register — 16 December 2026

This register separates completed local/CI evidence from items that still require hosted authentication, governance decisions, or independent review. A green GitHub workflow is not proof that the hosted Supabase Auth/JWT/PostgREST/RLS boundary has been accepted.

### Automated evidence

- **PR #186 — finance runtime verification:** latest PR head observed during this register update: `6c4086c24537a17f5b209a1a1e4845b586784ebb`. All 11 associated workflow runs returned completed/success, including Finance security regression tests, CodeQL, migration guard, public membership-card privacy regression, account provisioning and research checks. The PR remains open and draft. Its disposable PostgreSQL tests are useful evidence, but do not replace hosted Auth/JWT/PostgREST/RLS acceptance.
- **PR #187 — security remediation batch:** latest head observed: `50a9fb6a33b744ae4026f8d9b6a414117d5ed4f4`. The membership-card QR token security workflow, security remediation SQL regressions, migration-version guard, trigger privilege guard, account provisioning and other completed checks returned success. At the time of this register, Research project creation release checks and CodeQL were still in progress. Recheck those runs before treating CI as fully green. PR remains open and draft.

### Release gates and disposition

| Gate | Current status | Required closure evidence |
|---|---|---|
| Hosted Auth/JWT/PostgREST/RLS acceptance | **Open — not run** | Authenticated test identities in an isolated hosted environment; test role claims, RLS branches, VDC isolation, RPC grants and direct-table denial. Do not create a paid/hourly branch without explicit budget approval. |
| Independent security review | **Open** | Reviewer other than the implementation author inspects migrations, function ACLs, RLS behavior, QR flow, finance controls and test evidence; record findings and disposition. |
| PR #186 finance runtime verification | **CI passed; hosted gate open** | Reconcile latest schema/contract with hosted project, complete hosted JWT/PostgREST tests, independent review, then decide merge separately. Keep draft meanwhile. |
| PR #187 remediation regression CI | **Partially passed; two workflows were in progress at register time** | Confirm CodeQL and Research project creation workflow complete successfully on exact current head; rerun only failed jobs if necessary. |
| Migration target and history | **Open** | Confirm main migration chain against Main NEXUS project; confirm Preview-only SQL against the designated Preview schema and migration history; verify no duplicate or drifted migration. Never apply Preview-only SQL to Main. |
| Finance approval-limit separation | **Code + isolated regression prepared; hosted migration not applied** | Independent review, hosted test on disposable/approved environment, validate existing rows, then controlled deployment decision. |
| Preview officer-report clarification reason | **Preview-only proposal; not applied** | Verify exact deployed function signature, ACLs, callers and UI behavior; run isolated regression and hosted Preview acceptance before applying. |
| Preview membership-card token hardening | **Preview-only proposal; CI passed; not applied** | Verify client compatibility and migration target; test old UUID cards, new hashed tokens, issuance/print/reissue, audit-only access and verifier; then controlled Preview deployment. |
| Public QR verifier privacy | **Reviewed; data-minimisation change still open** | Approve public response fields through VDC privacy decision; use generic invalid response and minimal valid payload; implement and test both Main and Preview without breaking public QR checks. |
| Research-device authority | **Governance route documented; no grants** | Build narrowly scoped, named-account, VDC-specific, time-limited capability based on recorded VDC resolution and independent approval; isolated tests for expiry/revocation, self-approval and cross-VDC denial. |
| Participant withdrawal attestation | **Protocol documented; technical workflow open** | Implement minimal claimant/authority attestation and restricted audit fields; test participant, guardian/representative, uncertain claimant, expired assignment, post-fieldwork, manager override and cross-VDC cases. |
| Secretary General account-label visibility | **Design recommendation open** | If confirmed as a workflow need, implement narrow read-only same-VDC account-label RPC; do not grant broad bank/cashbook table access. Test no balances/account numbers/secrets, no writes and cross-VDC denial. |
| Leaked-password protection | **Plan/configuration dependent; not enabled** | Check actual Supabase plan and dashboard setting. Do not infer plan from warnings or spend money solely to clear a warning; if unavailable on current plan, document residual risk and enforce strong password policy available on that plan. |

### Deployment rule

No PR merge, hosted migration, permission mapping, or production deployment is authorised by this register. Each gate must have its own evidence and approval. If hosted testing would incur a charge, stop before creating the resource and obtain explicit budget approval. A failed or unavailable gate remains visibly open; it must not be marked complete by inference.


### CI status addendum — after register commit

- PR #187 code/test commit `50a9fb6a33b744ae4026f8d9b6a414117d5ed4f4`: the Research project creation release checks subsequently completed successfully. The Membership card QR token security and Security remediation SQL regressions also completed successfully, as did the other completed checks. CodeQL was still in progress at the latest poll; do not mark PR #187 CI fully green until CodeQL completes successfully.
- The latest PR #187 head is now documentation-only commit `bc2571ca3e69c01ecbfe6a4f37d2f26232a07385`. The commit diff confirms only `docs/security-remediation-batch-2026-12-16.md` changed. No workflow run was returned for this docs-only commit. The code/test evidence above therefore refers to the immediately preceding code commit, not a fresh rerun on the documentation commit.
- PR #186 head `6c4086c24537a17f5b209a1a1e4845b586784ebb`: all 11 associated workflow runs were confirmed completed successfully, including Finance security regression tests and CodeQL. Hosted Auth/JWT/PostgREST/RLS acceptance and independent review remain open.


### Public QR response minimisation — Preview proposal added

A follow-on Preview-only migration, `docs/preview-migrations/202612160004_minimise_public_membership_card_verification_response.sql`, now replaces the public verifier response with a single `verification_status` field. It returns `VALID` only when the matching active card belongs to an approved member; malformed, unknown, superseded, revoked, or non-approved credentials return the same `NOT VALID` response. The function retains anonymous execution for the intended public QR check, uses a fixed empty search path, and does not return member name, membership number, VDC, card serial, internal status, or issue date.

The Preview client was updated to show only the validity result and a generic next-step message. Its cache reference is now `app-v80.js?v=134`. The isolated membership-card runtime test applies migration 003 then 004 and checks legacy/new-token verification, generic unknown-token behavior, validity-only function result, and existing card-token access controls. Static tests assert the client no longer reads public membership details.

**Status:** code and isolated regression added to the remediation branch; not applied to hosted Preview or Main. Main NEXUS still needs its own separately reviewed migration and client compatibility check. Public QR verification remains enabled; no tokens or member records were changed.


### Follow-up — Secretary General finance account-label visibility

The Preview database already contains `get_financial_account_labels(uuid)`, a SECURITY DEFINER, fixed-empty-search-path, read-only RPC. It returns VDC-filtered account type, account ID, display label, institution label, currency, active status and cashbook purpose. It does not return account numbers, credentials or balances, and its caller must already hold an approved finance permission. The existing permission list omitted `verify_payments`, despite that being the Secretary General's assigned verification permission.

A Preview-only proposal is now added at `docs/preview-migrations/202612160005_allow_secretary_financial_account_labels.sql`. It preserves the function signature and existing ACL, adds only `verify_payments` to the existing permission gate, and retains same-VDC filters and read-only behavior. A Node static regression and dedicated workflow were added. This does not grant access to the bank-account or cashbook base tables and does not add any posting, approval or write permission.

**Status:** proposal and static regression committed to PR #187; not applied to hosted Preview. Before applying, confirm the current deployed function definition/signature and ACL, run authenticated Preview tests for Secretary General, Treasurer, Chairperson, Auditor and a second VDC, and verify the Secretary General can see only labels for the assigned VDC. No financial data or permissions were changed.

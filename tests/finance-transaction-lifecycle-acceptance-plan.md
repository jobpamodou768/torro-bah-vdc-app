# Finance transaction lifecycle acceptance record

Date: 15 December 2026  
Branch: `finance/runtime-verification-mainline`  
Pull request: #186 — open, draft, unmerged  
Environment: read-only Supabase Preview inspection + disposable PostgreSQL 17 CI  
Safety boundary: no hosted transaction RPCs invoked against existing Preview records; all synthetic runtime fixtures are rolled back; no production financial data changed.

## Current result

**Disposable PostgreSQL 17 finance runtime suite: PASS.**  
**Hosted Supabase Auth/JWT/PostgREST acceptance: NOT RUN — isolated hosted test branch would incur a charge and was not authorised.**  
**Independent review: outstanding.**  
**Release approval: not granted.**

Latest successful full workflow: #49658955432, commit `ce5ea5c5bdc7ddd2747d59dd5c28a0c578ed84cf`.

The workflow exports the current Preview schema, checks the schema contract, restores the application schema into a disposable PostgreSQL 17 database, and runs:
- `tests/finance-transaction-lifecycle-runtime.sql`
- `tests/finance-posting-lifecycle.integration.sql`
- `tests/finance-posting-concurrency-runtime.sh`

The CI job log confirms:
- Finance transaction lifecycle runtime: PASS; synthetic local fixture rolled back.
- Synthetic posting lifecycle: PASS.
- Two-session concurrent posting: PASS; one success, one guarded rejection, exactly one ledger entry, posting record and posted receipt.
- Schema restore smoke test: PASS.

## Runtime coverage demonstrated

Using the restored Preview application schema and synthetic identities, VDCs, accounts and transactions:

- Creator submission, Secretary General verification, Chairperson approval and eligible posting.
- Creator/verifier/approver separation and pre-approval posting denial.
- Assistant Treasurer fallback denied while a distinct eligible Treasurer exists, and permitted when no distinct eligible Treasurer remains.
- Duplicate posting rejection.
- Valid delegated approval and delegated rejection; audit record includes delegated actor and delegation ID.
- Expired, revoked, wrong-currency and over-limit approval delegations rejected.
- Verification and approval rejections require written reasons; rejected transactions create no ledger or posting rows.
- Posting failure caused by an inactive cashbook leaves the transaction approved and creates no posting or ledger rows.
- Direct authenticated ledger/posting writes denied; ledger update/delete immutability enforced.
- Same-VDC Auditor visibility and cross-VDC Auditor read isolation.
- Lifecycle action receipts and consistency of posted transaction, ledger and posting records.
- Genuine two-session concurrent posting race: exactly one session succeeds and one is rejected; one ledger row, posting row and posted receipt remain.

These are meaningful database runtime tests against the restored schema. They are not proof of the hosted Supabase Auth or PostgREST request path.

## Static schema contract

The schema contract checks the effective Preview definitions for the six finance lifecycle/eligibility functions, including:
- SECURITY DEFINER functions with an empty pinned search_path.
- Required lifecycle sequencing and actor separation.
- Delegation constraints and Assistant Treasurer fallback.
- Finance RLS, unique posting/ledger constraints and immutability triggers.
- Function EXECUTE ACLs and no direct authenticated writes to ledger/posting tables.

The schema-only export is not a data backup. The disposable restore uses minimal local Supabase Auth stubs and synthetic data only.

## Preview security inspection — read-only

The existing Torro Bah Finance Preview project was confirmed active on PostgreSQL 17. Read-only inspection found RLS enabled on all 15 finance-related tables returned by the targeted table review. The legacy `public.delegations` table has RLS enabled but no policies; its intended use and direct-access posture should remain under review rather than adding broad policies.

### SECURITY DEFINER RPC review

Supabase reports 74 SECURITY DEFINER functions executable by authenticated users. A targeted catalog review found that the inspected SECURITY DEFINER functions have an empty pinned `search_path`; this is a positive hardening measure. The main finance lifecycle RPCs inspected derive the acting identity from `auth.uid()` and apply VDC-specific permission checks before changing transaction state. The read helper functions also apply finance permission checks before returning account or actor labels.

A broader read-only catalog scan covered 112 SECURITY DEFINER functions in the public schema:
- 74 are executable by `authenticated`.
- 1 is executable by `anon` (the public membership-card QR verifier, addressed separately above).
- 0 grant EXECUTE to the PostgreSQL `PUBLIC` role.
- 0 lacked a function-level pinned `search_path`; the inspected functions pin it to an empty path.
- 0 authenticated-executable functions matched the simple static pattern for a mutating function without an `auth.uid()` reference.
- 14 authenticated-executable functions did not match the small set of named permission-helper strings used by the scan. This is a heuristic flag only, not proof that they lack authorisation; several use explicit VDC membership, ownership, role, authority or delegation checks instead.

Targeted body inspection confirmed the following examples use explicit controls:
- `post_financial_transaction`: requires a signed-in actor, approved transaction, eligibility through `can_post_financial_transaction`, distinct creator/verifier/approver/poster, and same-VDC active account/currency checks before ledger writes.
- `record_financial_transaction_decision`: requires a signed-in actor, pending-approval state, non-creator approver, prior verification, and validates any delegation before recording a decision.
- `research_governance_record_admin_decision_v2`: requires an active approved member of the exact VDC and a currently active, independently approved, action-scoped authority delegated to that actor.
- Officer-report submission/resubmission is restricted to the report creator and a still-active matching VDC role; report review checks active approved VDC membership, separates author from reviewer, and limits decisions to Secretary General / Chairperson workflow stages.
- `can_view_pending_user_account` delegates the access decision to `has_vdc_permission('approve_accounts', ...)`, which resolves the current actor through the permission system.

These checks reduce concern about a blanket privilege failure, but do not substitute for a complete semantic audit of all 74 callable functions and their dependencies. The linter warning remains a review queue, not proof that all 74 functions are exploitable. Do not blanket-revoke EXECUTE or convert every function to SECURITY INVOKER: that could break intended RPCs and trigger functions. Continue function-by-function review of caller identity, VDC scope, permission checks, returned data and grants before changing any ACL.

### Public membership-card verification RPC

The only anon-executable SECURITY DEFINER function found is `public.verify_vdc_membership_card(card_token text)`. It accepts a bearer verification token and is intended to preserve public QR verification. The previously applied migration `20261214050000_minimise_public_membership_card_verification.sql` did not remove `member_name` or `membership_number` from its return contract; read-only inspection confirmed both fields remained exposed. The user approved a reduced disclosure policy: public verification returns only card serial, VDC name, validity status and issue timestamp. It must not return member full name or membership number.

A corrective migration, `20261215210000_reduce_public_membership_card_verification_payload.sql`, and a matching public verification UI update have been added to the development branch only. The migration preserves `anon` and `authenticated` execution, revokes blanket `PUBLIC` execution, retains SECURITY DEFINER with an empty pinned `search_path`, and narrows the return contract to four fields. A disposable PostgreSQL 17 regression workflow checks the field contract, grants, search_path and anonymous response. Workflow #49662084757 completed successfully: synthetic fixture setup, migration application and all privacy assertions passed. The public verification page now renders only VDC name, card serial and issue date alongside the VALID / NOT VALID result. No live Preview deployment or database change has been made.

### Supabase Auth setting

The Supabase security check reports leaked-password protection is disabled. Enabling it is recommended, but this requires a separate authorised Auth configuration change. The setting was not changed during this read-only review.

### RLS-enabled tables with no policies — read-only triage

A fresh catalog query identified 12 public-schema tables with RLS enabled and no policies:
- `delegations`
- `membership_card_issues`
- `membership_categories`
- `research_calculation_draft_chain_heads`
- `research_calculation_draft_quality_receipts`
- `research_calculation_drafts`
- `research_calculation_source_evidence_reviews`
- `research_device_enrolment_challenges`
- `research_device_key_rotation_challenges`
- `research_device_sync_challenges`
- `research_indicator_metadata_rule_sets`
- `test_table`

The inspected table ACLs show only `postgres` and `service_role` have table-level SELECT/INSERT/UPDATE/DELETE grants; no `anon` or `authenticated` table grants were returned for these 12 tables. This means the absence of policies is not, by itself, evidence of client-role exposure. It may be an intentional server-only boundary, especially for research device challenges and internal calculation-chain tables. Keep RLS enabled and do not add broad policies.

Further read-only dependency checks refine the triage:
- `public.delegations` is actively referenced by finance delegation validation and research governance authority functions (`can_use_financial_delegation*`, `validate_financial_delegation`, and research governance authority propose/decide/revoke functions). It is not safe to treat as obsolete. Its service-role-only table grants and no-policy posture may be intentional; retain it and review the SECURITY DEFINER access paths and ownership.
- `public.membership_card_issues` is used by the membership-card issue, history and verification RPCs. No client-role table grants were found; keep the table protected behind the reviewed RPCs.
- `public.membership_categories` had no public-schema function references in this scan. Its intended application usage and need for a server-side lookup should be checked before changing grants or policies.
- `public.test_table` is empty (0 bytes), has only an `id integer` column, and had no public-function references or dependent application objects in the catalog scan beyond its own row type. It appears to be a test artefact, but do not drop it until migration history and repository references are checked and a reviewed cleanup migration is prepared.

No policy, grant or table was changed during this triage.

No settings, policies, functions, keys, user records or financial records were changed during this inspection.

## Remaining release gates

1. Hosted Auth/JWT/PostgREST/RLS acceptance in a disposable synthetic-only Supabase environment. This was not run because the isolated branch has a quoted hourly cost and the user declined it due to lack of a payment card.
2. Independent review of PR #186.
3. Apply and verify the corrective public QR privacy migration in a controlled environment; hosted Preview deployment remains a separate approval gate.
4. Enable leaked-password protection after an authorised settings change.
5. Triage the remaining RLS/no-policy findings outside the finance tables.
6. Recheck all required CI checks and PR state before any release decision.

## Public QR privacy decision

Approved disclosure contract: public QR verification may return only card serial, VDC name, validity status and issue timestamp. It must not disclose member full name or membership number. The public page has been aligned to these four fields. Anonymous verification remains enabled because disabling it would break the intended QR verification journey.

## Safety and release rule

PR #186 must remain open, draft and unmerged until the outstanding gates are resolved. Do not invoke finance RPCs against existing Preview transactions, do not use real VDC financial records as test fixtures, and do not weaken access controls to make a test pass.

### Additional finance and membership RPC review — read-only

Further targeted inspection of the Preview database confirmed:

- Financial delegation use is checked against the exact payment request and VDC; the acting delegate must equal `auth.uid()`, the request must still be pending approval, and the delegation must be active, in date, currency-matched and sufficient for the request amount. The delegating Chairperson and delegated Vice Chairperson are revalidated against active approved membership, active accounts and current role assignments. The referenced approval-limit resolution must cover the delegation amount, currency and effective period.
- The `financial_delegations` table has RLS enabled. Authenticated INSERT requires the current user to be the recorder and have VDC approval permission; SELECT is limited to finance managers, approvers and auditors. UPDATE is permission-scoped and the trigger restricts it to revocation with a written reason while preserving the original delegation terms. No broad policy was added.
- `financial_approval_limits` has RLS enabled and authenticated SELECT/INSERT grants only. INSERT is restricted to the logged-in actor with VDC approval permission. Its trigger binds both recorder and approver to the current actor, validates that actor as an active authorised Chairperson, validates currency and resolution details, and rejects UPDATE/DELETE. A new formal resolution is required to change a limit.
- Payment-request INSERT is scoped to the current requester and VDC create-request permission. A trigger prevents a newly inserted request from claiming prior verification, approval, rejection or payment. Reads are limited by VDC finance workflow permissions. Action receipts are readable by the actor, intended recipient or appropriately authorised finance roles.
- Membership-card detail and history RPCs are authenticated-only and require VDC member-management or audit permission. Card issuance requires member-management permission, approved member status, a photograph and membership number; reissue requires a written reason. The issue table itself remains inaccessible through direct authenticated table grants.
- The inspected delegation and membership-card SECURITY DEFINER functions pin an empty `search_path` and do not grant EXECUTE to PostgreSQL `PUBLIC`.

### Preview migration state check

The current Preview migration history ends at version `20261215200339` (`research_device_enrolment_collect_permission`). It does **not** include `20261215210000_reduce_public_membership_card_verification_payload`. Therefore, the Preview database still has the earlier QR verifier contract that returns member full name and membership number. The corrective migration and UI change exist on this PR branch and their disposable PostgreSQL privacy workflow passed, but the privacy fix is **not yet deployed to Preview**. Keep this as a release-blocking privacy item until separately authorised and verified in a controlled deployment.

No database objects, policies, grants, Auth settings, keys, users, or financial records were changed during this additional review.


### Identity, finance-label and permission-helper RPC review — read-only

Targeted inspection of additional authenticated SECURITY DEFINER helpers found:
- `approve_user_account(uuid)` requires a signed-in actor, blocks self-approval, requires both applicant and approver to belong to the same VDC, requires the applicant's membership to be approved, and checks the actor's VDC-scoped `approve_accounts` permission before activating the account and writing status history.
- `get_financial_account_labels(uuid)` requires sign-in and at least one applicable VDC finance permission before returning bank/cashbook labels. The query is constrained to the supplied VDC.
- `get_financial_actor_labels(uuid,uuid[])` requires sign-in. Finance reviewers can resolve actor labels only within the supplied VDC; other users are limited to actor/recipient identities present in their own VDC action receipts. The returned member rows are also constrained to that VDC and requested IDs.
- `has_vdc_financial_permission`, `has_vdc_permission`, `has_permission`, `has_vdc_role`, `has_active_vdc_role`, and the current-user role/permission list helpers derive the actor from `auth.uid()` and require active accounts, approved membership and current active role assignments scoped to the requested VDC where applicable.
- The inspected functions retain an empty pinned `search_path`; authenticated execution is explicitly granted, with no PostgreSQL `PUBLIC` execute grant in the inspected ACLs.

### Remaining table triage — membership categories and test artefact

Read-only inspection confirmed both `public.membership_categories` and `public.test_table` currently contain zero rows. The category table has columns for category code, name, description and active status; the test table contains only an integer ID. Both remain RLS-enabled with no client-role table grants in the earlier ACL scan. No grants or policies were changed.

Repository code search on the default branch did not find a direct `membership_categories` or `test_table` reference, and the initial migration history does not expose a dedicated migration name for either table. Because the initial Preview schema was installed through generated/batched base-schema migrations, the lack of a search match is not conclusive proof that the category table is unused or that the test table can safely be dropped. Do not drop either table or create client access until the source schema/baseline migration and full app/API usage are traced. For now, preserve both in their existing restricted state.

The Preview migration history still ends at `20261215200339`; the approved QR privacy correction remains branch-only and is not deployed to Preview. This is a confirmed outstanding disclosure issue, not a resolved live-Preview finding.

No database objects, policies, grants, Auth settings, keys, user records or financial records were changed during this review.


### Finance transaction submission and decision RPC review — read-only

Additional body-level review of the legacy payment-request and current transaction lifecycle RPCs found:
- `submit_financial_transaction(uuid)` locks the target transaction row, requires the signed-in user to be its creator, accepts only draft status, requires VDC-scoped `manage_finances`, validates required amount/date/description, checks source and (for transfers) destination currencies are enabled for the same VDC, locks and validates source/destination accounts as active and same-VDC, checks currency matches, and rejects identical source/destination accounts.
- `record_financial_transaction_verification(uuid,text,text)` derives the officer from `auth.uid()`, accepts only verified/rejected decisions, requires a written rejection reason, locks the transaction row, requires pending-verification status, rejects creator self-verification, checks VDC `verify_payments` permission, and prevents a second verification decision.
- `record_financial_approval(uuid,text,text,text,uuid)` locks the payment-request row, rejects requester self-approval, requires a written rejection reason, separates verification from final approval, blocks the verifier from final approval, requires the appropriate VDC approval/rejection permission, validates any delegation against the exact request and action, and requires a current approval limit for non-delegated approval.
- These inspected paths use transaction-row locking before lifecycle transitions, reducing duplicate concurrent decisions. They remain SECURITY DEFINER with empty pinned `search_path` and explicit authenticated execution. The isolated PostgreSQL lifecycle/concurrency workflow remains the source of the executed behavioral evidence; this hosted review was read-only and did not invoke these RPCs.

The older payment-request approval path and the current financial-transaction lifecycle are distinct database workflows. Do not infer that one has been removed merely because the other is used by the newer runtime tests; retain both until their application usage and migration-controlled deprecation are established. No grants or workflow states were changed.


### Research governance authority, device approval and participant-consent RPC review — read-only

Further targeted inspection of authenticated SECURITY DEFINER RPCs found:

- `research_governance_authority_propose` requires the signed-in actor to hold VDC-scoped `manage_delegations`, prohibits self-delegation, requires a named authority reference, basis, decision scope and bounded effective dates, and records a proposal event.
- `research_governance_authority_decide` requires the same VDC-scoped permission, locks a pending authority row, prevents the proposer and proposed delegate from approving/rejecting it, and records the decision and rejection reason. The separate administrator-decision RPC requires the acting delegate to be an active, approved member of the exact VDC and the authority to be active, independently approved, action-scoped and within its effective dates.
- `research_governance_authority_revoke` requires VDC-scoped delegation-management permission and a written reason, revokes only an active authority in the supplied VDC, and records the event.
- Device registration and key-rotation decisions require VDC-scoped `manage_research_devices`, lock the exact device/key rows, reject self-approval, require verified device/key proof before approval, and record decision events. Device activation additionally requires a current approved study, approved instrument, active enumerator assignment and current fieldwork authorisation.
- `research_record_participant_consent` requires a signed-in actor, an exact current fieldwork authorisation, approved study and instrument digest, matching consent protocol reference, and either current enumerator assignment or the VDC assignment-management permission. It records a pseudonymous participant reference, consent version/method/decision, actor and event; an advisory transaction lock prevents duplicate active agreed-consent records for the same VDC/study/reference.
- `research_withdraw_participant_consent` locks the exact consent record and records withdrawal scope, channel, actor and event. An enumerator without assignment-management permission may withdraw only a record they personally recorded and only while their assignment and fieldwork authorisation remain current; an authorised VDC assignment manager can record withdrawal for another enumerator's record or after fieldwork closes.

Control boundary / operational follow-up:
- These consent RPCs record an authorised enumerator's or governance manager's attestation; the database cannot independently prove that the participant/guardian personally gave or withdrew consent. Field procedures must therefore verify the participant's identity/authority and preserve the source consent evidence under the approved privacy rules. The channel/scope values are recorded metadata, not cryptographic proof of the participant's request.
- The authority proposal path does not itself require the proposed delegate to be an active VDC member at proposal/approval time. The actual administrative-decision RPC rechecks active approved membership at use time, so a non-member cannot exercise the capability; nevertheless, validating the proposed delegate at approval time may improve governance clarity and should be assessed before any schema/function change.
- This review inspected function bodies only; no consent, authority or device RPC was executed against Preview records. No device permissions, collection access, VDC approvals, authority records or consent records were created or changed.

The inspected functions retain SECURITY DEFINER with an empty pinned `search_path`; authenticated execution is explicit and the broader catalog scan found no PostgreSQL `PUBLIC` execute grant. These findings are body-level static review, not hosted Auth/JWT/PostgREST runtime acceptance.


### Research study, instrument and fieldwork approval RPC review — read-only

Additional body-level inspection of the research workflow found:

- Study creation requires VDC-scoped `create_research_projects`, validates required study metadata and dates, and creates a pending-approval record with an audit event. Study approval/rejection requires `approve_research_projects`, locks the exact pending study in the supplied VDC, blocks the creator from deciding their own study, and records the decision; rejection requires a written reason.
- Instrument creation requires `manage_research_instruments`, a study already approved in the same VDC, and a normalised/validated question schema. Submission locks a draft instrument, validates its privacy-classified schema and records a content digest. Approval/rejection requires `approve_research_instruments` and explicitly denies actors who also hold `manage_research_instruments`; it locks the submitted instrument, blocks creator self-approval, validates the schema again and records an approval/rejection event and digest. Rejection requires a written note.
- Fieldwork requests require `request_research_fieldwork`, an approved study in the same VDC, a valid approved instrument reference, bounded dates and a complete safeguards object (ethics clearance, consent protocol, approved instrument, enumerator plan and safety plan references). Fieldwork decision requires `authorize_research_fieldwork`, locks the pending request, blocks requester self-authorization, requires a reason for rejection, and validates any offline-upload deadline before recording the decision and event. Revocation requires the same VDC-scoped authorisation permission, an active authorisation and a written reason.
- Device approval is bound to the exact VDC, device owner, assignment and fieldwork authorisation; it requires verified device proof, a currently active assignment and authorisation, an approved study and an approved instrument whose content digest still matches. Self-approval is blocked. Rejection and revocation are state-limited and audited.

No direct authenticated table access was granted or tested in this review. The RPCs inspected use an empty pinned `search_path`; all decisions were read-only inspections of Preview function definitions. No study, instrument, fieldwork, device or participant record was created, approved, rejected, revoked or otherwise changed.

Residual verification: these controls are strong static evidence of VDC-scoped workflow separation, but the live Supabase Auth/JWT/PostgREST path remains untested. The UI must also make the distinct submission, approval and fieldwork-authorisation stages clear so users do not mistake an approved study for permission to begin collection. No deployment or permission change is authorised by this review.


### Membership verification, card-detail access and officer-report review RPCs — read-only

- `record_membership_verification` requires a signed-in actor, an active pending application in the target VDC, blocks applicant self-verification, derives the officer role from the actor's active VDC role, requires `approve_members`, and prevents one account holding both Secretary General and Chairperson roles from satisfying the separate-approver workflow. Approval is completed only after distinct Secretary and Chairperson accounts have each recorded an approval. Rejection requires a written reason and immediately rejects the pending application. The application row is locked during the decision.
- `get_vdc_membership_card_details` and `get_vdc_membership_card_history` require authentication and either VDC `manage_members` or `audit_records` permission, derive the VDC from the requested issue/member record, and constrain returned rows to that same VDC. These are privileged internal detail/history RPCs, distinct from the public QR verification contract.
- `issue_vdc_membership_card` requires VDC `manage_members`, an approved member, a photograph and membership number; it locks the member row, supersedes the prior active card, and requires a written reason for reissue. The returned name/number are part of the privileged issuance response, not the public QR response.
- Officer report submission/resubmission is restricted to the report creator and requires their recorded officer appointment to remain active. Review requires active approved membership in the report's VDC, prohibits self-review, and permits only Secretary General review of submitted reports followed by Chairperson acknowledgement after Secretary review. The Chairperson cannot acknowledge a report they themselves reviewed as Secretary General.
- A governance usability edge case is noted: if one account simultaneously holds both Secretary General and Chairperson roles, the report-review RPC selects the Secretary General branch first, so that account cannot perform the Chairperson stage. This does not bypass separation of duties; it can prevent completion. Maintain separate authorised officer accounts and consider an explicit dual-role guard/clear error during future hardening.

**Release-blocking QR privacy confirmation:** the currently deployed Preview function `verify_vdc_membership_card(text)` still returns `member_name` and `membership_number` to anyone holding a valid token. The corrective migration and UI on this PR branch narrow the public response to card serial, VDC name, verification status and issue date, and the isolated PostgreSQL privacy workflow passed; however, Preview migration history does not yet include that correction. Do not treat the Preview deployment as remediated until the migration is explicitly authorised, applied and the hosted function/UI response is verified. No deployment was performed in this review.

All inspections in this section were read-only. No membership application, card, officer report, account, permission, or Preview setting was changed. Hosted Auth/JWT/PostgREST runtime acceptance remains outstanding.


### Research calculation drafts, quality receipts, source evidence and indicator decisions — read-only

- The four calculation-chain tables (drafts, chain heads, quality receipts and source-evidence reviews) all have RLS enabled. Their table ACLs show only `postgres` and `service_role` table privileges; no `authenticated` or `anon` table grants were present. This is a deliberate server/RPC-only access boundary; do not add client table policies or grants as a convenience.
- Authenticated calculation-draft listing requires one of the VDC-scoped permissions `manage_research_indicators`, `review_research_indicators` or `audit_research_history`, validates a bounded page size (1–100), and filters records to the supplied VDC. It returns the stored payload and chain metadata only within that authorised VDC.
- Quality-receipt and source-evidence-review read RPCs enforce the same VDC-scoped permission family and constrain the lookup by both VDC and draft ID. Quality assessment and source-evidence review require `review_research_indicators`, lock the target draft, and prohibit the original draft actor from reviewing their own work.
- Quality assessment revalidates the approved indicator-version digest and the versioned quality policy, requires the complete approved instrument-question/source-binding set, validates count reconciliation and thresholds, and stores a canonical hashed receipt. Receipt explicitly states `verificationStatus=not_verified`, `publicationEligible=false`, and `sourceOrigin=manual_aggregate_entry`.
- Source-evidence review requires a matching quality receipt and draft hash, an approved indicator version with valid digest, and a complete non-duplicated set of approved source bindings. It stores evidence references, SHA-256 references, locators, extraction method, custodian and period. Crucially, the resulting review explicitly records `evidenceReviewStatus=reviewed_not_authenticated`, `respondentProvenanceStatus=not_verified`, `publicationEligible=false`, and explains that metadata review does not authenticate source files, establish respondent-level provenance or validate manually supplied aggregate counts.
- Drafts, quality receipts and source-evidence reviews each have database triggers rejecting UPDATE and DELETE. The chain-verification RPC is VDC-scoped and restricted to indicator managers/reviewers or research-history auditors; it checks sequence continuity, previous-hash linkage, canonical payload and SHA-256 entry hashes, and the chain-head checkpoint.
- Indicator approval/retirement is separately controlled: reviewer permission is required and conflicts with indicator-management permission are rejected; self-review is blocked; the approved definition digest is rechecked; retirement requires a written reason and preserves an active approved version if another remains. These RPCs do not themselves constitute publication approval.
- No research publication/release table or RPC was identified by the targeted schema/function-name scan. The governance endorsement RPC inspected is for a submitted research-governance decision, requires `approve_research_projects`, blocks proposer self-endorsement and writes an endorsement event; it is not evidence of a Chairperson's final endorsement of research findings for public release. Treat the final-publication endorsement workflow as **not yet demonstrated** and verify the actual publication/release implementation before production.
- No participant-level records were read or exported during this review. The inspected calculation workflow is explicitly manual aggregate entry and does not claim source authenticity or respondent-level provenance. Any future publication must keep raw participant data and identifiable source evidence private, with an independently verified, disclosure-reviewed aggregate output and the required VDC/Chairperson endorsement.

All checks above were catalog/function-definition/ACL/trigger inspections only. No calculation drafts, evidence receipts, indicator decisions, publication records, permissions or Preview settings were modified. Hosted Auth/JWT/PostgREST runtime behaviour remains untested.


### Research read access, participant-consent visibility and sync metadata — read-only

- Research study listing requires authentication plus VDC-scoped create-project, approve-project or research-history-audit permission; rows are filtered by the supplied VDC. The direct table SELECT policy matches this permission family.
- Instrument, indicator, governance, assignment and fieldwork read policies are VDC-scoped. Enumerator self-access is limited to their own assignment/device records and, for fieldwork/consent-related records, only while the corresponding assignment and authorisation are active and within date.
- Participant-consent rows contain a pseudonymous `participant_ref`, protocol/version, decision/method, timestamps, recorder and instrument lineage; the inspected schema does not include a participant name, phone number or address. The SELECT policy allows the VDC assignment manager and research-history auditor, plus the recording enumerator only while their exact assignment and fieldwork authorisation remain current. Consent-event visibility follows a similarly restricted policy. This is a meaningful minimisation boundary, but the participant reference remains linkable metadata and must be protected as confidential.
- Research device, key-version and sync-batch SELECT policies limit an ordinary authenticated user to their own device records; device managers and research-history auditors have VDC-scoped access. Assignment and fieldwork event policies likewise constrain enumerators to their own active assignment/authorisation.
- Across the inspected research tables, RLS is enabled. Tables with authenticated grants expose SELECT policies only; no authenticated INSERT/UPDATE/DELETE policies were present in the policy inventory. Tables intended for gateway/server-only operation have no authenticated table grant and no client policy. Do not add broad write policies: lifecycle changes must remain behind the reviewed RPC/service gateway.
- The sync-batch table stores device/VDC/user/assignment/study/interview/batch identifiers, a payload digest, saved count/revision and receipt metadata. The table's SELECT policy limits access to the owning user or VDC device managers/auditors. The current relational schema scan found no obvious dedicated interview-response, field-submission or observation tables by those names. This does not prove that no payload storage exists elsewhere (for example, external storage or gateway-managed content); the end-to-end offline submission, encrypted payload storage, server validation, deduplication and authorised export path therefore remain to be traced before fieldwork can be declared operational.
- No participant response rows or identifiable participant data were queried. These were catalog, schema, grant and RLS-policy inspections only. The review did not exercise authenticated PostgREST queries, so policy behaviour remains subject to hosted runtime acceptance.

**Operational release gate:** do not authorise real-data fieldwork merely because study, instrument, consent and device-approval controls exist. Confirm and test the complete encrypted offline-to-server data path, participant withdrawal handling for collected data, retention/deletion controls, disclosure review, aggregate publication, and final VDC/Chairperson endorsement before real collection or public release.


### Batched review: Research device enrolment versus response synchronisation — confirmed implementation boundary

This batch reconciled the live Preview catalog, repository search results and the current Research release-acceptance record.

- The current database has a device enrolment/key lifecycle foundation and sync-challenge/sync-batch metadata tables. Sync challenge fields bind VDC, user, device, assignment, study, interview/batch IDs, expected revision, nonce/payload digests, expiry, consumed state and key version. Sync-batch receipts store metadata/digest/count/revision/receipt, not respondent answers.
- Device registration, proof-completion, key staging/rotation and activation helpers are not directly executable by `authenticated` or `anon`; they are server-side functions. The two device approval/decision RPCs inspected are executable by authenticated users and were previously reviewed for VDC-scoped device-management permission, independent approval and current fieldwork/assignment/instrument eligibility.
- Device event history and sync-batch rows have immutable triggers against UPDATE/DELETE. Key-version rows have an immutable-update trigger; revocation retires associated key versions. Device/sync read policies scope ordinary users to their own device and scope managers/auditors to their VDC.
- **Important distinction:** a device enrolment gateway foundation is documented in the release status, but it has not been deployed. More importantly, no current-schema respondent-response/interview tables, respondent submission RPC, or deployed response-sync Edge gateway were found. The existing sync tables are challenge/receipt metadata only; they do not ingest or persist answers. The old offline prototype and its isolated tests use legacy tables and are not valid acceptance evidence for the current model.
- The current release status explicitly records that `collect_research` and `manage_research_devices` have zero role assignments, and no member currently has those capabilities. Do not add role mappings or activate devices/collection by assumption. These are governance-controlled permissions requiring VDC approval and designated authorised officers.
- The current response/offline-sync design documents correctly remain design contracts only. They require exact VDC/study/instrument digest/fieldwork/assignment/consent/device binding; encrypted protected answers; transient-only handling for approved aggregate-only contributions; atomic batch acceptance; idempotency/replay protection; revocation/withdrawal race serialization; minimal audit metadata; and a trusted collection-time mechanism. Browser/PWA wall-clock timestamps and browser-generated signatures alone cannot prove collection time. Until trusted time evidence is independently validated, post-expiry offline acceptance must remain disabled.
- The existing release-acceptance status identifies further gates: Android device/key assurance and recovery; retention/correction/withdrawal/anonymisation; statistical provenance; small-cell and complementary disclosure suppression; independent report review; Chairperson endorsement of the exact immutable report digest; controlled release/correction/withdrawal history; and hosted role-by-role Auth/JWT/PostgREST acceptance.
- No participant responses, participant identities, live fieldwork records or cryptographic secrets were queried. This was a read-only schema/function/ACL/trigger/policy and repository-document reconciliation. No migration, Edge Function deployment, permission assignment, device activation or data change was performed.

**Conclusion for this batch:** device/key governance foundations must not be described as an operational offline collection system. Research respondent collection, response synchronisation and publication remain disabled and are release blockers. Preserve the existing deny-by-default permission assignments until the VDC separately approves the collection capability and designated device-management authority.


### Batched review: Supabase Storage buckets and object access policies — read-only

- Both `vdc-documents` and `vdc-member-photos` are private buckets; Storage `objects` and `buckets` tables have RLS enabled.
- Document bucket limits uploads to 15 MiB and an allowlist of PDF, JPEG/PNG, Word, Excel and plain-text MIME types. Member-photo bucket limits uploads to 5 MiB and JPEG/PNG/WebP.
- Document reads require a matching `vdc_documents` metadata row whose stored path and VDC folder segment agree. Access is granted to VDC document viewers/managers, approved members only for the defined governance-document categories, and the specified finance workflow roles for financial evidence. This metadata join is an important control: a guessed object path alone is insufficient for read access.
- Document upload is restricted to a VDC-scoped path with the authenticated uploader ID in the third folder segment and either document-management permission or the defined finance-evidence permissions. The cleanup DELETE policy is limited to the uploader's own unregistered document object and a VDC-scoped document manager. No general UPDATE policy was found for document objects; avoid introducing broad overwrite access.
- Member-photo reads require VDC-scoped `view_members`; upload, update and delete require VDC-scoped `manage_members`. This is consistent with member-photo administration, but these catalog checks do not prove that every UI upload uses the canonical member/VDC path or that file contents are genuinely images. Keep server-side metadata/path checks and MIME/content validation in the acceptance tests.
- No bucket is public. No Storage policy or bucket setting was changed. No file content was downloaded or exposed during this review.
- Residual acceptance: exercise signed-in users from two VDCs against document and photo object URLs; test approved-member access only to the permitted governance categories; test finance evidence role boundaries; test unregistered-object cleanup cannot delete registered documents; test uploader/path spoofing, MIME spoofing, oversize uploads and cross-VDC object access. Catalog policy inspection alone is not a runtime proof of Storage API behaviour.



### Batched review: Membership, account activation, officer appointments and role assignment — Preview catalog/function review

**Read-only scope:** current connected Preview schema, table/column grants, RLS policies, triggers and selected RPC definitions. No membership/account rows were read or changed.

#### Direct access and RLS findings

- `members` has RLS enabled. Authenticated SELECT is limited to VDC `view_members` permission or the member's own active account. UPDATE policy requires VDC `manage_members`; column grants permit profile/contact/photo/residence/category fields, but not membership status, membership number, status reason/history or `updated_at`. This is consistent with the previously applied direct-status-write remediation.
- `member_role_assignments` has RLS enabled and only authenticated SELECT privileges. No authenticated INSERT/UPDATE/DELETE grant or write policy was found. Role changes must go through the reviewed appointment/termination lifecycle or trusted administrative provisioning.
- `membership_applications` has RLS enabled. It has an authenticated UPDATE table grant, but **no UPDATE RLS policy**; the grant alone does not allow direct updates under RLS. INSERT policy binds submitter to `auth.uid()`, requires pending status and a VDC, and restricts staff-submitted applications to VDC membership managers. SELECT is limited to applicant/submitter and VDC managers/approvers.
- The membership-application trigger independently rejects transition to approved unless two distinct accounts recorded approval as Secretary General and Chairperson. The trusted approval trigger creates the member/account only after this two-person condition is satisfied.
- `membership_verifications` has authenticated INSERT grant but no direct INSERT RLS policy; writes are performed through the reviewed SECURITY DEFINER verification RPC. Do not add a broad insert policy.
- `user_accounts` exposes SELECT only to the account owner or an officer authorised to approve accounts for that member's VDC. `approve_user_account` requires sign-in, blocks self-approval, requires both approver and applicant to have approved membership in the same VDC, checks `approve_accounts`, updates only a pending account and writes status history.
- Officer appointments can be inserted only by a VDC `manage_members` actor on behalf of an approved member, with the authenticated actor as appointer, pending status, null approval actor/time, and an eligible active role or same-VDC custom position. No direct UPDATE grant/policy was found for appointments; the decision RPC controls approval/rejection.
- Appointment decision requires VDC `approve_members`, locks the pending appointment, blocks the appointer and appointed candidate from deciding it, rechecks candidate membership and role/custom-position eligibility, and requires a written rejection reason. Approval creates the linked role assignment. The role-assignment trigger verifies member and assignment VDC match and role is active; `system_admin` assignment additionally requires `manage_roles`.
- Officer termination requests require an active official appointment, written reason, and the appointed officer for resignation or a VDC `manage_members` actor for removal. Decision requires `approve_members`, blocks the requester and appointed officer, and on approval deactivates the exact linked role assignment before ending the appointment. Failure to deactivate exactly one linked role assignment aborts the transaction.
- Group appointment decisions lock the pending request, require VDC `approve_group_appointments`, block self-decision, require written rejection reasons and recheck approved membership in the same VDC before approval.
- Vacancy publication and officer-application review are VDC-scoped; applicants cannot review their own applications, and a written reason is required for a not-selected outcome.

#### Confirmed release-blocking Preview privacy issue

The live Preview function `public.verify_vdc_membership_card(text)` still returns `member_name` and `membership_number`, and its current definition selects `members.full_name` and `members.membership_id`. It remains executable by `anon` and `authenticated`. This is contrary to the user's approved public QR disclosure rule (card serial, VDC name, validity status and issue date only).

A privacy-reducing migration and matching UI change exist on the reviewed development branch, with a synthetic PostgreSQL privacy workflow already passing. **They have not been applied to this connected Preview database.** The Preview QR endpoint therefore remains a release-blocking privacy defect until the migration is separately authorised, applied and verified through the hosted RPC and actual QR UI. No live change was made during this audit.

#### Runtime gaps and acceptance requirements

- The above are catalog and function-definition findings, not authenticated PostgREST behaviour tests. The no-UPDATE-policy membership application boundary and all role/appointment RLS rules still need disposable hosted-like JWT/PostgREST acceptance tests.
- Test the complete membership application sequence with two distinct Secretary General/Chairperson accounts, all rejection paths, repeated decisions, self-approval attempts, cross-VDC attempts, concurrent decisions and trigger rollback/atomicity.
- Test account activation by owner, unauthorised officer, self-approver, wrong-VDC approver, non-pending account and repeated approval.
- Test role assignment direct DML denial, appointment approval, custom position eligibility, role expiry/revocation, termination and role/appointment consistency under concurrency.
- Reconcile the approved QR privacy migration against the exact Preview migration ledger before seeking deployment approval; after approval, verify anonymous RPC output contains no full name or membership number and the actual QR page renders only the approved four fields.

**Batch conclusion:** the core membership two-person approval, account activation, and officer appointment/role assignment boundaries are substantially present in Preview's schema and RPCs. Their hosted runtime acceptance remains outstanding. The public membership QR disclosure defect remains open and release-blocking. No grants, policies, account states, membership records, role assignments or Preview migrations were changed.


### Batched review: Documents, officer reports and audit-history integrity — confirmed report metadata write weakness

#### Document registry and audit boundaries

- `vdc_documents` RLS scopes SELECT and INSERT by VDC permissions/category. Approved members can read only the designated governance categories (constitution, code of conduct, governance policy, resolution and disciplinary procedure); financial evidence categories have a separate finance-role matrix.
- Document metadata INSERT requires `uploaded_by = auth.uid()` and the relevant VDC document or finance permission. A BEFORE INSERT trigger validates that the storage path contains the exact VDC ID, category and uploader, that the private Storage object exists and is owned by that uploader, and that linked payment request/financial transaction IDs belong to the same VDC.
- Document metadata has a BEFORE UPDATE OR DELETE trigger that rejects both operations: documents are immutable and must be replaced by a new upload. No authenticated UPDATE/DELETE table grant was found.
- Membership audit logs are SELECT-only and VDC scoped to audit-records, membership managers or membership approvers. Membership status history is SELECT-only and requires VDC `view_members`. Account status history is scoped to account approvers/managers.
- Officer report events are readable only when the related report is visible under the report confidentiality and role policy. Event rows contain a full report snapshot, so confidentiality and report-read access remain important controls; do not broaden event access.

#### Confirmed officer-report integrity issue — requires remediation

The current `vdc_officer_reports_update_draft` RLS policy allows the report creator to UPDATE a report while its existing and resulting status are `draft` or `needs_clarification`. The authenticated role has UPDATE privilege on every report column. The policy's WITH CHECK verifies creator identity, active account/member, VDC membership and current officer role, but does not restrict which columns may be changed.

The report table has an event-logging trigger and duplicate-content trigger, but no trigger was found that protects review metadata or confidentiality from the report author. As a result, while a report is in `needs_clarification`, its creator can potentially change fields that should be controlled by the review workflow, including:
- `secretary_reviewed_by`, `secretary_reviewed_at`, `secretary_review_notes`;
- `chair_reviewed_by`, `chair_reviewed_at`, `chair_review_notes`;
- `confidentiality`; and
- other workflow/audit metadata not intended as report-body edits.

Changing confidentiality from confidential to standard could broaden report visibility to other users with `view_reports`. Forged review metadata can also undermine the trustworthiness of the report history, even though the status transition itself remains guarded by the workflow RPC. The event trigger records a snapshot of the changed row, but that logs the manipulated values rather than preventing them.

**Severity:** high integrity/confidentiality risk. This is a schema/policy-level finding based on the active grants and RLS expression; no live exploit was attempted and no report data was read.

**Required remediation design (not applied):**
1. Restrict direct creator UPDATE to explicitly editable report-body fields only, not reviewer identity/time/notes, confidentiality, VDC, creator identity, status, submission timestamps or audit metadata.
2. Keep status transitions and Secretary General/Chairperson review metadata exclusively in the reviewed SECURITY DEFINER workflow RPCs, each with actor, role, VDC, state and separation-of-duties checks.
3. Ensure the author can edit a report returned for clarification without gaining the ability to change its confidentiality or fabricate reviewer decisions.
4. Add disposable PostgreSQL and authenticated PostgREST tests proving attempts to alter each protected column fail while legitimate draft/clarification content edits succeed.
5. Test that confidential reports remain confidential and that forged Secretary/Chairperson metadata cannot be introduced through direct DML.

No policy, grant, trigger, report row or document was changed during this batch. A corrective migration must be reviewed and separately authorised before any Preview application.

#### Officer report workflow controls observed

- Report creation is limited to the active approved member's own VDC and current officer role; general-member and restricted-reviewer roles cannot create reports.
- Submission/resubmission RPCs lock the creator's report, require the correct draft/clarification state and recheck that the report's officer role remains active.
- Review RPC locks the report, checks current active approved membership in its VDC, blocks the author from reviewing their own report, requires Secretary General review before Chairperson acknowledgement, and blocks the same account from performing both stages on one report.
- Direct author UPDATE is the gap above; the RPC workflow itself has the intended review sequence.

**Batch conclusion:** document registry immutability and VDC-scoped audit visibility are present. The officer-report creator UPDATE policy is too broad and permits tampering with review/confidentiality metadata during the clarification state. Treat report editing and report publication as release-gated until the column-level write boundary is corrected and runtime-tested. The public membership QR disclosure issue documented in the previous batch also remains open.


### Batched review: Finance RLS and post-deactivation visibility — follow-up acceptance risk

- All 15 finance-related tables in the Preview inventory have RLS enabled.
- Ledger entries, transaction postings and approval/audit rows expose SELECT policies only; authenticated users have no direct INSERT/UPDATE/DELETE grants on the ledger or posting tables.
- Finance workflow write policies are VDC-permission scoped. Transaction creation/update requires `manage_finances`; database triggers restrict new transactions to authenticated drafts, prevent ownership/VDC changes, prevent deletion, and reject direct status transitions. Non-draft transaction content is immutable. Approval limits are append-only; debt and repayment history is protected against ordinary update/delete.
- Payment request insertion binds `requested_by` to `auth.uid()` and requires `create_payment_requests`. Transaction/approval/posting reads are VDC finance-permission scoped, with a limited creator visibility exception for the creator's own transaction and related records. Receipt visibility also includes the recorded actor or recipient.
- **Residual access-control question:** creator/actor/recipient visibility branches in several finance SELECT policies are based on matching `auth.uid()` but do not themselves re-check that the corresponding user account remains active and the member remains an approved member of that VDC. The normal permission-helper branches do re-check current VDC permissions. If a VDC account is deactivated while a valid Supabase access token remains usable, these self/receipt branches may continue to expose that user's own finance records until token/session revocation or expiry. This was not exercised with a live JWT and is recorded as a runtime acceptance risk, not a confirmed exploit.
- Required test: deactivate a finance creator, verifier, approver and recipient while preserving a still-valid synthetic JWT; immediately attempt PostgREST reads of their own transactions, approvals, postings and receipts. Decide and enforce the intended policy: immediate loss of all VDC data access on deactivation, or a narrowly defined read-only personal receipt archive. The choice must be explicit, consistent across finance/research/documents and must not silently permit continuing VDC-wide access. Test refresh-token/session revocation as a separate layer; do not rely on UI logout alone.
- No finance data rows were queried, and no RLS policy, grant, transaction, account or session was changed.

**Batch conclusion:** finance table-level RLS and workflow write boundaries appear strong in catalog review and align with the separately passed disposable lifecycle tests. Hosted PostgREST role tests remain outstanding, particularly deactivated-account self/receipt visibility and cross-VDC attempts. The previously documented officer-report metadata write weakness remains a confirmed high-priority integrity issue.

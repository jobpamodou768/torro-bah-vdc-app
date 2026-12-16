# Torro Bah VDC NEXUS — Consolidated Security Closure Plan

**Date:** 16 December 2026  
**Repository:** `jobpamodou768/torro-bah-vdc-app`  
**Working branch:** `security/closure-remediation-batch`  
**PR:** #187 — draft, open, unmerged  
**Main finance/runtime PR:** #186 — draft, open, unmerged

## 1. Executive position

The security work is being consolidated into one controlled closure batch. Automated disposable-PostgreSQL tests provide useful evidence, but they do not prove hosted Supabase Auth/JWT/PostgREST/RLS behavior. No production deployment, hosted migration, broad permission expansion, or PR merge is approved by this document.

Core safeguards remain unchanged: strict VDC data isolation; VDC-controlled device authority; separation of Treasurer preparation, Secretary General verification, Chairperson approval/rejection and Auditor oversight; no self-approval; immutable posted ledger; no platform-owner override of VDC governance.

## 2. Consolidated changes in PR #187

| Item | Target | Purpose | Current disposition |
|---|---|---|---|
| `202612160001_enforce_independent_financial_limit_officers.sql` | Main NEXUS | Require approval-limit recorder and approver to be different people | Prepared in `supabase/migrations`; isolated regression exists; not applied |
| `202612160002_require_officer_report_clarification_reason.sql` | Preview only | Require written comments when an officer report is returned for clarification | Proposal under `docs/preview-migrations`; not applied |
| `202612160003_restrict_membership_card_qr_token_to_membership_managers.sql` | Preview only | Replace plaintext UUID token storage for new cards with high-entropy hashed tokens; preserve legacy verification; restrict token retrieval | Proposal and isolated tests; not applied |
| `202612160004_minimise_public_membership_card_verification_response.sql` | Preview only | Keep anonymous QR verification but return validity only, with generic invalid result | Proposal, Preview UI change and isolated test; not applied |
| `202612160005_allow_secretary_financial_account_labels.sql` | Preview only | Allow `verify_payments` to use existing narrow, read-only account-label RPC | Proposal and static test; not applied |
| `20261216120000_minimise_main_public_membership_card_verification_response.sql` | Main NEXUS | Minimise Main QR verifier response to validity only | Main-only proposal and isolated runtime test; not applied |
| Research withdrawal attestation | Preview / research schema | Add minimal claimant/representative authority evidence and restricted audit trail | Protocol and test requirements documented; implementation not yet prepared |
| Research-device authority | Preview / research schema | Named, VDC-scoped, time-limited authority based on recorded VDC decision | Governance design documented; no role mapping or grant made |

**Target discipline:** Preview-only SQL stays outside `supabase/migrations`. Main-only verifier SQL stays in `docs/main-migrations` until migration ordering and project target are independently confirmed. Never apply a Preview migration to Main or vice versa.

## 3. Verified controls that should not be weakened

- Main finance tables have RLS enabled; no anonymous finance policies were found in the reviewed set.
- Financial transaction posting requires approval and separation from creator, verifier and approver; account ownership, VDC and currency checks are repeated before posting.
- Posted ledger entries are immutable; transaction deletion is blocked.
- Financial delegation is VDC-scoped, time-limited, limited to Vice Chairperson under the reviewed rules, and monetary approval limits require Chairperson authority.
- Research tables reviewed have RLS enabled; no anonymous research-table policies were found.
- Research fieldwork requires separate approval, approved instrument/digest and safeguards; enumerator assignment and consent recording are tied to active fieldwork and VDC.
- Device registration/key rotation fails closed because `manage_research_devices` has no standard role mapping. Do not add one as a shortcut.
- Main NEXUS RLS performance migration changed direct `auth.uid()` calls to scalar subqueries in 10 policies without changing their access logic.
- Selected SECURITY DEFINER functions use an empty/fixed search path. No public SECURITY DEFINER function lacking a fixed search path was found in the reviewed scans.
- Public membership QR verification is an intended public feature. Preserve anonymous verification, but minimise what the verifier reveals.

These are review findings, not a claim that every database object or every hosted role branch has been exhaustively tested.

## 4. Current CI evidence and defects

### PR #186
The previously checked PR #186 head had 11/11 workflow runs completed successfully, including Finance runtime regression and CodeQL. Hosted Auth/JWT/PostgREST/RLS acceptance and independent review remain outstanding. PR #186 remains draft and unmerged.

### PR #187 — latest head verification
Latest checked head: `817fdae1805bec77252662c36355f8c368f8c212`.

The corrected workflows have now executed on the latest pull-request head. The following runs completed successfully, and their individual job steps were checked:

- **Membership card QR token security** — run `49800206265`: Preview QR migration/runtime regression passed; Main NEXUS public-verifier privacy runtime regression passed; client and migration static regression tests passed.
- **Finance approval-limit separation** — run `49800206211`: isolated PostgreSQL test for distinct recorder and approver passed.
- **Preview finance account-label permission** — run `49800205914`: Node static security regression passed.
- **CodeQL security analysis** — run `49800205992`: JavaScript/TypeScript analysis completed successfully.
- Additional existing repository checks on this head also completed successfully, including research trigger privilege guard, research indicator catalogue/UI, approved-member account provisioning, migration version guard, officer-vacancy SECURITY DEFINER search-path regression, research project creation release checks and research statistical indicator catalogue workflow.

This resolves the earlier uncertainty about whether the newly added workflows would run on the PR. The prior failures were addressed and the corrected dedicated tests are now green.

**Scope limitation:** green CI validates the isolated fixtures and static checks only. It does not prove hosted Supabase Auth/JWT/PostgREST/RLS behavior, live cross-VDC isolation, deployed schema compatibility, independent review or VDC governance approval. PR #187 remains draft, open and unmerged; no hosted migration has been applied.

## 5. Remaining closure gates — in execution order

### Gate A — Finish branch CI
- Re-run / await the QR runtime + static workflow.
- Re-run / await the finance account-label static workflow.
- Confirm CodeQL and all required workflows pass on the corrected head.
- Investigate any real SQL/runtime failure; do not dismiss it as a test defect without logs.

### Gate B — Migration reconciliation

**Read-only hosted schema snapshot completed (16 December 2026):**
- Main project `epijlomphuouyrucwcqg` still exposes the existing `verify_vdc_membership_card(text)` result containing VDC name, member name, membership number/status, card serial and issue date. It remains SECURITY DEFINER with an empty search path and has execute grants for anon/authenticated/service_role. The proposed Main validity-only migration has not been applied.
- Preview project `vnzqwjzqbijilppzanod` still exposes the existing QR verifier result containing card serial, VDC name, member name, membership number and issue date. It remains SECURITY DEFINER with an empty search path and anon/authenticated/service_role execution. The proposed Preview QR migrations have not been applied.
- Preview's existing `get_vdc_membership_card_details(uuid)` still returns a UUID verification token; this confirms the token-hiding migration is not deployed.
- Preview's existing `get_financial_account_labels(uuid)` signature and authenticated/service-role grants match the proposed narrow RPC. The proposed change is a body-level permission extension for `verify_payments`; no direct bank-account/cashbook table grant is proposed.
- The hosted signatures therefore remain compatible with the proposal's expected starting state. This catalog check does not replace migration-history reconciliation, dependency review, client contract checks or authenticated acceptance.

**Migration-history reconciliation finding (read-only):**
- Main history contains 14 applied versions; Preview contains 158. The current root `supabase/migrations` directory is not a verified complete mirror of either hosted history, and the two environments must remain separate.
- **Previously recovered evidence has now been located.** The repository branch [`automation/migration-source-recovery`](https://github.com/jobpamodou768/torro-bah-vdc-app/tree/automation/migration-source-recovery) contains the [migration recovery register](https://github.com/jobpamodou768/torro-bah-vdc-app/blob/automation/migration-source-recovery/docs/VDC-NEXUS-MIGRATION-RECOVERY-REGISTER.md) and archival SQL snapshots recovered read-only from the hosted ledgers. That 8 December snapshot covers the first 79 Preview ledger entries (78 SQL payloads plus one NULL payload) and all first 13 Generic/Main entries. Four recovered snapshots contain deliberate redactions. The register also documents historical branch candidates and a scan of 32 reachable branches.
- **Fresh read-only ledger check (16 December):** Main has 14 entries; all 14 have one stored SQL statement payload. Preview has 158 entries; 157 have one stored SQL statement payload and the same single Preview currency-foundation entry has a NULL payload. Therefore, the recovery archive already covers 13 of 14 Main entries and the first 79 of 158 Preview entries; the later 1 Main and 79 Preview entries are not yet included in that archival snapshot, but their SQL payloads are present in the live migration ledgers. This is a source-preservation task, not evidence that those SQL statements are lost.
- These recovered snapshots are valuable provenance evidence, **not a canonical runnable migration chain**. They must not be copied into the root migration directory or replayed. The Preview currency-foundation SQL remains candidate-only because the hosted ledger payload is missing. Any later SQL snapshots added to the archive must be screened for personal identifiers and secrets before committing to this public repository.
- Main's latest recorded version is `20261216111053` (`optimise_auth_rls_initplan_policies`). PR #187's proposed Main approval-limit migration `202612160001_enforce_independent_financial_limit_officers.sql` sorts earlier than that version and must be assigned a later unique version after the Main target chain is reconciled.
- **Correct interpretation:** the absence of matching root filenames does not mean all applied SQL is lost. The remaining task is a version-by-version reconciliation of both current ledgers against (a) recovered ledger snapshots, (b) historical original-source candidates, (c) any unrecovered ledger SQL snapshots, and (d) current live schema/dependencies. The one NULL-payload Preview migration remains the only confirmed missing SQL payload.
- No recovered SQL has been promoted or replayed, and no hosted migration has been applied.

**Next checks still required:** identify the authoritative target for `supabase/migrations`; reconcile all applied versions and equivalent SQL without duplicate execution; verify dependencies and PostgREST clients for functions whose return types change; confirm Preview UI behavior across legacy/new cards; then run authenticated acceptance before applying anything. The Main and Preview verifier migrations must remain separate.

- Compare Main project migration history with the Main migration chain, including the independent-recorder/approver constraint.
- Confirm Preview-only SQL targets the exact Preview schema and deployed signatures.
- Check existing data compatibility and function dependencies/ACLs before any hosted migration.
- Confirm Preview card issuance and printing compatibility with legacy cards and new one-time tokens.
- Do not use `DROP FUNCTION` in a hosted deployment until dependencies and client/API contracts have been confirmed.

### Gate C — Hosted authenticated acceptance
Use only an already available no-cost test environment. Do not create an hourly paid branch or other chargeable resource without explicit budget approval.
- Test actual Auth users/JWT claims through PostgREST.
- Test each finance role's permitted and denied actions.
- Test same-VDC access and cross-VDC denial with two separate VDCs.
- Test direct table access versus approved RPC access.
- Test device registration/key rotation decisions and research consent/withdrawal under authenticated identities.
- Capture results without using real participant or financial data.

### Gate D — Independent review
An independent reviewer checks the SQL, grants/ACLs, SECURITY DEFINER search paths, RLS policies, client changes, migration order and test evidence. Record findings and their resolution.

### Gate E — VDC governance and privacy decisions
- Approve public QR response fields through the VDC's own privacy/governance process. Current recommendation: validity only; generic invalid response.
- Approve any named research-device authority through a recorded VDC decision, independent approval, exact scope and expiry. No automatic role-wide permission.
- Approve the participant/guardian/representative withdrawal verification protocol.
- Confirm whether Secretary General needs account labels for transaction verification; if so, retain the narrow RPC only.

### Gate F — Release decision
Only after A–E are closed: prepare a separate merge/deployment plan, back up the target, apply one environment-specific migration batch, run post-deployment checks, and retain rollback/recovery evidence. PR #186 and #187 remain separate until their scopes and dependencies are reconciled.

## 6. Explicit no-go items

- No hosted migration applied as part of this work.
- No new standard-role mapping for `manage_research_devices`.
- No direct Secretary General read access to all bank-account or cashbook columns.
- No changes to finance transaction posting or approval authority.
- No deletion or invalidation of existing membership cards.
- No weakening of RLS, no cross-VDC exceptions, and no admin/owner bypass of VDC decisions.
- No paid hosted test resource without explicit approval.
- No PR merge or production release based only on local or disposable PostgreSQL tests.

## 7. Definition of completion

Security closure is complete only when:
1. Required CI is green on the final commit.
2. Main and Preview migration targets and histories are reconciled.
3. Hosted Auth/JWT/PostgREST/RLS tests pass in an approved no-cost or explicitly funded environment.
4. Independent review has no unresolved critical/high findings.
5. VDC privacy/governance decisions are recorded.
6. Deployment and rollback checks pass separately for Main and Preview.

Until then, the system remains in controlled pre-release verification. This is deliberate protection of VDC ownership, member privacy, financial integrity and research participants.

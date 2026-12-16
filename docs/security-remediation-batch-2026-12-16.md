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

## Not included — QR credential migration

The secondary Preview card system currently stores a UUID verification token and exposes it from the card-details RPC to users with membership-management or audit permission. The card-issuance RPC also returns that token, which is required for initial QR rendering.

A safe migration must coordinate all of the following in one release:
- introduce a cryptographically random high-entropy token and store only its SHA-256 hash;
- retain a compatibility verification path for already-issued UUID cards until each card is formally reissued;
- stop returning raw tokens from card-detail/history/audit RPCs;
- preserve the one-time token return at issuance/reissue for QR generation;
- update the actual card-rendering client so re-opening a card does not require retrieving a secret from the database;
- test QR scanning, old-card compatibility, reissue/supersession, revocation, and VDC isolation.

Do not remove or null existing UUID values until the compatibility and reissue plan is approved and tested.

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

### Release gates
- Verify exact project migration history before applying either file.
- Run tests against disposable databases with synthetic users/VDCs only.
- Complete hosted authenticated JWT/PostgREST/RLS acceptance and cross-VDC tests.
- Obtain independent review.
- Keep finance runtime PR #186 draft and unmerged until all gates pass.

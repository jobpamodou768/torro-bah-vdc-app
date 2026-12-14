# Research & Statistics — consolidated release acceptance status

**Snapshot:** 2026-12-14  
**Base:** `main` at `7919f427d7d1fcc83dd91c6d3d6397bfd4c092ed`  
**Status:** Development acceptance evidence collected; not a live-data release approval.

## Purpose

This record groups the existing Research project, instrument, fieldwork, enumerator and consent controls into one release-acceptance view. It avoids creating duplicate projects, duplicate migrations or parallel reviews. The existing Torro Bah preview study `TB-RESEARCH-001` remains the reference UI test case; its approval is not treated as fieldwork authorization.

## Consolidated automated acceptance

The existing workflow `.github/workflows/research-project-creation.yml` already applies the Research migrations in dependency order to a disposable PostgreSQL 17 database and runs the associated runtime tests. It also runs the Chromium/browser contracts and JavaScript syntax checks.

The latest verified green run available during this review was workflow run [49241077842](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/49241077842), on ancestor commit `98249744faccad46e7209e8e5ba4a47910d88ca0`. Both jobs passed:

- `postgres-runtime`: passed the migration sequence and tests for project submission/approval/rejection, independent fieldwork authorization and revocation, enumerator assignment and eligibility, instrument registry and independent approval, governance audit/VDC isolation, adaptive questionnaire rules, stable option identifiers, consent read-scope and current authorization, relational instrument binding, upload deadlines and question privacy safeguards.
- `static-and-browser`: passed project contracts, Research shell/browser tests and JavaScript syntax checks. The assignment-only browser test opens the Fieldwork panel before checking its assignment form; the earlier hidden-panel assertion issue is resolved in the tested ancestor.

**Important:** this run is evidence from synthetic fixtures and a disposable CI database, not hosted Auth/JWT/PostgREST acceptance. The branch created for this record adds the document to the workflow's pull-request path filter so the complete suite is rerun against the current mainline base before this record is considered checked.

## Read-only hosted Preview verification

The active Preview database was inspected without changing the study or authorizing fieldwork:

- `TB-RESEARCH-001` — `Household Water Access Study` — status `approved`.
- Study history contains the submission and approval events. No decision history was edited or deleted.
- No instrument is registered for this study.
- No fieldwork authorization exists for this study.
- The respondent-collection UI continues to state that collection is disabled.
- The device sync-batch table contains zero rows, has RLS enabled and is directly readable only through its restricted authenticated read grant.
- All 31 Research tables have RLS enabled. Eight internal tables have no direct policies and no direct grants to `anon` or `authenticated`.
- All 75 Research-related functions have an empty locked `search_path`; 49 are SECURITY DEFINER, none is executable by `anon`, and 39 are executable by `authenticated` (subject to the function's own checks).
- The Preview migration ledger and repository contain 51 Research/security-related migration entries/files. Forty-nine migration slugs matched directly before this correction; the anonymous-grant hardening migration is present under a different ledger name.
- The repository migration `202612140002_research_question_branch_rules.sql` was applied to Preview as migration `research_question_branch_rules` (ledger version `20261214114441`). The live validator now delegates to the retained base validator and enforces ordered `display_if` rules.
- Read-only function tests against Preview accepted a valid Mason-to-trade branch and rejected both a forward reference and an unknown controlling option. The test used only synthetic JSON; no instrument or response record was created.

These are targeted checks, not a complete canonical schema export or full hosted Auth/JWT/PostgREST acceptance.

## Release gates still outstanding

The following remain separate gates and must not be marked complete merely because CI passes:

1. Reconcile the identified questionnaire-branch migration drift, then complete canonical hosted-schema baseline reconciliation and migration-drift review.
2. Full hosted Auth/JWT/PostgREST acceptance across Research tables, RPCs and all approved role/permission combinations.
3. Formal VDC approval of any additional role or permission bundle; no Research Manager bundle is to be invented.
4. Documented ethics review, participant notice, privacy/retention/deletion and disclosure-risk controls.
5. Real-device enrolment, key lifecycle, revocation and recovery drills; signed offline synchronization remains disabled.
6. Any respondent-response persistence/capture implementation and its independent security, consent and privacy acceptance.
7. Separate formal VDC release authorization for live fieldwork and, later, public statistical publication.

## Explicit no-change boundary

This acceptance record does not create another study, questionnaire, instrument, fieldwork request, enumerator assignment or participant record. It does not alter the approved status of `TB-RESEARCH-001`, issue or revoke a fieldwork authorization, deploy an Edge Function, apply a hosted migration, enable respondent collection, activate offline synchronization or publish statistics.

The Chairperson's project approval is only project-level approval. Fieldwork remains separately gated by an independently approved request, approved instrument/version binding, enumerator eligibility and consent safeguards. CI success is not governance authorization.

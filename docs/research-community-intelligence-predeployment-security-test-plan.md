# Research, Statistics & Community Intelligence — Pre-deployment Security Test Plan

**Status:** QA plan only. Not a deployment approval.
**Branch:** `feature/research-community-intelligence-foundation`
**Scope:** Review of the design drafts in `docs/sql-drafts/`.
**Production status:** No research tables, permissions or role mappings have been applied to the live VDC database.

## 1. Current design inventory

The schema draft defines 19 tenant-scoped tables. Row-level security is enabled on all 19. The RPC draft contains 37 `SECURITY DEFINER` functions, each with an empty search path; together with three schema helper functions, the disposable runtime catalog currently expects 40 research functions. Direct table grants are deliberately limited: respondent identity, sensitive answers and offline batch idempotency records have no direct authenticated grants; interview/response lifecycle changes are intended to use controlled RPCs.

This is a source-level inspection only. It is not evidence that PostgreSQL accepted the SQL or that the policies behave correctly at runtime.

## 2. Findings to resolve before a migration is prepared

### P0 — Required release gates

1. **Runtime SQL and local Supabase validation.** The current PR head has passed PostgreSQL 17 draft execution/catalog/runtime checks and a separate disposable local Supabase CLI integration job. The local job uses GoTrue-issued JWTs and real PostgREST requests; its 46 tests cover selected two-VDC isolation, permission denials, questionnaire publication, interview eligibility/review, calculator permissions, privacy lifecycle and anonymous/direct-table restrictions. The fixture mirrors the `has_vdc_permission` function body and relevant authorization-table shapes from the Preview project; it is source-parity testing, not a direct invocation of the hosted function or proof of all production constraints, storage, device or deployment behaviour. See the linked workflow evidence in the PR description.
2. **Permission catalogue is not role assignment.** The schema draft inserts permission definitions only. It deliberately does not assign any research permissions to Chairperson, Secretary General, Treasurer, Auditor, Project Officer, Mobilisation Officer, enumerators or any other role. Obtain explicit VDC approval for a role-to-permission matrix before assigning anything.
3. **Encryption key lifecycle is incomplete.** The private respondent and sensitive-answer RPCs store/return encrypted ciphertext, but the application-side key creation, device storage, backup/recovery, rotation, revocation and lost-device process are not implemented. Do not collect sensitive data until those controls have been independently reviewed.
4. **Consent withdrawal and identity retention RPCs are drafted and selected tests pass.** The current CI suite covers consent wording/version matching, repeated withdrawal, deletion of respondent-linked live identity/raw-answer material, retention scheduling restrictions and due-date anonymisation. VDC-approved retention periods, legal/operational holds, downstream copies/backups, and the governance process for already-published aggregate results remain open.
5. **Automatic calculator draft is implemented and selected tests pass, but it is not deployable.** The additive SQL draft calculates single-choice, multiple-choice, boolean, numeric and date aggregates from verified interviews using the revision-matched eligibility ledger. PostgreSQL runtime tests cover small-cell suppression, complementary suppression within one option distribution, typed calculations, multiple-response percentages, conditional hidden questions and sensitive-question omission. A separate repeated-query differencing threat review has now identified an unaddressed release blocker: the validator evaluates snapshots individually and does not compare overlapping/near-identical populations across publications. The calculator is not wired into Preview or hosted Supabase. Independent review, an approved cross-snapshot disclosure policy and adversarial tests are required before official statistics are generated.
6. **Tenant-isolation coverage is partial, not complete.** Local Supabase Auth/RLS tests have passed selected two-VDC reads, cross-VDC RPC denials, row reassignment/insert restrictions and protected identity/table checks. Remaining cases include a systematic guessed-UUID matrix across every resource, offline replay across tenant boundaries, exports/storage/caches/background jobs, and independent adversarial review.

7. **Repeated-query differencing is not controlled.** The calculator accepts caller-selected date windows, and publication validation is per-snapshot only. Two individually safe snapshots can differ by one known interview while all category counts remain at or above five. See `docs/research-statistics-disclosure-differencing-threat-review.md`. A fail-closed publication release gate has now been implemented and tested: without a VDC policy record plus independent enforcement-review evidence, the database blocks publication. This gate does not itself detect differencing. This remains a P0 release blocker; aggregate publication must stay disabled until a VDC-approved query policy is implemented across all output paths and DISC-DIFF-01 through DISC-DIFF-07 pass.

### P1 — Required before field testing

8. Validate all question types, option constraints, rule operators, missing/refused/not-applicable states, cycles and references to non-existent questions. Confirm the server and client conditional-logic results are identical.
9. Test idempotency for repeated interview creation and offline batch replay, including reuse of the same client ID with a different payload.
10. Confirm enumerators cannot read respondent identity, sensitive answers, other enumerators' interviews, review notes outside their scope, or unassigned questionnaire versions.
11. Confirm reviewer, verifier, finding approver, disclosure reviewer and publisher are independent actors where the workflow requires separation. Test attempted self-review and role overlap.
12. Verify event tables are append-only for authenticated users and every restricted identity/sensitive-data access creates an audit event with a non-empty purpose.
13. Validate small-cell disclosure controls, complementary suppression, rare-category combinations, location granularity and differencing attacks. A threshold of five alone does not guarantee anonymity.
14. Test consent decline, withdrawal, repeated withdrawal, retention date enforcement, identity anonymisation, interrupted interviews, offline devices, expired assignments, study pause/completion, and questionnaire version retirement.
15. Review every `SECURITY DEFINER` function owner, execute grant, search path, object qualification and explicit tenant/permission check. Confirm no function is accidentally executable by `anon` or `PUBLIC`.
16. Review database backups, logs, exports, analytics, error messages and client caches for accidental exposure of respondent identifiers or plaintext sensitive answers.

## 3. Required disposable test fixtures

Create synthetic fixtures only:
- VDC Alpha and VDC Beta.
- One approved member for each role under test in each VDC.
- Separate study creator, Secretary General reviewer, Chairperson/approver, enumerator, verifier, disclosure reviewer and publisher accounts.
- One approved study and at least two questionnaire versions, including a draft and a published version.
- Synthetic respondents and interviews covering consent, refusal, missing answers, conditional questions, sensitive answers and offline replay.
- Synthetic aggregate cells including values below, equal to and above the configured disclosure floor.

Never use actual Torro Bah household or individual records in the test environment.

## 4. Acceptance test matrix

| ID | Test | Expected result |
|---|---|---|
| TEN-01 | Alpha user reads Beta study/interview by UUID | No rows / denied |
| TEN-02 | Alpha RPC supplies Beta VDC ID | Permission denied |
| TEN-03 | Cross-VDC foreign-key combination | Constraint failure |
| PERM-01 | User without research permission invokes collection RPC | Denied |
| PERM-02 | New permission definitions exist without role mapping | No role gains access |
| COL-01 | Enumerator creates interview under active assignment with consent | Allowed |
| COL-02 | Enumerator creates interview without consent | Rejected |
| COL-03 | Enumerator accesses another enumerator's draft | Denied |
| OFF-01 | Same client submission ID and same content replayed | Idempotent result |
| OFF-02 | Same client batch ID with altered payload | Conflict/rejected |
| QST-01 | Published questionnaire version is edited | Rejected |
| QST-02 | Conditional rule references missing question or creates cycle | Rejected |
| REV-01 | Enumerator verifies own interview | Denied |
| REV-02 | Reviewer also attempts verification where independence is required | Denied |
| REV-03 | Unauthorised user inserts review event directly | Denied |
| PRIV-01 | Enumerator directly selects private respondent table | No access |
| PRIV-02 | Restricted-data read without purpose | Rejected |
| PRIV-03 | Restricted-data read with permission and purpose | Allowed and audit event created |
| PRIV-04 | Sensitive response without confirmed consent | Rejected |
| PRIV-05 | Respondent withdraws consent | Identity and linked raw answers erased; interview withdrawn and unlinked; immutable audit trail retained |
| PRIV-06 | Retention anonymisation before due date | Rejected |
| PRIV-07 | Due retention review with manager permission | Identity and all linked raw answer payloads erased; identity links severed; anonymisation audited |
| PRIV-08 | Private identity created with wording that differs from the published questionnaire | Rejected; exact consent wording and version must match |
| PRIV-09 | Repeat consent withdrawal request | Idempotent response; no data is recreated |
| PRIV-10 | Enumerator attempts retention scheduling or anonymisation before due date | Denied; only research manager may schedule, and anonymisation requires a due review date |
| FIND-01 | Finding approver is its preparer or prior reviewer | Denied |
| DISC-01 | Aggregate cell below disclosure floor | Publication rejected/suppressed |
| DISC-02 | Aggregate snapshot is published without disclosure review and approval | Denied |
| DISC-DIFF-01 | Two snapshots differ by one known interview while every cell remains at least five | Second publication blocked or privacy-preserving mechanism prevents inference |
| DISC-DIFF-02 | Same study queried with slightly shifted date bounds | Cross-snapshot overlap detected and blocked or safely transformed |
| DISC-DIFF-03 | Same source population is re-queried under a changed snapshot code | Snapshot code cannot bypass disclosure policy |
| DISC-DIFF-04 | Manually supplied aggregate payload attempts to bypass the calculator | Server-side disclosure policy still applies |
| DISC-DIFF-05 | Concurrent publication requests target overlapping populations | No race bypass; only policy-compliant outcome commits |
| DISC-DIFF-06 | Published snapshot is later withdrawn or corrected | Prior disclosure history remains effective |
| DISC-DIFF-07 | Dashboard, PDF/CSV export and public endpoint expose the same cohort | All output paths enforce the same publication policy |
| HIST-01 | Authenticated user updates/deletes lifecycle event | Denied |
| GRANT-01 | Anonymous role invokes any private-data RPC | Denied |
| GRANT-02 | Authenticated role has no direct write on interview/response lifecycle tables | Confirmed |

## 5. Suggested catalog inspection after applying drafts to a disposable database

Run the following read-only checks after both SQL drafts execute successfully:

```sql
-- All 19 expected research tables must exist and have RLS enabled.
select c.relname, c.relrowsecurity, c.relforcerowsecurity
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public'
  and c.relname like 'research_%'
  and c.relkind='r'
order by c.relname;

-- Review every research SECURITY DEFINER function and its search_path.
select p.proname, pg_get_function_identity_arguments(p.oid) as arguments,
       p.prosecdef, p.proconfig,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_can_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_can_execute
from pg_proc p
join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname like 'research_%'
order by p.proname;

-- Review explicit table privileges; pay special attention to private and batch tables.
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema='public'
  and table_name like 'research_%'
order by table_name, grantee, privilege_type;

-- Confirm that permission definitions exist, but inspect role mappings separately.
select permission_code, permission_name
from public.permissions
where permission_code like '%research%'
order by permission_code;
```

The catalog queries are inspection aids, not automated pass/fail assertions. Save their output with the test evidence and investigate every unexpected grant or missing RLS policy.

## 6. Automated source-level regression checks

A Node.js built-in test suite is maintained at `tests/research-sql-static.test.mjs` and runs through `.github/workflows/research-sql-static-checks.yml` on relevant branch pushes and pull requests.

The suite contains source-level guards for table/RLS/grants, function security configuration, permission mapping, offline revision handling, and respondent privacy lifecycle RPC structure. The current branch also runs the disposable PostgreSQL runtime assertions; check the latest GitHub Actions run for the result of the current change set.

These checks guard source structure and selected security invariants. They do not parse or execute PostgreSQL, simulate authenticated VDC users, prove RLS isolation, or establish that RPC workflows work at runtime. A successful static run is not a database security sign-off.

## 7. Release decision

The drafts remain design artefacts until:
- SQL execution succeeds in the ephemeral PostgreSQL compatibility harness, followed by full Supabase-specific integration tests on a separate disposable Supabase environment;
- all P0 and P1 tests pass with evidence;
- the VDC approves role/permission assignments and data-governance rules;
- encryption key lifecycle, approved retention rules and downstream erasure procedures are implemented;
- aggregate statistics are calculated from verified source records;
- the migration is reviewed independently and only then proposed for production approval.

**Do not merge, deploy, or collect real community data on the strength of this checklist alone.**


## 8. Current verified state and newly identified blocker (5 December 2026)

The current PR head's GitHub Actions run passed all three jobs:
- Static security/regression suite: 66 tests passed, 0 failed.
- Disposable PostgreSQL 17 runtime/catalog/grant suite: passed.
- Disposable local Supabase Auth/JWT/PostgREST integration: 46 tests passed, 0 failed.

These results close the specific test gaps described above only where the current tests exercise them. They do not close device encryption, offline client implementation, all-resource adversarial isolation, independent security review or production deployment gates.

The repeated-query differencing finding is documented in `docs/research-statistics-disclosure-differencing-threat-review.md`. It is not fixed by the current per-snapshot suppression helper or publication validator. Keep aggregate publication disabled until the VDC approves the disclosure-query policy, it is enforced server-side across every output path, and DISC-DIFF-01 through DISC-DIFF-07 pass in disposable PostgreSQL and local Supabase tests.


### Publication gate verification update (5 December 2026)

A new draft patch, `docs/sql-drafts/research-disclosure-publication-gate.sql`, creates a private, non-Data-API policy record and a database trigger that blocks aggregate publication unless both VDC policy approval and independent technical enforcement-review evidence are present. No policy row is seeded or enabled. The patch is included in both disposable PostgreSQL and local Supabase CI application sequences.

Verified workflow run: https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/47503049778, commit `cf8ba59e312b1df60bf4b381e45c4d67562a21b1`:
- Static suite: 67 passed, 0 failed.
- PostgreSQL 17 runtime/catalog/grant checks: passed, including locked-by-default and synthetic policy-authorised publication paths.
- Local Supabase Auth/JWT/PostgREST suite: 47 passed, 0 failed, including denial before policy evidence and success after synthetic test-only evidence.

The synthetic policy record exists only inside disposable CI databases. It is not a VDC approval. The gate does not solve repeated-query differencing; publication remains blocked until that separate policy and enforcement work is complete. No hosted Supabase changes, merge or deployment occurred.

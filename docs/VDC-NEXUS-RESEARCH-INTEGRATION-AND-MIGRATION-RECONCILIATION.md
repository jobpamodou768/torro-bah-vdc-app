# VDC Nexus — Research Integration and Migration Reconciliation Review

**Review date:** 2026-12-07  
**Scope:** Read-only review of research PR #14, its active-preview changes, and the migration ledgers of both connected Supabase projects.  
**Safety:** No hosted database, Auth setting, data, grants, policies, or deployment was changed.

## 1. Research PR #14 — selective code review

PR #14 remains a draft and is not merged. Its changed-file list contains no changes under `supabase/migrations/`. Research SQL remains in the research branch's draft/test locations and its isolated Supabase test harness; it has not been promoted into the root application migration directory.

### Active application authentication changes

The research branch changes `preview/app-v80.js` in these ways:

- Adds an authentication lifecycle generation counter so delayed asynchronous responses from an earlier session cannot continue initialising a later or signed-out session.
- Fails closed when the account cannot be verified, is missing, is inactive, or its VDC membership cannot be established.
- Adds a central `lockProtectedSession` routine that clears protected in-memory state, hides the authenticated workspace, resets identity and role context, and closes open dialogs.
- Handles Supabase `SIGNED_OUT` events as well as password-recovery events.
- Revalidates account status when the app returns to the foreground or receives focus.
- Preserves user-specific Officer Toolkit drafts in localStorage. The lock routine does not clear browser storage or delete IndexedDB data.

The new `tests/research-auth-session-lock.test.mjs` checks the central lock, local-draft preservation, external sign-out, explicit sign-out, stale asynchronous results, fail-closed account checks, foreground revalidation, and restoration of the correct user's local draft key.

**Review assessment:** This is a meaningful security and session-correctness improvement. The tests are source-contract tests; they do not replace real browser multi-account testing or live Auth/RLS tests. Before integration, add a browser-level scenario covering account A sign-in, account switch/sign-out during a delayed request, account B sign-in, and confirmation that no A data remains visible.

### Service-worker changes

The research branch changes `preview/sw-v95.js` from broad same-origin GET runtime caching to an explicit static-path allowlist. Unknown same-origin paths bypass Cache Storage. It also adds the research UI assets to the precache list and advances the cache version to `v108`.

**Review assessment:** This narrows the risk of caching future authenticated or dynamic same-origin responses. The static path list must be kept in sync with the app's actual asset references whenever files are added or renamed. Keep the allowlist approach.

### Active preview HTML

The research branch's `preview/index.html` loads the research interface script and CSS in addition to the active application client. The research interface remains a prototype and must not be treated as an approved real-data collection system.

### CI status and integration boundary

The recorded PR #14 CI run passed its three jobs: static/contract checks, disposable PostgreSQL checks, and isolated local Supabase Auth/RLS integration. Those tests use synthetic users and isolated infrastructure; they do not prove that the hosted Preview project has the same schema, policies, grants, secrets or configuration.

PR #14 remains a draft. Do not merge it wholesale. Integrate the auth and service-worker changes as individually reviewed changes after browser-level tests and source/asset compatibility checks.

## 2. Hosted migration ledger snapshot

The current read-only Supabase migration inventories show:

| Project | Project reference | Applied migration entries | First recorded version | Last recorded version |
|---|---|---:|---|---|
| Torro Bah Finance Preview | `vnzqwjzqbijilppzanod` | 79 | `20261130112921` | `20261204051903` |
| Generic project | `epijlomphuouyrucwcqg` | 13 | `20261130102043` | `20261201232419` |

The active preview client configuration points to Torro Bah Finance Preview. The generic project is a separate environment and must not be treated as a replica.

The repository inventory records 13 checked-in files in the root `supabase/migrations/` directory on main. Several checked-in migration filenames reuse timestamp prefixes, while the hosted ledgers use a different set of version identifiers. Some migration names are semantically similar (for example, officer reporting, membership cards, vacancy notifications and document access), but a matching name is not proof that the SQL content is identical.

PR #14 does not add or change root application migrations. Its research SQL remains separate from the root migration chain.


### Name-based candidate matches in the Preview ledger

A second comparison found 13 Preview ledger entries whose recorded names match the semantic names of the 13 checked-in root migration files. This is a **candidate filename/name correspondence only**, not proof of SQL identity:

| Preview applied version | Preview ledger name | Candidate checked-in file | Main-branch blob SHA |
|---|---|---|---|
| `20261202120848` | `officer_reporting_foundation` | `supabase/migrations/202612020001_officer_reporting_foundation.sql` | `18516b8ef79e7bcab411afe4a5c1f010d08d2073` |
| `20261202121220` | `officer_reporting_workflow_separation` | `supabase/migrations/202612020002_officer_reporting_workflow_separation.sql` | `7a48fd451140f90193fef4623f5ad20a86bb0ed6` |
| `20261202121339` | `officer_reporting_version_snapshots` | `supabase/migrations/202612020003_officer_reporting_version_snapshots.sql` | `c722a0b2dc7928efbf47758844de3103eebcbca5` |
| `20261202135210` | `officer_report_duplicate_guard` | `supabase/migrations/202612020002_officer_report_duplicate_guard.sql` | `f675bf7570f46bc3b39e971c41f97064d9ad959f` |
| `20261202143509` | `require_resubmission_before_review` | `supabase/migrations/202612020003_require_resubmission_before_review.sql` | `1fe25d1ac9d89eb3c43302db5361c4d58240bd23` |
| `20261202160137` | `shared_officer_toolkit_records_foundation` | `supabase/migrations/202612020004_shared_officer_toolkit_records_foundation.sql` | `4ddb9baf5e14bddb6d95e508ba57ac474d401e30` |
| `20261202160243` | `shared_officer_records_active_account_read_policy` | `supabase/migrations/202612020005_shared_officer_records_active_account_read_policy.sql` | `a996bb6566f5e3e73d65194a14478af5ee5cedd7` |
| `20261202161602` | `secretary_general_read_only_finance_visibility` | `supabase/migrations/202612020006_secretary_general_read_only_finance_visibility.sql` | `559103cfd078230e96e9291d6a846708cb1532f6` |
| `20261202165155` | `officer_vacancies_and_member_applications` | `supabase/migrations/20261202170000_officer_vacancies_and_member_applications.sql` | `5f308d94836cd56f7320110b99866c5f524e3788` |
| `20261202165602` | `secure_officer_vacancy_workflow` | `supabase/migrations/20261202173000_secure_officer_vacancy_workflow.sql` | `ddc7193e14f15cb014ef0425d6edb3638123293e` |
| `20261203011914` | `approved_member_vacancy_access_and_notifications` | `supabase/migrations/20261203120000_approved_member_vacancy_access_and_notifications.sql` | `858e95338dcb089846e5a5c15ebf7304ae502da5` |
| `20261203154854` | `document_view_only_chairperson` | `supabase/migrations/20261203160000_document_view_only_chairperson.sql` | `2887f8b5ecf12eace923364d2e9e1d773e7a0521` |
| `20261203160539` | `member_governance_document_access` | `supabase/migrations/20261203180000_member_governance_document_access.sql` | `aa049d2e94f7a7fc74df9e7d5f5f56b423a2ccb6` |

The Preview ledger has **13 same-named candidates and 66 entries without a same-named file** in the current root migration directory. The generic project's 13 ledger entries have no same-named candidate among those 13 current root files. A further read-only inspection found that both projects retain SQL statement text in `supabase_migrations.schema_migrations.statements`. This recovered 91 non-null SQL snapshots: 78 of 79 Preview entries and all 13 Generic entries. One Preview entry (`multi_currency_foundation`) has a null statement payload and remains unrecovered.

Four snapshots have deliberate redactions of fixed VDC/auth identifiers and/or personal membership details before being placed in the repository. The original statements remain in the hosted migration ledger; the redacted archive copies are deliberately non-executable. No SQL was run.

A direct comparison of the 13 same-named Preview candidates against the current root migration files found **5 exact statement matches and 8 differences**. The recovered ledger snapshots preserve the applied SQL versions for all 13 candidates. The Generic project's 13 statements were also recovered even though there are no same-named root migration files.

The checked-in filenames reuse the `202612020002` prefix for two different files and the `202612020003` prefix for two different files. This is an additional reason not to infer ordering or migration identity from filenames alone. See [the migration recovery register](https://github.com/jobpamodou768/torro-bah-vdc-app/pull/22) and its draft PR for the archived snapshots and row-by-row inventory.


### Current schema-footprint corroboration

A read-only catalog query against Finance Preview also found the following objects associated with the 13 candidate migration themes:

- Tables: `vdc_officer_reports`, `vdc_officer_report_events`, `vdc_officer_toolkit_records`, `vdc_officer_vacancies`, `vdc_officer_position_applications`, `vdc_officer_vacancy_notifications`, and `vdc_documents`.
- Report and toolkit policies: authenticated SELECT/INSERT and draft-update policies on the expected report/toolkit tables.
- Vacancy/application policies: authenticated SELECT/INSERT policies on the expected vacancy and application tables; the current application table did not show the original UPDATE policy, consistent with later hardening migrations having replaced the initial policy set.
- Document policies: authenticated SELECT and INSERT policies on `vdc_documents`.
- Functions: the expected report submit/resubmit/review/event functions, duplicate-report guard, vacancy publication/review functions, approved-member helper(s), permission-list helper, and vacancy-notification function were present.
- Triggers: `trg_log_vdc_officer_report_event`, `trg_prevent_duplicate_vdc_officer_report`, and `trg_notify_approved_members_officer_vacancy` were present on the expected tables.

This object footprint **corroborates that the related feature families exist in the current Preview schema**. It still does not prove that the hosted applied SQL is byte-for-byte identical to the candidate files, that all intermediate migrations ran in the same order, or that the current policies/functions have no later modifications. Preserve the status **candidate/unverified** until function definitions, policy expressions, grants, triggers, constraints and file content hashes have been compared.


## 2.1 Selective preview hardening now staged on the automation branch

The session-lock and static-cache changes reviewed in PR #14 have now been copied selectively into `automation/vdc-nexus-foundation`, without copying the Research interface or Research assets:

- `preview/app-v80.js`: central session lock, external sign-out handling, stale-request generation guards, fail-closed account checks and foreground account revalidation.
- `preview/sw-v95.js`: explicit allowlist for the existing Torro Bah preview's static assets only; cache version advanced from `v105` to `v106`. Research assets are intentionally not included.
- `tests/security/preview-auth-session-lock.test.mjs`: eight source-contract regression tests, including local-draft preservation.
- `tests/security/preview-service-worker-allowlist.test.mjs`: four checks for asset coverage, allowlist enforcement and successful-response caching.
- `package.json` and the GitHub Actions workflow: the security tests run before the Playwright browser smoke tests.

The current automation branch therefore carries a **selective hardening implementation**, while PR #14 remains unchanged and continues to hold the larger research foundation. This reduces the need to merge PR #14 wholesale.

The change remains on the draft automation PR. It has not been deployed to GitHub Pages or copied to the interim app. The GitHub Actions run for commit `1cd25f544c66986efb45bc481bcc9103c5c3a24b` is the first run configured to execute both the new security tests and the existing browser suite; record its final result before considering this code ready for review.

## 3. Migration reconciliation conclusion

**The migration sources are now substantially recovered, but the migration history and live schemas are not yet reconciled.** In particular:

1. The Preview ledger has 79 applied entries, while the root repository migration directory is recorded as containing 13 files.
2. The generic project's 13-entry ledger is distinct from the Preview ledger.
3. Migration version identifiers in the hosted ledgers do not line up with the timestamp prefixes of the checked-in files.
4. Similar migration names do not establish byte-for-byte or semantic equivalence.
5. Some branch-specific migrations may have been applied to Preview without their original source being present on main.

This is a release-blocking provenance issue, not a reason to reset or repair either database.

### Required next reconciliation work

The row-by-row recovery register is staged in draft PR #22. The officer-report foundation's one structural difference was traced to two later recorded policy-scope migrations; current live INSERT, UPDATE and event SELECT policies use the qualified references from those follow-up migrations. Seven other non-exact root candidates differ only by comments/formatting after normalization. A preserved historical finance branch provides 18 additional migration candidates for SQL-bearing rows: seven exact matches, seven comment/format-normalized matches and four structural differences requiring review. Its schema-capture drafts normalize identically to 13 initial schema/function ledger statements; the two constraint migrations remain a combined non-exact draft. A same-name historical currency migration candidate was found for the null-payload entry, but exact identity cannot be proven. Remaining work is to review the four structural finance differences and compare all recovered/candidate statements against current live schema, grants, triggers, constraints, storage policies and data effects. Do not create a replacement migration or mark a migration as applied just to make the lists align.

### Prohibited until reconciliation is complete

- `supabase link` to either hosted project for migration deployment;
- `supabase db push`, remote reset, migration repair or migration-version stamping;
- applying a guessed “missing” migration;
- creating a new hosted project or branch that could incur charges without a separately agreed plan;
- merging research SQL into the root migration chain.

## 4. Current decision

| Area | Status | Decision |
|---|---|---|
| PR #14 auth/session-lock changes | Reviewed at source level | Retain; require browser multi-account test before integration |
| PR #14 service-worker allowlist | Reviewed at source level | Retain; require asset-path regression check |
| Research UI | Prototype | Synthetic/test data only |
| Research SQL | Isolated drafts and test harness | Do not promote to root migrations yet |
| Preview migration ledger | 79 applied entries; 78 SQL payloads recovered; one null payload has a historical candidate | Root and historical branch comparisons recorded in PR #22; four finance candidates require structural review |
| Generic project migration ledger | 13 applied entries; all 13 SQL payloads recovered | Two historical branch candidates corroborated; archive staged in PR #22 |
| Hosted database changes | None | Preserve current state |
| PR #14 | Draft, unmerged | Keep draft pending review gates |

## 5. Explicit limitations

This review did not perform a full diff of every SQL statement across every historical branch, a penetration test, a production restore test, or an independent security audit. The migration counts are a snapshot of the connected projects at the review date. No claim is made that VDC Nexus or the Torro Bah preview is production-ready.

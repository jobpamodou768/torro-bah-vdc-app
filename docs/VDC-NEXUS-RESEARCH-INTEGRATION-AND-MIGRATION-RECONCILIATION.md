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

## 3. Migration reconciliation conclusion

**The checked-in migration history and both hosted migration ledgers are not yet reconciled.** In particular:

1. The Preview ledger has 79 applied entries, while the root repository migration directory is recorded as containing 13 files.
2. The generic project's 13-entry ledger is distinct from the Preview ledger.
3. Migration version identifiers in the hosted ledgers do not line up with the timestamp prefixes of the checked-in files.
4. Similar migration names do not establish byte-for-byte or semantic equivalence.
5. Some branch-specific migrations may have been applied to Preview without their original source being present on main.

This is a release-blocking provenance issue, not a reason to reset or repair either database.

### Required next reconciliation work

Build a row-by-row migration evidence register with:

- hosted project reference;
- applied migration version and recorded name;
- candidate repository branch and exact SQL file path;
- file blob SHA and SQL content hash;
- dependency order;
- schema objects created or changed;
- evidence that the hosted migration's effect matches the candidate source;
- unresolved differences and disposition.

Use read-only catalog inspection and source-file comparison. Where no exact source can be established, mark the migration as **unmapped** rather than guessing. Do not create a replacement migration or mark a migration as applied just to make the lists align.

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
| Preview migration ledger | 79 applied entries | Unmapped pending evidence register |
| Generic project migration ledger | 13 applied entries | Separate mapping required |
| Hosted database changes | None | Preserve current state |
| PR #14 | Draft, unmerged | Keep draft pending review gates |

## 5. Explicit limitations

This review did not perform a full diff of every SQL statement across every historical branch, a penetration test, a production restore test, or an independent security audit. The migration counts are a snapshot of the connected projects at the review date. No claim is made that VDC Nexus or the Torro Bah preview is production-ready.

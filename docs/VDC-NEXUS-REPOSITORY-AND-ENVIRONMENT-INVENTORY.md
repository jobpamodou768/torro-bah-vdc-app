# VDC Nexus — Repository, Branch and Environment Inventory

**Audit date:** 2026-12-07  
**Branch:** `automation/vdc-nexus-foundation`  
**Scope:** Read-only repository and Supabase inspection; no hosted data or settings changed.

## 1. Active application path

The actual preview application is served from `preview/index.html`, not the root prototype. The inspected active preview loads:

- `preview/config-v51.js` — public Supabase URL/key and auth redirect configuration.
- `preview/app-v80.js` — active application client.
- `preview/sw-v95.js` — active service worker.
- `preview/styles-v60.css`, QR libraries and the VDC icon.

The active preview configuration points to the Supabase project named **Torro Bah Finance Preview** (`vnzqwjzqbijilppzanod`). The root README and root `app.js` describe an older local-only prototype and must not be used as the source of truth for current preview behaviour.

## 2. Branch inventory and reconciliation decisions

The repository had 29 named branches in the audit snapshot, including this new automation branch. Branch comparisons below are against `main`. Ahead/behind figures describe Git history, not feature completeness.

### Preserve as independent work; do not merge wholesale

| Branch | Difference from main | Audit decision |
|---|---:|---|
| `feature/research-community-intelligence-foundation` | 958 ahead / 129 behind; 162 changed files | Major research foundation: 20 questionnaire areas, schemas, security/workflow designs, SQL drafts, research UI and 41 test files. Open a draft integration PR and run its isolated checks. |
| `preservation/complete-system-baseline-2026-12-05` | Identical to research branch | Preservation copy; keep intact. |
| `feature/research-device-held-encryption-adr` | 434 ahead / 129 behind; 65 changed files | Separate device-key/encryption architecture and Android proof-of-concept. Keep distinct pending security review. |
| `fix/android-emulator-kvm-ci` | 923 ahead / 129 behind; 149 changed files | Overlaps research history but is not identical; compare carefully. |
| `fix/android-emulator-kvm-startup` | 429 ahead / 129 behind; 64 changed files | Separate Android CI work; keep distinct. |
| `feature/finance-review-receipts` | 139 ahead / 536 behind; 66 changed files | Significant finance work and schema documentation; reconcile individually. |
| `feature/financial-transactions` | 7 ahead / 538 behind; 2 changed files | Finance UI/source changes; reconcile individually. |
| `finance-review-receipts` | 14 ahead / 536 behind; 5 changed files | Finance receipt and notification work; compare with the larger finance branch. |
| `feature/document-management-foundation` | 4 ahead / 161 behind; 4 changed files | Document feature branch; inspect migration and UI dependencies. |
| `feature/document-role-permissions` | 5 ahead / 160 behind; 4 changed files | Document access controls; inspect with document foundation. |
| `feature/member-governance-document-access` | 5 ahead / 159 behind; 5 changed files | Governance/document access; reconcile with document branches. |
| `feature/officer-reporting-foundation` | 11 ahead / 276 behind; 6 changed files | Officer reporting schema/UI foundation; compare against already deployed preview migration ledger. |
| `research-statistics-foundation` | 4 ahead / 129 behind; 3 changed files | Separate research schema/workflow migrations; compare with larger research foundation. |
| `fix/approved-member-account-provisioning` | 1 ahead / 158 behind; 1 changed file | Account provisioning migration; review against current auth/account model. |
| `preview/assistant-treasurer-posting` | 4 ahead / 133 behind; 3 changed files | Finance-role diagnostic; test against separation-of-duties requirements. |
| `diagnostic/assistant-treasurer-finance-access` | 2 ahead / 131 behind; 1 changed file | Diagnostic only; do not merge as product code without review. |
| `diagnostic/assistant-treasurer-visible-diagnostic` | 3 ahead / 130 behind; 2 changed files | Diagnostic only; do not merge as product code without review. |
| `fix/role-profile-report-review` | 2 ahead / 163 behind; 2 changed files | Older UI/report fix; reconcile only if still applicable. |
| `fix/force-preview-v75-cache-refresh` | 4 ahead / 162 behind; 4 changed files | Older preview/cache fix; supersession needs verification. |
| `torro_bah_testing` | 3 ahead / 592 behind; 1 changed file | Old test branch; inspect before reuse. |

### Isolated or preservation branches

| Branch | Difference from main | Audit decision |
|---|---:|---|
| `interim/torro-bah-record-keeping-app` | 1,368 ahead / 129 behind; 189 changed files | Freeze and preserve as the independent interim app. Do not merge into full system. |
| `preservation/interim-app-baseline-2026-12-07` | Identical to main | Preserve baseline snapshot. |
| `feature/app-wide-action-status-2026-12-07` | 40 ahead / 0 behind; 6 files | Changes only interim-app files and interim APK workflow; keep isolated. |
| `fix/android-encrypted-backup-export-2026-12-07` | 10 ahead / 0 behind; 5 files | Changes only interim-app files and interim APK workflow; keep isolated. |
| `fix/interim-no-login` | Identical to main | No unique changes relative to main. |
| `apk/original-app-inspection` | 1 ahead / 0 behind; 1 file | APK workflow inspection; do not use as full-system release pipeline. |
| `branding/app-icon` | 6 ahead / 542 behind; 5 files | Older branding branch; compare assets only if needed. |
| `docs/master-development-guide` | 2 ahead / 129 behind; 2 files | Documentation-only branch; preserve and reconcile. |

### Key ancestry finding

The research branch and `preservation/complete-system-baseline-2026-12-05` are exactly identical. The Android CI branches are not identical to the research branch. The feature branches have different merge bases and significant behind counts, so a normal bulk merge risks overwriting newer preview code or duplicating migrations. Use file-level reconciliation and migration dependency review.

## 3. Supabase environment inventory

Two active hosted Supabase projects are visible through the connected account:

| Project | Project reference | Region | Observed role |
|---|---|---|---|
| Generic project, `jobpamodou768's Project` | `epijlomphuouyrucwcqg` | us-east-2 | Separate active project; not referenced by the current preview config. |
| `Torro Bah Finance Preview` | `vnzqwjzqbijilppzanod` | eu-west-1 | Project referenced by the active preview configuration. |

Both contain VDC membership/role and finance structures. The Finance Preview project additionally has the officer reporting, vacancies, notifications, currency and document structures visible in its schema inventory. Both projects contain synthetic/test records; neither should be treated as an empty database.

The checked-in main branch has 13 migration files, including duplicate timestamp prefixes. The Finance Preview hosted migration ledger contains a much larger sequence of applied migrations. The generic project has its own separate migration ledger. Exact source-to-hosted migration correspondence is not yet proven.

**Safety decision:** No `supabase link`, `db push`, `db reset`, migration repair, project creation, or production-setting change. First establish which project is canonical for development, which is the future production environment, and how every applied migration maps to source files.

## 4. Active preview security and reliability observations

The active `app-v80.js` uses Supabase password sign-in. No self-service sign-up flow was found. Account provisioning is a separate workflow and must be verified independently.

The app keeps a user-specific local Officer Toolkit draft cache in browser localStorage and also has a shared cloud record path. This means Supabase connection alone does not mean every record is cloud-only or encrypted locally. Preserve device drafts during any session-lock or storage improvement.

The inspected active auth-state listener handles password recovery but does not centrally lock the workspace on an external `SIGNED_OUT` event. The research branch contains a central session-lock implementation and regression test that preserves local drafts.

The main branch service worker caches successful same-origin GET responses beyond a strict static-asset allowlist. The research branch contains a path allowlist and regression test that restricts runtime caching to known static assets.

Supabase advisor checks report multiple security warnings, including SECURITY DEFINER functions callable by `anon`. Some functions may be intended as internal triggers or public verification endpoints; review function-by-function and test expected callers before changing grants. Leaked-password protection is disabled in the generic project. No changes were made.

## 5. Recommended integration sequence

1. Open the research foundation as a draft PR against main. Run its existing Node, disposable PostgreSQL and local Supabase test jobs. Do not merge until all checks and code review pass.
2. Review the active app-v80 session-lock and service-worker allowlist changes independently; preserve local draft data.
3. Build a migration reconciliation ledger for both Supabase projects. Do not apply migrations while the mapping is uncertain.
4. Reconcile finance, officer reporting, document access and account provisioning branches by dependency order and tests.
5. Establish the Supabase CLI workflow against disposable/local environments only.
6. Add Playwright browser/mobile tests after the active preview has a stable test fixture and deterministic sign-in setup.
7. Create a separate full-system Android build pipeline; do not reuse the interim APK source or package identity.

## 6. Explicitly not done

- No branch merged or deleted.
- No live Supabase data, schema, auth setting or permission changed.
- No APK generated or represented as a full-system build.
- No real member, financial or research information used in testing.

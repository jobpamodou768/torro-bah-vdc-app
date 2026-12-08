# Research, Statistics & Community Intelligence
## Foundation specification — independent development workstream

**Status:** Foundation design for review and implementation  
**Target:** Multi-VDC platform; initial deployment context: Torro Bah VDC, Lower Baddib District, North Bank Region, The Gambia.  
**Isolation rule:** This workstream is developed on `feature/research-community-intelligence-foundation`. It does not change the live application, the Preview deployment, either Supabase database, finance workflows, or existing officer reporting.

## 1. Approved scope

The module is an independent, secure community research and statistical system. It supports structured baseline studies, recurring surveys, targeted interviews, community needs assessments, institutional mapping, project impact studies, and evidence-based development planning.

The user-approved questionnaire catalogue contains these 20 instruments:

1. Population and Demographics
2. Households and Families
3. Ethnic and Cultural Composition
4. Religion and Institutions
5. Education and Literacy
6. Employment and Occupations
7. Agriculture and Livestock
8. Health and Welfare
9. Disability and Inclusion
10. Housing and Living Conditions
11. Water and Sanitation
12. Infrastructure and Facilities
13. Youth
14. Women
15. Business and Entrepreneurship
16. Environment and Natural Resources
17. Community Organisations
18. Needs and Priorities
19. Village Assets and Resources
20. Development Project Impact

Each instrument has its own versioned question set, respondent eligibility, consent language, required/optional fields, skip logic, validation rules, review status, statistics and reports. Question wording and response choices must be field-tested before being treated as an approved instrument.

## 2. Adaptive interview engine

An interview begins by classifying the respondent and the purpose of the interview. Supported respondent types:

- Household representative / household
- Individual
- Institution or public service
- Business or enterprise
- Community group or organisation

Respondents may have multiple roles. The interview engine can therefore activate more than one relevant section. For example, a respondent who is both a mason and a farmer can receive construction-related and agriculture-related sections when relevant.

Question behaviour must support:

- Conditional skip logic and branching
- Follow-up questions based on answers
- Multiple selections and multiple roles
- Not applicable, don't know, and prefer-not-to-answer responses where appropriate
- Field-level validation and enumerator guidance
- Draft saving, resume, and controlled resubmission
- Version-pinned interviews so a questionnaire update never silently changes an interview already in progress

## 3. Research lifecycle and authority

Every research project and submitted interview follows a traceable lifecycle:

`draft → submitted → under_review → verified → approved → published`

A reviewer may return a submission for correction with a recorded reason. Revisions create history; they do not erase the earlier submission or review events. Only approved, quality-checked results can contribute to official VDC statistical profiles, officer reports, proposals or development plans. Publication is a separate decision from approval.

The module must use specific permissions rather than assuming every VDC officer can access raw research records. The initial permission design is:

- `manage_research`: configure studies, questionnaires and fieldwork assignments
- `collect_research`: conduct assigned interviews and submit responses
- `review_research`: quality review and return submissions for correction
- `verify_research`: verify evidence and data quality
- `approve_research_findings`: approve findings for official use
- `publish_research_statistics`: publish approved, disclosure-checked aggregates
- `view_research_aggregates`: view approved aggregate statistics
- `view_restricted_research`: access restricted respondent-level records when specifically authorised
- `audit_research_history`: inspect access and lifecycle history

These are proposed module permissions, not automatic role assignments. Role-to-permission mapping must be explicitly reviewed and approved before activation. A person must not approve their own submission or bypass a required review stage.

## 4. Privacy, consent and ethical safeguards

- Participation is voluntary and the purpose of each study must be explained before collection.
- Sensitive questions are optional, purpose-specific, clearly labelled, and may be skipped without blocking the interview.
- Do not collect sensitive attributes unless there is a documented, necessary purpose and appropriate consent.
- Separate respondent identity/contact details from research answers. Use a random respondent key to link them only where needed.
- Apply least-privilege, VDC-scoped Row Level Security (RLS), explicit database grants, and access logging.
- Enumerators see only studies and assignments they are authorised to conduct.
- Public/community reports use aggregates, not identifiable records. Apply small-cell suppression and disclosure review before publication.
- Retention, correction, withdrawal, export and deletion rules must be defined for each study; legal or safeguarding holds must be respected.
- Never place names, phone numbers, exact household identifiers or free-text identifying details in public statistical outputs.

Ethnic/cultural composition and religion/institutions are included in the approved questionnaire catalogue, but any such questions must be optional, justified by the study purpose, consent-based, access-restricted, and excluded from public outputs unless disclosure-safe and specifically approved.

## 5. Offline fieldwork and synchronisation

Fieldwork must work on Android phones and support intermittent or absent connectivity. The client should save drafts locally, show clear sync state, retry safely, and avoid duplicate submissions through idempotent submission identifiers.

Sensitive offline records must not be stored as readable plaintext in browser localStorage. The implementation design should use encrypted IndexedDB storage, device/session-bound key handling, automatic lock/expiry, and a clear sign-out/device-loss procedure. If secure encryption cannot be guaranteed on a device, restricted fields must be unavailable offline on that device.

Sync must preserve questionnaire version, respondent key, enumerator, timestamps and revision history. Conflicts must be surfaced for resolution rather than silently overwriting server data.

## 6. Proposed data model

The first database design should be additive and VDC-scoped. Proposed entities:

| Entity | Purpose |
|---|---|
| `research_studies` | Study purpose, scope, owner VDC, dates, status and approval route |
| `research_questionnaires` | Stable instrument identity and category |
| `research_questionnaire_versions` | Immutable published versions and consent text |
| `research_questions` | Ordered questions, response type, sensitivity and validation metadata |
| `research_question_options` | Controlled response options and codes |
| `research_question_rules` | Skip/branch conditions and follow-up rules |
| `research_assignments` | Enumerator assignments and geographic/target scope |
| `research_respondents_private` | Restricted identity/contact data, separate from answers |
| `research_interviews` | Interview metadata, respondent type, consent, version and lifecycle status |
| `research_responses` | Version-bound answers keyed by interview and question |
| `research_review_events` | Append-only review, verification, approval and return history |
| `research_findings` | Reviewed interpretation and evidence references |
| `research_aggregate_snapshots` | Approved, disclosure-checked statistics for reporting |
| `research_access_events` | Auditable access to restricted records and exports |

Use foreign keys that enforce VDC consistency, restrictive deletion for official records, indexes for VDC/study/status/time queries, and JSON only for extensible answer payloads where a typed relational design is not suitable. Do not duplicate the existing membership, role, VDC or officer identity tables.

Because Supabase now requires explicit Data API exposure grants for newly created public tables, every table must be assessed individually. Enable RLS before granting authenticated access; grants and RLS are separate controls. No blanket grants or permissive cross-VDC policies.

## 7. Statistics and official outputs

Statistics are generated per questionnaire and per study, with filters for period, geography, respondent type and relevant non-sensitive dimensions. Outputs include counts, proportions, distributions, comparisons across approved periods, missing-data rates and methodology notes. Every figure must show its denominator, collection period, source instrument/version and approval status. Small or sensitive groups must be suppressed where re-identification is possible.

Approved aggregate snapshots may feed the VDC community profile, officer reports, project proposals and development plans. Draft, unverified or unapproved findings must never appear as official statistics.

## 8. Delivery sequence

1. Confirm database integration points and permission conventions in the Preview schema.
2. Finalise the additive schema and RLS/grant matrix.
3. Build the questionnaire catalogue and versioned adaptive interview engine.
4. Build encrypted offline fieldwork and safe synchronisation.
5. Build review, verification, approval and publication workflow.
6. Build questionnaire-level statistics, community profile and exports.
7. Run cross-VDC isolation, permission, consent, offline, sync, audit and disclosure tests.
8. Integrate through a reviewed pull request only after independent testing.

## 9. Explicit non-goals for the foundation stage

- No changes to the live/main Supabase project.
- No changes to the Preview Supabase database or deployed Preview interface.
- No automatic assignment of research permissions to existing officers.
- No collection of real community data during development.
- No invented baseline figures, population counts, prices or findings.
- No publication of raw interview records.

## 10. Acceptance criteria

The foundation is ready to move into implementation only when the schema supports multiple VDCs without cross-tenant leakage; questionnaire versions are immutable once used; consent and sensitive-question controls are enforceable; respondent identity is separated from answers; review/approval history is append-only; offline sync is idempotent; and only approved, disclosure-safe aggregates can feed official outputs.


## 10. Current engineering state (4 December 2026)

Implemented as reviewable drafts on this feature branch:

- VDC-scoped schema with composite tenant relationships and RLS/grant scaffolding
- Conditional rule evaluator, question-state RPC and structural questionnaire validator
- Questionnaire publication RPC that calls the validator and blocks post-publication edits
- Sensitive-answer storage for ciphertext only, per-answer consent metadata and audited restricted-read RPC
- Response batch idempotency ledger, assignment checks and stale-revision handling
- Append-only event protections and immutable published questionnaire content
- Static mobile interface prototype; no data collection or Supabase calls

Additional study-management foundation added on 4 December 2026:
- Permission-gated study list/create/update, published-questionnaire attachment and controlled study-state transition RPC draft.
- Study configuration writes are revoked from direct authenticated table access; changes are routed through SECURITY DEFINER functions with empty search_path.
- Study lifecycle events are recorded in a separate append-only event table. A study cannot become active without at least one published instrument; active studies must be paused before configuration edits.
- Disposable PostgreSQL and static tests now include study RPC security, grant and audit-history assertions.

Not yet completed or verified:

- SQL execution and automated PostgreSQL tests on an isolated Supabase branch
- Key management, recovery, rotation and secure device-bound offline encryption
- Consent withdrawal, retention/anonymisation and respondent identity management RPCs
- Automated calculation of aggregate statistics from verified raw responses
- End-to-end PostgreSQL execution, security and disclosure test suites
- End-to-end Android integration and adversarial cross-VDC/permission testing

The SQL files remain drafts under `docs/sql-drafts/`. No migration has been run, no role permissions have been assigned, and no live deployment has occurred. Do not collect real community data with this prototype.


### Study management RPC runtime verification (4 December 2026)

- Added `docs/sql-drafts/research-study-management-rpc-draft.sql` with permission-gated list/create/update, published-questionnaire attachment and controlled study-state transition functions.
- Added `research_study_events` as an append-only, VDC-scoped audit ledger.
- Revoked direct authenticated INSERT/UPDATE/DELETE grants on study and study-instrument configuration tables; authorised changes use SECURITY DEFINER RPCs with an empty search path.
- Study activation requires at least one published questionnaire version. Configuration edits are allowed only while a study is draft or paused. Study state transitions are explicitly constrained.
- Runtime tests cover denied activation without a published instrument, successful published instrument attachment, prevention of edits while active, pause/edit/reactivate/complete/archive, and the expected append-only lifecycle event count.
- GitHub Actions run 47363954679: static-security-checks **passed** and PostgreSQL 16 runtime/catalog/grant checks **passed**. The test database is disposable and uses compatibility stubs; this is not validation against live Supabase Auth or production permission configuration.

This remains draft-only. No SQL was deployed, no research role permissions were assigned, and no live data was collected.


### Statistics review RPC verification (4 December 2026)

- Added `docs/sql-drafts/research-statistics-review-rpc-draft.sql` with VDC-scoped aggregate snapshot listing and snapshot lifecycle-event history functions.
- Aggregate-only viewers are restricted to approved/published snapshots and cannot read internal review events. Workflow officers can inspect the records allowed by their explicit permissions.
- Added runtime checks for aggregate-only visibility, draft exclusion, authorised event-history access and cross-VDC denial.
- GitHub Actions run 47364537584: static-security-checks **passed** and PostgreSQL 16 runtime/catalog/grant checks **passed**.

The statistics review SQL remains a draft. The UI is still disabled and non-persistent pending real Supabase permission-engine testing and an explicitly authorised migration/deployment process.


### Study form preview validation (4 December 2026)

- Added a local-only Study Management form preview for study code, title, purpose, methodology and optional dates.
- The preview mirrors server-side format/length/date checks and reports validation results in memory only. It does not create a study, persist inputs, call Supabase or transmit data.
- Static UI regression tests and the disposable PostgreSQL runtime/catalog/grant job both passed in GitHub Actions run 47364861447.


### Free-source catalogue and PostgreSQL 17 security checks (4 December 2026)

- Added a dedicated **Free public data sources** page to the non-collecting Research preview. It links to GBoS census/statistical downloads and microdata catalogue, GDHS reports, MICS access, UN SDG country profile, WHO country data and UNFPA census publication.
- The page clearly distinguishes public reports/catalogues from microdata that may require registration, approval or licence conditions. It warns that national and regional statistics must not be presented as Torro Bah village figures.
- Updated the disposable GitHub Actions PostgreSQL service from version 16 to **version 17**, matching both connected Supabase projects (PostgreSQL 17.12).
- Read-only inspection of Main and Finance Preview confirmed there are still **zero live `research_*` tables**. No schema or permission changes were made to either project.
- The inspection also confirmed that existing public-schema default ACLs grant broad table/function/sequence privileges to client roles for objects created by the database owner roles. The research schema draft now explicitly revokes table access from `PUBLIC`, `anon` and `authenticated` before granting only the intended minimum access. The runtime assertion now fails if any research table has direct anonymous read/write privileges.
- GitHub Actions run 47367968880 on commit `b1ef7b9a18bf80feff09bd821e81e51c73c3b312`: static-security-checks **passed** and PostgreSQL 17 runtime/catalog/grant checks **passed**.
- The public data-source UI tests are being run on the latest commits. All external links are read-only links; the preview still has no data-collection, persistence, network-fetch or Supabase integration.

No paid Supabase branch was created. No research SQL was deployed and no real community information was collected.


### External statistics and indicator register (4 December 2026)

- Added `docs/research-external-statistics-indicator-register.md` defining source provenance, access/licence classification, evidence type, geographic resolution, reference periods, methodology, quality review and official-report restrictions.
- Added `docs/sql-drafts/research-external-statistics-register-draft.sql` with VDC-scoped source, observation and append-only event tables; composite tenant foreign keys; explicit RLS; direct-write revocation; and minimum authenticated SELECT grants guarded by VDC permissions.
- The observation model preserves the source's own geographic label, source locator, reference period, evidence type, numeric/original value, units, numerator/denominator, caveats and revision lineage. A village-specific label is constrained to settlement-level geography with an explicit normalized geography name.
- Added four proposed permission catalogue entries. No role permissions were assigned.
- Added static tests and PostgreSQL 17 CI execution/catalog assertions. GitHub Actions run 47369308675: the external register SQL executed successfully and all runtime catalog/grant assertions passed; the static suite exposed one case-normalisation assertion issue, which was corrected.
- Latest run 47369401930: static-security-checks **passed (44/44 tests)**. PostgreSQL 17 runtime job was still running at the time of this update.

The register remains a draft. No live Supabase objects, real external values or role assignments were created. RPC lifecycle commands, actor separation, revision submission and review/approval workflow, report integration and a non-collecting preview page remain future work.

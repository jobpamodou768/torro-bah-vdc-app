# Statistical Indicator Catalogue — Implementation Readiness Audit

**Audit date:** 2026-12-10  
**Audited branch:** `feature/research-instrument-consent-binding-2026-12-09`  
**Design branch:** `feature/research-indicator-catalogue-design-2026-12-10`  
**Status:** Pre-implementation audit; no database changes made.

## 1. Existing database patterns verified

The repository's current migrations establish these relevant patterns:

- `research_studies` is VDC-scoped and has a composite unique key on `(id, vdc_id)`.
- `research_instruments` is bound to its study and VDC with a composite foreign key; instrument versions are unique within a VDC/study/code.
- Instrument approval is a separate permission from instrument management. The approval routine rejects self-approval and checks the submitted record.
- Instrument content is represented by a SHA-256 digest. Fieldwork authorisation binds the exact instrument ID, VDC, study, version and digest.
- Research permissions are registered in `public.permissions`; role assignments are explicit in `public.role_permissions`; access checks use `public.has_vdc_permission`.
- Study, instrument and governance workflows use event records to preserve lifecycle history.

These are the patterns the indicator catalogue must extend rather than replace.

## 2. Implementation constraints

1. Every indicator definition and version must carry an explicit VDC scope. Composite foreign keys must prevent attaching a source from another VDC.
2. A source binding must point to an existing instrument in the same VDC and study, and preserve the exact instrument version and digest. A mutable “current instrument” reference is insufficient.
3. Approved indicator versions must be immutable. Changes require a new version and a traceable supersession relationship.
4. Lifecycle events must be append-only, with update/delete rejected at database level.
5. The catalogue must use the existing permission registry and VDC permission function. No new role framework or implicit access inheritance.
6. Creating, editing, submitting, reviewing, approving and auditing must be distinct capabilities. A creator must never approve their own version.
7. No role grants should be seeded until the governance authority for indicator review is confirmed. Existing Chairperson instrument approval does not by itself establish statistical/technical reviewer qualification.
8. The first implementation must not create respondent answer/response tables, expose collection endpoints, activate fieldwork, calculate results from respondent data, or publish statistics.
9. No cross-VDC or national aggregation scope is to be enabled in this slice. Such a scope requires a separate, documented authority and data-sharing design.
10. Direct table writes should remain revoked from client roles; narrowly scoped RPCs should enforce the workflow and use a fixed search path.

## 3. Risks to resolve before writing the migration

| Risk | Required control |
|---|---|
| Cross-VDC source substitution | Composite tenant-scoped foreign keys and explicit VDC checks |
| Instrument content changed after binding | Pin exact version and digest; revalidate at approval/use |
| Self-approval or role overlap | Database-enforced separation of capabilities and actor checks |
| Reviewer qualification assumed from office | Explicit governance decision and permission assignment |
| Approved definition silently edited | Immutable approved versions and append-only events |
| Missing/refused data interpreted as zero | Explicit value-state model and validation constraints |
| Small groups exposing individuals | Disclosure rules and suppression checks before any future release |
| Formula execution abuse | Constrained formula representation; no arbitrary SQL or executable user formulas |
| Unauthorised national aggregation | No aggregate scope until separate authority and data-sharing basis exist |

## 4. Safe implementation sequence

1. Confirm the initial catalogue is VDC-only and instrument-backed.
2. Confirm which source question identifiers are stable and how they are represented in the existing instrument schema.
3. Confirm the independent technical/statistical reviewer authority and who may assign that permission.
4. Implement additive catalogue tables, composite foreign keys, indexes, RLS read policies, append-only event triggers and immutable-version triggers in a feature-branch migration.
5. Add narrowly scoped RPCs for draft creation, draft update, submission, independent decision, retirement and listing.
6. Add PostgreSQL runtime tests for tenant isolation, invalid source bindings, digest mismatch, self-approval, event mutation, immutable versions, role conflicts and missing-value semantics.
7. Add CI checks and Playwright coverage for the catalogue UI only after the database contract passes.
8. Keep the migration unapplied to hosted Supabase until review and explicit deployment approval.

## 5. Explicit non-goals for this implementation slice

- No respondent-response or answer tables.
- No collection, enumerator or fieldwork activation.
- No calculation runs or statistical outputs.
- No publication or external sharing.
- No cross-VDC/national aggregation.
- No automatic role grants for technical review.
- No hosted Supabase migration.

## 6. Readiness decision

**Status: Partially ready; implementation is gated.**

The existing schema provides a sound tenant and workflow foundation. The indicator catalogue can be designed additively around it. However, a production-safe migration must not invent reviewer authority or source-question identifiers. Those two items must be resolved or explicitly constrained in the implementation contract before migration code is committed.

This audit is repository documentation only. It is not a governance approval, a deployment approval, or evidence that runtime tests have passed.

# Hybrid research catalogue — ownership and RLS security review

**Status:** Security design review only; not an approved migration or permission change.
**Branch:** `feature/research-community-intelligence-foundation`
**Reviewed:** 5 December 2026
**Scope:** Shared publisher/publication/indicator/geography catalogue and private VDC source curation, external observations, decisions and audit history.

## 1. Review conclusion

Adopt the hybrid ownership boundary as the target design, subject to the unresolved governance decisions in section 8.

- Shared catalogue records contain reusable, source-verifiable metadata only.
- VDC-owned records contain local selection, access checks, private notes, extracted observations, quality judgements, approval decisions, report-use choices and tenant audit history.
- The existing four external-statistics permissions remain VDC-scoped and must not grant global catalogue write access.
- No global catalogue curator permission or platform role is created by this review.
- Until a separately approved global-curation authority exists, shared catalogue writes remain controlled release/maintenance operations outside ordinary VDC user sessions. No client-facing catalogue write RPC is authorised.

This is the safer boundary because a VDC manager's authority over one VDC must never become authority to edit metadata relied on by every other VDC.

## 2. Ownership classification

| Logical table | Scope / owner | Contains | Must not contain |
|---|---|---|---|
| Shared publisher authority | Global catalogue | Publisher identity, official domain, publisher type, provenance and verification state | VDC private notes, VDC actor IDs or VDC approval |
| Shared publication/release | Global catalogue | Publication title/version, release date, source URLs, terms/access metadata, publisher-declared coverage and limitations, correction/withdrawal lineage | VDC-specific access decision, local quality notes or VDC report-use approval |
| Shared indicator dictionary/version | Global catalogue | Stable indicator identity, versioned definition, observation unit, unit definition, numerator/denominator definitions and calculation concept | VDC-specific interpretation or unapproved local equivalence |
| Shared authoritative geography reference | Global reference data | Verified country/admin geography code, code system, name, parent and validity interval | Assumed VDC membership, inferred settlement linkage or unverified local boundaries |
| VDC source review | Tenant | Publication selected by VDC, local source code, last checked by/at, access result, private relevance and quality notes, VDC curation state | Shared publication authority metadata |
| VDC external observation | Tenant | Source-reported value/label/unit/geography/period/methodology/locator, publication and indicator-version links, local review, approval and revision history | Shared canonical definitions copied as mutable tenant-owned truth |
| VDC statistics event | Tenant, append-only | Source/observation lifecycle transition, reason, actor and timestamp | Shared catalogue mutation history or respondent identity |
| VDC comparison record (if later introduced) | Tenant | Explicit observation pair, exact rule-set version, issue codes, actor and decision time | Cross-tenant observations or inferred harmonisation |

Every tenant-owned table must include `vdc_id`. Every relationship between tenant-owned records must use a composite key containing `vdc_id`. A foreign key to a shared catalogue record may use its global ID, but the tenant's source-review link and publication link must both be validated by the RPC.

## 3. RLS and grants matrix

The matrix below is a target policy. It does not change existing grants or policies.

| Data class | Anonymous | Authenticated VDC user | VDC manager/reviewer/approver/auditor | Global catalogue curator |
|---|---|---|---|---|
| Shared catalogue read | Deny initially | Read only published/approved catalogue entries | Same read scope; VDC permission does not widen it | Read |
| Shared catalogue insert/update/delete | Deny | Deny | Deny | No user-facing grant until a separate platform governance model is approved |
| VDC source review | Deny | Deny unless specific read permission; no direct writes | Read only within own VDC and capability scope | No access by virtue of global catalogue curation |
| VDC observation | Deny | Approved records only if `view_external_statistics`; no direct writes | Capability-scoped read within own VDC; no direct writes | No access by virtue of global catalogue curation |
| VDC statistics events | Deny | Deny | Read only with relevant workflow/audit permission; no direct writes | No access by virtue of global catalogue curation |
| Comparison results | Deny | No direct table access | Read/execute only within own VDC and permitted capability | No access by virtue of global catalogue curation |

### Initial safe default

1. Do not enable anonymous access to the catalogue in the first release. Public-source metadata can still be displayed to authenticated VDC users.
2. Revoke direct `INSERT`, `UPDATE`, `DELETE` and `TRUNCATE` privileges on all tenant tables from `anon`, `authenticated` and `public`.
3. Grant only the minimum required `SELECT` privilege to `authenticated`; RLS remains mandatory and must filter each row by VDC and permission.
4. Do not grant direct authenticated write privileges on shared catalogue tables.
5. Keep event tables append-only through narrowly scoped RPCs and database triggers; no update/delete policy or grant.
6. Treat views, materialized views, functions, sequences, storage objects and Realtime publication separately. Table RLS alone does not secure those surfaces.

## 4. Tenant RLS predicates and RPC boundaries

### VDC source reviews

- Read: `has_vdc_permission('manage_external_statistics', vdc_id)`, `review_external_statistics`, `approve_external_statistics`, `view_external_statistics` or `audit_research_history`, as appropriate to the row/status.
- Ordinary view permission must not expose private notes or draft workflow details unless explicitly intended by the VDC permission matrix.
- Writes: RPC only. The RPC derives `auth.uid()`, verifies the requested VDC permission, and validates the shared publication ID.
- A caller-supplied VDC ID is a target selector, never proof of authority.

### External observations

- Read: approved observations may be visible to `view_external_statistics`; draft/submitted/review material is restricted to the workflow capabilities that need it.
- Write: RPC only. Validate that source review belongs to the same VDC and points to the same shared publication as the observation.
- Revisions must preserve prior observation values and use a composite self-reference `(supersedes_observation_id, vdc_id)`.
- A user cannot change `vdc_id`, `created_by`, submitter, reviewer, approver or audit actor through client payloads.
- Approval and review must use independent actors and append-only event records.

### Statistics events

- Read: only users with the applicable workflow/audit capability and matching VDC.
- Insert: RPC only; actor comes from `auth.uid()`; event target and `vdc_id` are checked together.
- Update/delete: prohibited. Trigger must reject even owner-like application paths that reach the event table.
- Do not place secrets, respondent identities or unnecessary personal data in `event_data`.

### Shared catalogue

- Read: authenticated users only, limited to records whose catalogue publication status is approved/published and not withdrawn. If a public anonymous catalogue is later desired, it requires a separate privacy, licensing and abuse review.
- Write: no VDC permission grants global write. `manage_external_statistics` is strictly tenant-scoped.
- Curator workflow: unresolved. A future platform-curator capability must be distinct from VDC roles, have named accountable owners, MFA/strong authentication, audit logging, two-person review for consequential publication corrections, and controlled rollback.
- Until that governance exists, catalogue changes are repository-reviewed release operations or another separately approved controlled process, not client RPCs.

## 5. SECURITY DEFINER RPC acceptance requirements

Every client-callable write or comparison RPC must:

1. Be `SECURITY DEFINER` only where necessary and set an empty `search_path`.
2. Schema-qualify every table, function, type and operator-sensitive object.
3. Revoke execute from `PUBLIC` and `anon`; grant only the minimum authenticated role required.
4. Derive actor identity from `auth.uid()`; never accept actor IDs from clients.
5. Validate current active account, approved membership, active and date-valid role assignment, target VDC and exact permission through the existing permission engine.
6. Fail closed for null actor, missing target, wrong VDC, inactive source/publication, missing indicator version or invalid workflow state.
7. Lock rows during state transitions and enforce optimistic revision checks where concurrent updates are possible.
8. Validate composite tenant relationships before any insert/update.
9. Write immutable event records in the same transaction as the state transition.
10. Return non-enumerating errors for cross-tenant targets; do not reveal whether another VDC's UUID exists.
11. Never return VDC-private notes, unpublished observation metadata or internal actor history to an ordinary catalogue reader.
12. Be tested through actual local Auth JWTs and PostgREST, not only SQL session variables.

The shared catalogue must not be mutated by an RPC whose only authorisation check is a VDC permission.

## 6. Threat scenarios and required tests

| Threat | Required expected result |
|---|---|
| VDC A supplies VDC B source-review UUID | Denied; no existence leak |
| VDC A attaches an observation to VDC B source review | Composite FK/RPC validation rejects |
| VDC A supplies another tenant's observation ID to comparison RPC | Denied; no data or issue-code leak |
| VDC A changes `vdc_id` on an owned row | No direct write grant; RPC rejects |
| VDC A reads VDC B private quality/relevance notes | Zero rows / permission denial |
| Ordinary viewer reads draft or returned observation | Denied unless explicit workflow capability |
| Ordinary viewer reads audit events | Denied |
| VDC manager attempts shared publisher/publication update | Denied; VDC permission is not global curator authority |
| Anonymous caller reads catalogue or invokes RPC | Denied in initial release |
| Authenticated user directly inserts/updates/deletes event | Denied |
| RPC caller forges `created_by`, `reviewed_by`, `approved_by` or event actor | Ignored/rejected; actor derived from Auth |
| Shared publication is corrected or withdrawn | New version/status event; prior observation provenance preserved; VDC decisions not silently overwritten |
| View or materialized view bypasses RLS | Catalog/grant and PostgREST tests fail the build |
| Realtime or Storage exposes tenant data | Separate policy tests deny cross-VDC access |

### Local integration fixture requirements

Extend the disposable local Supabase fixture with:
- Two synthetic VDCs and separate real local GoTrue users.
- At least one shared publisher, one published release and one versioned indicator.
- One VDC A source review, observation and event; one VDC B source review, observation and event.
- Distinct manager, viewer, reviewer, approver and auditor capability assignments in each tenant.
- A global catalogue-curator identity only after the platform-level governance model is separately specified.

Test through PostgREST:
- shared published catalogue read succeeds for authenticated users;
- withdrawn/unpublished catalogue rows are not exposed to ordinary users;
- neither VDC can read or mutate the other's source reviews, observations or events;
- no VDC permission can write shared catalogue rows;
- direct tenant writes and direct event writes fail;
- only permitted RPCs can create or transition tenant records;
- cross-tenant RPC IDs fail without existence disclosure;
- forged actor IDs and VDC IDs cannot bypass authorization;
- anonymous access is denied.

## 7. Comparison safety dependency

The current comparison RPC is an initial strict same-period gate, not a complete harmonisation engine. It checks approved status, indicator code/definition, canonical unit/scale, geography level/name/code, exact period bounds/type, target population, evidence type, methodology code and local-relevance classification.

Before any comparison can be relied upon, the schema needs explicit versioned references for:
- canonical indicator identity and definition version;
- observation unit;
- numerator and denominator definitions;
- geography code system/authority and geography reference version;
- estimate type and uncertainty/precision where relevant.

Missing or incompatible required metadata must produce a blocked result with explicit issue codes. No automatic unit conversion, geography roll-up/down, period alignment, denominator substitution or statistical harmonisation is enabled.

## 8. Unresolved governance decisions

These decisions require explicit approval before migration design is finalised:

1. Who owns and is accountable for the shared catalogue: platform operator, a named research governance group, or a multi-party editorial process?
2. Who may submit a new publisher, publication or indicator definition, and who independently verifies and approves it?
3. Are catalogue reads restricted to authenticated VDC users for the first release, or is anonymous public access required?
4. What is the correction/withdrawal process when a publisher changes or retracts a source?
5. What attribution/licence evidence is mandatory before metadata or extracted values can be redistributed?
6. What is the exact VDC permission boundary for private source notes, draft observations, approvals and audit events?
7. Which authoritative geography code systems and versioned sources will be supported?
8. What indicator-definition governance and version-compatibility rules will determine comparability?

No role mapping, permission grant, schema change or migration should proceed by assumption while these questions remain open.

## 9. Implementation boundary

This review is a logical security design only. It does not add tables, policies, functions, permissions, role assignments, catalogue records or migrations. It does not connect to or modify hosted Supabase. Existing SQL remains under `docs/sql-drafts/`. The local tests remain synthetic and disposable. No respondent collection, public release or deployment is authorised.

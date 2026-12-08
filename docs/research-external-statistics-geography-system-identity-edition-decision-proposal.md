# External Statistics — Geography System Identity versus Edition Decision Proposal

**Status:** Engineering decision proposal — NOT APPROVED  
**Date:** 5 December 2026  
**Decision owner:** To be assigned under GOV-01/GOV-05  
**Related contracts:** Geography authority/versioning contract; integrated catalogue schema reconciliation; additive migration blueprint; migration preflight review  
**Safety boundary:** Documentation only. This proposal does not amend the physical target inventory, author SQL, change a database, grant permissions, alter hosted Supabase, import geography data, deploy, or merge PR #14.

## 1. Decision required

The current blueprint defines `research_catalogue_geography_systems` with a globally unique `system_code` and a `system_version` field, while describing the table as a stable authority/code-system identity. The detailed geography contract identifies the resulting ambiguity: if one row is the stable code-system family, how can the catalogue represent multiple editions under that identity? If one row is an exact edition, the table is not a stable system-family identity and its unique code must be edition-specific.

This is not a naming-only issue. It determines:
- what a system ID means;
- how geography entities are scoped to an edition;
- how the same authority publishes revised editions;
- how entity codes are reused or changed;
- how historical observations and comparisons pin their geography;
- which foreign keys and uniqueness constraints are valid;
- whether the 17-table target inventory changes.

**No option is approved by this proposal.** GOV-05 remains open until the authorised governance body records a decision, scope, rationale, date and approving authority.

## 2. Concepts that must not be conflated

1. **Authority:** the organisation with mandate to issue or maintain a geography scheme.
2. **System family:** the continuing scheme or coding framework maintained by an authority, such as a national administrative geography classification.
3. **System edition:** a specific published release of that scheme, with a defined edition/version label and publication provenance.
4. **Geography entity version:** a specific authority-issued geographic code/name/level within one exact system edition, including effective-time meaning where supplied.
5. **Source-reported geography:** the label/code/level exactly as a publisher or VDC recorded it.
6. **Crosswalk:** a separately governed mapping between entities in different editions or systems. It is not implied by shared family membership.

An authority can maintain multiple system families; one system family can have multiple editions; an edition can contain many geographic entities; and one entity may have multiple historical versions. Those relationships are not interchangeable.

## 3. Current design conflict

The current blueprint's geography system table includes:
- `id uuid PK`;
- `system_code text UNIQUE NOT NULL`;
- `authority_name text NOT NULL`;
- `country_code text NULL`;
- `system_version text NOT NULL`;
- `source_url text NULL`;
- `status text NOT NULL`.

The geography entity table contains `system_id`, geography code, level, official name, optional parent geography version and validity dates.

The detailed geography contract adopts a conservative interpretation for discussion: each `research_catalogue_geography_systems` row represents one exact edition and `system_code` is edition-specific. The blueprint, however, labels the table as a stable authority/code-system identity. The integrated reconciliation correctly records this as unresolved.

If the table is a family identity:
- `system_version` cannot describe multiple editions in the same row;
- a geography entity's `system_id` cannot identify which edition the entity belongs to;
- edition-scoped code uniqueness and exact historical references cannot be enforced.

If the table is an edition:
- its identity is edition-specific, not stable across editions;
- `system_code` must be an edition-specific identifier, not a stable family code;
- family continuity and edition lineage are not first-class relationships.

## 4. Options for decision

### Option A — One row per exact system edition (retain two geography tables)

**Shape**
- Keep `research_catalogue_geography_systems` as the exact edition record.
- `system_code` is a unique, edition-specific catalogue key.
- `system_version` is the authority's human-readable edition label.
- Each `research_catalogue_geography_versions` row references one exact edition through `system_id`.
- A new edition creates a new system row and new system ID.

**Advantages**
- Retains the current two-table geography inventory.
- Smaller initial schema and simpler exact-edition FK.
- Geography entity uniqueness and parent relationships can be scoped to one exact edition.
- Historical observations can pin the exact edition without ambiguity.

**Disadvantages / risks**
- Stable system-family identity is not represented.
- Authority/scheme continuity across editions is inferred from descriptive metadata unless separately governed.
- Multiple rows may duplicate authority and scheme metadata.
- Edition-specific `system_code` grammar and uniqueness need explicit governance.
- Cannot represent formal edition succession cleanly without adding a lineage field or separate governed relationship.
- The table name and blueprint description remain potentially misleading unless corrected.

**Implication:** two geography tables remain, but the blueprint must explicitly redefine the table as an edition catalogue, not a stable system identity. This is a schema/contract clarification, not a free interpretation for implementation.

### Option B — Stable system family plus explicit system editions (recommended engineering model)

**Shape**
- Retain `research_catalogue_geography_systems` as the stable family identity.
- Add `research_catalogue_geography_system_editions` as a distinct edition table.
- Change `research_catalogue_geography_versions` to reference an exact `system_edition_id`.
- Each edition belongs to one family; each geography entity version belongs to one exact edition.
- Observations store the exact edition ID and geography entity version ID; a composite FK proves the entity version belongs to that edition.

**Advantages**
- Models authority, stable scheme and edition as separate concepts.
- Supports multiple editions under one family without duplicating family identity.
- Allows explicit edition publication metadata, source, status, publication date and supersession/correction provenance.
- Enforces geography-code uniqueness within the exact edition.
- Historical observation and comparison references can pin exact editions.
- Provides a clean basis for future, separately governed cross-edition lineage or crosswalks without treating family identity as equivalence.

**Disadvantages / risks**
- Adds one shared table; target inventory increases from 17 to 18 tables (13 shared, 5 tenant-owned).
- Requires additive blueprint and preflight amendment after approval.
- Requires FK and field changes in geography entity, observation and comparison contracts.
- Requires new composite keys and migration/backfill planning.
- Family membership still does not establish entity continuity, crosswalk, aggregation or comparability.
- More schema and governance work before SQL.

**Implication:** the most semantically explicit design, but it changes the existing target inventory and cannot be implemented without formal approval and a full cross-contract update.

### Option C — Stable family table with edition identity embedded in geography entity rows

**Shape**
- Keep the two current tables.
- Keep `research_catalogue_geography_systems` as family identity.
- Add edition code/version and edition provenance fields to `research_catalogue_geography_versions`.
- Every geography entity version records its exact edition identifier as part of its row identity.

**Advantages**
- No additional table.
- Retains a stable family identity.
- May appear smaller than Option B.

**Disadvantages / risks**
- Edition-level metadata is repeated across every entity row.
- An edition with zero entities cannot be represented.
- Edition publication/approval/withdrawal lifecycle is difficult to manage atomically.
- Composite FK, unique edition identity, shared edition provenance and correction lineage become awkward.
- A later schema normalization is likely.
- An edition's metadata can diverge between rows unless enforced through complex constraints or triggers.

**Implication:** not recommended. It avoids a table by distributing edition identity across entity records, weakening clarity and maintainability.

## 5. Recommendation

**Recommend Option B as the preferred engineering model for consideration, not as an approved decision.**

A stable system family and its editions are distinct real-world entities. A dedicated edition table gives each concept a precise identity and supports exact historical references without overloading a family row or repeating edition metadata on every geography entity.

This recommendation is conditional:
- It is not an instruction to change the 17-table inventory now.
- It is not authority to add a table or modify the blueprint.
- It does not approve any authority, code system, country scope or geography crosswalk.
- It does not imply that all VDCs or countries use the same national geography system.
- It does not imply that editions are equivalent or that entity codes persist across editions.

If the authorised owner prioritises a minimal v1 inventory and formally chooses Option A, the geography contract and blueprint must be corrected to call each row an exact edition and define its edition-specific code. Option C should be rejected unless compelling implementation evidence justifies the denormalized trade-offs.

## 6. Proposed Option B relationship model

This is a conceptual model only; it is not executable SQL or a frozen field dictionary.

### 6.1 Stable family identity

**Table:** `research_catalogue_geography_systems`

Proposed concepts:
- `id` — stable family PK;
- `system_code` — stable code for the family, unique under approved namespace rules;
- `authority_name` / authority identity evidence;
- `country_code` or explicit geographic scope;
- `system_name`;
- `system_type` / intended use (administrative, statistical, electoral, service-delivery, customary or other);
- `status`;
- actor and creation provenance.

The stable family record must not contain a single `system_version` field that pretends to describe every edition. Family-level scope and authority do not replace edition-level evidence.

### 6.2 Exact edition

**New proposed table:** `research_catalogue_geography_system_editions`

Proposed concepts:
- `id` — immutable edition PK;
- `system_id` — FK to stable family identity;
- `edition_code` — unique within family, non-recycled;
- `edition_label` — exact authority-published label;
- `publication_date` and/or `release_date` where source evidence exists;
- `source_url` and source/retrieval provenance;
- licence/terms evidence;
- `status` and approval workflow;
- `supersedes_edition_id` only if same-family lineage is approved and cycle prevention is specified;
- actor, timestamp, correction and withdrawal provenance.

Edition identity and approval status are separate from effective validity of each geography entity. Publication date is not an entity effective date.

### 6.3 Geography entity version

**Existing proposed table:** `research_catalogue_geography_versions`

Replace the ambiguous `system_id` concept with an exact `system_edition_id` reference. The entity version includes:
- `id`;
- `system_edition_id`;
- authority-issued `geography_code`;
- `geography_level`;
- `official_name`;
- optional `parent_geography_version_id`;
- effective validity fields;
- approval/provenance fields;
- composite unique key `(id, system_edition_id)`.

Unique geography-code scope is within exact edition plus an approved temporal uniqueness rule. Parent references must remain in the same exact edition and obey its hierarchy and validity rules.

### 6.4 Observation and comparison exact references

Under Option B, a tenant observation uses:
- nullable `geography_system_edition_id`;
- nullable `geography_version_id`.

Both are null or both are present. A composite FK proves the entity version belongs to the specified edition. The stable family ID may be derived through the edition relation; do not duplicate it on the observation unless a documented integrity/query need justifies it.

Comparison items pin the exact observation revision and exact geography edition/entity version snapshot used at comparison time. Later editions never rewrite historical comparisons.

## 7. Shared invariants under any option

Regardless of the chosen model:
1. Preserve source-reported geography label, code, level, scope and period exactly.
2. Never treat a code as globally unique across authorities or editions.
3. Never default an absent edition to the latest release.
4. Never infer authority or edition from a place name alone.
5. Parent-child links must be exact and system-edition-consistent.
6. Parent links do not authorise aggregation or roll-up.
7. Same family does not mean same entity across editions.
8. Same code across editions does not prove identity or continuity.
9. Renames, code reuse, boundary changes, splits and mergers require authority-backed evidence and preserved history.
10. Crosswalks require a separate governed model, relation semantics, evidence, validity, uncertainty, approval and audit.
11. Historical observations and comparison decisions retain their original exact edition/entity references.
12. Tenant-owned observations and local place assessments remain isolated by `vdc_id`.
13. Shared geography catalogue writes remain disabled absent approved curator authority and workflow.
14. No migration or hosted change is permitted until all preflight stop conditions are cleared.

## 8. Decision matrix

| Criterion | Option A: edition row in systems | Option B: family + edition tables | Option C: edition fields on entity rows |
|---|---|---|---|
| Stable family identity | No | Yes | Yes |
| Explicit edition identity | Yes | Yes | Embedded/repeated |
| Edition metadata stored once | Yes | Yes | No |
| Empty edition representable | Yes | Yes | No |
| Exact entity-to-edition FK | Direct | Direct | More complex |
| Supports edition succession | Limited/add-on | Explicitly modelable | Awkward |
| Target table count | 17 | 18 | 17 |
| Semantic clarity | Moderate | High | Low |
| Recommendation | Acceptable minimal v1 if explicitly approved | Preferred | Not recommended |

## 9. Governance decision record required

Before this issue can be closed, an authorised decision record must state:
- selected option (A, B or C);
- approving authority and evidence of its mandate;
- whether the decision is platform-wide or limited to a geography programme/country;
- rationale and trade-offs accepted;
- exact meaning of `system_code` and edition identifiers;
- whether a family can contain multiple authorities or schemes (normally it should not, but this requires definition);
- how authority name/identity changes are handled;
- edition correction, supersession, withdrawal and validity semantics;
- whether a separate crosswalk contract is in scope (it remains disabled regardless);
- approval date, version and review conditions.

This decision is part of GOV-05 and depends on GOV-01 and GOV-02. An engineering recommendation or informal discussion is not approval.

## 10. Required follow-on changes after approval

Only after a formal decision:
- If Option A: amend the blueprint and geography contract to state that `research_catalogue_geography_systems` stores exact editions; define edition-specific `system_code`; update integrated reconciliation and field mapping.
- If Option B: amend the blueprint and target inventory to 18 tables; add the edition contract; revise all geography FKs, observation/comparison mappings, field mapping, preflight, RLS, RPC and tests.
- If Option C: document the denormalized edition metadata constraints, unique edition identity, lifecycle consistency and empty-edition limitation; obtain explicit acceptance of the trade-offs.

Then produce the exact column/type/nullability/constraint/index dictionary and disposable PostgreSQL test plan. Do not begin migration SQL before the updated preflight is approved.

## 11. Future adversarial tests

The selected design must pass, at minimum:
1. Duplicate stable family codes are rejected under the approved namespace.
2. Duplicate edition codes within one family are rejected.
3. The same edition code under different families behaves according to the approved namespace policy.
4. An edition cannot reference a nonexistent family.
5. A geography entity cannot reference a nonexistent exact edition.
6. Duplicate geography codes within the same edition obey the approved validity-time uniqueness policy.
7. The same geography code in different editions does not collide incorrectly.
8. Observation edition/entity composite FK rejects cross-edition pairing.
9. Parent geography cannot belong to another edition.
10. Parent self-reference and multi-row cycles are rejected, including concurrent attempts.
11. Parent-child levels obey the edition hierarchy.
12. Parent and child effective dates obey the approved temporal rule.
13. A withdrawn edition remains historically resolvable where policy requires.
14. Approved edition and entity snapshots cannot be edited/deleted through any access path.
15. Corrections and supersession preserve previous editions and entity versions.
16. An observation with missing edition remains unmapped and is not assigned the newest edition.
17. Source-reported labels/codes remain unchanged after catalogue corrections.
18. Same family or same code across editions does not trigger automatic equivalence.
19. No crosswalk or roll-up is applied without separately approved logic.
20. Comparison snapshots pin exact edition/entity references and remain unchanged after later editions.
21. VDC A cannot access VDC B's local geography assessments or observations.
22. Ordinary VDC roles cannot write shared family, edition or geography catalogue records.
23. Trusted actor provenance cannot be forged by client-supplied IDs.
24. Edition withdrawal does not cascade-delete historical observations or comparison evidence.

These are proposed tests, not tests claimed to have been implemented or passed.

## 12. Current readiness and non-actions

**GOV-05 remains OPEN. Migration readiness remains NOT READY.**

This proposal:
- does not choose or approve an option;
- does not alter the existing 17-table inventory;
- does not change the blueprint or any existing domain contract;
- does not author executable SQL or add a migration;
- does not alter any database, RLS policy, grant, role, permission, RPC or trigger;
- does not import Gambian or other national geography datasets;
- does not create mappings between Torro Bah or other VDC place names and national geography codes;
- does not change hosted Supabase, deploy functionality, change PR state or merge PR #14.

**Result: DECISION REQUIRED — OPTION B RECOMMENDED FOR GOVERNANCE CONSIDERATION, NOT APPROVED.**

## 13. Change log

- 5 December 2026: drafted an explicit decision proposal to resolve the stable geography system identity versus exact edition ambiguity.
- Compared three models and recommended family + edition separation as the preferred engineering model, while preserving formal approval authority under GOV-05.
- No schema, database or application changes made.

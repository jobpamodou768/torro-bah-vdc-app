# Research Statistical Quality & Validation Framework — Design Contract v0.1

**Status:** design-only; no migration, respondent-data storage, calculation engine, or hosted deployment is authorised.  
**Prerequisite:** versioned Statistical Indicator Catalogue (PRs #49–#51; still unmerged).

## 1. Purpose

Define a transparent, reproducible quality-control layer for indicator definitions, source mappings and (only after separate approval) future statistical input snapshots. Checks must identify defects early, explain outcomes, preserve reviewer judgement and never silently alter or discard source information.

This framework is not a substitute for informed consent, fieldwork authorisation, ethical review, instrument approval, statistical review, publication endorsement or legal authority to share data.

## 2. Non-negotiable boundaries

1. **VDC isolation:** every VDC-owned rule, assessment, finding and event is scoped to one VDC and protected by composite foreign keys plus the existing permission engine.
2. **No premature respondent storage:** this design does not create respondent-response tables, answer submission endpoints, participant identifiers or live fieldwork.
3. **No calculations or publication:** a quality assessment does not calculate an official indicator value, approve a report or authorise publication.
4. **No destructive cleaning:** validators report defects and proposed actions; they do not rewrite, impute, delete or recode source information automatically.
5. **Reproducibility:** each assessment pins the exact indicator version/digest, rule-set version/digest, instrument version/digest and validator implementation version. A future data layer must also pin an immutable input snapshot.
6. **Minimise sensitive evidence:** findings store rule IDs, status, aggregate counts/rates, safe explanations and evidence references. Never copy answers, names, contact details, respondent IDs, free-text responses or row-level extracts into findings or logs.
7. **Explainable outcomes:** report dimension-level outcomes and reasons; do not hide failures inside one opaque quality score.
8. **Human review:** warnings, exceptions and corrections require an authorised reviewer and written rationale. A system-generated pass is not statistical or governance approval.
9. **No arbitrary code:** rules use a constrained, versioned vocabulary. No user-supplied SQL, JavaScript, shell, dynamic functions or arbitrary expressions.
10. **Fail closed:** missing permissions, unresolved source lineage, stale digests, unsupported rule versions, incomplete assessments or unknown status prevent progression.

## 3. Two validation layers

### Layer A — definition and source validation (metadata-only; safe to implement first)

Run before an indicator draft is submitted and again when the submitted version is independently reviewed. It operates without respondent answers.

Checks include:
- Required definition fields, stable code and domain/unit vocabulary.
- Numerator/denominator coherence, population and eligibility clarity, period and geography completeness.
- Formula key belongs to an allowlisted operation; formula metadata contains no executable payload.
- Disaggregation dimensions/categories are approved and internally consistent.
- Missing, refused, not-applicable, not-asked and invalid states are distinct; numeric zero remains a valid value where defined.
- Source bindings are present for required roles and point to the exact VDC, study, approved instrument, instrument version, content digest and stable question ID.
- Required source-role coverage, duplicate bindings, stale instrument digest and unsupported source types.
- Disclosure policy includes an explicit small-cell rule and identifies restricted disaggregations.
- Methodology reference and evidence metadata meet the agreed documentation standard.

Layer A is deterministic, fast and safe. It may produce pass/warning/blocking findings, but it must not claim data quality or validate actual responses.

### Layer B — data and statistical-input validation (deferred; requires separately approved data architecture)

Only after consent-history safeguards, fieldwork authorisation, respondent-data architecture, lawful purpose, retention rules and approved collection design are complete may the platform assess an authorised immutable input snapshot.

Proposed dimensions:
- **Completeness:** eligible, answered, missing, refused, not applicable, not asked and suppressed values are counted distinctly.
- **Validity:** value types, permitted categories, ranges and date boundaries.
- **Consistency:** cross-question dependencies, numerator/denominator rules, impossible combinations and internal totals.
- **Uniqueness:** duplicate detection using protected server-side keys; never expose identifiers in findings.
- **Referential integrity:** study, VDC, approved instrument version/digest, stable question IDs, assignment and consent/withdrawal eligibility.
- **Coverage and representativeness:** planned versus observed geographic/population coverage, non-response and sample limitations; no unsupported generalisation.
- **Timeliness:** collection dates within authorised study and fieldwork windows.
- **Statistical suitability:** denominator positivity, minimum valid sample, weights, missingness patterns and uncertainty requirements where appropriate.
- **Disclosure risk:** small cells, complementary suppression and sensitive dimension combinations before any aggregate is exported.

Layer B must not be implemented by creating a response table as a shortcut. It requires a separate architecture and explicit approval.

## 4. Rule catalogue

Each rule has a stable code, semantic version, dimension, scope, description, severity, deterministic parameters, supported data types, applicability, owner, effective dates and documentation reference.

Severity:
- **block:** prevents submission, approval or a future calculation gate until corrected or formally waived where policy permits.
- **warning:** allows progression only with a written authorised review disposition.
- **info:** records an observation without blocking.

Outcome:
- pass, warning, fail, not_applicable, not_assessed or error.

Rule parameters are validated against a fixed schema. Thresholds include units, denominator definition, minimum sample logic and rounding behaviour. A threshold cannot be silently changed after an assessment starts.

## 5. Assessment lifecycle

1. **Requested:** caller has permission and identifies one VDC, indicator version and target scope.
2. **Pinned:** server resolves and records immutable indicator digest, source bindings, rule-set version/digest and validator version.
3. **Executed:** deterministic validators run against metadata (Layer A) or an explicitly authorised future snapshot (Layer B).
4. **Completed / failed:** each rule records its own outcome and safe evidence; infrastructure errors are distinct from genuine rule failures.
5. **Reviewed:** an independent authorised reviewer may accept a warning, reject an assessment or request a new run with a reason. The reviewer cannot alter assessment evidence.
6. **Superseded:** a new assessment never overwrites an earlier assessment.
7. **Expired:** any change to pinned indicator, source, rule-set or input snapshot makes the assessment stale for subsequent gates.

A passed assessment is evidence only for the exact pinned inputs. It does not travel automatically to a revised indicator or changed instrument.

## 6. Governance and separation of duties

- Indicator author: corrects the draft or source mapping; cannot independently approve the same indicator version.
- Quality-rule administrator: manages approved rule-set definitions; does not gain access to respondent records by virtue of that role.
- Quality reviewer: reviews warnings and exceptions with written rationale; must be independent of the assessment author where policy requires it.
- Auditor: read-only access to assessment and decision history within authorised VDC scope.
- Chairperson/publication authority: publication endorsement remains separate and is not implied by quality approval.
- System operator: maintains service availability but receives no automatic access to VDC research content.

The catalogue currently uses manage_research_indicators, review_research_indicators and audit_research_history. Any new quality-specific permission identifiers are proposals only and must be reconciled with the permission catalogue and governance decision register. Do not grant roles in this design phase.

## 7. Conceptual data model

- research_quality_rule_sets: immutable named rule-set versions and digest.
- research_quality_rules: allowlisted rule definitions and constrained parameter schema, keyed to a rule-set version.
- research_quality_assessments: VDC, indicator version/digest, rule-set digest, validator version, target type, optional future input-snapshot reference, lifecycle state and timestamps.
- research_quality_findings: assessment/rule reference, dimension, severity, outcome, aggregate evidence, safe explanation and optional remediation reference.
- research_quality_events: append-only request, completion, review, waiver, supersession and expiry events.

A future data-quality assessment may reference an immutable approved input snapshot; this design does not define or create that snapshot or respondent tables.

Every tenant-owned table uses VDC composite keys and tenant-safe foreign keys. Findings and events are append-only once an assessment is completed. Rule-set changes create a new version; existing assessments remain reproducible.

## 8. Gate policy

| Gate | Required evidence | What it does not authorise |
|---|---|---|
| Draft save | Basic field/schema validation | Submission or collection |
| Indicator submission | Layer A complete; no unresolved blocking failures | Approval or calculations |
| Independent indicator review | Exact submitted digest; findings and warning dispositions | Fieldwork or publication |
| Future calculation request | Separately authorised Layer B assessment, exact input snapshot, consent/fieldwork eligibility and calculation policy | Publication |
| Future publication | Quality evidence, disclosure checks, independent statistical review and separate governance endorsement | Cross-VDC access without authority |

No gate may be bypassed by directly writing a status column or calling a client-side helper.

## 9. Acceptance and security tests

- VDC A cannot read, create, review or alter VDC B rule sets, assessments, findings or events.
- Unauthenticated and anonymous access is denied; direct table writes are revoked.
- Rule parameters outside the allowlist and arbitrary executable payloads are rejected.
- A missing, duplicate, stale or cross-VDC source binding blocks Layer A submission.
- Formula/unit/period/disaggregation inconsistencies create deterministic, explainable findings.
- A missing or refused value is never counted as zero.
- An assessment pins exact indicator, source, rule-set and validator digests.
- Changing a pinned input makes the prior assessment stale rather than mutating it.
- Completed findings and event history cannot be updated or deleted by application roles.
- Reviewer self-approval/role conflict is blocked at the database layer.
- Warnings and waivers require written reasons and authorised review.
- No validator stores participant identifiers, raw answers or free-text response excerpts.
- No respondent-response tables, collection endpoints, calculation jobs, publication routes or hosted migrations appear in this phase.
- Playwright tests cover mobile authoring, readable findings, error/warning states, reviewer-only screens and accessible success receipts.
- PostgreSQL tests cover RLS, composite foreign keys, grants, RPC validation, append-only triggers and adversarial tenant substitution.

## 10. Implementation sequence

1. Reconcile the design with the actual indicator schema and permission model after PRs #49–#51 are reviewed.
2. Implement Layer A as a deterministic, metadata-only validator first; keep rules in a fixed allowlist and pin the rule-set digest.
3. Add PostgreSQL runtime tests for tenant isolation and RPC/trigger invariants before adding UI.
4. Add a mobile-first findings panel with clear block/warning/info explanations and reviewer dispositions.
5. Conduct a threat-model and statistical-method review before Layer B.
6. Design Layer B only after the respondent-data model, consent eligibility, fieldwork controls and retention/deletion policy are separately approved.
7. Add Playwright and database tests; keep hosted migrations and role grants off until explicit deployment approval.

**Release condition:** passing automated tests is technical evidence only. It is not a legal determination, ethical approval, statistical endorsement, fieldwork authorisation, publication approval or permission to deploy.

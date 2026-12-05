# Restricted cohort-evidence ledger — design proposal v0.1

**Status:** Non-executable architecture proposal for privacy, statistical and VDC review.
**Evidence date:** 5 December 2026.
**Branch:** `feature/research-community-intelligence-foundation`.
**Production migration:** None.
**Data used:** Synthetic examples and repository schema inspection only.

## 1. Purpose and boundary

A repeated-query control needs durable evidence of which protected units contributed to each released aggregate. The current aggregate snapshot stores period, denominator, aggregate JSON and a source fingerprint, but not an authoritative protected-cohort membership record. The current respondent model separates identity data from interview answers and supports consent withdrawal and anonymisation.

This proposal describes a restricted evidence boundary. It does not select the protected unit, identity-linkage method, cryptographic key design, retention period or legal basis. Those are governance decisions, not implementation defaults.

The ledger must answer only: **could this proposed release, in combination with earlier releases, disclose information about the same protected unit?** It must not become a general respondent lookup, tracking or analytics table.

## 2. Existing model facts that constrain the design

Repository schema inspection confirms:

- `research_respondents_private` is tenant- and study-scoped and contains `respondent_key`, `respondent_type`, encrypted identity ciphertext, consent and anonymisation lifecycle fields.
- `research_interviews` contains optional `respondent_private_id` and `respondent_key`, plus VDC, study, respondent type, status and revision.
- Anonymisation/withdrawal logic deletes response content, marks linked interviews withdrawn, removes their private respondent link and rotates the respondent key.
- The aggregate snapshot currently has no authoritative cohort membership set.
- The existing snapshot event log records snapshot lifecycle, not the protected units exposed by a published release.

Consequently, cohort membership cannot safely be reconstructed later from the mutable interview/identity tables. Any approved historical comparison evidence must be recorded at candidate construction time, before subsequent withdrawal/anonymisation can destroy the linkage.

## 3. Proposed logical records

These are conceptual records, not final table names or executable DDL. A physical schema must not be authored until the decision gates in section 8 are resolved.

### A. Release candidate

Purpose: bind a trusted server-derived cohort and calculation to an immutable candidate.

Minimum conceptual fields:
- opaque candidate ID;
- VDC ID;
- approved reporting-profile ID and immutable profile version;
- study/instrument/calculation version references;
- approved period and canonical query descriptor digest;
- source revision watermark;
- denominator and aggregate content digest;
- candidate state and created-at timestamp;
- server-side provenance/version identifiers.

No respondent IDs, interview IDs, identity fields, answer values, membership tokens or raw source fingerprints should be available to ordinary authenticated clients.

### B. Restricted cohort evidence

Purpose: store only the representation required for comparison with prior releases.

Conceptual fields:
- opaque evidence ID and candidate ID;
- VDC-scoped disclosure namespace;
- approved protected-unit type;
- evidence method/version;
- opaque protected-membership representation;
- evidence creation time and retention class;
- key/policy version reference, if an approved cryptographic method is selected.

**Not allowed in client-readable form:** raw respondent IDs, interview IDs, respondent keys, names, contact details, answer values, unsalted hashes, reversible identity maps, or per-person records exposed through PostgREST.

The membership representation is intentionally unresolved. Potential approaches requiring review include a keyed pseudonymous token set or an encrypted cohort structure evaluated only inside a tightly controlled server boundary. Neither is approved by this document. A keyed token may still be personal data/pseudonymous data and creates key-custody and linkability risks. Encryption does not by itself solve purpose limitation or retention.

### C. Immutable release-decision record

Purpose: preserve the outcome of each attempted disclosure evaluation.

Conceptual fields:
- opaque decision ID and candidate ID;
- policy version and evaluator version;
- decision outcome (allow/deny/review-required);
- bounded reason code (no overlap size or token details returned to caller);
- reference to prior-history scope/version considered;
- actor/service identity and timestamp;
- independent reviewer evidence reference, where required;
- immutable decision digest.

A denied candidate should also leave a minimal audit record, but it must not retain unnecessary cohort evidence indefinitely. The retention policy must define whether failed candidates' protected evidence is discarded immediately after the decision or retained briefly for audit.

### D. Immutable release-exposure record

Purpose: record what was actually distributed, separately from mutable snapshot status.

Conceptual fields:
- opaque release ID;
- exact candidate and snapshot IDs;
- exact aggregate content hash and approved artifact hashes;
- disclosure decision ID and policy version;
- channel/destination class (dashboard, API, PDF, CSV, print, shared link, etc.);
- publication actor/time and formal approval evidence reference;
- lifecycle state/events for correction, withdrawal or supersession without deleting the original exposure record.

This record is the historical exposure ledger. A later snapshot status change must not erase the fact that an artifact was already released.

## 4. Trust boundaries and access model

1. **Ordinary authenticated VDC users:** may see only the approved release metadata and published aggregate content permitted by their role. No cohort evidence or token access.
2. **Research managers/reviewers:** may create and review candidate metadata but must not read protected membership representations.
3. **Disclosure evaluator:** a narrowly scoped server-side function/service is the only component allowed to compare protected membership evidence. It returns a decision and bounded reason code, never the tokens or cohort list.
4. **Key service, if selected:** non-exportable secret/key material; no key in client code, SQL literals, logs, workflow artifacts or downloadable backups. Key access and rotation require separate security design.
5. **Database owners/service role:** not treated as a substitute for policy. Privileged access must be constrained, audited and tested; no ordinary client can invoke arbitrary privileged paths.
6. **Exports/renderers:** resolve an immutable approved release ID and verify publication state, exact content hash and artifact binding. They never query or export the cohort evidence table.

Required default grants for any eventual physical design:
- revoke all table/schema privileges from PUBLIC, anon and authenticated for protected evidence;
- no PostgREST exposure or client-readable RLS policy;
- no direct insert/update/delete from authenticated roles;
- append-only decision and exposure records enforced by database triggers and narrow owner-controlled functions;
- explicit service execution grants only after threat review;
- no secrets or protected tokens in error messages, audit payloads, traces or logs.

These are design requirements, not proof that a future implementation will satisfy them.

## 5. Lifecycle and deletion behavior

- Candidate construction records the minimum comparison evidence before any later source lifecycle operation can remove links.
- Withdrawal, correction, anonymisation, key rotation and source deletion do not delete a prior release-exposure record.
- Whether the membership evidence itself must be retained, transformed, cryptographically erased or expired is unresolved. The VDC must balance the need to prevent disclosure through future releases against data minimisation, consent, lawful purpose and retention obligations.
- If historical comparison evidence must be erased, the policy must specify what protection is lost and whether future overlapping releases are blocked or prohibited. Silent deletion is not acceptable.
- A release correction or withdrawal creates a new immutable lifecycle event; it does not rewrite the original release record or pretend the prior distribution never happened.
- If key material is lost, revoked or unavailable, the evaluator fails closed. It must not silently treat unknown history as an empty history.

## 6. Transaction and concurrency requirements

The future release transaction must:
1. derive the canonical candidate and protected cohort server-side;
2. acquire a transaction-scoped lock derived from a canonical, server-controlled disclosure scope;
3. read all relevant immutable exposure history;
4. evaluate candidate against history under the approved policy;
5. persist an immutable decision;
6. bind approval to the exact candidate/content hash;
7. persist the exposure record and transition the snapshot to published only if every required gate passes;
8. commit atomically.

A check performed in one request followed by a separate publication request is not sufficient. The final publish function must re-check the matching decision, policy version, candidate state, approval evidence and content hash while holding the same lock.

## 7. Explicitly rejected shortcuts

- Hashing interview IDs or respondent keys with plain SHA/MD5 and treating the result as anonymous.
- Accepting a client-provided cohort hash, token, denominator or aggregate payload as trusted evidence.
- Reconstructing historical cohort membership after anonymisation from mutable source tables.
- Retaining a permanent identity map solely to support disclosure checks without an approved purpose and retention decision.
- Exposing token values, overlap counts or membership lists to client-side code.
- Treating snapshot code, report title, date label or study label as the disclosure identity.
- Allowing manual aggregate JSON to reach publication without server-derived cohort evidence.
- Letting a PDF/CSV/export endpoint bypass the common release decision.
- Deleting or overwriting a prior exposure record when a release is withdrawn or corrected.
- Treating minimum cell size or complementary suppression as a substitute for repeated-query protection.

## 8. Governance and technical decision gates

No physical schema or migration should be written until all relevant decisions are recorded:

| Gate | Required decision | Required owner/review |
|---|---|---|
| G1 | Protected unit for each reporting profile (person, household, institution, business, community group, etc.) | VDC + independent statistical/privacy reviewer |
| G2 | Deduplication of repeat visits and multiple household members; whether cross-study linkage is permitted | VDC + independent privacy/legal/statistical review |
| G3 | Lawful purpose, consent compatibility, proportionality and data-subject rights for retained membership evidence | VDC + appropriate privacy/legal reviewer |
| G4 | Evidence representation: keyed token, encrypted structure or alternative; domain separation and collision/linkability analysis | Security/cryptography reviewer |
| G5 | Key custody, non-exportability, backup, rotation, compromise, revocation and disaster recovery | Security owner + independent reviewer |
| G6 | Retention, deletion, withdrawal, correction and anonymisation behavior for both failed candidates and released cohorts | VDC + privacy reviewer |
| G7 | Approved reporting profiles, periods, dimensions, query frequency and disclosure-risk thresholds | VDC + statistician |
| G8 | Formal approval roles, independent review, audit evidence and publication channels | VDC governance |
| G9 | Artifact binding, renderer inventory and service-role/bypass threat model | Engineering + security reviewer |

A decision must include its version, rationale, approver, date and evidence reference. Silence or a missing decision means **not approved**.

## 9. Required tests before any migration can be considered

The synthetic model currently tests basic overlap blocking, disjoint cohorts, VDC isolation, cross-profile overlap, immutable history and invalid cohort evidence. The following remain necessary at database/RPC level:

- manual aggregate create cannot mint trusted cohort evidence or publish;
- edit invalidates candidate and decision binding;
- review/approval bind to exact content hash;
- publish rejects missing, stale, mismatched or denied decisions;
- direct table status mutation and privileged alternate writers are blocked;
- two independent database sessions race on overlapping cohorts and cannot both publish;
- withdrawal/anonymisation after release does not erase exposure history;
- correction/supersession preserves original exposure history;
- changed aggregate or artifact hash invalidates approval;
- every dashboard/API/PDF/CSV/spreadsheet/print/shared-link route requires the same immutable release ID;
- missing history, policy, key, lock or evidence fails closed;
- no protected membership data appears in PostgREST, logs, errors, exports or CI artifacts.

All tests must use fictional fixtures in disposable PostgreSQL/local Supabase environments.

## 10. Current status and non-authorisations

- The 20 questionnaire schemas remain draft-only and disabled.
- Formal VDC questionnaire approvals remain 0/20.
- Real-data fieldwork is not authorised.
- No protected-unit or cross-study identity-linkage policy has been approved in this design.
- No production cohort-evidence table, key, token or migration is created by this document.
- No production migration, deployment, merge, publication enablement, fieldwork or public/donor-facing statistics are authorised.

The next safe action is a governance decision record for G1–G9, followed by independent review. Engineering may continue synthetic bypass/concurrency tests without using real respondent data.

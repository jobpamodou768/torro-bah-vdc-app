# Research backend contract — device-held encryption and statistical data classes

**Status:** Required backend design gate; no database migration or live collection is authorised by this document.

## Confirmed implementation mismatch

The current research schema draft has a plaintext JSONB column, research_responses.answer_value. Its batch-save RPC accepts general answers and writes them directly to that column whenever the question is not marked is_sensitive. The automatic statistics calculator reads that same plaintext column.

That design is not compatible with the selected device-held encryption model for all identifying or linkable respondent answers. A boolean is_sensitive flag alone is insufficient: a question marked non-sensitive can still contain a name, exact location, free text, exact date, rare occupation or a combination that identifies a household.

The live Preview database currently has zero research tables. Keep it that way until this contract is implemented and tested.

## Required question classification

Every published question version must carry one immutable server-controlled classification:

| Classification | Storage | Rules |
|---|---|---|
| aggregate_safe | Structured coded value in research_responses.answer_value | Only closed categories or boolean values approved for aggregate analysis; no free text, names, exact location, exact dates or direct identifiers |
| protected_encrypted | Client-side encrypted envelope in a dedicated protected-response table | All free text, location, exact numeric/date values, linkage-sensitive and identifying content |
| sensitive_encrypted | Client-side encrypted envelope plus specific consent record | Health, disability, religion or other sensitive answers; specific, voluntary consent and purpose limitation required |

Fail closed: a new question defaults to protected_encrypted. is_sensitive=true must imply sensitive_encrypted. Classification cannot be downgraded after a questionnaire version is published; create a new version and obtain fresh review.

For age, household size, income, water access and similar statistics, use approved ranges/bands or closed categories rather than exact values where possible. Do not let the client submit its own classification.

## Storage and RPC contract

1. The server loads the published question and its classification. It ignores any classification supplied by the client.
2. aggregate_safe values may enter answer_value only when the question is closed-choice or boolean and the value exactly matches its published option schema.
3. protected_encrypted and sensitive_encrypted answers must never enter answer_value. They are stored as authenticated ciphertext envelopes produced by the device-held encryption module.
4. A ciphertext envelope includes algorithm/format version, payload nonce/ciphertext, context binding, key version and per-device wrapped DEKs. The server validates shape, size, recipient set, interview/question context and key-version status without decrypting.
5. The database enforces storage mode and question classification with a trigger/constraint-backed rule, not merely a client-side check.
6. Direct authenticated INSERT/UPDATE/DELETE on response and envelope tables remains revoked. Narrow RPCs re-check active account, approved membership, VDC, study assignment, device status, consent, question visibility, revision and idempotency.
7. Reviewers/verifiers must have an approved device recipient envelope before they can decrypt a protected response. Device revocation blocks future server access but cannot erase plaintext already seen or a private key already copied.
8. Aggregate calculators read only aggregate_safe coded responses. They must not decrypt protected answers or accept caller-supplied aggregate JSON as authoritative.
9. Small-cell suppression and repeated-query differencing controls remain separate mandatory publication gates.

## Device recipient and workflow consequence

At capture time, the DEK must be wrapped to the enumerator's approved device and the approved recipient devices required by the study's review workflow. The server supplies only public keys for currently approved, in-scope devices. It never supplies private keys or plaintext DEKs.

If an assigned reviewer is added after capture, the system cannot silently grant that reviewer access. A currently authorised device must perform a controlled re-wrap, or an approved dual-custodian recovery procedure must be used. This is why device enrolment, assignment changes, key custody and reviewer access must be designed together.

## Required tests before a migration is prepared

- Plaintext answer writes are rejected for protected_encrypted and sensitive_encrypted questions.
- Encrypted envelope writes are rejected for aggregate_safe questions.
- Free-text, location and exact-date questions cannot be classified aggregate_safe.
- A client-supplied classification is ignored.
- A published question's classification cannot be downgraded in place.
- Encrypted payloads cannot be copied across VDC, study, interview, question or field-purpose context.
- Unapproved, suspended or revoked device recipients cannot be added to new envelopes.
- Reviewers without a recipient envelope cannot decrypt.
- Aggregate calculator excludes every protected and sensitive response.
- Idempotency, stale revision, withdrawal and retention tests cover encrypted envelopes.
- All direct table privileges, RLS policies, function grants and append-only audit rules are tested with real local Supabase Auth/PostgREST requests.

No research migration should be applied to Preview or Main until these conditions pass, the key-custodian recovery policy is approved, and the VDC governance authority approves the research permissions.

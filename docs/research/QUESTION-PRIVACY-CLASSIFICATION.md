# Research question-level privacy classification

**Status:** Implemented as a draft repository change in PR #73; pending automated verification and independent review. No respondent-response storage is created by this work.

## Purpose

Every instrument question must declare how an answer may be handled before the instrument can be submitted or independently approved. The classification becomes part of the immutable instrument content digest, so fieldwork authorizations and consent remain bound to the exact reviewed version.

## Fields stored in each question definition

- `storage_class`: `protected_encrypted` or `aggregate_only`.
- `sensitivity_category`: `none`, `health`, `financial`, `political`, `legal`, `biometric`, `location`, or `other_sensitive`.
- `sensitivity_justification`: documented reason, required for a sensitive category.
- `allow_decline`: explicit Boolean right to skip/decline the question.
- `risk_level`: `low`, `moderate`, or `high`.
- `aggregation_justification`: documented reason required for aggregate-only storage.

## Default and validation rules

1. A legacy or unclassified question is normalised to `protected_encrypted`, sensitivity `none`, risk `moderate`, and `allow_decline=true`. It is never silently treated as aggregate-safe.
2. Sensitive questions must be optional, allow decline, remain in protected/encrypted storage, and have a 10–500 character justification.
3. Sensitive questions cannot use aggregate-only storage.
4. Aggregate-only is permitted only for Boolean, single-choice or multi-choice questions explicitly rated low risk, with no sensitivity category and a 10–500 character aggregation justification.
5. Free text, numeric, date and other open-ended answer types cannot use aggregate-only storage.
6. The instrument author records the proposed classification; independent Chairperson approval reviews and approves the entire immutable instrument schema. A client-side field selection alone does not confer approval.
7. The server validates the same rules at creation, submission and independent approval. The normalized schema is included in the content digest.

## What this does not mean

- `protected_encrypted` is a storage requirement for a future response system; it does not mean a response table or encryption implementation exists yet.
- `aggregate_only` does not authorise publication or disclosure of small groups. Future statistical output must still enforce minimum-cell suppression, differencing protection, purpose limitation and Chairperson publication endorsement.
- The classification does not infer sensitivity from question wording. Authors must disclose the nature of the information and justify it; reviewers must challenge inappropriate or unnecessary questions.
- No respondent answers, personal data, fieldwork or publication are activated by this schema work.

## Mandatory next gates before response storage

- Add stable option identifiers, ordering and explicit answer-validation constraints without breaking existing version digests.
- Define response/batch/device/key-envelope relationships against the current approved instrument, fieldwork authorization, enumerator assignment and consent records.
- Enforce the question storage class server-side: aggregate-only responses must be reduced to approved aggregates without retaining respondent-level answers; protected answers must be encrypted before persistence with authenticated instrument/question context.
- Verify trusted collection-time evidence, explicit upload deadlines, revocation, consent withdrawal, retention, correction and deletion/anonymisation behaviour in one atomic acceptance transaction.
- Complete local Supabase Auth/RLS/Edge, PostgreSQL concurrency/replay and Playwright acceptance tests before any hosted migration or collection activation.

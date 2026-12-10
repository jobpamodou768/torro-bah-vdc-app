# Research question privacy classification

## Purpose

Every question in an approved Research instrument must have a safe, reviewable handling class before respondent-response storage is designed or enabled. The classification is part of the versioned instrument JSON and therefore part of its SHA-256 content digest. Fieldwork authorizations and participant consent remain bound to that exact approved instrument version and digest.

## Classes

- **Protected** — the default for every unclassified or legacy question. The future response-storage implementation must encrypt respondent-level values and restrict access to authorised research roles. Free text, identifiers, dates, numeric values and other unclassified answers remain protected; wording alone never makes an answer aggregate-safe.
- **Sensitive** — enhanced protection is required. A sensitive question must be optional, respondents must be able to decline it, and the instrument must record an explicit sensitivity category and a meaningful justification. Categories currently supported: health, financial, political, legal, biometric, precise location, children and other.
- **Aggregate-safe** — an explicit classification for low-risk closed-choice or boolean questions only. It requires a justification and independent instrument approval. This label is not permission to expose individual answers; any future publication still needs aggregation, small-cell suppression and disclosure review.

## Non-negotiable rules

1. Every question must allow a respondent to skip or decline. The database rejects an explicit allow_decline=false; legacy absence is interpreted as true. New instruments always set required=false so a respondent's right to decline cannot be contradicted by a mandatory-answer flag. For legacy instruments, the decline rule takes precedence over the old required flag.
2. Sensitive questions cannot be marked required.
3. Sensitive questions require a category and a 20–1,000 character justification.
4. Aggregate-safe is never inferred from wording or answer type alone. It is limited to boolean, single-choice and multi-choice questions and requires a 20–1,000 character justification.
5. Legacy questions without a privacy class remain protected. The migration does not rewrite approved instrument content or invalidate existing digests.
6. Invalid question privacy metadata blocks instrument submission and approval in the database, not only in the browser UI.

## Implementation boundary

Migration 202612100010_research_question_privacy_classification.sql updates the shared question-schema validator and adds a database trigger for submission/approval. The questionnaire builder captures the class, category and justification; the reviewer sees those details before deciding.

This is a schema and governance safeguard, not a completed response-storage or encryption implementation. No respondent-response tables, response submission RPCs, offline sync acceptance endpoints or publication activation are created by this work. Before any response storage is built, the future implementation must enforce encryption for protected and sensitive values, enforce role-based access and retention/withdrawal rules, and keep aggregate outputs separate from respondent-level data. Client-side labels alone are never a security control.

## Synthetic acceptance coverage

The disposable PostgreSQL runtime test covers:
- legacy unclassified instruments;
- rejection of required sensitive questions;
- rejection of sensitive questions missing a category or justification;
- rejection when a respondent cannot decline;
- rejection of free-text aggregate-safe classification;
- independent approval of valid sensitive and aggregate-safe instrument versions.

The Playwright browser test checks that the builder defaults to protected, permits an optional sensitive question with category and justification, disables its required flag, includes the decline right, and displays privacy metadata in the independent-review register.

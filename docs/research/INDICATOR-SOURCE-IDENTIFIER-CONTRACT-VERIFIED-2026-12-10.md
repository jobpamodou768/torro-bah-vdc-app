# Indicator Source Identifier Contract — Verified Finding

**Date:** 2026-12-10  
**Repository ref inspected:** `feature/research-instrument-consent-binding-2026-12-09`

The existing migration `202612090009_research_instrument_question_labels.sql` defines `public.research_validate_question_schema(jsonb)`. Its validated question objects require:

- `id`: stable-format identifier matching `^[a-z][a-z0-9_]{1,39}$`, unique within the instrument schema;
- `type`: one of the supported question types;
- `label`: human-readable wording;
- `required`: boolean;
- `options`: validated for choice questions.

**Implementation consequence:** the indicator source-binding table can reference the question using the exact `id` value inside the pinned instrument version's `question_schema`. It must not depend on a question's display label, array position, or a client-provided question definition.

The database-side source-binding validator should verify all of the following in one transaction:

1. The instrument ID, VDC ID and study ID match the selected indicator's scope.
2. The instrument is approved.
3. The instrument version and SHA-256 digest equal the pinned values.
4. The question ID exists exactly once in that instrument's validated `question_schema`.
5. The source role (for example numerator, denominator, disaggregation or contextual metadata) is from a fixed allow-list.
6. The source binding cannot be edited after the indicator version is submitted; a revised definition requires a new version.

This confirms that the stable question-ID contract exists in the repository. It does not resolve the separate governance question of who is authorised and qualified to approve statistical indicator definitions.

# Research preview consent-to-instrument binding gap — 2026-12-10

## Executive finding

The connected preview database does **not** yet contain the relational instrument-binding and consent-history safeguards defined in repository migration `202612090014_research_instrument_consent_relational_binding.sql`.

This is a confirmed schema/function gap from read-only catalog inspection, not an assumption based on migration filenames. The repository migration is also one of the four repo-only migration files identified in PR #86; it is not represented in the preview migration ledger by name.

**Release boundary:** Do not use the current preview consent workflow for real participants or activate fieldwork. Keep response collection disabled until the migration is reviewed, tested on a clean local Supabase baseline, and separately approved for any hosted rollout.

## Read-only preview evidence

The following current preview definitions were inspected through catalog queries:

### `research_instruments` — 15 columns

The table currently has the original instrument identity/content and approval fields, including:
- `id`, `vdc_id`, `study_id`
- `instrument_code`, `instrument_version`
- `title`, `purpose`, `question_schema`
- `status`, `created_by`, `approved_by`, `approved_at`, `approval_note`
- `created_at`, `updated_at`

It does **not** currently contain `content_digest`.

### `research_fieldwork_authorizations` — 16 columns

It currently binds an authorization to VDC and study and stores the request dates, safeguards, status and decision metadata. It does **not** contain:
- `instrument_id`
- `instrument_version`
- `instrument_digest`

Therefore the hosted authorization row cannot currently enforce an exact approved instrument/version/content digest relationship.

### `research_participant_consents` — 16 columns

It currently stores VDC, study, fieldwork authorization, participant reference, consent protocol/version, decision/method, consent timestamp, recorder, and withdrawal metadata.

It does **not** contain:
- `instrument_id`
- `instrument_version`
- `instrument_digest`

The current hosted `research_record_participant_consent` function signature accepts VDC, study, authorization, participant reference, protocol reference, consent version, decision, and method. It does not accept or resolve an exact approved instrument ID/version/digest through the authorization record.

### Existing hosted safeguards

The current hosted consent function checks active fieldwork authorization, the protocol reference, an active enumerator assignment, approved study status, and duplicate participant references. The current withdrawal function records a withdrawal event.

These controls are useful but do not replace relational binding to the exact approved instrument or the stricter immutable consent-history guard in the repository migration.

## Repository migration intended to close the gap

The repository migration `202612090014_research_instrument_consent_relational_binding.sql` proposes the following additive safeguards:

1. A deterministic SHA-256 `content_digest` for the instrument's code, version, title, purpose and question schema.
2. A unique composite instrument key binding instrument ID, VDC, study, version and digest.
3. Immutable approved/retired instrument content.
4. Exact approved instrument ID/version/digest binding on fieldwork authorization rows through a composite foreign key.
5. Exact instrument binding on participant consent rows through a composite foreign key.
6. A consent-history guard that prevents deletion or alteration of the original consent decision and permits only a one-way withdrawal transition.
7. A partial uniqueness rule preventing more than one active agreed consent for the same VDC, study and participant reference.
8. Updated server-side consent and fieldwork functions that verify the approved instrument binding and digest before proceeding.

This migration does not create respondent-answer tables or response-capture endpoints. It is a prerequisite safeguard, not authorisation to begin collection.

## Required review before any hosted rollout

- Confirm migration compatibility with the complete preview schema and actual applied migration history.
- Test backfill/digest generation against synthetic instruments and verify digest stability.
- Test exact VDC/study/instrument/version/digest mismatch rejection.
- Test approved instrument immutability and retirement behaviour.
- Test consent record immutability, one-way withdrawal, repeat-consent handling and concurrent duplicate attempts.
- Test fieldwork authorization and revocation interactions.
- Test all paths using real local Supabase Auth-issued synthetic JWTs and API-level RLS across at least two synthetic VDCs.
- Inspect function EXECUTE grants and trigger-only function ACLs after migration.
- Use Playwright for browser acceptance only after backend integration tests pass.
- Obtain explicit approval before applying any migration to the hosted preview.

## Phone-first working method

The catalog evidence was obtained using read-only SQL through the connected Supabase integration. This avoids requiring the maintainer to install Docker or operate a desktop CLI. It does not create a canonical schema dump; further catalog reconciliation remains necessary before a clean-install baseline can be trusted.

## Safety status

- Preview inspection was read-only.
- No consent or participant rows were read.
- No migration was applied to the hosted preview.
- No schema, grants, policies, or functions were changed.
- No respondent-response tables, answer-capture RPCs, Edge Functions, response UI, or offline queue were created.
- Fieldwork remains unauthorised.

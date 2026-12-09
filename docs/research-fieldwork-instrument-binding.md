# Research Fieldwork Instrument Binding — Design Decision Record

Status: proposed database correction; not yet implemented. No live schema or data changes.

## Confirmed current behaviour

The fieldwork request function in `202612090003_research_fieldwork_authorization_gate.sql` requires an `approved_instrument_ref` string inside the safeguards JSON object. It checks that the string is non-empty, but does not resolve it to a row in `research_instruments` or prove that the referenced instrument is approved, belongs to the same VDC and study, or remains the instrument used for a response.

The current instrument registry in `202612090008_research_instrument_registry_approval.sql` contains:
- `id`, `vdc_id`, `study_id`
- `instrument_code`, `instrument_version`
- `question_schema`
- lifecycle status, creator and independent approval fields.

Migration 009 requires each question to have a stable ID, label, supported type and required flag. The registry has no approved-content digest or immutable approved snapshot yet.

The enumerator assignment is correctly linked to the fieldwork authorization and study through composite VDC foreign keys. Consent is linked to the study and fieldwork authorization and checks an active assignment when recorded. The assignment migration also permits the assigned enumerator to record consent and withdrawal through a bounded function path.

## Proposed relational correction

A future migration should add a required `instrument_id` to each fieldwork authorization, with a composite foreign key to `research_instruments(id,vdc_id)`. It must also enforce that the selected instrument's `study_id` equals the authorization's `study_id`. This can be enforced with a composite unique key and composite foreign key including `study_id`, or an equivalent trusted constraint/trigger.

At fieldwork request time:
1. Resolve the submitted instrument ID to an exact VDC-scoped row.
2. Require the same study ID and `status='approved'`.
3. Require the approval actor to be independent of the instrument creator.
4. Capture the approved instrument version and a server-calculated digest of a canonical representation of its question schema and relevant metadata.
5. Do not accept an arbitrary client-supplied digest as evidence.

At fieldwork decision time:
1. Re-read and lock the linked instrument row.
2. Confirm it is still approved and the approved content digest still matches.
3. If it has been retired or its approved content has changed, block approval and require a new instrument version/review.
4. Preserve the exact instrument version/digest on the authorization for later audit.

At response acceptance time:
1. Require the response session's instrument ID/version/digest to match the authorization's immutable approved binding.
2. Require each answer's question ID and value to validate against that exact approved schema.
3. Never reinterpret old offline answers against a newer instrument version.

## Instrument immutability

Direct authenticated writes to the instrument table are already revoked and changes are expected through RPCs, but the complete deployed migration chain must be checked for any update path that could mutate `question_schema`, title or purpose after approval.

The future implementation must enforce approved-version immutability at the database layer. Any change to question wording, IDs, type, options, required flags, or other meaning-bearing content creates a new version and requires independent approval. Retiring an instrument must not rewrite its historical schema or digest.

The digest algorithm and canonical serialization must be specified once and shared by database and trusted server implementation. It must use an explicit UTF-8 canonical format, stable object-key ordering, defined Unicode normalization, and unambiguous number/string handling. A digest is an integrity identifier, not anonymisation or encryption.

## Consent and re-consent issue

The current consent table has a unique constraint on `(vdc_id,study_id,participant_ref)`. That prevents a second consent record for the same pseudonymous participant and study, including a legitimate re-consent after a protocol update or correction.

Before designing response linkage, decide whether:
- one participant reference can have a consent history with multiple protocol versions; and
- re-consent creates a new immutable consent event/version while preserving the prior decision and withdrawal history.

The recommended direction is to preserve consent history rather than overwrite an earlier decision. A future schema should make the active consent state unambiguous and ensure withdrawal of an earlier consent cannot be bypassed by creating a duplicate reference. The privacy reviewer must define whether re-consent can restore permission for future collection, and what happens to data collected under the withdrawn version.

## Required tests

- Fieldwork request rejects missing, malformed, unknown, unapproved, retired, wrong-study and cross-VDC instrument IDs.
- Fieldwork request captures a server-calculated approved schema digest.
- Fieldwork decision rejects an instrument that was retired or altered after request.
- Instrument schema mutation after approval is blocked; a new version requires a new independent approval.
- Responses bound to a different instrument version/digest are rejected.
- Consent re-consent, withdrawal and protocol changes preserve a clear, auditable history and cannot silently reinstate withdrawn permission.
- All tests run in disposable PostgreSQL against the complete current migration chain; no production respondent data is used.

## Release boundary

This is a design record only. Do not apply a migration, create response tables, enable device sync, or authorise fieldwork until the database design, independent privacy/security/statistical reviews and automated tests pass.

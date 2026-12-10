# Preview migration ledger versus repository reconciliation

**Inspection date:** 2026-12-10  
**Source environment:** Torro Bah Finance Preview (read-only)  
**Repository reference:** `feature/research-preview-schema-baseline-recovery-2026-12-10`

## Comparison result

The preview migration ledger contains **96 entries**. The repository migration directory contains **32 SQL files**.

| Comparison | Count |
|---|---:|
| Preview ledger entries | 96 |
| Repository migration files | 32 |
| Exact version-prefix matches | 0 |
| Name matches after removing timestamp prefixes/suffixes | 28 |
| Preview ledger entries without a matching repository filename | 68 |
| Repository files not represented by a matching preview ledger name | 4 |

The name comparison normalizes timestamp-like numeric prefixes and suffixes because the preview ledger versions differ from the repository filename versions. It is a filename/name correlation only; it does not prove that the SQL contents are byte-for-byte or semantically identical.

## Four repository migrations not represented in the preview ledger by name

- `202612090014_research_instrument_consent_relational_binding.sql`
- `202612100009_research_explicit_offline_upload_deadline.sql`
- `202612100010_research_question_privacy_classification.sql`
- `202612100011_research_question_option_identifiers.sql`

These should be treated as unapplied to the inspected preview unless a separate migration record or equivalent schema change is demonstrated. In particular, the preview Research instrument table was previously observed without the later `content_digest` field. Do not apply these migrations to the hosted preview merely to make histories align.

PR #83's new trigger-privilege migrations are later feature-branch work and are also not included in the 32-file reference comparison above.

## Sixty-eight preview-only ledger names

The unmatched preview entries include:
- initial preview-generated base-table, constraint, index, RLS, function, trigger, and membership-sequence batches;
- function execution/search-path hardening and table privilege allowlists;
- financial currency, transaction, approval, posting, receipt, and access-control changes;
- membership foundation, verification, role, profile/photo, and card-verification changes;
- officer reporting, vacancy, document access, and account-history changes.

These entries explain why the preview schema cannot be rebuilt from the current repository migration folder alone. They must be reconciled to a canonical schema-only export and source history, not recreated by guessing from the migration names.

## Critical interpretation

1. **Zero exact version matches** means the current repository migration filenames cannot be safely treated as the preview's applied migration sequence.
2. **Twenty-eight normalized name matches** are useful leads for file-by-file comparison, not proof of equivalence.
3. **Sixty-eight preview-only entries** include foundational and finance/membership work that the repository does not currently reproduce as a complete ordered migration chain.
4. **Four repository-only migrations** must remain unapplied to the hosted preview unless separately approved and validated.
5. The 96-entry preview ledger must not be overwritten, repaired, or rewritten as part of this reconciliation.

## Required next action

Obtain a canonical schema-only export of the preview and preserve it as a reference artifact. Then compare each of the 28 likely corresponding migrations against its resulting object definitions, identify the objects represented by the 68 preview-only entries, and determine whether the four repository-only files are intentionally pending.

A clean local baseline must be assembled only after that reconciliation. Test it in a disposable local Supabase environment. Do not use the hosted preview as a migration sandbox.

## Safety boundary

This comparison used migration metadata and repository filenames only. It did not read application table rows, Auth users, storage objects, secrets, or key material. No hosted database changes were made. No respondent-response tables, capture RPCs, response UI, offline response queue, or fieldwork activation were introduced.

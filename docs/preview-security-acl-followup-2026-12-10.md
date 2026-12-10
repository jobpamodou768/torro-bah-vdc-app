# Preview privilege follow-up: unpolicied tables and public API functions

**Inspection date:** 2026-12-10  
**Environment:** Torro Bah Finance Preview  
**Method:** Read-only PostgreSQL catalog and function-definition inspection.

## Tables without a public RLS policy

Four public tables have no policy rows:

| Table | Explicit table grants observed |
|---|---|
| delegations | postgres, service_role |
| membership_card_issues | postgres, service_role |
| membership_categories | postgres, service_role |
| test_table | postgres, service_role |

No `anon` or `authenticated` table grants were returned for these four tables. Their lack of policies therefore does not by itself indicate public exposure. Before baseline approval:
- verify effective grants and inherited role memberships;
- confirm each table is intentionally service-role/owner-only;
- establish the provenance and purpose of `test_table`;
- add a local API-level negative test proving anon/authenticated cannot read or mutate them.

Do not add blanket RLS policies merely to make policy counts uniform.

## Direct function EXECUTE grants for anonymous users

Catalog ACL expansion identified three public functions with EXECUTE granted to `anon`:

1. `research_governance_authority_event_immutable()` — trigger-only. It also had PUBLIC and authenticated grants. PR #83 now proposes revoking direct EXECUTE from PUBLIC, anon, and authenticated.
2. `validate_member_role_assignment()` — trigger-only for INSERT/UPDATE on `member_role_assignments`. It also had PUBLIC and authenticated grants. PR #83 now proposes revoking direct EXECUTE from PUBLIC, anon, and authenticated.
3. `verify_vdc_membership_card(text)` — an intentional anonymous card-verification RPC candidate that requires separate privacy and abuse-resistance review.

The first two are trigger-only functions and should not be directly exposed as RPCs. PR #83 contains feature-branch-only revocation migrations and a static regression test; it has not been applied to the hosted project.

## Membership-card verification RPC review

The function `verify_vdc_membership_card(card_token text)`:
- is SECURITY DEFINER with an empty search_path;
- selects a card by an exact match on `membership_card_issues.verification_token`;
- returns card serial, VDC name, member name, membership number, membership status, verification status, and issue timestamp;
- returns at most one matching row;
- has EXECUTE for anon and authenticated.

The token column is UUID, NOT NULL, defaults to `gen_random_uuid()`, and has a unique index. This provides a high-entropy opaque lookup token, but does not remove the need for safeguards around a public lookup endpoint.

Before treating this as release-ready, verify:
- public QR verification is an explicitly approved business requirement;
- returned member fields are the minimum necessary and are approved for public disclosure;
- revoked, replaced, suspended, and expired cards cannot be reported as valid;
- tokens are never logged or included in analytics/URLs that third parties can observe;
- requests are rate-limited at an appropriate API/gateway layer and monitored for enumeration attempts;
- token rotation/reissue invalidates the previous token;
- the endpoint is tested with invalid, malformed, replayed, revoked, and cross-VDC token cases.

No token values or member records were queried. No changes were made to this RPC or its grants. Do not revoke anon EXECUTE until the intended public verification workflow and replacement access path are reviewed; doing so could break QR card verification.

## Required local acceptance tests

1. Confirm anon/authenticated cannot invoke either trigger-only function after PR #83 migrations.
2. Confirm the existing triggers still enforce their validation/immutability behaviour after those revocations.
3. Confirm anon cannot access the four tables without policies, directly or through exposed views/RPCs.
4. Confirm the public card-verification RPC returns only the documented minimal fields for a valid token and no row for unknown/revoked tokens.
5. Confirm the API layer applies rate limits and does not log raw verification tokens.
6. Confirm the authenticated VDC roles can only invoke the approved business RPCs within their own VDC.

## Safety boundary

This is a read-only review record. No hosted grants, policies, functions, tables, or data were changed. No response-capture implementation or real-data fieldwork was introduced.

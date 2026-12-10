# Preview SECURITY DEFINER and public function ACL review — 2026-12-10

## Scope

Read-only inspection of public function metadata, effective EXECUTE privileges, ACLs, and three function definitions. No function was called. No data rows, card tokens, Auth users, secrets, or Vault values were queried. No hosted database changes were made.

## SECURITY DEFINER inventory

The preview contains 83 public SECURITY DEFINER functions. All 83 have an explicit empty `search_path` setting (`search_path = ''`). This is a positive hardening baseline, but it does not establish that function bodies correctly authorize the caller, scope every query to the correct VDC, or avoid data leakage.

Effective EXECUTE privilege summary from the catalog:

- 1 SECURITY DEFINER function is executable by `anon`.
- 55 SECURITY DEFINER functions are executable by `authenticated`.
- 27 SECURITY DEFINER functions are not executable by either `anon` or `authenticated` (service/owner paths may still exist).

The 83 functions still require systematic review for:
- Caller identity and active-account checks.
- VDC membership, role, and permission checks inside the function, not only in the UI.
- Explicit target-row VDC matching and cross-VDC negative cases.
- Input validation, state-transition validation, and separation of duties.
- Search-path-safe object references and safe dynamic SQL.
- Return fields, exception messages, logging, and side-channel leakage.
- Correct EXECUTE grants for authenticated, anon, service_role, and owner roles.
- Trigger-only functions not being exposed as direct API calls.

## Anonymous membership-card verification

The only public SECURITY DEFINER function with effective `anon` EXECUTE is:

`public.verify_vdc_membership_card(card_token text)`

It is SECURITY DEFINER, STABLE, and has an empty search path. It performs an exact lookup by the supplied verification token and returns:

- Card serial
- VDC name
- Member full name
- Membership number
- Membership status
- Verification status (VALID / NOT VALID)
- Issue timestamp

The function checks the card issue status and member approval status before returning VALID. It returns at most one row.

### Decision boundary

This function appears to support the public QR membership-card verification workflow. Do not revoke anonymous EXECUTE automatically: doing so could break public card verification. Equally, do not treat its current output as privacy-approved without a product/governance decision.

Required safeguards and acceptance tests:
1. Decide the minimum public fields necessary for a verifier to establish card authenticity. Consider whether full member name and membership number should be partially masked or omitted.
2. Verify active, revoked, replaced, suspended, expired, and otherwise invalid card states.
3. Confirm reissue/rotation invalidates the previous token.
4. Test malformed, blank, oversized, random, replayed, and cross-VDC tokens.
5. Ensure tokens never appear in application logs, analytics, error messages, or URLs where they can leak through referrers/history.
6. Add rate limiting and abuse monitoring at an appropriate API boundary.
7. Ensure response behaviour does not reveal whether an arbitrary member or card record exists beyond the intended verification result.
8. Confirm token entropy, UUID generation, and uniqueness constraints in the complete schema baseline.

No card tokens or member records were retrieved during this review.

## Trigger-only functions with public API EXECUTE

Two additional public functions are trigger functions, not SECURITY DEFINER functions, but catalog inspection showed effective EXECUTE for both `anon` and `authenticated`:

- `public.research_governance_authority_event_immutable()`
- `public.validate_member_role_assignment()`

The first always raises an append-only exception to prevent mutation of Research governance-authority event rows. The second validates that a member and role appointment belong to the same VDC, that the role is active, and that assigning `system_admin` requires the relevant permission.

These functions should be callable by their triggers, not directly by API roles. PR #83 proposes revoking EXECUTE from PUBLIC, anon, and authenticated for both. That proposal is still branch-only and has not been applied to the hosted project. Validate trigger operation and effective ACLs in a clean local Supabase environment before considering any deployment.

## Other public function ACL observation

The catalog returned 55 SECURITY DEFINER functions executable by authenticated users. This includes core permission helpers and workflow RPCs across membership, finance, officer governance, and Research. Their presence is not automatically a vulnerability: each function must be tested against its intended authorization contract and its returned fields.

The inventory query also showed that no SECURITY DEFINER function had a non-empty or unset search_path; all 83 were configured with an empty search path. This finding narrows one class of risk but does not replace body-level review.

## Required next work

1. Review SECURITY DEFINER function bodies in groups: core identity/permission helpers, membership/governance, finance, officer reporting, then Research.
2. Create negative API tests using actual local Supabase Auth-issued JWTs for at least two synthetic VDCs.
3. Confirm authenticated callers cannot use helper RPCs to inspect another VDC by changing UUID arguments.
4. Preserve the anonymous QR workflow pending an explicit privacy and abuse-control decision.
5. Revoke direct API EXECUTE from trigger-only functions in the local baseline and verify their triggers still work.
6. Keep hosted preview unchanged until the baseline, test suite, and deployment plan are reviewed.

No respondent-response schema, capture endpoint, response UI, offline queue, fieldwork activation, merge, deployment, or hosted DDL is authorised by this review.

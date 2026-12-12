# Research role and permission acceptance matrix

**Status:** Working acceptance reference; not an approved VDC role policy.  
**Scope:** Current Research UI/browser regression scenarios only. This document does not grant permissions or change role assignments.

## Principles

- The application authorizes Research actions through explicit permission codes scoped to a VDC. A role name alone is not proof of access.
- Keep permission bundles narrow and separate creation, independent approval, fieldwork authorization, assignment, collection, reporting, device management and audit.
- Do not infer a new role's permissions from its title.
- Browser tests with synthetic permissions demonstrate UI visibility and interaction only. Backend RLS/RPC tests remain necessary for database enforcement.
- The `manage_research_devices` permission exists in the backend foundation, but it is not automatically assigned to Secretary General or any other officer. A real VDC role assignment requires an explicitly approved permission mapping.

## Existing tested permission contexts

| Context used in tests | Permission(s) supplied | Intended tested scope |
|---|---|---|
| Secretary General / study and instrument preparation | `create_research_projects`, `manage_research_governance`, `manage_research_instruments` | Prepare and submit study/instrument/governance records; cannot self-approve independent decisions. |
| Chairperson / independent approvals | `approve_research_projects`, `approve_research_instruments`, and in fieldwork scenario `authorize_research_fieldwork` | Independently review/endorse or reject the relevant submission; fieldwork authorization is separately permission-gated. |
| Auditor | `audit_research_history` | Read audit/consent history; no consent recording or withdrawal controls. |
| Fieldwork requester | `create_research_projects`, `request_research_fieldwork` | Submit fieldwork request; does not authorize it. |
| Enumerator assignment manager | `request_research_fieldwork`, `manage_research_enumerator_assignments` in the Secretary General workflow; assignment-only synthetic case has only `manage_research_enumerator_assignments` | Manage eligible enumerator assignments; assignment-only case cannot access studies, governance, authorization, offline, device, reports, privacy or consent collection. |
| Enumerator | `collect_research` | Consent/collection workspace only when database-side assignment and fieldwork checks also permit it. |
| Reports-only reader | `view_research_reports` | Research navigation/report scope only; no studies, governance, fieldwork, device or collection controls. |
| Device-management-only reader | `manage_research_devices` | Device workspace only; no study creation, governance, fieldwork, reports or collection controls. |
| Research Coordinator role context | `research_coordinator` role code; no mock permission list supplied | Explicitly scoped device workspace in the browser test; no project, governance, fieldwork, offline, reports or privacy access. |
| Unprivileged read-only reader | No Research permissions | No Research navigation. |

## Unresolved role-definition item

The inspected application code does not define a dedicated `research_manager` role or an approved Research Manager permission bundle. Do not create a broad bundle or mark “Research Manager acceptance” complete by assumption.

If the VDC wants this position, its governing authority must approve:
1. the position's purpose and accountable officer;
2. the exact permission codes needed for its duties;
3. prohibited combinations (especially creation versus independent approval);
4. VDC scope, delegation, expiry and revocation rules; and
5. acceptance scenarios for both allowed and denied actions.

Only then should the approved bundle be added to role configuration and tested in browser, PostgreSQL/RLS and Auth/JWT/PostgREST suites.

## Remaining acceptance work

- Verify each existing permission context against the canonical hosted schema after that baseline is safely recovered.
- Add explicit negative tests for any currently uncovered permission combinations; do not invent a role to fill a test gap.
- Keep respondent-answer capture and fieldwork activation disabled until all release gates and a separate approval are complete.


## Device-manager assignment gate

The backend permission code `manage_research_devices` and its VDC-scoped read policies are present and CI-tested. The migration intentionally does not seed this permission onto the Secretary General role or any other production role. The local test assigns it only to a synthetic disposable role to verify the manager path.

Before a real officer receives device-management access, the VDC must approve the position, exact permission bundle, separation-of-duties rule (no self-approval), VDC scope, delegation, expiry and revocation. Until then, no officer is assumed to be a device manager.

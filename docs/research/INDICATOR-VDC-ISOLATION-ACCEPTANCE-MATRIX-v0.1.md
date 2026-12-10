# Research Indicator VDC Isolation Acceptance Matrix v0.1

## Purpose

Verify that the indicator catalogue's row-level security remains scoped to the VDC that granted a user's role. This is a database security acceptance test, not a new access grant or production activation.

## Test identity

The PostgreSQL 17 disposable CI fixture creates two VDC contexts. The test acts as a Secretary General assigned only to the second VDC and attempts to read records belonging to the first VDC. The role's indicator-management permission is present in the CI fixture so the test verifies VDC scoping rather than merely testing a user with no indicator permission anywhere.

## Required outcomes

| Protected resource | Expected result for other-VDC officer |
| --- | --- |
| Indicator definitions | Zero rows from the first VDC |
| Indicator versions | Zero rows from the first VDC |
| Source bindings | Zero rows from the first VDC |
| Indicator event history | Zero rows from the first VDC |
| Immutable validation receipts | Zero rows from the first VDC |

The runtime test fails if any protected row is visible.

## Existing structural safeguards

The catalogue schema also uses composite VDC foreign keys to prevent a definition/version/source binding/event relationship from crossing VDC boundaries. RLS read policies call the existing VDC-scoped permission engine. The immutable rule-set catalogue has direct access revoked from application roles.

## Scope and limits

- All records and identities are synthetic and exist only in disposable CI PostgreSQL.
- This test does not grant production permissions or change role assignments.
- No hosted Supabase migration or deployment is performed.
- No respondent-response tables or collection endpoints are created.
- No real-data fieldwork, cross-VDC aggregation, or publication is authorised.
- A passing test is evidence for these tested database paths, not a substitute for a full security review of every platform module or deployment configuration.

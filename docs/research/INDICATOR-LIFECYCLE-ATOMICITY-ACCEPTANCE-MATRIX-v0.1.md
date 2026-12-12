# Research Indicator Lifecycle and Atomicity Acceptance Matrix v0.1

## Purpose

Verify that indicator review, rejection, revision, and retirement operations enforce valid lifecycle transitions and do not leave partial state or audit changes after rejected operations.

## Automated acceptance checks

The disposable PostgreSQL 17 runtime test verifies:

- A submitted version cannot be revised before a review decision.
- A rejection without a meaningful written reason is denied.
- A denied rejection leaves the version submitted and does not append a rejection event.
- An approved version cannot receive a second review decision or have its approval audit event duplicated.
- A rejected version cannot be retired as though it were approved.
- Retirement without a meaningful written reason is denied and leaves the approved version unchanged.
- A retired version cannot be reopened by creating another revision from it.
- A retired indicator definition cannot receive a new draft revision through a remaining rejected sibling version.
- Failed revision attempts do not leave extra version records.
- Existing successful approval, rejection, revision, and retirement paths remain covered.

## Atomicity interpretation

The checks exercise the database RPCs and inspect both lifecycle rows and corresponding event history after expected failures. A rejected operation must not partially mutate the version state or create a misleading lifecycle event.

## Scope and limits

- Synthetic records and roles in disposable PostgreSQL 17 CI only.
- No production migration or permission changes are introduced by this test-only stage.
- No hosted Supabase migration, deployment, respondent-response table, collection endpoint, real-data fieldwork, cross-VDC aggregation, or publication activation.
- Passing this matrix covers the listed lifecycle paths; it is not a complete production security certification.

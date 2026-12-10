# Research Indicator UI Error-Path Acceptance Matrix v0.1

## Purpose

Verify that the indicator catalogue interface reports backend failures honestly and does not present a failed database write as a successful saved record.

## Automated browser acceptance checks

The Playwright test runs the Research module in a browser against a deterministic synthetic Supabase client and verifies:

- The UI invokes the expected indicator RPCs with the current VDC and record identifiers.
- Successful create, edit, source binding, validation, submission and independent approval paths display their expected receipts.
- Blocking metadata findings prevent submission from being called.
- A simulated database permission-denied response to indicator draft creation displays an error receipt.
- A denied create operation does not fabricate a local definition or show a success receipt.
- Browser page errors remain absent throughout the workflow.

## Test boundary

The synthetic Supabase client is a UI contract test double. It verifies browser behaviour and RPC invocation shape, not live Supabase authentication, PostgREST transport, production data, or database authorization. Those controls are tested separately by the PostgreSQL runtime suite.

## Scope and limits

- Synthetic browser data only.
- No production code, schema, or permission changes are introduced by this test stage.
- No hosted Supabase changes, deployment, respondent-response tables, collection endpoints, real-data fieldwork, cross-VDC aggregation, or publication activation.

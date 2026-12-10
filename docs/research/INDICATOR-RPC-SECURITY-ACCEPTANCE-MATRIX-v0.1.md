# Research Indicator RPC Security Acceptance Matrix v0.1

## Purpose

Verify that client-callable indicator lifecycle functions use hardened database execution settings and that internal helper/trigger functions are not exposed as API operations.

## Automated acceptance checks

The disposable PostgreSQL 17 runtime test verifies:

- All nine expected lifecycle RPCs exist.
- Each lifecycle RPC is SECURITY DEFINER and pins an empty search_path.
- Anonymous/API unauthenticated roles cannot execute lifecycle RPCs.
- Authenticated users can invoke the lifecycle RPC entry points, while the functions themselves enforce VDC-scoped permissions.
- Internal digest/evaluator helpers and trigger functions are not directly executable by anon or authenticated roles.
- Existing tests continue to verify the RPC-level permission boundaries, VDC isolation, immutable evidence, and lifecycle transition rules.

## Security interpretation

SECURITY DEFINER is limited to the reviewed lifecycle entry points. An empty search_path reduces object-shadowing risk, and explicit role grants prevent internal helper routines from becoming unintended API endpoints. This is an additional database-level check, not a replacement for code review of every function body.

## Scope and limits

- Synthetic users and records in disposable PostgreSQL 17 CI only.
- This stage adds tests and documentation; no production function or permission changes are made.
- No hosted Supabase migration or deployment.
- No respondent-response tables, collection endpoints, real-data fieldwork, cross-VDC aggregation, or publication activation.
- Passing this matrix does not certify secrets handling, infrastructure configuration, backup recovery, or every other module.

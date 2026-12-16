# Account suspension appeal and status channel — design contract

Status: design only; no migration, RPC, Edge Function or authority grant is implemented.
Date: 2026-12-16
PR: #186

## Purpose

Provide a narrow route for a person whose platform account is suspended or deactivated to:
- learn that ordinary access is unavailable;
- submit an appeal or request a review;
- receive a case reference and basic case-progress status;
- provide additional evidence through a controlled channel.

This channel must not restore ordinary application, VDC, finance, research, member, document or Storage access.

## Security boundary

1. Ordinary PostgREST and Storage access remains denied for suspended/deactivated accounts, including requests made with a previously issued JWT.
2. Appeal intake is a separate, narrowly scoped service endpoint. It does not proxy arbitrary SQL, table reads, uploads or RPC calls.
3. A caller must prove control of the relevant account/contact using a one-time challenge. A raw user UUID or email address alone is not proof of identity.
4. The endpoint returns only a case reference, submission time, appeal category, current appeal status and the next permitted action. It never returns VDC records, internal security notes, evidence held by another person, reviewer identity, or unrelated account history.
5. Evidence uploads, if later approved, use a separate quarantine path with strict type/size limits, malware scanning, short-lived access and no public object URL.
6. Rate limiting, abuse controls, replay protection, audit events, retention and deletion schedules are mandatory.
7. All service-role access remains server-side; no service-role key or administrative credential is delivered to the client.

## Suggested case lifecycle

`received` → `identity_check_pending` → `under_review` → `additional_information_requested` → `decision_recorded` → `closed`

A case may be reopened only through a documented, audited rule. A submitted appeal does not automatically lift a security hold or reactivate an account.

## Authority separation

- Platform Security Authority handles platform-wide security holds and account-level appeals.
- VDC officers may supply VDC-specific facts through a separately permissioned evidence request; they cannot lift a platform-wide hold.
- Software business ownership does not itself grant access to VDC-owned data or authority to decide an appeal.
- Permanent deactivation and restoration require a separately approved authority model, reason codes, dual-control/review rules and audit history.

## Minimum data model proposal

A dedicated appeal case should store only:
- opaque case UUID/reference;
- account subject UUID (not exposed in public response);
- verified contact challenge metadata;
- appeal category and claimant narrative;
- case status and timestamps;
- evidence object references, if approved;
- assigned reviewer identity and internal notes in restricted columns/tables;
- decision outcome and claimant-facing explanation;
- append-only audit events.

Claimant-facing text must be stored separately from internal reviewer/security notes. RLS alone cannot hide sensitive columns from a row; use separate tables or an allowlisted RPC.

## Acceptance tests required before implementation

- unauthenticated caller cannot enumerate account existence or status;
- one-time challenge is single-use, short-lived, rate-limited and bound to the intended account/contact;
- one account cannot read or mutate another account's case;
- suspended/deactivated caller cannot access ordinary VDC/finance/research/Storage resources;
- claimant can only read the allowlisted status fields;
- internal notes, reviewer identity, evidence metadata and unrelated personal history are not returned;
- appeal submission does not alter account status, role, membership, session, JWT or Storage permissions;
- security hold remains until a separately authorised decision workflow changes it;
- service-role credentials never reach the client;
- all access and decisions are audited.

## Current decision gate

This is a proposal only. Do not implement until the platform-level account authority model is explicitly approved. No live user data or account status is affected.

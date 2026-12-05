# Record lifecycle, correction history and audit review

Review date: 2026-12-05

## Current implementation findings

- The public `TBRecords` API exposes create, read, list, draft-update, audit-list, backup-export and backup-restore operations.
- There is no public delete, archive, void, submit, approve or correction operation. The interface also exposes no delete action.
- Draft records can be edited through `updateDraft`; the update is rechecked inside the write transaction and creates a `record_updated` audit event listing changed field names.
- Records whose internal status is not `draft` cannot be edited through `updateDraft`. The current preview does not yet provide a complete submission/approval lifecycle, so this is only a draft-edit guard, not a full governance workflow.
- Create and update events are written in the same IndexedDB transaction as their corresponding record change.

## Decision for this preview

Keep destructive deletion unavailable. Do not add a generic delete or cascade-delete function. Accidental records should remain visible until a properly authorised lifecycle is designed. This avoids silently breaking links from minutes, resolutions, actions, projects, assets and other registers.

Do not add a correction workflow prematurely. A future correction process should preserve the original record and create a separately referenced correction entry containing the original record ID/reference, reason, proposed corrected information, date and responsible actor. Where formal records have been submitted or approved, the correction should require the appropriate independent review. The original must remain readable and must never be silently overwritten. This workflow is a design requirement, not implemented functionality.

## Audit event restore validation

The database restore boundary now checks that imported audit events have a supported action (`record_created` or `record_updated`), a valid register name, record ID, parseable occurrence timestamp and `localOnly: true`. Update events must contain a string-only changed-fields list; optional references must be strings. The browser integration harness includes a malformed-event rejection test.

These checks protect against malformed backup contents; they do not establish who performed an action or prove that the event is genuine. Someone with access to the browser profile or developer tools can still modify or replace local IndexedDB data and its audit events. There is no authenticated actor identity, cryptographic event chain, server-side append-only log or tamper-proof audit facility.

## Release limitations

- No real VDC or personal data should be entered in this preview.
- Browser integration tests, including the new audit test and corrected transaction-rollback fixture, remain unexecuted in the current environment.
- No deletion, archival, submission, approval or correction workflow is available.
- Do not describe the local event list as a legally reliable or tamper-proof audit trail.
- Preserve the complete VDC Management System and its research work separately; do not merge this interim branch without explicit approval.

## Next safe design stage

Before enabling record lifecycle actions, design role-enforced submission, review, correction, archival and retention rules. Enforce them in a trusted backend with authenticated identities and server-side permissions; browser-only checks are insufficient for multi-user governance records.
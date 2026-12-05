# Statistics review UI ↔ RPC contract

**Status:** Draft integration contract only. No frontend Supabase calls are enabled by this document.

## 1. Read model

The Calculation Review screen must use these RPCs rather than reading review tables directly:

- `research_list_aggregate_snapshots(p_vdc_id, p_study_id, p_status, p_limit, p_offset)`
- `research_list_snapshot_events(p_vdc_id, p_snapshot_id)`

The snapshot list returns the study title, instrument version, reporting period, denominator, minimum-cell floor, aggregate result payload, creator, disclosure-review actor, approval/publication actors, timestamps, status and page total. The event list returns lifecycle event type, reason, actor and timestamp.

The server enforces VDC scope and visibility. A user with only `view_research_aggregates` sees approved/published snapshots only. Research managers, verifiers, approvers, publishers and research auditors may see the workflow records allowed by their explicit VDC permission. Aggregate-only viewers cannot read internal review events.

Use page sizes from 1 to 100 and a non-negative offset. The client must not request an unrestricted data dump.

## 2. Workflow commands

| UI action | RPC | Required permission | Preconditions |
|---|---|---|---|
| Calculate draft | `research_calculate_aggregate_snapshot` | `manage_research` | Study and questionnaire version selected; period valid |
| Complete disclosure review | `research_review_snapshot_disclosure` | `verify_research` | Snapshot is draft/returned, not created by reviewer, server validation has no disclosure issue |
| Return for correction | `research_return_aggregate_snapshot` | `verify_research` | Non-empty reason; reviewer is not creator |
| Approve finding | `research_approve_aggregate_snapshot` | `approve_research_findings` | Disclosure reviewed; approver differs from creator and disclosure reviewer |
| Publish report | `research_publish_aggregate_snapshot` | `publish_research_statistics` | Approved and disclosure reviewed; publisher differs from creator, reviewer and approver |

The disclosure-review action sets the separate `disclosure_reviewed` flag; it does not change the snapshot status to approved. Approval does not publish. Publication remains a separate decision.

## 3. UI state rules

- Display status and disclosure-review state as separate fields.
- Draft/returned snapshots may be disclosure-reviewed or returned by an independent verifier.
- Approval controls appear only when the actor has `approve_research_findings` and is not the creator or disclosure reviewer.
- Publication controls appear only when the actor has `publish_research_statistics`, the snapshot is approved, and the actor is distinct from the creator, reviewer and approver.
- The UI may hide unavailable actions for usability, but database RPC checks remain authoritative.
- After any successful action, refresh the snapshot row and event history from the server. Never optimistically mark an item approved or published before the RPC succeeds.
- If the server rejects an action because the state changed, reload the row and explain that another authorised officer updated it.

## 4. Error handling

Map known server errors to concise messages without exposing SQL or respondent data:

- `AGGREGATE_SNAPSHOT_READ_NOT_AUTHORISED`: user lacks aggregate workflow visibility.
- `SNAPSHOT_EVENT_READ_NOT_AUTHORISED`: event history is restricted.
- `DISCLOSURE_REVIEW_NOT_AUTHORISED`: verifier permission, independence or state precondition failed.
- `AGGREGATE_APPROVAL_NOT_AUTHORISED`: approval permission, independence or review precondition failed.
- `AGGREGATE_PUBLICATION_NOT_AUTHORISED`: publication permission, independence or approval precondition failed.
- `AGGREGATE_DISCLOSURE_VALIDATION_FAILED`: return to disclosure review; do not offer an override.
- `AGGREGATE_SNAPSHOT_STATUS_FILTER_INVALID` / `AGGREGATE_SNAPSHOT_PAGE_INVALID`: correct the client filter/page request.

## 5. Data and privacy boundary

The UI displays aggregate data only. It must never request raw interviews, respondent identity, sensitive-response payloads, free text or exact household locations for this screen. Preserve methodology, denominator, collection period, instrument version, calculation version, source revision watermark and source fingerprint as provenance. Suppression and disclosure validation remain server-side.

## 6. Integration release gates

Before enabling this screen against a Supabase project:

1. Prepare a reviewed migration from the SQL drafts; do not execute documentation drafts directly on Main or Preview.
2. Apply only to a disposable Supabase branch and test the real `has_vdc_permission` implementation with distinct VDC users and roles.
3. Verify function ownership, SECURITY DEFINER behaviour, Data API exposure, grants, RLS and all error paths.
4. Verify the actor separation rules end-to-end for creator, verifier, approver and publisher.
5. Verify a user with only aggregate-view permission cannot see drafts or internal event history.
6. Obtain explicit approval before any deployment to a live VDC environment.

Until those gates pass, the preview controls stay disabled and the screen remains non-collecting and non-persistent.

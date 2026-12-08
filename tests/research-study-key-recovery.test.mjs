import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const sql = await readFile(
  new URL("../docs/sql-drafts/research-study-key-envelope-registry-draft.sql", import.meta.url),
  "utf8"
);

test("server stores only a recovery envelope and never the recovery code", () => {
  assert.match(sql, /recovery_envelope jsonb not null/);
  assert.match(sql, /AES-KW-256-RECOVERY-CODE-V1/);
  assert.match(sql, /STUDY_KEY_RECOVERY_ENVELOPE_INVALID/);
  assert.doesNotMatch(sql, /recovery_code\s+text|recovery_secret\s+bytea/i);
});

test("recovery requires a reasoned request and a different authorised approver", () => {
  assert.match(sql, /create table public\.research_study_key_recovery_requests/i);
  assert.match(sql, /request_reason text not null/);
  assert.match(sql, /research_request_study_key_recovery/);
  assert.match(sql, /research_approve_study_key_recovery/);
  assert.match(sql, /STUDY_KEY_RECOVERY_SELF_APPROVAL_FORBIDDEN/);
  assert.match(sql, /v_actor=v_request\.requested_by/);
  assert.match(sql, /has_vdc_permission\('manage_research',v_request\.vdc_id\)/);
  assert.match(sql, /recovery_requested/);
  assert.match(sql, /recovery_approved/);
});

test("recovery envelope retrieval is requester-only, approved, current and single-use", () => {
  assert.match(sql, /p_request_id uuid/);
  assert.match(sql, /v_request\.status<>'approved'/);
  assert.match(sql, /v_request\.requested_by<>v_actor/);
  assert.match(sql, /v_request\.approved_by=v_actor/);
  assert.match(sql, /v_request\.expires_at<=now\(\)/);
  assert.match(sql, /v_request\.retrieved_at is not null/);
  assert.match(sql, /set retrieved_at=now\(\)/);
  assert.match(sql, /STUDY_KEY_RECOVERY_APPROVAL_REQUIRED_OR_ALREADY_USED/);
  assert.match(sql, /has_vdc_permission\('manage_research',p_vdc_id\)/);
});

test("replacement-device envelopes require active membership, device and assignment", () => {
  assert.match(sql, /research_add_study_key_envelope/);
  assert.match(sql, /ua\.account_status='active'/);
  assert.match(sql, /m\.status='approved'/);
  assert.match(sql, /d\.status='active'/);
  assert.match(sql, /a\.assigned_to=d\.user_id and a\.status='active'/);
  assert.match(sql, /d\.public_key_fingerprint=p_envelope->>'recipientKeyFingerprint'/);
});

test("revoked keys cannot be recovered or receive replacement-device envelopes", () => {
  assert.match(sql, /k\.status in \('active','retired'\)/);
  assert.match(sql, /RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND/);
});

test("recovery envelope rows are append-only and direct client table access is revoked", () => {
  assert.match(sql, /new\.recovery_envelope is distinct from old\.recovery_envelope/);
  assert.match(sql, /alter table public\.research_study_key_versions enable row level security/i);
  assert.match(sql, /revoke all on public\.research_study_key_versions from public,anon,authenticated/i);
  assert.match(sql, /alter table public\.research_study_key_recovery_requests enable row level security/i);
  assert.match(sql, /revoke all on public\.research_study_key_recovery_requests from public,anon,authenticated/i);
});

import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const sql = await readFile(
  new URL("../docs/sql-drafts/research-study-key-envelope-registry-draft.sql", import.meta.url),
  "utf8"
);

test("study key registry stores only wrapped envelopes, never raw study key bytes", () => {
  assert.match(sql, /create table public\.research_study_key_envelopes/i);
  assert.match(sql, /wrappedStudyKey/i);
  assert.match(sql, /ECDH-P256-HKDF-SHA256-AES-KW-256/);
  assert.match(sql, /AES-GCM-256/);
  assert.doesNotMatch(sql, /raw_study_key|study_key_bytes|plaintext_key/i);
});

test("key retrieval is restricted to the caller's active assigned device and study", () => {
  assert.match(sql, /d\.user_id=v_actor and d\.status='active'/);
  assert.match(sql, /public\.has_vdc_permission\('collect_research',p_vdc_id\)/);
  assert.match(sql, /a\.assigned_to=v_actor and a\.status='active'/);
  assert.match(sql, /k\.status in \('active','retired'\)/);
  assert.match(sql, /for share of s,a/);
  assert.match(sql, /e\.recipient_key_fingerprint=v_device_fingerprint/);
  assert.match(sql, /e\.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text/);
});

test("key registration checks recipient fingerprint and exact envelope fields", () => {
  assert.match(sql, /jsonb_object_keys\(v_item\)\)<>10/);
  assert.match(sql, /d\.public_key_fingerprint=v_item->>'recipientKeyFingerprint'/);
  assert.match(sql, /d\.status='active'/);
  assert.match(sql, /STUDY_KEY_RECIPIENT_DEVICE_NOT_ACTIVE_OR_ASSIGNED/);
  assert.match(sql, /ua\.account_status='active'/);
  assert.match(sql, /m\.status='approved'/);
  assert.match(sql, /a\.assigned_to=d\.user_id and a\.status='active'/);
});

test("key rotation is sequential, retires prior distribution, and revocation is audited", () => {
  assert.match(sql, /STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE/);
  assert.match(sql, /status='retired',retired_at=now\(\)/);
  assert.match(sql, /research_revoke_study_key_version/);
  assert.match(sql, /key_version_revoked/);
});

test("key envelopes and access history are append-only and client table access is revoked", () => {
  assert.match(sql, /research_study_key_envelopes_immutable/);
  assert.match(sql, /research_study_key_events_immutable/);
  assert.match(sql, /revoke all on public\.research_study_key_envelopes from public,anon,authenticated/i);
  assert.match(sql, /revoke all on public\.research_study_key_events from public,anon,authenticated/i);
});

import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const sql = await readFile(
  new URL("../docs/sql-drafts/research-study-key-envelope-registry-draft.sql", import.meta.url),
  "utf8",
);
const wrapping = await readFile(
  new URL("../research-client/key-wrapping.mjs", import.meta.url),
  "utf8",
);

test("study key registry stores envelopes and never accepts plaintext data keys", () => {
  assert.match(sql, /create table public\.research_study_key_versions/);
  assert.match(sql, /create table public\.research_study_key_envelopes/);
  assert.match(sql, /recovery_envelope jsonb not null/);
  assert.match(sql, /AES-KW-256-RECOVERY-CODE-V1/);
  assert.match(sql, /STUDY_KEY_RECOVERY_ENVELOPE_INVALID/);
  assert.match(sql, /research_get_study_key_recovery_envelope/);
  assert.match(sql, /recovery_envelope_retrieved/);
  assert.match(sql, /wrappedStudyKey/);
  assert.match(sql, /ephemeralPublicKeyJwk/);
  assert.match(sql, /or v_item->'ephemeralPublicKeyJwk' \? 'd'/);
  assert.match(sql, /STUDY_KEY_ENVELOPE_FIELDS_INVALID/);
  assert.match(sql, /STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID/);
  assert.match(sql, /wrapping_algorithm,data_key_algorithm,[\s\S]*?recovery_envelope,created_by/);
  assert.match(sql, /d\.key_algorithm='ECDH-P256'/);
  assert.match(sql, /d\.public_key_jwk->>'crv'='P-256'/);
  assert.match(wrapping, /crypto\.subtle\.wrapKey\("raw", extractableStudyKey, wrappingKey, "AES-KW"\)/);
  assert.match(wrapping, /torro-bah-research-study-key-wrap-v1/);
  assert.match(wrapping, /context\.deviceRegistrationId/);
});

test("key version creation is monotonic and permits only one active version", () => {
  assert.match(sql, /research_study_key_versions_one_active_idx/);
  assert.match(sql, /v_latest_version\+1/);
  assert.match(sql, /status='retired',retired_at=now\(\)/);
  assert.match(sql, /key_version_retired/);
  assert.match(sql, /replaced_by_key_version/);
});

test("envelopes are issued only to active assigned devices with matching key fingerprints", () => {
  assert.match(sql, /ua\.account_status='active'/);
  assert.match(sql, /m\.status='approved'/);
  assert.match(sql, /d\.status='active'/);
  assert.match(sql, /d\.public_key_fingerprint=v_item->>'recipientKeyFingerprint'/);
  assert.match(sql, /a\.assigned_to=d\.user_id and a\.status='active'/);
});

test("only an assigned device can retrieve its active or retired, non-revoked envelope", () => {
  assert.match(sql, /has_vdc_permission\('collect_research',p_vdc_id\)/);
  assert.match(sql, /d\.user_id=v_actor and d\.status='active'/);
  assert.match(sql, /k\.status in \('active','retired'\)/);
  assert.match(sql, /a\.assigned_to=v_actor and a\.status='active'/);
  assert.match(sql, /device_registration_id=p_device_registration_id/);
});

test("revocation is audited and permanently blocks future envelope retrieval", () => {
  assert.match(sql, /research_revoke_study_key_version/);
  assert.match(sql, /status='revoked',revoked_at=now\(\),revoked_by=v_actor/);
  assert.match(sql, /REVOKED_STUDY_KEY_VERSION_IS_TERMINAL/);
  assert.match(sql, /key_version_revoked/);
});

test("key envelopes and event history are append-only with private table access", () => {
  for (const table of [
    "research_study_key_versions",
    "research_study_key_envelopes",
    "research_study_key_events",
  ]) {
    assert.match(sql, new RegExp(`alter table public\\.${table} enable row level security`));
    assert.match(sql, new RegExp(`revoke all on public\\.${table} from public,anon,authenticated`));
  }
  assert.match(sql, /research_study_key_envelopes_immutable/);
  assert.match(sql, /research_study_key_events_immutable/);
  assert.match(sql, /research_study_key_versions_lifecycle_guard/);
  assert.match(sql, /STUDY_KEY_VERSION_METADATA_IMMUTABLE/);
  assert.match(sql, /new\.recovery_envelope is distinct from old\.recovery_envelope/);
});

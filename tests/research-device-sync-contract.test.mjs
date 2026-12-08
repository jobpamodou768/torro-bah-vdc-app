import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const sql = await readFile(
  new URL("../docs/sql-drafts/research-device-bound-sync-draft.sql", import.meta.url),
  "utf8",
);
const edge = await readFile(
  new URL("../supabase/functions/research-device-sync/index.ts", import.meta.url),
  "utf8",
);
const storageGuard = await readFile(
  new URL("../docs/sql-drafts/research-response-storage-classification-guard-patch.sql", import.meta.url),
  "utf8",
);

test("sync challenges bind tenant, actor, device, interview, assignment and exact batch", () => {
  for (const field of [
    "vdc_id uuid not null",
    "actor_user_id uuid not null",
    "device_registration_id uuid not null",
    "device_proof_fingerprint text not null",
    "interview_id uuid not null",
    "assignment_id uuid not null",
    "questionnaire_version_id uuid not null",
    "expected_revision integer not null",
    "client_batch_id uuid not null",
    "payload_sha256 bytea not null",
    "nonce_sha256 bytea not null",
    "expires_at timestamptz not null",
    "consumed_at timestamptz",
  ]) assert.ok(sql.includes(field), `missing challenge binding: ${field}`);
  assert.match(sql, /extensions\.gen_random_bytes\(32\)/);
  assert.match(sql, /extensions\.digest\(v_nonce,'sha256'\)/);
  assert.match(sql, /extensions\.digest\(p_canonical_payload,'sha256'\)/);
});

test("service RPCs re-check current VDC membership and collect permission", () => {
  for (const fragment of [
    "ua.account_status='active'",
    "m.user_id=ua.id",
    "m.vdc_id=p_vdc_id",
    "m.status='approved'",
    "mra.is_active",
    "r.is_active",
    "p.permission_code='collect_research'",
    "for share of ua,m,mra,r,rp,p",
    "for share of a,st",
    "v_device.status<>'active'",
    "a.status='active'",
    "st.status='active'",
    "v_interview.revision_number<>v_challenge.expected_revision",
  ]) assert.ok(sql.includes(fragment), `missing authorization condition: ${fragment}`);
});

test("challenge and acceptance lock the security context through commit", () => {
  assert.match(sql, /from public\.research_device_sync_challenges c[\s\S]*?for update/);
  assert.match(sql, /from public\.research_device_registrations d[\s\S]*?for update/);
  assert.match(sql, /from public\.research_interviews i[\s\S]*?for update/);
  assert.match(sql, /for share of ua,m,mra,r,rp,p/);
  assert.match(sql, /for share of a,st/);
  assert.match(sql, /insert into public\.research_responses[\s\S]*?update public\.research_interviews[\s\S]*?insert into public\.research_response_batches[\s\S]*?set consumed_at=now\(\)/);
});

test("only service_role can issue and accept sync challenges", () => {
  assert.match(sql, /if coalesce\(auth\.role\(\),''\)<>'service_role'/);
  assert.match(sql, /grant execute on function public\.research_issue_device_sync_challenge[\s\S]*?to service_role;/);
  assert.match(sql, /grant execute on function public\.research_accept_device_sync_batch[\s\S]*?to service_role;/);
  assert.match(sql, /revoke all on function public\.research_issue_device_sync_challenge[\s\S]*?from public,anon,authenticated;/);
  assert.match(sql, /revoke all on function public\.research_accept_device_sync_batch[\s\S]*?from public,anon,authenticated;/);
});

test("legacy unbound authenticated response writes are revoked", () => {
  assert.match(sql, /revoke insert,update,delete,truncate on table[\s\S]*?public\.research_device_sync_challenges[\s\S]*?from public,anon,authenticated;/);
  assert.match(sql, /revoke execute on function public\.research_save_response_batch\(uuid,integer,uuid,jsonb\)\s+from public,anon,authenticated;/);
  assert.match(sql, /revoke execute on function public\.research_save_encrypted_response\(uuid,integer,uuid,uuid,text,text,boolean,text,text\)\s+from public,anon,authenticated;/);
  assert.match(sql, /revoke execute on function public\.research_save_sensitive_response\(uuid,uuid,text,text,text,text,boolean\)\s+from public,anon,authenticated;/);
});

test("response batches reject undeclared actor, tenant and workflow fields", () => {
  assert.match(sql, /jsonb_object_keys\(v_item\)[\s\S]*?UNEXPECTED_RESPONSE_FIELDS/);
  assert.match(sql, /INVALID_RESPONSE_FIELD_TYPE/);
});

test("sync routes aggregate-safe answers and ciphertext-only protected or sensitive answers", () => {
  assert.match(sql, /v_storage_classification='aggregate_safe'/);
  assert.match(sql, /v_storage_classification in \('protected_encrypted','sensitive_encrypted'\)/);
  assert.match(sql, /public\.research_validate_response_value\(/);
  assert.match(sql, /insert into public\.research_sensitive_responses/);
  assert.match(sql, /ACTIVE_DEVICE_STUDY_KEY_ENVELOPE_REQUIRED/);
  assert.match(sql, /SPECIFIC_SENSITIVE_DATA_CONSENT_REQUIRED/);
  assert.match(sql, /update public\.research_interviews[\s\S]*?revision_number=revision_number\+1/);
  assert.match(sql, /update public\.research_device_sync_challenges[\s\S]*?set consumed_at=now\(\)/);
  assert.match(sql, /insert into public\.research_response_batches[\s\S]*?payload_sha256/);
});

test("encrypted sync rejects plaintext answer values and enforces authenticated ciphertext framing", () => {
  assert.match(sql, /v_item \? 'answer_value'/);
  assert.match(sql, /substring\(v_ciphertext from 1 for 2\)<>decode\('5231','hex'\)/);
  assert.match(sql, /octet_length\(v_ciphertext\)>2097152/);
  assert.match(sql, /k\.status in \('active','retired'\)/);
  assert.match(sql, /e\.recipient_key_fingerprint=v_device\.public_key_fingerprint/);
});

test("new sync digest is separate from the historical MD5 compatibility fingerprint", () => {
  assert.ok(sql.includes("v_fingerprint:=md5(convert_from(p_canonical_payload,'UTF8'))"));
  assert.match(sql, /payload_sha256=p_payload_sha256/);
  assert.match(sql, /payload_sha256 bytea/);
  assert.ok(sql.includes("Preserve the existing 32-character MD5 compatibility fingerprint"));
});

test("device sync ledger enforces device and protocol binding", () => {
  assert.match(sql, /research_response_batches_device_registration_fk[\s\S]*?references public\.research_device_registrations/);
  assert.match(sql, /research_response_batches_device_protocol_check[\s\S]*?protocol_version='research-device-sync-v1'/);
});

test("informed consent is rechecked before challenge issue and atomic acceptance", () => {
  assert.equal((sql.match(/INFORMED_CONSENT_REQUIRED/g) || []).length, 2);
  assert.match(sql, /v_interview\.consent_given is not true/);
  assert.match(sql, /v_interview\.consent_at is null/);
  assert.match(sql, /v_interview\.consent_method/);
});

test("device sync successes and idempotent retries enter the append-only audit ledger", () => {
  assert.match(sql, /sync_challenge_issued/);
  assert.match(sql, /sync_batch_accepted/);
  assert.match(sql, /sync_batch_retry/);
  assert.match(sql, /insert into public\.research_device_events/);
});

test("exact committed retry returns the original result without a second write", () => {
  assert.match(sql, /if v_interview\.revision_number<>p_expected_revision then[\s\S]*?true,b\.saved_count[\s\S]*?b\.payload_sha256=p_payload_sha256/);
  assert.match(sql, /b\.device_registration_id=v_device\.id/);
  assert.match(sql, /b\.protocol_version='research-device-sync-v1'/);
});

test("Edge gateway authenticates JWT and validates canonical payload and P-256 signature", () => {
  assert.match(edge, /supabase\.auth\.getUser\(match\[1\]\)/);
  assert.match(edge, /canonicalizeJcs\(value\)/);
  assert.match(edge, /crypto\.subtle\.digest\("SHA-256"/);
  assert.match(edge, /crypto\.subtle\.verify\([\s\S]*?ECDSA[\s\S]*?P-256|crypto\.subtle\.verify\([\s\S]*?ECDSA[\s\S]*?SHA-256/);
  assert.match(edge, /buildDeviceSyncSigningMessage\(input\)/);
  assert.match(edge, /RESEARCH_DEVICE_SYNC_PROTOCOL/);
  assert.match(edge, /research_issue_device_sync_challenge/);
  assert.match(edge, /research_accept_device_sync_batch/);
  assert.match(edge, /RESEARCH_SYNC_ENVIRONMENT/);
  assert.match(edge, /RESEARCH_SYNC_ALLOWED_ORIGIN/);
  assert.match(edge, /MAX_REQUEST_BYTES/);
  assert.match(edge, /body\.responses\.length === 0/);
  assert.match(sql, /SYNC_RESPONSES_MUST_BE_ARRAY/);
  assert.match(sql, /SYNC_RESPONSES_MUST_BE_NONEMPTY_ARRAY/);
  assert.match(sql, /SYNC_RESPONSE_COUNT_EXCEEDED/);
  assert.match(sql, /jsonb_array_length\(v_payload\)>500/);
  assert.match(sql, /UNEXPECTED_RESPONSE_FIELDS/);
  assert.match(sql, /INVALID_RESPONSE_FIELD_TYPE/);
});

test("sync challenge abuse is bounded and failures are auditable", () => {
  assert.match(sql, /failed_attempt_count integer not null default 0/);
  assert.match(sql, /SYNC_CHALLENGE_RATE_LIMITED/);
  assert.match(sql, /v_recent_count>=10/);
  assert.match(sql, /failed_attempt_count\+1>=5/);
  assert.match(sql, /research_record_device_sync_failure/);
  assert.match(edge, /recordSyncFailure\(supabase, actor, challengeId, "invalid_signature"\)/);
  assert.match(edge, /"challenge_replay"/);
  assert.match(edge, /"database_rejected"/);
});

test("Edge gateway never trusts actor identity from request JSON", () => {
  assert.match(edge, /const actor = await verifiedActor\(req, supabase\)/);
  assert.match(edge, /p_actor_user_id: actor/);
  assert.doesNotMatch(edge, /p_actor_user_id:\s*body\./);
});

test("unanswered encrypted questions store status only, never plaintext answer values", () => {
  assert.match(storageGuard, /new\.answer_status<>'answered' and new\.answer_value is null/);
  assert.match(sql, /insert into public\.research_responses[\s\S]*?v_question_id,null,v_answer_status/);
  assert.match(sql, /delete from public\.research_sensitive_responses[\s\S]*?captured_by=p_actor_user_id/);
});

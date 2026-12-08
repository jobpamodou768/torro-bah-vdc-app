import test from "node:test";
import assert from "node:assert/strict";

const apiUrl = process.env.SUPABASE_URL;
const anonKey = process.env.SUPABASE_ANON_KEY;
assert.ok(apiUrl && anonKey, "Local Supabase URL and anon key are required");

const password = "LocalResearchTest!2026";
const email = `research-sync-hardening-${Date.now()}@example.test`;
const headers = (token = anonKey) => ({
  apikey: anonKey,
  Authorization: `Bearer ${token}`,
  "Content-Type": "application/json",
  Prefer: "return=representation"
});

async function createAuthenticatedFixture() {
  const response = await fetch(`${apiUrl}/auth/v1/signup`, {
    method: "POST",
    headers: headers(),
    body: JSON.stringify({
      email,
      password,
      data: { test_fixture: true, purpose: "device_sync_hardening" }
    })
  });
  const body = await response.json();
  assert.equal(response.ok, true, `Local Auth signup failed: ${response.status}`);
  assert.ok(body.access_token, "Local Auth must issue a JWT for the fixture user");
  return body.access_token;
}

async function postRest(path, token, body) {
  return fetch(`${apiUrl}/rest/v1/${path}`, {
    method: "POST",
    headers: headers(token),
    body: JSON.stringify(body)
  });
}

async function assertDenied(response, label) {
  const body = await response.text();
  assert.ok(
    response.status === 401 || response.status === 403,
    `${label} must be denied by PostgREST; received HTTP ${response.status}: ${body.slice(0, 400)}`
  );
}

test("real authenticated JWT cannot use unbound or service-only research write routes", async () => {
  const token = await createAuthenticatedFixture();

  const rpcCalls = [
    ["rpc/research_save_response_batch", {
      p_interview_id: "a0000000-0000-4000-8000-000000000001",
      p_expected_revision: 1,
      p_client_batch_id: "a0000000-0000-4000-8000-000000000002",
      p_responses: []
    }],
    ["rpc/research_save_encrypted_response", {
      p_interview_id: "a0000000-0000-4000-8000-000000000001",
      p_expected_revision: 1,
      p_client_batch_id: "a0000000-0000-4000-8000-000000000002",
      p_question_id: "a0000000-0000-4000-8000-000000000003",
      p_ciphertext_base64: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
      p_key_version: "synthetic-v1",
      p_sensitive_consent_confirmed: false,
      p_consent_purpose: null,
      p_consent_scope: null
    }],
    ["rpc/research_save_sensitive_response", {
      p_interview_id: "a0000000-0000-4000-8000-000000000001",
      p_question_id: "a0000000-0000-4000-8000-000000000003",
      p_ciphertext_base64: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
      p_key_version: "synthetic-v1",
      p_consent_purpose: "synthetic test",
      p_consent_scope: "synthetic test",
      p_consent_confirmed: false
    }],
    ["rpc/research_issue_device_sync_challenge", {
      p_actor_user_id: "a0000000-0000-4000-8000-000000000004",
      p_vdc_id: "a0000000-0000-4000-8000-000000000005",
      p_device_registration_id: "a0000000-0000-4000-8000-000000000006",
      p_interview_id: "a0000000-0000-4000-8000-000000000001",
      p_expected_revision: 1,
      p_client_batch_id: "a0000000-0000-4000-8000-000000000002",
      p_payload_sha256: "\\x" + "a".repeat(64)
    }],
    ["rpc/research_accept_device_sync_batch", {
      p_actor_user_id: "a0000000-0000-4000-8000-000000000004",
      p_challenge_id: "a0000000-0000-4000-8000-000000000007",
      p_nonce: "\\x" + "a".repeat(64),
      p_canonical_payload: "\\x" + "7b7d"
    }]
  ];

  for (const [path, body] of rpcCalls) {
    await assertDenied(await postRest(path, token, body), path);
  }

  const directWrites = [
    "research_interviews",
    "research_responses",
    "research_sensitive_responses",
    "research_response_batches",
    "research_device_sync_challenges"
  ];
  for (const table of directWrites) {
    await assertDenied(await postRest(table, token, {}), `INSERT into ${table}`);
  }
});

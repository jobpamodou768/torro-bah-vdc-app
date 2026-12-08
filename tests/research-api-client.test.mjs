import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createResearchApi, RESEARCH_RPC_METHODS, RESEARCH_RPC_NAMES } from "../research-client/research-api.mjs";

test("Research API exposes only the reviewed client-callable RPC surface", async () => {
  const calls = [];
  const client = { rpc: async (name, args) => { calls.push({ name, args }); return { data: "ok", error: null }; } };
  const api = createResearchApi(client);
  assert.equal(await api.listStudies({ p_vdc_id: "synthetic-vdc" }), "ok");
  assert.equal(calls[0].name, "research_list_studies");
  assert.deepEqual(calls[0].args, { p_vdc_id: "synthetic-vdc" });
  assert.ok(RESEARCH_RPC_METHODS.includes("calculateAggregateSnapshot"));
  assert.ok(!RESEARCH_RPC_METHODS.includes("createAggregateSnapshot"));
  assert.ok(!RESEARCH_RPC_METHODS.includes("updateAggregateSnapshot"));
  assert.ok(!RESEARCH_RPC_METHODS.includes("completeDeviceProof"));
  assert.ok(!RESEARCH_RPC_METHODS.includes("failDeviceProof"));
  assert.equal(api.invokeInternalHelper, undefined);
});

test("Research API rejects invalid client and argument shapes", async () => {
  assert.throws(() => createResearchApi(null), /SUPABASE_RPC_CLIENT_REQUIRED/);
  const api = createResearchApi({ rpc: async () => ({ data: null, error: null }) });
  await assert.rejects(api.listStudies(null), /RESEARCH_RPC_ARGUMENTS_MUST_BE_AN_OBJECT/);
  await assert.rejects(api.listStudies([]), /RESEARCH_RPC_ARGUMENTS_MUST_BE_AN_OBJECT/);
});

test("Research API propagates structured Supabase RPC errors", async () => {
  const api = createResearchApi({
    rpc: async () => ({ data: null, error: { code: "42501", message: "RESEARCH_PERMISSION_DENIED" } })
  });
  await assert.rejects(api.createStudy({}), error => {
    assert.equal(error.code, "42501");
    assert.match(error.message, /RESEARCH_PERMISSION_DENIED/);
    return true;
  });
});

test("every Research API method maps to a declared authenticated RPC and no private helper", async () => {
  const paths = [
    "../docs/sql-drafts/research-community-intelligence-rpc-draft.sql",
    "../docs/sql-drafts/research-device-bound-encrypted-response-rpc.sql",
    "../docs/sql-drafts/research-study-management-rpc-draft.sql",
    "../docs/sql-drafts/research-study-key-envelope-lifecycle.sql",
    "../docs/sql-drafts/research-community-intelligence-automatic-calculator.sql",
    "../docs/sql-drafts/research-study-management-rpc-draft.sql",
    "../docs/sql-drafts/research-questionnaire-authoring-rpc-draft.sql",
    "../docs/sql-drafts/research-statistics-review-rpc-draft.sql",
    "../docs/sql-drafts/research-external-statistics-lifecycle-rpc-draft.sql",
    "../docs/sql-drafts/research-external-statistics-comparison-rpc-draft.sql"
  ];
  const sources = await Promise.all(paths.map(path => readFile(new URL(path, import.meta.url), "utf8")));
  const source = sources.join("\n");
  const declared = new Set([...source.matchAll(/create(?:\s+or\s+replace)?\s+function\s+public\.([a-z0-9_]+)/gi)].map(match => match[1]));
  const granted = new Set([...source.matchAll(/grant\s+execute\s+on\s+function\s+public\.([a-z0-9_]+)\([^;]+\)\s+to\s+authenticated/gi)].map(match => match[1]));
  for (const rpcName of RESEARCH_RPC_NAMES) {
    assert.ok(declared.has(rpcName), "API references undeclared RPC: " + rpcName);
    assert.ok(granted.has(rpcName), "API references RPC not granted to authenticated: " + rpcName);
  }
});


test("encrypted response API uses the device-bound RPC and carries device registration context", async () => {
  const calls = [];
  const api = createResearchApi({ rpc: async (name, args) => {
    calls.push({ name, args });
    return { data: [], error: null };
  } });
  const args = {
    p_interview_id: "synthetic-interview",
    p_expected_revision: 0,
    p_client_batch_id: "synthetic-batch",
    p_question_id: "synthetic-question",
    p_ciphertext_base64: "synthetic-ciphertext",
    p_key_version: "1",
    p_device_registration_id: "synthetic-active-device"
  };
  await api.saveEncryptedResponse(args);
  assert.equal(calls[0].name, "research_save_encrypted_response_from_device");
  assert.equal(calls[0].args.p_device_registration_id, "synthetic-active-device");
  await api.saveSensitiveResponse({
    p_interview_id: "synthetic-interview",
    p_question_id: "synthetic-sensitive-question",
    p_ciphertext_base64: "synthetic-ciphertext",
    p_key_version: "1",
    p_consent_purpose: "synthetic-purpose",
    p_consent_scope: "synthetic-scope",
    p_consent_confirmed: true,
    p_device_registration_id: "synthetic-active-device"
  });
  assert.equal(calls[1].name, "research_save_sensitive_response_from_device");
  assert.equal(calls[1].args.p_device_registration_id, "synthetic-active-device");
  await api.createPrivateRespondent({ p_vdc_id: "synthetic-vdc", p_device_registration_id: "synthetic-active-device" });
  await api.readPrivateRespondent({ p_vdc_id: "synthetic-vdc", p_device_registration_id: "synthetic-active-device" });
  await api.readSensitiveResponse({ p_sensitive_response_id: "synthetic-response", p_device_registration_id: "synthetic-active-device" });
  assert.deepEqual(calls.slice(2).map(call => call.name), [
    "research_create_private_respondent_from_device",
    "research_read_private_respondent_from_device",
    "research_read_sensitive_response_from_device"
  ]);
  assert.ok(calls.slice(2).every(call => call.args.p_device_registration_id === "synthetic-active-device"));
});


test("study key lifecycle API exposes only the device-scoped envelope RPCs", async () => {
  const calls = [];
  const api = createResearchApi({ rpc: async (name, args) => {
    calls.push({ name, args });
    return { data: "synthetic-result", error: null };
  } });
  await api.createStudyKeyVersion({ p_vdc_id: "vdc", p_study_id: "study", p_key_version: 1, p_reason: "test" });
  await api.storeStudyKeyEnvelope({ p_vdc_id: "vdc", p_study_id: "study", p_key_version: 1, p_device_registration_id: "device" });
  await api.activateStudyKeyVersion({ p_vdc_id: "vdc", p_study_id: "study", p_key_version: 1, p_reason: "test" });
  await api.getStudyKeyEnvelope({ p_vdc_id: "vdc", p_study_id: "study", p_key_version: 1, p_device_registration_id: "device" });
  await api.revokeStudyKeyVersion({ p_vdc_id: "vdc", p_study_id: "study", p_key_version: 1, p_reason: "test" });
  assert.deepEqual(calls.map(call => call.name), [
    "research_create_study_key_version",
    "research_store_study_key_envelope",
    "research_activate_study_key_version",
    "research_get_study_key_envelope",
    "research_revoke_study_key_version"
  ]);
  assert.equal(calls[1].args.p_device_registration_id, "device");
  assert.equal(calls[3].args.p_device_registration_id, "device");
});


test("study key envelope retrieval maps PostgREST fields into the client unwrap contract", async () => {
  const api = createResearchApi({ rpc: async () => ({
    data: [{
      algorithm: "ECDH-P256-HKDF-SHA256-AES-KW-256",
      key_algorithm: "AES-GCM-256",
      vdc_id: "synthetic-vdc",
      study_id: "synthetic-study",
      key_version: 3,
      recipient_device_registration_id: "synthetic-device",
      recipient_key_fingerprint: "a".repeat(64),
      ephemeral_public_key_jwk: { kty: "EC", crv: "P-256" },
      hkdf_salt: "A".repeat(43),
      wrapped_study_key: "B".repeat(54)
    }],
    error: null
  }) });
  const [envelope] = await api.getStudyKeyEnvelope({
    p_vdc_id: "synthetic-vdc",
    p_study_id: "synthetic-study",
    p_key_version: 3,
    p_device_registration_id: "synthetic-device"
  });
  assert.equal(envelope.keyAlgorithm, "AES-GCM-256");
  assert.equal(envelope.vdcId, "synthetic-vdc");
  assert.equal(envelope.studyId, "synthetic-study");
  assert.equal(envelope.keyVersion, 3);
  assert.equal(envelope.recipientDeviceRegistrationId, "synthetic-device");
  assert.equal(envelope.recipientKeyFingerprint, "a".repeat(64));
  assert.equal(envelope.wrappedStudyKey, "B".repeat(54));
});


test("enumerator assignment API uses the audited assignment RPC", async () => {
  const calls = [];
  const api = createResearchApi({ rpc: async (name, args) => {
    calls.push({ name, args });
    return { data: "synthetic-assignment-id", error: null };
  } });
  await api.assignEnumerator({
    p_vdc_id: "vdc", p_study_id: "study", p_assigned_to: "member-user",
    p_starts_at: null, p_ends_at: null, p_assignment_scope: { area: "test" }
  });
  assert.equal(calls.length, 1);
  assert.equal(calls[0].name, "research_assign_enumerator");
  assert.equal(calls[0].args.p_assigned_to, "member-user");
  assert.deepEqual(calls[0].args.p_assignment_scope, { area: "test" });
});

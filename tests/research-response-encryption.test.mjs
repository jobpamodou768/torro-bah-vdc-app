import test from "node:test";
import assert from "node:assert/strict";
import { createResearchStudyKeyDistribution } from "../research-client/key-wrapping.mjs";
import { generateResearchDeviceKeyMaterial } from "../research-client/device-keys.mjs";
import { unwrapResearchStudyKey } from "../research-client/key-wrapping.mjs";
import { encryptResearchResponse, decryptResearchResponse, decryptResearchResponseFromRpcCiphertext, createResearchEncryptedResponseRpcArgs, createResearchEncryptedDeviceSyncResponse, createResearchUnansweredDeviceSyncResponse } from "../research-client/response-encryption.mjs";

const base = {
  vdcId: "a2020202-0202-4202-8202-a20202020202",
  studyId: "b3030303-0303-4303-8303-b30303030303",
  interviewId: "c4040404-0404-4404-8404-c40404040404",
  questionnaireVersionId: "d5050505-0505-4505-8505-d50505050505",
  questionId: "e6060606-0606-4606-8606-e60606060606",
  keyVersion: 1,
  storageClassification: "protected_encrypted"
};

async function makeDataKey() {
  const device = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    vdcId: base.vdcId, studyId: base.studyId, keyVersion: 1,
    recipients: [{ deviceRegistrationId: "device-1", publicKeyJwk: device.encryptionPublicKeyJwk }]
  });
  const dataKey = await unwrapResearchStudyKey(distribution.envelopes[0], device.encryptionPrivateKey, {
    vdcId: base.vdcId, studyId: base.studyId, keyVersion: 1,
    deviceRegistrationId: "device-1", deviceKeyFingerprint: device.encryptionKeyFingerprint
  });
  return dataKey;
}

test("AES-GCM response encryption round-trips JSON using non-extractable study keys", async () => {
  const key = await makeDataKey();
  const value = { waterSource: "borehole", collectionMinutes: 12, householdCount: 6 };
  const envelope = await encryptResearchResponse(value, key, base);
  assert.equal(key.extractable, false);
  assert.equal(envelope.algorithm, "AES-256-GCM");
  assert.notEqual(envelope.iv, undefined);
  assert.notEqual(envelope.ciphertext, JSON.stringify(value));
  assert.deepEqual(await decryptResearchResponse(envelope, key, base), value);
});

test("RPC ciphertext envelope round-trips and maps to the database's encrypted-response RPC", async () => {
  const key = await makeDataKey();
  const value = { waterSource: "borehole", collectionMinutes: 9 };
  const envelope = await encryptResearchResponse(value, key, base);
  assert.match(envelope.rpcCiphertextBase64, /^[A-Za-z0-9+/]+=*$/);
  assert.deepEqual(await decryptResearchResponseFromRpcCiphertext(envelope.rpcCiphertextBase64, key, base), value);
  const args = createResearchEncryptedResponseRpcArgs(envelope, {
    expectedRevision: 2, clientBatchId: "f7070707-0707-4707-8707-f70707070707"
  });
  assert.equal(args.p_interview_id, base.interviewId);
  assert.equal(args.p_expected_revision, 2);
  assert.equal(args.p_key_version, "1");
  assert.equal(args.p_sensitive_consent_confirmed, false);
  assert.equal(args.p_consent_purpose, null);
  assert.equal(args.p_ciphertext_base64, envelope.rpcCiphertextBase64);
});

test("AES-GCM AAD prevents ciphertext movement across questions, interviews and studies", async () => {
  const key = await makeDataKey();
  const envelope = await encryptResearchResponse("synthetic answer", key, base);
  await assert.rejects(decryptResearchResponse(envelope, key, { ...base, questionId: "other-question" }));
  await assert.rejects(decryptResearchResponse(envelope, key, { ...base, interviewId: "other-interview" }));
  await assert.rejects(decryptResearchResponse(envelope, key, { ...base, studyId: "other-study" }));
});

test("sensitive response encryption requires specific consent and binds purpose and scope", async () => {
  const key = await makeDataKey();
  const sensitive = {
    ...base, storageClassification: "sensitive_encrypted",
    consentConfirmed: true, consentPurpose: "approved accessibility study",
    consentScope: "restricted research team"
  };
  const envelope = await encryptResearchResponse({ accessNeed: "mobility" }, key, sensitive);
  assert.deepEqual(await decryptResearchResponse(envelope, key, sensitive), { accessNeed: "mobility" });
  await assert.rejects(
    encryptResearchResponse({ accessNeed: "mobility" }, key, {
      ...sensitive, consentConfirmed: false
    }),
    /SENSITIVE_RESPONSE_CONSENT_REQUIRED/
  );
  await assert.rejects(
    decryptResearchResponse(envelope, key, { ...sensitive, consentScope: "public" }),
    /RESEARCH_RESPONSE_ENVELOPE_CONTEXT_MISMATCH/
  );
});

test("aggregate-safe questions cannot be routed through encrypted protected-response helper", async () => {
  const key = await makeDataKey();
  await assert.rejects(
    encryptResearchResponse("value", key, { ...base, storageClassification: "aggregate_safe" }),
    /INVALID_RESEARCH_RESPONSE_CONTEXT/
  );
});


test("encrypted response envelopes become ciphertext-only signed sync payload items", async () => {
  const key = await makeDataKey();
  const protectedEnvelope = await encryptResearchResponse("protected synthetic value", key, base);
  const protectedItem = createResearchEncryptedDeviceSyncResponse(protectedEnvelope);
  assert.equal(protectedItem.question_id, base.questionId);
  assert.equal(protectedItem.answer_status, "answered");
  assert.equal(protectedItem.key_version, "1");
  assert.equal(protectedItem.sensitive_consent_confirmed, false);
  assert.equal(protectedItem.answer_value, undefined);
  assert.equal(protectedItem.ciphertext_base64, protectedEnvelope.rpcCiphertextBase64);

  const sensitiveContext = {
    ...base,
    storageClassification: "sensitive_encrypted",
    consentConfirmed: true,
    consentPurpose: "synthetic consent purpose",
    consentScope: "restricted synthetic scope"
  };
  const sensitiveEnvelope = await encryptResearchResponse("sensitive synthetic value", key, sensitiveContext);
  const sensitiveItem = createResearchEncryptedDeviceSyncResponse(sensitiveEnvelope);
  assert.equal(sensitiveItem.sensitive_consent_confirmed, true);
  assert.equal(sensitiveItem.consent_purpose, sensitiveContext.consentPurpose);
  assert.equal(sensitiveItem.consent_scope, sensitiveContext.consentScope);
  assert.equal(sensitiveItem.answer_value, undefined);
});

test("encrypted unanswered items carry status only and never plaintext or key material", () => {
  const item = createResearchUnansweredDeviceSyncResponse(base.questionId, "prefer_not_to_answer");
  assert.deepEqual(item, {
    question_id: base.questionId,
    answer_status: "prefer_not_to_answer"
  });
  assert.equal(item.ciphertext_base64, undefined);
  assert.equal(item.key_version, undefined);
  assert.equal(item.answer_value, undefined);
  assert.throws(() => createResearchUnansweredDeviceSyncResponse(base.questionId, "answered"));
});

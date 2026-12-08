import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { createDeviceKeyPair, decryptResearchRecord, encryptResearchRecord, researchCryptoFormat } from "../preview/research-crypto-v1.mjs";
globalThis.crypto ??= webcrypto;
const context = Object.freeze({
  vdcId: "synthetic-vdc-001", studyId: "synthetic-study-001",
  interviewId: "synthetic-interview-001", fieldPurpose: "synthetic-security-test",
  keyVersion: "device-envelope-v1", schemaVersion: 1
});
async function device(deviceId) { return { deviceId, ...(await createDeviceKeyPair()) }; }

test("private device key is non-extractable and public JWK contains no private value", async () => {
  const a = await device("device-a");
  assert.equal(a.privateKey.extractable, false);
  assert.equal(a.privateKey.algorithm.name, "ECDH");
  assert.equal(a.privateKey.algorithm.namedCurve, "P-256");
  assert.equal("d" in a.publicKeyJwk, false);
});
test("only a recipient device decrypts, and plaintext is absent from envelope", async () => {
  const a = await device("device-a"), b = await device("device-b");
  const payload = { occupation: "mason", note: "synthetic only" };
  const envelope = await encryptResearchRecord({ payload, context, recipients: [{ deviceId: a.deviceId, publicKeyJwk: a.publicKeyJwk }] });
  assert.deepEqual(await decryptResearchRecord({ envelope, context, deviceId: a.deviceId, privateKey: a.privateKey }), payload);
  await assert.rejects(decryptResearchRecord({ envelope, context, deviceId: b.deviceId, privateKey: b.privateKey }), /DEVICE_NOT_A_RECIPIENT/);
  assert.equal(JSON.stringify(envelope).includes("synthetic only"), false);
  assert.equal(JSON.stringify(envelope).includes("mason"), false);
});
test("one record can be encrypted to multiple authorised devices", async () => {
  const a = await device("device-a"), b = await device("device-b");
  const envelope = await encryptResearchRecord({ payload: { answer: "synthetic" }, context, recipients: [
    { deviceId: a.deviceId, publicKeyJwk: a.publicKeyJwk }, { deviceId: b.deviceId, publicKeyJwk: b.publicKeyJwk }
  ] });
  for (const d of [a, b]) assert.deepEqual(await decryptResearchRecord({ envelope, context, deviceId: d.deviceId, privateKey: d.privateKey }), { answer: "synthetic" });
});
test("VDC, study, interview and purpose substitution are rejected", async () => {
  const a = await device("device-a");
  const envelope = await encryptResearchRecord({ payload: { answer: 1 }, context, recipients: [{ deviceId: a.deviceId, publicKeyJwk: a.publicKeyJwk }] });
  for (const altered of [
    { ...context, vdcId: "synthetic-vdc-002" }, { ...context, studyId: "synthetic-study-002" },
    { ...context, interviewId: "synthetic-interview-002" }, { ...context, fieldPurpose: "other" }
  ]) await assert.rejects(decryptResearchRecord({ envelope, context: altered, deviceId: a.deviceId, privateKey: a.privateKey }), /INVALID_OR_MISMATCHED_ENVELOPE/);
});
test("tampering with payload ciphertext or wrapped DEK fails closed", async () => {
  const a = await device("device-a");
  const envelope = await encryptResearchRecord({ payload: { answer: "synthetic" }, context, recipients: [{ deviceId: a.deviceId, publicKeyJwk: a.publicKeyJwk }] });
  const badPayload = structuredClone(envelope);
  badPayload.payloadCiphertext = badPayload.payloadCiphertext.slice(0, -4) + "AAAA";
  await assert.rejects(decryptResearchRecord({ envelope: badPayload, context, deviceId: a.deviceId, privateKey: a.privateKey }), /RESEARCH_RECORD_DECRYPTION_FAILED/);
  const badWrap = structuredClone(envelope);
  badWrap.recipients[0].wrappedDek = badWrap.recipients[0].wrappedDek.slice(0, -4) + "AAAA";
  await assert.rejects(decryptResearchRecord({ envelope: badWrap, context, deviceId: a.deviceId, privateKey: a.privateKey }), /RESEARCH_RECORD_DECRYPTION_FAILED/);
});
test("invalid contexts, duplicate recipients and unsupported versions are rejected", async () => {
  const a = await device("device-a");
  await assert.rejects(encryptResearchRecord({ payload: {}, context: { ...context, vdcId: "" }, recipients: [a] }), /INVALID_ENCRYPTION_CONTEXT/);
  await assert.rejects(encryptResearchRecord({ payload: {}, context, recipients: [
    { deviceId: a.deviceId, publicKeyJwk: a.publicKeyJwk }, { deviceId: a.deviceId, publicKeyJwk: a.publicKeyJwk }
  ] }), /DUPLICATE_RECIPIENT_DEVICE/);
  const envelope = await encryptResearchRecord({ payload: {}, context, recipients: [{ deviceId: a.deviceId, publicKeyJwk: a.publicKeyJwk }] });
  await assert.rejects(decryptResearchRecord({ envelope: { ...envelope, version: 999 }, context, deviceId: a.deviceId, privateKey: a.privateKey }), /INVALID_OR_MISMATCHED_ENVELOPE/);
});
test("cryptographic format remains explicit and versioned", () => {
  assert.equal(researchCryptoFormat.name, "TBVDC-RESEARCH-ENVELOPE");
  assert.equal(researchCryptoFormat.version, 1);
  assert.equal(researchCryptoFormat.payloadAlgorithm, "AES-256-GCM");
  assert.equal(researchCryptoFormat.keyAgreement, "ECDH-P256");
  assert.equal(researchCryptoFormat.keyDerivation, "HKDF-SHA256");
});


test("decrypt rejects malformed recipient identifiers, duplicate recipients and malformed public coordinates", async () => {
  const a = await device("device-a");
  const envelope = await encryptResearchRecord({ payload: { answer: "synthetic" }, context, recipients: [
    { deviceId: a.deviceId, publicKeyJwk: a.publicKeyJwk }
  ] });
  const duplicate = structuredClone(envelope);
  duplicate.recipients.push(structuredClone(duplicate.recipients[0]));
  await assert.rejects(decryptResearchRecord({ envelope: duplicate, context, deviceId: a.deviceId, privateKey: a.privateKey }), /INVALID_OR_MISMATCHED_ENVELOPE/);
  const malformedId = structuredClone(envelope);
  malformedId.recipients[0].deviceId = "x".repeat(161);
  await assert.rejects(decryptResearchRecord({ envelope: malformedId, context, deviceId: a.deviceId, privateKey: a.privateKey }), /INVALID_RECIPIENT_DEVICE/);
  const malformedKey = structuredClone(envelope);
  malformedKey.recipients[0].ephemeralPublicKeyJwk.x = "not-a-p256-coordinate";
  await assert.rejects(decryptResearchRecord({ envelope: malformedKey, context, deviceId: a.deviceId, privateKey: a.privateKey }), /RESEARCH_RECORD_DECRYPTION_FAILED/);
});

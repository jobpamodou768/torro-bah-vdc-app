import test from "node:test";
import assert from "node:assert/strict";
import {
  createSyntheticDeviceIdentity, decryptOnDevice, encryptForDevice
} from "./helpers/device-held-encryption-poc.mjs";

const context = Object.freeze({
  vdcId: "vdc-alpha-synthetic", studyId: "study-001-synthetic",
  recordId: "record-001-synthetic", purpose: "household-survey-answer",
  formatVersion: 1
});
const syntheticAnswer = JSON.stringify({
  respondentCode: "SYNTHETIC-001",
  answer: "This is fictional test information only."
});

test("only the matching device private key decrypts the synthetic record", () => {
  const authorised = createSyntheticDeviceIdentity();
  const other = createSyntheticDeviceIdentity();
  const envelope = encryptForDevice({ plaintext: syntheticAnswer, devicePublicKeyPem: authorised.publicKeyPem, context });
  assert.equal(decryptOnDevice({ envelope, devicePrivateKeyPem: authorised.privateKeyPem, context }), syntheticAnswer);
  assert.throws(() => decryptOnDevice({ envelope, devicePrivateKeyPem: other.privateKeyPem, context }));
});

test("stored envelope contains ciphertext and wrapped key, not plaintext or device private key", () => {
  const device = createSyntheticDeviceIdentity();
  const envelope = encryptForDevice({ plaintext: syntheticAnswer, devicePublicKeyPem: device.publicKeyPem, context });
  const stored = JSON.stringify(envelope);
  assert.equal(stored.includes(syntheticAnswer), false);
  assert.equal(stored.includes(device.privateKeyPem), false);
  assert.ok(envelope.ciphertext);
  assert.ok(envelope.wrappedDataKey);
  assert.equal(envelope.algorithm, "RSA-OAEP-3072-SHA256+AES-256-GCM");
});

test("VDC, study, record, purpose and format context are authenticated", () => {
  const device = createSyntheticDeviceIdentity();
  const envelope = encryptForDevice({ plaintext: syntheticAnswer, devicePublicKeyPem: device.publicKeyPem, context });
  for (const altered of [
    { ...context, vdcId: "vdc-beta-synthetic" },
    { ...context, studyId: "study-other" },
    { ...context, recordId: "record-other" },
    { ...context, purpose: "different-purpose" },
    { ...context, formatVersion: 2 }
  ]) assert.throws(() => decryptOnDevice({
    envelope, devicePrivateKeyPem: device.privateKeyPem, context: altered
  }), /device_decryption_or_context_failure/);
});

test("tampered ciphertext, authentication tag or wrapped key is rejected", () => {
  const device = createSyntheticDeviceIdentity();
  const envelope = encryptForDevice({ plaintext: syntheticAnswer, devicePublicKeyPem: device.publicKeyPem, context });
  for (const altered of [
    { ...envelope, ciphertext: Buffer.from("tampered").toString("base64") },
    { ...envelope, tag: Buffer.alloc(16, 7).toString("base64") },
    { ...envelope, wrappedDataKey: Buffer.alloc(384, 9).toString("base64") }
  ]) assert.throws(() => decryptOnDevice({
    envelope: altered, devicePrivateKeyPem: device.privateKeyPem, context
  }));
});

test("missing or incomplete authenticated context fails closed", () => {
  const device = createSyntheticDeviceIdentity();
  assert.throws(() => encryptForDevice({
    plaintext: syntheticAnswer, devicePublicKeyPem: device.publicKeyPem,
    context: { vdcId: "vdc-alpha-synthetic" }
  }), /invalid_authenticated_context/);
});

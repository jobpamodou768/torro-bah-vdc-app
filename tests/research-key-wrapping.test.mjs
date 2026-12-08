import test from "node:test";
import assert from "node:assert/strict";
import { generateResearchDeviceKeyMaterial } from "../research-client/device-keys.mjs";
import {
  createResearchStudyKeyDistribution,
  unwrapResearchStudyKey,
  recoverResearchStudyKeyForDevice
} from "../research-client/key-wrapping.mjs";

const context = {
  vdcId: "synthetic-vdc-0001",
  studyId: "synthetic-study-0001",
  keyVersion: 1
};

test("study data key is wrapped separately to approved device public keys and unwraps on both", async () => {
  const deviceA = await generateResearchDeviceKeyMaterial();
  const deviceB = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    ...context,
    recipients: [
      { deviceRegistrationId: "device-a", publicKeyJwk: deviceA.encryptionPublicKeyJwk, expectedFingerprint: deviceA.encryptionKeyFingerprint },
      { deviceRegistrationId: "device-b", publicKeyJwk: deviceB.encryptionPublicKeyJwk, expectedFingerprint: deviceB.encryptionKeyFingerprint }
    ]
  });
  assert.equal(distribution.dataKey.extractable, false);
  assert.equal(distribution.envelopes.length, 2);
  assert.notEqual(distribution.envelopes[0].ephemeralPublicKeyJwk.x, distribution.envelopes[1].ephemeralPublicKeyJwk.x);

  const keyA = await unwrapResearchStudyKey(distribution.envelopes[0], deviceA.encryptionPrivateKey, {
    ...context, deviceRegistrationId: "device-a", deviceKeyFingerprint: deviceA.encryptionKeyFingerprint
  });
  const keyB = await unwrapResearchStudyKey(distribution.envelopes[1], deviceB.encryptionPrivateKey, {
    ...context, deviceRegistrationId: "device-b", deviceKeyFingerprint: deviceB.encryptionKeyFingerprint
  });
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const plaintext = new TextEncoder().encode("synthetic study key round trip");
  const ciphertext = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, keyA, plaintext);
  const recovered = await crypto.subtle.decrypt({ name: "AES-GCM", iv }, keyB, ciphertext);
  assert.equal(new TextDecoder().decode(recovered), "synthetic study key round trip");
});

test("study key envelope rejects wrong device, wrong study and changed recipient fingerprint", async () => {
  const deviceA = await generateResearchDeviceKeyMaterial();
  const deviceB = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    ...context,
    recipients: [{ deviceRegistrationId: "device-a", publicKeyJwk: deviceA.encryptionPublicKeyJwk }]
  });
  const envelope = distribution.envelopes[0];
  await assert.rejects(
    unwrapResearchStudyKey(envelope, deviceB.encryptionPrivateKey, {
      ...context, deviceRegistrationId: "device-a"
    })
  );
  await assert.rejects(
    unwrapResearchStudyKey(envelope, deviceA.encryptionPrivateKey, {
      ...context, studyId: "another-study", deviceRegistrationId: "device-a"
    }),
    /STUDY_KEY_ENVELOPE_CONTEXT_MISMATCH/
  );
  await assert.rejects(
    unwrapResearchStudyKey(envelope, deviceA.encryptionPrivateKey, {
      ...context, deviceRegistrationId: "device-a", deviceKeyFingerprint: "0".repeat(64)
    }),
    /STUDY_KEY_ENVELOPE_CONTEXT_MISMATCH/
  );
});

test("study key distribution rejects duplicate or missing device recipients", async () => {
  const device = await generateResearchDeviceKeyMaterial();
  await assert.rejects(createResearchStudyKeyDistribution({
    ...context, recipients: []
  }), /STUDY_KEY_RECIPIENTS_REQUIRED/);
  await assert.rejects(createResearchStudyKeyDistribution({
    ...context,
    recipients: [
      { deviceRegistrationId: "same", publicKeyJwk: device.encryptionPublicKeyJwk },
      { deviceRegistrationId: "same", publicKeyJwk: device.encryptionPublicKeyJwk }
    ]
  }), /STUDY_KEY_RECIPIENTS_INVALID/);
});


test("recovery code restores a non-extractable study key and wraps it to a replacement device", async () => {
  const originalDevice = await generateResearchDeviceKeyMaterial();
  const replacementDevice = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    ...context,
    recipients: [{
      deviceRegistrationId: "original-device",
      publicKeyJwk: originalDevice.encryptionPublicKeyJwk,
      expectedFingerprint: originalDevice.encryptionKeyFingerprint
    }]
  });

  assert.match(distribution.recoveryCode, /^[A-Za-z0-9_-]{43}$/);
  assert.equal(distribution.recoveryEnvelope.algorithm, "AES-KW-256-RECOVERY-CODE-V1");
  assert.equal(distribution.recoveryEnvelope.recoveryCode, undefined);
  assert.equal(distribution.dataKey.extractable, false);

  const recovered = await recoverResearchStudyKeyForDevice(
    distribution.recoveryEnvelope,
    distribution.recoveryCode,
    {
      deviceRegistrationId: "replacement-device",
      publicKeyJwk: replacementDevice.encryptionPublicKeyJwk,
      expectedFingerprint: replacementDevice.encryptionKeyFingerprint
    },
    context
  );
  assert.equal(recovered.dataKey.extractable, false);
  assert.equal(recovered.envelope.recipientDeviceRegistrationId, "replacement-device");

  const restoredOnReplacement = await unwrapResearchStudyKey(
    recovered.envelope,
    replacementDevice.encryptionPrivateKey,
    {
      ...context,
      deviceRegistrationId: "replacement-device",
      deviceKeyFingerprint: replacementDevice.encryptionKeyFingerprint
    }
  );
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const plaintext = new TextEncoder().encode("recovery verification");
  const ciphertext = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, distribution.dataKey, plaintext);
  const recoveredPlaintext = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv }, restoredOnReplacement, ciphertext
  );
  assert.equal(new TextDecoder().decode(recoveredPlaintext), "recovery verification");
});

test("recovery envelope rejects a wrong code, wrong study and malformed recovery secret", async () => {
  const device = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    ...context,
    recipients: [{ deviceRegistrationId: "original", publicKeyJwk: device.encryptionPublicKeyJwk }]
  });
  const replacement = await generateResearchDeviceKeyMaterial();
  const recipient = {
    deviceRegistrationId: "replacement",
    publicKeyJwk: replacement.encryptionPublicKeyJwk
  };
  await assert.rejects(recoverResearchStudyKeyForDevice(
    distribution.recoveryEnvelope, "A".repeat(43), recipient, context
  ));
  await assert.rejects(recoverResearchStudyKeyForDevice(
    distribution.recoveryEnvelope, distribution.recoveryCode, recipient,
    { ...context, studyId: "different-study" }
  ), /STUDY_KEY_RECOVERY_CONTEXT_MISMATCH/);
  await assert.rejects(recoverResearchStudyKeyForDevice(
    distribution.recoveryEnvelope, "invalid", recipient, context
  ), /INVALID_STUDY_KEY_RECOVERY_CODE/);
});

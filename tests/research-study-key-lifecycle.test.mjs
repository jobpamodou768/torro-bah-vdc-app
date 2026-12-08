import test from "node:test";
import assert from "node:assert/strict";
import "fake-indexeddb/auto";
import { generateResearchDeviceKeyMaterial } from "../research-client/device-keys.mjs";
import { saveResearchDeviceKeys } from "../research-client/device-key-store.mjs";
import { createResearchStudyKeyDistribution } from "../research-client/key-wrapping.mjs";
import {
  persistResearchStudyKeyForDevice,
  restoreResearchStudyKeyForDevice,
  deleteResearchStudyKeyForDevice
} from "../research-client/study-key-lifecycle.mjs";

test("study key envelope is unwrapped and persisted only for its registered device", async () => {
  const device = await generateResearchDeviceKeyMaterial();
  const deviceRegistrationId = "synthetic-lifecycle-device-01";
  await saveResearchDeviceKeys(deviceRegistrationId, device);
  const context = {
    deviceRegistrationId,
    vdcId: "synthetic-lifecycle-vdc",
    studyId: "synthetic-lifecycle-study",
    keyVersion: 1,
    deviceKeyFingerprint: device.encryptionKeyFingerprint
  };
  const distribution = await createResearchStudyKeyDistribution({
    vdcId: context.vdcId,
    studyId: context.studyId,
    keyVersion: context.keyVersion,
    recipients: [{
      deviceRegistrationId,
      publicKeyJwk: device.encryptionPublicKeyJwk,
      expectedFingerprint: device.encryptionKeyFingerprint
    }]
  });

  const persistedKey = await persistResearchStudyKeyForDevice({
    context,
    envelope: distribution.envelopes[0]
  });
  assert.equal(persistedKey.extractable, false);
  const restoredKey = await restoreResearchStudyKeyForDevice(context);
  assert.ok(restoredKey);
  assert.equal(restoredKey.extractable, false);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const plaintext = new TextEncoder().encode("device scoped synthetic study key");
  const ciphertext = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, persistedKey, plaintext);
  const recovered = await crypto.subtle.decrypt({ name: "AES-GCM", iv }, restoredKey, ciphertext);
  assert.equal(new TextDecoder().decode(recovered), "device scoped synthetic study key");

  await deleteResearchStudyKeyForDevice(context);
  assert.equal(await restoreResearchStudyKeyForDevice(context), null);
});

test("study key lifecycle rejects a foreign envelope or a changed registered-device fingerprint", async () => {
  const deviceA = await generateResearchDeviceKeyMaterial();
  const deviceB = await generateResearchDeviceKeyMaterial();
  await saveResearchDeviceKeys("synthetic-lifecycle-device-A", deviceA);
  await saveResearchDeviceKeys("synthetic-lifecycle-device-B", deviceB);
  const contextA = {
    deviceRegistrationId: "synthetic-lifecycle-device-A",
    vdcId: "synthetic-lifecycle-vdc-2",
    studyId: "synthetic-lifecycle-study-2",
    keyVersion: 1,
    deviceKeyFingerprint: deviceA.encryptionKeyFingerprint
  };
  const distribution = await createResearchStudyKeyDistribution({
    vdcId: contextA.vdcId,
    studyId: contextA.studyId,
    keyVersion: contextA.keyVersion,
    recipients: [
      { deviceRegistrationId: contextA.deviceRegistrationId, publicKeyJwk: deviceA.encryptionPublicKeyJwk },
      { deviceRegistrationId: "synthetic-lifecycle-device-B", publicKeyJwk: deviceB.encryptionPublicKeyJwk }
    ]
  });
  await assert.rejects(persistResearchStudyKeyForDevice({
    context: contextA,
    envelope: distribution.envelopes[1]
  }), /STUDY_KEY_ENVELOPE_CONTEXT_MISMATCH/);
  await assert.rejects(restoreResearchStudyKeyForDevice({
    ...contextA,
    deviceKeyFingerprint: deviceB.encryptionKeyFingerprint
  }), /REGISTERED_DEVICE_ENCRYPTION_KEY_MISMATCH/);
});

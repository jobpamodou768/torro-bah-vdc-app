import test from "node:test";
import assert from "node:assert/strict";
import "fake-indexeddb/auto";
import { generateResearchDeviceKeyMaterial } from "../research-client/device-keys.mjs";
import { saveResearchDeviceKeys } from "../research-client/device-key-store.mjs";
import { createResearchStudyKeyDistribution } from "../research-client/key-wrapping.mjs";
import {
  persistResearchStudyKeyForDevice,
  restoreResearchStudyKeyForDevice,
  deleteResearchStudyKeyForDevice,
  storeResearchStudyKeyEnvelopesForVersion,
  fetchAndPersistResearchStudyKeyForDevice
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


test("server key envelope lifecycle stores one envelope per device and fetches only the requesting devices envelope", async () => {
  const deviceA = await generateResearchDeviceKeyMaterial();
  const deviceB = await generateResearchDeviceKeyMaterial();
  const deviceAId = "synthetic-server-envelope-device-A";
  const deviceBId = "synthetic-server-envelope-device-B";
  await saveResearchDeviceKeys(deviceAId, deviceA);
  await saveResearchDeviceKeys(deviceBId, deviceB);
  const contextA = {
    deviceRegistrationId: deviceAId,
    vdcId: "synthetic-server-envelope-vdc",
    studyId: "synthetic-server-envelope-study",
    keyVersion: 1,
    deviceKeyFingerprint: deviceA.encryptionKeyFingerprint
  };
  const distribution = await createResearchStudyKeyDistribution({
    vdcId: contextA.vdcId,
    studyId: contextA.studyId,
    keyVersion: contextA.keyVersion,
    recipients: [
      {
        deviceRegistrationId: deviceAId,
        publicKeyJwk: deviceA.encryptionPublicKeyJwk,
        expectedFingerprint: deviceA.encryptionKeyFingerprint
      },
      {
        deviceRegistrationId: deviceBId,
        publicKeyJwk: deviceB.encryptionPublicKeyJwk,
        expectedFingerprint: deviceB.encryptionKeyFingerprint
      }
    ]
  });
  const storedCalls = [];
  const api = {
    storeStudyKeyEnvelope: async args => {
      storedCalls.push(args);
      return "stored-" + args.p_device_registration_id;
    },
    getStudyKeyEnvelope: async args => distribution.envelopes
      .filter(envelope => envelope.recipientDeviceRegistrationId === args.p_device_registration_id)
  };
  const stored = await storeResearchStudyKeyEnvelopesForVersion({
    api,
    vdcId: contextA.vdcId,
    studyId: contextA.studyId,
    keyVersion: contextA.keyVersion,
    envelopes: distribution.envelopes
  });
  assert.equal(stored.length, 2);
  assert.equal(storedCalls.length, 2);
  assert.equal(storedCalls[0].p_recipient_key_fingerprint, distribution.envelopes[0].recipientKeyFingerprint);
  assert.ok(storedCalls.every(call => call.p_device_registration_id));

  const restored = await fetchAndPersistResearchStudyKeyForDevice({ api, context: contextA });
  assert.equal(restored.extractable, false);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const plaintext = new TextEncoder().encode("server distributed key remains device scoped");
  const ciphertext = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, distribution.dataKey, plaintext);
  const recovered = await crypto.subtle.decrypt({ name: "AES-GCM", iv }, restored, ciphertext);
  assert.equal(new TextDecoder().decode(recovered), "server distributed key remains device scoped");
  const restoredAgain = await restoreResearchStudyKeyForDevice(contextA);
  assert.ok(restoredAgain);
  assert.equal(restoredAgain.extractable, false);
});

test("server key envelope distribution rejects duplicate device recipients and mismatched context", async () => {
  const api = { storeStudyKeyEnvelope: async () => "should-not-run" };
  const envelope = {
    vdcId: "vdc", studyId: "study", keyVersion: 1,
    recipientDeviceRegistrationId: "device", recipientKeyFingerprint: "a".repeat(64)
  };
  await assert.rejects(storeResearchStudyKeyEnvelopesForVersion({
    api, vdcId: "vdc", studyId: "study", keyVersion: 1,
    envelopes: [envelope, envelope]
  }), /STUDY_KEY_ENVELOPE_DISTRIBUTION_CONTEXT_MISMATCH/);
});

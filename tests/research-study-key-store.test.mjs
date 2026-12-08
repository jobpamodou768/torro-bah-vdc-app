import test from "node:test";
import assert from "node:assert/strict";
import "fake-indexeddb/auto";
import { generateResearchDeviceKeyMaterial } from "../research-client/device-keys.mjs";
import { createResearchStudyKeyDistribution } from "../research-client/key-wrapping.mjs";
import {
  saveResearchStudyKey,
  loadResearchStudyKey,
  listResearchStudyKeyVersions,
  deleteResearchStudyKey
} from "../research-client/study-key-store.mjs";

test("non-extractable study keys persist by device, VDC, study and immutable key version", async () => {
  const device = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    vdcId: "synthetic-vdc",
    studyId: "synthetic-study",
    keyVersion: 1,
    recipients: [{
      deviceRegistrationId: "device-1",
      publicKeyJwk: device.encryptionPublicKeyJwk
    }]
  });
  const envelope = distribution.envelopes[0];
  await saveResearchStudyKey("device-1", "synthetic-vdc", "synthetic-study", 1, distribution.dataKey, envelope);
  const restored = await loadResearchStudyKey("device-1", "synthetic-vdc", "synthetic-study", 1);
  assert.ok(restored);
  assert.equal(restored.dataKey.extractable, false);
  assert.equal(restored.dataKey.algorithm.name, "AES-GCM");
  assert.equal(restored.envelope.recipientDeviceRegistrationId, "device-1");
  const versions = await listResearchStudyKeyVersions("device-1", "synthetic-vdc", "synthetic-study");
  assert.deepEqual(versions.map(item => item.keyVersion), [1]);
  assert.equal(versions[0].recipientDeviceRegistrationId, "device-1");
  await assert.rejects(saveResearchStudyKey("device-1", "synthetic-vdc", "synthetic-study", 1, distribution.dataKey, envelope));
  await deleteResearchStudyKey("device-1", "synthetic-vdc", "synthetic-study", 1);
  assert.equal(await loadResearchStudyKey("device-1", "synthetic-vdc", "synthetic-study", 1), null);
});

test("study-key cache is isolated per device and rejects another device's envelope", async () => {
  const deviceA = await generateResearchDeviceKeyMaterial();
  const deviceB = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    vdcId: "synthetic-vdc-isolation",
    studyId: "synthetic-study-isolation",
    keyVersion: 1,
    recipients: [
      { deviceRegistrationId: "device-A", publicKeyJwk: deviceA.encryptionPublicKeyJwk },
      { deviceRegistrationId: "device-B", publicKeyJwk: deviceB.encryptionPublicKeyJwk }
    ]
  });
  await saveResearchStudyKey(
    "device-A", "synthetic-vdc-isolation", "synthetic-study-isolation",
    1, distribution.dataKey, distribution.envelopes[0]
  );
  await saveResearchStudyKey(
    "device-B", "synthetic-vdc-isolation", "synthetic-study-isolation",
    1, distribution.dataKey, distribution.envelopes[1]
  );
  assert.ok(await loadResearchStudyKey("device-A", "synthetic-vdc-isolation", "synthetic-study-isolation", 1));
  assert.ok(await loadResearchStudyKey("device-B", "synthetic-vdc-isolation", "synthetic-study-isolation", 1));
  await assert.rejects(saveResearchStudyKey(
    "device-A", "synthetic-vdc-isolation", "synthetic-study-isolation",
    2, distribution.dataKey, distribution.envelopes[1]
  ), /STUDY_KEY_ENVELOPE_DEVICE_CONTEXT_MISMATCH/);
  await deleteResearchStudyKey("device-A", "synthetic-vdc-isolation", "synthetic-study-isolation", 1);
  assert.equal(await loadResearchStudyKey("device-A", "synthetic-vdc-isolation", "synthetic-study-isolation", 1), null);
  assert.ok(await loadResearchStudyKey("device-B", "synthetic-vdc-isolation", "synthetic-study-isolation", 1));
});

test("study key store refuses extractable or wrong-algorithm keys", async () => {
  const extractable = await crypto.subtle.generateKey({ name: "AES-GCM", length: 256 }, true, ["encrypt", "decrypt"]);
  const device = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    vdcId: "synthetic-vdc-invalid",
    studyId: "synthetic-study-invalid",
    keyVersion: 2,
    recipients: [{ deviceRegistrationId: "device-invalid", publicKeyJwk: device.encryptionPublicKeyJwk }]
  });
  await assert.rejects(
    saveResearchStudyKey(
      "device-invalid", "synthetic-vdc-invalid", "synthetic-study-invalid",
      2, extractable, distribution.envelopes[0]
    ),
    /INVALID_NON_EXTRACTABLE_STUDY_DATA_KEY/
  );
});

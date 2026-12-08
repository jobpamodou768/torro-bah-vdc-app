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

test("non-extractable study keys persist by VDC, study and immutable key version", async () => {
  const device = await generateResearchDeviceKeyMaterial();
  const distribution = await createResearchStudyKeyDistribution({
    vdcId: "synthetic-vdc",
    studyId: "synthetic-study",
    keyVersion: 1,
    recipients: [{ deviceRegistrationId: "device-1", publicKeyJwk: device.encryptionPublicKeyJwk }]
  });
  await saveResearchStudyKey("synthetic-vdc", "synthetic-study", 1, distribution.dataKey, distribution.envelopes);
  const restored = await loadResearchStudyKey("synthetic-vdc", "synthetic-study", 1);
  assert.ok(restored);
  assert.equal(restored.dataKey.extractable, false);
  assert.equal(restored.dataKey.algorithm.name, "AES-GCM");
  const versions = await listResearchStudyKeyVersions("synthetic-vdc", "synthetic-study");
  assert.deepEqual(versions.map(item => item.keyVersion), [1]);
  assert.deepEqual(versions[0].recipientDeviceRegistrationIds, ["device-1"]);
  await assert.rejects(saveResearchStudyKey("synthetic-vdc", "synthetic-study", 1, distribution.dataKey, distribution.envelopes));
  await deleteResearchStudyKey("synthetic-vdc", "synthetic-study", 1);
  assert.equal(await loadResearchStudyKey("synthetic-vdc", "synthetic-study", 1), null);
});

test("study key store refuses extractable or wrong-algorithm keys", async () => {
  const extractable = await crypto.subtle.generateKey({ name: "AES-GCM", length: 256 }, true, ["encrypt", "decrypt"]);
  await assert.rejects(
    saveResearchStudyKey("synthetic-vdc", "synthetic-study", 2, extractable, [{ recipientDeviceRegistrationId: "device-1" }]),
    /INVALID_NON_EXTRACTABLE_STUDY_DATA_KEY/
  );
});

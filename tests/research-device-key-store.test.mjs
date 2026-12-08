import test from "node:test";
import assert from "node:assert/strict";
import "fake-indexeddb/auto";
import { webcrypto } from "node:crypto";
import { generateResearchDeviceKeyMaterial, signResearchDeviceChallenge } from "../research-client/device-keys.mjs";
import { createResearchStudyKeyDistribution } from "../research-client/key-wrapping.mjs";
import { saveResearchStudyKey, loadResearchStudyKey } from "../research-client/study-key-store.mjs";
import {
  saveResearchDeviceKeys,
  loadResearchDeviceKeys,
  deleteResearchDeviceKeys
} from "../research-client/device-key-store.mjs";

test("non-extractable Research device CryptoKeys persist in IndexedDB and remain usable", async () => {
  const registrationId = "synthetic-device-registration-0001";
  const keys = await generateResearchDeviceKeyMaterial();
  await saveResearchDeviceKeys(registrationId, keys);

  const restored = await loadResearchDeviceKeys(registrationId);
  assert.ok(restored);
  assert.equal(restored.encryptionPrivateKey.extractable, false);
  assert.equal(restored.signingPrivateKey.extractable, false);
  assert.equal(restored.signingPublicKeyJwk.d, undefined);

  const signature = await signResearchDeviceChallenge(
    restored.signingPrivateKey,
    "synthetic-restored-device-challenge-00000001"
  );
  assert.match(signature, /^[A-Za-z0-9_-]+$/);

  await assert.rejects(saveResearchDeviceKeys(registrationId, keys));
  await deleteResearchDeviceKeys(registrationId);
  assert.equal(await loadResearchDeviceKeys(registrationId), null);
});

test("device key store refuses extractable private signing keys", async () => {
  const keys = await generateResearchDeviceKeyMaterial();
  const extractablePair = await webcrypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]
  );
  const exported = await webcrypto.subtle.exportKey("jwk", extractablePair.privateKey);
  const extractablePrivateKey = await webcrypto.subtle.importKey(
    "jwk", exported, { name: "ECDSA", namedCurve: "P-256" }, true, ["sign"]
  );
  await assert.rejects(
    saveResearchDeviceKeys("synthetic-device-registration-0002", {
      ...keys, signingPrivateKey: extractablePrivateKey
    }),
    /INVALID_NON_EXTRACTABLE_DEVICE_KEY_MATERIAL/
  );
});


test("removing one local device purges its cached study keys without deleting another device's keys", async () => {
  const deviceAId = "synthetic-purge-device-A";
  const deviceBId = "synthetic-purge-device-B";
  const deviceA = await generateResearchDeviceKeyMaterial();
  const deviceB = await generateResearchDeviceKeyMaterial();
  await saveResearchDeviceKeys(deviceAId, deviceA);
  await saveResearchDeviceKeys(deviceBId, deviceB);

  const distribution = await createResearchStudyKeyDistribution({
    vdcId: "synthetic-purge-vdc",
    studyId: "synthetic-purge-study",
    keyVersion: 1,
    recipients: [
      { deviceRegistrationId: deviceAId, publicKeyJwk: deviceA.encryptionPublicKeyJwk },
      { deviceRegistrationId: deviceBId, publicKeyJwk: deviceB.encryptionPublicKeyJwk }
    ]
  });
  await saveResearchStudyKey(
    deviceAId, "synthetic-purge-vdc", "synthetic-purge-study",
    1, distribution.dataKey, distribution.envelopes[0]
  );
  await saveResearchStudyKey(
    deviceBId, "synthetic-purge-vdc", "synthetic-purge-study",
    1, distribution.dataKey, distribution.envelopes[1]
  );

  await deleteResearchDeviceKeys(deviceAId);
  assert.equal(await loadResearchDeviceKeys(deviceAId), null);
  assert.equal(await loadResearchStudyKey(
    deviceAId, "synthetic-purge-vdc", "synthetic-purge-study", 1
  ), null);
  assert.ok(await loadResearchDeviceKeys(deviceBId));
  assert.ok(await loadResearchStudyKey(
    deviceBId, "synthetic-purge-vdc", "synthetic-purge-study", 1
  ));
});

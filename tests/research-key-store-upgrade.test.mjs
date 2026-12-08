import test from "node:test";
import assert from "node:assert/strict";
import "fake-indexeddb/auto";
import { loadResearchDeviceKeys } from "../research-client/device-key-store.mjs";
import { loadResearchStudyKey } from "../research-client/study-key-store.mjs";

const DATABASE_NAME = "torro-bah-research-device-keys";

function requestResult(request) {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

test("version-2 unscoped study-key cache is purged on the version-3 upgrade", async () => {
  await requestResult(indexedDB.deleteDatabase(DATABASE_NAME));

  const legacyDb = await new Promise((resolve, reject) => {
    const request = indexedDB.open(DATABASE_NAME, 2);
    request.onupgradeneeded = () => {
      const database = request.result;
      database.createObjectStore("deviceKeys", { keyPath: "deviceRegistrationId" });
      database.createObjectStore("studyKeys", { keyPath: "studyKeyId" });
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  const write = legacyDb.transaction("studyKeys", "readwrite");
  write.objectStore("studyKeys").add({
    studyKeyId: "legacy-vdc|legacy-study|1",
    vdcId: "legacy-vdc",
    studyId: "legacy-study",
    keyVersion: 1,
    dataKey: { legacy: true }
  });
  await new Promise((resolve, reject) => {
    write.oncomplete = resolve;
    write.onerror = () => reject(write.error);
    write.onabort = () => reject(write.error);
  });
  legacyDb.close();

  // Opening through the production store triggers the v2 -> v3 migration.
  assert.equal(await loadResearchDeviceKeys("not-registered"), null);
  assert.equal(
    await loadResearchStudyKey("legacy-device", "legacy-vdc", "legacy-study", 1),
    null
  );

  const upgradedDb = await requestResult(indexedDB.open(DATABASE_NAME, 3));
  const read = upgradedDb.transaction("studyKeys", "readonly");
  const rows = await requestResult(read.objectStore("studyKeys").getAll());
  assert.deepEqual(rows, []);
  upgradedDb.close();
});

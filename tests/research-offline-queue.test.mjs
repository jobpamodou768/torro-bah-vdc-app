import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { indexedDB } from "fake-indexeddb";
import {
  enqueueResearchOfflineItem,
  initializeResearchOfflineDevice,
  listResearchOfflineQueue,
  openResearchOfflineDatabase,
  readResearchOfflineItem,
  updateResearchOfflineQueueStatus,
} from "../preview/research-offline-queue.mjs";

const cryptoImpl = webcrypto;
const identity = {
  user_id: "synthetic-user-a",
  vdc_id: "synthetic-vdc-a",
  study_id: "synthetic-study-a",
  assignment_id: "synthetic-assignment-a",
  device_id: "synthetic-device-offline-001",
  key_version: 1,
};

test("offline queue persists non-extractable keys and ciphertext only", async () => {
  const initialized = await initializeResearchOfflineDevice({
    identity, cryptoImpl, indexedDBImpl: indexedDB,
  });
  assert.equal(initialized.reused, false);
  assert.equal(initialized.signingPublicJwk.crv, "P-256");
  assert.equal(initialized.agreementPublicJwk.crv, "P-256");

  const secondInitialization = await initializeResearchOfflineDevice({
    identity, cryptoImpl, indexedDBImpl: indexedDB,
  });
  assert.equal(secondInitialization.reused, true);

  const item = {
    respondent_code: "SYNTHETIC-RESPONDENT-ONLY",
    answer: "not real data",
  };
  const serialized = JSON.stringify(item);
  const receipt = await enqueueResearchOfflineItem({
    identity,
    queue_item_id: "synthetic-queue-item-0001",
    schema_version: 1,
    plaintext: serialized,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  assert.equal(receipt.status, "queued");

  const db = await openResearchOfflineDatabase(indexedDB);
  const tx = db.transaction("queue_items", "readonly");
  const records = await new Promise((resolve, reject) => {
    const request = tx.objectStore("queue_items").getAll();
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  await new Promise((resolve, reject) => {
    tx.oncomplete = resolve;
    tx.onerror = () => reject(tx.error);
    tx.onabort = () => reject(tx.error);
  });
  db.close();
  assert.equal(records.length, 1);
  assert.equal(Object.hasOwn(records[0], "plaintext"), false);
  assert.equal(JSON.stringify(records[0]).includes("SYNTHETIC-RESPONDENT-ONLY"), false);
  assert.equal(records[0].algorithm, "AES-256-GCM");
  assert.equal(records[0].status, "queued");

  const restored = await readResearchOfflineItem({
    identity,
    queue_item_id: receipt.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  assert.equal(restored, serialized);

  const listed = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.deepEqual(listed.map((row) => row.status), ["queued"]);
});

test("offline queue rejects a different user, VDC or assignment identity", async () => {
  const changedUser = { ...identity, user_id: "synthetic-user-b" };
  await assert.rejects(
    readResearchOfflineItem({
      identity: changedUser,
      queue_item_id: "synthetic-queue-item-0001",
      cryptoImpl,
      indexedDBImpl: indexedDB,
    }),
    /IDENTITY_MISMATCH/,
  );
  const changedAssignment = { ...identity, assignment_id: "synthetic-assignment-b" };
  await assert.rejects(
    enqueueResearchOfflineItem({
      identity: changedAssignment,
      queue_item_id: "synthetic-queue-item-0002",
      schema_version: 1,
      plaintext: '{"synthetic":true}',
      cryptoImpl,
      indexedDBImpl: indexedDB,
    }),
    /IDENTITY_MISMATCH/,
  );
});

test("queue status transitions expose retry count without exposing response content", async () => {
  const first = await updateResearchOfflineQueueStatus({
    identity,
    queue_item_id: "synthetic-queue-item-0001",
    status: "sending",
    indexedDBImpl: indexedDB,
  });
  assert.equal(first.status, "sending");
  assert.equal(first.attempt_count, 1);
  const retry = await updateResearchOfflineQueueStatus({
    identity,
    queue_item_id: "synthetic-queue-item-0001",
    status: "retryable_failure",
    error_code: "NETWORK_UNAVAILABLE",
    indexedDBImpl: indexedDB,
  });
  assert.equal(retry.status, "retryable_failure");
  assert.equal(retry.attempt_count, 1);
  const retryAgain = await updateResearchOfflineQueueStatus({
    identity,
    queue_item_id: "synthetic-queue-item-0001",
    status: "sending",
    indexedDBImpl: indexedDB,
  });
  assert.equal(retryAgain.attempt_count, 2);
  await updateResearchOfflineQueueStatus({
    identity,
    queue_item_id: "synthetic-queue-item-0001",
    status: "conflict",
    error_code: "STALE_REVISION",
    indexedDBImpl: indexedDB,
  });
  await assert.rejects(
    updateResearchOfflineQueueStatus({
      identity,
      queue_item_id: "synthetic-queue-item-0001",
      status: "sending",
      indexedDBImpl: indexedDB,
    }),
    /TRANSITION_INVALID/,
  );
  const listed = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.equal(listed[0].status, "conflict");
  assert.equal(listed[0].last_error_code, "STALE_REVISION");
});

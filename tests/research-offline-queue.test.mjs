import test from "node:test";
import assert from "node:assert/strict";
import "fake-indexeddb/auto";
import { webcrypto } from "node:crypto";

globalThis.crypto ??= webcrypto;

import {
  encryptResearchOfflineBatch,
  decryptResearchOfflineBatch,
  enqueueResearchOfflineBatch,
  loadResearchOfflineBatch,
  claimResearchOfflineBatch,
  listResearchOfflineBatches,
  countResearchOfflineBatches,
  setResearchOfflineBatchStatus,
  deleteResearchOfflineBatch,
  exportResearchOfflineBatch,
  importResearchOfflineBatch
} from "../research-client/offline-queue.mjs";

const context = {
  vdcId: "torro-bah-vdc",
  studyId: "research-study-2026-001",
  interviewId: "interview-2026-001",
  deviceRegistrationId: "device-2026-001",
  clientBatchId: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
  keyVersion: 1,
  expectedRevision: 0,
  schemaVersion: 1
};

async function makeKey() {
  return crypto.subtle.generateKey(
    { name: "AES-GCM", length: 256 },
    false,
    ["encrypt", "decrypt"]
  );
}

const payload = [
  {
    question_id: "question-aggregate-1",
    answer_status: "answered",
    answer_value: "synthetic village answer"
  },
  {
    question_id: "question-sensitive-1",
    answer_status: "answered",
    ciphertext_base64: "UjEAAAAAAAAAAAAAAAAAAAAAAABhYmNkZWY=",
    key_version: "1",
    sensitive_consent_confirmed: true,
    consent_purpose: "synthetic test purpose",
    consent_scope: "synthetic restricted scope"
  }
];

test("offline batch envelope encrypts the complete payload and binds all sync context", async () => {
  const key = await makeKey();
  const envelope = await encryptResearchOfflineBatch(payload, key, context);
  assert.equal(envelope.algorithm, "AES-256-GCM-LOCAL-BATCH-V1");
  assert.equal(envelope.aadVersion, 1);
  assert.equal(envelope.clientBatchId, context.clientBatchId);
  assert.equal(envelope.keyVersion, 1);
  assert.equal(envelope.status, "pending");
  assert.equal(envelope.payload, undefined);
  assert.equal(envelope.answer_value, undefined);
  assert.equal(envelope.ciphertext.includes("synthetic village answer"), false);

  const restored = await decryptResearchOfflineBatch(envelope, key, context);
  assert.deepEqual(restored, payload);
});

test("offline batch decryption rejects tampering and any context substitution", async () => {
  const key = await makeKey();
  const envelope = await encryptResearchOfflineBatch(payload, key, context);
  const tampered = { ...envelope, ciphertext: envelope.ciphertext.slice(0, -1) + (envelope.ciphertext.endsWith("A") ? "B" : "A") };
  await assert.rejects(decryptResearchOfflineBatch(tampered, key, context));
  await assert.rejects(decryptResearchOfflineBatch(envelope, key, {
    ...context,
    interviewId: "interview-substituted"
  }), /OFFLINE_BATCH_CONTEXT_MISMATCH/);
  await assert.rejects(decryptResearchOfflineBatch(envelope, key, {
    ...context,
    keyVersion: 2
  }), /OFFLINE_BATCH_CONTEXT_MISMATCH/);
});

test("offline batch rejects server-owned metadata and mixed plaintext/ciphertext answers", async () => {
  const key = await makeKey();
  await assert.rejects(encryptResearchOfflineBatch([
    { question_id: "q1", answer_status: "answered", answer_value: "x", actor_user_id: "spoof" }
  ], key, context), /OFFLINE_BATCH_CLIENT_CANNOT_SET_SERVER_METADATA/);
  await assert.rejects(encryptResearchOfflineBatch([
    { question_id: "q1", answer_status: "answered", answer_value: "x", ciphertext_base64: "abc" }
  ], key, context), /OFFLINE_BATCH_CANNOT_MIX_PLAINTEXT_AND_CIPHERTEXT/);
  await assert.rejects(encryptResearchOfflineBatch([], key, context), /OFFLINE_BATCH_RESPONSE_COUNT_INVALID/);
});

test("IndexedDB queue stores only encrypted envelopes and supports safe lifecycle operations", async () => {
  const key = await makeKey();
  const queueContext = {
    ...context,
    clientBatchId: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
  };
  const envelope = await encryptResearchOfflineBatch(payload, key, queueContext);
  const queueId = await enqueueResearchOfflineBatch(envelope);
  assert.equal(queueId, queueContext.clientBatchId);

  const stored = await loadResearchOfflineBatch(queueId);
  assert.equal(stored.payload, undefined);
  assert.equal(stored.answer_value, undefined);
  assert.equal(stored.ciphertext.includes("synthetic village answer"), false);
  assert.deepEqual(await decryptResearchOfflineBatch(stored, key, queueContext), payload);

  const filter = {
    vdcId: queueContext.vdcId,
    studyId: queueContext.studyId,
    interviewId: queueContext.interviewId,
    deviceRegistrationId: queueContext.deviceRegistrationId
  };
  assert.equal(await countResearchOfflineBatches(filter), 1);
  const listed = await listResearchOfflineBatches(filter);
  assert.deepEqual(listed.map(row => row.clientBatchId), [queueId]);
  assert.equal(listed[0].status, "pending");

  await setResearchOfflineBatchStatus(queueId, "sending");
  assert.equal((await listResearchOfflineBatches(filter))[0].status, "sending");
  await setResearchOfflineBatchStatus(queueId, "failed");
  assert.equal((await listResearchOfflineBatches(filter))[0].status, "failed");

  await deleteResearchOfflineBatch(queueId);
  assert.equal(await countResearchOfflineBatches(filter), 0);
  assert.equal(await loadResearchOfflineBatch(queueId), null);
});


test("offline queue uses an atomic sending lease to prevent two tabs syncing one batch", async () => {
  const key = await makeKey();
  const queueContext = {
    ...context,
    clientBatchId: "dddddddd-dddd-4ddd-8ddd-dddddddddddd"
  };
  const envelope = await encryptResearchOfflineBatch(payload, key, queueContext);
  const queueId = await enqueueResearchOfflineBatch(envelope);

  const claimed = await claimResearchOfflineBatch(queueId);
  assert.equal(claimed.status, "sending");
  await assert.rejects(claimResearchOfflineBatch(queueId), /OFFLINE_BATCH_ALREADY_SENDING/);

  await setResearchOfflineBatchStatus(queueId, "failed");
  const retryClaim = await claimResearchOfflineBatch(queueId);
  assert.equal(retryClaim.status, "sending");

  await deleteResearchOfflineBatch(queueId);
});

test("encrypted offline export can be imported after recovery without exposing plaintext", async () => {
  const key = await makeKey();
  const recoveryContext = {
    ...context,
    clientBatchId: "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
  };
  const envelope = await encryptResearchOfflineBatch(payload, key, recoveryContext);
  const queueId = await enqueueResearchOfflineBatch(envelope);
  const exported = await exportResearchOfflineBatch(queueId);
  assert.equal(exported.includes("synthetic village answer"), false);
  assert.equal(exported.includes("answer_value"), false);

  await deleteResearchOfflineBatch(queueId);
  const importedId = await importResearchOfflineBatch(exported);
  assert.equal(importedId, queueId);
  const imported = await loadResearchOfflineBatch(importedId);
  assert.equal(imported.status, "pending");
  assert.ok(imported.importedAt);
  assert.deepEqual(await decryptResearchOfflineBatch(imported, key, recoveryContext), payload);

  const malicious = JSON.parse(exported);
  malicious.payload = payload;
  await assert.rejects(importResearchOfflineBatch(JSON.stringify(malicious)), /INVALID_OFFLINE_BATCH_ENVELOPE/);
  await deleteResearchOfflineBatch(importedId);
});

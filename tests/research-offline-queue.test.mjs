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
  prepareResearchOfflineDevice,
  bindResearchOfflineDeviceRegistration,
  signResearchOfflineDeviceEnvelope,
  removeAcceptedResearchOfflineItem,
  createResearchOfflineKeyRotationCandidate,
  bindResearchOfflineKeyRotationCandidate,
  readResearchOfflineKeyTransition,
  updateResearchOfflineKeyTransitionState,
  migrateResearchOfflineQueue,
  migrateResearchOfflineQueueItem,
  beginResearchOfflineQueueMigration,
  acquireResearchOfflineQueueLease,
  releaseResearchOfflineQueueLease,
} from "../preview/research-offline-queue.mjs";
import {
  researchPublicKeyFingerprint,
  verifyResearchP256Proof,
  canonicalizeResearchEnvelope,
} from "../preview/research-device-crypto.mjs";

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
  const tx = db.transaction("queue_item_versions", "readonly");
  const records = await new Promise((resolve, reject) => {
    const request = tx.objectStore("queue_item_versions").getAll();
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
  // A successor key slot can coexist with v1 while the original queue still
  // decrypts under its original non-extractable key.
  const successorIdentity = { ...identity, key_version: 2 };
  const successor = await initializeResearchOfflineDevice({
    identity: successorIdentity, cryptoImpl, indexedDBImpl: indexedDB,
  });
  assert.equal(successor.reused, false);
  assert.notDeepEqual(successor.signingPublicJwk, initialized.signingPublicJwk);
  assert.equal(await readResearchOfflineItem({
    identity,
    queue_item_id: receipt.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  }), serialized);
  const versionDb = await openResearchOfflineDatabase(indexedDB);
  try {
    const tx = versionDb.transaction("device_key_versions", "readonly");
    const keys = await new Promise((resolve, reject) => {
      const request = tx.objectStore("device_key_versions").getAll();
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
    await new Promise((resolve, reject) => {
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
    assert.deepEqual(keys.filter((key) => key.device_id === identity.device_id)
      .map((key) => key.key_version).sort(), [1, 2]);
  } finally {
    versionDb.close();
  }
});



test("local rotation candidate is bound to server version without changing v1 queue decryptability", async () => {
  const rotationIdentity = {
    ...identity,
    device_id: "synthetic-local-rotation-device-001",
  };
  await initializeResearchOfflineDevice({
    identity: rotationIdentity, cryptoImpl, indexedDBImpl: indexedDB,
  });
  const oldQueue = await enqueueResearchOfflineItem({
    identity: rotationIdentity,
    queue_item_id: "synthetic-local-rotation-queue-001",
    schema_version: 1,
    plaintext: JSON.stringify({ synthetic: "old-key-queue-preserved" }),
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  const secondOldQueue = await enqueueResearchOfflineItem({
    identity: rotationIdentity,
    queue_item_id: "synthetic-local-rotation-queue-002",
    schema_version: 1,
    plaintext: JSON.stringify({ synthetic: "second-old-key-queue-preserved" }),
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });

  const candidate = await createResearchOfflineKeyRotationCandidate({
    identity: rotationIdentity, cryptoImpl, indexedDBImpl: indexedDB,
  });
  assert.equal(candidate.previous_key_version, 1);
  const candidateJournal = await readResearchOfflineKeyTransition({
    transition_id: candidate.transition_id, indexedDBImpl: indexedDB,
  });
  assert.equal(candidateJournal.state, "candidate_keys_created");
  assert.equal(Object.hasOwn(candidateJournal, "signingPrivateKey"), false);
  assert.equal(Object.hasOwn(candidateJournal, "agreementPrivateKey"), false);

  const bound = await bindResearchOfflineKeyRotationCandidate({
    identity: rotationIdentity,
    transition_id: candidate.transition_id,
    key_version_id: "synthetic-server-key-version-0002",
    key_version: 2,
    challenge_id: "synthetic-server-rotation-challenge-02",
    challenge_expires_at: new Date(Date.now() + 60_000).toISOString(),
    indexedDBImpl: indexedDB,
  });
  assert.equal(bound.key_version, 2);
  const proofEnvelope = {
    protocol: "torro-bah-research-device-key-rotation-v1",
    purpose: "device_key_rotation",
    challenge_id: "synthetic-server-rotation-challenge-02",
    nonce: "synthetic-nonce-placeholder",
    user_id: rotationIdentity.user_id,
    vdc_id: rotationIdentity.vdc_id,
    device_registration_id: rotationIdentity.device_id,
    previous_key_version: 1,
    key_version: 2,
    signing_fingerprint: await researchPublicKeyFingerprint(cryptoImpl, bound.signingPublicJwk),
    agreement_fingerprint: await researchPublicKeyFingerprint(cryptoImpl, bound.agreementPublicJwk),
    issued_at: new Date().toISOString(),
    expires_at: new Date(Date.now() + 60_000).toISOString(),
  };
  const signature = await signResearchOfflineDeviceEnvelope({
    identity: { ...rotationIdentity, key_version: 2 },
    signedEnvelope: proofEnvelope,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  const verified = await verifyResearchP256Proof({
    cryptoImpl,
    publicJwk: bound.signingPublicJwk,
    expectedFingerprint: proofEnvelope.signing_fingerprint,
    signatureBase64Url: signature,
    signedEnvelope: proofEnvelope,
  });
  assert.equal(verified.verified, true);

  const transition = await readResearchOfflineKeyTransition({
    transition_id: candidate.transition_id, indexedDBImpl: indexedDB,
  });
  assert.equal(transition.state, "proof_pending");
  assert.equal(transition.key_version, 2);
  assert.equal(Object.hasOwn(transition, "signingPrivateKey"), false);
  assert.equal(await readResearchOfflineItem({
    identity: rotationIdentity,
    queue_item_id: oldQueue.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  }), JSON.stringify({ synthetic: "old-key-queue-preserved" }));

  const proofVerifiedState = await updateResearchOfflineKeyTransitionState({
    transition_id: candidate.transition_id, next_state: "proof_verified",
    indexedDBImpl: indexedDB,
  });
  assert.equal(proofVerifiedState.state, "proof_verified");
  assert.equal(Object.hasOwn(proofVerifiedState, "signingPrivateKey"), false);
  assert.equal(Object.hasOwn(proofVerifiedState, "agreementPrivateKey"), false);
  assert.equal(Object.hasOwn(proofVerifiedState, "kdfSalt"), false);
  const approvedState = await updateResearchOfflineKeyTransitionState({
    transition_id: candidate.transition_id, next_state: "approved",
    indexedDBImpl: indexedDB,
  });
  assert.equal(approvedState.state, "approved");
  assert.equal(Object.hasOwn(approvedState, "signingPrivateKey"), false);
  await assert.rejects(
    updateResearchOfflineKeyTransitionState({
      transition_id: candidate.transition_id, next_state: "proof_pending",
      indexedDBImpl: indexedDB,
    }),
    /OFFLINE_KEY_ROTATION_STATE_TRANSITION_INVALID/,
  );
  await assert.rejects(
    updateResearchOfflineKeyTransitionState({
      transition_id: candidate.transition_id, next_state: "activated",
      indexedDBImpl: indexedDB,
    }),
    /OFFLINE_KEY_ROTATION_STATE_TRANSITION_INVALID/,
  );

  // A live sync lease prevents migration from starting. Once released, the
  // transition freezes both source and successor queue operations.
  const lease = await acquireResearchOfflineQueueLease({
    identity: rotationIdentity,
    queue_item_id: oldQueue.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  assert(lease);
  await assert.rejects(
    migrateResearchOfflineQueue({
      identity: rotationIdentity,
      transition_id: candidate.transition_id,
      cryptoImpl,
      indexedDBImpl: indexedDB,
    }),
    /OFFLINE_QUEUE_SYNC_LEASES_STILL_ACTIVE/,
  );
  await releaseResearchOfflineQueueLease({
    identity: rotationIdentity,
    queue_item_id: oldQueue.queue_item_id,
    owner_token: lease.owner_token,
    indexedDBImpl: indexedDB,
  });

  // Simulate an interrupted browser session: persist one staged target, stop,
  // then resume the complete migration from its durable journal.
  const started = await beginResearchOfflineQueueMigration({
    identity: rotationIdentity,
    transition_id: candidate.transition_id,
    indexedDBImpl: indexedDB,
  });
  assert.equal(started.state, "migrating");
  const firstStage = await migrateResearchOfflineQueueItem({
    identity: rotationIdentity,
    transition_id: candidate.transition_id,
    queue_item_id: oldQueue.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  assert.equal(firstStage.state, "staged");
  const migrated = await migrateResearchOfflineQueue({
    identity: rotationIdentity,
    transition_id: candidate.transition_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  assert.equal(migrated.state, "migrated");
  assert.equal(migrated.migrated_count, 2);
  const successorIdentity = { ...rotationIdentity, key_version: 2 };
  assert.equal(await readResearchOfflineItem({
    identity: successorIdentity,
    queue_item_id: oldQueue.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  }), JSON.stringify({ synthetic: "old-key-queue-preserved" }));
  assert.equal(await readResearchOfflineItem({
    identity: successorIdentity,
    queue_item_id: secondOldQueue.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  }), JSON.stringify({ synthetic: "second-old-key-queue-preserved" }));
  const newQueue = await listResearchOfflineQueue({
    identity: successorIdentity, indexedDBImpl: indexedDB,
  });
  assert.equal(newQueue.length, 2);
  assert.deepEqual(newQueue.map((item) => item.status), ["migration_staged", "migration_staged"]);
  const oldQueueAfterMigration = await listResearchOfflineQueue({
    identity: rotationIdentity, indexedDBImpl: indexedDB,
  });
  assert.equal(oldQueueAfterMigration.length, 2);
  assert.deepEqual(oldQueueAfterMigration.map((item) => item.status), ["queued", "queued"]);
  // The source version remains readable and is not retired/deleted by local migration.
  assert.equal(await readResearchOfflineItem({
    identity: rotationIdentity,
    queue_item_id: oldQueue.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  }), JSON.stringify({ synthetic: "old-key-queue-preserved" }));

  const retriedItem = await migrateResearchOfflineQueueItem({
    identity: rotationIdentity,
    transition_id: candidate.transition_id,
    queue_item_id: oldQueue.queue_item_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  assert.equal(retriedItem.reused, true);
  const retriedMigration = await migrateResearchOfflineQueue({
    identity: rotationIdentity,
    transition_id: candidate.transition_id,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  assert.equal(retriedMigration.reused, true);

  await assert.rejects(
    enqueueResearchOfflineItem({
      identity: rotationIdentity,
      queue_item_id: "synthetic-old-version-new-queue",
      schema_version: 1,
      plaintext: "blocked during migration",
      cryptoImpl,
      indexedDBImpl: indexedDB,
    }),
    /OFFLINE_QUEUE_FROZEN_FOR_KEY_MIGRATION/,
  );
  await assert.rejects(
    enqueueResearchOfflineItem({
      identity: successorIdentity,
      queue_item_id: "synthetic-new-version-new-queue",
      schema_version: 1,
      plaintext: "blocked until activation",
      cryptoImpl,
      indexedDBImpl: indexedDB,
    }),
    /OFFLINE_QUEUE_FROZEN_FOR_KEY_MIGRATION/,
  );
});

test("missing device keys never silently replace keys while encrypted queue data remains", async () => {
  const lostIdentity = { ...identity, device_id: "synthetic-device-key-loss-001" };
  await initializeResearchOfflineDevice({
    identity: lostIdentity, cryptoImpl, indexedDBImpl: indexedDB,
  });
  await enqueueResearchOfflineItem({
    identity: lostIdentity,
    queue_item_id: "synthetic-key-loss-queue-0001",
    schema_version: 1,
    plaintext: JSON.stringify({ synthetic: "preserve ciphertext" }),
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });

  const db = await openResearchOfflineDatabase(indexedDB);
  try {
    const tx = db.transaction("device_key_versions", "readwrite");
    const done = new Promise((resolve, reject) => {
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
    tx.objectStore("device_key_versions").delete([lostIdentity.device_id, lostIdentity.key_version]);
    await done;
  } finally {
    db.close();
  }

  await assert.rejects(
    initializeResearchOfflineDevice({
      identity: lostIdentity, cryptoImpl, indexedDBImpl: indexedDB,
    }),
    /OFFLINE_DEVICE_KEYS_MISSING_QUEUE_UNRECOVERABLE/,
  );
  const queue = await listResearchOfflineQueue({
    identity: lostIdentity, indexedDBImpl: indexedDB,
  });
  assert.deepEqual(queue.map((item) => item.queue_item_id), [
    "synthetic-key-loss-queue-0001",
  ]);
  assert.equal(queue[0].status, "queued");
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


test("pending device keys bind to the server registration and sign the exact sync envelope", async () => {
  const localId = "local-pending-device-0001";
  const serverId = "server-approved-device-0001";
  const serverIdentity = { ...identity, device_id: serverId };
  const prepared = await prepareResearchOfflineDevice({
    identity,
    local_device_id: localId,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  assert.equal(prepared.signingPublicJwk.crv, "P-256");
  const bound = await bindResearchOfflineDeviceRegistration({
    identity: serverIdentity,
    local_device_id: localId,
    indexedDBImpl: indexedDB,
  });
  assert.equal(bound.device_id, serverId);
  const envelope = {
    protocol: "torro-bah-research-device-sync-v1",
    purpose: "response_batch_sync",
    challenge_id: "synthetic-challenge-0001",
    nonce: "synthetic-nonce",
    user_id: serverIdentity.user_id,
    vdc_id: serverIdentity.vdc_id,
    study_id: serverIdentity.study_id,
    assignment_id: serverIdentity.assignment_id,
    device_registration_id: serverId,
    interview_id: "synthetic-interview-0001",
    expected_revision: 1,
    batch_id: "synthetic-sync-batch-0001",
    payload_sha256: "a".repeat(64),
    issued_at: new Date().toISOString(),
    expires_at: new Date(Date.now() + 60000).toISOString(),
  };
  const signature = await signResearchOfflineDeviceEnvelope({
    identity: serverIdentity,
    signedEnvelope: envelope,
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  const fingerprint = await researchPublicKeyFingerprint(cryptoImpl, prepared.signingPublicJwk);
  const verified = await verifyResearchP256Proof({
    cryptoImpl,
    publicJwk: prepared.signingPublicJwk,
    expectedFingerprint: fingerprint,
    signatureBase64Url: signature,
    signedEnvelope: envelope,
  });
  assert.equal(verified.verified, true);
  await assert.rejects(
    signResearchOfflineDeviceEnvelope({
      identity: { ...serverIdentity, user_id: "other-user" },
      signedEnvelope: envelope,
      cryptoImpl,
      indexedDBImpl: indexedDB,
    }),
    /IDENTITY_MISMATCH/,
  );
});

test("accepted queue items retain a bound receipt and can only then be removed", async () => {
  const queueId = "synthetic-accepted-batch-0001";
  const answers = [{ question_id: "q1", answer_status: "answered", answer_value: "yes" }];
  const payload = {
    schema_version: 1, interview_id: "synthetic-interview-accepted-01",
    expected_revision: 1, answers,
  };
  const plaintext = JSON.stringify(payload);
  const digest = Array.from(new Uint8Array(await cryptoImpl.subtle.digest(
    "SHA-256", new TextEncoder().encode(canonicalizeResearchEnvelope(answers)),
  )), (byte) => byte.toString(16).padStart(2, "0")).join("");
  await enqueueResearchOfflineItem({
    identity, queue_item_id: queueId, schema_version: 1,
    plaintext, cryptoImpl, indexedDBImpl: indexedDB,
  });
  await updateResearchOfflineQueueStatus({
    identity, queue_item_id: queueId, status: "sending", indexedDBImpl: indexedDB,
  });
  const receipt = {
    receipt_version: 1, challenge_id: "synthetic-challenge-accepted-01",
    batch_id: queueId, interview_id: payload.interview_id,
    device_id: identity.device_id, saved_count: answers.length, previous_revision: 1,
    new_revision: 2, payload_sha256: digest,
    accepted_at: new Date().toISOString(), status: "accepted",
  };
  let serverReceipt = receipt;
  await assert.rejects(
    updateResearchOfflineQueueStatus({
      identity, queue_item_id: queueId, status: "accepted",
      receipt: { ...receipt, device_id: "another-device" }, indexedDBImpl: indexedDB,
    }),
    /RECEIPT_BINDING_INVALID/,
  );
  await assert.rejects(
    updateResearchOfflineQueueStatus({
      identity, queue_item_id: queueId, status: "accepted",
      receipt: { ...receipt, payload_sha256: "not-a-digest" }, indexedDBImpl: indexedDB,
    }),
    /RECEIPT_DIGEST_BINDING_INVALID/,
  );
  await assert.rejects(
    updateResearchOfflineQueueStatus({
      identity, queue_item_id: queueId, status: "accepted",
      receipt: { ...receipt, new_revision: 99 }, indexedDBImpl: indexedDB,
    }),
    /RECEIPT_REVISION_BINDING_INVALID/,
  );
  await updateResearchOfflineQueueStatus({
    identity, queue_item_id: queueId, status: "accepted", receipt, indexedDBImpl: indexedDB,
  });
  const listed = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.equal(listed.find((row) => row.queue_item_id === queueId).status, "accepted");
  const tamperDb = await openResearchOfflineDatabase(indexedDB);
  try {
    const tx = tamperDb.transaction("queue_item_versions", "readwrite");
    const done = new Promise((resolve, reject) => {
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
    const store = tx.objectStore("queue_item_versions");
    const row = await new Promise((resolve, reject) => {
      const request = store.get([queueId, identity.key_version]);
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
    row.receipt.payload_sha256 = "c".repeat(64);
    serverReceipt = { ...receipt, payload_sha256: "c".repeat(64) };
    store.put(row);
    await done;
  } finally {
    tamperDb.close();
  }
  await assert.rejects(
    removeAcceptedResearchOfflineItem({ identity, queue_item_id: queueId, cryptoImpl, indexedDBImpl: indexedDB, verifyServerReceipt: async () => ({ status: "verified", receipt: serverReceipt }) }),
    /RECEIPT_DIGEST_BINDING_INVALID/,
  );
  const repairDb = await openResearchOfflineDatabase(indexedDB);
  try {
    const tx = repairDb.transaction("queue_item_versions", "readwrite");
    const done = new Promise((resolve, reject) => {
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
    const store = tx.objectStore("queue_item_versions");
    const row = await new Promise((resolve, reject) => {
      const request = store.get([queueId, identity.key_version]);
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
    row.receipt = receipt;
    serverReceipt = receipt;
    store.put(row);
    await done;
  } finally {
    repairDb.close();
  }
  const removed = await removeAcceptedResearchOfflineItem({
    identity, queue_item_id: queueId, cryptoImpl, indexedDBImpl: indexedDB,
    verifyServerReceipt: async () => ({ status: "verified", receipt: serverReceipt }),
  });
  assert.equal(removed.removed, true);
  const after = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.equal(after.some((row) => row.queue_item_id === queueId), false);
});

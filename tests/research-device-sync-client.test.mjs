import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { IDBFactory, indexedDB } from "fake-indexeddb";
import {
  enqueueResearchOfflineItem,
  initializeResearchOfflineDevice,
  listResearchOfflineQueue,
  openResearchOfflineDatabase,
  acquireResearchOfflineQueueLease,
  releaseResearchOfflineQueueLease,
} from "../preview/research-offline-queue.mjs";
import {
  canonicalizeResearchEnvelope,
  researchPublicKeyFingerprint,
  verifyResearchP256Proof,
  generateResearchDeviceKeyPairs,
} from "../preview/research-device-crypto.mjs";
import { syncResearchOfflineQueueItem } from "../preview/research-device-sync.mjs";

const cryptoImpl = webcrypto;
const identity = {
  user_id: "synthetic-sync-user",
  vdc_id: "synthetic-sync-vdc",
  study_id: "synthetic-sync-study",
  assignment_id: "synthetic-sync-assignment",
  device_id: "synthetic-sync-device-0001",
  key_version: 1,
};
const queueItemId = "e3000000-0000-4000-8000-000000000001";
const interviewId = "e3000000-0000-4000-8000-000000000002";
const answers = [{
  question_id: "synthetic_question_1",
  answer_status: "answered",
  answer_value: true,
}];
const payload = {
  schema_version: 1,
  interview_id: interviewId,
  expected_revision: 1,
  answers,
};

function toHex(value) {
  return [...new Uint8Array(value)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

async function createFixture({ loseFirstReceipt = false, challengeError = null, acceptError = null, alterReceiptChallenge = false, challengeGate = null, receiptVerifyError = null } = {}) {
  const keys = await initializeResearchOfflineDevice({
    identity, cryptoImpl, indexedDBImpl: indexedDB,
  });
  await enqueueResearchOfflineItem({
    identity,
    queue_item_id: queueItemId,
    schema_version: 1,
    plaintext: JSON.stringify(payload),
    cryptoImpl,
    indexedDBImpl: indexedDB,
  });
  const digest = toHex(await cryptoImpl.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(canonicalizeResearchEnvelope(answers)),
  ));
  const fingerprint = await researchPublicKeyFingerprint(cryptoImpl, keys.signingPublicJwk);
  let receipt = null;
  let challengeCalls = 0;
  let acceptCalls = 0;
  const envelope = {
    protocol: "torro-bah-research-device-sync-v1",
    purpose: "response_batch_sync",
    key_version: identity.key_version,
    challenge_id: "e3000000-0000-4000-8000-000000000003",
    nonce: "c3ludGhldGljLW5vbmNl",
    user_id: identity.user_id,
    vdc_id: identity.vdc_id,
    study_id: identity.study_id,
    assignment_id: identity.assignment_id,
    device_registration_id: identity.device_id,
    interview_id: interviewId,
    expected_revision: 1,
    batch_id: queueItemId,
    payload_sha256: digest,
    issued_at: new Date().toISOString(),
    expires_at: new Date(Date.now() + 60000).toISOString(),
  };
  const client = {
    functions: {
      invoke: async (name, options = {}) => {
        if (name === "research-device-gateway/sync/challenge") {
          challengeCalls += 1;
          if (challengeError) {
            return { data: null, error: { message: challengeError } };
          }
          assert.equal(options.body.batch_id, queueItemId);
          assert.equal(options.body.interview_id, interviewId);
          if (challengeGate) await challengeGate();
          assert.deepEqual(options.body.answers, answers);
          return {
            data: {
              challenge_id: envelope.challenge_id,
              signed_envelope: envelope,
              status: "challenge_issued",
            },
            error: null,
          };
        }
        if (name === "research-device-gateway/sync/accept") {
          acceptCalls += 1;
          assert.equal(options.body.challenge_id, envelope.challenge_id);
          if (acceptError) return { data: null, error: { message: acceptError } };
          const valid = await verifyResearchP256Proof({
            cryptoImpl,
            publicJwk: keys.signingPublicJwk,
            expectedFingerprint: fingerprint,
            signatureBase64Url: options.body.signature,
            signedEnvelope: envelope,
          });
          assert.equal(valid.publicKeyFingerprint, fingerprint);
          receipt = {
            receipt_version: 1,
            status: "accepted",
            challenge_id: alterReceiptChallenge ? "e3000000-0000-4000-8000-000000000099" : envelope.challenge_id,
            batch_id: queueItemId,
            interview_id: interviewId,
            device_id: identity.device_id,
            saved_count: answers.length,
            previous_revision: 1,
            new_revision: 2,
            payload_sha256: digest,
            accepted_at: new Date().toISOString(),
          };
          if (loseFirstReceipt && acceptCalls === 1) {
            return { data: null, error: { message: "NETWORK_CONNECTION_LOST_AFTER_SERVER_ACCEPT" } };
          }
          return { data: receipt, error: null };
        }
        if (name === "research-device-gateway/sync/receipt/verify") {
          if (receiptVerifyError) return { data: null, error: { message: receiptVerifyError } };
          if (!receipt) return { data: null, error: { message: "SYNC_RECEIPT_NOT_FOUND" } };
          assert.equal(options.body.device_id, identity.device_id);
          assert.equal(options.body.batch_id, queueItemId);
          return { data: { status: "verified", receipt }, error: null };
        }
        return { data: null, error: { message: "UNEXPECTED_GATEWAY_ROUTE" } };
      },
    },
    from: (table) => {
      assert.equal(table, "research_device_sync_batches");
      const filters = {};
      const query = {
        select() { return this; },
        eq(key, value) { filters[key] = value; return this; },
        maybeSingle: async () => {
          if (!receipt) return { data: null, error: null };
          assert.equal(filters.device_registration_id, identity.device_id);
          assert.equal(filters.user_id, identity.user_id);
          assert.equal(filters.batch_id, queueItemId);
          return {
            data: {
              batch_id: queueItemId,
              payload_sha256: "\\x" + digest,
              receipt_data: receipt,
            },
            error: null,
          };
        },
      };
      return query;
    },
  };
  return { client, receipt: () => receipt, calls: () => ({ challengeCalls, acceptCalls }) };
}

test("IndexedDB v1 device keys and queue records survive the additive v3 versioned-key upgrade", async () => {
  const databaseName = "torro-bah-research-offline-v1";
  const legacyQueueItemId = "f3000000-0000-4000-8000-000000000001";
  const legacyDeviceId = "synthetic-legacy-device-0001";
  await new Promise((resolve, reject) => {
    const request = indexedDB.deleteDatabase(databaseName);
    request.onsuccess = resolve;
    request.onerror = () => reject(request.error);
    request.onblocked = () => reject(new Error("TEST_DATABASE_DELETE_BLOCKED"));
  });
  const legacyDb = await new Promise((resolve, reject) => {
    const request = indexedDB.open(databaseName, 1);
    request.onupgradeneeded = () => {
      const db = request.result;
      db.createObjectStore("device_keys", { keyPath: "device_id" });
      const queue = db.createObjectStore("queue_items", { keyPath: "queue_item_id" });
      queue.createIndex("by_device_created", ["device_id", "created_at"], { unique: false });
      queue.createIndex("by_device_status", ["device_id", "status"], { unique: false });
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  const legacyKeys = await generateResearchDeviceKeyPairs(cryptoImpl);
  const legacyDeviceRecord = {
    device_id: legacyDeviceId,
    user_id: identity.user_id,
    vdc_id: identity.vdc_id,
    study_id: identity.study_id,
    assignment_id: identity.assignment_id,
    key_version: 1,
    agreementPrivateKey: legacyKeys.agreementPrivateKey,
    signingPrivateKey: legacyKeys.signingPrivateKey,
    agreementPublicJwk: legacyKeys.agreementPublicJwk,
    signingPublicJwk: legacyKeys.signingPublicJwk,
    kdfSalt: cryptoImpl.getRandomValues(new Uint8Array(32)),
    created_at: new Date(0).toISOString(),
  };
  const legacyRecord = {
    queue_item_id: legacyQueueItemId,
    device_id: legacyDeviceId,
    user_id: identity.user_id,
    vdc_id: identity.vdc_id,
    study_id: identity.study_id,
    assignment_id: identity.assignment_id,
    key_version: identity.key_version,
    status: "queued",
    ciphertext: "synthetic-ciphertext",
    created_at: new Date(0).toISOString(),
  };
  await new Promise((resolve, reject) => {
    const tx = legacyDb.transaction(["device_keys", "queue_items"], "readwrite");
    tx.objectStore("device_keys").add(legacyDeviceRecord);
    tx.objectStore("queue_items").add(legacyRecord);
    tx.oncomplete = resolve;
    tx.onerror = () => reject(tx.error);
    tx.onabort = () => reject(tx.error);
  });
  legacyDb.close();

  const upgraded = await openResearchOfflineDatabase(indexedDB);
  try {
    assert.equal(upgraded.version, 5);
    assert(upgraded.objectStoreNames.contains("sync_leases"));
    assert(upgraded.objectStoreNames.contains("queue_migration_items"));
    assert(upgraded.objectStoreNames.contains("queue_item_versions"));
    assert(upgraded.objectStoreNames.contains("device_key_versions"));
    assert(upgraded.objectStoreNames.contains("device_key_transitions"));
    const keyTx = upgraded.transaction(["device_key_versions"], "readonly");
    const migratedKey = await new Promise((resolve, reject) => {
      const request = keyTx.objectStore("device_key_versions").get([legacyDeviceId, 1]);
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
    assert.equal(migratedKey.signingPrivateKey.extractable, false);
    assert.equal(migratedKey.agreementPrivateKey.extractable, false);
    assert.deepEqual(migratedKey.signingPublicJwk, legacyKeys.signingPublicJwk);
    const tx = upgraded.transaction(["queue_item_versions", "queue_items"], "readonly");
    const record = await new Promise((resolve, reject) => {
      const request = tx.objectStore("queue_item_versions").get([legacyQueueItemId, 1]);
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
    assert.equal(record.ciphertext, "synthetic-ciphertext");
    assert.equal(record.status, "queued");
    const retainedLegacy = await new Promise((resolve, reject) => {
      const request = tx.objectStore("queue_items").get(legacyQueueItemId);
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
    assert.equal(retainedLegacy.ciphertext, "synthetic-ciphertext");
  } finally {
    upgraded.close();
  }
});

test("expired leases can be reclaimed and stale owners cannot release a successor lease", async () => {
  const first = await acquireResearchOfflineQueueLease({
    identity, queue_item_id: queueItemId, cryptoImpl, indexedDBImpl: indexedDB,
    now: 1000, leaseDurationMs: 30_000,
  });
  assert(first);
  assert.equal(await acquireResearchOfflineQueueLease({
    identity, queue_item_id: queueItemId, cryptoImpl, indexedDBImpl: indexedDB,
    now: 2000, leaseDurationMs: 30_000,
  }), null);

  const successor = await acquireResearchOfflineQueueLease({
    identity, queue_item_id: queueItemId, cryptoImpl, indexedDBImpl: indexedDB,
    now: 31_001, leaseDurationMs: 30_000,
  });
  assert(successor);
  assert.notEqual(successor.owner_token, first.owner_token);

  await releaseResearchOfflineQueueLease({
    identity, queue_item_id: queueItemId, owner_token: first.owner_token,
    indexedDBImpl: indexedDB,
  });
  assert.equal(await acquireResearchOfflineQueueLease({
    identity, queue_item_id: queueItemId, cryptoImpl, indexedDBImpl: indexedDB,
    now: 31_002, leaseDurationMs: 30_000,
  }), null);

  await releaseResearchOfflineQueueLease({
    identity, queue_item_id: queueItemId, owner_token: successor.owner_token,
    indexedDBImpl: indexedDB,
  });
  const afterRelease = await acquireResearchOfflineQueueLease({
    identity, queue_item_id: queueItemId, cryptoImpl, indexedDBImpl: indexedDB,
    now: 31_003, leaseDurationMs: 30_000,
  });
  assert(afterRelease);
  await releaseResearchOfflineQueueLease({
    identity, queue_item_id: queueItemId, owner_token: afterRelease.owner_token,
    indexedDBImpl: indexedDB,
  });
});

test("concurrent sync attempts for one queue item are serialized across IndexedDB connections", async () => {
  let releaseChallenge;
  let markChallengeStarted;
  const challengeStarted = new Promise((resolve) => { markChallengeStarted = resolve; });
  const challengeGate = () => {
    markChallengeStarted();
    return new Promise((resolve) => { releaseChallenge = resolve; });
  };
  const fixture = await createFixture({ challengeGate });
  const firstSync = syncResearchOfflineQueueItem({
    client: fixture.client, identity, queue_item_id: queueItemId,
    cryptoImpl, indexedDBImpl: indexedDB,
  });
  await challengeStarted;
  try {
    await assert.rejects(
      syncResearchOfflineQueueItem({
        client: fixture.client, identity, queue_item_id: queueItemId,
        cryptoImpl, indexedDBImpl: indexedDB,
      }),
      /QUEUE_ITEM_SYNC_IN_PROGRESS/,
    );
  } finally {
    releaseChallenge();
  }
  const result = await firstSync;
  assert.equal(result.status, "accepted");
  assert.deepEqual(fixture.calls(), { challengeCalls: 1, acceptCalls: 1 });
  assert.deepEqual(await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB }), []);
});

test("signed offline sync verifies the server receipt before deleting ciphertext", async () => {
  const fixture = await createFixture();
  const result = await syncResearchOfflineQueueItem({
    client: fixture.client, identity, queue_item_id: queueItemId,
    cryptoImpl, indexedDBImpl: indexedDB,
  });
  assert.equal(result.status, "accepted");
  assert.equal(result.batch_id, queueItemId);
  assert.deepEqual(fixture.calls(), { challengeCalls: 1, acceptCalls: 1 });
  assert.deepEqual(await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB }), []);
});

test("accepted ciphertext is retained when authoritative receipt verification is unavailable", async () => {
  const fixture = await createFixture({ receiptVerifyError: "SYNC_RECEIPT_SERVER_UNAVAILABLE" });
  await assert.rejects(
    syncResearchOfflineQueueItem({
      client: fixture.client, identity, queue_item_id: queueItemId,
      cryptoImpl, indexedDBImpl: indexedDB,
    }),
    /SYNC_RECEIPT_SERVER_UNAVAILABLE/,
  );
  const remaining = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.equal(remaining.length, 1);
  assert.equal(remaining[0].status, "accepted");
  assert.deepEqual(fixture.calls(), { challengeCalls: 1, acceptCalls: 1 });
  // The test proves retention during verification failure, then clears only
  // its synthetic fixture so later cases can reuse the same queue identifier.
  const db = await openResearchOfflineDatabase(indexedDB);
  try {
    await new Promise((resolve, reject) => {
      const tx = db.transaction("queue_item_versions", "readwrite");
      tx.objectStore("queue_item_versions").delete([queueItemId, identity.key_version]);
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
  } finally {
    db.close();
  }
});

test("a receipt bound to a different challenge is rejected and ciphertext is preserved", async () => {
  const fixture = await createFixture({ alterReceiptChallenge: true });
  await assert.rejects(
    syncResearchOfflineQueueItem({
      client: fixture.client, identity, queue_item_id: queueItemId,
      cryptoImpl, indexedDBImpl: indexedDB,
    }),
    /SYNC_RECEIPT_CHALLENGE_BINDING_INVALID/,
  );
  const remaining = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.equal(remaining.length, 1);
  assert.equal(remaining[0].status, "conflict");
  assert.equal(remaining[0].last_error_code, "SYNC_RECEIPT_CHALLENGE_BINDING_INVALID");
  assert.deepEqual(fixture.calls(), { challengeCalls: 1, acceptCalls: 1 });
  // Remove this deliberately quarantined fixture so it cannot contaminate
  // later tests that intentionally reuse the same synthetic queue identifier.
  const db = await openResearchOfflineDatabase(indexedDB);
  try {
    await new Promise((resolve, reject) => {
      const tx = db.transaction("queue_item_versions", "readwrite");
      tx.objectStore("queue_item_versions").delete([queueItemId, identity.key_version]);
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
  } finally {
    db.close();
  }
});

test("a lost HTTP receipt is recovered from the durable server batch without resending", async () => {
  const fixture = await createFixture({ loseFirstReceipt: true });
  await assert.rejects(
    syncResearchOfflineQueueItem({
      client: fixture.client, identity, queue_item_id: queueItemId,
      cryptoImpl, indexedDBImpl: indexedDB,
    }),
    /NETWORK_CONNECTION_LOST_AFTER_SERVER_ACCEPT/,
  );
  const queuedAfterLostReceipt = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.equal(queuedAfterLostReceipt[0].status, "retryable_failure");

  const result = await syncResearchOfflineQueueItem({
    client: fixture.client, identity, queue_item_id: queueItemId,
    cryptoImpl, indexedDBImpl: indexedDB,
  });
  assert.equal(result.status, "accepted");
  assert.deepEqual(fixture.calls(), { challengeCalls: 1, acceptCalls: 1 });
  assert.deepEqual(await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB }), []);
});


test("permission revoked after challenge issuance quarantines the batch without deleting ciphertext", async () => {
  const fixture = await createFixture({
    acceptError: "ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED",
  });
  await assert.rejects(
    syncResearchOfflineQueueItem({
      client: fixture.client, identity, queue_item_id: queueItemId,
      cryptoImpl, indexedDBImpl: indexedDB,
    }),
    /ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED/,
  );
  const remaining = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.equal(remaining.length, 1);
  assert.equal(remaining[0].status, "conflict");
  assert.equal(remaining[0].last_error_code, "ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED");
  assert.deepEqual(fixture.calls(), { challengeCalls: 1, acceptCalls: 1 });

  const db = await openResearchOfflineDatabase(indexedDB);
  try {
    await new Promise((resolve, reject) => {
      const tx = db.transaction("queue_item_versions", "readwrite");
      tx.objectStore("queue_item_versions").delete([queueItemId, identity.key_version]);
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
  } finally {
    db.close();
  }
});

test("a stale interview revision is quarantined for human conflict review and never auto-retried", async () => {
  const fixture = await createFixture({ challengeError: "SYNC_REVISION_CONFLICT" });
  await assert.rejects(
    syncResearchOfflineQueueItem({
      client: fixture.client, identity, queue_item_id: queueItemId,
      cryptoImpl, indexedDBImpl: indexedDB,
    }),
    /SYNC_REVISION_CONFLICT/,
  );

  const conflicted = await listResearchOfflineQueue({ identity, indexedDBImpl: indexedDB });
  assert.equal(conflicted.length, 1);
  assert.equal(conflicted[0].status, "conflict");
  assert.equal(conflicted[0].last_error_code, "SYNC_REVISION_CONFLICT");
  assert.deepEqual(fixture.calls(), { challengeCalls: 1, acceptCalls: 0 });

  await assert.rejects(
    syncResearchOfflineQueueItem({
      client: fixture.client, identity, queue_item_id: queueItemId,
      cryptoImpl, indexedDBImpl: indexedDB,
    }),
    /QUEUE_ITEM_REQUIRES_CONFLICT_REVIEW/,
  );
  assert.deepEqual(fixture.calls(), { challengeCalls: 1, acceptCalls: 0 });
});


test("blocked IndexedDB upgrades fail clearly and current connections close on versionchange", async () => {
  const isolatedIndexedDB = new IDBFactory();
  const databaseName = "torro-bah-research-offline-v1";
  const legacyDb = await new Promise((resolve, reject) => {
    const request = isolatedIndexedDB.open(databaseName, 1);
    request.onupgradeneeded = () => {
      const db = request.result;
      db.createObjectStore("device_keys", { keyPath: "device_id" });
      const queue = db.createObjectStore("queue_items", { keyPath: "queue_item_id" });
      queue.createIndex("by_device_created", ["device_id", "created_at"], { unique: false });
      queue.createIndex("by_device_status", ["device_id", "status"], { unique: false });
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });

  await assert.rejects(
    openResearchOfflineDatabase(isolatedIndexedDB),
    /INDEXEDDB_UPGRADE_BLOCKED_RELOAD_OLDER_TABS/,
  );
  legacyDb.close();
  await new Promise((resolve) => setTimeout(resolve, 0));

  const currentDb = await openResearchOfflineDatabase(isolatedIndexedDB);
  assert.equal(currentDb.version, 5);
  const versionSix = await new Promise((resolve, reject) => {
    const request = isolatedIndexedDB.open(databaseName, 6);
    request.onupgradeneeded = () => request.result.createObjectStore("versionchange_probe");
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
    request.onblocked = () => reject(new Error("CURRENT_CONNECTION_DID_NOT_CLOSE_ON_VERSIONCHANGE"));
  });
  assert.equal(versionSix.version, 6);
  versionSix.close();
});

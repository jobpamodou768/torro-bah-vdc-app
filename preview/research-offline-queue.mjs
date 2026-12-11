import {
  decryptResearchQueueItem,
  deriveResearchQueueEncryptionKey,
  encryptResearchQueueItem,
  generateResearchDeviceKeyPairs,
  canonicalizeResearchEnvelope,
  encodeResearchSignatureBase64Url,
} from "./research-device-crypto.mjs";

const DATABASE_NAME = "torro-bah-research-offline-v1";
const DATABASE_VERSION = 5;
const DEVICE_STORE = "device_keys"; // retained as the v1/v2 migration source
const KEY_VERSION_STORE = "device_key_versions";
const TRANSITION_STORE = "device_key_transitions";
const QUEUE_MIGRATION_STORE = "queue_migration_items";
const LEGACY_QUEUE_STORE = "queue_items";
const QUEUE_STORE = "queue_item_versions";
const LEASE_STORE = "sync_leases";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function requestResult(request) {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error ?? new Error("INDEXEDDB_REQUEST_FAILED"));
  });
}

function transactionDone(transaction) {
  return new Promise((resolve, reject) => {
    transaction.oncomplete = () => resolve();
    transaction.onerror = () => reject(transaction.error ?? new Error("INDEXEDDB_TRANSACTION_FAILED"));
    transaction.onabort = () => reject(transaction.error ?? new Error("INDEXEDDB_TRANSACTION_ABORTED"));
  });
}

function validateStoredAcceptanceReceipt(receipt, binding, queueItemId) {
  assert(receipt && receipt.receipt_version === 1 && receipt.status === "accepted",
    "SYNC_RECEIPT_STATUS_INVALID");
  assert(receipt.batch_id === queueItemId && receipt.device_id === binding.device_id,
    "SYNC_RECEIPT_BINDING_INVALID");
  assert(typeof receipt.challenge_id === "string" && receipt.challenge_id.length > 0
    && typeof receipt.interview_id === "string" && receipt.interview_id.length > 0,
  "SYNC_RECEIPT_SCOPE_BINDING_INVALID");
  assert(Number.isSafeInteger(receipt.saved_count) && receipt.saved_count > 0,
    "SYNC_RECEIPT_COUNT_INVALID");
  assert(Number.isSafeInteger(receipt.previous_revision) && receipt.previous_revision >= 1
    && Number.isSafeInteger(receipt.new_revision)
    && receipt.new_revision === receipt.previous_revision + 1,
  "SYNC_RECEIPT_REVISION_BINDING_INVALID");
  assert(typeof receipt.payload_sha256 === "string" && /^[a-f0-9]{64}$/i.test(receipt.payload_sha256),
    "SYNC_RECEIPT_DIGEST_BINDING_INVALID");
  assert(typeof receipt.accepted_at === "string" && Number.isFinite(Date.parse(receipt.accepted_at)),
    "SYNC_RECEIPT_TIMESTAMP_INVALID");
  return true;
}

export async function openResearchOfflineDatabase(indexedDBImpl = globalThis.indexedDB) {
  assert(indexedDBImpl, "INDEXEDDB_UNAVAILABLE");
  const request = indexedDBImpl.open(DATABASE_NAME, DATABASE_VERSION);
  const db = await new Promise((resolve, reject) => {
    let settled = false;
    request.onupgradeneeded = () => {
      const upgradingDb = request.result;
      const upgradeTx = request.transaction;
      if (!upgradingDb.objectStoreNames.contains(DEVICE_STORE)) {
        upgradingDb.createObjectStore(DEVICE_STORE, { keyPath: "device_id" });
      }
      if (!upgradingDb.objectStoreNames.contains(LEGACY_QUEUE_STORE)) {
        const legacyQueue = upgradingDb.createObjectStore(
          LEGACY_QUEUE_STORE, { keyPath: "queue_item_id" },
        );
        legacyQueue.createIndex("by_device_created", ["device_id", "created_at"], { unique: false });
        legacyQueue.createIndex("by_device_status", ["device_id", "status"], { unique: false });
      }
      if (!upgradingDb.objectStoreNames.contains(QUEUE_STORE)) {
        const versionedQueue = upgradingDb.createObjectStore(
          QUEUE_STORE, { keyPath: ["queue_item_id", "key_version"] },
        );
        versionedQueue.createIndex("by_device_created", ["device_id", "created_at"], { unique: false });
        versionedQueue.createIndex("by_device_status", ["device_id", "status"], { unique: false });
        versionedQueue.createIndex(
          "by_device_version_created", ["device_id", "key_version", "created_at"], { unique: false },
        );
        const cursorRequest = upgradeTx.objectStore(LEGACY_QUEUE_STORE).openCursor();
        cursorRequest.onsuccess = () => {
          const cursor = cursorRequest.result;
          if (!cursor) return;
          const legacy = cursor.value;
          if (!Number.isSafeInteger(legacy.key_version) || legacy.key_version < 1
            || typeof legacy.queue_item_id !== "string"
            || legacy.queue_item_id !== cursor.primaryKey) {
            upgradeTx.abort();
            return;
          }
          versionedQueue.put(legacy);
          cursor.continue();
        };
        cursorRequest.onerror = () => upgradeTx.abort();
      }
      if (!upgradingDb.objectStoreNames.contains(LEASE_STORE)) {
        upgradingDb.createObjectStore(LEASE_STORE, { keyPath: "queue_item_id" });
      }
      if (!upgradingDb.objectStoreNames.contains(KEY_VERSION_STORE)) {
        const versioned = upgradingDb.createObjectStore(
          KEY_VERSION_STORE, { keyPath: ["device_id", "key_version"] },
        );
        // Preserve the legacy key record and copy it transactionally into the
        // versioned store. The old row is retained until verified retirement.
        if (upgradingDb.objectStoreNames.contains(DEVICE_STORE)) {
          const cursorRequest = upgradeTx.objectStore(DEVICE_STORE).openCursor();
          cursorRequest.onsuccess = () => {
            const cursor = cursorRequest.result;
            if (!cursor) return;
            const legacy = cursor.value;
            if (!Number.isSafeInteger(legacy.key_version) || legacy.key_version < 1
              || legacy.device_id !== cursor.primaryKey) {
              upgradeTx.abort();
              return;
            }
            versioned.put(legacy);
            cursor.continue();
          };
          cursorRequest.onerror = () => upgradeTx.abort();
        }
      }
      if (!upgradingDb.objectStoreNames.contains(TRANSITION_STORE)) {
        upgradingDb.createObjectStore(TRANSITION_STORE, { keyPath: "transition_id" });
      }
      if (!upgradingDb.objectStoreNames.contains(QUEUE_MIGRATION_STORE)) {
        upgradingDb.createObjectStore(
          QUEUE_MIGRATION_STORE, { keyPath: ["transition_id", "queue_item_id"] },
        );
      }
    };
    request.onblocked = () => {
      if (settled) return;
      settled = true;
      reject(new Error("INDEXEDDB_UPGRADE_BLOCKED_RELOAD_OLDER_TABS"));
    };
    request.onerror = () => {
      if (settled) return;
      settled = true;
      reject(request.error ?? new Error("INDEXEDDB_OPEN_FAILED"));
    };
    request.onsuccess = () => {
      const openedDb = request.result;
      // If an older connection blocked this upgrade, the caller has already
      // received a clear fail-closed error. Close any late success so it
      // cannot become an untracked connection in the background.
      if (settled) {
        openedDb.close();
        return;
      }
      settled = true;
      openedDb.onversionchange = () => openedDb.close();
      resolve(openedDb);
    };
  });
  assert(db.objectStoreNames.contains(DEVICE_STORE)
    && db.objectStoreNames.contains(KEY_VERSION_STORE)
    && db.objectStoreNames.contains(TRANSITION_STORE)
    && db.objectStoreNames.contains(LEGACY_QUEUE_STORE)
    && db.objectStoreNames.contains(QUEUE_STORE)
    && db.objectStoreNames.contains(LEASE_STORE), "INDEXEDDB_SCHEMA_INVALID");
  return db;
}

function identityFields(identity) {
  const fields = [
    "user_id", "vdc_id", "study_id", "assignment_id", "device_id", "key_version",
  ];
  for (const field of fields) {
    assert(identity?.[field] !== undefined && identity[field] !== null
      && String(identity[field]).length > 0, "OFFLINE_DEVICE_IDENTITY_INCOMPLETE");
  }
  assert(Number.isSafeInteger(identity.key_version) && identity.key_version > 0,
    "OFFLINE_KEY_VERSION_INVALID");
  return Object.fromEntries(fields.map((field) => [field, identity[field]]));
}

function sameIdentity(record, identity) {
  return ["user_id", "vdc_id", "study_id", "assignment_id", "device_id", "key_version"]
    .every((field) => record[field] === identity[field]);
}

function sameIdentityScope(record, identity) {
  return Boolean(record) && ["user_id", "vdc_id", "study_id", "assignment_id", "device_id"]
    .every((field) => record[field] === identity[field]);
}

function normalizeLegacyQueueRecord(record) {
  return {
    ...record,
    key_version: Number.isSafeInteger(record.key_version) ? record.key_version : 1,
    status: record.status ?? "queued",
    attempt_count: record.attempt_count ?? 0,
    last_error_code: record.last_error_code ?? null,
    receipt: record.receipt ?? null,
  };
}

function assertQueueNotFrozen(transitions, binding) {
  const frozen = transitions.some((transition) => {
    if (transition.device_id !== binding.device_id) return false;
    const sourceFrozen = transition.old_key_version === binding.key_version
      && ["migrating", "migrated", "activated", "retired"].includes(transition.state);
    const successorFrozen = transition.key_version === binding.key_version
      && ["candidate_keys_created", "proof_pending", "proof_verified", "approved",
        "migrating", "migrated", "aborted"].includes(transition.state);
    return sourceFrozen || successorFrozen;
  });
  assert(!frozen, "OFFLINE_QUEUE_FROZEN_FOR_KEY_MIGRATION");
}

async function readDeviceRecord(db, deviceId, keyVersion) {
  assert(Number.isSafeInteger(keyVersion) && keyVersion > 0, "OFFLINE_KEY_VERSION_INVALID");
  const tx = db.transaction(KEY_VERSION_STORE, "readonly");
  const done = transactionDone(tx);
  const record = await requestResult(
    tx.objectStore(KEY_VERSION_STORE).get([deviceId, keyVersion]),
  );
  await done;
  return record;
}

async function hasQueuedItemsForDeviceVersion(db, deviceId, keyVersion) {
  const tx = db.transaction(QUEUE_STORE, "readonly");
  const done = transactionDone(tx);
  const records = await requestResult(tx.objectStore(QUEUE_STORE).getAll());
  await done;
  return records.some((record) => record.device_id === deviceId && record.key_version === keyVersion);
}

export async function initializeResearchOfflineDevice({
  identity,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  assert(cryptoImpl?.subtle && cryptoImpl?.getRandomValues, "WEBCRYPTO_UNAVAILABLE");
  const binding = identityFields(identity);
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const existing = await readDeviceRecord(db, binding.device_id, binding.key_version);
    if (existing) {
      assert(sameIdentity(existing, binding), "OFFLINE_DEVICE_IDENTITY_MISMATCH");
      assert(existing.agreementPrivateKey?.extractable === false
        && existing.signingPrivateKey?.extractable === false,
      "OFFLINE_PRIVATE_KEY_STORAGE_INVALID");
      return {
        signingPublicJwk: existing.signingPublicJwk,
        agreementPublicJwk: existing.agreementPublicJwk,
        reused: true,
      };
    }

    // Never silently mint replacement keys when ciphertext still depends on
    // the missing device key. A replacement identity needs explicit recovery
    // and must not make old queue records appear recoverable.
    assert(!(await hasQueuedItemsForDeviceVersion(db, binding.device_id, binding.key_version)),
      "OFFLINE_DEVICE_KEYS_MISSING_QUEUE_UNRECOVERABLE");

    const keys = await generateResearchDeviceKeyPairs(cryptoImpl);
    const record = {
      ...binding,
      agreementPrivateKey: keys.agreementPrivateKey,
      signingPrivateKey: keys.signingPrivateKey,
      agreementPublicJwk: keys.agreementPublicJwk,
      signingPublicJwk: keys.signingPublicJwk,
      kdfSalt: cryptoImpl.getRandomValues(new Uint8Array(32)),
      created_at: new Date().toISOString(),
    };
    const tx = db.transaction(KEY_VERSION_STORE, "readwrite");
    const done = transactionDone(tx);
    tx.objectStore(KEY_VERSION_STORE).add(record);
    await done;
    return {
      signingPublicJwk: keys.signingPublicJwk,
      agreementPublicJwk: keys.agreementPublicJwk,
      reused: false,
    };
  } finally {
    db.close();
  }
}


export async function prepareResearchOfflineDevice({
  identity,
  local_device_id,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  assert(typeof local_device_id === "string" && local_device_id.length >= 8
    && local_device_id.length <= 100, "LOCAL_DEVICE_ID_INVALID");
  const localIdentity = { ...identity, device_id: local_device_id };
  const keys = await initializeResearchOfflineDevice({ identity: localIdentity, cryptoImpl, indexedDBImpl });
  return {
    local_device_id,
    signingPublicJwk: keys.signingPublicJwk,
    agreementPublicJwk: keys.agreementPublicJwk,
    reused: keys.reused,
  };
}

export async function bindResearchOfflineDeviceRegistration({
  identity,
  local_device_id,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(typeof local_device_id === "string" && local_device_id.length >= 8,
    "LOCAL_DEVICE_ID_INVALID");
  assert(local_device_id !== binding.device_id, "LOCAL_AND_SERVER_DEVICE_IDS_MUST_DIFFER");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction(KEY_VERSION_STORE, "readwrite");
    const done = transactionDone(tx);
    const store = tx.objectStore(KEY_VERSION_STORE);
    const localRequest = store.get([local_device_id, binding.key_version]);
    const serverRequest = store.get([binding.device_id, binding.key_version]);
    const [localRecord, serverRecord] = await Promise.all([
      requestResult(localRequest), requestResult(serverRequest),
    ]);
    if (!localRecord && serverRecord) {
      assert(sameIdentity(serverRecord, binding), "OFFLINE_DEVICE_IDENTITY_MISMATCH");
      assert(serverRecord.signingPrivateKey?.extractable === false
        && serverRecord.agreementPrivateKey?.extractable === false,
      "OFFLINE_PRIVATE_KEY_STORAGE_INVALID");
      return {
        device_id: binding.device_id,
        signingPublicJwk: serverRecord.signingPublicJwk,
        agreementPublicJwk: serverRecord.agreementPublicJwk,
      };
    }
    assert(localRecord, "PENDING_DEVICE_KEYS_NOT_FOUND");
    assert(!serverRecord, "SERVER_DEVICE_KEYS_ALREADY_BOUND");
    for (const field of ["user_id", "vdc_id", "study_id", "assignment_id", "key_version"]) {
      assert(localRecord[field] === binding[field], "OFFLINE_DEVICE_IDENTITY_MISMATCH");
    }
    assert(localRecord.signingPrivateKey?.extractable === false
      && localRecord.agreementPrivateKey?.extractable === false,
    "OFFLINE_PRIVATE_KEY_STORAGE_INVALID");
    const boundRecord = { ...localRecord, ...binding, bound_at: new Date().toISOString() };
    store.delete([local_device_id, binding.key_version]);
    store.add(boundRecord);
    await done;
    return {
      device_id: binding.device_id,
      signingPublicJwk: boundRecord.signingPublicJwk,
      agreementPublicJwk: boundRecord.agreementPublicJwk,
    };
  } finally {
    db.close();
  }
}

export async function createResearchOfflineKeyRotationCandidate({
  identity,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(cryptoImpl?.subtle && cryptoImpl?.getRandomValues, "WEBCRYPTO_UNAVAILABLE");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const active = await readDeviceRecord(db, binding.device_id, binding.key_version);
    assert(active && sameIdentity(active, binding), "OFFLINE_DEVICE_IDENTITY_MISMATCH");
    assert(active.signingPrivateKey?.extractable === false
      && active.agreementPrivateKey?.extractable === false,
    "OFFLINE_PRIVATE_KEY_STORAGE_INVALID");

    const keys = await generateResearchDeviceKeyPairs(cryptoImpl);
    const transitionId = Array.from(cryptoImpl.getRandomValues(new Uint8Array(16)),
      (byte) => byte.toString(16).padStart(2, "0")).join("");
    const candidate = {
      transition_id: transitionId,
      ...binding,
      old_key_version: binding.key_version,
      state: "candidate_keys_created",
      agreementPrivateKey: keys.agreementPrivateKey,
      signingPrivateKey: keys.signingPrivateKey,
      agreementPublicJwk: keys.agreementPublicJwk,
      signingPublicJwk: keys.signingPublicJwk,
      kdfSalt: cryptoImpl.getRandomValues(new Uint8Array(32)),
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    const tx = db.transaction(TRANSITION_STORE, "readwrite");
    const done = transactionDone(tx);
    const store = tx.objectStore(TRANSITION_STORE);
    const existingTransitions = await requestResult(store.getAll());
    assert(!existingTransitions.some((item) => item.device_id === binding.device_id
      && !["aborted", "retired"].includes(item.state)),
    "OFFLINE_KEY_ROTATION_ALREADY_IN_PROGRESS");
    store.add(candidate);
    await done;
    return {
      transition_id: transitionId,
      previous_key_version: binding.key_version,
      signingPublicJwk: keys.signingPublicJwk,
      agreementPublicJwk: keys.agreementPublicJwk,
      reused: false,
    };
  } finally {
    db.close();
  }
}

export async function bindResearchOfflineKeyRotationCandidate({
  identity,
  transition_id,
  key_version_id,
  key_version,
  challenge_id,
  challenge_expires_at,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(typeof transition_id === "string" && transition_id.length >= 16
    && transition_id.length <= 100, "OFFLINE_KEY_ROTATION_ID_INVALID");
  assert(typeof key_version_id === "string" && key_version_id.length >= 8,
    "OFFLINE_KEY_ROTATION_SERVER_VERSION_ID_INVALID");
  assert(Number.isSafeInteger(key_version) && key_version > binding.key_version,
    "OFFLINE_KEY_ROTATION_VERSION_INVALID");
  assert(typeof challenge_id === "string" && challenge_id.length >= 8,
    "OFFLINE_KEY_ROTATION_CHALLENGE_ID_INVALID");
  assert(typeof challenge_expires_at === "string"
    && Number.isFinite(Date.parse(challenge_expires_at))
    && Date.parse(challenge_expires_at) > Date.now(),
  "OFFLINE_KEY_ROTATION_CHALLENGE_EXPIRY_INVALID");

  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction([TRANSITION_STORE, KEY_VERSION_STORE], "readwrite");
    const done = transactionDone(tx);
    const transitions = tx.objectStore(TRANSITION_STORE);
    const versions = tx.objectStore(KEY_VERSION_STORE);
    const candidate = await requestResult(transitions.get(transition_id));
    assert(candidate && sameIdentity(candidate, binding)
      && candidate.old_key_version === binding.key_version,
    "OFFLINE_KEY_ROTATION_CANDIDATE_BINDING_INVALID");
    if (candidate.state === "proof_pending") {
      assert(candidate.key_version_id === key_version_id
        && candidate.key_version === key_version
        && candidate.challenge_id === challenge_id,
      "OFFLINE_KEY_ROTATION_SERVER_BINDING_CONFLICT");
      const existing = await requestResult(
        versions.get([binding.device_id, key_version]),
      );
      assert(existing && existing.signingPrivateKey?.extractable === false
        && existing.agreementPrivateKey?.extractable === false,
      "OFFLINE_KEY_ROTATION_VERSION_SLOT_MISSING");
      await done;
      return {
        device_id: binding.device_id,
        key_version,
        signingPublicJwk: existing.signingPublicJwk,
        agreementPublicJwk: existing.agreementPublicJwk,
        reused: true,
      };
    }
    assert(candidate.state === "candidate_keys_created",
      "OFFLINE_KEY_ROTATION_CANDIDATE_STATE_INVALID");
    const existing = await requestResult(versions.get([binding.device_id, key_version]));
    assert(!existing, "OFFLINE_KEY_ROTATION_VERSION_SLOT_ALREADY_EXISTS");
    const successorIdentity = { ...binding, key_version };
    const successor = {
      ...successorIdentity,
      agreementPrivateKey: candidate.agreementPrivateKey,
      signingPrivateKey: candidate.signingPrivateKey,
      agreementPublicJwk: candidate.agreementPublicJwk,
      signingPublicJwk: candidate.signingPublicJwk,
      kdfSalt: candidate.kdfSalt,
      created_at: new Date().toISOString(),
    };
    versions.add(successor);
    const journal = {
      transition_id,
      ...binding,
      old_key_version: binding.key_version,
      key_version,
      key_version_id,
      challenge_id,
      challenge_expires_at,
      state: "proof_pending",
      agreementPublicJwk: candidate.agreementPublicJwk,
      signingPublicJwk: candidate.signingPublicJwk,
      created_at: candidate.created_at,
      updated_at: new Date().toISOString(),
    };
    transitions.put(journal);
    await done;
    return {
      device_id: binding.device_id,
      key_version,
      signingPublicJwk: successor.signingPublicJwk,
      agreementPublicJwk: successor.agreementPublicJwk,
      reused: false,
    };
  } finally {
    db.close();
  }
}

function publicResearchOfflineKeyTransition(transition) {
  if (!transition) return null;
  const {
    agreementPrivateKey: _agreementPrivateKey,
    signingPrivateKey: _signingPrivateKey,
    kdfSalt: _kdfSalt,
    ...safeTransition
  } = transition;
  return safeTransition;
}

export async function readResearchOfflineKeyTransition({
  transition_id,
  indexedDBImpl = globalThis.indexedDB,
}) {
  assert(typeof transition_id === "string" && transition_id.length >= 16,
    "OFFLINE_KEY_ROTATION_ID_INVALID");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction(TRANSITION_STORE, "readonly");
    const done = transactionDone(tx);
    const transition = await requestResult(tx.objectStore(TRANSITION_STORE).get(transition_id));
    await done;
    return publicResearchOfflineKeyTransition(transition);
  } finally {
    db.close();
  }
}

export async function listResearchOfflineKeyTransitions({
  identity,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction(TRANSITION_STORE, "readonly");
    const done = transactionDone(tx);
    const transitions = await requestResult(tx.objectStore(TRANSITION_STORE).getAll());
    await done;
    return transitions
      .filter((transition) => transition.device_id === binding.device_id
        && ["user_id", "vdc_id", "study_id", "assignment_id", "device_id"]
          .every((field) => transition[field] === binding[field]))
      .sort((a, b) => String(a.created_at).localeCompare(String(b.created_at)))
      .map(publicResearchOfflineKeyTransition);
  } finally {
    db.close();
  }
}

export async function listResearchOfflineMigrationTargets({
  identity,
  transition_id,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(typeof transition_id === "string" && transition_id.length >= 16,
    "OFFLINE_KEY_ROTATION_ID_INVALID");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction([QUEUE_STORE, QUEUE_MIGRATION_STORE], "readonly");
    const done = transactionDone(tx);
    const [items, journals] = await Promise.all([
      requestResult(tx.objectStore(QUEUE_STORE).getAll()),
      requestResult(tx.objectStore(QUEUE_MIGRATION_STORE).getAll()),
    ]);
    await done;
    return items
      .filter((item) => item.migration_transition_id === transition_id
        && sameIdentity(item, binding))
      .map((item) => {
        const journal = journals.find((entry) => entry.transition_id === transition_id
          && entry.queue_item_id === item.queue_item_id);
        return {
          queue_item_id: item.queue_item_id,
          status: item.status,
          has_acceptance_receipt: Boolean(journal?.acceptance_receipt && journal.acceptance_verified_at),
        };
      })
      .sort((a, b) => a.queue_item_id.localeCompare(b.queue_item_id));
  } finally {
    db.close();
  }
}

export async function updateResearchOfflineKeyTransitionState({
  transition_id,
  next_state,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const transitions = {
    proof_pending: ["proof_verified", "aborted"],
    proof_verified: ["approved", "aborted"],
    approved: [],
    migrating: ["migrated"],
    candidate_keys_created: ["aborted"],
  };
  assert(typeof transition_id === "string" && transition_id.length >= 16,
    "OFFLINE_KEY_ROTATION_ID_INVALID");
  assert(typeof next_state === "string", "OFFLINE_KEY_ROTATION_STATE_INVALID");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction(TRANSITION_STORE, "readwrite");
    const done = transactionDone(tx);
    const store = tx.objectStore(TRANSITION_STORE);
    const transition = await requestResult(store.get(transition_id));
    assert(transition, "OFFLINE_KEY_ROTATION_TRANSITION_NOT_FOUND");
    if (transition.state === next_state) {
      await done;
      return publicResearchOfflineKeyTransition(transition);
    }
    assert((transitions[transition.state] ?? []).includes(next_state),
      "OFFLINE_KEY_ROTATION_STATE_TRANSITION_INVALID");
    transition.state = next_state;
    transition.updated_at = new Date().toISOString();
    if (next_state === "aborted") {
      delete transition.agreementPrivateKey;
      delete transition.signingPrivateKey;
      delete transition.kdfSalt;
    }
    store.put(transition);
    await done;
    // Never return CryptoKey objects or KDF material to UI callers. Activation
    // and retirement require a server-confirmed protocol, not a local state flip.
    assert(!["activated", "retired"].includes(next_state),
      "OFFLINE_KEY_ROTATION_SERVER_CONFIRMATION_REQUIRED");
    return publicResearchOfflineKeyTransition(transition);
  } finally {
    db.close();
  }
}

async function sha256Hex(cryptoImpl, value) {
  const bytes = typeof value === "string" ? new TextEncoder().encode(value) : value;
  return Array.from(new Uint8Array(await cryptoImpl.subtle.digest("SHA-256", bytes)),
    (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function queueRecordDigest(record) {
  return canonicalizeResearchEnvelope({
    queue_item_id: record.queue_item_id,
    device_id: record.device_id,
    key_version: record.key_version,
    schema_version: record.schema_version,
    algorithm: record.algorithm,
    iv: record.iv,
    ciphertext: record.ciphertext,
    aad: record.aad,
    status: record.status,
    attempt_count: record.attempt_count,
    last_error_code: record.last_error_code ?? null,
    receipt: record.receipt ?? null,
  });
}

function queueCiphertextDigestEnvelope(record) {
  return canonicalizeResearchEnvelope({
    user_id: record.user_id,
    vdc_id: record.vdc_id,
    study_id: record.study_id,
    assignment_id: record.assignment_id,
    device_id: record.device_id,
    queue_item_id: record.queue_item_id,
    key_version: record.key_version,
    schema_version: record.schema_version,
    algorithm: record.algorithm,
    iv: record.iv,
    ciphertext: record.ciphertext,
    aad: record.aad,
  });
}

export async function beginResearchOfflineQueueMigration({
  identity,
  transition_id,
  indexedDBImpl = globalThis.indexedDB,
  now = Date.now(),
}) {
  const binding = identityFields(identity);
  assert(typeof transition_id === "string" && transition_id.length >= 16,
    "OFFLINE_KEY_ROTATION_ID_INVALID");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction([TRANSITION_STORE, LEASE_STORE], "readwrite");
    const done = transactionDone(tx);
    const transitions = tx.objectStore(TRANSITION_STORE);
    const [transition, leases] = await Promise.all([
      requestResult(transitions.get(transition_id)),
      requestResult(tx.objectStore(LEASE_STORE).getAll()),
    ]);
    assert(transition && transition.device_id === binding.device_id
      && transition.user_id === binding.user_id
      && transition.vdc_id === binding.vdc_id
      && transition.old_key_version === binding.key_version,
    "OFFLINE_KEY_ROTATION_TRANSITION_BINDING_INVALID");
    if (transition.state === "migrating" || transition.state === "migrated") {
      await done;
      return { transition_id, state: transition.state, resumed: true };
    }
    assert(transition.state === "approved", "OFFLINE_KEY_ROTATION_NOT_APPROVED");
    const activeLeases = leases.filter((lease) => lease.device_id === binding.device_id
      && lease.key_version === binding.key_version && lease.expires_at > now);
    assert(activeLeases.length === 0, "OFFLINE_QUEUE_SYNC_LEASES_STILL_ACTIVE");
    transition.state = "migrating";
    transition.migration_started_at = new Date(now).toISOString();
    transition.updated_at = new Date(now).toISOString();
    transitions.put(transition);
    await done;
    return { transition_id, state: "migrating", resumed: false };
  } finally {
    db.close();
  }
}

export async function migrateResearchOfflineQueueItem({
  identity,
  transition_id,
  queue_item_id,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const oldBinding = identityFields(identity);
  assert(typeof queue_item_id === "string" && queue_item_id.length >= 8,
    "QUEUE_ITEM_ID_INVALID");
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const readTx = db.transaction(
      [TRANSITION_STORE, QUEUE_STORE, QUEUE_MIGRATION_STORE], "readonly",
    );
    const readDone = transactionDone(readTx);
    const [transition, source, journal] = await Promise.all([
      requestResult(readTx.objectStore(TRANSITION_STORE).get(transition_id)),
      requestResult(readTx.objectStore(QUEUE_STORE).get([queue_item_id, oldBinding.key_version])),
      requestResult(readTx.objectStore(QUEUE_MIGRATION_STORE).get([transition_id, queue_item_id])),
    ]);
    await readDone;
    assert(transition && transition.device_id === oldBinding.device_id
      && transition.old_key_version === oldBinding.key_version
      && ["migrating", "migrated"].includes(transition.state),
    "OFFLINE_QUEUE_MIGRATION_NOT_ACTIVE");
    const newVersion = transition.key_version;
    assert(Number.isSafeInteger(newVersion) && newVersion > oldBinding.key_version,
      "OFFLINE_KEY_ROTATION_VERSION_INVALID");
    const newBinding = identityFields({ ...identity, key_version: newVersion });
    const versionedReadTx = db.transaction(QUEUE_STORE, "readonly");
    const versionedReadDone = transactionDone(versionedReadTx);
    const existingTarget = await requestResult(
      versionedReadTx.objectStore(QUEUE_STORE).get([queue_item_id, newVersion]),
    );
    await versionedReadDone;

    assert(source && sameIdentity(source, oldBinding), "QUEUE_ITEM_NOT_FOUND_FOR_DEVICE");
    const sourceDigest = await sha256Hex(cryptoImpl, queueRecordDigest(source));

    if (existingTarget || journal) {
      assert(existingTarget && journal, "OFFLINE_QUEUE_MIGRATION_PARTIAL_RECORD");
      assert(journal.device_id === oldBinding.device_id
        && journal.old_key_version === oldBinding.key_version
        && journal.new_key_version === newVersion
        && journal.source_digest === sourceDigest
        && journal.target_digest === await sha256Hex(cryptoImpl, queueRecordDigest(existingTarget)),
      "OFFLINE_QUEUE_MIGRATION_JOURNAL_BINDING_INVALID");
      assert(existingTarget.status === "migration_staged"
        && existingTarget.migration_transition_id === transition_id
        && existingTarget.migration_source_status === journal.target_status,
      "OFFLINE_QUEUE_MIGRATION_TARGET_BINDING_INVALID");
      const [oldDevice, newDevice] = await Promise.all([
        readDeviceRecord(db, oldBinding.device_id, oldBinding.key_version),
        readDeviceRecord(db, newBinding.device_id, newBinding.key_version),
      ]);
      assert(oldDevice && newDevice, "OFFLINE_QUEUE_MIGRATION_KEY_SLOT_MISSING");
      const oldKey = await deriveResearchQueueEncryptionKey(
        cryptoImpl,oldDevice.agreementPrivateKey,oldDevice.agreementPublicJwk,oldDevice.kdfSalt,
        { ...oldBinding, schema_version: source.schema_version, queue_item_id: "queue-key-derivation" },
      );
      const sourcePlaintext = await decryptResearchQueueItem(
        cryptoImpl,oldKey,
        { algorithm: source.algorithm,iv: source.iv,ciphertext: source.ciphertext,aad: source.aad },
        { ...oldBinding,queue_item_id: queue_item_id,schema_version: source.schema_version },
      );
      assert(await sha256Hex(cryptoImpl,sourcePlaintext) === journal.plaintext_digest,
        "OFFLINE_QUEUE_MIGRATION_SOURCE_DIGEST_INVALID");
      const targetKey = await deriveResearchQueueEncryptionKey(
        cryptoImpl,newDevice.agreementPrivateKey,newDevice.agreementPublicJwk,newDevice.kdfSalt,
        { ...newBinding, schema_version: existingTarget.schema_version, queue_item_id: "queue-key-derivation" },
      );
      const targetPlaintext = await decryptResearchQueueItem(
        cryptoImpl,targetKey,
        { algorithm: existingTarget.algorithm,iv: existingTarget.iv,
          ciphertext: existingTarget.ciphertext,aad: existingTarget.aad },
        { ...newBinding,queue_item_id: queue_item_id,schema_version: existingTarget.schema_version },
      );
      assert(await sha256Hex(cryptoImpl,targetPlaintext) === journal.plaintext_digest,
        "OFFLINE_QUEUE_MIGRATION_TARGET_DIGEST_INVALID");
      return { queue_item_id, state: "staged", reused: true };
    }

    assert(transition.state === "migrating", "OFFLINE_QUEUE_MIGRATION_ALREADY_FINALIZED");
    assert(["queued","retryable_failure","conflict","accepted","sending"].includes(source.status),
      "OFFLINE_QUEUE_ITEM_STATE_NOT_MIGRATABLE");
    const restoredStatus = source.status === "sending" ? "retryable_failure" : source.status;
    const [oldDevice, newDevice] = await Promise.all([
      readDeviceRecord(db, oldBinding.device_id, oldBinding.key_version),
      readDeviceRecord(db, newBinding.device_id, newBinding.key_version),
    ]);
    assert(oldDevice && sameIdentity(oldDevice, oldBinding)
      && newDevice && sameIdentity(newDevice, newBinding),
    "OFFLINE_QUEUE_MIGRATION_KEY_SLOT_MISSING");

    const oldKey = await deriveResearchQueueEncryptionKey(
      cryptoImpl,oldDevice.agreementPrivateKey,oldDevice.agreementPublicJwk,oldDevice.kdfSalt,
      { ...oldBinding, schema_version: source.schema_version, queue_item_id: "queue-key-derivation" },
    );
    const plaintext = await decryptResearchQueueItem(
      cryptoImpl,oldKey,
      { algorithm: source.algorithm,iv: source.iv,ciphertext: source.ciphertext,aad: source.aad },
      { ...oldBinding,queue_item_id: queue_item_id,schema_version: source.schema_version },
    );
    const newKey = await deriveResearchQueueEncryptionKey(
      cryptoImpl,newDevice.agreementPrivateKey,newDevice.agreementPublicJwk,newDevice.kdfSalt,
      { ...newBinding, schema_version: source.schema_version, queue_item_id: "queue-key-derivation" },
    );
    const encrypted = await encryptResearchQueueItem(
      cryptoImpl,newKey,plaintext,
      { ...newBinding,queue_item_id: queue_item_id,schema_version: source.schema_version },
    );
    const plaintextDigest = await sha256Hex(cryptoImpl,plaintext);
    const verification = await decryptResearchQueueItem(
      cryptoImpl,newKey,encrypted,
      { ...newBinding,queue_item_id: queue_item_id,schema_version: source.schema_version },
    );
    assert(await sha256Hex(cryptoImpl,verification) === plaintextDigest,
      "OFFLINE_QUEUE_MIGRATION_ROUNDTRIP_FAILED");

    const targetRecord = {
      ...newBinding,
      queue_item_id,
      schema_version: source.schema_version,
      ...encrypted,
      status: "migration_staged",
      attempt_count: source.attempt_count,
      created_at: source.created_at,
      last_error_code: source.last_error_code ?? null,
      ...(source.receipt ? { receipt: source.receipt } : {}),
      migration_transition_id: transition_id,
      migration_source_status: restoredStatus,
    };
    const targetDigest = await sha256Hex(cryptoImpl,queueRecordDigest(targetRecord));
    const sourceCiphertextDigest = await sha256Hex(cryptoImpl,queueCiphertextDigestEnvelope(source));
    const targetCiphertextDigest = await sha256Hex(cryptoImpl,queueCiphertextDigestEnvelope(targetRecord));
    const migrationJournal = {
      transition_id,
      queue_item_id,
      device_id: oldBinding.device_id,
      user_id: oldBinding.user_id,
      vdc_id: oldBinding.vdc_id,
      old_key_version: oldBinding.key_version,
      new_key_version: newVersion,
      schema_version: source.schema_version,
      source_status: source.status,
      target_status: restoredStatus,
      source_digest: sourceDigest,
      target_digest: targetDigest,
      source_ciphertext_digest: sourceCiphertextDigest,
      target_ciphertext_digest: targetCiphertextDigest,
      plaintext_digest: plaintextDigest,
      state: "staged",
      verified_at: new Date().toISOString(),
    };

    const writeTx = db.transaction(
      [TRANSITION_STORE, QUEUE_STORE, QUEUE_MIGRATION_STORE], "readwrite",
    );
    const writeDone = transactionDone(writeTx);
    const [currentTransition, currentSource, currentTarget, currentJournal] = await Promise.all([
      requestResult(writeTx.objectStore(TRANSITION_STORE).get(transition_id)),
      requestResult(writeTx.objectStore(QUEUE_STORE).get([queue_item_id, oldBinding.key_version])),
      requestResult(writeTx.objectStore(QUEUE_STORE).get([queue_item_id, newVersion])),
      requestResult(writeTx.objectStore(QUEUE_MIGRATION_STORE).get([transition_id, queue_item_id])),
    ]);
    assert(currentTransition?.state === "migrating"
      && currentTransition.device_id === oldBinding.device_id,
    "OFFLINE_QUEUE_MIGRATION_NOT_ACTIVE");
    assert(currentSource && currentSource.ciphertext === source.ciphertext
      && currentSource.iv === source.iv && currentSource.aad === source.aad
      && currentSource.status === source.status
      && currentSource.attempt_count === source.attempt_count
      && JSON.stringify(currentSource.receipt ?? null) === JSON.stringify(source.receipt ?? null),
    "OFFLINE_QUEUE_SOURCE_CHANGED_DURING_MIGRATION");
    if (currentTarget || currentJournal) {
      assert(currentTarget && currentJournal
        && currentJournal.source_digest === sourceDigest
        && currentJournal.target_digest === targetDigest
        && currentTarget.status === "migration_staged"
        && currentTarget.migration_transition_id === transition_id,
      "OFFLINE_QUEUE_MIGRATION_TARGET_ALREADY_EXISTS");
      await writeDone;
      return { queue_item_id, state: "staged", reused: true };
    }
    writeTx.objectStore(QUEUE_STORE).add(targetRecord);
    writeTx.objectStore(QUEUE_MIGRATION_STORE).add(migrationJournal);
    await writeDone;
    return { queue_item_id, state: "staged", reused: false };
  } finally {
    db.close();
  }
}

export async function migrateResearchOfflineQueue({
  identity,
  transition_id,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  let transition = await readResearchOfflineKeyTransition({ transition_id, indexedDBImpl });
  assert(transition && transition.device_id === binding.device_id
    && transition.old_key_version === binding.key_version,
  "OFFLINE_KEY_ROTATION_TRANSITION_BINDING_INVALID");
  if (transition.state === "approved") {
    await beginResearchOfflineQueueMigration({ identity, transition_id, indexedDBImpl });
    transition = await readResearchOfflineKeyTransition({ transition_id, indexedDBImpl });
  }
  if (transition.state === "migrated") {
    return { transition_id, state: "migrated", migrated_count: transition.migrated_count ?? 0, reused: true };
  }
  assert(transition.state === "migrating", "OFFLINE_QUEUE_MIGRATION_NOT_APPROVED");

  const db = await openResearchOfflineDatabase(indexedDBImpl);
  let sourceItems;
  try {
    const tx = db.transaction(QUEUE_STORE, "readonly");
    const done = transactionDone(tx);
    sourceItems = (await requestResult(tx.objectStore(QUEUE_STORE).getAll()))
      .filter((item) => item.device_id === binding.device_id
        && item.key_version === binding.key_version
        && sameIdentity(item, binding))
      .sort((a,b) => a.created_at.localeCompare(b.created_at));
    await done;
  } finally {
    db.close();
  }
  for (const item of sourceItems) {
    await migrateResearchOfflineQueueItem({
      identity, transition_id, queue_item_id: item.queue_item_id, cryptoImpl, indexedDBImpl,
    });
  }

  const verifyDb = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = verifyDb.transaction(QUEUE_MIGRATION_STORE, "readonly");
    const done = transactionDone(tx);
    const journals = await requestResult(tx.objectStore(QUEUE_MIGRATION_STORE).getAll());
    const staged = journals.filter((item) => item.transition_id === transition_id
      && item.device_id === binding.device_id
      && item.old_key_version === binding.key_version
      && item.state === "staged");
    await done;
    assert(staged.length === sourceItems.length, "OFFLINE_QUEUE_MIGRATION_INCOMPLETE");
    transition = await readResearchOfflineKeyTransition({ transition_id, indexedDBImpl });
    assert(transition?.state === "migrating", "OFFLINE_QUEUE_MIGRATION_STATE_CHANGED");
    const txUpdate = verifyDb.transaction(TRANSITION_STORE, "readwrite");
    const updateDone = transactionDone(txUpdate);
    const store = txUpdate.objectStore(TRANSITION_STORE);
    const current = await requestResult(store.get(transition_id));
    assert(current?.state === "migrating", "OFFLINE_QUEUE_MIGRATION_STATE_CHANGED");
    current.state = "migrated";
    current.migrated_count = staged.length;
    current.migration_completed_at = new Date().toISOString();
    current.updated_at = current.migration_completed_at;
    store.put(current);
    await updateDone;
    return { transition_id, state: "migrated", migrated_count: staged.length, reused: false };
  } finally {
    verifyDb.close();
  }
}

export async function signResearchOfflineDeviceEnvelope({
  identity,
  signedEnvelope,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const device = await readDeviceRecord(db, binding.device_id, binding.key_version);
    assert(device && sameIdentity(device, binding), "OFFLINE_DEVICE_IDENTITY_MISMATCH");
    assert(device.signingPrivateKey?.extractable === false
      && device.signingPrivateKey?.algorithm?.name === "ECDSA"
      && device.signingPrivateKey?.algorithm?.namedCurve === "P-256",
    "OFFLINE_SIGNING_KEY_INVALID");
    const payload = new TextEncoder().encode(canonicalizeResearchEnvelope(signedEnvelope));
    const signature = await cryptoImpl.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" }, device.signingPrivateKey, payload,
    );
    return encodeResearchSignatureBase64Url(new Uint8Array(signature));
  } finally {
    db.close();
  }
}


export async function activateResearchOfflineDeviceKeyRotation({
  identity,
  transition_id,
  gateway_url,
  access_token,
  fetchImpl = globalThis.fetch,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(typeof gateway_url === "string" && /^https:\/\//.test(gateway_url),
    "DEVICE_KEY_ROTATION_GATEWAY_URL_INVALID");
  assert(typeof access_token === "string" && access_token.length >= 20,
    "DEVICE_KEY_ROTATION_ACCESS_TOKEN_INVALID");
  assert(typeof fetchImpl === "function", "FETCH_UNAVAILABLE");
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");

  const db = await openResearchOfflineDatabase(indexedDBImpl);
  let transition;
  let manifest;
  let signedEnvelope;
  let signature;
  let targetSnapshots = [];
  let journalSnapshots = [];
  try {
    const tx = db.transaction(
      [TRANSITION_STORE, QUEUE_STORE, QUEUE_MIGRATION_STORE, KEY_VERSION_STORE],
      "readonly",
    );
    const done = transactionDone(tx);
    const [storedTransition, allQueue, allJournals] = await Promise.all([
      requestResult(tx.objectStore(TRANSITION_STORE).get(transition_id)),
      requestResult(tx.objectStore(QUEUE_STORE).getAll()),
      requestResult(tx.objectStore(QUEUE_MIGRATION_STORE).getAll()),
    ]);
    await done;
    transition = storedTransition;
    assert(transition
      && ["user_id", "vdc_id", "study_id", "assignment_id", "device_id"]
        .every((field) => transition[field] === binding[field])
      && transition.old_key_version === binding.key_version
      && transition.state === "migrated"
      && transition.challenge_id && transition.key_version_id
      && Number.isSafeInteger(transition.key_version)
      && transition.key_version > binding.key_version,
    "OFFLINE_QUEUE_MIGRATION_NOT_READY_FOR_ACTIVATION");

    const newBinding = identityFields({ ...binding, key_version: transition.key_version });
    const newKeyTx = db.transaction(KEY_VERSION_STORE, "readonly");
    const newKeyDone = transactionDone(newKeyTx);
    const newKey = await requestResult(newKeyTx.objectStore(KEY_VERSION_STORE).get([
      binding.device_id, transition.key_version,
    ]));
    await newKeyDone;
    assert(newKey && sameIdentity(newKey, newBinding)
      && newKey.signingPrivateKey?.extractable === false,
    "OFFLINE_SUCCESSOR_SIGNING_KEY_UNAVAILABLE");

    const journals = allJournals.filter((item) => item.transition_id === transition_id
      && item.device_id === binding.device_id
      && item.old_key_version === binding.key_version
      && item.new_key_version === transition.key_version
      && item.state === "staged")
      .sort((a,b) => a.queue_item_id.localeCompare(b.queue_item_id));
    journalSnapshots = journals;
    const sourceItems = allQueue.filter((item) => item.device_id === binding.device_id
      && item.key_version === binding.key_version && sameIdentity(item, binding))
      .sort((a,b) => a.queue_item_id.localeCompare(b.queue_item_id));
    assert(journals.length === sourceItems.length,
      "OFFLINE_QUEUE_MIGRATION_INCOMPLETE");
    const sourceDigests = [];
    const targetDigests = [];
    targetSnapshots = [];
    for (const journal of journals) {
      const source = sourceItems.find((item) => item.queue_item_id === journal.queue_item_id);
      const target = allQueue.find((item) => item.queue_item_id === journal.queue_item_id
        && item.key_version === transition.key_version
        && item.migration_transition_id === transition_id
        && item.status === "migration_staged");
      assert(source && target
        && journal.source_digest === await sha256Hex(cryptoImpl, queueRecordDigest(source))
        && journal.target_digest === await sha256Hex(cryptoImpl, queueRecordDigest(target))
        && journal.source_ciphertext_digest === await sha256Hex(
          cryptoImpl, queueCiphertextDigestEnvelope(source),
        )
        && journal.target_ciphertext_digest === await sha256Hex(
          cryptoImpl, queueCiphertextDigestEnvelope(target),
        ),
      "OFFLINE_QUEUE_MIGRATION_MANIFEST_SOURCE_TARGET_MISMATCH");
      sourceDigests.push({
        queue_item_id: journal.queue_item_id, digest: journal.source_ciphertext_digest,
      });
      targetDigests.push({
        queue_item_id: journal.queue_item_id, digest: journal.target_ciphertext_digest,
      });
      targetSnapshots.push(target);
    }
    const sourceCiphertextDigest = await sha256Hex(
      cryptoImpl, canonicalizeResearchEnvelope(sourceDigests),
    );
    const targetCiphertextDigest = await sha256Hex(
      cryptoImpl, canonicalizeResearchEnvelope(targetDigests),
    );
    const manifestPayload = {
      protocol: "torro-bah-research-device-key-migration-v1",
      purpose: "offline_queue_key_migration",
      migration_id: transition_id,
      user_id: binding.user_id,
      vdc_id: binding.vdc_id,
      device_registration_id: binding.device_id,
      challenge_id: transition.challenge_id,
      previous_key_version: binding.key_version,
      successor_key_version: transition.key_version,
      migrated_item_count: journals.length,
      source_ciphertext_sha256: sourceCiphertextDigest,
      target_ciphertext_sha256: targetCiphertextDigest,
    };
    const manifestDigest = await sha256Hex(
      cryptoImpl, canonicalizeResearchEnvelope(manifestPayload),
    );
    manifest = { ...manifestPayload, manifest_digest: manifestDigest };
    signedEnvelope = {
      protocol: "torro-bah-research-device-key-activation-v1",
      purpose: "activate_migrated_device_key",
      user_id: binding.user_id,
      vdc_id: binding.vdc_id,
      device_registration_id: binding.device_id,
      challenge_id: transition.challenge_id,
      previous_key_version: binding.key_version,
      successor_key_version: transition.key_version,
      migration_id: transition_id,
      manifest_digest: manifestDigest,
      migrated_item_count: journals.length,
      source_ciphertext_sha256: sourceCiphertextDigest,
      target_ciphertext_sha256: targetCiphertextDigest,
    };
    signature = encodeResearchSignatureBase64Url(new Uint8Array(await cryptoImpl.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" }, newKey.signingPrivateKey,
      new TextEncoder().encode(canonicalizeResearchEnvelope(signedEnvelope)),
    )));
  } finally {
    db.close();
  }

  const response = await fetchImpl(gateway_url.replace(/\/$/, "") + "/key-rotation/activate", {
    method: "POST",
    headers: {
      authorization: "Bearer " + access_token,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      device_id: binding.device_id,
      challenge_id: transition.challenge_id,
      manifest,
      signature,
    }),
  });
  let receipt;
  try { receipt = await response.json(); }
  catch { throw new Error("DEVICE_KEY_ROTATION_ACTIVATION_RESPONSE_INVALID"); }
  assert(response.ok && receipt?.status === "activated"
    && receipt.device_id === binding.device_id
    && receipt.active_key_version === transition.key_version
    && receipt.manifest_digest === manifest.manifest_digest,
  "DEVICE_KEY_ROTATION_SERVER_ACTIVATION_NOT_CONFIRMED");

  const newBinding = identityFields({ ...binding, key_version: transition.key_version });
  const commitDb = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = commitDb.transaction(
      [TRANSITION_STORE, QUEUE_STORE, QUEUE_MIGRATION_STORE], "readwrite",
    );
    const done = transactionDone(tx);
    const transitions = tx.objectStore(TRANSITION_STORE);
    const queue = tx.objectStore(QUEUE_STORE);
    const journalStore = tx.objectStore(QUEUE_MIGRATION_STORE);
    const current = await requestResult(transitions.get(transition_id));
    assert(current
      && ["user_id", "vdc_id", "study_id", "assignment_id", "device_id"]
        .every((field) => current[field] === binding[field])
      && current.old_key_version === binding.key_version
      && current.state === "migrated", "OFFLINE_KEY_ROTATION_STATE_CHANGED_DURING_ACTIVATION");
    const [allQueue, allJournals] = await Promise.all([
      requestResult(queue.getAll()),
      requestResult(journalStore.getAll()),
    ]);
    const stagedTargets = allQueue.filter((item) => item.device_id === binding.device_id
      && item.key_version === transition.key_version
      && item.migration_transition_id === transition_id
      && item.status === "migration_staged");
    assert(stagedTargets.length === targetSnapshots.length,
      "OFFLINE_QUEUE_MIGRATION_TARGET_SET_CHANGED_DURING_ACTIVATION");
    for (const target of stagedTargets) {
      const snapshot = targetSnapshots.find((item) => item.queue_item_id === target.queue_item_id);
      const journal = allJournals.find((item) => item.transition_id === transition_id
        && item.queue_item_id === target.queue_item_id);
      const journalSnapshot = journalSnapshots.find((item) => item.queue_item_id === target.queue_item_id);
      assert(snapshot && journal && journalSnapshot && journal.state === "staged"
        && queueRecordDigest(target) === queueRecordDigest(snapshot)
        && journal.target_digest === journalSnapshot.target_digest
        && journal.target_ciphertext_digest === journalSnapshot.target_ciphertext_digest,
      "OFFLINE_QUEUE_MIGRATION_TARGET_CHANGED_DURING_ACTIVATION");
      target.status = target.migration_source_status;
      delete target.migration_source_status;
      queue.put(target);
      journal.state = "activated";
      journal.activated_at = new Date().toISOString();
      journal.activation_manifest_digest = manifest.manifest_digest;
      journalStore.put(journal);
    }
    current.state = "activated";
    current.activation_receipt = {
      status: receipt.status,
      active_key_version: receipt.active_key_version,
      manifest_digest: receipt.manifest_digest,
      confirmed_at: new Date().toISOString(),
    };
    current.updated_at = current.activation_receipt.confirmed_at;
    transitions.put(current);
    await done;
  } finally {
    commitDb.close();
  }
  return {
    status: "activated",
    identity: newBinding,
    receipt: {
      active_key_version: receipt.active_key_version,
      manifest_digest: receipt.manifest_digest,
    },
    previous_key_retained: true,
  };
}

export async function enqueueResearchOfflineItem({
  identity,
  queue_item_id,
  schema_version,
  plaintext,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(typeof queue_item_id === "string" && queue_item_id.length >= 8
    && queue_item_id.length <= 100, "QUEUE_ITEM_ID_INVALID");
  assert(Number.isSafeInteger(schema_version) && schema_version > 0,
    "QUEUE_SCHEMA_VERSION_INVALID");
  assert(typeof plaintext === "string", "QUEUE_PLAINTEXT_MUST_BE_SERIALIZED_TEXT");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const device = await readDeviceRecord(db, binding.device_id, binding.key_version);
    assert(device && sameIdentity(device, binding), "OFFLINE_DEVICE_IDENTITY_MISMATCH");
    const kdfBinding = { ...binding, schema_version, queue_item_id: "queue-key-derivation" };
    const key = await deriveResearchQueueEncryptionKey(
      cryptoImpl,
      device.agreementPrivateKey,
      device.agreementPublicJwk,
      device.kdfSalt,
      kdfBinding,
    );
    const aad = { ...binding, queue_item_id, schema_version };
    const encrypted = await encryptResearchQueueItem(cryptoImpl, key, plaintext, aad);
    const record = {
      ...binding,
      queue_item_id,
      schema_version,
      algorithm: encrypted.algorithm,
      iv: encrypted.iv,
      ciphertext: encrypted.ciphertext,
      aad: encrypted.aad,
      status: "queued",
      attempt_count: 0,
      created_at: new Date().toISOString(),
      last_error_code: null,
    };
    const tx = db.transaction([QUEUE_STORE, TRANSITION_STORE], "readwrite");
    const done = transactionDone(tx);
    const transitions = await requestResult(tx.objectStore(TRANSITION_STORE).getAll());
    assertQueueNotFrozen(transitions, binding);
    tx.objectStore(QUEUE_STORE).add(record);
    await done;
    return {
      queue_item_id,
      status: record.status,
      created_at: record.created_at,
    };
  } finally {
    db.close();
  }
}

export async function listResearchOfflineQueue({
  identity,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction(QUEUE_STORE, "readonly");
    const done = transactionDone(tx);
    const all = await requestResult(tx.objectStore(QUEUE_STORE).getAll());
    await done;
    return all
      .filter((item) => item.device_id === binding.device_id && sameIdentity(item, binding))
      .sort((a, b) => a.created_at.localeCompare(b.created_at))
      .map(({ queue_item_id, status, attempt_count, created_at, last_error_code }) => ({
        queue_item_id, status, attempt_count, created_at, last_error_code,
      }));
  } finally {
    db.close();
  }
}

export async function readResearchOfflineItem({
  identity,
  queue_item_id,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const [device, item] = await Promise.all([
      readDeviceRecord(db, binding.device_id, binding.key_version),
      (async () => {
        const tx = db.transaction(QUEUE_STORE, "readonly");
        const done = transactionDone(tx);
        const result = await requestResult(tx.objectStore(QUEUE_STORE).get([queue_item_id, binding.key_version]));
        await done;
        return result;
      })(),
    ]);
    assert(device && sameIdentity(device, binding), "OFFLINE_DEVICE_IDENTITY_MISMATCH");
    assert(item && item.device_id === binding.device_id && sameIdentity(item, binding),
      "QUEUE_ITEM_NOT_FOUND_FOR_DEVICE");
    const key = await deriveResearchQueueEncryptionKey(
      cryptoImpl,
      device.agreementPrivateKey,
      device.agreementPublicJwk,
      device.kdfSalt,
      { ...binding, schema_version: item.schema_version, queue_item_id: "queue-key-derivation" },
    );
    const plaintext = await decryptResearchQueueItem(
      cryptoImpl,
      key,
      { algorithm: item.algorithm, iv: item.iv, ciphertext: item.ciphertext, aad: item.aad },
      { ...binding, queue_item_id: item.queue_item_id, schema_version: item.schema_version },
    );
    return new TextDecoder().decode(plaintext);
  } finally {
    db.close();
  }
}

export async function acquireResearchOfflineQueueLease({
  identity,
  queue_item_id,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
  now = Date.now(),
  leaseDurationMs = 5 * 60 * 1000,
}) {
  const binding = identityFields(identity);
  assert(typeof queue_item_id === "string" && queue_item_id.length >= 8,
    "QUEUE_ITEM_ID_INVALID");
  assert(cryptoImpl?.getRandomValues, "WEBCRYPTO_UNAVAILABLE");
  assert(Number.isSafeInteger(leaseDurationMs) && leaseDurationMs >= 30_000
    && leaseDurationMs <= 15 * 60 * 1000, "QUEUE_LEASE_DURATION_INVALID");
  const tokenBytes = cryptoImpl.getRandomValues(new Uint8Array(24));
  const owner_token = Array.from(tokenBytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction([LEASE_STORE, TRANSITION_STORE], "readwrite");
    const done = transactionDone(tx);
    const leases = tx.objectStore(LEASE_STORE);
    const [transitions, current] = await Promise.all([
      requestResult(tx.objectStore(TRANSITION_STORE).getAll()),
      requestResult(leases.get(queue_item_id)),
    ]);
    assertQueueNotFrozen(transitions, binding);
    if (current && current.expires_at > now) {
      await done;
      return null;
    }
    leases.put({
      queue_item_id,
      ...binding,
      owner_token,
      acquired_at: now,
      expires_at: now + leaseDurationMs,
    });
    await done;
    return { queue_item_id, owner_token, expires_at: now + leaseDurationMs };
  } finally {
    db.close();
  }
}

export async function releaseResearchOfflineQueueLease({
  identity,
  queue_item_id,
  owner_token,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(typeof owner_token === "string" && owner_token.length === 48,
    "QUEUE_LEASE_OWNER_INVALID");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction(LEASE_STORE, "readwrite");
    const done = transactionDone(tx);
    const store = tx.objectStore(LEASE_STORE);
    const request = store.get(queue_item_id);
    request.onsuccess = () => {
      const current = request.result;
      if (current && current.owner_token === owner_token
        && sameIdentity(current, binding)) store.delete(queue_item_id);
    };
    await done;
    return { released: true };
  } finally {
    db.close();
  }
}

export async function updateResearchOfflineQueueStatus({
  identity,
  queue_item_id,
  status,
  error_code = null,
  receipt = null,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(["queued", "sending", "retryable_failure", "conflict", "accepted"].includes(status),
    "QUEUE_STATUS_INVALID");
  if (status === "accepted") {
    validateStoredAcceptanceReceipt(receipt, binding, queue_item_id);
  }
  if (error_code !== null) {
    assert(typeof error_code === "string" && /^[A-Z0-9_]{1,80}$/.test(error_code),
      "QUEUE_ERROR_CODE_INVALID");
  }
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const tx = db.transaction([QUEUE_STORE, TRANSITION_STORE], "readwrite");
    const done = transactionDone(tx);
    const store = tx.objectStore(QUEUE_STORE);
    const [item, transitions] = await Promise.all([
      requestResult(store.get([queue_item_id, binding.key_version])),
      requestResult(tx.objectStore(TRANSITION_STORE).getAll()),
    ]);
    assertQueueNotFrozen(transitions, binding);
    assert(item && sameIdentity(item, binding), "QUEUE_ITEM_NOT_FOUND_FOR_DEVICE");
    const allowedTransitions = {
      queued: ["queued", "sending"],
      retryable_failure: ["retryable_failure", "sending"],
      sending: ["sending", "retryable_failure", "conflict", "accepted"],
      conflict: ["conflict"],
      accepted: ["accepted"],
    };
    assert(allowedTransitions[item.status]?.includes(status), "QUEUE_STATUS_TRANSITION_INVALID");
    item.status = status;
    item.last_error_code = error_code;
    if (status === "accepted") {
      item.receipt = {
        receipt_version: receipt.receipt_version,
        challenge_id: receipt.challenge_id,
        batch_id: receipt.batch_id,
        interview_id: receipt.interview_id,
        device_id: receipt.device_id,
        saved_count: receipt.saved_count,
        previous_revision: receipt.previous_revision,
        new_revision: receipt.new_revision,
        payload_sha256: receipt.payload_sha256,
        accepted_at: receipt.accepted_at,
        status: "accepted",
      };
    }
    if (status === "sending") item.attempt_count += 1;
    store.put(item);
    await done;
    return { queue_item_id, status, attempt_count: item.attempt_count };
  } finally {
    db.close();
  }
}


export async function removeAcceptedResearchOfflineItem({
  identity,
  queue_item_id,
  verifyServerReceipt,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
}) {
  const binding = identityFields(identity);
  assert(typeof verifyServerReceipt === "function", "SYNC_RECEIPT_SERVER_VERIFIER_REQUIRED");
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const readTx = db.transaction(QUEUE_STORE, "readonly");
    const readDone = transactionDone(readTx);
    const item = await requestResult(readTx.objectStore(QUEUE_STORE).get([queue_item_id, binding.key_version]));
    await readDone;
    assert(item && sameIdentity(item, binding), "QUEUE_ITEM_NOT_FOUND_FOR_DEVICE");
    assert(item.status === "accepted", "ONLY_ACCEPTED_QUEUE_ITEMS_CAN_BE_REMOVED");
    validateStoredAcceptanceReceipt(item.receipt, binding, queue_item_id);

    // A locally stored receipt is not proof of server acceptance. Require the
    // authenticated gateway to return its immutable database receipt before
    // allowing local deletion.
    const verification = await verifyServerReceipt({
      device_id: binding.device_id,
      batch_id: queue_item_id,
    });
    assert(verification?.status === "verified" && verification.receipt
      && canonicalizeResearchEnvelope(verification.receipt)
        === canonicalizeResearchEnvelope(item.receipt),
    "SYNC_RECEIPT_SERVER_VERIFICATION_FAILED");

    // Re-open the encrypted payload and recompute its digest immediately before
    // deletion. A locally altered receipt alone must never authorise data loss.
    const device = await readDeviceRecord(db, binding.device_id, binding.key_version);
    assert(device && sameIdentity(device, binding), "OFFLINE_DEVICE_IDENTITY_MISMATCH");
    const key = await deriveResearchQueueEncryptionKey(
      cryptoImpl,
      device.agreementPrivateKey,
      device.agreementPublicJwk,
      device.kdfSalt,
      { ...binding, schema_version: item.schema_version, queue_item_id: "queue-key-derivation" },
    );
    const plaintext = await decryptResearchQueueItem(
      cryptoImpl, key,
      { algorithm: item.algorithm, iv: item.iv, ciphertext: item.ciphertext, aad: item.aad },
      { ...binding, queue_item_id: item.queue_item_id, schema_version: item.schema_version },
    );
    let payload;
    try { payload = JSON.parse(new TextDecoder().decode(plaintext)); }
    catch { throw new Error("ACCEPTED_QUEUE_PAYLOAD_INVALID"); }
    assert(payload && payload.schema_version === item.schema_version
      && payload.interview_id === item.receipt.interview_id
      && payload.expected_revision === item.receipt.previous_revision
      && Array.isArray(payload.answers)
      && payload.answers.length === item.receipt.saved_count,
    "SYNC_RECEIPT_PAYLOAD_BINDING_INVALID");
    const digest = Array.from(new Uint8Array(await cryptoImpl.subtle.digest(
      "SHA-256", new TextEncoder().encode(canonicalizeResearchEnvelope(payload.answers)),
    )), (byte) => byte.toString(16).padStart(2, "0")).join("");
    assert(digest === item.receipt.payload_sha256.toLowerCase(),
      "SYNC_RECEIPT_DIGEST_BINDING_INVALID");
    const itemCiphertextDigest = await sha256Hex(
      cryptoImpl, queueCiphertextDigestEnvelope(item),
    );
    let retirementInfo = null;

    // Re-check the exact receipt and ciphertext in a fresh write transaction
    // so a concurrent local mutation cannot swap the record between verify/delete.
    const tx = db.transaction(
      [QUEUE_STORE, TRANSITION_STORE, QUEUE_MIGRATION_STORE], "readwrite",
    );
    const done = transactionDone(tx);
    const store = tx.objectStore(QUEUE_STORE);
    const journalStore = tx.objectStore(QUEUE_MIGRATION_STORE);
    const [current, transitions, journals] = await Promise.all([
      requestResult(store.get([queue_item_id, binding.key_version])),
      requestResult(tx.objectStore(TRANSITION_STORE).getAll()),
      requestResult(journalStore.getAll()),
    ]);
    assertQueueNotFrozen(transitions, binding);
    assert(current && sameIdentity(current, binding) && current.status === "accepted",
      "ACCEPTED_QUEUE_ITEM_CHANGED_DURING_VERIFICATION");
    assert(JSON.stringify(current.receipt) === JSON.stringify(item.receipt)
      && current.ciphertext === item.ciphertext && current.iv === item.iv
      && current.aad === item.aad
      && current.migration_transition_id === item.migration_transition_id,
    "ACCEPTED_QUEUE_ITEM_CHANGED_DURING_VERIFICATION");
    if (item.migration_transition_id) {
      const journal = journals.find((entry) => entry.transition_id === item.migration_transition_id
        && entry.queue_item_id === queue_item_id);
      assert(journal && journal.state === "activated"
        && journal.device_id === binding.device_id
        && journal.new_key_version === binding.key_version
        && journal.target_ciphertext_digest === itemCiphertextDigest,
      "OFFLINE_MIGRATION_ACCEPTANCE_JOURNAL_BINDING_INVALID");
      assert(!journal.acceptance_receipt
        || canonicalizeResearchEnvelope(journal.acceptance_receipt)
          === canonicalizeResearchEnvelope(verification.receipt),
      "OFFLINE_MIGRATION_ACCEPTANCE_RECEIPT_CONFLICT");
      journal.acceptance_receipt = verification.receipt;
      journal.acceptance_verified_at = new Date().toISOString();
      journalStore.put(journal);
      retirementInfo = {
        transition_id: journal.transition_id,
        old_key_version: journal.old_key_version,
        successor_key_version: journal.new_key_version,
      };
    }
    // Keep the successor ciphertext until every migrated item is reconciled.
    // This lets final retirement re-check the ciphertext digest against the
    // server receipt instead of trusting a receipt-only local journal.
    const retainedForKeyRetirement = Boolean(item.migration_transition_id);
    if (!retainedForKeyRetirement) store.delete([queue_item_id, binding.key_version]);
    await done;
    return {
      queue_item_id,
      removed: !retainedForKeyRetirement,
      retained_for_key_retirement: retainedForKeyRetirement,
      ...(retirementInfo ?? {}),
    };
  } finally {
    db.close();
  }
}


export async function retireResearchOfflineDeviceKeyAfterReconciliation({
  identity,
  transition_id,
  verifyServerReceipt,
  verifyServerRetirement,
  cryptoImpl = globalThis.crypto,
  indexedDBImpl = globalThis.indexedDB,
  now = Date.now(),
}) {
  const binding = identityFields(identity);
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  assert(typeof transition_id === "string" && transition_id.length >= 16,
    "OFFLINE_KEY_RETIREMENT_TRANSITION_ID_INVALID");
  assert(typeof verifyServerReceipt === "function"
    && typeof verifyServerRetirement === "function",
  "OFFLINE_KEY_RETIREMENT_SERVER_VERIFIERS_REQUIRED");

  const db = await openResearchOfflineDatabase(indexedDBImpl);
  try {
    const readTx = db.transaction(
      [TRANSITION_STORE, QUEUE_STORE, QUEUE_MIGRATION_STORE, LEASE_STORE,
        KEY_VERSION_STORE, DEVICE_STORE, LEGACY_QUEUE_STORE],
      "readonly",
    );
    const readDone = transactionDone(readTx);
    const [transition, allQueue, allJournals, allLeases, oldKey, legacyDevice, legacyQueue] =
      await Promise.all([
        requestResult(readTx.objectStore(TRANSITION_STORE).get(transition_id)),
        requestResult(readTx.objectStore(QUEUE_STORE).getAll()),
        requestResult(readTx.objectStore(QUEUE_MIGRATION_STORE).getAll()),
        requestResult(readTx.objectStore(LEASE_STORE).getAll()),
        requestResult(readTx.objectStore(KEY_VERSION_STORE).get([
          binding.device_id, binding.key_version,
        ])),
        requestResult(readTx.objectStore(DEVICE_STORE).get(binding.device_id)),
        requestResult(readTx.objectStore(LEGACY_QUEUE_STORE).getAll()),
      ]);
    await readDone;

    assert(transition
      && ["user_id", "vdc_id", "study_id", "assignment_id", "device_id"]
        .every((field) => transition[field] === binding[field])
      && transition.old_key_version === binding.key_version
      && transition.state === "activated"
      && transition.activation_receipt?.status === "activated"
      && Number.isSafeInteger(transition.key_version)
      && transition.key_version > binding.key_version,
    "OFFLINE_KEY_RETIREMENT_TRANSITION_NOT_ACTIVATED");
    assert(oldKey && sameIdentity(oldKey, binding),
      "OFFLINE_KEY_RETIREMENT_OLD_KEY_SLOT_MISSING");
    const successorBinding = identityFields({ ...binding, key_version: transition.key_version });
    const successorKeyTx = db.transaction(KEY_VERSION_STORE, "readonly");
    const successorKeyDone = transactionDone(successorKeyTx);
    const successorKey = await requestResult(successorKeyTx.objectStore(KEY_VERSION_STORE).get([
      binding.device_id, transition.key_version,
    ]));
    await successorKeyDone;
    assert(successorKey && sameIdentity(successorKey, successorBinding),
      "OFFLINE_KEY_RETIREMENT_SUCCESSOR_KEY_SLOT_MISSING");

    const journals = allJournals.filter((entry) => entry.transition_id === transition_id
      && entry.device_id === binding.device_id
      && entry.old_key_version === binding.key_version
      && entry.new_key_version === transition.key_version);
    assert(journals.length === transition.migrated_count
      && journals.every((entry) => entry.state === "activated"),
    "OFFLINE_KEY_RETIREMENT_MIGRATION_JOURNAL_INCOMPLETE");

    const sourceItems = allQueue.filter((item) => item.device_id === binding.device_id
      && item.key_version === binding.key_version && sameIdentity(item, binding));
    assert(sourceItems.length === journals.length,
      "OFFLINE_KEY_RETIREMENT_SOURCE_QUEUE_SET_MISMATCH");
    const sourceById = new Map(sourceItems.map((item) => [item.queue_item_id, item]));
    const journalById = new Map(journals.map((entry) => [entry.queue_item_id, entry]));
    assert(sourceById.size === sourceItems.length && journalById.size === journals.length,
      "OFFLINE_KEY_RETIREMENT_DUPLICATE_QUEUE_BINDING");

    const targetItems = allQueue.filter((item) => item.device_id === binding.device_id
      && item.key_version === transition.key_version
      && (item.migration_transition_id === transition_id || journalById.has(item.queue_item_id)));
    assert(targetItems.length === journals.length
      && targetItems.every((item) => item.migration_transition_id === transition_id
        && item.status === "accepted"),
    "OFFLINE_KEY_RETIREMENT_SUCCESSOR_QUEUE_SET_INCOMPLETE");
    const targetById = new Map(targetItems.map((item) => [item.queue_item_id, item]));
    assert(targetById.size === targetItems.length,
      "OFFLINE_KEY_RETIREMENT_DUPLICATE_SUCCESSOR_QUEUE_BINDING");

    const activeLeases = allLeases.filter((lease) => lease.device_id === binding.device_id
      && lease.key_version === binding.key_version && lease.expires_at > now);
    assert(activeLeases.length === 0, "OFFLINE_KEY_RETIREMENT_ACTIVE_LEASES_REMAIN");

    const legacyForDevice = legacyQueue.filter((item) => item.device_id === binding.device_id);
    const legacyItems = legacyForDevice.filter((item) =>
      normalizeLegacyQueueRecord(item).key_version === binding.key_version);
    assert(legacyItems.length === legacyForDevice.length,
      "OFFLINE_KEY_RETIREMENT_LEGACY_QUEUE_VERSION_UNRESOLVED");
    for (const legacy of legacyItems) {
      const source = sourceById.get(legacy.queue_item_id);
      assert(source
        && queueRecordDigest(normalizeLegacyQueueRecord(legacy)) === queueRecordDigest(source),
      "OFFLINE_KEY_RETIREMENT_LEGACY_QUEUE_COPY_MISMATCH");
    }

    if (legacyDevice) {
      const legacyVersion = Number.isSafeInteger(legacyDevice.key_version)
        ? legacyDevice.key_version : 1;
      assert(sameIdentityScope(legacyDevice, binding)
        && (legacyVersion === binding.key_version || legacyVersion === transition.key_version),
      "OFFLINE_KEY_RETIREMENT_LEGACY_KEY_VERSION_UNRESOLVED");
    }

    for (const journal of journals) {
      const source = sourceById.get(journal.queue_item_id);
      const target = targetById.get(journal.queue_item_id);
      assert(source && target && journal.acceptance_receipt && journal.acceptance_verified_at
        && journal.source_digest === await sha256Hex(cryptoImpl, queueRecordDigest(source))
        && journal.source_ciphertext_digest === await sha256Hex(
          cryptoImpl, queueCiphertextDigestEnvelope(source),
        )
        && journal.target_ciphertext_digest === await sha256Hex(
          cryptoImpl, queueCiphertextDigestEnvelope(target),
        )
        && canonicalizeResearchEnvelope(target.receipt)
          === canonicalizeResearchEnvelope(journal.acceptance_receipt),
      "OFFLINE_KEY_RETIREMENT_SOURCE_OR_ACCEPTANCE_EVIDENCE_MISSING");
      validateStoredAcceptanceReceipt(journal.acceptance_receipt, successorBinding, journal.queue_item_id);
      const targetKey = await deriveResearchQueueEncryptionKey(
        cryptoImpl,
        successorKey.agreementPrivateKey,
        successorKey.agreementPublicJwk,
        successorKey.kdfSalt,
        { ...successorBinding, schema_version: target.schema_version, queue_item_id: "queue-key-derivation" },
      );
      const plaintext = await decryptResearchQueueItem(
        cryptoImpl, targetKey,
        { algorithm: target.algorithm, iv: target.iv, ciphertext: target.ciphertext, aad: target.aad },
        { ...successorBinding, queue_item_id: target.queue_item_id, schema_version: target.schema_version },
      );
      let payload;
      try { payload = JSON.parse(new TextDecoder().decode(plaintext)); }
      catch { throw new Error("OFFLINE_KEY_RETIREMENT_SUCCESSOR_PAYLOAD_INVALID"); }
      assert(payload && payload.schema_version === target.schema_version
        && payload.interview_id === journal.acceptance_receipt.interview_id
        && payload.expected_revision === journal.acceptance_receipt.previous_revision
        && Array.isArray(payload.answers)
        && payload.answers.length === journal.acceptance_receipt.saved_count,
      "OFFLINE_KEY_RETIREMENT_SUCCESSOR_PAYLOAD_BINDING_INVALID");
      const payloadDigest = await sha256Hex(
        cryptoImpl, canonicalizeResearchEnvelope(payload.answers),
      );
      assert(payloadDigest === journal.acceptance_receipt.payload_sha256.toLowerCase(),
        "OFFLINE_KEY_RETIREMENT_SUCCESSOR_PAYLOAD_DIGEST_INVALID");
      const verification = await verifyServerReceipt({
        device_id: binding.device_id,
        batch_id: journal.queue_item_id,
      });
      assert(verification?.status === "verified" && verification.receipt
        && canonicalizeResearchEnvelope(verification.receipt)
          === canonicalizeResearchEnvelope(journal.acceptance_receipt),
      "OFFLINE_KEY_RETIREMENT_SERVER_RECEIPT_RECHECK_FAILED");
    }

    const serverRetirement = await verifyServerRetirement({
      device_id: binding.device_id,
      old_key_version: binding.key_version,
      successor_key_version: transition.key_version,
    });
    assert(serverRetirement?.status === "retired"
      && serverRetirement.device_id === binding.device_id
      && serverRetirement.retired_key_version === binding.key_version
      && serverRetirement.active_key_version === transition.key_version,
    "OFFLINE_KEY_RETIREMENT_SERVER_STATE_UNCONFIRMED");

    const retiredAt = new Date(now).toISOString();
    const tx = db.transaction(
      [TRANSITION_STORE, QUEUE_STORE, QUEUE_MIGRATION_STORE, LEASE_STORE,
        KEY_VERSION_STORE, DEVICE_STORE, LEGACY_QUEUE_STORE],
      "readwrite",
    );
    const done = transactionDone(tx);
    const transitionStore = tx.objectStore(TRANSITION_STORE);
    const queueStore = tx.objectStore(QUEUE_STORE);
    const journalStore = tx.objectStore(QUEUE_MIGRATION_STORE);
    const leaseStore = tx.objectStore(LEASE_STORE);
    const keyStore = tx.objectStore(KEY_VERSION_STORE);
    const legacyDeviceStore = tx.objectStore(DEVICE_STORE);
    const legacyQueueStore = tx.objectStore(LEGACY_QUEUE_STORE);
    const [currentTransition, currentQueue, currentJournals, currentLeases,
      currentOldKey, currentLegacyDevice, currentLegacyQueue] = await Promise.all([
      requestResult(transitionStore.get(transition_id)),
      requestResult(queueStore.getAll()),
      requestResult(journalStore.getAll()),
      requestResult(leaseStore.getAll()),
      requestResult(keyStore.get([binding.device_id, binding.key_version])),
      requestResult(legacyDeviceStore.get(binding.device_id)),
      requestResult(legacyQueueStore.getAll()),
    ]);
    assert(currentTransition?.state === "activated"
      && currentTransition.old_key_version === binding.key_version
      && currentTransition.key_version === transition.key_version
      && currentTransition.activation_receipt?.manifest_digest
        === transition.activation_receipt.manifest_digest,
    "OFFLINE_KEY_RETIREMENT_STATE_CHANGED_DURING_COMMIT");
    assert(currentOldKey && sameIdentity(currentOldKey, binding),
      "OFFLINE_KEY_RETIREMENT_OLD_KEY_CHANGED_DURING_COMMIT");

    const currentSources = currentQueue.filter((item) => item.device_id === binding.device_id
      && item.key_version === binding.key_version && sameIdentity(item, binding));
    assert(currentSources.length === sourceItems.length
      && currentSources.every((item) => {
        const snapshot = sourceById.get(item.queue_item_id);
        return snapshot && queueRecordDigest(item) === queueRecordDigest(snapshot);
      }),
    "OFFLINE_KEY_RETIREMENT_SOURCE_QUEUE_CHANGED_DURING_COMMIT");
    const currentTargetItems = currentQueue.filter((item) =>
      item.device_id === binding.device_id
      && item.key_version === transition.key_version
      && (item.migration_transition_id === transition_id || journalById.has(item.queue_item_id)));
    assert(currentTargetItems.length === targetItems.length
      && targetItems.every((snapshot) => {
        const current = currentTargetItems.find((item) => item.queue_item_id === snapshot.queue_item_id);
        return current && current.migration_transition_id === transition_id
          && current.status === "accepted"
          && queueRecordDigest(current) === queueRecordDigest(snapshot);
      }),
    "OFFLINE_KEY_RETIREMENT_SUCCESSOR_QUEUE_CHANGED_DURING_COMMIT");
    const currentMigrationJournals = currentJournals.filter((entry) =>
      entry.transition_id === transition_id && entry.device_id === binding.device_id
      && entry.old_key_version === binding.key_version
      && entry.new_key_version === transition.key_version);
    assert(currentMigrationJournals.length === journals.length
      && journals.every((snapshot) => {
        const current = currentMigrationJournals.find((entry) =>
          entry.queue_item_id === snapshot.queue_item_id);
        return current && current.state === "activated"
          && current.source_digest === snapshot.source_digest
          && current.target_ciphertext_digest === snapshot.target_ciphertext_digest
          && canonicalizeResearchEnvelope(current.acceptance_receipt)
            === canonicalizeResearchEnvelope(snapshot.acceptance_receipt);
      }),
    "OFFLINE_KEY_RETIREMENT_JOURNAL_CHANGED_DURING_COMMIT");
    assert(!currentLeases.some((lease) => lease.device_id === binding.device_id
      && lease.key_version === binding.key_version && lease.expires_at > now),
    "OFFLINE_KEY_RETIREMENT_ACTIVE_LEASES_REMAIN");
    const currentLegacyForDevice = currentLegacyQueue.filter((item) =>
      item.device_id === binding.device_id);
    const currentLegacyItems = currentLegacyForDevice.filter((item) =>
      normalizeLegacyQueueRecord(item).key_version === binding.key_version);
    assert(currentLegacyItems.length === legacyItems.length
      && currentLegacyForDevice.length === legacyItems.length
      && legacyItems.every((snapshot) => {
        const current = currentLegacyItems.find((item) => item.queue_item_id === snapshot.queue_item_id);
        return current
          && queueRecordDigest(normalizeLegacyQueueRecord(current))
            === queueRecordDigest(normalizeLegacyQueueRecord(snapshot));
      }),
    "OFFLINE_KEY_RETIREMENT_LEGACY_QUEUE_CHANGED_DURING_COMMIT");

    for (const source of sourceItems) {
      queueStore.delete([source.queue_item_id, binding.key_version]);
    }
    for (const target of targetItems) {
      queueStore.delete([target.queue_item_id, transition.key_version]);
    }
    for (const legacy of legacyItems) legacyQueueStore.delete(legacy.queue_item_id);
    for (const lease of currentLeases.filter((entry) => entry.device_id === binding.device_id
      && entry.key_version === binding.key_version)) {
      leaseStore.delete(lease.queue_item_id);
    }
    keyStore.delete([binding.device_id, binding.key_version]);
    if (currentLegacyDevice) {
      const legacyVersion = Number.isSafeInteger(currentLegacyDevice.key_version)
        ? currentLegacyDevice.key_version : 1;
      assert(sameIdentityScope(currentLegacyDevice, binding)
        && (legacyVersion === binding.key_version || legacyVersion === transition.key_version),
      "OFFLINE_KEY_RETIREMENT_LEGACY_KEY_CHANGED_DURING_COMMIT");
      if (legacyVersion === binding.key_version) {
        legacyDeviceStore.delete(binding.device_id);
      }
    }
    currentTransition.state = "retired";
    currentTransition.retired_at = retiredAt;
    currentTransition.retirement_receipt = {
      status: serverRetirement.status,
      retired_key_version: serverRetirement.retired_key_version,
      active_key_version: serverRetirement.active_key_version,
      confirmed_at: retiredAt,
    };
    currentTransition.updated_at = retiredAt;
    transitionStore.put(currentTransition);
    await done;
    return {
      status: "retired",
      transition_id,
      retired_key_version: binding.key_version,
      active_key_version: transition.key_version,
      removed_source_items: sourceItems.length,
      removed_legacy_copies: legacyItems.length,
      old_key_removed: true,
    };
  } finally {
    db.close();
  }
}

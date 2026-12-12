const DB_NAME = "torro-bah-research-device-vault";
const DB_VERSION = 1;
const STORE_NAME = "device-keys";

function fail(message) { throw new TypeError(message); }
function requestResult(request) {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(new Error("DEVICE_KEY_VAULT_REQUEST_FAILED"));
  });
}
function transactionDone(transaction) {
  return new Promise((resolve, reject) => {
    transaction.oncomplete = () => resolve();
    transaction.onabort = () => reject(new Error("DEVICE_KEY_VAULT_TRANSACTION_ABORTED"));
    transaction.onerror = () => reject(new Error("DEVICE_KEY_VAULT_TRANSACTION_FAILED"));
  });
}
function validateIdentity(value) {
  const fields = ["deviceId", "userId", "vdcId", "studyId", "assignmentId"];
  if (!value || typeof value !== "object") fail("DEVICE_KEY_VAULT_IDENTITY_REQUIRED");
  for (const field of fields) {
    if (typeof value[field] !== "string" || !value[field].trim() || value[field].length > 120) {
      fail("DEVICE_KEY_VAULT_IDENTITY_INVALID");
    }
  }
  const keyVersion = value.keyVersion ?? 1;
  if (!Number.isSafeInteger(keyVersion) || keyVersion < 1) fail("DEVICE_KEY_VAULT_VERSION_INVALID");
  return { deviceId: value.deviceId, userId: value.userId, vdcId: value.vdcId,
    studyId: value.studyId, assignmentId: value.assignmentId, keyVersion };
}
function validatePrivateKey(key, algorithm, usage) {
  if (!key || key.type !== "private" || key.extractable !== false
    || key.algorithm?.name !== algorithm || key.algorithm?.namedCurve !== "P-256"
    || !key.usages?.includes(usage)) fail("DEVICE_PRIVATE_KEY_REQUIREMENTS_NOT_MET");
}
function validateRecord(record) {
  if (!record || typeof record !== "object") fail("DEVICE_KEY_VAULT_RECORD_INVALID");
  validateIdentity(record);
  validatePrivateKey(record.signingPrivateKey, "ECDSA", "sign");
  validatePrivateKey(record.agreementPrivateKey, "ECDH", "deriveBits");
  return record;
}

/**
 * Origin-local storage for non-exportable device private CryptoKeys.
 * This is persistence, not hardware-backed protection, backup, or recovery.
 */
export function createResearchDeviceKeyVault(options = {}) {
  const indexedDBImpl = options.indexedDBImpl ?? globalThis.indexedDB;
  if (!indexedDBImpl?.open) fail("DEVICE_KEY_VAULT_INDEXEDDB_UNAVAILABLE");
  let databasePromise;

  function open() {
    if (!databasePromise) {
      databasePromise = new Promise((resolve, reject) => {
        const request = indexedDBImpl.open(options.databaseName ?? DB_NAME, DB_VERSION);
        request.onupgradeneeded = () => {
          const db = request.result;
          if (!db.objectStoreNames.contains(STORE_NAME)) {
            db.createObjectStore(STORE_NAME, { keyPath: "deviceId" });
          }
        };
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(new Error("DEVICE_KEY_VAULT_OPEN_FAILED"));
        request.onblocked = () => reject(new Error("DEVICE_KEY_VAULT_OPEN_BLOCKED"));
      }).catch(error => {
        databasePromise = null;
        throw error;
      });
    }
    return databasePromise;
  }

  return Object.freeze({
    async save(input) {
      const identity = validateIdentity(input);
      validatePrivateKey(input.signingPrivateKey, "ECDSA", "sign");
      validatePrivateKey(input.agreementPrivateKey, "ECDH", "deriveBits");
      const db = await open();
      const authorizationId = input.authorizationId;
      if (typeof authorizationId !== "string" || !authorizationId.trim() || authorizationId.length > 120) {
        fail("DEVICE_KEY_VAULT_AUTHORIZATION_INVALID");
      }
      const validatePublicJwk = jwk => jwk && jwk.kty === "EC" && jwk.crv === "P-256"
        && typeof jwk.x === "string" && typeof jwk.y === "string";
      if (!validatePublicJwk(input.signingPublicJwk) || !validatePublicJwk(input.agreementPublicJwk)) {
        fail("DEVICE_KEY_VAULT_PUBLIC_KEY_INVALID");
      }
      const record = { ...identity, authorizationId,
        signingPublicJwk: input.signingPublicJwk, agreementPublicJwk: input.agreementPublicJwk,
        signingPrivateKey: input.signingPrivateKey,
        agreementPrivateKey: input.agreementPrivateKey, savedAt: new Date().toISOString() };
      const tx = db.transaction(STORE_NAME, "readwrite");
      tx.objectStore(STORE_NAME).put(record);
      await transactionDone(tx);
      const stored = await this.get(identity.deviceId);
      validateRecord(stored);
      if (stored.userId !== identity.userId || stored.vdcId !== identity.vdcId
        || stored.studyId !== identity.studyId || stored.assignmentId !== identity.assignmentId
        || stored.keyVersion !== identity.keyVersion) fail("DEVICE_KEY_VAULT_READBACK_MISMATCH");
      return { deviceId: stored.deviceId, keyVersion: stored.keyVersion, savedAt: stored.savedAt };
    },
    async rebind(previousDeviceId, nextIdentity) {
      if (typeof previousDeviceId !== "string" || !previousDeviceId.trim()) fail("DEVICE_KEY_VAULT_DEVICE_ID_REQUIRED");
      const identity = validateIdentity(nextIdentity);
      const db = await open();
      const tx = db.transaction(STORE_NAME, "readwrite");
      const store = tx.objectStore(STORE_NAME);
      const previous = await requestResult(store.get(previousDeviceId));
      if (!previous) {
        tx.abort();
        fail("DEVICE_KEY_VAULT_PENDING_KEY_NOT_FOUND");
      }
      if (previous.userId !== identity.userId || previous.vdcId !== identity.vdcId
        || previous.studyId !== identity.studyId || previous.assignmentId !== identity.assignmentId
        || previous.keyVersion !== identity.keyVersion) {
        tx.abort();
        fail("DEVICE_KEY_VAULT_REBIND_SCOPE_MISMATCH");
      }
      if (previousDeviceId !== identity.deviceId && await requestResult(store.get(identity.deviceId))) {
        tx.abort();
        fail("DEVICE_KEY_VAULT_DEVICE_ALREADY_EXISTS");
      }
      const record = { ...previous, deviceId: identity.deviceId };
      store.put(record);
      if (previousDeviceId !== identity.deviceId) store.delete(previousDeviceId);
      await transactionDone(tx);
      const stored = await this.get(identity.deviceId);
      validateRecord(stored);
      return { deviceId: stored.deviceId, keyVersion: stored.keyVersion, savedAt: stored.savedAt };
    },
    async listPendingForUser(userId, vdcId) {
      if (typeof userId !== "string" || !userId.trim()
        || typeof vdcId !== "string" || !vdcId.trim()) fail("DEVICE_KEY_VAULT_SCOPE_REQUIRED");
      const db = await open();
      const tx = db.transaction(STORE_NAME, "readonly");
      const records = await requestResult(tx.objectStore(STORE_NAME).getAll());
      await transactionDone(tx);
      return records.filter(record => record.userId === userId && record.vdcId === vdcId
        && record.deviceId.startsWith("pending-"))
        .map(record => {
          validateRecord(record);
          return {
            deviceId: record.deviceId, userId: record.userId, vdcId: record.vdcId,
            studyId: record.studyId, assignmentId: record.assignmentId,
            authorizationId: record.authorizationId, keyVersion: record.keyVersion,
            signingPublicJwk: record.signingPublicJwk,
            agreementPublicJwk: record.agreementPublicJwk, savedAt: record.savedAt
          };
        });
    },
    async get(deviceId) {
      if (typeof deviceId !== "string" || !deviceId.trim()) fail("DEVICE_KEY_VAULT_DEVICE_ID_REQUIRED");
      const db = await open();
      const tx = db.transaction(STORE_NAME, "readonly");
      const result = await requestResult(tx.objectStore(STORE_NAME).get(deviceId));
      await transactionDone(tx);
      return result ? validateRecord(result) : null;
    },
    async remove(deviceId) {
      if (typeof deviceId !== "string" || !deviceId.trim()) fail("DEVICE_KEY_VAULT_DEVICE_ID_REQUIRED");
      const db = await open();
      const tx = db.transaction(STORE_NAME, "readwrite");
      tx.objectStore(STORE_NAME).delete(deviceId);
      await transactionDone(tx);
      return true;
    },
    async close() {
      if (databasePromise) {
        const db = await databasePromise;
        db.close();
        databasePromise = null;
      }
    },
  });
}

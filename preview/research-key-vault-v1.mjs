/*
 * IndexedDB vault for non-extractable research device private CryptoKeys.
 * Stores key objects only; never exports private key bytes or stores respondent data.
 * Not yet imported by the application. Browser-profile/XSS compromise remains a risk.
 */
const DB_NAME = "torro-bah-research-device-vault";
const DB_VERSION = 1;
const STORE_NAME = "device-keys";

function assertEnvironment() {
  if (!globalThis.indexedDB) throw new Error("SECURE_DEVICE_KEY_STORAGE_UNAVAILABLE");
}
function validateDeviceId(value) {
  if (typeof value !== "string" || !value.trim() || value.length > 160) throw new Error("INVALID_DEVICE_ID");
}
function validatePair(pair) {
  const key = pair?.privateKey;
  const jwk = pair?.publicKeyJwk;
  if (!key || key.type !== "private" || key.extractable !== false ||
      key.algorithm?.name !== "ECDH" || key.algorithm?.namedCurve !== "P-256" ||
      !key.usages.includes("deriveBits")) throw new Error("NON_EXTRACTABLE_ECDH_PRIVATE_KEY_REQUIRED");
  if (!jwk || jwk.kty !== "EC" || jwk.crv !== "P-256" ||
      typeof jwk.x !== "string" || typeof jwk.y !== "string" || "d" in jwk) {
    throw new Error("PUBLIC_DEVICE_KEY_REQUIRED");
  }
}

function validateProofPair(pair) {
  const key = pair?.privateKey;
  const jwk = pair?.publicKeyJwk;
  if (!key || key.type !== "private" || key.extractable !== false ||
      key.algorithm?.name !== "ECDSA" || key.algorithm?.namedCurve !== "P-256" ||
      !key.usages.includes("sign")) throw new Error("NON_EXTRACTABLE_ECDSA_PROOF_KEY_REQUIRED");
  if (!jwk || jwk.kty !== "EC" || jwk.crv !== "P-256" ||
      typeof jwk.x !== "string" || typeof jwk.y !== "string" || "d" in jwk) {
    throw new Error("PUBLIC_DEVICE_PROOF_KEY_REQUIRED");
  }
}
function openVault() {
  assertEnvironment();
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, DB_VERSION);
    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains(STORE_NAME)) db.createObjectStore(STORE_NAME, { keyPath: "deviceId" });
    };
    request.onsuccess = () => {
      const db = request.result;
      db.onversionchange = () => db.close();
      resolve(db);
    };
    request.onerror = () => reject(new Error("DEVICE_KEY_VAULT_OPEN_FAILED"));
    request.onblocked = () => reject(new Error("DEVICE_KEY_VAULT_BLOCKED"));
  });
}
function requestValue(request) {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(new Error("DEVICE_KEY_VAULT_REQUEST_FAILED"));
  });
}
function transactionDone(transaction) {
  return new Promise((resolve, reject) => {
    transaction.oncomplete = () => resolve();
    transaction.onerror = () => reject(new Error("DEVICE_KEY_VAULT_TRANSACTION_FAILED"));
    transaction.onabort = () => reject(new Error("DEVICE_KEY_VAULT_TRANSACTION_ABORTED"));
  });
}
function metadata(record) {
  return {
    deviceId: record.deviceId,
    algorithm: record.algorithm,
    publicKeyJwk: record.publicKeyJwk,
    proofAlgorithm: record.proofAlgorithm ?? null,
    proofPublicKeyJwk: record.proofPublicKeyJwk ?? null,
    hasProofSigningKey: Boolean(record.proofPrivateKey),
    createdAt: record.createdAt,
    updatedAt: record.updatedAt,
    localState: "not-enrolled"
  };
}
export async function storeDevicePrivateKey({ deviceId, keyPair, proofKeyPair }) {
  validateDeviceId(deviceId);
  validatePair(keyPair);
  if (proofKeyPair) validateProofPair(proofKeyPair);
  const db = await openVault();
  try {
    const tx = db.transaction(STORE_NAME, "readwrite");
    const done = transactionDone(tx);
    const store = tx.objectStore(STORE_NAME);
    const existing = await requestValue(store.get(deviceId));
    const now = new Date().toISOString();
    const record = {
      deviceId,
      algorithm: "ECDH-P256",
      privateKey: keyPair.privateKey,
      publicKeyJwk: {
        kty: "EC", crv: "P-256",
        x: keyPair.publicKeyJwk.x, y: keyPair.publicKeyJwk.y,
        ext: true, key_ops: []
      },
      proofPrivateKey: proofKeyPair?.privateKey ?? existing?.proofPrivateKey ?? null,
      proofPublicKeyJwk: proofKeyPair ? {
        kty: "EC", crv: "P-256",
        x: proofKeyPair.publicKeyJwk.x, y: proofKeyPair.publicKeyJwk.y,
        ext: true, key_ops: ["verify"]
      } : existing?.proofPublicKeyJwk ?? null,
      proofAlgorithm: proofKeyPair ? "ECDSA-P256-SHA256" : existing?.proofAlgorithm ?? null,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now
    };
    store.put(record);
    await done;
    return metadata(record);
  } catch (error) {
    throw error;
  } finally {
    db.close();
  }
}
export async function loadDevicePrivateKey(deviceId) {
  validateDeviceId(deviceId);
  const db = await openVault();
  try {
    const tx = db.transaction(STORE_NAME, "readonly");
    const done = transactionDone(tx);
    const record = await requestValue(tx.objectStore(STORE_NAME).get(deviceId));
    await done;
    if (!record) return null;
    validatePair({ privateKey: record.privateKey, publicKeyJwk: record.publicKeyJwk });
    return {
      deviceId: record.deviceId,
      algorithm: record.algorithm,
      privateKey: record.privateKey,
      publicKeyJwk: record.publicKeyJwk,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt
    };
  } finally {
    db.close();
  }
}
export async function loadDeviceKeyBundle(deviceId) {
  validateDeviceId(deviceId);
  const db = await openVault();
  try {
    const tx = db.transaction(STORE_NAME, "readonly");
    const done = transactionDone(tx);
    const record = await requestValue(tx.objectStore(STORE_NAME).get(deviceId));
    await done;
    if (!record) return null;
    validatePair({ privateKey: record.privateKey, publicKeyJwk: record.publicKeyJwk });
    if (record.proofPrivateKey || record.proofPublicKeyJwk) {
      validateProofPair({ privateKey: record.proofPrivateKey, publicKeyJwk: record.proofPublicKeyJwk });
    }
    return {
      deviceId: record.deviceId,
      algorithm: record.algorithm,
      privateKey: record.privateKey,
      publicKeyJwk: record.publicKeyJwk,
      proofAlgorithm: record.proofAlgorithm ?? null,
      proofPrivateKey: record.proofPrivateKey ?? null,
      proofPublicKeyJwk: record.proofPublicKeyJwk ?? null,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt
    };
  } finally {
    db.close();
  }
}

export async function listDeviceKeyMetadata() {
  const db = await openVault();
  try {
    const tx = db.transaction(STORE_NAME, "readonly");
    const done = transactionDone(tx);
    const records = await requestValue(tx.objectStore(STORE_NAME).getAll());
    await done;
    return records.map(metadata);
  } finally {
    db.close();
  }
}
export async function deleteDevicePrivateKey(deviceId) {
  validateDeviceId(deviceId);
  const db = await openVault();
  try {
    const tx = db.transaction(STORE_NAME, "readwrite");
    const done = transactionDone(tx);
    tx.objectStore(STORE_NAME).delete(deviceId);
    await done;
    return true;
  } finally {
    db.close();
  }
}
export const researchDeviceVaultInfo = Object.freeze({
  database: DB_NAME,
  version: DB_VERSION,
  storesPrivateCryptoKeyObjects: true,
  storesProofSigningKeyObjects: true,
  exportsPrivateKeyBytes: false,
  storesRespondentData: false
});

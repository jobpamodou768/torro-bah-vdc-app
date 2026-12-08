const DATABASE_NAME = "torro-bah-research-device-keys";
const DATABASE_VERSION = 2;
const STORE_NAME = "deviceKeys";

function openDatabase() {
  if (!globalThis.indexedDB) throw new Error("SECURE_DEVICE_KEY_STORAGE_UNAVAILABLE");
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DATABASE_NAME, DATABASE_VERSION);
    request.onupgradeneeded = () => {
      const database = request.result;
      if (!database.objectStoreNames.contains(STORE_NAME)) {
        database.createObjectStore(STORE_NAME, { keyPath: "deviceRegistrationId" });
      }
      if (!database.objectStoreNames.contains("studyKeys")) {
        database.createObjectStore("studyKeys", { keyPath: "studyKeyId" });
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error ?? new Error("DEVICE_KEY_DATABASE_OPEN_FAILED"));
    request.onblocked = () => reject(new Error("DEVICE_KEY_DATABASE_UPGRADE_BLOCKED"));
  });
}

function transactionComplete(transaction) {
  return new Promise((resolve, reject) => {
    transaction.oncomplete = () => resolve();
    transaction.onerror = () => reject(transaction.error ?? new Error("DEVICE_KEY_TRANSACTION_FAILED"));
    transaction.onabort = () => reject(transaction.error ?? new Error("DEVICE_KEY_TRANSACTION_ABORTED"));
  });
}

function validateKeyMaterial(keyMaterial) {
  const encryptionKey = keyMaterial?.encryptionPrivateKey;
  const signingKey = keyMaterial?.signingPrivateKey;
  if (!encryptionKey || encryptionKey.type !== "private"
    || encryptionKey.algorithm?.name !== "ECDH"
    || encryptionKey.algorithm?.namedCurve !== "P-256"
    || encryptionKey.extractable !== false
    || !encryptionKey.usages.includes("deriveKey")
    || !encryptionKey.usages.includes("deriveBits")
    || !signingKey || signingKey.type !== "private"
    || signingKey.algorithm?.name !== "ECDSA"
    || signingKey.algorithm?.namedCurve !== "P-256"
    || signingKey.extractable !== false
    || !signingKey.usages.includes("sign")
    || keyMaterial.platform !== "pwa"
    || keyMaterial.assuranceLevel !== "browser_non_hardware") {
    throw new TypeError("INVALID_NON_EXTRACTABLE_DEVICE_KEY_MATERIAL");
  }
}

export async function saveResearchDeviceKeys(deviceRegistrationId, keyMaterial) {
  if (typeof deviceRegistrationId !== "string" || !deviceRegistrationId.trim()) {
    throw new TypeError("DEVICE_REGISTRATION_ID_REQUIRED");
  }
  validateKeyMaterial(keyMaterial);
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    transaction.objectStore(STORE_NAME).add({
      deviceRegistrationId,
      platform: keyMaterial.platform,
      assuranceLevel: keyMaterial.assuranceLevel,
      encryptionPublicKeyJwk: keyMaterial.encryptionPublicKeyJwk,
      signingPublicKeyJwk: keyMaterial.signingPublicKeyJwk,
      encryptionKeyFingerprint: keyMaterial.encryptionKeyFingerprint,
      signingKeyFingerprint: keyMaterial.signingKeyFingerprint,
      encryptionPrivateKey: keyMaterial.encryptionPrivateKey,
      signingPrivateKey: keyMaterial.signingPrivateKey,
      createdAt: new Date().toISOString()
    });
    await done;
  } finally {
    database.close();
  }
}

export async function loadResearchDeviceKeys(deviceRegistrationId) {
  if (typeof deviceRegistrationId !== "string" || !deviceRegistrationId.trim()) {
    throw new TypeError("DEVICE_REGISTRATION_ID_REQUIRED");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readonly");
    const done = transactionComplete(transaction);
    const request = transaction.objectStore(STORE_NAME).get(deviceRegistrationId);
    const result = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? null);
      request.onerror = () => reject(request.error ?? new Error("DEVICE_KEY_READ_FAILED"));
    });
    await done;
    if (!result) return null;
    validateKeyMaterial(result);
    return result;
  } finally {
    database.close();
  }
}

export async function deleteResearchDeviceKeys(deviceRegistrationId) {
  if (typeof deviceRegistrationId !== "string" || !deviceRegistrationId.trim()) {
    throw new TypeError("DEVICE_REGISTRATION_ID_REQUIRED");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    transaction.objectStore(STORE_NAME).delete(deviceRegistrationId);
    await done;
  } finally {
    database.close();
  }
}

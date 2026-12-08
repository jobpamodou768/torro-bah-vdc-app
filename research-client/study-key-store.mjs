const DATABASE_NAME = "torro-bah-research-device-keys";
const DATABASE_VERSION = 3;
const STORE_NAME = "studyKeys";

function openDatabase() {
  if (!globalThis.indexedDB) throw new Error("SECURE_STUDY_KEY_STORAGE_UNAVAILABLE");
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DATABASE_NAME, DATABASE_VERSION);
    request.onupgradeneeded = event => {
      const database = request.result;
      const transaction = request.transaction;
      if (!database.objectStoreNames.contains("deviceKeys")) {
        database.createObjectStore("deviceKeys", { keyPath: "deviceRegistrationId" });
      }
      let store;
      if (!database.objectStoreNames.contains(STORE_NAME)) {
        store = database.createObjectStore(STORE_NAME, { keyPath: "studyKeyId" });
      } else {
        store = transaction.objectStore(STORE_NAME);
      }
      if (!store.indexNames.contains("byDeviceRegistrationId")) {
        store.createIndex("byDeviceRegistrationId", "deviceRegistrationId", { unique: false });
      }
      // Version 2 cached unwrapped study keys without binding them to a device.
      // They cannot be safely attributed, so purge them during the version-3 upgrade.
      if (event.oldVersion > 0 && event.oldVersion < 3) store.clear();
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error ?? new Error("STUDY_KEY_DATABASE_OPEN_FAILED"));
    request.onblocked = () => reject(new Error("STUDY_KEY_DATABASE_UPGRADE_BLOCKED"));
  });
}

function transactionComplete(transaction) {
  return new Promise((resolve, reject) => {
    transaction.oncomplete = () => resolve();
    transaction.onerror = () => reject(transaction.error ?? new Error("STUDY_KEY_TRANSACTION_FAILED"));
    transaction.onabort = () => reject(transaction.error ?? new Error("STUDY_KEY_TRANSACTION_ABORTED"));
  });
}

function validateStudyKey(dataKey) {
  if (!dataKey || dataKey.type !== "secret"
    || dataKey.algorithm?.name !== "AES-GCM"
    || dataKey.algorithm?.length !== 256
    || dataKey.extractable !== false
    || !dataKey.usages.includes("encrypt")
    || !dataKey.usages.includes("decrypt")) {
    throw new TypeError("INVALID_NON_EXTRACTABLE_STUDY_DATA_KEY");
  }
}

function makeId(deviceRegistrationId, vdcId, studyId, keyVersion) {
  if (typeof deviceRegistrationId !== "string" || !deviceRegistrationId.trim()
    || typeof vdcId !== "string" || !vdcId
    || typeof studyId !== "string" || !studyId
    || !Number.isInteger(keyVersion) || keyVersion < 1) {
    throw new TypeError("INVALID_DEVICE_SCOPED_STUDY_KEY_IDENTITY");
  }
  return [deviceRegistrationId, vdcId, studyId, keyVersion].join("|");
}

function validateEnvelope(envelope, deviceRegistrationId, vdcId, studyId, keyVersion) {
  if (!envelope || envelope.recipientDeviceRegistrationId !== deviceRegistrationId
    || envelope.vdcId !== vdcId || envelope.studyId !== studyId
    || envelope.keyVersion !== keyVersion
    || typeof envelope.wrappedStudyKey !== "string"
    || typeof envelope.ephemeralPublicKeyJwk !== "object"
    || typeof envelope.hkdfSalt !== "string") {
    throw new TypeError("STUDY_KEY_ENVELOPE_DEVICE_CONTEXT_MISMATCH");
  }
}

export async function saveResearchStudyKey(
  deviceRegistrationId, vdcId, studyId, keyVersion, dataKey, envelope
) {
  const studyKeyId = makeId(deviceRegistrationId, vdcId, studyId, keyVersion);
  validateStudyKey(dataKey);
  validateEnvelope(envelope, deviceRegistrationId, vdcId, studyId, keyVersion);
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    transaction.objectStore(STORE_NAME).add({
      studyKeyId, deviceRegistrationId, vdcId, studyId, keyVersion, dataKey,
      envelope,
      createdAt: new Date().toISOString()
    });
    await done;
  } finally {
    database.close();
  }
}

export async function loadResearchStudyKey(deviceRegistrationId, vdcId, studyId, keyVersion) {
  const studyKeyId = makeId(deviceRegistrationId, vdcId, studyId, keyVersion);
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readonly");
    const done = transactionComplete(transaction);
    const request = transaction.objectStore(STORE_NAME).get(studyKeyId);
    const result = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? null);
      request.onerror = () => reject(request.error ?? new Error("STUDY_KEY_READ_FAILED"));
    });
    await done;
    if (!result) return null;
    validateStudyKey(result.dataKey);
    validateEnvelope(result.envelope, deviceRegistrationId, vdcId, studyId, keyVersion);
    return result;
  } finally {
    database.close();
  }
}

export async function listResearchStudyKeyVersions(deviceRegistrationId, vdcId, studyId) {
  if (typeof deviceRegistrationId !== "string" || !deviceRegistrationId.trim()
    || typeof vdcId !== "string" || !vdcId || typeof studyId !== "string" || !studyId) {
    throw new TypeError("INVALID_DEVICE_SCOPED_STUDY_KEY_IDENTITY");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readonly");
    const done = transactionComplete(transaction);
    const request = transaction.objectStore(STORE_NAME).index("byDeviceRegistrationId")
      .getAll(deviceRegistrationId);
    const rows = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? []);
      request.onerror = () => reject(request.error ?? new Error("STUDY_KEY_LIST_FAILED"));
    });
    await done;
    return rows.filter(row => row.vdcId === vdcId && row.studyId === studyId)
      .map(row => ({
        keyVersion: row.keyVersion,
        createdAt: row.createdAt,
        recipientDeviceRegistrationId: row.envelope.recipientDeviceRegistrationId
      }))
      .sort((a, b) => a.keyVersion - b.keyVersion);
  } finally {
    database.close();
  }
}

export async function deleteResearchStudyKey(deviceRegistrationId, vdcId, studyId, keyVersion) {
  const studyKeyId = makeId(deviceRegistrationId, vdcId, studyId, keyVersion);
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    transaction.objectStore(STORE_NAME).delete(studyKeyId);
    await done;
  } finally {
    database.close();
  }
}

const DATABASE_NAME = "torro-bah-research-device-keys";
const DATABASE_VERSION = 2;
const STORE_NAME = "studyKeys";

function openDatabase() {
  if (!globalThis.indexedDB) throw new Error("SECURE_STUDY_KEY_STORAGE_UNAVAILABLE");
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DATABASE_NAME, DATABASE_VERSION);
    request.onupgradeneeded = () => {
      const database = request.result;
      if (!database.objectStoreNames.contains("deviceKeys")) {
        database.createObjectStore("deviceKeys", { keyPath: "deviceRegistrationId" });
      }
      if (!database.objectStoreNames.contains(STORE_NAME)) {
        database.createObjectStore(STORE_NAME, { keyPath: "studyKeyId" });
      }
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

function makeId(vdcId, studyId, keyVersion) {
  if (typeof vdcId !== "string" || !vdcId
    || typeof studyId !== "string" || !studyId
    || !Number.isInteger(keyVersion) || keyVersion < 1) {
    throw new TypeError("INVALID_STUDY_KEY_IDENTITY");
  }
  return vdcId + "|" + studyId + "|" + keyVersion;
}

export async function saveResearchStudyKey(vdcId, studyId, keyVersion, dataKey, envelopes) {
  const studyKeyId = makeId(vdcId, studyId, keyVersion);
  validateStudyKey(dataKey);
  if (!Array.isArray(envelopes) || envelopes.length < 1 || envelopes.length > 100) {
    throw new TypeError("STUDY_KEY_ENVELOPES_REQUIRED");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    transaction.objectStore(STORE_NAME).add({
      studyKeyId, vdcId, studyId, keyVersion, dataKey,
      envelopes,
      createdAt: new Date().toISOString()
    });
    await done;
  } finally {
    database.close();
  }
}

export async function loadResearchStudyKey(vdcId, studyId, keyVersion) {
  const studyKeyId = makeId(vdcId, studyId, keyVersion);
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
    return result;
  } finally {
    database.close();
  }
}

export async function listResearchStudyKeyVersions(vdcId, studyId) {
  if (typeof vdcId !== "string" || !vdcId || typeof studyId !== "string" || !studyId) {
    throw new TypeError("INVALID_STUDY_KEY_IDENTITY");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readonly");
    const done = transactionComplete(transaction);
    const request = transaction.objectStore(STORE_NAME).getAll();
    const rows = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? []);
      request.onerror = () => reject(request.error ?? new Error("STUDY_KEY_LIST_FAILED"));
    });
    await done;
    return rows.filter(row => row.vdcId === vdcId && row.studyId === studyId)
      .map(row => ({
        keyVersion: row.keyVersion,
        createdAt: row.createdAt,
        recipientDeviceRegistrationIds: row.envelopes.map(item => item.recipientDeviceRegistrationId)
      }))
      .sort((a, b) => a.keyVersion - b.keyVersion);
  } finally {
    database.close();
  }
}

export async function deleteResearchStudyKey(vdcId, studyId, keyVersion) {
  const studyKeyId = makeId(vdcId, studyId, keyVersion);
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

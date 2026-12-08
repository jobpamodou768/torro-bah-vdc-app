const DATABASE_NAME = "torro-bah-research-offline-queue";
const DATABASE_VERSION = 1;
const STORE_NAME = "batches";
const ENCODER = new TextEncoder();
const DECODER = new TextDecoder();
const BATCH_ALGORITHM = "AES-256-GCM-LOCAL-BATCH-V1";
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const STATUSES = new Set(["pending", "sending", "failed"]);

function toBase64Url(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function fromBase64Url(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]+$/.test(value)) {
    throw new TypeError("INVALID_OFFLINE_BATCH_ENCODING");
  }
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4);
  return Uint8Array.from(atob(padded), character => character.charCodeAt(0));
}

function validateDataKey(key) {
  if (!key || key.type !== "secret" || key.algorithm?.name !== "AES-GCM"
    || key.algorithm?.length !== 256 || key.extractable !== false
    || !key.usages.includes("encrypt") || !key.usages.includes("decrypt")) {
    throw new TypeError("INVALID_NON_EXTRACTABLE_OFFLINE_BATCH_KEY");
  }
}

function validateContext(context) {
  const required = ["vdcId", "studyId", "interviewId", "deviceRegistrationId", "clientBatchId"];
  if (!context || required.some(key => typeof context[key] !== "string" || !context[key].trim())
    || !UUID_PATTERN.test(context.clientBatchId)
    || !Number.isInteger(context.keyVersion) || context.keyVersion < 1
    || !Number.isInteger(context.expectedRevision) || context.expectedRevision < 0
    || context.schemaVersion !== 1) {
    throw new TypeError("INVALID_OFFLINE_BATCH_CONTEXT");
  }
  return Object.freeze({
    vdcId: context.vdcId,
    studyId: context.studyId,
    interviewId: context.interviewId,
    deviceRegistrationId: context.deviceRegistrationId,
    clientBatchId: context.clientBatchId,
    keyVersion: context.keyVersion,
    expectedRevision: context.expectedRevision,
    schemaVersion: context.schemaVersion
  });
}

function additionalAuthenticatedData(context) {
  return ENCODER.encode(JSON.stringify({
    algorithm: BATCH_ALGORITHM,
    aadVersion: 1,
    vdcId: context.vdcId,
    studyId: context.studyId,
    interviewId: context.interviewId,
    deviceRegistrationId: context.deviceRegistrationId,
    clientBatchId: context.clientBatchId,
    keyVersion: context.keyVersion,
    expectedRevision: context.expectedRevision,
    schemaVersion: context.schemaVersion
  }));
}

function validateBatchPayload(payload) {
  if (!Array.isArray(payload) || payload.length < 1 || payload.length > 500) {
    throw new TypeError("OFFLINE_BATCH_RESPONSE_COUNT_INVALID");
  }
  for (const item of payload) {
    if (!item || typeof item !== "object" || Array.isArray(item)
      || typeof item.question_id !== "string" || !item.question_id
      || typeof item.answer_status !== "string") {
      throw new TypeError("OFFLINE_BATCH_RESPONSE_SHAPE_INVALID");
    }
    if (Object.hasOwn(item, "actor_user_id") || Object.hasOwn(item, "vdc_id")
      || Object.hasOwn(item, "device_registration_id") || Object.hasOwn(item, "interview_id")) {
      throw new TypeError("OFFLINE_BATCH_CLIENT_CANNOT_SET_SERVER_METADATA");
    }
    if (Object.hasOwn(item, "ciphertext_base64") && Object.hasOwn(item, "answer_value")) {
      throw new TypeError("OFFLINE_BATCH_CANNOT_MIX_PLAINTEXT_AND_CIPHERTEXT");
    }
  }
  return payload;
}

export async function encryptResearchOfflineBatch(payload, dataKey, rawContext) {
  validateDataKey(dataKey);
  const context = validateContext(rawContext);
  validateBatchPayload(payload);
  const plaintext = ENCODER.encode(JSON.stringify(payload));
  if (plaintext.byteLength < 2 || plaintext.byteLength > 2 * 1024 * 1024) {
    plaintext.fill(0);
    throw new TypeError("OFFLINE_BATCH_SIZE_OUT_OF_RANGE");
  }
  const iv = crypto.getRandomValues(new Uint8Array(12));
  try {
    const ciphertext = await crypto.subtle.encrypt(
      { name: "AES-GCM", iv, additionalData: additionalAuthenticatedData(context), tagLength: 128 },
      dataKey,
      plaintext
    );
    return Object.freeze({
      algorithm: BATCH_ALGORITHM,
      aadVersion: 1,
      ...context,
      iv: toBase64Url(iv),
      ciphertext: toBase64Url(new Uint8Array(ciphertext)),
      status: "pending",
      createdAt: new Date().toISOString()
    });
  } finally {
    plaintext.fill(0);
  }
}

export async function decryptResearchOfflineBatch(envelope, dataKey, expectedRawContext) {
  validateDataKey(dataKey);
  const expectedContext = validateContext(expectedRawContext);
  if (!envelope || envelope.algorithm !== BATCH_ALGORITHM || envelope.aadVersion !== 1
    || Object.keys(expectedContext).some(key => envelope[key] !== expectedContext[key])) {
    throw new TypeError("OFFLINE_BATCH_CONTEXT_MISMATCH");
  }
  const iv = fromBase64Url(envelope.iv);
  const ciphertext = fromBase64Url(envelope.ciphertext);
  if (iv.byteLength !== 12 || ciphertext.byteLength < 18 || ciphertext.byteLength > 2 * 1024 * 1024 + 16) {
    throw new TypeError("OFFLINE_BATCH_CIPHERTEXT_INVALID");
  }
  const plaintext = new Uint8Array(await crypto.subtle.decrypt(
    { name: "AES-GCM", iv, additionalData: additionalAuthenticatedData(expectedContext), tagLength: 128 },
    dataKey,
    ciphertext
  ));
  try {
    const payload = JSON.parse(DECODER.decode(plaintext));
    return validateBatchPayload(payload);
  } finally {
    plaintext.fill(0);
  }
}

function openDatabase() {
  if (!globalThis.indexedDB) throw new Error("SECURE_OFFLINE_QUEUE_STORAGE_UNAVAILABLE");
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DATABASE_NAME, DATABASE_VERSION);
    request.onupgradeneeded = () => {
      const database = request.result;
      if (!database.objectStoreNames.contains(STORE_NAME)) {
        database.createObjectStore(STORE_NAME, { keyPath: "queueId" });
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error ?? new Error("OFFLINE_QUEUE_DATABASE_OPEN_FAILED"));
    request.onblocked = () => reject(new Error("OFFLINE_QUEUE_DATABASE_UPGRADE_BLOCKED"));
  });
}

function transactionComplete(transaction) {
  return new Promise((resolve, reject) => {
    transaction.oncomplete = () => resolve();
    transaction.onerror = () => reject(transaction.error ?? new Error("OFFLINE_QUEUE_TRANSACTION_FAILED"));
    transaction.onabort = () => reject(transaction.error ?? new Error("OFFLINE_QUEUE_TRANSACTION_ABORTED"));
  });
}

function validateStoredEnvelope(envelope) {
  const allowed = new Set([
    "algorithm","aadVersion","vdcId","studyId","interviewId","deviceRegistrationId",
    "clientBatchId","keyVersion","expectedRevision","schemaVersion","iv","ciphertext",
    "status","createdAt","updatedAt","importedAt"
  ]);
  if (!envelope || typeof envelope !== "object" || Array.isArray(envelope)
    || envelope.algorithm !== BATCH_ALGORITHM || envelope.aadVersion !== 1
    || Object.keys(envelope).some(key => !allowed.has(key))) {
    throw new TypeError("INVALID_OFFLINE_BATCH_ENVELOPE");
  }
  const context = validateContext(envelope);
  const iv = fromBase64Url(envelope.iv);
  const ciphertext = fromBase64Url(envelope.ciphertext);
  if (iv.byteLength !== 12 || ciphertext.byteLength < 18
    || ciphertext.byteLength > 2 * 1024 * 1024 + 16
    || !STATUSES.has(envelope.status)
    || typeof envelope.createdAt !== "string") {
    throw new TypeError("INVALID_OFFLINE_BATCH_ENVELOPE");
  }
  return context;
}

export async function enqueueResearchOfflineBatch(envelope) {
  const context = validateStoredEnvelope(envelope);
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    transaction.objectStore(STORE_NAME).add({
      queueId: context.clientBatchId,
      ...envelope
    });
    await done;
    return envelope.clientBatchId;
  } finally {
    database.close();
  }
}

export async function exportResearchOfflineBatch(queueId) {
  const envelope = await loadResearchOfflineBatch(queueId);
  if (!envelope) throw new Error("OFFLINE_BATCH_NOT_FOUND");
  const serialized = JSON.stringify(envelope);
  if (ENCODER.encode(serialized).byteLength > 3 * 1024 * 1024) {
    throw new Error("OFFLINE_BATCH_EXPORT_TOO_LARGE");
  }
  return serialized;
}

export async function importResearchOfflineBatch(serialized) {
  if (typeof serialized !== "string" || ENCODER.encode(serialized).byteLength > 3 * 1024 * 1024) {
    throw new TypeError("INVALID_OFFLINE_BATCH_IMPORT");
  }
  let envelope;
  try {
    envelope = JSON.parse(serialized);
  } catch {
    throw new TypeError("INVALID_OFFLINE_BATCH_IMPORT");
  }
  validateStoredEnvelope(envelope);
  envelope.status = "pending";
  envelope.importedAt = new Date().toISOString();
  return enqueueResearchOfflineBatch(envelope);
}

export async function loadResearchOfflineBatch(queueId) {
  if (typeof queueId !== "string" || !UUID_PATTERN.test(queueId)) {
    throw new TypeError("INVALID_OFFLINE_BATCH_ID");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readonly");
    const done = transactionComplete(transaction);
    const request = transaction.objectStore(STORE_NAME).get(queueId);
    const result = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? null);
      request.onerror = () => reject(request.error ?? new Error("OFFLINE_QUEUE_READ_FAILED"));
    });
    await done;
    if (!result) return null;
    const { queueId: _queueId, ...envelope } = result;
    return envelope;
  } finally {
    database.close();
  }
}

export async function listResearchOfflineBatches({ vdcId, studyId, interviewId, deviceRegistrationId }) {
  if ([vdcId, studyId, interviewId].some(value => typeof value !== "string" || !value)
    || (deviceRegistrationId !== undefined && (typeof deviceRegistrationId !== "string" || !deviceRegistrationId))) {
    throw new TypeError("INVALID_OFFLINE_QUEUE_FILTER");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readonly");
    const done = transactionComplete(transaction);
    const request = transaction.objectStore(STORE_NAME).getAll();
    const rows = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? []);
      request.onerror = () => reject(request.error ?? new Error("OFFLINE_QUEUE_LIST_FAILED"));
    });
    await done;
    return rows.filter(row => row.vdcId === vdcId && row.studyId === studyId
      && row.interviewId === interviewId
      && (deviceRegistrationId === undefined || row.deviceRegistrationId === deviceRegistrationId))
      .map(row => ({
        clientBatchId: row.clientBatchId,
        keyVersion: row.keyVersion,
        expectedRevision: row.expectedRevision,
        status: row.status,
        createdAt: row.createdAt
      }))
      .sort((a, b) => a.createdAt.localeCompare(b.createdAt));
  } finally {
    database.close();
  }
}

export async function claimResearchOfflineBatch(queueId, { leaseMs = 120000 } = {}) {
  if (typeof queueId !== "string" || !UUID_PATTERN.test(queueId)
    || !Number.isInteger(leaseMs) || leaseMs < 1000 || leaseMs > 15 * 60 * 1000) {
    throw new TypeError("INVALID_OFFLINE_BATCH_CLAIM");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    const store = transaction.objectStore(STORE_NAME);
    const request = store.get(queueId);
    const row = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? null);
      request.onerror = () => reject(request.error ?? new Error("OFFLINE_QUEUE_READ_FAILED"));
    });
    let failure = null;
    if (!row) {
      failure = new Error("OFFLINE_BATCH_NOT_FOUND");
    } else if (!STATUSES.has(row.status)) {
      failure = new Error("OFFLINE_BATCH_STATUS_INVALID");
    } else {
      const lastUpdated = Date.parse(row.updatedAt ?? row.createdAt ?? "");
      const leaseActive = row.status === "sending" && Number.isFinite(lastUpdated)
        && Date.now() - lastUpdated < leaseMs;
      if (leaseActive) {
        failure = new Error("OFFLINE_BATCH_ALREADY_SENDING");
      } else {
        row.status = "sending";
        row.updatedAt = new Date().toISOString();
        store.put(row);
      }
    }
    await done;
    if (failure) throw failure;
    const { queueId: _queueId, ...envelope } = row;
    return envelope;
  } finally {
    database.close();
  }
}

export async function setResearchOfflineBatchStatus(queueId, status) {
  if (typeof queueId !== "string" || !UUID_PATTERN.test(queueId) || !STATUSES.has(status)) {
    throw new TypeError("INVALID_OFFLINE_BATCH_STATUS");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    const store = transaction.objectStore(STORE_NAME);
    const request = store.get(queueId);
    const row = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? null);
      request.onerror = () => reject(request.error ?? new Error("OFFLINE_QUEUE_READ_FAILED"));
    });
    if (!row) throw new Error("OFFLINE_BATCH_NOT_FOUND");
    row.status = status;
    row.updatedAt = new Date().toISOString();
    store.put(row);
    await done;
  } finally {
    database.close();
  }
}

export async function deleteResearchOfflineBatch(queueId) {
  if (typeof queueId !== "string" || !UUID_PATTERN.test(queueId)) {
    throw new TypeError("INVALID_OFFLINE_BATCH_ID");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const done = transactionComplete(transaction);
    transaction.objectStore(STORE_NAME).delete(queueId);
    await done;
  } finally {
    database.close();
  }
}

export async function countResearchOfflineBatches({ vdcId, studyId, deviceRegistrationId }) {
  if ([vdcId, studyId].some(value => typeof value !== "string" || !value)
    || (deviceRegistrationId !== undefined && (typeof deviceRegistrationId !== "string" || !deviceRegistrationId))) {
    throw new TypeError("INVALID_OFFLINE_QUEUE_FILTER");
  }
  const database = await openDatabase();
  try {
    const transaction = database.transaction(STORE_NAME, "readonly");
    const done = transactionComplete(transaction);
    const request = transaction.objectStore(STORE_NAME).getAll();
    const rows = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result ?? []);
      request.onerror = () => reject(request.error ?? new Error("OFFLINE_QUEUE_LIST_FAILED"));
    });
    await done;
    return rows.filter(row => row.vdcId === vdcId && row.studyId === studyId
      && (deviceRegistrationId === undefined || row.deviceRegistrationId === deviceRegistrationId)).length;
  } finally {
    database.close();
  }
}

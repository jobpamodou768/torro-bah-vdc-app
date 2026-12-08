const encoder = new TextEncoder();
const decoder = new TextDecoder();
const BASE64URL = /^[A-Za-z0-9_-]+$/;

function toBase64Url(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function fromBase64Url(value) {
  if (typeof value !== "string" || !BASE64URL.test(value)) {
    throw new TypeError("INVALID_ENCRYPTED_RESPONSE_ENCODING");
  }
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4);
  return Uint8Array.from(atob(padded), character => character.charCodeAt(0));
}

function toStandardBase64(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary);
}

function packRpcCiphertext(iv, ciphertext) {
  const packed = new Uint8Array(2 + 12 + ciphertext.byteLength);
  packed[0] = 0x52; // "R"
  packed[1] = 0x31; // envelope version 1
  packed.set(iv, 2);
  packed.set(ciphertext, 14);
  return toStandardBase64(packed);
}

function unpackRpcCiphertext(value) {
  if (typeof value !== "string") throw new TypeError("INVALID_ENCRYPTED_RESPONSE_ENCODING");
  const binary = atob(value);
  const packed = Uint8Array.from(binary, character => character.charCodeAt(0));
  if (packed.byteLength < 32 || packed[0] !== 0x52 || packed[1] !== 0x31) {
    throw new TypeError("INVALID_RESEARCH_RESPONSE_ENVELOPE");
  }
  return { iv: packed.slice(2, 14), ciphertext: packed.slice(14) };
}

function validateContext(context) {
  const required = ["vdcId", "studyId", "interviewId", "questionnaireVersionId", "questionId"];
  if (!context || required.some(key => typeof context[key] !== "string" || !context[key])
    || !Number.isInteger(context.keyVersion) || context.keyVersion < 1
    || !["protected_encrypted", "sensitive_encrypted"].includes(context.storageClassification)) {
    throw new TypeError("INVALID_RESEARCH_RESPONSE_CONTEXT");
  }
  if (context.storageClassification === "sensitive_encrypted"
    && (context.consentConfirmed !== true
      || typeof context.consentPurpose !== "string" || !context.consentPurpose.trim()
      || typeof context.consentScope !== "string" || !context.consentScope.trim())) {
    throw new TypeError("SENSITIVE_RESPONSE_CONSENT_REQUIRED");
  }
}

function validateDataKey(key) {
  if (!key || key.type !== "secret" || key.algorithm?.name !== "AES-GCM"
    || key.algorithm?.length !== 256 || key.extractable !== false
    || !key.usages.includes("encrypt") || !key.usages.includes("decrypt")) {
    throw new TypeError("INVALID_NON_EXTRACTABLE_RESEARCH_DATA_KEY");
  }
}

function additionalAuthenticatedData(context) {
  const aad = {
    version: 1,
    vdcId: context.vdcId,
    studyId: context.studyId,
    interviewId: context.interviewId,
    questionnaireVersionId: context.questionnaireVersionId,
    questionId: context.questionId,
    storageClassification: context.storageClassification,
    keyVersion: context.keyVersion
  };
  if (context.storageClassification === "sensitive_encrypted") {
    aad.consentPurpose = context.consentPurpose.trim();
    aad.consentScope = context.consentScope.trim();
  }
  return encoder.encode(JSON.stringify(aad));
}

export async function encryptResearchResponse(value, dataKey, context) {
  validateContext(context);
  validateDataKey(dataKey);
  const serialized = JSON.stringify(value);
  if (serialized === undefined) throw new TypeError("RESEARCH_RESPONSE_VALUE_NOT_SERIALIZABLE");
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const plaintext = encoder.encode(serialized);
  let ciphertext;
  try {
    ciphertext = await crypto.subtle.encrypt(
      { name: "AES-GCM", iv, additionalData: additionalAuthenticatedData(context), tagLength: 128 },
      dataKey,
      plaintext
    );
  } finally {
    plaintext.fill(0);
  }
  const ciphertextBytes = new Uint8Array(ciphertext);
  return Object.freeze({
    algorithm: "AES-256-GCM",
    aadVersion: 1,
    vdcId: context.vdcId,
    studyId: context.studyId,
    interviewId: context.interviewId,
    questionnaireVersionId: context.questionnaireVersionId,
    questionId: context.questionId,
    storageClassification: context.storageClassification,
    keyVersion: context.keyVersion,
    iv: toBase64Url(iv),
    ciphertext: toBase64Url(ciphertextBytes),
    rpcCiphertextBase64: packRpcCiphertext(iv, ciphertextBytes),
    consentPurpose: context.storageClassification === "sensitive_encrypted" ? context.consentPurpose.trim() : null,
    consentScope: context.storageClassification === "sensitive_encrypted" ? context.consentScope.trim() : null
  });
}

export async function decryptResearchResponse(envelope, dataKey, context) {
  validateContext(context);
  validateDataKey(dataKey);
  if (!envelope || envelope.algorithm !== "AES-256-GCM" || envelope.aadVersion !== 1
    || envelope.vdcId !== context.vdcId || envelope.studyId !== context.studyId
    || envelope.interviewId !== context.interviewId
    || envelope.questionnaireVersionId !== context.questionnaireVersionId
    || envelope.questionId !== context.questionId
    || envelope.storageClassification !== context.storageClassification
    || envelope.keyVersion !== context.keyVersion
    || (context.storageClassification === "sensitive_encrypted"
      && (envelope.consentPurpose !== context.consentPurpose.trim()
        || envelope.consentScope !== context.consentScope.trim()))) {
    throw new TypeError("RESEARCH_RESPONSE_ENVELOPE_CONTEXT_MISMATCH");
  }
  const iv = fromBase64Url(envelope.iv);
  if (iv.byteLength !== 12) throw new TypeError("INVALID_RESEARCH_RESPONSE_IV");
  const ciphertext = fromBase64Url(envelope.ciphertext);
  if (ciphertext.byteLength < 16) throw new TypeError("INVALID_RESEARCH_RESPONSE_CIPHERTEXT");
  const plaintext = new Uint8Array(await crypto.subtle.decrypt(
    { name: "AES-GCM", iv, additionalData: additionalAuthenticatedData(context), tagLength: 128 },
    dataKey,
    ciphertext
  ));
  try {
    return JSON.parse(decoder.decode(plaintext));
  } finally {
    plaintext.fill(0);
  }
}

export async function decryptResearchResponseFromRpcCiphertext(rpcCiphertextBase64, dataKey, context) {
  validateContext(context);
  const packed = unpackRpcCiphertext(rpcCiphertextBase64);
  return decryptResearchResponse({
    algorithm: "AES-256-GCM",
    aadVersion: 1,
    vdcId: context.vdcId,
    studyId: context.studyId,
    interviewId: context.interviewId,
    questionnaireVersionId: context.questionnaireVersionId,
    questionId: context.questionId,
    storageClassification: context.storageClassification,
    keyVersion: context.keyVersion,
    iv: toBase64Url(packed.iv),
    ciphertext: toBase64Url(packed.ciphertext),
    consentPurpose: context.storageClassification === "sensitive_encrypted" ? context.consentPurpose.trim() : null,
    consentScope: context.storageClassification === "sensitive_encrypted" ? context.consentScope.trim() : null
  }, dataKey, context);
}

export function createResearchEncryptedResponseRpcArgs(envelope, { expectedRevision, clientBatchId }) {
  if (!envelope || typeof envelope.rpcCiphertextBase64 !== "string"
    || !Number.isInteger(expectedRevision) || expectedRevision < 0
    || typeof clientBatchId !== "string"
    || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(clientBatchId)) {
    throw new TypeError("INVALID_ENCRYPTED_RESPONSE_RPC_ARGUMENTS");
  }
  const sensitive = envelope.storageClassification === "sensitive_encrypted";
  if (!sensitive && envelope.storageClassification !== "protected_encrypted") {
    throw new TypeError("INVALID_ENCRYPTED_RESPONSE_STORAGE_CLASSIFICATION");
  }
  return {
    p_interview_id: envelope.interviewId,
    p_expected_revision: expectedRevision,
    p_client_batch_id: clientBatchId,
    p_question_id: envelope.questionId,
    p_ciphertext_base64: envelope.rpcCiphertextBase64,
    p_key_version: String(envelope.keyVersion),
    p_sensitive_consent_confirmed: sensitive,
    p_consent_purpose: sensitive ? envelope.consentPurpose : null,
    p_consent_scope: sensitive ? envelope.consentScope : null
  };
}


export function createResearchEncryptedDeviceSyncResponse(envelope) {
  if (!envelope || envelope.algorithm !== "AES-256-GCM" || envelope.aadVersion !== 1
    || typeof envelope.questionId !== "string"
    || typeof envelope.rpcCiphertextBase64 !== "string"
    || !Number.isInteger(envelope.keyVersion) || envelope.keyVersion < 1
    || !["protected_encrypted", "sensitive_encrypted"].includes(envelope.storageClassification)) {
    throw new TypeError("INVALID_ENCRYPTED_DEVICE_SYNC_RESPONSE");
  }
  const sensitive = envelope.storageClassification === "sensitive_encrypted";
  if (sensitive && (typeof envelope.consentPurpose !== "string" || !envelope.consentPurpose.trim()
    || typeof envelope.consentScope !== "string" || !envelope.consentScope.trim())) {
    throw new TypeError("SENSITIVE_RESPONSE_CONSENT_REQUIRED");
  }
  return {
    question_id: envelope.questionId,
    answer_status: "answered",
    ciphertext_base64: envelope.rpcCiphertextBase64,
    key_version: String(envelope.keyVersion),
    sensitive_consent_confirmed: sensitive,
    consent_purpose: sensitive ? envelope.consentPurpose : null,
    consent_scope: sensitive ? envelope.consentScope : null
  };
}

export function createResearchUnansweredDeviceSyncResponse(questionId, answerStatus) {
  if (typeof questionId !== "string" || !questionId
    || !["not_applicable", "dont_know", "prefer_not_to_answer", "skipped"].includes(answerStatus)) {
    throw new TypeError("INVALID_UNANSWERED_DEVICE_SYNC_RESPONSE");
  }
  return { question_id: questionId, answer_status: answerStatus };
}

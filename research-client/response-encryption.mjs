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
  const ciphertext = await crypto.subtle.encrypt(
    { name: "AES-GCM", iv, additionalData: additionalAuthenticatedData(context), tagLength: 128 },
    dataKey,
    plaintext
  );
  plaintext.fill(0);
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
    ciphertext: toBase64Url(new Uint8Array(ciphertext)),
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
  const plaintext = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv, additionalData: additionalAuthenticatedData(context), tagLength: 128 },
    dataKey,
    ciphertext
  );
  return JSON.parse(decoder.decode(plaintext));
}

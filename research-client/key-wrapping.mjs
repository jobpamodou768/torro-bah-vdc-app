import { fingerprintP256PublicKey } from "../supabase/functions/_shared/device-proof-crypto.mjs";

const encoder = new TextEncoder();
const ALGORITHM = "ECDH-P256-HKDF-SHA256-AES-KW-256";
const KEY_ALGORITHM = "AES-GCM-256";
const RECOVERY_ALGORITHM = "AES-KW-256-RECOVERY-CODE-V1";

function toBase64Url(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function fromBase64Url(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]+$/.test(value)) {
    throw new TypeError("INVALID_KEY_ENVELOPE_ENCODING");
  }
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4);
  return Uint8Array.from(atob(padded), character => character.charCodeAt(0));
}

function validateContext(context) {
  if (!context || typeof context.vdcId !== "string" || !context.vdcId
    || typeof context.studyId !== "string" || !context.studyId
    || !Number.isInteger(context.keyVersion) || context.keyVersion < 1
    || typeof context.deviceRegistrationId !== "string" || !context.deviceRegistrationId) {
    throw new TypeError("INVALID_STUDY_KEY_CONTEXT");
  }
}

function deriveInfo(context) {
  return encoder.encode([
    "torro-bah-research-study-key-wrap-v1",
    context.vdcId,
    context.studyId,
    String(context.keyVersion),
    context.deviceRegistrationId
  ].join("|"));
}

async function deriveWrappingKey(privateKey, publicKey, salt, context, usage) {
  const sharedSecret = new Uint8Array(await crypto.subtle.deriveBits(
    { name: "ECDH", public: publicKey }, privateKey, 256
  ));
  try {
    const hkdfKey = await crypto.subtle.importKey("raw", sharedSecret, "HKDF", false, ["deriveKey"]);
    return crypto.subtle.deriveKey(
      { name: "HKDF", hash: "SHA-256", salt, info: deriveInfo(context) },
      hkdfKey,
      { name: "AES-KW", length: 256 },
      false,
      [usage]
    );
  } finally {
    sharedSecret.fill(0);
  }
}

async function wrapStudyKeyForDevice(extractableStudyKey, recipient) {
  const context = {
    vdcId: recipient.vdcId,
    studyId: recipient.studyId,
    keyVersion: recipient.keyVersion,
    deviceRegistrationId: recipient.deviceRegistrationId
  };
  validateContext(context);
  const fingerprint = await fingerprintP256PublicKey(recipient.publicKeyJwk);
  if (recipient.expectedFingerprint && recipient.expectedFingerprint !== fingerprint) {
    throw new TypeError("RECIPIENT_DEVICE_KEY_FINGERPRINT_MISMATCH");
  }

  const recipientPublicKey = await crypto.subtle.importKey(
    "jwk", recipient.publicKeyJwk, { name: "ECDH", namedCurve: "P-256" }, false, []
  );
  const ephemeralPair = await crypto.subtle.generateKey(
    { name: "ECDH", namedCurve: "P-256" }, false, ["deriveBits"]
  );
  const ephemeralPublicKeyJwk = await crypto.subtle.exportKey("jwk", ephemeralPair.publicKey);
  const salt = crypto.getRandomValues(new Uint8Array(32));
  const wrappingKey = await deriveWrappingKey(
    ephemeralPair.privateKey, recipientPublicKey, salt, context, "wrapKey"
  );
  const wrappedStudyKey = await crypto.subtle.wrapKey("raw", extractableStudyKey, wrappingKey, "AES-KW");

  return {
    algorithm: ALGORITHM,
    keyAlgorithm: KEY_ALGORITHM,
    vdcId: context.vdcId,
    studyId: context.studyId,
    keyVersion: context.keyVersion,
    recipientDeviceRegistrationId: context.deviceRegistrationId,
    recipientKeyFingerprint: fingerprint,
    ephemeralPublicKeyJwk,
    hkdfSalt: toBase64Url(salt),
    wrappedStudyKey: toBase64Url(new Uint8Array(wrappedStudyKey))
  };
}

export async function createResearchStudyKeyDistribution({ vdcId, studyId, keyVersion, recipients }) {
  if (!Array.isArray(recipients) || recipients.length < 1 || recipients.length > 100) {
    throw new TypeError("STUDY_KEY_RECIPIENTS_REQUIRED");
  }
  const deviceIds = recipients.map(item => item?.deviceRegistrationId);
  if (deviceIds.some(id => typeof id !== "string" || !id) || new Set(deviceIds).size !== deviceIds.length) {
    throw new TypeError("STUDY_KEY_RECIPIENTS_INVALID");
  }

  const extractableStudyKey = await crypto.subtle.generateKey(
    { name: "AES-GCM", length: 256 }, true, ["encrypt", "decrypt"]
  );
  const rawKey = new Uint8Array(await crypto.subtle.exportKey("raw", extractableStudyKey));
  try {
    const dataKey = await crypto.subtle.importKey(
      "raw", rawKey, { name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]
    );
    const envelopes = await Promise.all(recipients.map(recipient => wrapStudyKeyForDevice(
      extractableStudyKey, { ...recipient, vdcId, studyId, keyVersion }
    )));
    const recoveryBytes = crypto.getRandomValues(new Uint8Array(32));
    try {
      const recoveryWrappingKey = await crypto.subtle.importKey(
        "raw", recoveryBytes, "AES-KW", false, ["wrapKey"]
      );
      const wrappedRecoveryKey = await crypto.subtle.wrapKey(
        "raw", extractableStudyKey, recoveryWrappingKey, "AES-KW"
      );
      const recoveryEnvelope = {
        algorithm: RECOVERY_ALGORITHM,
        keyAlgorithm: KEY_ALGORITHM,
        vdcId,
        studyId,
        keyVersion,
        wrappedStudyKey: toBase64Url(new Uint8Array(wrappedRecoveryKey))
      };
      return { dataKey, envelopes, recoveryCode: toBase64Url(recoveryBytes), recoveryEnvelope };
    } finally {
      recoveryBytes.fill(0);
    }
  } finally {
    rawKey.fill(0);
  }
}

export async function unwrapResearchStudyKey(envelope, devicePrivateKey, expectedContext) {
  const context = {
    vdcId: expectedContext?.vdcId,
    studyId: expectedContext?.studyId,
    keyVersion: expectedContext?.keyVersion,
    deviceRegistrationId: expectedContext?.deviceRegistrationId
  };
  validateContext(context);
  if (!envelope || envelope.algorithm !== ALGORITHM || envelope.keyAlgorithm !== KEY_ALGORITHM
    || envelope.vdcId !== context.vdcId || envelope.studyId !== context.studyId
    || envelope.keyVersion !== context.keyVersion
    || envelope.recipientDeviceRegistrationId !== context.deviceRegistrationId
    || (expectedContext.deviceKeyFingerprint
      && envelope.recipientKeyFingerprint !== expectedContext.deviceKeyFingerprint)) {
    throw new TypeError("STUDY_KEY_ENVELOPE_CONTEXT_MISMATCH");
  }
  if (!devicePrivateKey || devicePrivateKey.type !== "private"
    || devicePrivateKey.algorithm?.name !== "ECDH"
    || devicePrivateKey.algorithm?.namedCurve !== "P-256"
    || devicePrivateKey.extractable !== false
    || !devicePrivateKey.usages.includes("deriveBits")) {
    throw new TypeError("INVALID_DEVICE_ENCRYPTION_PRIVATE_KEY");
  }

  const ephemeralPublicKey = await crypto.subtle.importKey(
    "jwk", envelope.ephemeralPublicKeyJwk, { name: "ECDH", namedCurve: "P-256" }, false, []
  );
  const salt = fromBase64Url(envelope.hkdfSalt);
  if (salt.byteLength !== 32) throw new TypeError("INVALID_STUDY_KEY_HKDF_SALT");
  const wrappingKey = await deriveWrappingKey(
    devicePrivateKey, ephemeralPublicKey, salt, context, "unwrapKey"
  );
  const wrappedKey = fromBase64Url(envelope.wrappedStudyKey);
  return crypto.subtle.unwrapKey(
    "raw", wrappedKey, wrappingKey, "AES-KW",
    { name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]
  );
}


export async function recoverResearchStudyKeyForDevice(
  recoveryEnvelope, recoveryCode, recipient, expectedContext
) {
  const context = {
    vdcId: expectedContext?.vdcId,
    studyId: expectedContext?.studyId,
    keyVersion: expectedContext?.keyVersion
  };
  if (!context.vdcId || !context.studyId
    || !Number.isInteger(context.keyVersion) || context.keyVersion < 1) {
    throw new TypeError("INVALID_STUDY_KEY_RECOVERY_CONTEXT");
  }
  if (!recoveryEnvelope || recoveryEnvelope.algorithm !== RECOVERY_ALGORITHM
    || recoveryEnvelope.keyAlgorithm !== KEY_ALGORITHM
    || recoveryEnvelope.vdcId !== context.vdcId
    || recoveryEnvelope.studyId !== context.studyId
    || recoveryEnvelope.keyVersion !== context.keyVersion) {
    throw new TypeError("STUDY_KEY_RECOVERY_CONTEXT_MISMATCH");
  }
  const recoveryBytes = fromBase64Url(recoveryCode);
  if (recoveryBytes.byteLength !== 32) {
    recoveryBytes.fill(0);
    throw new TypeError("INVALID_STUDY_KEY_RECOVERY_CODE");
  }
  try {
    const recoveryWrappingKey = await crypto.subtle.importKey(
      "raw", recoveryBytes, "AES-KW", false, ["unwrapKey"]
    );
    const wrappedKey = fromBase64Url(recoveryEnvelope.wrappedStudyKey);
    const algorithm = { name: "AES-GCM", length: 256 };
    const dataKey = await crypto.subtle.unwrapKey(
      "raw", wrappedKey, recoveryWrappingKey, "AES-KW",
      algorithm, false, ["encrypt", "decrypt"]
    );
    const temporaryExtractableKey = await crypto.subtle.unwrapKey(
      "raw", wrappedKey, recoveryWrappingKey, "AES-KW",
      algorithm, true, ["encrypt", "decrypt"]
    );
    const envelope = await wrapStudyKeyForDevice(temporaryExtractableKey, {
      ...recipient,
      vdcId: context.vdcId,
      studyId: context.studyId,
      keyVersion: context.keyVersion
    });
    return { dataKey, envelope };
  } finally {
    recoveryBytes.fill(0);
  }
}

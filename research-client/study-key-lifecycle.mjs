import { loadResearchDeviceKeys } from "./device-key-store.mjs";
import {
  saveResearchStudyKey,
  loadResearchStudyKey,
  deleteResearchStudyKey
} from "./study-key-store.mjs";
import { unwrapResearchStudyKey } from "./key-wrapping.mjs";

function validateContext(context) {
  if (!context || typeof context.deviceRegistrationId !== "string" || !context.deviceRegistrationId
    || typeof context.vdcId !== "string" || !context.vdcId
    || typeof context.studyId !== "string" || !context.studyId
    || !Number.isInteger(context.keyVersion) || context.keyVersion < 1
    || typeof context.deviceKeyFingerprint !== "string" || !/^[a-f0-9]{64}$/i.test(context.deviceKeyFingerprint)) {
    throw new TypeError("INVALID_DEVICE_STUDY_KEY_CONTEXT");
  }
}

async function requireRegisteredDeviceKey(context) {
  validateContext(context);
  const keys = await loadResearchDeviceKeys(context.deviceRegistrationId);
  if (!keys || keys.encryptionKeyFingerprint !== context.deviceKeyFingerprint) {
    throw new TypeError("REGISTERED_DEVICE_ENCRYPTION_KEY_MISMATCH");
  }
  return keys;
}

export async function persistResearchStudyKeyForDevice({ context, envelope }) {
  const deviceKeys = await requireRegisteredDeviceKey(context);
  const dataKey = await unwrapResearchStudyKey(envelope, deviceKeys.encryptionPrivateKey, {
    vdcId: context.vdcId,
    studyId: context.studyId,
    keyVersion: context.keyVersion,
    deviceRegistrationId: context.deviceRegistrationId,
    deviceKeyFingerprint: context.deviceKeyFingerprint
  });
  await saveResearchStudyKey(
    context.deviceRegistrationId, context.vdcId, context.studyId,
    context.keyVersion, dataKey, envelope
  );
  return dataKey;
}

export async function restoreResearchStudyKeyForDevice(context) {
  await requireRegisteredDeviceKey(context);
  const stored = await loadResearchStudyKey(
    context.deviceRegistrationId, context.vdcId, context.studyId, context.keyVersion
  );
  return stored?.dataKey ?? null;
}

export async function deleteResearchStudyKeyForDevice(context) {
  validateContext(context);
  await deleteResearchStudyKey(
    context.deviceRegistrationId, context.vdcId, context.studyId, context.keyVersion
  );
}


export async function storeResearchStudyKeyEnvelopesForVersion({
  api, vdcId, studyId, keyVersion, envelopes
}) {
  if (!api || typeof api.storeStudyKeyEnvelope !== "function"
    || typeof vdcId !== "string" || !vdcId
    || typeof studyId !== "string" || !studyId
    || !Number.isInteger(keyVersion) || keyVersion < 1
    || !Array.isArray(envelopes) || envelopes.length < 1 || envelopes.length > 100) {
    throw new TypeError("INVALID_STUDY_KEY_ENVELOPE_DISTRIBUTION");
  }
  const deviceIds = new Set();
  for (const envelope of envelopes) {
    if (!envelope || envelope.vdcId !== vdcId || envelope.studyId !== studyId
      || envelope.keyVersion !== keyVersion
      || typeof envelope.recipientDeviceRegistrationId !== "string"
      || !envelope.recipientDeviceRegistrationId
      || deviceIds.has(envelope.recipientDeviceRegistrationId)
      || typeof envelope.recipientKeyFingerprint !== "string"
      || !/^[a-f0-9]{64}$/i.test(envelope.recipientKeyFingerprint)) {
      throw new TypeError("STUDY_KEY_ENVELOPE_DISTRIBUTION_CONTEXT_MISMATCH");
    }
    deviceIds.add(envelope.recipientDeviceRegistrationId);
  }
  return Promise.all(envelopes.map(envelope => api.storeStudyKeyEnvelope({
    p_vdc_id: vdcId,
    p_study_id: studyId,
    p_key_version: keyVersion,
    p_device_registration_id: envelope.recipientDeviceRegistrationId,
    p_recipient_key_fingerprint: envelope.recipientKeyFingerprint,
    p_ephemeral_public_key_jwk: envelope.ephemeralPublicKeyJwk,
    p_hkdf_salt: envelope.hkdfSalt,
    p_wrapped_study_key: envelope.wrappedStudyKey
  })));
}

export async function fetchAndPersistResearchStudyKeyForDevice({ api, context }) {
  if (!api || typeof api.getStudyKeyEnvelope !== "function") {
    throw new TypeError("RESEARCH_STUDY_KEY_API_REQUIRED");
  }
  validateContext(context);
  const rows = await api.getStudyKeyEnvelope({
    p_vdc_id: context.vdcId,
    p_study_id: context.studyId,
    p_key_version: context.keyVersion,
    p_device_registration_id: context.deviceRegistrationId
  });
  if (!Array.isArray(rows) || rows.length !== 1) {
    throw new Error("STUDY_KEY_ENVELOPE_NOT_FOUND_OR_AMBIGUOUS");
  }
  return persistResearchStudyKeyForDevice({ context, envelope: rows[0] });
}

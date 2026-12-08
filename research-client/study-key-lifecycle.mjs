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

import {
  encryptResearchOfflineBatch,
  decryptResearchOfflineBatch,
  enqueueResearchOfflineBatch,
  claimResearchOfflineBatch,
  deleteResearchOfflineBatch,
  setResearchOfflineBatchStatus
} from "./offline-queue.mjs";
import {
  encryptResearchResponse,
  createResearchEncryptedDeviceSyncResponse,
  createResearchUnansweredDeviceSyncResponse
} from "./response-encryption.mjs";
import { signResearchDeviceSyncMessage } from "./device-keys.mjs";

const ANSWER_STATUSES = new Set([
  "answered","not_applicable","dont_know","prefer_not_to_answer","skipped"
]);
const STORAGE_CLASSIFICATIONS = new Set([
  "aggregate_safe","protected_encrypted","sensitive_encrypted"
]);
const RESPONSE_INPUT_FIELDS = new Set([
  "questionId","answerStatus","storageClassification","value",
  "consentConfirmed","consentPurpose","consentScope"
]);

function validateResponseContext(context) {
  if (!context || ["vdcId","studyId","interviewId","questionnaireVersionId"]
    .some(key => typeof context[key] !== "string" || !context[key].trim())
    || !Number.isInteger(context.keyVersion) || context.keyVersion < 1) {
    throw new TypeError("INVALID_RESEARCH_SYNC_RESPONSE_CONTEXT");
  }
}

export async function createResearchDeviceSyncResponses(responses, dataKey, context) {
  validateResponseContext(context);
  if (!Array.isArray(responses) || responses.length < 1 || responses.length > 500) {
    throw new TypeError("RESEARCH_SYNC_RESPONSE_COUNT_INVALID");
  }
  const seen = new Set();
  const output = [];
  for (const response of responses) {
    if (!response || typeof response !== "object" || Array.isArray(response)
      || Object.keys(response).some(key => !RESPONSE_INPUT_FIELDS.has(key))
      || typeof response.questionId !== "string" || !response.questionId.trim()
      || !ANSWER_STATUSES.has(response.answerStatus)
      || !STORAGE_CLASSIFICATIONS.has(response.storageClassification)
      || seen.has(response.questionId)) {
      throw new TypeError("INVALID_RESEARCH_SYNC_RESPONSE_INPUT");
    }
    seen.add(response.questionId);
    const answered = response.answerStatus === "answered";
    const hasConsent = Object.hasOwn(response,"consentConfirmed")
      || Object.hasOwn(response,"consentPurpose") || Object.hasOwn(response,"consentScope");
    if (!answered) {
      if (Object.hasOwn(response,"value") || hasConsent) {
        throw new TypeError("UNANSWERED_RESEARCH_RESPONSE_MUST_NOT_CARRY_VALUE_OR_CONSENT");
      }
      output.push(createResearchUnansweredDeviceSyncResponse(
        response.questionId,response.answerStatus
      ));
      continue;
    }
    if (!Object.hasOwn(response,"value") || response.value === undefined) {
      throw new TypeError("ANSWERED_RESEARCH_RESPONSE_VALUE_REQUIRED");
    }
    if (response.storageClassification === "aggregate_safe") {
      if (hasConsent) throw new TypeError("AGGREGATE_SAFE_RESPONSE_MUST_NOT_CARRY_SENSITIVE_CONSENT");
      output.push({
        question_id: response.questionId,
        answer_status: "answered",
        answer_value: response.value
      });
      continue;
    }
    if (response.storageClassification === "protected_encrypted" && hasConsent) {
      throw new TypeError("PROTECTED_RESPONSE_MUST_NOT_CARRY_SENSITIVE_CONSENT");
    }
    const envelope = await encryptResearchResponse(response.value,dataKey,{
      ...context,
      questionId: response.questionId,
      storageClassification: response.storageClassification,
      consentConfirmed: response.storageClassification === "sensitive_encrypted"
        ? response.consentConfirmed : false,
      consentPurpose: response.consentPurpose,
      consentScope: response.consentScope
    });
    output.push(createResearchEncryptedDeviceSyncResponse(envelope));
  }
  return output;
}

export async function enqueueResearchInterviewResponses({ responses, dataKey, context }) {
  const payload = await createResearchDeviceSyncResponses(responses,dataKey,context);
  const envelope = await encryptResearchOfflineBatch(payload,dataKey,context);
  return enqueueResearchOfflineBatch(envelope);
}

export class ResearchDeviceSyncError extends Error {
  constructor(code, status = null) {
    super(typeof code === "string" && code ? code : "RESEARCH_DEVICE_SYNC_FAILED");
    this.name = "ResearchDeviceSyncError";
    this.code = typeof code === "string" ? code : "RESEARCH_DEVICE_SYNC_FAILED";
    this.status = Number.isInteger(status) ? status : null;
  }
}

function validateSyncOptions(options) {
  if (!options || typeof options.queueId !== "string"
    || typeof options.accessToken !== "string" || !options.accessToken
    || typeof options.anonKey !== "string" || !options.anonKey
    || typeof options.supabaseUrl !== "string" || !options.supabaseUrl
    || typeof options.fetchImpl !== "function" && options.fetchImpl !== undefined
    || typeof options.signingPrivateKey === "undefined") {
    throw new TypeError("INVALID_RESEARCH_DEVICE_SYNC_OPTIONS");
  }
  const base = new URL(options.supabaseUrl);
  if (base.protocol !== "https:"
    && !(base.protocol === "http:" && ["localhost","127.0.0.1","::1"].includes(base.hostname))) {
    throw new TypeError("RESEARCH_SYNC_REQUIRES_TLS");
  }
  if (options.origin !== undefined
    && (typeof options.origin !== "string" || !options.origin.startsWith("http"))) {
    throw new TypeError("INVALID_RESEARCH_SYNC_ORIGIN");
  }
  return new URL("/functions/v1/research-device-sync",base).toString();
}

async function postJson(fetchImpl, endpoint, headers, body) {
  let response;
  try {
    response = await fetchImpl(endpoint,{
      method:"POST",
      headers,
      body:JSON.stringify(body)
    });
  } catch {
    throw new ResearchDeviceSyncError("RESEARCH_SYNC_NETWORK_UNAVAILABLE");
  }
  let result = null;
  try { result = await response.json(); } catch { /* handled as a safe protocol error */ }
  if (!response.ok) {
    throw new ResearchDeviceSyncError(
      result?.error || "RESEARCH_DEVICE_SYNC_HTTP_FAILED",
      response.status
    );
  }
  if (!result || typeof result !== "object" || Array.isArray(result)) {
    throw new ResearchDeviceSyncError("RESEARCH_DEVICE_SYNC_INVALID_SERVER_RESPONSE",response.status);
  }
  return result;
}

export async function syncResearchOfflineBatch(options) {
  const endpoint = validateSyncOptions(options);
  const fetchImpl = options.fetchImpl ?? globalThis.fetch;
  if (typeof fetchImpl !== "function") throw new TypeError("FETCH_UNAVAILABLE");
  const envelope = await claimResearchOfflineBatch(options.queueId,{
    leaseMs: options.leaseMs ?? 120000
  });
  try {
    if (!Number.isInteger(envelope.expectedRevision) || envelope.expectedRevision < 1) {
      throw new ResearchDeviceSyncError("OFFLINE_BATCH_REVISION_INVALID");
    }
    const context = {
      vdcId: envelope.vdcId,
      studyId: envelope.studyId,
      interviewId: envelope.interviewId,
      deviceRegistrationId: envelope.deviceRegistrationId,
      clientBatchId: envelope.clientBatchId,
      keyVersion: envelope.keyVersion,
      expectedRevision: envelope.expectedRevision,
      schemaVersion: envelope.schemaVersion
    };
    const responses = await decryptResearchOfflineBatch(envelope,options.dataKey,context);
    const headers = {
      apikey: options.anonKey,
      Authorization: `Bearer ${options.accessToken}`,
      "Content-Type": "application/json"
    };
    if (options.origin) headers.Origin = options.origin;
    const challenge = await postJson(fetchImpl,endpoint,headers,{
      action:"challenge",
      vdc_id:context.vdcId,
      device_registration_id:context.deviceRegistrationId,
      interview_id:context.interviewId,
      expected_revision:context.expectedRevision,
      client_batch_id:context.clientBatchId,
      responses
    });
    if (challenge.status === "already_committed") {
      await deleteResearchOfflineBatch(options.queueId);
      return {
        status:"already_committed",
        saved_count:challenge.saved_count ?? 0,
        new_revision:challenge.new_revision ?? null
      };
    }
    if (challenge.status !== "challenge_issued"
      || typeof challenge.challenge_id !== "string"
      || typeof challenge.nonce_base64 !== "string"
      || typeof challenge.signing_message_base64 !== "string") {
      throw new ResearchDeviceSyncError("RESEARCH_SYNC_CHALLENGE_RESPONSE_INVALID");
    }
    const signatureBase64 = await signResearchDeviceSyncMessage(
      options.signingPrivateKey,challenge.signing_message_base64
    );
    const accepted = await postJson(fetchImpl,endpoint,headers,{
      action:"accept",
      challenge_id:challenge.challenge_id,
      nonce_base64:challenge.nonce_base64,
      signature_base64:signatureBase64,
      responses
    });
    if (accepted.status !== "accepted") {
      throw new ResearchDeviceSyncError("RESEARCH_SYNC_ACCEPT_RESPONSE_INVALID");
    }
    await deleteResearchOfflineBatch(options.queueId);
    return {
      status:"accepted",
      saved_count:accepted.saved_count ?? 0,
      new_revision:accepted.new_revision ?? null
    };
  } catch (error) {
    try {
      await setResearchOfflineBatchStatus(options.queueId,"failed");
    } catch { /* preserve the original sync failure */ }
    throw error;
  }
}

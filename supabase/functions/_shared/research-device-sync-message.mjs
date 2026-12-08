import { canonicalizeJcs } from "./research-jcs.mjs";

export const RESEARCH_DEVICE_SYNC_PROTOCOL = "torro-bah-research-device-sync-v1";

/**
 * Build the exact domain-separated bytes a registered device must sign.
 * The server returns these bytes to the client as base64; on acceptance the
 * gateway reconstructs the same bytes from its locked challenge record.
 */
export function buildDeviceSyncSigningMessage(input) {
  return new TextEncoder().encode(canonicalizeJcs({
    domain: RESEARCH_DEVICE_SYNC_PROTOCOL,
    environment: input.environment,
    challenge_id: input.challengeId,
    actor_user_id: input.actorUserId,
    vdc_id: input.vdcId,
    device_registration_id: input.deviceId,
    device_proof_fingerprint: input.deviceFingerprint,
    interview_id: input.interviewId,
    assignment_id: input.assignmentId,
    questionnaire_version_id: input.questionnaireVersionId,
    expected_revision: input.expectedRevision,
    client_batch_id: input.clientBatchId,
    payload_sha256: input.payloadSha256,
    nonce_base64: input.nonceBase64,
  }));
}

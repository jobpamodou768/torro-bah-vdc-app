const RPC = Object.freeze({
  listStudies: "research_list_studies",
  createStudy: "research_create_study",
  updateStudy: "research_update_study",
  attachStudyInstrument: "research_attach_study_instrument",
  transitionStudy: "research_transition_study",
  createInterview: "research_create_interview",
  createPrivateRespondent: "research_create_private_respondent_from_device",
  readPrivateRespondent: "research_read_private_respondent_from_device",
  withdrawRespondentConsent: "research_withdraw_respondent_consent",
  scheduleRespondentRetention: "research_schedule_respondent_retention",
  anonymiseExpiredRespondent: "research_anonymise_expired_respondent",
  getQuestionStates: "research_get_question_states",
  validateQuestionnaireVersion: "research_validate_questionnaire_version",
  publishQuestionnaireVersion: "research_publish_questionnaire_version",
  createQuestionnaire: "research_create_questionnaire",
  createQuestionnaireVersion: "research_create_questionnaire_version",
  saveQuestionnaireDraft: "research_save_questionnaire_draft",
  saveResponseBatch: "research_save_response_batch",
  saveEncryptedResponse: "research_save_encrypted_response_from_device",
  submitInterview: "research_submit_interview",
  startInterviewReview: "research_start_review",
  returnInterview: "research_return_interview",
  verifyInterview: "research_verify_interview",
  createFinding: "research_create_finding",
  updateFinding: "research_update_finding",
  submitFinding: "research_submit_finding",
  startFindingReview: "research_start_finding_review",
  returnFinding: "research_return_finding",
  verifyFinding: "research_verify_finding",
  approveFinding: "research_approve_finding",
  reviewFindingDisclosure: "research_review_finding_disclosure",
  publishFinding: "research_publish_finding",
  rejectFinding: "research_reject_finding",
  calculateAggregateSnapshot: "research_calculate_aggregate_snapshot",
  validateAggregateSnapshot: "research_validate_aggregate_snapshot",
  listAggregateSnapshots: "research_list_aggregate_snapshots",
  listSnapshotEvents: "research_list_snapshot_events",
  reviewSnapshotDisclosure: "research_review_snapshot_disclosure",
  approveAggregateSnapshot: "research_approve_aggregate_snapshot",
  publishAggregateSnapshot: "research_publish_aggregate_snapshot",
  returnAggregateSnapshot: "research_return_aggregate_snapshot",
  requestDeviceEnrolment: "research_request_device_enrolment",
  approveDeviceEnrolment: "research_approve_device_enrolment",
  suspendDevice: "research_suspend_device_registration",
  reactivateDevice: "research_reactivate_device_registration",
  revokeDevice: "research_revoke_device_registration",
  assignEnumerator: "research_assign_enumerator",
  createStudyKeyVersion: "research_create_study_key_version",
  storeStudyKeyEnvelope: "research_store_study_key_envelope",
  activateStudyKeyVersion: "research_activate_study_key_version",
  getStudyKeyEnvelope: "research_get_study_key_envelope",
  revokeStudyKeyVersion: "research_revoke_study_key_version",
  readSensitiveResponse: "research_read_sensitive_response_from_device",
  saveSensitiveResponse: "research_save_sensitive_response_from_device",
  externalRegisterSource: "research_external_register_source",
  externalTransitionSource: "research_external_transition_source",
  externalSubmitObservation: "research_external_submit_observation",
  externalBeginReview: "research_external_begin_review",
  externalReturnObservation: "research_external_return_observation",
  externalCompleteReview: "research_external_complete_review",
  externalApproveObservation: "research_external_approve_observation",
  externalRejectObservation: "research_external_reject_observation",
  externalArchiveObservation: "research_external_archive_observation",
  externalUpdateSourceMetadata: "research_external_update_source_metadata",
  externalSetComparisonMetadata: "research_external_set_comparison_metadata",
  externalCheckPairwiseComparability: "research_external_check_pairwise_comparability"
});

export function createResearchApi(supabaseClient) {
  if (!supabaseClient || typeof supabaseClient.rpc !== "function") {
    throw new TypeError("SUPABASE_RPC_CLIENT_REQUIRED");
  }

  async function invoke(method, args = {}) {
    const rpcName = RPC[method];
    if (!rpcName) throw new RangeError("RESEARCH_RPC_NOT_ALLOWED");
    if (!args || typeof args !== "object" || Array.isArray(args)) {
      throw new TypeError("RESEARCH_RPC_ARGUMENTS_MUST_BE_AN_OBJECT");
    }
    const { data, error } = await supabaseClient.rpc(rpcName, args);
    if (error) {
      const failure = new Error(error.message || "RESEARCH_REQUEST_FAILED");
      failure.code = error.code ?? "RESEARCH_REQUEST_FAILED";
      throw failure;
    }
    if (method === "getStudyKeyEnvelope" && Array.isArray(data)) {
      return data.map(row => ({
        algorithm: row.algorithm,
        keyAlgorithm: row.key_algorithm,
        vdcId: row.vdc_id,
        studyId: row.study_id,
        keyVersion: row.key_version,
        recipientDeviceRegistrationId: row.recipient_device_registration_id,
        recipientKeyFingerprint: row.recipient_key_fingerprint,
        ephemeralPublicKeyJwk: row.ephemeral_public_key_jwk,
        hkdfSalt: row.hkdf_salt,
        wrappedStudyKey: row.wrapped_study_key
      }));
    }
    return data;
  }

  const api = {};
  for (const method of Object.keys(RPC)) {
    api[method] = args => invoke(method, args);
  }
  return Object.freeze(api);
}

export const RESEARCH_RPC_METHODS = Object.freeze(Object.keys(RPC));
export const RESEARCH_RPC_NAMES = Object.freeze(Object.values(RPC));

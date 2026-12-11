import { createResearchDeviceGatewayHandler } from "../supabase/functions/research-device-gateway/index.ts";
import {
  generateResearchDeviceKeyPairs,
  researchPublicKeyFingerprint,
  signResearchP256Proof,
} from "../supabase/functions/_shared/research-device-crypto.mjs";

const url = Deno.env.get("SUPABASE_URL");
const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

if (!url || !anonKey || !serviceRoleKey) {
  throw new Error("LOCAL_SUPABASE_INTEGRATION_ENVIRONMENT_MISSING");
}

Deno.test("gateway authenticates against real local Supabase Auth and calls PostgREST permission RPC", async () => {
  const email = `research-http-${crypto.randomUUID()}@example.test`;
  const password = `Test-${crypto.randomUUID()}-Aa9!`;

  const createUserResponse = await fetch(`${url}/auth/v1/admin/users`, {
    method: "POST",
    headers: {
      apikey: serviceRoleKey,
      authorization: `Bearer ${serviceRoleKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ email, password, email_confirm: true }),
  });
  if (!createUserResponse.ok) {
    throw new Error(`LOCAL_AUTH_USER_CREATE_FAILED:${createUserResponse.status}:${await createUserResponse.text()}`);
  }

  const signInResponse = await fetch(`${url}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: anonKey, "content-type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  if (!signInResponse.ok) {
    throw new Error(`LOCAL_AUTH_PASSWORD_SIGNIN_FAILED:${signInResponse.status}:${await signInResponse.text()}`);
  }
  const session = await signInResponse.json();
  if (typeof session.access_token !== "string" || !session.access_token) {
    throw new Error("LOCAL_AUTH_ACCESS_TOKEN_MISSING");
  }

  const handler = createResearchDeviceGatewayHandler();
  const body = {
    vdc_id: crypto.randomUUID(),
    device_id: crypto.randomUUID(),
    interview_id: crypto.randomUUID(),
    expected_revision: 1,
    batch_id: crypto.randomUUID(),
    answers: [{ question_id: "synthetic-question", value: "synthetic-answer" }],
  };

  const unauthenticated = await handler(new Request(`${url}/functions/v1/research-device-gateway/sync/challenge`, {
    method: "POST",
    headers: { authorization: "Bearer deliberately-invalid-token", "content-type": "application/json" },
    body: JSON.stringify(body),
  }));
  if (unauthenticated.status !== 401) {
    throw new Error(`INVALID_BEARER_TOKEN_NOT_REJECTED:${unauthenticated.status}`);
  }

  const denied = await handler(new Request(`${url}/functions/v1/research-device-gateway/sync/challenge`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  }));
  const payload = await denied.json();
  if (denied.status !== 403 || payload.error !== "ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED") {
    throw new Error(`AUTHENTICATED_PERMISSION_DENIAL_MISMATCH:${denied.status}:${JSON.stringify(payload)}`);
  }

  const restHeaders = {
    apikey: serviceRoleKey,
    authorization: `Bearer ${serviceRoleKey}`,
    "content-type": "application/json",
    prefer: "return=minimal",
  };

  // Seed the same relational VDC role/permission model used by the real
  // permission-engine regression suite, then query it through GoTrue JWT + PostgREST.
  const vdcId = crypto.randomUUID();
  const otherVdcId = crypto.randomUUID();
  const memberId = crypto.randomUUID();
  const roleId = crypto.randomUUID();
  const assignmentId = crypto.randomUUID();
  const permissionId = crypto.randomUUID();
  const permissionRows = [
    ["vdcs", { id: vdcId }],
    ["vdcs", { id: otherVdcId }],
    ["permissions", { id: permissionId, permission_code: "collect_research" }],
    ["roles", { id: roleId, role_code: "synthetic_field_enumerator", is_active: true }],
    ["members", { id: memberId, user_id: session.user.id, status: "approved", vdc_id: vdcId }],
    ["user_accounts", { id: session.user.id, member_id: memberId, account_status: "active" }],
    ["member_role_assignments", {
      id: assignmentId, member_id: memberId, role_id: roleId, vdc_id: vdcId,
      is_active: true, start_date: "2026-01-01", end_date: null,
    }],
    ["role_permissions", { role_id: roleId, permission_id: permissionId }],
  ] as const;
  for (const [table, row] of permissionRows) {
    const inserted = await fetch(`${url}/rest/v1/${table}`, {
      method: "POST",
      headers: restHeaders,
      body: JSON.stringify(row),
    });
    if (!inserted.ok) {
      throw new Error(`PERMISSION_FIXTURE_INSERT_FAILED:${table}:${inserted.status}:${await inserted.text()}`);
    }
  }

  const permissionRpc = async (targetVdcId: string, bearer = session.access_token) => {
    const response = await fetch(`${url}/rest/v1/rpc/has_vdc_permission`, {
      method: "POST",
      headers: {
        apikey: anonKey,
        authorization: `Bearer ${bearer}`,
        "content-type": "application/json",
      },
      body: JSON.stringify({ p_permission_code: "collect_research", p_vdc_id: targetVdcId }),
    });
    if (!response.ok) throw new Error(`REAL_PERMISSION_RPC_FAILED:${response.status}:${await response.text()}`);
    return await response.json();
  };
  const allowedInOwnVdc = await permissionRpc(vdcId);
  const deniedAcrossVdc = await permissionRpc(otherVdcId);
  if (allowedInOwnVdc !== true || deniedAcrossVdc !== false) {
    throw new Error(`VDC_PERMISSION_SCOPE_MISMATCH:own=${allowedInOwnVdc}:other=${deniedAcrossVdc}`);
  }

  const anonymousPermissionAttempt = await fetch(`${url}/rest/v1/rpc/has_vdc_permission`, {
    method: "POST",
    headers: { apikey: anonKey, authorization: `Bearer ${anonKey}`, "content-type": "application/json" },
    body: JSON.stringify({ p_permission_code: "collect_research", p_vdc_id: vdcId }),
  });
  if (anonymousPermissionAttempt.ok) {
    throw new Error("ANONYMOUS_ROLE_EXECUTED_VDC_PERMISSION_FUNCTION");
  }

  const disableRole = await fetch(`${url}/rest/v1/roles?id=eq.${roleId}`, {
    method: "PATCH",
    headers: restHeaders,
    body: JSON.stringify({ is_active: false }),
  });
  if (!disableRole.ok || await permissionRpc(vdcId) !== false) {
    throw new Error("INACTIVE_ROLE_RETAINED_PERMISSION");
  }
  const restoreRole = await fetch(`${url}/rest/v1/roles?id=eq.${roleId}`, {
    method: "PATCH",
    headers: restHeaders,
    body: JSON.stringify({ is_active: true }),
  });
  if (!restoreRole.ok) throw new Error("ROLE_RESTORE_FIXTURE_FAILED");

  const suspendMember = await fetch(`${url}/rest/v1/members?id=eq.${memberId}`, {
    method: "PATCH",
    headers: restHeaders,
    body: JSON.stringify({ status: "pending" }),
  });
  if (!suspendMember.ok || await permissionRpc(vdcId) !== false) {
    throw new Error("UNAPPROVED_MEMBER_RETAINED_PERMISSION");
  }

  const revokeAssignment = await fetch(
    `${url}/rest/v1/member_role_assignments?id=eq.${assignmentId}`,
    {
      method: "PATCH",
      headers: { ...restHeaders, prefer: "return=minimal" },
      body: JSON.stringify({ is_active: false }),
    },
  );
  if (!revokeAssignment.ok) {
    throw new Error(`PERMISSION_ASSIGNMENT_REVOKE_FAILED:${revokeAssignment.status}:${await revokeAssignment.text()}`);
  }
  const deniedAfterRevocation = await permissionRpc(vdcId);
  if (deniedAfterRevocation !== false) {
    throw new Error("REVOKED_VDC_ROLE_RETAINED_PERMISSION");
  }

  const restoreMember = await fetch(`${url}/rest/v1/members?id=eq.${memberId}`, {
    method: "PATCH", headers: restHeaders, body: JSON.stringify({ status: "approved" }),
  });
  if (!restoreMember.ok) throw new Error("MEMBER_RESTORE_FIXTURE_FAILED");
  const restoreAssignment = await fetch(
    `${url}/rest/v1/member_role_assignments?id=eq.${assignmentId}`,
    { method: "PATCH", headers: restHeaders, body: JSON.stringify({ is_active: true }) },
  );
  if (!restoreAssignment.ok || await permissionRpc(vdcId) !== true) {
    throw new Error("PERMISSION_RESTORE_FIXTURE_FAILED");
  }

  const syncKeys = await generateResearchDeviceKeyPairs(crypto);
  const signingPublicJwk = syncKeys.signingPublicJwk;
  const signingFingerprint = await researchPublicKeyFingerprint(crypto, signingPublicJwk);

  const enrolStudyId = crypto.randomUUID();
  const enrolAuthorizationId = crypto.randomUUID();
  const enrolInstrumentId = crypto.randomUUID();
  const enrolAssignmentId = crypto.randomUUID();
  const today = new Date().toISOString().slice(0, 10);
  const dateHeaders = { ...restHeaders, prefer: "return=minimal" };
  const enrolRows: Array<[string, Record<string, unknown>]> = [
    ["research_studies", {
      id: enrolStudyId, vdc_id: vdcId, status: "approved",
    }],
    ["research_fieldwork_authorizations", {
      id: enrolAuthorizationId, vdc_id: vdcId, study_id: enrolStudyId,
      fieldwork_start: today, fieldwork_end: today, status: "authorized",
      instrument_id: enrolInstrumentId, instrument_version: 1, instrument_digest: "synthetic-digest",
    }],
    ["research_instruments", {
      id: enrolInstrumentId, vdc_id: vdcId, study_id: enrolStudyId,
      instrument_version: 1, content_digest: "synthetic-digest", status: "approved",
      approved_by: crypto.randomUUID(), created_by: crypto.randomUUID(),
    }],
    ["research_enumerator_assignments", {
      id: enrolAssignmentId, vdc_id: vdcId, study_id: enrolStudyId,
      fieldwork_authorization_id: enrolAuthorizationId, enumerator_user_id: session.user.id,
      assignment_start: today, assignment_end: today, status: "active",
    }],
  ];
  for (const [table, row] of enrolRows) {
    const seeded = await fetch(`${url}/rest/v1/${table}`, {
      method: "POST", headers: dateHeaders, body: JSON.stringify(row),
    });
    if (!seeded.ok) throw new Error(`ENROLMENT_${table.toUpperCase()}_FIXTURE_FAILED:${await seeded.text()}`);
  }
  const enrolKeys = await generateResearchDeviceKeyPairs(crypto);
  const enrolSigningFingerprint = await researchPublicKeyFingerprint(crypto, enrolKeys.signingPublicJwk);
  const enrolAgreementFingerprint = await researchPublicKeyFingerprint(crypto, enrolKeys.agreementPublicJwk);
  const startEnrolment = await handler(new Request(`${url}/functions/v1/research-device-gateway/enrolment/start`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: vdcId, study_id: enrolStudyId,
      fieldwork_authorization_id: enrolAuthorizationId, assignment_id: enrolAssignmentId,
      device_label: "Synthetic HTTP test device", platform: "android",
      signing_public_jwk: enrolKeys.signingPublicJwk, agreement_public_jwk: enrolKeys.agreementPublicJwk,
    }),
  }));
  const enrolStartPayload = await startEnrolment.json();
  if (startEnrolment.status !== 201 || enrolStartPayload.status !== "pending_proof"
    || !enrolStartPayload.device_id || !enrolStartPayload.challenge_id) {
    throw new Error(`DEVICE_ENROLMENT_START_HTTP_FAILED:${startEnrolment.status}:${JSON.stringify(enrolStartPayload)}`);
  }
  const enrolSignature = await signResearchP256Proof(crypto, enrolKeys.signingPrivateKey, enrolStartPayload.signed_envelope);
  const finishEnrolment = (proof = enrolSignature) => handler(new Request(`${url}/functions/v1/research-device-gateway/enrolment/verify`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: enrolStartPayload.challenge_id,
      nonce: enrolStartPayload.signed_envelope.nonce,
      signature: proof,
    }),
  }));
  const badEnrolProof = await finishEnrolment("invalidsig12345");
  const badEnrolPayload = await badEnrolProof.json();
  if (badEnrolProof.status !== 400 || badEnrolPayload.error !== "DEVICE_PROOF_SIGNATURE_FORMAT_INVALID") {
    throw new Error(`INVALID_ENROLMENT_PROOF_NOT_REJECTED:${badEnrolProof.status}:${JSON.stringify(badEnrolPayload)}`);
  }
  const enrolVerified = await finishEnrolment();
  const enrolVerifiedPayload = await enrolVerified.json();
  if (enrolVerified.status !== 200 || enrolVerifiedPayload.status !== "pending_approval"
    || enrolVerifiedPayload.device_id !== enrolStartPayload.device_id) {
    throw new Error(`DEVICE_ENROLMENT_PROOF_HTTP_FAILED:${enrolVerified.status}:${JSON.stringify(enrolVerifiedPayload)}`);
  }
  const enrolRetry = await finishEnrolment();
  const enrolRetryPayload = await enrolRetry.json();
  if (enrolRetry.status !== 200 || enrolRetryPayload.status !== "pending_approval"
    || !String(enrolRetryPayload.message ?? "").includes("already verified")) {
    throw new Error(`DEVICE_ENROLMENT_PROOF_RETRY_FAILED:${enrolRetry.status}:${JSON.stringify(enrolRetryPayload)}`);
  }
  const enrolDeviceState = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${enrolStartPayload.device_id}&select=id,status,proof_verified_at,proof_verification_reference`,
    { headers: restHeaders },
  );
  const enrolDeviceRows = await enrolDeviceState.json();
  if (!enrolDeviceState.ok || enrolDeviceRows[0]?.status !== "pending_approval"
    || !enrolDeviceRows[0]?.proof_verified_at || !/^[0-9a-f]{64}$/.test(enrolDeviceRows[0]?.proof_verification_reference ?? "")) {
    throw new Error(`ENROLMENT_PROOF_PERSISTENCE_FAILED:${enrolDeviceState.status}:${JSON.stringify(enrolDeviceRows)}`);
  }


  const managerPermissionId = crypto.randomUUID();
  const selfManagerRoleId = crypto.randomUUID();
  const selfManagerAssignmentId = crypto.randomUUID();
  const managerPermission = await fetch(`${url}/rest/v1/permissions`, {
    method: "POST", headers: restHeaders,
    body: JSON.stringify({ id: managerPermissionId, permission_code: "manage_research_devices" }),
  });
  if (!managerPermission.ok) throw new Error(`DEVICE_MANAGER_PERMISSION_FIXTURE_FAILED:${await managerPermission.text()}`);
  const selfManagerRows = [
    ["roles", { id: selfManagerRoleId, role_code: "synthetic_device_manager_self_test", is_active: true }],
    ["role_permissions", { role_id: selfManagerRoleId, permission_id: managerPermissionId }],
    ["member_role_assignments", {
      id: selfManagerAssignmentId, member_id: memberId, role_id: selfManagerRoleId, vdc_id: vdcId, is_active: true,
    }],
  ];
  for (const [table, row] of selfManagerRows as Array<[string, Record<string, unknown>]>) {
    const seeded = await fetch(`${url}/rest/v1/${table}`, {
      method: "POST", headers: restHeaders, body: JSON.stringify(row),
    });
    if (!seeded.ok) throw new Error(`DEVICE_MANAGER_SELF_ROLE_FIXTURE_FAILED:${await seeded.text()}`);
  }
  const decideDevice = (token: string, decision: string, reason: string | null) =>
    fetch(`${url}/rest/v1/rpc/research_decide_device_registration`, {
      method: "POST",
      headers: { apikey: anonKey, authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: JSON.stringify({
        p_vdc_id: vdcId, p_device_id: enrolStartPayload.device_id,
        p_decision: decision, p_reason: reason,
      }),
    });
  const selfApproval = await decideDevice(session.access_token, "approve", null);
  const selfApprovalPayload = await selfApproval.json();
  if (selfApproval.status !== 403 || selfApprovalPayload.message !== "DEVICE_SELF_APPROVAL_NOT_ALLOWED") {
    throw new Error(`DEVICE_SELF_APPROVAL_NOT_BLOCKED:${selfApproval.status}:${JSON.stringify(selfApprovalPayload)}`);
  }

  const approverEmail = `research-approver-${crypto.randomUUID()}@example.test`;
  const approverPassword = `Test-${crypto.randomUUID()}-Aa9!`;
  const approverCreate = await fetch(`${url}/auth/v1/admin/users`, {
    method: "POST",
    headers: { apikey: serviceRoleKey, authorization: `Bearer ${serviceRoleKey}`, "content-type": "application/json" },
    body: JSON.stringify({ email: approverEmail, password: approverPassword, email_confirm: true }),
  });
  if (!approverCreate.ok) throw new Error(`DEVICE_APPROVER_AUTH_CREATE_FAILED:${await approverCreate.text()}`);
  const approverSignIn = await fetch(`${url}/auth/v1/token?grant_type=password`, {
    method: "POST", headers: { apikey: anonKey, "content-type": "application/json" },
    body: JSON.stringify({ email: approverEmail, password: approverPassword }),
  });
  if (!approverSignIn.ok) throw new Error(`DEVICE_APPROVER_SIGNIN_FAILED:${await approverSignIn.text()}`);
  const approverSession = await approverSignIn.json();
  const approverMemberId = crypto.randomUUID();
  const approverRoleId = crypto.randomUUID();
  const approverAssignmentId = crypto.randomUUID();
  const approverRows = [
    ["members", { id: approverMemberId, user_id: approverSession.user.id, status: "approved", vdc_id: vdcId }],
    ["user_accounts", { id: approverSession.user.id, member_id: approverMemberId, account_status: "active" }],
    ["roles", { id: approverRoleId, role_code: "synthetic_independent_device_approver", is_active: true }],
    ["role_permissions", { role_id: approverRoleId, permission_id: managerPermissionId }],
    ["member_role_assignments", {
      id: approverAssignmentId, member_id: approverMemberId, role_id: approverRoleId, vdc_id: vdcId, is_active: true,
    }],
  ];
  for (const [table, row] of approverRows as Array<[string, Record<string, unknown>]>) {
    const seeded = await fetch(`${url}/rest/v1/${table}`, {
      method: "POST", headers: restHeaders, body: JSON.stringify(row),
    });
    if (!seeded.ok) throw new Error(`DEVICE_APPROVER_ROLE_FIXTURE_FAILED:${await seeded.text()}`);
  }
  const independentApproval = await decideDevice(approverSession.access_token, "approve", "Synthetic independent approval");
  const independentApprovalPayload = await independentApproval.json();
  if (!independentApproval.ok || independentApprovalPayload !== enrolStartPayload.device_id) {
    throw new Error(`INDEPENDENT_DEVICE_APPROVAL_FAILED:${independentApproval.status}:${JSON.stringify(independentApprovalPayload)}`);
  }
  const approvedDeviceResponse = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${enrolStartPayload.device_id}&select=status,approved_by,approved_at`,
    { headers: restHeaders },
  );
  const approvedDeviceRows = await approvedDeviceResponse.json();
  if (!approvedDeviceResponse.ok || approvedDeviceRows[0]?.status !== "active"
    || approvedDeviceRows[0]?.approved_by !== approverSession.user.id || !approvedDeviceRows[0]?.approved_at) {
    throw new Error(`INDEPENDENT_APPROVAL_NOT_PERSISTED:${approvedDeviceResponse.status}:${JSON.stringify(approvedDeviceRows)}`);
  }
  const missingReasonRevoke = await decideDevice(approverSession.access_token, "revoke", "no");
  const missingReasonPayload = await missingReasonRevoke.json();
  if (missingReasonRevoke.status !== 400 || missingReasonPayload.message !== "DEVICE_DECISION_REASON_REQUIRED") {
    throw new Error(`DEVICE_REVOCATION_REASON_NOT_REQUIRED:${missingReasonRevoke.status}:${JSON.stringify(missingReasonPayload)}`);
  }
  const revokeDevice = await decideDevice(approverSession.access_token, "revoke", "Synthetic security test revocation");
  const revokePayload = await revokeDevice.json();
  if (!revokeDevice.ok || revokePayload !== enrolStartPayload.device_id) {
    throw new Error(`INDEPENDENT_DEVICE_REVOCATION_FAILED:${revokeDevice.status}:${JSON.stringify(revokePayload)}`);
  }
  const revokedDeviceState = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${enrolStartPayload.device_id}&select=status,revoked_by,revoked_at,revocation_reason`,
    { headers: restHeaders },
  );
  const revokedDeviceRows = await revokedDeviceState.json();
  if (!revokedDeviceState.ok || revokedDeviceRows[0]?.status !== "revoked"
    || revokedDeviceRows[0]?.revoked_by !== approverSession.user.id
    || revokedDeviceRows[0]?.revocation_reason !== "Synthetic security test revocation") {
    throw new Error(`DEVICE_REVOCATION_NOT_PERSISTED:${revokedDeviceState.status}:${JSON.stringify(revokedDeviceRows)}`);
  }

  const syncDeviceId = crypto.randomUUID();
  const syncStudyId = crypto.randomUUID();
  const syncAssignmentId = crypto.randomUUID();
  const syncInterviewId = crypto.randomUUID();
  const syncDeviceInsert = await fetch(`${url}/rest/v1/research_device_registrations`, {
    method: "POST", headers: restHeaders,
    body: JSON.stringify({
      id: syncDeviceId, user_id: session.user.id, vdc_id: vdcId,
      status: "active", key_version: 1,
      proof_signing_public_key_jwk: signingPublicJwk,
      proof_signing_fingerprint: signingFingerprint,
    }),
  });
  if (!syncDeviceInsert.ok) throw new Error(`SYNC_DEVICE_FIXTURE_FAILED:${await syncDeviceInsert.text()}`);
  const eligibilityInsert = await fetch(`${url}/rest/v1/research_sync_eligibility`, {
    method: "POST", headers: restHeaders,
    body: JSON.stringify({
      device_registration_id: syncDeviceId, user_id: session.user.id, vdc_id: vdcId,
      study_id: syncStudyId, assignment_id: syncAssignmentId, interview_id: syncInterviewId,
      fieldwork_status: "authorized", consent_status: "agreed", expected_revision: 1,
    }),
  });
  if (!eligibilityInsert.ok) throw new Error(`SYNC_ELIGIBILITY_FIXTURE_FAILED:${await eligibilityInsert.text()}`);
  const syncRequest = () => handler(new Request(`${url}/functions/v1/research-device-gateway/sync/challenge`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: vdcId, device_id: syncDeviceId, interview_id: syncInterviewId,
      expected_revision: 1, batch_id: crypto.randomUUID(),
      answers: [{ question_id: "synthetic-question", answer_status: "answered", answer_value: "synthetic-answer" }],
    }),
  }));
  const issuedChallenge = await syncRequest();
  const issuedPayload = await issuedChallenge.json();
  if (issuedChallenge.status !== 201 || issuedPayload.status !== "challenge_issued"
    || !issuedPayload.challenge_id || issuedPayload.signed_envelope?.key_version !== 1) {
    throw new Error(`SYNC_CHALLENGE_HTTP_FLOW_FAILED:${issuedChallenge.status}:${JSON.stringify(issuedPayload)}`);
  }

  const signedEnvelope = issuedPayload.signed_envelope;
  const signature = await signResearchP256Proof(crypto, syncKeys.signingPrivateKey, signedEnvelope);
  const acceptanceRequest = (proof = signature, answerSet = [
    { question_id: "synthetic-question", answer_status: "answered", answer_value: "synthetic-answer" },
  ]) => handler(new Request(`${url}/functions/v1/research-device-gateway/sync/accept`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: issuedPayload.challenge_id, nonce: signedEnvelope.nonce,
      signature: proof, answers: answerSet,
    }),
  }));
  const invalidProof = await acceptanceRequest("invalidsig12345");
  const invalidProofPayload = await invalidProof.json();
  if (invalidProof.status !== 400 || invalidProofPayload.error !== "DEVICE_PROOF_SIGNATURE_FORMAT_INVALID") {
    throw new Error(`INVALID_SYNC_SIGNATURE_NOT_REJECTED:${invalidProof.status}:${JSON.stringify(invalidProofPayload)}`);
  }
  // Revoke collection authority after challenge issuance and proof creation.
  // The gateway must re-check the live VDC permission before accepting the batch;
  // the challenge must remain usable after authority is restored.
  const revokeCollectionBeforeAccept = await fetch(
    `${url}/rest/v1/member_role_assignments?id=eq.${assignmentId}`,
    { method: "PATCH", headers: restHeaders, body: JSON.stringify({ is_active: false }) },
  );
  if (!revokeCollectionBeforeAccept.ok) {
    throw new Error(`COLLECTION_PERMISSION_REVOKE_BEFORE_ACCEPT_FAILED:${await revokeCollectionBeforeAccept.text()}`);
  }
  const deniedAfterPermissionRevocation = await acceptanceRequest();
  const deniedAfterPermissionRevocationPayload = await deniedAfterPermissionRevocation.json();
  if (deniedAfterPermissionRevocation.status !== 403
    || deniedAfterPermissionRevocationPayload.error !== "ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED") {
    throw new Error(`COLLECTION_PERMISSION_REVOCATION_NOT_ENFORCED_AT_ACCEPTANCE:${deniedAfterPermissionRevocation.status}:${JSON.stringify(deniedAfterPermissionRevocationPayload)}`);
  }
  const restoreCollectionBeforeAccept = await fetch(
    `${url}/rest/v1/member_role_assignments?id=eq.${assignmentId}`,
    { method: "PATCH", headers: restHeaders, body: JSON.stringify({ is_active: true }) },
  );
  if (!restoreCollectionBeforeAccept.ok || await permissionRpc(vdcId) !== true) {
    throw new Error("COLLECTION_PERMISSION_RESTORE_BEFORE_ACCEPT_FAILED");
  }

  const acceptedResponse = await acceptanceRequest();
  const acceptedReceipt = await acceptedResponse.json();
  if (acceptedResponse.status !== 200 || acceptedReceipt.status !== "accepted"
    || acceptedReceipt.saved_count !== 1 || acceptedReceipt.previous_revision !== 1
    || acceptedReceipt.new_revision !== 2 || acceptedReceipt.batch_id !== signedEnvelope.batch_id
    || acceptedReceipt.device_id !== syncDeviceId || acceptedReceipt.payload_sha256 !== signedEnvelope.payload_sha256) {
    throw new Error(`SYNC_ACCEPTANCE_HTTP_FLOW_FAILED:${acceptedResponse.status}:${JSON.stringify(acceptedReceipt)}`);
  }
  const retryResponse = await acceptanceRequest();
  const retryReceipt = await retryResponse.json();
  if (retryResponse.status !== 200 || retryReceipt.idempotent_retry !== true
    || retryReceipt.batch_id !== acceptedReceipt.batch_id
    || retryReceipt.payload_sha256 !== acceptedReceipt.payload_sha256) {
    throw new Error(`SYNC_ACCEPTANCE_IDEMPOTENT_RETRY_FAILED:${retryResponse.status}:${JSON.stringify(retryReceipt)}`);
  }
  const receiptVerifyResponse = await handler(new Request(`${url}/functions/v1/research-device-gateway/sync/receipt/verify`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({ device_id: syncDeviceId, batch_id: signedEnvelope.batch_id }),
  }));
  const verifiedReceipt = await receiptVerifyResponse.json();
  if (receiptVerifyResponse.status !== 200 || verifiedReceipt.status !== "verified"
    || verifiedReceipt.receipt?.payload_sha256 !== acceptedReceipt.payload_sha256) {
    throw new Error(`SYNC_RECEIPT_HTTP_VERIFICATION_FAILED:${receiptVerifyResponse.status}:${JSON.stringify(verifiedReceipt)}`);
  }
  const mismatchedRetry = await acceptanceRequest(signature, [
    { question_id: "synthetic-question", answer_status: "answered", answer_value: "tampered-answer" },
  ]);
  const mismatchedRetryPayload = await mismatchedRetry.json();
  if (mismatchedRetry.status !== 400 || mismatchedRetryPayload.error !== "SYNC_PAYLOAD_DIGEST_MISMATCH") {
    throw new Error(`SYNC_PAYLOAD_MUTATION_NOT_REJECTED:${mismatchedRetry.status}:${JSON.stringify(mismatchedRetryPayload)}`);
  }

  const denyConsent = await fetch(
    `${url}/rest/v1/research_sync_eligibility?device_registration_id=eq.${syncDeviceId}`,
    { method: "PATCH", headers: restHeaders, body: JSON.stringify({ consent_status: "withdrawn" }) },
  );
  if (!denyConsent.ok) throw new Error("CONSENT_WITHDRAWAL_FIXTURE_FAILED");
  const blockedByConsent = await syncRequest();
  const blockedConsentPayload = await blockedByConsent.json();
  if (blockedByConsent.status !== 403
    || blockedConsentPayload.error !== "ACTIVE_FIELDWORK_CONSENT_AND_INSTRUMENT_REQUIRED") {
    throw new Error(`WITHDRAWN_CONSENT_NOT_BLOCKED:${blockedByConsent.status}:${JSON.stringify(blockedConsentPayload)}`);
  }

  const restoreConsent = await fetch(
    `${url}/rest/v1/research_sync_eligibility?device_registration_id=eq.${syncDeviceId}`,
    { method: "PATCH", headers: restHeaders, body: JSON.stringify({ consent_status: "agreed" }) },
  );
  if (!restoreConsent.ok) throw new Error("CONSENT_RESTORE_FIXTURE_FAILED");
  const revokeSyncDevice = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${syncDeviceId}`,
    { method: "PATCH", headers: restHeaders, body: JSON.stringify({ status: "revoked" }) },
  );
  if (!revokeSyncDevice.ok) throw new Error("SYNC_DEVICE_REVOCATION_FIXTURE_FAILED");
  const blockedByRevokedDevice = await syncRequest();
  const revokedDevicePayload = await blockedByRevokedDevice.json();
  if (blockedByRevokedDevice.status !== 403
    || revokedDevicePayload.error !== "ACTIVE_APPROVED_DEVICE_REQUIRED") {
    throw new Error(`REVOKED_DEVICE_NOT_BLOCKED:${blockedByRevokedDevice.status}:${JSON.stringify(revokedDevicePayload)}`);
  }

  const reactivateSyncDevice = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${syncDeviceId}`,
    { method: "PATCH", headers: restHeaders, body: JSON.stringify({ status: "active" }) },
  );
  if (!reactivateSyncDevice.ok) throw new Error("SYNC_DEVICE_RESTORE_FIXTURE_FAILED");
  const changeRevision = await fetch(
    `${url}/rest/v1/research_sync_eligibility?device_registration_id=eq.${syncDeviceId}`,
    { method: "PATCH", headers: restHeaders, body: JSON.stringify({ expected_revision: 2 }) },
  );
  if (!changeRevision.ok) throw new Error("REVISION_FIXTURE_UPDATE_FAILED");
  const blockedByRevision = await syncRequest();
  const revisionPayload = await blockedByRevision.json();
  if (blockedByRevision.status !== 409
    || revisionPayload.error !== "INTERVIEW_REVISION_OR_SCOPE_CONFLICT") {
    throw new Error(`STALE_INTERVIEW_REVISION_NOT_BLOCKED:${blockedByRevision.status}:${JSON.stringify(revisionPayload)}`);
  }

  const deviceId = crypto.randomUUID();
  const deviceInsert = await fetch(`${url}/rest/v1/research_device_registrations`, {
    method: "POST",
    headers: restHeaders,
    body: JSON.stringify({ id: deviceId, user_id: session.user.id, status: "active", key_version: 2 }),
  });
  if (!deviceInsert.ok) {
    throw new Error(`SERVICE_ROLE_DEVICE_FIXTURE_INSERT_FAILED:${deviceInsert.status}:${await deviceInsert.text()}`);
  }
  const keyInsert = await fetch(`${url}/rest/v1/research_device_key_versions`, {
    method: "POST",
    headers: restHeaders,
    body: JSON.stringify([
      { device_registration_id: deviceId, user_id: session.user.id, key_version: 1, status: "retired" },
      { device_registration_id: deviceId, user_id: session.user.id, key_version: 2, status: "active" },
    ]),
  });
  if (!keyInsert.ok) {
    throw new Error(`SERVICE_ROLE_KEY_FIXTURE_INSERT_FAILED:${keyInsert.status}:${await keyInsert.text()}`);
  }

  const retirementRequest = () => handler(new Request(`${url}/functions/v1/research-device-gateway/key-rotation/retirement/verify`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({ device_id: deviceId, old_key_version: 1, successor_key_version: 2 }),
  }));
  const verifiedRetirement = await retirementRequest();
  const retirementReceipt = await verifiedRetirement.json();
  if (verifiedRetirement.status !== 200 || retirementReceipt.status !== "retired"
    || retirementReceipt.retired_key_version !== 1 || retirementReceipt.active_key_version !== 2) {
    throw new Error(`SERVICE_ROLE_RETIREMENT_READ_PATH_FAILED:${verifiedRetirement.status}:${JSON.stringify(retirementReceipt)}`);
  }

  const tamperResponse = await fetch(
    `${url}/rest/v1/research_device_key_versions?device_registration_id=eq.${deviceId}&user_id=eq.${session.user.id}&key_version=eq.1`,
    {
      method: "PATCH",
      headers: { ...restHeaders, prefer: "return=minimal" },
      body: JSON.stringify({ status: "active" }),
    },
  );
  if (!tamperResponse.ok) {
    throw new Error(`SERVICE_ROLE_KEY_STATE_UPDATE_FAILED:${tamperResponse.status}:${await tamperResponse.text()}`);
  }
  const blockedRetirement = await retirementRequest();
  const blockedPayload = await blockedRetirement.json();
  if (blockedRetirement.status !== 409 || blockedPayload.error !== "DEVICE_KEY_RETIREMENT_SERVER_STATE_INVALID") {
    throw new Error(`STALE_OLD_KEY_STATE_NOT_REJECTED:${blockedRetirement.status}:${JSON.stringify(blockedPayload)}`);
  }

  const userResponse = await fetch(`${url}/auth/v1/user`, {
    headers: { apikey: anonKey, authorization: `Bearer ${session.access_token}` },
  });
  if (!userResponse.ok) throw new Error(`LOCAL_AUTH_USER_ENDPOINT_FAILED:${userResponse.status}`);
  const authenticated = await userResponse.json();
  if (authenticated.id !== session.user.id) throw new Error("LOCAL_AUTH_USER_ID_MISMATCH");
});

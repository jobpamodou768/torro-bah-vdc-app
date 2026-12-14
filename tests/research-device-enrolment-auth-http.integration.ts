import { createResearchDeviceGatewayHandler } from "../supabase/functions/research-device-enrolment-gateway/index.ts";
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
    study_id: crypto.randomUUID(),
    fieldwork_authorization_id: crypto.randomUUID(),
    assignment_id: crypto.randomUUID(),
    device_label: "Synthetic denied HTTP device",
    platform: "pwa",
    signing_public_jwk: { kty: "EC", crv: "P-256", x: "A".repeat(43), y: "B".repeat(43) },
    agreement_public_jwk: { kty: "EC", crv: "P-256", x: "C".repeat(43), y: "D".repeat(43) },
  };

  const unauthenticated = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/start`, {
    method: "POST",
    headers: { authorization: "Bearer deliberately-invalid-token", "content-type": "application/json" },
    body: JSON.stringify(body),
  }));
  if (unauthenticated.status !== 401) {
    throw new Error(`INVALID_BEARER_TOKEN_NOT_REJECTED:${unauthenticated.status}`);
  }

  const denied = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/start`, {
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
  const startEnrolment = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/start`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: vdcId, study_id: enrolStudyId,
      fieldwork_authorization_id: enrolAuthorizationId, assignment_id: enrolAssignmentId,
      device_label: "Synthetic HTTP test device", platform: "android",
      signing_public_jwk: enrolKeys.signingPublicJwk, agreement_public_jwk: enrolKeys.agreementPublicJwk,
    }),
  }));
  let enrolStartPayload = await startEnrolment.json();
  if (startEnrolment.status !== 201 || enrolStartPayload.status !== "pending_proof"
    || !enrolStartPayload.device_id || !enrolStartPayload.challenge_id) {
    throw new Error(`DEVICE_ENROLMENT_START_HTTP_FAILED:${startEnrolment.status}:${JSON.stringify(enrolStartPayload)}`);
  }

  // Simulate a browser that lost the first successful start response. Expire
  // its challenge in the local test database, then retry with the exact same
  // saved key pair. The gateway must return the same pending device, not a duplicate.
  const expiredCreatedAt = new Date(Date.now() - 6 * 60 * 1000).toISOString();
  const expiredAt = new Date(Date.now() - 1000).toISOString();
  const expireLostResponseChallenge = await fetch(
    `${url}/rest/v1/research_device_enrolment_challenges?id=eq.${enrolStartPayload.challenge_id}`,
    { method: "PATCH", headers: restHeaders,
      body: JSON.stringify({ created_at: expiredCreatedAt, expires_at: expiredAt }) },
  );
  if (!expireLostResponseChallenge.ok) {
    throw new Error(`LOST_START_CHALLENGE_EXPIRY_FIXTURE_FAILED:${await expireLostResponseChallenge.text()}`);
  }
  const retriedStart = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/start`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: vdcId, study_id: enrolStudyId,
      fieldwork_authorization_id: enrolAuthorizationId, assignment_id: enrolAssignmentId,
      device_label: "Synthetic HTTP test device", platform: "android",
      signing_public_jwk: enrolKeys.signingPublicJwk, agreement_public_jwk: enrolKeys.agreementPublicJwk,
    }),
  }));
  const retriedStartPayload = await retriedStart.json();
  if (retriedStart.status !== 201 || retriedStartPayload.status !== "pending_proof"
    || retriedStartPayload.device_id !== enrolStartPayload.device_id
    || retriedStartPayload.challenge_id === enrolStartPayload.challenge_id) {
    throw new Error(`LOST_START_RESPONSE_RECOVERY_FAILED:${retriedStart.status}:${JSON.stringify(retriedStartPayload)}`);
  }
  const expiredProofSignature = await signResearchP256Proof(
    crypto, enrolKeys.signingPrivateKey, enrolStartPayload.signed_envelope,
  );
  const expiredProof = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/verify`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: enrolStartPayload.challenge_id,
      nonce: enrolStartPayload.signed_envelope.nonce,
      signature: expiredProofSignature,
    }),
  }));
  const expiredProofPayload = await expiredProof.json();
  if (expiredProof.status !== 400 || expiredProofPayload.error !== "DEVICE_ENROLMENT_CHALLENGE_INVALID") {
    throw new Error(`EXPIRED_ENROLMENT_CHALLENGE_ACCEPTED:${expiredProof.status}:${JSON.stringify(expiredProofPayload)}`);
  }

  enrolStartPayload = retriedStartPayload;

  const duplicateActiveStart = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/start`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: vdcId, study_id: enrolStudyId,
      fieldwork_authorization_id: enrolAuthorizationId, assignment_id: enrolAssignmentId,
      device_label: "Synthetic HTTP duplicate device", platform: "android",
      signing_public_jwk: enrolKeys.signingPublicJwk, agreement_public_jwk: enrolKeys.agreementPublicJwk,
    }),
  }));
  const duplicateActivePayload = await duplicateActiveStart.json();
  if (duplicateActiveStart.status !== 409
    || duplicateActivePayload.error !== "DEVICE_ENROLMENT_CHALLENGE_ALREADY_ACTIVE") {
    throw new Error(`ACTIVE_CHALLENGE_DUPLICATE_NOT_BLOCKED:${duplicateActiveStart.status}:${JSON.stringify(duplicateActivePayload)}`);
  }

  const enrolSignature = await signResearchP256Proof(crypto, enrolKeys.signingPrivateKey, enrolStartPayload.signed_envelope);

  // A different authenticated account cannot read this device or submit its
  // proof, even if it is given the challenge ID and a mathematically valid signature.
  const outsiderEmail = `research-outsider-${crypto.randomUUID()}@example.test`;
  const outsiderPassword = `Test-${crypto.randomUUID()}-Aa9!`;
  const outsiderCreate = await fetch(`${url}/auth/v1/admin/users`, {
    method: "POST",
    headers: { apikey: serviceRoleKey, authorization: `Bearer ${serviceRoleKey}`, "content-type": "application/json" },
    body: JSON.stringify({ email: outsiderEmail, password: outsiderPassword, email_confirm: true }),
  });
  if (!outsiderCreate.ok) throw new Error(`DEVICE_OUTSIDER_CREATE_FAILED:${await outsiderCreate.text()}`);
  const outsiderSignIn = await fetch(`${url}/auth/v1/token?grant_type=password`, {
    method: "POST", headers: { apikey: anonKey, "content-type": "application/json" },
    body: JSON.stringify({ email: outsiderEmail, password: outsiderPassword }),
  });
  if (!outsiderSignIn.ok) throw new Error(`DEVICE_OUTSIDER_SIGNIN_FAILED:${await outsiderSignIn.text()}`);
  const outsiderSession = await outsiderSignIn.json();

  // Give this second account legitimate audit access in a different VDC.
  // It must still be unable to read the original VDC's device registration.
  const auditPermissionLookup = await fetch(
    `${url}/rest/v1/permissions?permission_code=eq.audit_research_history&select=id`,
    { headers: restHeaders },
  );
  if (!auditPermissionLookup.ok) {
    throw new Error(`CROSS_VDC_AUDIT_PERMISSION_LOOKUP_FAILED:${await auditPermissionLookup.text()}`);
  }
  const auditPermissionRows = await auditPermissionLookup.json();
  let auditPermissionId = auditPermissionRows[0]?.id as string | undefined;
  if (!auditPermissionId) {
    auditPermissionId = crypto.randomUUID();
    const createAuditPermission = await fetch(`${url}/rest/v1/permissions`, {
      method: "POST", headers: restHeaders,
      body: JSON.stringify({ id: auditPermissionId, permission_code: "audit_research_history" }),
    });
    if (!createAuditPermission.ok) {
      throw new Error(`CROSS_VDC_AUDIT_PERMISSION_CREATE_FAILED:${await createAuditPermission.text()}`);
    }
  }
  const outsiderMemberId = crypto.randomUUID();
  const outsiderRoleId = crypto.randomUUID();
  const outsiderRoleAssignmentId = crypto.randomUUID();
  const outsiderOtherVdcRows = [
    ["members", { id: outsiderMemberId, user_id: outsiderSession.user.id, status: "approved", vdc_id: otherVdcId }],
    ["user_accounts", { id: outsiderSession.user.id, member_id: outsiderMemberId, account_status: "active" }],
    ["roles", { id: outsiderRoleId, role_code: `synthetic_other_vdc_auditor_${crypto.randomUUID()}`, is_active: true }],
    ["role_permissions", { role_id: outsiderRoleId, permission_id: auditPermissionId }],
    ["member_role_assignments", {
      id: outsiderRoleAssignmentId, member_id: outsiderMemberId, role_id: outsiderRoleId,
      vdc_id: otherVdcId, is_active: true, start_date: "2026-01-01", end_date: null,
    }],
  ] as Array<[string, Record<string, unknown>]>;
  for (const [table, row] of outsiderOtherVdcRows) {
    const seeded = await fetch(`${url}/rest/v1/${table}`, {
      method: "POST", headers: restHeaders, body: JSON.stringify(row),
    });
    if (!seeded.ok) {
      throw new Error(`CROSS_VDC_AUDITOR_FIXTURE_FAILED:${table}:${await seeded.text()}`);
    }
  }
  const outsiderAuditScope = await fetch(`${url}/rest/v1/rpc/has_vdc_permission`, {
    method: "POST",
    headers: { apikey: anonKey, authorization: `Bearer ${outsiderSession.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({ p_permission_code: "audit_research_history", p_vdc_id: otherVdcId }),
  });
  const outsiderAuditScopeResult = await outsiderAuditScope.json();
  const outsiderWrongVdcScope = await fetch(`${url}/rest/v1/rpc/has_vdc_permission`, {
    method: "POST",
    headers: { apikey: anonKey, authorization: `Bearer ${outsiderSession.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({ p_permission_code: "audit_research_history", p_vdc_id: vdcId }),
  });
  const outsiderWrongVdcScopeResult = await outsiderWrongVdcScope.json();
  if (!outsiderAuditScope.ok || outsiderAuditScopeResult !== true
    || !outsiderWrongVdcScope.ok || outsiderWrongVdcScopeResult !== false) {
    throw new Error(`CROSS_VDC_AUDITOR_PERMISSION_SCOPE_FAILED:other=${JSON.stringify(outsiderAuditScopeResult)}:target=${JSON.stringify(outsiderWrongVdcScopeResult)}`);
  }
  const outsiderDeviceRead = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${enrolStartPayload.device_id}&select=id`,
    { headers: { apikey: anonKey, authorization: `Bearer ${outsiderSession.access_token}` } },
  );
  const outsiderDeviceRows = await outsiderDeviceRead.json();
  if (!outsiderDeviceRead.ok || outsiderDeviceRows.length !== 0) {
    throw new Error(`CROSS_ACCOUNT_DEVICE_READ_NOT_ISOLATED:${outsiderDeviceRead.status}:${JSON.stringify(outsiderDeviceRows)}`);
  }
  const wrongUserProof = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/verify`, {
    method: "POST",
    headers: { authorization: `Bearer ${outsiderSession.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: enrolStartPayload.challenge_id,
      nonce: enrolStartPayload.signed_envelope.nonce,
      signature: enrolSignature,
    }),
  }));
  const wrongUserProofPayload = await wrongUserProof.json();
  if (wrongUserProof.status !== 400 || wrongUserProofPayload.error !== "DEVICE_ENROLMENT_CHALLENGE_INVALID") {
    throw new Error(`CROSS_ACCOUNT_DEVICE_PROOF_NOT_ISOLATED:${wrongUserProof.status}:${JSON.stringify(wrongUserProofPayload)}`);
  }
  const finishEnrolment = (proof = enrolSignature) => handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/verify`, {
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
  // Race two valid submissions for the same one-time challenge. PostgreSQL
  // must permit only one proof transition; the other request may observe the
  // completed state and receive the gateway's safe idempotent response.
  const simultaneousProofs = await Promise.all([finishEnrolment(), finishEnrolment()]);
  const simultaneousProofResults = await Promise.all(simultaneousProofs.map(async response => ({
    status: response.status,
    payload: await response.json(),
  })));
  const successfulProofs = simultaneousProofResults.filter(item =>
    item.status === 200 && item.payload.status === "pending_approval"
      && item.payload.device_id === enrolStartPayload.device_id);
  const proofCompletionConflicts = simultaneousProofResults.filter(item =>
    item.status === 500 && item.payload.error === "REQUEST_FAILED");
  if (successfulProofs.length < 1 || successfulProofs.length + proofCompletionConflicts.length !== 2) {
    throw new Error(`SIMULTANEOUS_DEVICE_PROOF_REPLAY_UNSAFE:${JSON.stringify(simultaneousProofResults)}`);
  }
  const freshProofSuccesses = successfulProofs.filter(item =>
    String(item.payload.message ?? "").includes("Independent VDC approval is still required"));
  if (freshProofSuccesses.length !== 1) {
    throw new Error(`SIMULTANEOUS_DEVICE_PROOF_TRANSITION_COUNT_INVALID:${JSON.stringify(simultaneousProofResults)}`);
  }
  const duplicateRegisteredStart = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/start`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: vdcId, study_id: enrolStudyId,
      fieldwork_authorization_id: enrolAuthorizationId, assignment_id: enrolAssignmentId,
      device_label: "Synthetic HTTP duplicate device", platform: "android",
      signing_public_jwk: enrolKeys.signingPublicJwk, agreement_public_jwk: enrolKeys.agreementPublicJwk,
    }),
  }));
  const duplicateRegisteredPayload = await duplicateRegisteredStart.json();
  if (duplicateRegisteredStart.status !== 409
    || duplicateRegisteredPayload.error !== "DEVICE_KEY_ALREADY_REGISTERED") {
    throw new Error(`REGISTERED_DEVICE_KEY_DUPLICATE_NOT_BLOCKED:${duplicateRegisteredStart.status}:${JSON.stringify(duplicateRegisteredPayload)}`);
  }
  // Five challenges per user/VDC/hour is a strict cap even when starts race.
  // Two challenges already exist above, so only three of these five distinct
  // concurrent key pairs may be admitted; the other two must receive HTTP 429.
  const concurrentStarts = await Promise.all(Array.from({ length: 5 }, async (_, index) => {
    const keys = await generateResearchDeviceKeyPairs(crypto);
    const response = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/start`, {
      method: "POST",
      headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
      body: JSON.stringify({
        vdc_id: vdcId, study_id: enrolStudyId,
        fieldwork_authorization_id: enrolAuthorizationId, assignment_id: enrolAssignmentId,
        device_label: `Synthetic concurrent test device ${index + 1}`, platform: "android",
        signing_public_jwk: keys.signingPublicJwk, agreement_public_jwk: keys.agreementPublicJwk,
      }),
    }));
    return { status: response.status, payload: await response.json() };
  }));
  const admittedStarts = concurrentStarts.filter(item => item.status === 201);
  const limitedStarts = concurrentStarts.filter(item => item.status === 429
    && item.payload.error === "DEVICE_ENROLMENT_RATE_LIMITED");
  if (admittedStarts.length !== 3 || limitedStarts.length !== 2) {
    throw new Error(`CONCURRENT_ENROLMENT_RATE_LIMIT_FAILED:admitted=${admittedStarts.length}:limited=${limitedStarts.length}:${JSON.stringify(concurrentStarts)}`);
  }

  const enrolRetry = await finishEnrolment();
  const enrolRetryPayload = await enrolRetry.json();
  if (enrolRetry.status !== 200 || enrolRetryPayload.status !== "pending_approval"
    || !String(enrolRetryPayload.message ?? "").includes("already verified")) {
    throw new Error(`DEVICE_ENROLMENT_PROOF_RETRY_FAILED:${enrolRetry.status}:${JSON.stringify(enrolRetryPayload)}`);
  }
  // The authenticated device owner may read their registration, but cannot
  // mutate or delete it through the table REST API.
  const clientWriteHeaders = {
    apikey: anonKey,
    authorization: `Bearer ${session.access_token}`,
    "content-type": "application/json",
    prefer: "return=representation",
  };
  const directDeviceUpdate = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${enrolStartPayload.device_id}`,
    { method: "PATCH", headers: clientWriteHeaders, body: JSON.stringify({ device_label: "CLIENT WRITE MUST BE DENIED" }) },
  );
  const directDeviceDelete = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${enrolStartPayload.device_id}`,
    { method: "DELETE", headers: clientWriteHeaders },
  );
  const directUpdateRows = directDeviceUpdate.ok ? await directDeviceUpdate.json() : [];
  const directDeleteRows = directDeviceDelete.ok ? await directDeviceDelete.json() : [];
  // PostgREST may return HTTP 200 with an empty representation when RLS
  // filters every target row. Assert that no row was changed or deleted,
  // rather than treating an empty successful response as a write.
  if (directDeviceUpdate.ok && (!Array.isArray(directUpdateRows) || directUpdateRows.length !== 0)
    || directDeviceDelete.ok && (!Array.isArray(directDeleteRows) || directDeleteRows.length !== 0)) {
    throw new Error(`DIRECT_CLIENT_DEVICE_WRITE_NOT_DENIED:update=${directDeviceUpdate.status}:${JSON.stringify(directUpdateRows)}:delete=${directDeviceDelete.status}:${JSON.stringify(directDeleteRows)}`);
  }
  const clientWriteState = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${enrolStartPayload.device_id}&select=id,status,device_label`,
    { headers: restHeaders },
  );
  const clientWriteRows = await clientWriteState.json();
  if (!clientWriteState.ok || clientWriteRows[0]?.status !== "pending_approval"
    || clientWriteRows[0]?.device_label === "CLIENT WRITE MUST BE DENIED") {
    throw new Error(`DIRECT_CLIENT_DEVICE_WRITE_CHANGED_RECORD:${clientWriteState.status}:${JSON.stringify(clientWriteRows)}`);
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
  // A user with audit authority in another VDC must not be able to decide
  // this VDC's device registration.
  const crossVdcApproval = await decideDevice(outsiderSession.access_token, "approve", "Unauthorised cross-VDC attempt");
  const crossVdcApprovalPayload = await crossVdcApproval.json();
  if (crossVdcApproval.status !== 403
    || crossVdcApprovalPayload.message !== "DEVICE_MANAGEMENT_NOT_AUTHORISED") {
    throw new Error(`CROSS_VDC_DEVICE_APPROVAL_NOT_BLOCKED:${crossVdcApproval.status}:${JSON.stringify(crossVdcApprovalPayload)}`);
  }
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
  // A manager cannot approve a device whose proof has not been verified.
  // Use a separate concurrent-start fixture, leaving the primary device flow
  // intact for the successful approval/revocation checks below.
  const unverifiedDeviceId = admittedStarts[0]?.payload?.device_id;
  if (!unverifiedDeviceId) throw new Error("UNVERIFIED_DEVICE_APPROVAL_FIXTURE_MISSING");
  const prematureFixtureApproval = await fetch(`${url}/rest/v1/rpc/research_decide_device_registration`, {
    method: "POST",
    headers: { apikey: anonKey, authorization: `Bearer ${approverSession.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      p_vdc_id: vdcId, p_device_id: unverifiedDeviceId,
      p_decision: "approve", p_reason: "Synthetic premature approval attempt",
    }),
  });
  const prematureFixturePayload = await prematureFixtureApproval.json();
  if (prematureFixtureApproval.status !== 400
    || prematureFixturePayload.message !== "VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL") {
    throw new Error(`UNVERIFIED_DEVICE_APPROVAL_NOT_BLOCKED:${prematureFixtureApproval.status}:${JSON.stringify(prematureFixturePayload)}`);
  }
  const rejectUnverifiedDevice = await fetch(`${url}/rest/v1/rpc/research_decide_device_registration`, {
    method: "POST",
    headers: { apikey: anonKey, authorization: `Bearer ${approverSession.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      p_vdc_id: vdcId, p_device_id: unverifiedDeviceId,
      p_decision: "reject", p_reason: "Synthetic unverified device rejection",
    }),
  });
  const rejectUnverifiedPayload = await rejectUnverifiedDevice.json();
  if (!rejectUnverifiedDevice.ok || rejectUnverifiedPayload !== unverifiedDeviceId) {
    throw new Error(`UNVERIFIED_DEVICE_REJECTION_FAILED:${rejectUnverifiedDevice.status}:${JSON.stringify(rejectUnverifiedPayload)}`);
  }
  const rejectedUnverifiedState = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${unverifiedDeviceId}&select=status,approval_reason`,
    { headers: restHeaders },
  );
  const rejectedUnverifiedRows = await rejectedUnverifiedState.json();
  if (!rejectedUnverifiedState.ok || rejectedUnverifiedRows[0]?.status !== "rejected"
    || rejectedUnverifiedRows[0]?.approval_reason !== "Synthetic unverified device rejection") {
    throw new Error(`UNVERIFIED_DEVICE_REJECTION_NOT_PERSISTED:${rejectedUnverifiedState.status}:${JSON.stringify(rejectedUnverifiedRows)}`);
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

  // Revocation is terminal for this registration: the same public keys cannot
  // be enrolled again, and approval cannot restore the revoked row.
  const revokedKeyRetry = await handler(new Request(`${url}/functions/v1/research-device-enrolment-gateway/enrolment/start`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: vdcId, study_id: enrolStudyId,
      fieldwork_authorization_id: enrolAuthorizationId, assignment_id: enrolAssignmentId,
      device_label: "Synthetic revoked-key retry", platform: "android",
      signing_public_jwk: enrolKeys.signingPublicJwk,
      agreement_public_jwk: enrolKeys.agreementPublicJwk,
    }),
  }));
  const revokedKeyRetryPayload = await revokedKeyRetry.json();
  if (revokedKeyRetry.status !== 409
    || revokedKeyRetryPayload.error !== "DEVICE_KEY_ALREADY_REGISTERED") {
    throw new Error(`REVOKED_DEVICE_KEY_REUSE_NOT_BLOCKED:${revokedKeyRetry.status}:${JSON.stringify(revokedKeyRetryPayload)}`);
  }

  const revokedApproval = await decideDevice(approverSession.access_token, "approve", "Attempt to restore revoked device");
  const revokedApprovalPayload = await revokedApproval.json();
  if (revokedApproval.status !== 400
    || revokedApprovalPayload.message !== "VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL") {
    throw new Error(`REVOKED_DEVICE_REAPPROVAL_NOT_BLOCKED:${revokedApproval.status}:${JSON.stringify(revokedApprovalPayload)}`);
  }

  // The service-only activation RPC must independently fail closed for a
  // revoked device, even if a caller presents plausible activation evidence.
  const revokedActivation = await fetch(`${url}/rest/v1/rpc/research_activate_device_key_rotation`, {
    method: "POST",
    headers: {
      apikey: serviceRoleKey,
      authorization: `Bearer ${serviceRoleKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      p_actor_user_id: session.user.id,
      p_device_id: enrolStartPayload.device_id,
      p_expected_active_key_version: 1,
      p_successor_key_version: 2,
      p_manifest_digest: "a".repeat(64),
      p_migrated_item_count: 0,
      p_signature_reference: "b".repeat(64),
    }),
  });
  const revokedActivationPayload = await revokedActivation.json();
  if (revokedActivation.status !== 403
    || revokedActivationPayload.message !== "ACTIVE_DEVICE_KEY_VERSION_REQUIRED") {
    throw new Error(`REVOKED_DEVICE_KEY_ACTIVATION_NOT_BLOCKED:${revokedActivation.status}:${JSON.stringify(revokedActivationPayload)}`);
  }
  const revokedFinalState = await fetch(
    `${url}/rest/v1/research_device_registrations?id=eq.${enrolStartPayload.device_id}&select=status,key_version`,
    { headers: restHeaders },
  );
  const revokedFinalRows = await revokedFinalState.json();
  if (!revokedFinalState.ok || revokedFinalRows[0]?.status !== "revoked"
    || revokedFinalRows[0]?.key_version !== 1) {
    throw new Error(`REVOKED_DEVICE_STATE_CHANGED_AFTER_REPLAY:${revokedFinalState.status}:${JSON.stringify(revokedFinalRows)}`);
  }

});

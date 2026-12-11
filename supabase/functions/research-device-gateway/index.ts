import { createClient } from "https://esm.sh/@supabase/supabase-js@2.120.0";
import {
  decodeResearchBase64Url,
  encodeResearchSignatureBase64Url,
  researchPublicKeyFingerprint,
  validateP256PublicJwk,
  verifyResearchP256Proof,
  canonicalizeResearchEnvelope,
} from "../_shared/research-device-crypto.mjs";

const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
};
const MAX_BODY_BYTES = 128 * 1024;

function response(status: number, payload: Record<string, unknown>) {
  return new Response(JSON.stringify(payload), { status, headers: corsHeaders });
}

function requiredString(value: unknown, max = 200): string {
  if (typeof value !== "string" || value.length < 1 || value.length > max) {
    throw new TypeError("REQUEST_FIELD_INVALID");
  }
  return value;
}

function bytesToHex(bytes: Uint8Array): string {
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function readJson(req: Request) {
  const declared = Number(req.headers.get("content-length") ?? "0");
  if (declared > MAX_BODY_BYTES) throw new TypeError("REQUEST_TOO_LARGE");
  const raw = await req.text();
  if (new TextEncoder().encode(raw).length > MAX_BODY_BYTES) {
    throw new TypeError("REQUEST_TOO_LARGE");
  }
  return JSON.parse(raw);
}

function getClients(req: Request, createClientImpl: any, envReader: (name: string) => string | undefined) {
  const url = envReader("SUPABASE_URL");
  const anonKey = envReader("SUPABASE_ANON_KEY");
  const serviceKey = envReader("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("authorization");
  if (!url || !anonKey || !serviceKey || !authorization?.startsWith("Bearer ")) {
    throw new Error("GATEWAY_CONFIGURATION_OR_AUTH_MISSING");
  }
  const userClient = createClientImpl(url, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const serviceClient = createClientImpl(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  return { userClient, serviceClient };
}

async function authenticatedUser(userClient: any) {
  const { data, error } = await userClient.auth.getUser();
  if (error || !data.user) throw new Error("AUTHENTICATION_REQUIRED");
  return data.user;
}

async function verifyCurrentAssignment(
  userClient: any,
  serviceClient: any,
  userId: string,
  vdcId: string,
  studyId: string,
  authorizationId: string,
  assignmentId: string,
) {
  const { data: canCollect, error: permissionError } = await userClient.rpc(
    "has_vdc_permission",
    { p_permission_code: "collect_research", p_vdc_id: vdcId },
  );
  if (permissionError || canCollect !== true) {
    throw new Error("ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED");
  }

  const { data: assignment, error: assignmentError } = await serviceClient
    .from("research_enumerator_assignments")
    .select("id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,assignment_start,assignment_end,status")
    .eq("id", assignmentId)
    .eq("vdc_id", vdcId)
    .eq("study_id", studyId)
    .eq("fieldwork_authorization_id", authorizationId)
    .eq("enumerator_user_id", userId)
    .eq("status", "active")
    .maybeSingle();
  if (assignmentError || !assignment) throw new Error("ACTIVE_ASSIGNMENT_REQUIRED");

  const { data: authorization, error: authorizationError } = await serviceClient
    .from("research_fieldwork_authorizations")
    .select("id,vdc_id,study_id,fieldwork_start,fieldwork_end,status,instrument_id,instrument_version,instrument_digest")
    .eq("id", authorizationId)
    .eq("vdc_id", vdcId)
    .eq("study_id", studyId)
    .eq("status", "authorized")
    .maybeSingle();
  if (authorizationError || !authorization) throw new Error("ACTIVE_FIELDWORK_AUTHORIZATION_REQUIRED");

  const { data: study, error: studyError } = await serviceClient
    .from("research_studies")
    .select("id,status")
    .eq("id", studyId)
    .eq("vdc_id", vdcId)
    .in("status", ["approved", "active"])
    .maybeSingle();
  if (studyError || !study) throw new Error("APPROVED_RESEARCH_STUDY_REQUIRED");

  const { data: instrument, error: instrumentError } = await serviceClient
    .from("research_instruments")
    .select("id,status,approved_by,created_by,content_digest,instrument_version")
    .eq("id", authorization.instrument_id)
    .eq("vdc_id", vdcId)
    .eq("study_id", studyId)
    .eq("instrument_version", authorization.instrument_version)
    .eq("content_digest", authorization.instrument_digest)
    .eq("status", "approved")
    .maybeSingle();
  if (instrumentError || !instrument || !instrument.approved_by
    || instrument.approved_by === instrument.created_by) {
    throw new Error("EXACT_APPROVED_INSTRUMENT_REQUIRED");
  }

  const today = new Date().toISOString().slice(0, 10);
  if (assignment.assignment_start > today || assignment.assignment_end < today
    || authorization.fieldwork_start > today || authorization.fieldwork_end < today) {
    throw new Error("FIELDWORK_DATE_WINDOW_CLOSED");
  }

  const { data: account, error: accountError } = await serviceClient
    .from("user_accounts")
    .select("id,member_id,account_status")
    .eq("id", userId)
    .eq("account_status", "active")
    .maybeSingle();
  if (accountError || !account?.member_id) throw new Error("ACTIVE_VDC_MEMBERSHIP_REQUIRED");

  const { data: member, error: memberError } = await serviceClient
    .from("members")
    .select("id,user_id,vdc_id,status")
    .eq("id", account.member_id)
    .eq("user_id", userId)
    .eq("vdc_id", vdcId)
    .eq("status", "approved")
    .maybeSingle();
  if (memberError || !member) throw new Error("ACTIVE_VDC_MEMBERSHIP_REQUIRED");
}


async function sha256Hex(cryptoImpl: Crypto, value: Uint8Array): Promise<string> {
  const ownedBytes = new Uint8Array(value);
  return bytesToHex(new Uint8Array(await cryptoImpl.subtle.digest(
    "SHA-256", ownedBytes.buffer as ArrayBuffer,
  )));
}

async function requireCollectionPermission(userClient: any, vdcId: string) {
  const { data, error } = await userClient.rpc(
    "has_vdc_permission",
    { p_permission_code: "collect_research", p_vdc_id: vdcId },
  );
  if (error || data !== true) throw new Error("ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED");
}

async function issueSyncChallenge(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(req, dependencies.createClientImpl, dependencies.envReader);
  const cryptoImpl = dependencies.cryptoImpl;
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);
  const vdcId = requiredString(body.vdc_id, 80);
  const deviceId = requiredString(body.device_id, 80);
  const interviewId = requiredString(body.interview_id, 80);
  const batchId = requiredString(body.batch_id, 80);
  const expectedRevision = body.expected_revision;
  if (!Number.isSafeInteger(expectedRevision) || expectedRevision < 1
    || !Array.isArray(body.answers) || body.answers.length < 1 || body.answers.length > 100) {
    throw new TypeError("SYNC_BATCH_INPUT_INVALID");
  }
  await requireCollectionPermission(userClient, vdcId);
  const payloadBytes = new TextEncoder().encode(canonicalizeResearchEnvelope(body.answers));
  const payloadDigestHex = await sha256Hex(cryptoImpl, payloadBytes);
  const nonce = cryptoImpl.getRandomValues(new Uint8Array(32));
  const expiresAt = new Date(Date.now() + 2 * 60 * 1000).toISOString();
  const { data: issued, error: issueError } = await serviceClient.rpc("research_issue_device_sync_challenge", {
    p_actor_user_id: user.id, p_vdc_id: vdcId, p_device_id: deviceId,
    p_interview_id: interviewId, p_expected_revision: expectedRevision,
    p_batch_id: batchId, p_payload_sha256: "\\x" + payloadDigestHex,
    p_nonce: "\\x" + bytesToHex(nonce), p_expires_at: expiresAt,
  });
  if (issueError || !issued?.[0]) {
    const message = issueError?.message ?? "SYNC_CHALLENGE_ISSUE_FAILED";
    throw new Error(message.includes("SYNC_BATCH_ALREADY_ACCEPTED") ? "SYNC_BATCH_ALREADY_ACCEPTED"
      : message.includes("INTERVIEW_REVISION") ? "INTERVIEW_REVISION_OR_SCOPE_CONFLICT"
      : message.includes("ACTIVE_APPROVED_DEVICE") ? "ACTIVE_APPROVED_DEVICE_REQUIRED"
      : message.includes("ACTIVE_FIELDWORK") ? "ACTIVE_FIELDWORK_CONSENT_AND_INSTRUMENT_REQUIRED"
      : message.includes("RATE_LIMITED") ? "DEVICE_SYNC_RATE_LIMITED" : "SYNC_CHALLENGE_ISSUE_FAILED");
  }
  const challengeId = issued[0].challenge_id;
  const { data: challenge, error: challengeError } = await serviceClient
    .from("research_device_sync_challenges")
    .select("id,vdc_id,user_id,device_registration_id,assignment_id,study_id,interview_id,expected_revision,batch_id,key_version,payload_sha256,created_at,expires_at")
    .eq("id", challengeId).eq("user_id", user.id).maybeSingle();
  const { data: device, error: deviceError } = await serviceClient
    .from("research_device_registrations")
    .select("id,key_version,proof_signing_public_key_jwk,proof_signing_fingerprint")
    .eq("id", deviceId).eq("vdc_id", vdcId).eq("user_id", user.id).eq("status", "active").maybeSingle();
  if (challengeError || !challenge || deviceError || !device
    || !Number.isSafeInteger(challenge.key_version) || challenge.key_version < 1
    || device.key_version !== challenge.key_version) throw new Error("SYNC_CHALLENGE_UNAVAILABLE");
  const signedEnvelope = {
    protocol: "torro-bah-research-device-sync-v1", purpose: "response_batch_sync",
    key_version: challenge.key_version,
    challenge_id: challenge.id, nonce: encodeResearchSignatureBase64Url(nonce),
    user_id: challenge.user_id, vdc_id: challenge.vdc_id, study_id: challenge.study_id,
    assignment_id: challenge.assignment_id, device_registration_id: challenge.device_registration_id,
    interview_id: challenge.interview_id, expected_revision: challenge.expected_revision,
    batch_id: challenge.batch_id, payload_sha256: payloadDigestHex,
    issued_at: challenge.created_at, expires_at: challenge.expires_at,
  };
  return response(201, { challenge_id: challenge.id, signed_envelope: signedEnvelope, status: "challenge_issued" });
}

async function acceptSyncBatch(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(req, dependencies.createClientImpl, dependencies.envReader);
  const cryptoImpl = dependencies.cryptoImpl;
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);
  const challengeId = requiredString(body.challenge_id, 80);
  const nonceBase64Url = requiredString(body.nonce, 100);
  const signatureBase64Url = requiredString(body.signature, 200);
  if (!Array.isArray(body.answers) || body.answers.length < 1 || body.answers.length > 100) {
    throw new TypeError("SYNC_BATCH_INPUT_INVALID");
  }
  const { data: challenge, error: challengeError } = await serviceClient
    .from("research_device_sync_challenges")
    .select("id,vdc_id,user_id,device_registration_id,assignment_id,study_id,interview_id,expected_revision,batch_id,key_version,nonce_sha256,payload_sha256,created_at,expires_at,consumed_at")
    .eq("id", challengeId).eq("user_id", user.id).maybeSingle();
  if (challengeError || !challenge
    || new Date(challenge.expires_at).getTime() - new Date(challenge.created_at).getTime() > 2 * 60 * 1000) {
    throw new Error("SYNC_CHALLENGE_INVALID");
  }
  if (challenge.consumed_at) {
    const { data: priorBatch, error: priorBatchError } = await serviceClient
      .from("research_device_sync_batches")
      .select("payload_sha256")
      .eq("device_registration_id", challenge.device_registration_id)
      .eq("batch_id", challenge.batch_id)
      .maybeSingle();
    const storedDigest = String(challenge.payload_sha256).replace(/^\\x/, "");
    const priorDigest = priorBatch?.payload_sha256
      ? String(priorBatch.payload_sha256).replace(/^\\x/, "") : "";
    if (priorBatchError || !priorBatch || priorDigest !== storedDigest) {
      throw new Error("SYNC_CHALLENGE_INVALID");
    }
  } else if (new Date(challenge.expires_at).getTime() <= Date.now()) {
    throw new Error("SYNC_CHALLENGE_INVALID");
  }
  await requireCollectionPermission(userClient, challenge.vdc_id);
  const { data: device, error: deviceError } = await serviceClient
    .from("research_device_registrations")
    .select("id,status,key_version,proof_signing_public_key_jwk,proof_signing_fingerprint")
    .eq("id", challenge.device_registration_id).eq("vdc_id", challenge.vdc_id)
    .eq("user_id", user.id).eq("status", "active").maybeSingle();
  if (deviceError || !device || device.key_version !== challenge.key_version) {
    throw new Error("ACTIVE_APPROVED_DEVICE_REQUIRED");
  }

  const nonce = decodeResearchBase64Url(nonceBase64Url);
  if (nonce.length !== 32) throw new Error("SYNC_NONCE_INVALID");
  const nonceDigestHex = await sha256Hex(cryptoImpl, nonce);
  const storedNonceHex = String(challenge.nonce_sha256).replace(/^\\x/, "");
  if (nonceDigestHex !== storedNonceHex) throw new Error("SYNC_NONCE_MISMATCH");
  const payloadBytes = new TextEncoder().encode(canonicalizeResearchEnvelope(body.answers));
  const payloadDigestHex = await sha256Hex(cryptoImpl, payloadBytes);
  const storedPayloadHex = String(challenge.payload_sha256).replace(/^\\x/, "");
  if (payloadDigestHex !== storedPayloadHex) throw new Error("SYNC_PAYLOAD_DIGEST_MISMATCH");

  const signedEnvelope = {
    protocol: "torro-bah-research-device-sync-v1", purpose: "response_batch_sync",
    key_version: challenge.key_version,
    challenge_id: challenge.id, nonce: nonceBase64Url, user_id: challenge.user_id,
    vdc_id: challenge.vdc_id, study_id: challenge.study_id, assignment_id: challenge.assignment_id,
    device_registration_id: challenge.device_registration_id, interview_id: challenge.interview_id,
    expected_revision: challenge.expected_revision, batch_id: challenge.batch_id,
    payload_sha256: payloadDigestHex, issued_at: challenge.created_at, expires_at: challenge.expires_at,
  };
  await verifyResearchP256Proof({
    cryptoImpl, publicJwk: device.proof_signing_public_key_jwk,
    expectedFingerprint: device.proof_signing_fingerprint,
    signatureBase64Url, signedEnvelope,
  });
  await requireCollectionPermission(userClient, challenge.vdc_id);
  const { data: receipt, error: acceptError } = await serviceClient.rpc("research_accept_device_sync_batch", {
    p_actor_user_id: user.id, p_challenge_id: challenge.id,
    p_nonce_sha256: "\\x" + nonceDigestHex, p_payload_sha256: "\\x" + payloadDigestHex,
    p_answers: body.answers,
  });
  if (acceptError || !receipt) {
    const message = acceptError?.message ?? "SYNC_BATCH_ACCEPTANCE_FAILED";
    throw new Error(message.includes("REVISION") ? "SYNC_REVISION_CONFLICT"
      : message.includes("CONSENT") ? "ACTIVE_AGREED_PARTICIPANT_CONSENT_REQUIRED"
      : message.includes("DEVICE") ? "ACTIVE_APPROVED_DEVICE_REQUIRED"
      : message.includes("PAYLOAD") || message.includes("CHALLENGE") ? "SYNC_CHALLENGE_INVALID"
      : message.includes("RESPONSE") || message.includes("QUESTION") ? "SYNC_RESPONSE_VALIDATION_FAILED"
      : "SYNC_BATCH_ACCEPTANCE_FAILED");
  }
  return response(200, { ...receipt, status: "accepted" });
}


async function verifyAcceptedSyncReceipt(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(req, dependencies.createClientImpl, dependencies.envReader);
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);
  const deviceId = requiredString(body.device_id, 80);
  const batchId = requiredString(body.batch_id, 80);
  const { data: batch, error } = await serviceClient
    .from("research_device_sync_batches")
    .select("device_registration_id,user_id,batch_id,payload_sha256,receipt_data")
    .eq("device_registration_id", deviceId)
    .eq("user_id", user.id)
    .eq("batch_id", batchId)
    .maybeSingle();
  if (error || !batch || !batch.receipt_data) {
    throw new Error("SYNC_RECEIPT_NOT_FOUND");
  }
  const receipt = batch.receipt_data;
  const persistedDigest = typeof batch.payload_sha256 === "string"
    ? batch.payload_sha256.replace(/^\\x/i, "").toLowerCase()
    : "";
  if (receipt.status !== "accepted" || receipt.batch_id !== batchId
    || receipt.device_id !== deviceId
    || !/^[0-9a-f]{64}$/.test(persistedDigest)
    || receipt.payload_sha256 !== persistedDigest) {
    throw new Error("SYNC_RECEIPT_SERVER_RECORD_INVALID");
  }
  return response(200, { status: "verified", receipt });
}


async function verifyRetiredDeviceKey(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(req, dependencies.createClientImpl, dependencies.envReader);
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);
  const deviceId = requiredString(body.device_id, 80);
  const oldVersion = body.old_key_version;
  const successorVersion = body.successor_key_version;
  if (!Number.isSafeInteger(oldVersion) || oldVersion < 1
    || !Number.isSafeInteger(successorVersion) || successorVersion <= oldVersion) {
    throw new TypeError("DEVICE_KEY_RETIREMENT_INPUT_INVALID");
  }

  const { data: device, error: deviceError } = await serviceClient
    .from("research_device_registrations")
    .select("id,user_id,status,key_version")
    .eq("id", deviceId)
    .eq("user_id", user.id)
    .maybeSingle();
  if (deviceError || !device || device.status !== "active"
    || device.key_version !== successorVersion) {
    throw new Error("DEVICE_KEY_RETIREMENT_SERVER_STATE_INVALID");
  }

  const { data: oldKey, error: oldKeyError } = await serviceClient
    .from("research_device_key_versions")
    .select("device_registration_id,user_id,key_version,status")
    .eq("device_registration_id", deviceId)
    .eq("user_id", user.id)
    .eq("key_version", oldVersion)
    .maybeSingle();
  const { data: successorKey, error: successorError } = await serviceClient
    .from("research_device_key_versions")
    .select("device_registration_id,user_id,key_version,status")
    .eq("device_registration_id", deviceId)
    .eq("user_id", user.id)
    .eq("key_version", successorVersion)
    .maybeSingle();
  if (oldKeyError || successorError || oldKey?.status !== "retired"
    || successorKey?.status !== "active") {
    throw new Error("DEVICE_KEY_RETIREMENT_SERVER_STATE_INVALID");
  }
  return response(200, {
    status: "retired",
    device_id: deviceId,
    retired_key_version: oldVersion,
    active_key_version: successorVersion,
  });
}
async function startEnrolment(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(
    req, dependencies.createClientImpl, dependencies.envReader,
  );
  const cryptoImpl = dependencies.cryptoImpl;
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);

  const vdcId = requiredString(body.vdc_id, 80);
  const studyId = requiredString(body.study_id, 80);
  const authorizationId = requiredString(body.fieldwork_authorization_id, 80);
  const assignmentId = requiredString(body.assignment_id, 80);
  const deviceLabel = requiredString(body.device_label, 100);
  const platform = requiredString(body.platform, 20);
  if (!["pwa", "android", "ios", "desktop", "other"].includes(platform)) {
    throw new TypeError("DEVICE_PLATFORM_INVALID");
  }

  const signingJwk = validateP256PublicJwk(body.signing_public_jwk);
  const agreementJwk = validateP256PublicJwk(body.agreement_public_jwk);
  const [signingFingerprint, agreementFingerprint] = await Promise.all([
    researchPublicKeyFingerprint(cryptoImpl, signingJwk),
    researchPublicKeyFingerprint(cryptoImpl, agreementJwk),
  ]);
  await verifyCurrentAssignment(
    userClient, serviceClient, user.id, vdcId, studyId, authorizationId, assignmentId,
  );

  const nonce = cryptoImpl.getRandomValues(new Uint8Array(32));
  const nonceBase64Url = encodeResearchSignatureBase64Url(nonce);
  const expiresAt = new Date(Date.now() + 5 * 60 * 1000).toISOString();
  const { data: created, error: createError } = await serviceClient.rpc(
    "research_start_device_enrolment",
    {
      p_actor_user_id: user.id,
      p_vdc_id: vdcId,
      p_study_id: studyId,
      p_authorization_id: authorizationId,
      p_assignment_id: assignmentId,
      p_device_label: deviceLabel,
      p_platform: platform,
      p_agreement_public_jwk: agreementJwk,
      p_agreement_fingerprint: agreementFingerprint,
      p_signing_public_jwk: signingJwk,
      p_signing_fingerprint: signingFingerprint,
      p_nonce: `\\x${bytesToHex(nonce)}`,
      p_expires_at: expiresAt,
    },
  );
  if (createError || !created?.[0]) throw new Error("DEVICE_ENROLMENT_START_FAILED");

  const deviceId = created[0].device_id;
  const challengeId = created[0].challenge_id;
  const { data: challenge, error: challengeError } = await serviceClient
    .from("research_device_enrolment_challenges")
    .select("created_at,expires_at")
    .eq("id", challengeId)
    .eq("user_id", user.id)
    .maybeSingle();
  if (challengeError || !challenge) throw new Error("DEVICE_ENROLMENT_CHALLENGE_UNAVAILABLE");

  const signedEnvelope = {
    protocol: "torro-bah-research-device-proof-v1",
    purpose: "device_enrolment",
    challenge_id: challengeId,
    nonce: nonceBase64Url,
    user_id: user.id,
    vdc_id: vdcId,
    study_id: studyId,
    assignment_id: assignmentId,
    device_registration_id: deviceId,
    signing_fingerprint: signingFingerprint,
    agreement_fingerprint: agreementFingerprint,
    issued_at: challenge.created_at,
    expires_at: challenge.expires_at,
  };
  return response(201, {
    device_id: deviceId,
    challenge_id: challengeId,
    signed_envelope: signedEnvelope,
    status: "pending_proof",
  });
}

async function completeEnrolment(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(
    req, dependencies.createClientImpl, dependencies.envReader,
  );
  const cryptoImpl = dependencies.cryptoImpl;
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);
  const challengeId = requiredString(body.challenge_id, 80);
  const nonceBase64Url = requiredString(body.nonce, 100);
  const signatureBase64Url = requiredString(body.signature, 200);

  const { data: challenge, error: challengeError } = await serviceClient
    .from("research_device_enrolment_challenges")
    .select("id,vdc_id,user_id,study_id,assignment_id,device_registration_id,signing_fingerprint,agreement_fingerprint,nonce_sha256,created_at,expires_at,consumed_at")
    .eq("id", challengeId)
    .eq("user_id", user.id)
    .maybeSingle();
  if (challengeError || !challenge
    || (!challenge.consumed_at && new Date(challenge.expires_at).getTime() <= Date.now())
    || new Date(challenge.expires_at).getTime() - new Date(challenge.created_at).getTime() > 5 * 60 * 1000) {
    throw new Error("DEVICE_ENROLMENT_CHALLENGE_INVALID");
  }
  const { data: device, error: deviceError } = await serviceClient
    .from("research_device_registrations")
    .select("id,status,proof_verified_at,fieldwork_authorization_id,proof_signing_public_key_jwk,proof_signing_fingerprint,public_key_fingerprint")
    .eq("id", challenge.device_registration_id)
    .eq("vdc_id", challenge.vdc_id)
    .eq("user_id", user.id)
    .maybeSingle();
  if (deviceError || !device
    || device.proof_signing_fingerprint !== challenge.signing_fingerprint
    || device.public_key_fingerprint !== challenge.agreement_fingerprint
    || (challenge.consumed_at
      ? !["pending_approval", "active"].includes(device.status) || !device.proof_verified_at
      : device.status !== "pending_proof" || device.proof_verified_at)) {
    throw new Error("DEVICE_ENROLMENT_KEY_BINDING_INVALID");
  }
  await verifyCurrentAssignment(
    userClient, serviceClient, user.id, challenge.vdc_id, challenge.study_id,
    device.fieldwork_authorization_id, challenge.assignment_id,
  );

  const nonce = decodeResearchBase64Url(nonceBase64Url);
  if (nonce.length !== 32) throw new Error("DEVICE_ENROLMENT_NONCE_INVALID");
  const nonceDigest = new Uint8Array(await cryptoImpl.subtle.digest("SHA-256", nonce));
  const storedNonceHex = String(challenge.nonce_sha256).replace(/^\\x/, "");
  if (bytesToHex(nonceDigest) !== storedNonceHex) {
    throw new Error("DEVICE_ENROLMENT_NONCE_MISMATCH");
  }

  const signedEnvelope = {
    protocol: "torro-bah-research-device-proof-v1",
    purpose: "device_enrolment",
    challenge_id: challenge.id,
    nonce: nonceBase64Url,
    user_id: challenge.user_id,
    vdc_id: challenge.vdc_id,
    study_id: challenge.study_id,
    assignment_id: challenge.assignment_id,
    device_registration_id: challenge.device_registration_id,
    signing_fingerprint: challenge.signing_fingerprint,
    agreement_fingerprint: challenge.agreement_fingerprint,
    issued_at: challenge.created_at,
    expires_at: challenge.expires_at,
  };
  const verified = await verifyResearchP256Proof({
    cryptoImpl,
    publicJwk: device.proof_signing_public_key_jwk,
    expectedFingerprint: challenge.signing_fingerprint,
    signatureBase64Url,
    signedEnvelope,
  });

  const proofReferenceBytes = new Uint8Array(await cryptoImpl.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(canonicalizeResearchEnvelope({
      signed_envelope: signedEnvelope,
      signature: signatureBase64Url,
    })),
  ));
  const proofReference = bytesToHex(proofReferenceBytes);
  if (challenge.consumed_at) {
    return response(200, {
      device_id: device.id,
      status: device.status,
      message: "The device proof was already verified. Its current approval state is unchanged.",
    });
  }
  const { data: completed, error: completionError } = await serviceClient.rpc(
    "research_complete_device_enrolment_proof",
    {
      p_challenge_id: challenge.id,
      p_actor_user_id: user.id,
      p_nonce_sha256: `\\x${storedNonceHex}`,
      p_signing_fingerprint: verified.publicKeyFingerprint,
      p_agreement_fingerprint: challenge.agreement_fingerprint,
      p_verification_reference: proofReference,
    },
  );
  if (completionError || !completed) throw new Error("DEVICE_ENROLMENT_PROOF_COMPLETION_FAILED");
  return response(200, {
    device_id: completed,
    status: "pending_approval",
    message: "Device proof verified. Independent VDC approval is still required.",
  });
}

async function startKeyRotation(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(
    req, dependencies.createClientImpl, dependencies.envReader,
  );
  const cryptoImpl = dependencies.cryptoImpl;
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);
  const deviceId = requiredString(body.device_id, 80);
  const expectedVersion = Number(body.expected_active_key_version);
  if (!Number.isSafeInteger(expectedVersion) || expectedVersion < 1) {
    throw new TypeError("DEVICE_KEY_ROTATION_VERSION_INVALID");
  }

  const { data: device, error: deviceError } = await serviceClient
    .from("research_device_registrations")
    .select("id,vdc_id,user_id,status,key_version")
    .eq("id", deviceId)
    .eq("user_id", user.id)
    .maybeSingle();
  if (deviceError || !device || device.status !== "active"
    || device.key_version !== expectedVersion) {
    throw new Error("ACTIVE_DEVICE_KEY_VERSION_REQUIRED");
  }

  const signingJwk = validateP256PublicJwk(body.signing_public_jwk);
  const agreementJwk = validateP256PublicJwk(body.agreement_public_jwk);
  const [signingFingerprint, agreementFingerprint] = await Promise.all([
    researchPublicKeyFingerprint(cryptoImpl, signingJwk),
    researchPublicKeyFingerprint(cryptoImpl, agreementJwk),
  ]);
  const nonce = cryptoImpl.getRandomValues(new Uint8Array(32));
  const nonceBase64Url = encodeResearchSignatureBase64Url(nonce);
  const expiresAt = new Date(Date.now() + 5 * 60 * 1000).toISOString();
  const { data: created, error: createError } = await serviceClient.rpc(
    "research_stage_device_key_rotation",
    {
      p_actor_user_id: user.id,
      p_device_id: device.id,
      p_expected_active_key_version: expectedVersion,
      p_agreement_public_jwk: agreementJwk,
      p_agreement_fingerprint: agreementFingerprint,
      p_signing_public_jwk: signingJwk,
      p_signing_fingerprint: signingFingerprint,
      p_nonce: `\\x${bytesToHex(nonce)}`,
      p_expires_at: expiresAt,
    },
  );
  if (createError || !created?.[0]) throw new Error("DEVICE_KEY_ROTATION_START_FAILED");
  const row = created[0];
  const { data: challenge, error: challengeError } = await serviceClient
    .from("research_device_key_rotation_challenges")
    .select("created_at,expires_at")
    .eq("id", row.challenge_id)
    .eq("user_id", user.id)
    .maybeSingle();
  if (challengeError || !challenge) throw new Error("DEVICE_KEY_ROTATION_CHALLENGE_UNAVAILABLE");

  const signedEnvelope = {
    protocol: "torro-bah-research-device-key-rotation-v1",
    purpose: "device_key_rotation",
    challenge_id: row.challenge_id,
    nonce: nonceBase64Url,
    user_id: user.id,
    vdc_id: device.vdc_id,
    device_registration_id: device.id,
    previous_key_version: expectedVersion,
    key_version: row.key_version,
    signing_fingerprint: signingFingerprint,
    agreement_fingerprint: agreementFingerprint,
    issued_at: challenge.created_at,
    expires_at: challenge.expires_at,
  };
  return response(201, {
    device_id: device.id,
    key_version_id: row.key_version_id,
    challenge_id: row.challenge_id,
    key_version: row.key_version,
    signed_envelope: signedEnvelope,
    status: "pending_proof",
  });
}

async function completeKeyRotationProof(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(
    req, dependencies.createClientImpl, dependencies.envReader,
  );
  const cryptoImpl = dependencies.cryptoImpl;
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);
  const challengeId = requiredString(body.challenge_id, 80);
  const nonceBase64Url = requiredString(body.nonce, 100);
  const signatureBase64Url = requiredString(body.signature, 200);

  const { data: challenge, error: challengeError } = await serviceClient
    .from("research_device_key_rotation_challenges")
    .select("id,vdc_id,user_id,device_registration_id,key_version_id,expected_active_key_version,agreement_fingerprint,signing_fingerprint,nonce_sha256,created_at,expires_at,consumed_at")
    .eq("id", challengeId)
    .eq("user_id", user.id)
    .maybeSingle();
  if (challengeError || !challenge
    || (!challenge.consumed_at && new Date(challenge.expires_at).getTime() <= Date.now())
    || new Date(challenge.expires_at).getTime() - new Date(challenge.created_at).getTime() > 5 * 60 * 1000) {
    throw new Error("DEVICE_KEY_ROTATION_CHALLENGE_INVALID");
  }
  const { data: keyVersion, error: keyError } = await serviceClient
    .from("research_device_key_versions")
    .select("id,key_version,status,agreement_public_key_jwk,agreement_fingerprint,signing_public_key_jwk,signing_fingerprint,proof_verified_at")
    .eq("id", challenge.key_version_id)
    .eq("device_registration_id", challenge.device_registration_id)
    .maybeSingle();
  const { data: device, error: deviceError } = await serviceClient
    .from("research_device_registrations")
    .select("id,status,key_version")
    .eq("id", challenge.device_registration_id)
    .eq("vdc_id", challenge.vdc_id)
    .eq("user_id", user.id)
    .maybeSingle();
  if (keyError || !keyVersion || deviceError || !device
    || device.status !== "active"
    || device.key_version !== challenge.expected_active_key_version
    || keyVersion.key_version <= device.key_version
    || keyVersion.agreement_fingerprint !== challenge.agreement_fingerprint
    || keyVersion.signing_fingerprint !== challenge.signing_fingerprint
    || (challenge.consumed_at
      ? !["pending_approval", "approved"].includes(keyVersion.status) || !keyVersion.proof_verified_at
      : keyVersion.status !== "pending_proof" || keyVersion.proof_verified_at)) {
    throw new Error("DEVICE_KEY_ROTATION_KEY_BINDING_INVALID");
  }

  const nonce = decodeResearchBase64Url(nonceBase64Url);
  if (nonce.length !== 32) throw new Error("DEVICE_KEY_ROTATION_NONCE_INVALID");
  const nonceDigest = new Uint8Array(await cryptoImpl.subtle.digest("SHA-256", nonce));
  const storedNonceHex = String(challenge.nonce_sha256).replace(/^\\x/, "");
  if (bytesToHex(nonceDigest) !== storedNonceHex) {
    throw new Error("DEVICE_KEY_ROTATION_NONCE_MISMATCH");
  }
  const signedEnvelope = {
    protocol: "torro-bah-research-device-key-rotation-v1",
    purpose: "device_key_rotation",
    challenge_id: challenge.id,
    nonce: nonceBase64Url,
    user_id: challenge.user_id,
    vdc_id: challenge.vdc_id,
    device_registration_id: challenge.device_registration_id,
    previous_key_version: challenge.expected_active_key_version,
    key_version: keyVersion.key_version,
    signing_fingerprint: challenge.signing_fingerprint,
    agreement_fingerprint: challenge.agreement_fingerprint,
    issued_at: challenge.created_at,
    expires_at: challenge.expires_at,
  };
  const verified = await verifyResearchP256Proof({
    cryptoImpl,
    publicJwk: keyVersion.signing_public_key_jwk,
    expectedFingerprint: challenge.signing_fingerprint,
    signatureBase64Url,
    signedEnvelope,
  });
  const proofReferenceBytes = new Uint8Array(await cryptoImpl.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(canonicalizeResearchEnvelope({
      signed_envelope: signedEnvelope,
      signature: signatureBase64Url,
    })),
  ));
  const proofReference = bytesToHex(proofReferenceBytes);
  if (challenge.consumed_at) {
    return response(200, {
      device_id: device.id,
      key_version: keyVersion.key_version,
      status: keyVersion.status,
      message: "The successor key proof was already verified; its approval state is unchanged.",
    });
  }
  const { data: completed, error: completionError } = await serviceClient.rpc(
    "research_complete_device_key_rotation_proof",
    {
      p_actor_user_id: user.id,
      p_challenge_id: challenge.id,
      p_nonce_sha256: `\\x${storedNonceHex}`,
      p_agreement_fingerprint: challenge.agreement_fingerprint,
      p_signing_fingerprint: verified.publicKeyFingerprint,
      p_verification_reference: proofReference,
    },
  );
  if (completionError || !completed) throw new Error("DEVICE_KEY_ROTATION_PROOF_COMPLETION_FAILED");
  return response(200, {
    key_version_id: completed,
    key_version: keyVersion.key_version,
    status: "pending_approval",
    message: "Successor key proof verified. Independent VDC approval is required; the current key remains active.",
  });
}


async function activateKeyRotation(req: Request, dependencies: any) {
  const { userClient, serviceClient } = getClients(
    req, dependencies.createClientImpl, dependencies.envReader,
  );
  const cryptoImpl = dependencies.cryptoImpl;
  const user = await authenticatedUser(userClient);
  const body = await readJson(req);
  const deviceId = requiredString(body.device_id, 80);
  const challengeId = requiredString(body.challenge_id, 80);
  const signature = requiredString(body.signature, 200);
  const manifest = body.manifest;
  if (!manifest || typeof manifest !== "object" || Array.isArray(manifest)) {
    throw new TypeError("DEVICE_KEY_ROTATION_MANIFEST_INVALID");
  }
  const requiredManifestStrings = [
    "protocol", "purpose", "migration_id", "user_id", "vdc_id",
    "device_registration_id", "challenge_id", "source_ciphertext_sha256",
    "target_ciphertext_sha256",
  ];
  for (const field of requiredManifestStrings) requiredString(manifest[field], 160);
  if (manifest.protocol !== "torro-bah-research-device-key-migration-v1"
    || manifest.purpose !== "offline_queue_key_migration"
    || manifest.user_id !== user.id
    || manifest.device_registration_id !== deviceId
    || manifest.challenge_id !== challengeId
    || !Number.isSafeInteger(manifest.previous_key_version) || manifest.previous_key_version < 1
    || !Number.isSafeInteger(manifest.successor_key_version)
    || manifest.successor_key_version <= manifest.previous_key_version
    || !Number.isSafeInteger(manifest.migrated_item_count) || manifest.migrated_item_count < 0
    || !/^[0-9a-f]{64}$/.test(manifest.source_ciphertext_sha256)
    || !/^[0-9a-f]{64}$/.test(manifest.target_ciphertext_sha256)) {
    throw new TypeError("DEVICE_KEY_ROTATION_MANIFEST_INVALID");
  }
  const { manifest_digest: suppliedDigest, ...manifestPayload } = manifest;
  if (typeof suppliedDigest !== "string" || !/^[0-9a-f]{64}$/.test(suppliedDigest)) {
    throw new TypeError("DEVICE_KEY_ROTATION_MANIFEST_DIGEST_INVALID");
  }
  const computedDigest = await sha256Hex(
    cryptoImpl,
    new TextEncoder().encode(canonicalizeResearchEnvelope(manifestPayload)),
  );
  if (computedDigest !== suppliedDigest) throw new Error("DEVICE_KEY_ROTATION_MANIFEST_DIGEST_MISMATCH");

  const { data: device, error: deviceError } = await serviceClient
    .from("research_device_registrations")
    .select("id,vdc_id,user_id,status,key_version")
    .eq("id", deviceId).eq("user_id", user.id).maybeSingle();
  if (deviceError || !device || device.status !== "active"
    || ![manifest.previous_key_version, manifest.successor_key_version].includes(device.key_version)
    || device.vdc_id !== manifest.vdc_id) {
    throw new Error("ACTIVE_DEVICE_KEY_VERSION_REQUIRED");
  }
  const { data: challenge, error: challengeError } = await serviceClient
    .from("research_device_key_rotation_challenges")
    .select("id,vdc_id,user_id,device_registration_id,key_version_id,expected_active_key_version,consumed_at")
    .eq("id", challengeId).eq("user_id", user.id).maybeSingle();
  if (challengeError || !challenge || !challenge.consumed_at
    || challenge.vdc_id !== device.vdc_id
    || challenge.device_registration_id !== device.id
    || challenge.expected_active_key_version !== manifest.previous_key_version) {
    throw new Error("DEVICE_KEY_ROTATION_CHALLENGE_INVALID");
  }
  const { data: successor, error: successorError } = await serviceClient
    .from("research_device_key_versions")
    .select("id,key_version,status,signing_public_key_jwk,signing_fingerprint,proof_verified_at,approved_by")
    .eq("id", challenge.key_version_id)
    .eq("device_registration_id", device.id).maybeSingle();
  if (successorError || !successor
    || successor.key_version !== manifest.successor_key_version
    || !["approved", "active"].includes(successor.status)
    || !successor.proof_verified_at || !successor.approved_by
    || successor.approved_by === user.id
    || (successor.status === "approved" && device.key_version !== manifest.previous_key_version)
    || (successor.status === "active" && device.key_version !== manifest.successor_key_version)) {
    throw new Error("INDEPENDENTLY_APPROVED_SUCCESSOR_KEY_REQUIRED");
  }

  const signedEnvelope = {
    protocol: "torro-bah-research-device-key-activation-v1",
    purpose: "activate_migrated_device_key",
    user_id: user.id,
    vdc_id: device.vdc_id,
    device_registration_id: device.id,
    challenge_id: challenge.id,
    previous_key_version: manifest.previous_key_version,
    successor_key_version: manifest.successor_key_version,
    migration_id: manifest.migration_id,
    manifest_digest: suppliedDigest,
    migrated_item_count: manifest.migrated_item_count,
    source_ciphertext_sha256: manifest.source_ciphertext_sha256,
    target_ciphertext_sha256: manifest.target_ciphertext_sha256,
  };
  await verifyResearchP256Proof({
    cryptoImpl,
    publicJwk: successor.signing_public_key_jwk,
    expectedFingerprint: successor.signing_fingerprint,
    signatureBase64Url: signature,
    signedEnvelope,
  });
  const signatureReference = await sha256Hex(
    cryptoImpl,
    new TextEncoder().encode(canonicalizeResearchEnvelope({
      signed_envelope: signedEnvelope, signature,
    })),
  );
  const { data: activated, error: activationError } = await serviceClient.rpc(
    "research_activate_device_key_rotation",
    {
      p_actor_user_id: user.id,
      p_device_id: device.id,
      p_expected_active_key_version: manifest.previous_key_version,
      p_successor_key_version: manifest.successor_key_version,
      p_manifest_digest: suppliedDigest,
      p_migrated_item_count: manifest.migrated_item_count,
      p_signature_reference: signatureReference,
    },
  );
  if (activationError || !activated?.[0]) {
    const message = activationError?.message ?? "DEVICE_KEY_ROTATION_ACTIVATION_FAILED";
    throw new Error(message.includes("INDEPENDENTLY_APPROVED") ? "INDEPENDENTLY_APPROVED_SUCCESSOR_KEY_REQUIRED"
      : message.includes("ACTIVE_DEVICE") ? "ACTIVE_DEVICE_KEY_VERSION_REQUIRED"
      : "DEVICE_KEY_ROTATION_ACTIVATION_FAILED");
  }
  return response(200, {
    device_id: device.id,
    active_key_version: activated[0].active_key_version,
    previous_key_status: activated[0].previous_key_status,
    manifest_digest: suppliedDigest,
    status: "activated",
  });
}

export function createResearchDeviceGatewayHandler(overrides: any = {}) {
  const dependencies = {
    createClientImpl: overrides.createClientImpl ?? createClient,
    envReader: overrides.envReader ?? ((name: string) => Deno.env.get(name)),
    cryptoImpl: overrides.cryptoImpl ?? crypto,
  };
  return async (req: Request) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
    if (req.method !== "POST") return response(405, { error: "METHOD_NOT_ALLOWED" });
    try {
      const path = new URL(req.url).pathname;
      if (path.endsWith("/enrolment/start")) return await startEnrolment(req, dependencies);
      if (path.endsWith("/enrolment/verify")) return await completeEnrolment(req, dependencies);
      if (path.endsWith("/key-rotation/start")) return await startKeyRotation(req, dependencies);
      if (path.endsWith("/key-rotation/verify")) return await completeKeyRotationProof(req, dependencies);
      if (path.endsWith("/key-rotation/activate")) return await activateKeyRotation(req, dependencies);
      if (path.endsWith("/key-rotation/retirement/verify")) return await verifyRetiredDeviceKey(req, dependencies);
      if (path.endsWith("/sync/challenge")) return await issueSyncChallenge(req, dependencies);
      if (path.endsWith("/sync/accept")) return await acceptSyncBatch(req, dependencies);
      if (path.endsWith("/sync/receipt/verify")) return await verifyAcceptedSyncReceipt(req, dependencies);
      return response(404, { error: "ROUTE_NOT_FOUND" });
    } catch (error) {
      const message = error instanceof Error ? error.message : "REQUEST_FAILED";
      const conflictErrors = new Set([
        "DEVICE_KEY_ALREADY_REGISTERED",
        "DEVICE_ENROLMENT_CHALLENGE_ALREADY_ACTIVE",
        "DEVICE_KEY_ROTATION_ALREADY_PENDING",
        "DEVICE_KEY_ROTATION_SYNC_CHALLENGES_PENDING",
        "DEVICE_KEY_ROTATION_ACTIVATION_CONFLICT",
        "DEVICE_KEY_RETIREMENT_SERVER_STATE_INVALID",
        "SYNC_BATCH_ID_PAYLOAD_CONFLICT",
        "SYNC_BATCH_ALREADY_ACCEPTED",
        "SYNC_RECEIPT_NOT_FOUND",
        "SYNC_RECEIPT_SERVER_RECORD_INVALID",
        "INTERVIEW_REVISION_OR_SCOPE_CONFLICT",
        "SYNC_REVISION_CONFLICT",
      ]);
      const forbiddenErrors = new Set([
        "ACTIVE_ASSIGNMENT_REQUIRED",
        "ACTIVE_FIELDWORK_AUTHORIZATION_REQUIRED",
        "APPROVED_RESEARCH_STUDY_REQUIRED",
        "EXACT_APPROVED_INSTRUMENT_REQUIRED",
        "ACTIVE_VDC_MEMBERSHIP_REQUIRED",
        "ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED",
        "ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED",
        "ACTIVE_APPROVED_DEVICE_REQUIRED",
        "ACTIVE_DEVICE_KEY_VERSION_REQUIRED",
        "INDEPENDENTLY_APPROVED_SUCCESSOR_KEY_REQUIRED",
        "DEVICE_SELF_APPROVAL_NOT_ALLOWED",
        "ACTIVE_FIELDWORK_CONSENT_AND_INSTRUMENT_REQUIRED",
        "ACTIVE_AGREED_PARTICIPANT_CONSENT_REQUIRED",
        "FIELDWORK_DATE_WINDOW_CLOSED",
      ]);
      const safeClientError = message === "AUTHENTICATION_REQUIRED"
        || message === "REQUEST_TOO_LARGE"
        || message === "DEVICE_ENROLMENT_RATE_LIMITED"
        || message === "DEVICE_SYNC_RATE_LIMITED"
        || message === "SYNC_RESPONSE_VALIDATION_FAILED"
        || conflictErrors.has(message)
        || forbiddenErrors.has(message)
        || message.includes("INVALID")
        || message.includes("MISMATCH")
        ? message : "REQUEST_FAILED";
      const status = message === "AUTHENTICATION_REQUIRED" ? 401
        : message === "REQUEST_TOO_LARGE" ? 413
        : message === "DEVICE_ENROLMENT_RATE_LIMITED" || message === "DEVICE_SYNC_RATE_LIMITED" ? 429
        : conflictErrors.has(message) ? 409
        : forbiddenErrors.has(message) ? 403
        : safeClientError !== "REQUEST_FAILED" ? 400 : 500;
      return response(status, { error: safeClientError });
    }
  };
}

if (import.meta.main) {
  Deno.serve(createResearchDeviceGatewayHandler());
}

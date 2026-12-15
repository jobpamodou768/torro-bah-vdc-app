import { createClient } from "https://esm.sh/@supabase/supabase-js@2.120.0";
import {
  decodeResearchBase64Url,
  encodeResearchSignatureBase64Url,
  researchPublicKeyFingerprint,
  validateP256PublicJwk,
  verifyResearchP256Proof,
  canonicalizeResearchEnvelope,
} from "../_shared/research-device-crypto.mjs";

const baseCorsHeaders = {
  "access-control-allow-headers": "authorization, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
  "vary": "Origin",
};
const MAX_BODY_BYTES = 128 * 1024;

function corsForRequest(req: Request, envReader: (name: string) => string | undefined) {
  const origin = req.headers.get("origin");
  if (!origin) return { allowed: true, headers: baseCorsHeaders };
  const allowedOrigin = (envReader("RESEARCH_DEVICE_ENROLMENT_ALLOWED_ORIGIN") ?? "").trim();
  if (!allowedOrigin || origin !== allowedOrigin) {
    return { allowed: false, headers: baseCorsHeaders };
  }
  return {
    allowed: true,
    headers: { ...baseCorsHeaders, "access-control-allow-origin": allowedOrigin },
  };
}

function response(
  status: number,
  payload: Record<string, unknown>,
  headers: HeadersInit = baseCorsHeaders,
) {
  return new Response(JSON.stringify(payload), { status, headers });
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
    { requested_permission: "collect_research", target_vdc_id: vdcId },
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
  if (createError) {
    // Postgres SQLSTATE 54000 is the deliberate per-user/VDC enrolment cap.
    // Translate it to the gateway's stable client-facing 429 error without
    // exposing database error details.
    if (createError.code === "54000") {
      throw new Error("DEVICE_ENROLMENT_RATE_LIMITED");
    }
    throw new Error("DEVICE_ENROLMENT_START_FAILED");
  }
  if (!created?.[0]) throw new Error("DEVICE_ENROLMENT_START_FAILED");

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
  }, dependencies.responseHeaders);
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
    }, dependencies.responseHeaders);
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
  }, dependencies.responseHeaders);
}



export function createResearchDeviceGatewayHandler(overrides: any = {}) {
  const dependencies = {
    createClientImpl: overrides.createClientImpl ?? createClient,
    envReader: overrides.envReader ?? ((name: string) => Deno.env.get(name)),
    cryptoImpl: overrides.cryptoImpl ?? crypto,
  };
  return async (req: Request) => {
    const cors = corsForRequest(req, dependencies.envReader);
    if (!cors.allowed) return response(403, { error: "ORIGIN_NOT_ALLOWED" }, cors.headers);
    const requestDependencies = { ...dependencies, responseHeaders: cors.headers };
    if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors.headers });
    if (req.method !== "POST") return response(405, { error: "METHOD_NOT_ALLOWED" }, cors.headers);
    try {
      const path = new URL(req.url).pathname;
      if (path.endsWith("/enrolment/start")) return await startEnrolment(req, requestDependencies);
      if (path.endsWith("/enrolment/verify")) return await completeEnrolment(req, requestDependencies);
      return response(404, { error: "ROUTE_NOT_FOUND" }, cors.headers);
    } catch (error) {
      const message = error instanceof Error ? error.message : "REQUEST_FAILED";
      const conflictErrors = new Set([
        "DEVICE_KEY_ALREADY_REGISTERED",
        "DEVICE_ENROLMENT_CHALLENGE_ALREADY_ACTIVE",
      ]);
      const forbiddenErrors = new Set([
        "ACTIVE_ASSIGNMENT_REQUIRED",
        "ACTIVE_FIELDWORK_AUTHORIZATION_REQUIRED",
        "APPROVED_RESEARCH_STUDY_REQUIRED",
        "EXACT_APPROVED_INSTRUMENT_REQUIRED",
        "ACTIVE_VDC_MEMBERSHIP_REQUIRED",
        "ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED",
        "FIELDWORK_DATE_WINDOW_CLOSED",
      ]);
      const safeClientError = message === "AUTHENTICATION_REQUIRED"
        || message === "REQUEST_TOO_LARGE"
        || message === "DEVICE_ENROLMENT_RATE_LIMITED"
        || conflictErrors.has(message)
        || forbiddenErrors.has(message)
        || message.includes("INVALID")
        || message.includes("MISMATCH")
        ? message : "REQUEST_FAILED";
      const status = message === "AUTHENTICATION_REQUIRED" ? 401
        : message === "REQUEST_TOO_LARGE" ? 413
        : message === "DEVICE_ENROLMENT_RATE_LIMITED" ? 429
        : conflictErrors.has(message) ? 409
        : forbiddenErrors.has(message) ? 403
        : safeClientError !== "REQUEST_FAILED" ? 400 : 500;
      return response(status, { error: safeClientError }, cors.headers);
    }
  };
}

if (import.meta.main) {
  Deno.serve(createResearchDeviceGatewayHandler());
}

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import {
  p256JwkThumbprintHex,
  verifyP256DeviceProof,
} from "../_shared/research-device-proof.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function json(status: number, body: Record<string, unknown>, origin?: string | null) {
  const headers = new Headers({ "Content-Type": "application/json", "Cache-Control": "no-store" });
  if (origin) {
    const allowed = (Deno.env.get("APP_ALLOWED_ORIGINS") ?? "").split(",").map((x) => x.trim()).filter(Boolean);
    if (allowed.includes(origin)) {
      headers.set("Access-Control-Allow-Origin", origin);
      headers.set("Vary", "Origin");
    }
  }
  return new Response(status === 204 ? null : JSON.stringify(body), { status, headers });
}

function sessionIdFromValidatedJwt(token: string): string | null {
  try {
    // auth.getUser(token) must succeed before this payload is inspected.
    // The claim is trusted only because the Auth server has validated the JWT.
    const segment = token.split(".")[1];
    if (!segment) return null;
    const base64 = segment.replace(/-/g, "+").replace(/_/g, "/");
    const binary = atob(base64 + "=".repeat((4 - base64.length % 4) % 4));
    const bytes = Uint8Array.from(binary, (character) => character.charCodeAt(0));
    const payload = JSON.parse(new TextDecoder().decode(bytes));
    return typeof payload.session_id === "string" && UUID.test(payload.session_id)
      ? payload.session_id
      : null;
  } catch {
    return null;
  }
}

Deno.serve(async (req) => {
  const origin = req.headers.get("origin");
  const reply = (status: number, body: Record<string, unknown>) => json(status, body, origin);
  if (req.method === "OPTIONS") {
    const allowed = (Deno.env.get("APP_ALLOWED_ORIGINS") ?? "").split(",").map((x) => x.trim()).filter(Boolean);
    if (!origin || !allowed.includes(origin)) return reply(403, { error: "ORIGIN_NOT_ALLOWED" });
    const response = json(204, {}, origin);
    response.headers.set("Access-Control-Allow-Methods", "POST, OPTIONS");
    response.headers.set("Access-Control-Allow-Headers", "authorization, apikey, content-type");
    response.headers.set("Access-Control-Max-Age", "600");
    return response;
  }
  if (req.method !== "POST") return reply(405, { error: "METHOD_NOT_ALLOWED" });
  if (origin) {
    const allowed = (Deno.env.get("APP_ALLOWED_ORIGINS") ?? "").split(",").map((x) => x.trim()).filter(Boolean);
    if (!allowed.includes(origin)) return reply(403, { error: "ORIGIN_NOT_ALLOWED" });
  }

  const authorization = req.headers.get("authorization") ?? "";
  const match = authorization.match(/^Bearer\s+(.+)$/i);
  if (!match) return reply(401, { error: "AUTH_REQUIRED" });

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceKey) {
    return reply(503, { error: "DEVICE_VERIFIER_NOT_CONFIGURED" });
  }

  let body: Record<string, unknown>;
  try {
    const raw = await req.text();
    if (raw.length > 8192) return reply(413, { error: "REQUEST_TOO_LARGE" });
    body = JSON.parse(raw);
    if (!body || typeof body !== "object" || Array.isArray(body)) return reply(400, { error: "INVALID_REQUEST" });
  } catch {
    return reply(400, { error: "INVALID_REQUEST" });
  }
  const challengeId = body.challengeId;
  const deviceRegistrationId = body.deviceRegistrationId;
  const signature = body.signature;
  if (typeof challengeId !== "string" || !UUID.test(challengeId) ||
      typeof deviceRegistrationId !== "string" || !UUID.test(deviceRegistrationId) ||
      typeof signature !== "string") {
    return reply(400, { error: "INVALID_REQUEST" });
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${match[1]}` } },
  });
  const { data: authData, error: authError } = await authClient.auth.getUser(match[1]);
  if (authError || !authData.user) return reply(401, { error: "INVALID_SESSION" });

  const service = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const sessionId = sessionIdFromValidatedJwt(match[1]);
  if (!sessionId) return reply(401, { error: "AUTH_SESSION_REQUIRED" });
  const { data: sessionActive, error: sessionError } = await service.rpc(
    "research_device_auth_session_active",
    { p_session_id: sessionId, p_user_id: authData.user.id },
  );
  if (sessionError) {
    console.error("Research device Auth session check failed", {
      code: sessionError.code ?? null,
      message: sessionError.message ?? null,
    });
    return reply(503, { error: "AUTH_SESSION_CHECK_UNAVAILABLE" });
  }
  if (sessionActive !== true) {
    return reply(401, { error: "AUTH_SESSION_REVOKED" });
  }

  const { data: challenge, error: challengeError } = await service
    .from("research_device_enrolment_challenges")
    .select("id,device_registration_id,vdc_id,user_id,session_id,challenge_purpose,challenge_value,key_fingerprint,proof_signing_fingerprint,expires_at,consumed_at,verification_result")
    .eq("id", challengeId)
    .eq("device_registration_id", deviceRegistrationId)
    .maybeSingle();
  if (challengeError || !challenge) return reply(404, { error: "DEVICE_CHALLENGE_NOT_FOUND" });
  if (challenge.session_id !== sessionId) return reply(403, { error: "DEVICE_CHALLENGE_SESSION_MISMATCH" });

  const { data: device, error: deviceError } = await service
    .from("research_device_registrations")
    .select("id,vdc_id,user_id,status,public_key_jwk,public_key_fingerprint,proof_signing_public_key_jwk,proof_signing_fingerprint")
    .eq("id", deviceRegistrationId)
    .eq("vdc_id", challenge.vdc_id)
    .maybeSingle();
  if (deviceError || !device) return reply(404, { error: "DEVICE_REGISTRATION_NOT_FOUND" });
  if (device.user_id !== authData.user.id || challenge.user_id !== authData.user.id) {
    return reply(403, { error: "DEVICE_ENROLMENT_OWNER_MISMATCH" });
  }
  const isNewDeviceChallenge = challenge.challenge_purpose === "new_device" && device.status === "pending_proof";
  const isSessionRebindChallenge = challenge.challenge_purpose === "session_rebind" && device.status === "active";
  if ((!isNewDeviceChallenge && !isSessionRebindChallenge) || challenge.consumed_at || challenge.verification_result) {
    return reply(409, { error: "DEVICE_CHALLENGE_NOT_PENDING" });
  }
  if (Date.parse(challenge.expires_at) <= Date.now()) {
    await service.rpc("research_fail_device_proof", {
      p_challenge_id: challenge.id,
      p_device_registration_id: device.id,
    });
    return reply(410, { error: "DEVICE_CHALLENGE_EXPIRED" });
  }

  try {
    const [encryptionFingerprint, proofFingerprint] = await Promise.all([
      p256JwkThumbprintHex(device.public_key_jwk),
      p256JwkThumbprintHex(device.proof_signing_public_key_jwk),
    ]);
    if (encryptionFingerprint !== device.public_key_fingerprint ||
        encryptionFingerprint !== challenge.key_fingerprint ||
        proofFingerprint !== device.proof_signing_fingerprint ||
        proofFingerprint !== challenge.proof_signing_fingerprint) {
      return reply(403, { error: "DEVICE_PUBLIC_KEY_FINGERPRINT_MISMATCH" });
    }
    let valid = false;
    try {
      valid = await verifyP256DeviceProof(
        device.proof_signing_public_key_jwk,
        challenge.challenge_value,
        signature,
      );
    } catch {
      valid = false;
    }
    if (!valid) {
      await service.rpc("research_fail_device_proof", {
        p_challenge_id: challenge.id,
        p_device_registration_id: device.id,
      });
      return reply(403, { error: "DEVICE_PROOF_INVALID" });
    }
    const { error: completeError } = await service.rpc("research_complete_device_proof", {
      p_challenge_id: challenge.id,
      p_device_registration_id: device.id,
    });
    if (completeError) return reply(409, { error: "DEVICE_PROOF_COMPLETION_REJECTED" });
    return reply(200, { status: isSessionRebindChallenge ? "session_bound" : "pending_approval" });
  } catch {
    return reply(400, { error: "DEVICE_PROOF_VALIDATION_FAILED" });
  }
});

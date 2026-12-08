import { createClient } from "npm:@supabase/supabase-js@2";
import { fingerprintP256PublicKey, verifyP256ChallengeProof } from "../_shared/device-proof-crypto.mjs";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};

function response(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" }
  });
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return response(405, { error: "METHOD_NOT_ALLOWED" });

  const authorization = request.headers.get("Authorization") ?? "";
  if (!/^Bearer\s+\S+$/i.test(authorization)) return response(401, { error: "AUTH_REQUIRED" });

  let payload: Record<string, unknown>;
  try {
    payload = await request.json();
  } catch {
    return response(400, { error: "INVALID_JSON" });
  }

  const challengeId = payload.challenge_id;
  const deviceId = payload.device_registration_id;
  const signature = payload.signature;
  if (typeof challengeId !== "string" || typeof deviceId !== "string"
    || typeof signature !== "string" || signature.length > 256) {
    return response(400, { error: "INVALID_DEVICE_PROOF_REQUEST" });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return response(503, { error: "DEVICE_PROOF_SERVICE_UNAVAILABLE" });
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false }
  });
  const serviceClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });

  const { data: authData, error: authError } = await userClient.auth.getUser();
  const actor = authData?.user;
  if (authError || !actor) return response(401, { error: "AUTH_REQUIRED" });

  const { data: challenge, error: challengeError } = await serviceClient
    .from("research_device_enrolment_challenges")
    .select("id,device_registration_id,vdc_id,user_id,challenge_value,key_fingerprint,proof_signing_fingerprint,attempt_count,expires_at,consumed_at,verification_result")
    .eq("id", challengeId)
    .eq("device_registration_id", deviceId)
    .maybeSingle();

  if (challengeError || !challenge) return response(404, { error: "DEVICE_CHALLENGE_NOT_FOUND" });

  const { data: device, error: deviceError } = await serviceClient
    .from("research_device_registrations")
    .select("id,vdc_id,user_id,public_key_jwk,public_key_fingerprint,proof_signing_public_key_jwk,proof_signing_fingerprint,status")
    .eq("id", deviceId)
    .eq("vdc_id", challenge.vdc_id)
    .maybeSingle();

  if (deviceError || !device
    || challenge.user_id !== actor.id || device.user_id !== actor.id
    || challenge.key_fingerprint !== device.public_key_fingerprint
    || challenge.proof_signing_fingerprint !== device.proof_signing_fingerprint) {
    return response(403, { error: "DEVICE_CHALLENGE_BINDING_DENIED" });
  }

  if (challenge.consumed_at || challenge.verification_result || challenge.attempt_count >= 5
    || Date.parse(challenge.expires_at) <= Date.now() || device.status !== "pending_proof") {
    return response(409, { error: "DEVICE_CHALLENGE_UNAVAILABLE" });
  }

  let valid = false;
  try {
    const [encryptionKeyFingerprint, signingKeyFingerprint] = await Promise.all([
      fingerprintP256PublicKey(device.public_key_jwk),
      fingerprintP256PublicKey(device.proof_signing_public_key_jwk)
    ]);
    if (encryptionKeyFingerprint !== device.public_key_fingerprint
      || signingKeyFingerprint !== device.proof_signing_fingerprint) {
      return response(403, { error: "DEVICE_PUBLIC_KEY_FINGERPRINT_MISMATCH" });
    }
    valid = await verifyP256ChallengeProof(
      device.proof_signing_public_key_jwk,
      challenge.challenge_value,
      signature
    );
  } catch {
    valid = false;
  }

  if (!valid) {
    const { error } = await serviceClient.rpc("research_fail_device_proof", {
      p_challenge_id: challenge.id,
      p_device_registration_id: device.id
    });
    if (error) return response(409, { error: "DEVICE_CHALLENGE_UNAVAILABLE" });
    return response(401, { error: "DEVICE_PROOF_INVALID" });
  }

  const { error: completionError } = await serviceClient.rpc("research_complete_device_proof", {
    p_challenge_id: challenge.id,
    p_device_registration_id: device.id
  });
  if (completionError) return response(409, { error: "DEVICE_PROOF_COMPLETION_DENIED" });

  return response(200, { status: "pending_approval" });
});

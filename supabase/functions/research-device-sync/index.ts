// DESIGN DRAFT — NOT DEPLOYED.
// Trusted gateway for device-bound Research batch sync.
// Required environment variables:
// SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, RESEARCH_SYNC_ENVIRONMENT,
// RESEARCH_SYNC_ALLOWED_ORIGIN (one exact trusted PWA origin)
// The Edge Function is the only component permitted to hold the service key.
// Never expose the service key to the PWA or Android client.

import { createClient } from "npm:@supabase/supabase-js@2.49.1";
import { canonicalizeJcs } from "../_shared/research-jcs.mjs";
import {
  buildDeviceSyncSigningMessage,
  RESEARCH_DEVICE_SYNC_PROTOCOL,
} from "../_shared/research-device-sync-message.mjs";

const encoder = new TextEncoder();
const MAX_PAYLOAD_BYTES = 2 * 1024 * 1024;
const PROTOCOL = RESEARCH_DEVICE_SYNC_PROTOCOL;

const allowedOrigin = Deno.env.get("RESEARCH_SYNC_ALLOWED_ORIGIN") ?? "";
const corsHeaders = {
  "Access-Control-Allow-Origin": allowedOrigin,
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};
const MAX_REQUEST_BYTES = 3 * 1024 * 1024;

async function readJsonLimited(req: Request): Promise<unknown> {
  const declared = Number(req.headers.get("Content-Length") ?? "0");
  if (declared > MAX_REQUEST_BYTES) throw new Error("REQUEST_TOO_LARGE");
  if (!req.body) throw new Error("REQUEST_BODY_REQUIRED");
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.length;
    if (total > MAX_REQUEST_BYTES) {
      await reader.cancel();
      throw new Error("REQUEST_TOO_LARGE");
    }
    chunks.push(value);
  }
  const joined = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    joined.set(chunk, offset);
    offset += chunk.length;
  }
  return JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(joined));
}

function response(status: number, body: unknown) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

function bytesToHex(bytes: Uint8Array): string {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

function hexToBytes(value: string): Uint8Array {
  if (!/^(?:[a-f0-9]{2})+$/i.test(value)) throw new Error("INVALID_HEX_BYTES");
  return new Uint8Array(value.match(/.{2}/g)!.map((x) => Number.parseInt(x, 16)));
}

function postgresByteaToBytes(value: unknown): Uint8Array {
  if (typeof value !== "string" || !value.startsWith("\\x")) {
    throw new Error("INVALID_DATABASE_BYTEA");
  }
  return hexToBytes(value.slice(2));
}

function toPostgresBytea(bytes: Uint8Array): string {
  return "\\x" + bytesToHex(bytes);
}

function canonicalBytes(value: unknown): Uint8Array {
  const bytes = encoder.encode(canonicalizeJcs(value));
  if (bytes.length === 0 || bytes.length > MAX_PAYLOAD_BYTES) {
    throw new Error("PAYLOAD_SIZE_OUT_OF_RANGE");
  }
  return bytes;
}

function asArrayBuffer(bytes: Uint8Array): ArrayBuffer {
  return Uint8Array.from(bytes).buffer as ArrayBuffer;
}

async function sha256(bytes: Uint8Array): Promise<Uint8Array> {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", asArrayBuffer(bytes)));
}

function equalBytes(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

function decodeBase64(value: unknown, expectedLength?: number): Uint8Array {
  if (typeof value !== "string" || value.length > 8_000_000
    || !/^[A-Za-z0-9+/_-]+={0,2}$/.test(value)) {
    throw new Error("INVALID_BASE64");
  }
  const normalized = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized + "=".repeat((4 - (normalized.length % 4)) % 4);
  const binary = atob(padded);
  const bytes = Uint8Array.from(binary, (c) => c.charCodeAt(0));
  if (expectedLength !== undefined && bytes.length !== expectedLength) {
    throw new Error("INVALID_BINARY_LENGTH");
  }
  return bytes;
}

function encodeBase64(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary);
}

function requiredEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error("MISSING_ENV_" + name);
  return value;
}

async function recordSyncFailure(
  supabase: ReturnType<typeof serviceClient>,
  actor: string,
  challengeId: string,
  reasonCode: string,
) {
  // Failure accounting is best-effort from the gateway but durable in the
  // database when accepted; never expose audit RPC errors to the caller.
  await supabase.rpc("research_record_device_sync_failure", {
    p_actor_user_id: actor,
    p_challenge_id: challengeId,
    p_reason_code: reasonCode,
  });
}

function serviceClient() {
  return createClient(
    requiredEnv("SUPABASE_URL"),
    requiredEnv("SUPABASE_SERVICE_ROLE_KEY"),
    { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } },
  );
}

async function verifiedActor(req: Request, supabase: ReturnType<typeof serviceClient>) {
  const auth = req.headers.get("Authorization") ?? "";
  const match = auth.match(/^Bearer\s+(.+)$/i);
  if (!match) throw new Error("AUTH_REQUIRED");
  const { data, error } = await supabase.auth.getUser(match[1]);
  if (error || !data.user) throw new Error("INVALID_AUTH_TOKEN");
  return data.user.id;
}

function challengeSigningMessage(input: {
  environment: string;
  challengeId: string;
  actorUserId: string;
  vdcId: string;
  deviceId: string;
  deviceFingerprint: string;
  interviewId: string;
  assignmentId: string;
  questionnaireVersionId: string;
  expectedRevision: number;
  clientBatchId: string;
  payloadSha256: string;
  nonceBase64: string;
}) {
  return buildDeviceSyncSigningMessage(input);
}

async function handleChallenge(body: Record<string, unknown>, actor: string,
  supabase: ReturnType<typeof serviceClient>) {
  // Fail before creating a server challenge if the signing environment is
  // not configured; an orphan challenge must not be created by misconfiguration.
  const env = requiredEnv("RESEARCH_SYNC_ENVIRONMENT");
  const vdcId = String(body.vdc_id ?? "");
  const deviceId = String(body.device_registration_id ?? "");
  const interviewId = String(body.interview_id ?? "");
  const batchId = String(body.client_batch_id ?? "");
  const revision = Number(body.expected_revision);
  if (!vdcId || !deviceId || !interviewId || !batchId
    || !Number.isSafeInteger(revision) || revision < 1
    || !Array.isArray(body.responses) || body.responses.length === 0) {
    return response(400, { error: "INVALID_CHALLENGE_REQUEST" });
  }

  const payloadBytes = canonicalBytes(body.responses);
  const digest = await sha256(payloadBytes);
  const { data, error } = await supabase.rpc("research_issue_device_sync_challenge", {
    p_actor_user_id: actor,
    p_vdc_id: vdcId,
    p_device_registration_id: deviceId,
    p_interview_id: interviewId,
    p_expected_revision: revision,
    p_client_batch_id: batchId,
    p_payload_sha256: toPostgresBytea(digest),
  });
  if (error) return response(403, { error: "SYNC_CHALLENGE_DENIED", code: error.code });

  const row = Array.isArray(data) ? data[0] : data;
  if (!row) return response(500, { error: "SYNC_CHALLENGE_EMPTY_RESULT" });
  if (row.already_committed === true) {
    return response(200, {
      status: "already_committed",
      saved_count: row.saved_count,
      new_revision: row.new_revision,
    });
  }

  const nonce = postgresByteaToBytes(row.nonce);
  const nonceBase64 = encodeBase64(nonce);
  const message = challengeSigningMessage({
    environment: env,
    challengeId: row.challenge_id,
    actorUserId: actor,
    vdcId,
    deviceId,
    deviceFingerprint: row.device_proof_fingerprint,
    interviewId,
    assignmentId: row.assignment_id,
    questionnaireVersionId: row.questionnaire_version_id,
    expectedRevision: revision,
    clientBatchId: batchId,
    payloadSha256: bytesToHex(digest),
    nonceBase64,
  });

  return response(200, {
    status: "challenge_issued",
    protocol: PROTOCOL,
    challenge_id: row.challenge_id,
    nonce_base64: nonceBase64,
    expires_at: row.expires_at,
    payload_sha256: bytesToHex(digest),
    signing_message_base64: encodeBase64(message),
  });
}

async function handleAccept(body: Record<string, unknown>, actor: string,
  supabase: ReturnType<typeof serviceClient>) {
  const challengeId = String(body.challenge_id ?? "");
  const nonce = decodeBase64(body.nonce_base64, 32);
  const signature = decodeBase64(body.signature_base64, 64);
  if (!challengeId || !Array.isArray(body.responses) || body.responses.length === 0) {
    return response(400, { error: "INVALID_SYNC_ACCEPT_REQUEST" });
  }

  const payloadBytes = canonicalBytes(body.responses);
  const digest = await sha256(payloadBytes);
  const environment = requiredEnv("RESEARCH_SYNC_ENVIRONMENT");

  const { data: challenge, error: challengeError } = await supabase
    .from("research_device_sync_challenges")
    .select("id,vdc_id,actor_user_id,device_registration_id,device_proof_fingerprint,interview_id,assignment_id,questionnaire_version_id,expected_revision,client_batch_id,payload_sha256,nonce_sha256,expires_at,consumed_at")
    .eq("id", challengeId)
    .maybeSingle();
  if (challengeError || !challenge) return response(404, { error: "SYNC_CHALLENGE_NOT_FOUND" });
  if (challenge.actor_user_id !== actor) {
    return response(403, { error: "SYNC_CHALLENGE_INVALID_OR_EXPIRED" });
  }
  if (challenge.consumed_at !== null) {
    await recordSyncFailure(supabase, actor, challengeId, "challenge_replay");
    return response(403, { error: "SYNC_CHALLENGE_INVALID_OR_EXPIRED" });
  }
  if (Date.parse(challenge.expires_at) <= Date.now()) {
    await recordSyncFailure(supabase, actor, challengeId, "challenge_expired");
    return response(403, { error: "SYNC_CHALLENGE_INVALID_OR_EXPIRED" });
  }

  const expectedDigest = postgresByteaToBytes(challenge.payload_sha256);
  const expectedNonceHash = postgresByteaToBytes(challenge.nonce_sha256);
  if (!equalBytes(digest, expectedDigest)
    || !equalBytes(await sha256(nonce), expectedNonceHash)) {
    await recordSyncFailure(supabase, actor, challengeId, "nonce_or_payload_mismatch");
    return response(403, { error: "SYNC_CHALLENGE_BINDING_MISMATCH" });
  }

  const { data: device, error: deviceError } = await supabase
    .from("research_device_registrations")
    .select("id,vdc_id,user_id,status,proof_signing_fingerprint,proof_signing_public_key_jwk")
    .eq("id", challenge.device_registration_id)
    .eq("vdc_id", challenge.vdc_id)
    .maybeSingle();
  if (deviceError || !device || device.user_id !== actor || device.status !== "active"
    || device.proof_signing_fingerprint !== challenge.device_proof_fingerprint) {
    await recordSyncFailure(supabase, actor, challengeId, "inactive_device");
    return response(403, { error: "ACTIVE_APPROVED_DEVICE_REQUIRED" });
  }

  const message = challengeSigningMessage({
    environment,
    challengeId: challenge.id,
    actorUserId: actor,
    vdcId: challenge.vdc_id,
    deviceId: challenge.device_registration_id,
    deviceFingerprint: challenge.device_proof_fingerprint,
    interviewId: challenge.interview_id,
    assignmentId: challenge.assignment_id,
    questionnaireVersionId: challenge.questionnaire_version_id,
    expectedRevision: challenge.expected_revision,
    clientBatchId: challenge.client_batch_id,
    payloadSha256: bytesToHex(digest),
    nonceBase64: encodeBase64(nonce),
  });

  const publicKey = await crypto.subtle.importKey(
    "jwk",
    device.proof_signing_public_key_jwk as JsonWebKey,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"],
  );
  const signatureValid = await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    publicKey,
    asArrayBuffer(signature),
    asArrayBuffer(message),
  );
  if (!signatureValid) {
    await recordSyncFailure(supabase, actor, challengeId, "invalid_signature");
    return response(403, { error: "DEVICE_SIGNATURE_INVALID" });
  }

  const { data, error } = await supabase.rpc("research_accept_device_sync_batch", {
    p_actor_user_id: actor,
    p_challenge_id: challengeId,
    p_nonce: toPostgresBytea(nonce),
    p_canonical_payload: toPostgresBytea(payloadBytes),
  });
  if (error) {
    await recordSyncFailure(supabase, actor, challengeId, "database_rejected");
    return response(409, { error: "SYNC_BATCH_REJECTED", code: error.code });
  }
  const row = Array.isArray(data) ? data[0] : data;
  return response(200, {
    status: "accepted",
    saved_count: row?.saved_count ?? 0,
    new_revision: row?.new_revision ?? null,
  });
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin");
  if (origin && (!allowedOrigin || origin !== allowedOrigin)) {
    return response(403, { error: "ORIGIN_NOT_ALLOWED" });
  }
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") return response(405, { error: "METHOD_NOT_ALLOWED" });

  try {
    if (!allowedOrigin) throw new Error("MISSING_ENV_RESEARCH_SYNC_ALLOWED_ORIGIN");
    const supabase = serviceClient();
    const actor = await verifiedActor(req, supabase);
    const parsed = await readJsonLimited(req);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return response(400, { error: "JSON_OBJECT_REQUIRED" });
    }
    const body = parsed as Record<string, unknown>;
    if (body.action === "challenge") return await handleChallenge(body, actor, supabase);
    if (body.action === "accept") return await handleAccept(body, actor, supabase);
    return response(400, { error: "UNKNOWN_ACTION" });
  } catch (error) {
    // Do not leak database details, tokens, signatures or payload contents.
    const message = error instanceof Error ? error.message : "REQUEST_FAILED";
    const status = message === "AUTH_REQUIRED" || message === "INVALID_AUTH_TOKEN" ? 401 : 400;
    return response(status, { error: message });
  }
});

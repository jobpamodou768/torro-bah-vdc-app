import { createResearchDeviceGatewayHandler } from "./index.ts";
import {
  generateResearchDeviceKeyPairs,
  researchPublicKeyFingerprint,
  signResearchP256Proof,
  canonicalizeResearchEnvelope,
} from "../_shared/research-device-crypto.mjs";

const USER_ID = "10000000-0000-4000-8000-000000000001";
const VDC_ID = "20000000-0000-4000-8000-000000000002";
const STUDY_ID = "e2000000-0000-4000-8000-000000000001";
const AUTH_ID = "e2000000-0000-4000-8000-000000000002";
const ASSIGNMENT_ID = "e2000000-0000-4000-8000-000000000003";
const DEVICE_ID = "e2000000-0000-4000-8000-000000000007";
const CHALLENGE_ID = "e2000000-0000-4000-8000-000000000008";

function makeHarness(overrides: Record<string, unknown> = {}) {
  const assignment = {
    id: ASSIGNMENT_ID, vdc_id: VDC_ID, study_id: STUDY_ID,
    fieldwork_authorization_id: AUTH_ID, enumerator_user_id: USER_ID,
    assignment_start: "2026-01-01", assignment_end: "2027-12-31", status: "active",
    ...(overrides.assignment as Record<string, unknown> ?? {}),
  };
  const authorization = {
    id: AUTH_ID, vdc_id: VDC_ID, study_id: STUDY_ID,
    fieldwork_start: "2026-01-01", fieldwork_end: "2027-12-31", status: "authorized",
    instrument_id: "e2000000-0000-4000-8000-000000000009",
    instrument_version: "1", instrument_digest: "d".repeat(64),
  };
  const study = { id: STUDY_ID, vdc_id: VDC_ID, status: "approved" };
  const instrument = {
    id: authorization.instrument_id, vdc_id: VDC_ID, study_id: STUDY_ID, status: "approved",
    approved_by: "independent-approver", created_by: "instrument-creator",
    content_digest: authorization.instrument_digest, instrument_version: "1",
  };
  const account = { id: USER_ID, member_id: "member-1", account_status: "active" };
  const member = { id: "member-1", user_id: USER_ID, vdc_id: VDC_ID, status: "approved" };
  const fixtures: Record<string, unknown> = {
    research_enumerator_assignments: assignment,
    research_fieldwork_authorizations: authorization,
    research_studies: study,
    research_instruments: instrument,
    user_accounts: account,
    members: member,
  };
  let challenge: Record<string, unknown> | null = null;
  let rotationChallenge: Record<string, unknown> | null = null;
  let rotationKeyVersion: Record<string, unknown> | null = null;
  let device: Record<string, unknown> | null = overrides.initialDevice as Record<string, unknown> ?? null;
  let completionCalls = 0;
  let rotationCompletionCalls = 0;
  let activationCalls = 0;
  let activationArgs: Record<string, unknown> | null = null;
  let canCollect = overrides.noCollectionPermission !== true;

  const serviceClient = {
    from(table: string) {
      const filters: Array<{ field: string; value: unknown; kind: "eq" | "in" }> = [];
      return {
        select() { return this; },
        eq(field: string, value: unknown) {
          filters.push({ field, value, kind: "eq" });
          return this;
        },
        in(field: string, value: unknown[]) {
          filters.push({ field, value, kind: "in" });
          return this;
        },
        maybeSingle() {
          const row: any = table === "research_device_enrolment_challenges"
            ? challenge
            : table === "research_device_key_rotation_challenges"
            ? rotationChallenge
            : table === "research_device_key_versions"
            ? rotationKeyVersion
            : table === "research_device_registrations"
            ? device : fixtures[table] ?? null;
          const matches = row && filters.every((filter) => filter.kind === "eq"
            ? row[filter.field] === filter.value
            : (filter.value as unknown[]).includes(row[filter.field]));
          return Promise.resolve({ data: matches ? row : null, error: null });
        },
      };
    },
    async rpc(name: string, args: Record<string, unknown>) {
      if (name === "research_start_device_enrolment") {
        const createdAt = new Date().toISOString();
        challenge = {
          id: CHALLENGE_ID,
          vdc_id: VDC_ID,
          user_id: USER_ID,
          study_id: STUDY_ID,
          assignment_id: ASSIGNMENT_ID,
          device_registration_id: DEVICE_ID,
          signing_fingerprint: args.p_signing_fingerprint,
          agreement_fingerprint: args.p_agreement_fingerprint,
          nonce_sha256: args.p_nonce,
          created_at: createdAt,
          expires_at: args.p_expires_at,
          consumed_at: null,
        };
        const nonceHex = String(args.p_nonce).replace(/^\\x/, "");
        const nonceBytes = Uint8Array.from(
          nonceHex.match(/.{2}/g)!.map((pair) => Number.parseInt(pair, 16)),
        );
        const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", nonceBytes));
        challenge.nonce_sha256 = "\\x" + Array.from(digest, (byte) => byte.toString(16).padStart(2, "0")).join("");
        device = {
          id: DEVICE_ID,
          vdc_id: VDC_ID,
          user_id: USER_ID,
          fieldwork_authorization_id: AUTH_ID,
          status: "pending_proof",
          proof_signing_public_key_jwk: args.p_signing_public_jwk,
          proof_signing_fingerprint: args.p_signing_fingerprint,
          public_key_fingerprint: args.p_agreement_fingerprint,
        };
        return { data: [{ device_id: DEVICE_ID, challenge_id: CHALLENGE_ID }], error: null };
      }
      if (name === "research_complete_device_enrolment_proof") {
        completionCalls += 1;
        if (challenge) challenge.consumed_at = new Date().toISOString();
        if (device) {
          device.status = "pending_approval";
          device.proof_verified_at = new Date().toISOString();
        }
        return { data: DEVICE_ID, error: null };
      }
      if (name === "research_stage_device_key_rotation") {
        const createdAt = new Date().toISOString();
        const nonceHex = String(args.p_nonce).replace(/^\\x/, "");
        const nonceBytes = Uint8Array.from(
          nonceHex.match(/.{2}/g)!.map((pair) => Number.parseInt(pair, 16)),
        );
        const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", nonceBytes));
        rotationChallenge = {
          id: "e2000000-0000-4000-8000-000000000018",
          vdc_id: VDC_ID, user_id: USER_ID, device_registration_id: DEVICE_ID,
          key_version_id: "e2000000-0000-4000-8000-000000000019",
          expected_active_key_version: args.p_expected_active_key_version,
          agreement_fingerprint: args.p_agreement_fingerprint,
          signing_fingerprint: args.p_signing_fingerprint,
          nonce_sha256: "\\x" + Array.from(digest, (byte) => byte.toString(16).padStart(2, "0")).join(""),
          created_at: createdAt, expires_at: args.p_expires_at, consumed_at: null,
        };
        rotationKeyVersion = {
          id: rotationChallenge.key_version_id, device_registration_id: DEVICE_ID,
          key_version: 2, status: "pending_proof",
          agreement_public_key_jwk: args.p_agreement_public_jwk,
          agreement_fingerprint: args.p_agreement_fingerprint,
          signing_public_key_jwk: args.p_signing_public_jwk,
          signing_fingerprint: args.p_signing_fingerprint,
          proof_verified_at: null,
        };
        return { data: [{
          key_version_id: rotationChallenge.key_version_id,
          key_version: 2,
          challenge_id: rotationChallenge.id,
        }], error: null };
      }
      if (name === "research_complete_device_key_rotation_proof") {
        rotationCompletionCalls += 1;
        if (rotationChallenge) rotationChallenge.consumed_at = new Date().toISOString();
        if (rotationKeyVersion) {
          rotationKeyVersion.status = "pending_approval";
          rotationKeyVersion.proof_verified_at = new Date().toISOString();
        }
        return { data: rotationKeyVersion?.id, error: null };
      }
      if (name === "research_activate_device_key_rotation") {
        activationCalls += 1;
        if (device?.key_version === args.p_successor_key_version
          && rotationKeyVersion?.status === "active"
          && activationArgs?.p_manifest_digest === args.p_manifest_digest
          && activationArgs?.p_migrated_item_count === args.p_migrated_item_count
          && activationArgs?.p_signature_reference === args.p_signature_reference) {
          return { data: [{ device_id: DEVICE_ID, active_key_version: args.p_successor_key_version, previous_key_status: "retired" }], error: null };
        }
        if (!device || device.key_version !== args.p_expected_active_key_version
          || rotationKeyVersion?.status !== "approved"
          || rotationKeyVersion.approved_by === USER_ID) {
          return { data: null, error: { message: "INDEPENDENTLY_APPROVED_SUCCESSOR_KEY_REQUIRED" } };
        }
        activationArgs = { ...args };
        device.key_version = args.p_successor_key_version;
        rotationKeyVersion.status = "active";
        return { data: [{ device_id: DEVICE_ID, active_key_version: args.p_successor_key_version, previous_key_status: "retired" }], error: null };
      }
      throw new Error("UNEXPECTED_RPC");
    },
  };
  const userClient = {
    async rpc(name: string, args: Record<string, unknown>) {
      if (name !== "has_vdc_permission"
        || args.p_permission_code !== "collect_research"
        || args.p_vdc_id !== VDC_ID) throw new Error("UNEXPECTED_PERMISSION_RPC");
      return { data: canCollect, error: null };
    },
    auth: {
      async getUser() {
        if (overrides.unauthenticated) return { data: { user: null }, error: new Error("NO_AUTH") };
        return { data: { user: { id: USER_ID } }, error: null };
      },
    },
  };
  const handler = createResearchDeviceGatewayHandler({
    createClientImpl: (_url: string, key: string) => key === "service-key" ? serviceClient : userClient,
    envReader: (name: string) => ({
      SUPABASE_URL: "https://example.supabase.co",
      SUPABASE_ANON_KEY: "anon-key",
      SUPABASE_SERVICE_ROLE_KEY: "service-key",
    } as Record<string, string>)[name],
    cryptoImpl: crypto,
  });
  return {
    handler,
    get completionCalls() { return completionCalls; },
    get rotationCompletionCalls() { return rotationCompletionCalls; },
    get challenge() { return challenge; },
    get rotationChallenge() { return rotationChallenge; },
    get rotationKeyVersion() { return rotationKeyVersion; },
    get activationCalls() { return activationCalls; },
    approveRotation(userId = 'independent-approver') { if (rotationKeyVersion) { rotationKeyVersion.status = 'approved'; rotationKeyVersion.approved_by = userId; } },
    get device() { return device; },
    setDeviceKeyVersion(value: number) { if (device) device.key_version = value; },
    setCollectionPermission(value: boolean) { canCollect = value; },
  };
}

Deno.test("gateway issues a short-lived challenge and verifies a real P-256 signature", async () => {
  const harness = makeHarness();
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const start = await harness.handler(new Request("https://gateway.test/enrolment/start", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID,
      study_id: STUDY_ID,
      fieldwork_authorization_id: AUTH_ID,
      assignment_id: ASSIGNMENT_ID,
      device_label: "Synthetic browser device",
      platform: "pwa",
      signing_public_jwk: keys.signingPublicJwk,
      agreement_public_jwk: keys.agreementPublicJwk,
    }),
  }));
  if (start.status !== 201) throw new Error("START_FAILED:" + await start.text());
  const started = await start.json();
  const fingerprint = await researchPublicKeyFingerprint(crypto, keys.signingPublicJwk);
  if (fingerprint !== harness.challenge?.signing_fingerprint) {
    throw new Error("SIGNING_FINGERPRINT_NOT_BOUND");
  }
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, started.signed_envelope);
  const verified = await harness.handler(new Request("https://gateway.test/enrolment/verify", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: started.challenge_id,
      nonce: started.signed_envelope.nonce,
      signature,
    }),
  }));
  if (verified.status !== 200) throw new Error("VERIFY_FAILED:" + await verified.text());
  const result = await verified.json();
  if (result.status !== "pending_approval" || harness.completionCalls !== 1) {
    throw new Error("PROOF_COMPLETION_NOT_RECORDED");
  }
  const retried = await harness.handler(new Request("https://gateway.test/enrolment/verify", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: started.challenge_id,
      nonce: started.signed_envelope.nonce,
      signature,
    }),
  }));
  const retryResult = await retried.json();
  if (retried.status !== 200 || retryResult.status !== "pending_approval"
    || harness.completionCalls !== 1) {
    throw new Error("DEVICE_PROOF_RETRY_NOT_IDEMPOTENT");
  }
});

Deno.test("gateway rejects modified signatures before database proof completion", async () => {
  const harness = makeHarness();
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const start = await harness.handler(new Request("https://gateway.test/enrolment/start", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID, study_id: STUDY_ID,
      fieldwork_authorization_id: AUTH_ID, assignment_id: ASSIGNMENT_ID,
      device_label: "Synthetic invalid proof device", platform: "pwa",
      signing_public_jwk: keys.signingPublicJwk,
      agreement_public_jwk: keys.agreementPublicJwk,
    }),
  }));
  const started = await start.json();
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, started.signed_envelope);
  const altered = (signature[0] === "A" ? "B" : "A") + signature.slice(1);
  const verify = await harness.handler(new Request("https://gateway.test/enrolment/verify", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: started.challenge_id,
      nonce: started.signed_envelope.nonce,
      signature: altered,
    }),
  }));
  if (verify.status !== 400 || harness.completionCalls !== 0) {
    throw new Error("ALTERED_SIGNATURE_WAS_NOT_REJECTED");
  }
});

Deno.test("gateway refuses inactive assignments and unauthenticated requests", async () => {
  const inactive = makeHarness({ assignment: { status: "revoked" } });
  const denied = await inactive.handler(new Request("https://gateway.test/enrolment/start", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID, study_id: STUDY_ID,
      fieldwork_authorization_id: AUTH_ID, assignment_id: ASSIGNMENT_ID,
      device_label: "Synthetic denied device", platform: "pwa",
      signing_public_jwk: { kty: "EC", crv: "P-256", x: "A".repeat(43), y: "B".repeat(43) },
      agreement_public_jwk: { kty: "EC", crv: "P-256", x: "C".repeat(43), y: "D".repeat(43) },
    }),
  }));
  if (denied.status !== 403) throw new Error("REVOKED_ASSIGNMENT_NOT_DENIED");

  const unauthenticated = makeHarness({ unauthenticated: true });
  const response = await unauthenticated.handler(new Request("https://gateway.test/enrolment/start", {
    method: "POST",
    headers: { authorization: "Bearer invalid", "content-type": "application/json" },
    body: "{}",
  }));
  if (response.status !== 401) throw new Error("UNAUTHENTICATED_CALLER_NOT_DENIED");
});


Deno.test("gateway rechecks collect_research permission before device proof completion", async () => {
  const deniedAtStart = makeHarness({ noCollectionPermission: true });
  const startDenied = await deniedAtStart.handler(new Request("https://gateway.test/enrolment/start", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID, study_id: STUDY_ID,
      fieldwork_authorization_id: AUTH_ID, assignment_id: ASSIGNMENT_ID,
      device_label: "Synthetic permission denied device", platform: "pwa",
      signing_public_jwk: { kty: "EC", crv: "P-256", x: "A".repeat(43), y: "B".repeat(43) },
      agreement_public_jwk: { kty: "EC", crv: "P-256", x: "C".repeat(43), y: "D".repeat(43) },
    }),
  }));
  if (startDenied.status !== 403) throw new Error("MISSING_COLLECTION_PERMISSION_NOT_DENIED");

  const revokedBetweenSteps = makeHarness();
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const startedResponse = await revokedBetweenSteps.handler(new Request("https://gateway.test/enrolment/start", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID, study_id: STUDY_ID,
      fieldwork_authorization_id: AUTH_ID, assignment_id: ASSIGNMENT_ID,
      device_label: "Synthetic permission revocation device", platform: "pwa",
      signing_public_jwk: keys.signingPublicJwk,
      agreement_public_jwk: keys.agreementPublicJwk,
    }),
  }));
  if (startedResponse.status !== 201) throw new Error("PERMISSION_TEST_ENROLMENT_START_FAILED");
  const started = await startedResponse.json();
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, started.signed_envelope);
  revokedBetweenSteps.setCollectionPermission(false);
  const verified = await revokedBetweenSteps.handler(new Request("https://gateway.test/enrolment/verify", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: started.challenge_id,
      nonce: started.signed_envelope.nonce,
      signature,
    }),
  }));
  if (verified.status !== 403 || revokedBetweenSteps.completionCalls !== 0) {
    throw new Error("PERMISSION_REMOVAL_BETWEEN_ENROLMENT_STEPS_NOT_ENFORCED");
  }
});


const SYNC_DEVICE_ID = "e3000000-0000-4000-8000-000000000001";
const SYNC_INTERVIEW_ID = "e3000000-0000-4000-8000-000000000002";
const SYNC_BATCH_ID = "e3000000-0000-4000-8000-000000000003";
const SYNC_CHALLENGE_ID = "e3000000-0000-4000-8000-000000000004";

function makeSyncHarness(keys: Awaited<ReturnType<typeof generateResearchDeviceKeyPairs>>) {
  let permission = true;
  let deviceStatus = "active";
  let deviceKeyVersion = 1;
  let challenge: Record<string, any> | null = null;
  let batch: Record<string, any> | null = null;
  let acceptedCalls = 0;
  let signingFingerprint = "";
  const userClient = {
    auth: { async getUser() { return { data: { user: { id: USER_ID } }, error: null }; } },
    async rpc(name: string, args: Record<string, unknown>) {
      if (name !== "has_vdc_permission" || args.p_permission_code !== "collect_research"
        || args.p_vdc_id !== VDC_ID) throw new Error("UNEXPECTED_PERMISSION_RPC");
      return { data: permission, error: null };
    },
  };
  const serviceClient = {
    from(table: string) {
      const filters: Array<[string, unknown]> = [];
      return {
        select() { return this; },
        eq(field: string, value: unknown) { filters.push([field, value]); return this; },
        maybeSingle() {
          const row = table === "research_device_sync_challenges" ? challenge
            : table === "research_device_registrations" ? {
              id: SYNC_DEVICE_ID, vdc_id: VDC_ID, user_id: USER_ID, status: deviceStatus, key_version: deviceKeyVersion,
              proof_signing_public_key_jwk: keys.signingPublicJwk,
              proof_signing_fingerprint: signingFingerprint,
            }
            : table === "research_device_sync_batches" ? batch : null;
          const match = row && filters.every(([field, value]) => row[field] === value);
          return Promise.resolve({ data: match ? row : null, error: null });
        },
      };
    },
    async rpc(name: string, args: Record<string, any>) {
      if (name === "research_issue_device_sync_challenge") {
        const nonceHex = String(args.p_nonce).replace(/^\\x/, "");
        const nonceBytes = Uint8Array.from(nonceHex.match(/.{2}/g)!, (x) => Number.parseInt(x, 16));
        const nonceDigest = new Uint8Array(await crypto.subtle.digest("SHA-256", nonceBytes));
        const toHex = (v: Uint8Array) => Array.from(v, (x) => x.toString(16).padStart(2, "0")).join("");
        const now = new Date().toISOString();
        challenge = {
          id: SYNC_CHALLENGE_ID, vdc_id: VDC_ID, user_id: USER_ID, key_version: 1,
          device_registration_id: SYNC_DEVICE_ID, assignment_id: ASSIGNMENT_ID,
          study_id: STUDY_ID, interview_id: SYNC_INTERVIEW_ID, expected_revision: 1,
          batch_id: SYNC_BATCH_ID, nonce_sha256: "\\x" + toHex(nonceDigest),
          payload_sha256: args.p_payload_sha256, created_at: now,
          expires_at: args.p_expires_at, consumed_at: null,
        };
        signingFingerprint = await researchPublicKeyFingerprint(crypto, keys.signingPublicJwk);
        return { data: [{ challenge_id: SYNC_CHALLENGE_ID, issued_at: now }], error: null };
      }
      if (name === "research_accept_device_sync_batch") {
        acceptedCalls += 1;
        if (batch) return { data: { ...batch.receipt_data, idempotent_retry: true }, error: null };
        const receipt = {
          receipt_version: 1, challenge_id: SYNC_CHALLENGE_ID, batch_id: SYNC_BATCH_ID,
          interview_id: SYNC_INTERVIEW_ID, device_id: SYNC_DEVICE_ID, saved_count: 1,
          previous_revision: 1, new_revision: 2, status: "accepted",
          payload_sha256: String(challenge?.payload_sha256 ?? "").replace(/^\\x/, ""),
        };
        batch = {
          device_registration_id: SYNC_DEVICE_ID, user_id: USER_ID, batch_id: SYNC_BATCH_ID,
          payload_sha256: challenge?.payload_sha256, receipt_data: receipt,
        };
        if (challenge) challenge.consumed_at = new Date().toISOString();
        return { data: receipt, error: null };
      }
      throw new Error("UNEXPECTED_SYNC_RPC");
    },
  };
  const handler = createResearchDeviceGatewayHandler({
    createClientImpl: (_url: string, key: string) => key === "service-key" ? serviceClient : userClient,
    envReader: (name: string) => ({
      SUPABASE_URL: "https://example.supabase.co",
      SUPABASE_ANON_KEY: "anon-key",
      SUPABASE_SERVICE_ROLE_KEY: "service-key",
    } as Record<string, string>)[name],
    cryptoImpl: crypto,
  });
  return {
    handler,
    setPermission(value: boolean) { permission = value; },
    setDeviceStatus(value: string) { deviceStatus = value; },
    setDeviceKeyVersion(value: number) { deviceKeyVersion = value; },
    get acceptedCalls() { return acceptedCalls; },
  };
}

Deno.test("signed sync gateway accepts a valid P-256 batch and supports exact idempotent retry", async () => {
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const harness = makeSyncHarness(keys);
  const answers = [{ question_id: "question_1", answer_status: "answered", answer_value: true }];
  const issuedResponse = await harness.handler(new Request("https://gateway.test/sync/challenge", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID, device_id: SYNC_DEVICE_ID, interview_id: SYNC_INTERVIEW_ID,
      expected_revision: 1, batch_id: SYNC_BATCH_ID, answers,
    }),
  }));
  if (issuedResponse.status !== 201) throw new Error("SYNC_CHALLENGE_ISSUE_FAILED");
  const issued = await issuedResponse.json();
  const envelope = issued.signed_envelope;
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, envelope);
  const acceptBody = {
    challenge_id: issued.challenge_id, nonce: envelope.nonce, signature, answers,
  };
  const accepted = await harness.handler(new Request("https://gateway.test/sync/accept", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify(acceptBody),
  }));
  const receipt = await accepted.json();
  if (accepted.status !== 200 || receipt.status !== "accepted" || receipt.saved_count !== 1) {
    throw new Error("SIGNED_SYNC_BATCH_NOT_ACCEPTED");
  }
  const verifiedReceiptResponse = await harness.handler(new Request("https://gateway.test/sync/receipt/verify", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({ device_id: SYNC_DEVICE_ID, batch_id: SYNC_BATCH_ID }),
  }));
  const verifiedReceipt = await verifiedReceiptResponse.json();
  if (verifiedReceiptResponse.status !== 200 || verifiedReceipt.status !== "verified"
    || verifiedReceipt.receipt.batch_id !== SYNC_BATCH_ID) {
    throw new Error("AUTHORITATIVE_SYNC_RECEIPT_VERIFICATION_FAILED");
  }
  const retry = await harness.handler(new Request("https://gateway.test/sync/accept", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify(acceptBody),
  }));
  const retryReceipt = await retry.json();
  if (retry.status !== 200 || retryReceipt.idempotent_retry !== true || harness.acceptedCalls !== 2) {
    throw new Error("EXACT_SYNC_RETRY_NOT_IDEMPOTENT");
  }
});

Deno.test("signed sync gateway rejects changed payload and revoked collection permission", async () => {
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const harness = makeSyncHarness(keys);
  const answers = [{ question_id: "question_1", answer_status: "answered", answer_value: true }];
  const issuedResponse = await harness.handler(new Request("https://gateway.test/sync/challenge", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID, device_id: SYNC_DEVICE_ID, interview_id: SYNC_INTERVIEW_ID,
      expected_revision: 1, batch_id: SYNC_BATCH_ID, answers,
    }),
  }));
  const issued = await issuedResponse.json();
  const envelope = issued.signed_envelope;
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, envelope);
  const changed = await harness.handler(new Request("https://gateway.test/sync/accept", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: issued.challenge_id, nonce: envelope.nonce, signature,
      answers: [{ question_id: "question_1", answer_status: "answered", answer_value: false }],
    }),
  }));
  if (changed.status !== 400 || harness.acceptedCalls !== 0) {
    throw new Error("ALTERED_SYNC_PAYLOAD_NOT_REJECTED");
  }
  harness.setPermission(false);
  const denied = await harness.handler(new Request("https://gateway.test/sync/accept", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: issued.challenge_id, nonce: envelope.nonce, signature, answers,
    }),
  }));
  if (denied.status !== 403 || harness.acceptedCalls !== 0) {
    throw new Error("REVOKED_COLLECTION_PERMISSION_DID_NOT_BLOCK_SYNC");
  }
});






Deno.test("key rotation gateway binds successor proof and leaves the active key unchanged", async () => {
  const harness = makeHarness({
    initialDevice: {
      id: DEVICE_ID, vdc_id: VDC_ID, user_id: USER_ID, status: "active", key_version: 1,
    },
  });
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const start = await harness.handler(new Request("https://gateway.test/key-rotation/start", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      device_id: DEVICE_ID,
      expected_active_key_version: 1,
      signing_public_jwk: keys.signingPublicJwk,
      agreement_public_jwk: keys.agreementPublicJwk,
    }),
  }));
  if (start.status !== 201) throw new Error("KEY_ROTATION_START_FAILED:" + await start.text());
  const started = await start.json();
  if (started.key_version !== 2
    || started.signed_envelope.previous_key_version !== 1
    || started.signed_envelope.key_version !== 2) {
    throw new Error("KEY_ROTATION_VERSION_BINDING_MISSING");
  }
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, started.signed_envelope);
  const verified = await harness.handler(new Request("https://gateway.test/key-rotation/verify", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: started.challenge_id,
      nonce: started.signed_envelope.nonce,
      signature,
    }),
  }));
  if (verified.status !== 200) throw new Error("KEY_ROTATION_PROOF_FAILED:" + await verified.text());
  const result = await verified.json();
  if (result.status !== "pending_approval" || harness.rotationCompletionCalls !== 1
    || harness.device?.key_version !== 1
    || harness.rotationKeyVersion?.status !== "pending_approval") {
    throw new Error("KEY_ROTATION_ACTIVATED_BEFORE_APPROVAL_OR_MIGRATION");
  }
});

Deno.test("key rotation gateway rejects active-version drift after challenge issuance", async () => {
  const harness = makeHarness({
    initialDevice: {
      id: DEVICE_ID, vdc_id: VDC_ID, user_id: USER_ID, status: "active", key_version: 1,
    },
  });
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const start = await harness.handler(new Request("https://gateway.test/key-rotation/start", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      device_id: DEVICE_ID, expected_active_key_version: 1,
      signing_public_jwk: keys.signingPublicJwk, agreement_public_jwk: keys.agreementPublicJwk,
    }),
  }));
  if (start.status !== 201) throw new Error("KEY_ROTATION_START_FAILED");
  const started = await start.json();
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, started.signed_envelope);
  harness.setDeviceKeyVersion(2);
  const denied = await harness.handler(new Request("https://gateway.test/key-rotation/verify", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: started.challenge_id, nonce: started.signed_envelope.nonce, signature,
    }),
  }));
  if (denied.status !== 400 || harness.rotationCompletionCalls !== 0
    || harness.rotationKeyVersion?.status !== "pending_proof") {
    throw new Error("KEY_ROTATION_ACTIVE_VERSION_DRIFT_WAS_NOT_REJECTED");
  }
});

Deno.test("signed sync gateway rejects a device key-version change after challenge issuance", async () => {
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const harness = makeSyncHarness(keys);
  const answers = [{ question_id: "question_1", answer_status: "answered", answer_value: true }];
  const issuedResponse = await harness.handler(new Request("https://gateway.test/sync/challenge", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID, device_id: SYNC_DEVICE_ID, interview_id: SYNC_INTERVIEW_ID,
      expected_revision: 1, batch_id: SYNC_BATCH_ID, answers,
    }),
  }));
  if (issuedResponse.status !== 201) throw new Error("SYNC_CHALLENGE_ISSUE_FAILED");
  const issued = await issuedResponse.json();
  const envelope = issued.signed_envelope;
  if (envelope.key_version !== 1) throw new Error("SYNC_CHALLENGE_KEY_VERSION_NOT_BOUND");
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, envelope);

  harness.setDeviceKeyVersion(2);
  const denied = await harness.handler(new Request("https://gateway.test/sync/accept", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: issued.challenge_id, nonce: envelope.nonce, signature, answers,
    }),
  }));
  if (denied.status !== 403 || harness.acceptedCalls !== 0) {
    throw new Error("KEY_VERSION_CHANGED_AFTER_CHALLENGE_WAS_ALLOWED");
  }
});

Deno.test("signed sync gateway rechecks device revocation between challenge and acceptance", async () => {
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const harness = makeSyncHarness(keys);
  const answers = [{ question_id: "question_1", answer_status: "answered", answer_value: true }];
  const issuedResponse = await harness.handler(new Request("https://gateway.test/sync/challenge", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      vdc_id: VDC_ID, device_id: SYNC_DEVICE_ID, interview_id: SYNC_INTERVIEW_ID,
      expected_revision: 1, batch_id: SYNC_BATCH_ID, answers,
    }),
  }));
  if (issuedResponse.status !== 201) throw new Error("SYNC_CHALLENGE_ISSUE_FAILED");
  const issued = await issuedResponse.json();
  const envelope = issued.signed_envelope;
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, envelope);

  harness.setDeviceStatus("revoked");
  const denied = await harness.handler(new Request("https://gateway.test/sync/accept", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: issued.challenge_id, nonce: envelope.nonce, signature, answers,
    }),
  }));
  if (denied.status !== 403 || harness.acceptedCalls !== 0) {
    throw new Error("REVOKED_DEVICE_WAS_ALLOWED_TO_SYNC");
  }
});


Deno.test("key rotation activation requires verified manifest and independent approval", async () => {
  const harness = makeHarness({ initialDevice: {
    id: DEVICE_ID, vdc_id: VDC_ID, user_id: USER_ID, status: "active", key_version: 1,
  } });
  const keys = await generateResearchDeviceKeyPairs(crypto);
  const start = await harness.handler(new Request("https://gateway.test/key-rotation/start", {
    method: "POST", headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({ device_id: DEVICE_ID, expected_active_key_version: 1,
      signing_public_jwk: keys.signingPublicJwk, agreement_public_jwk: keys.agreementPublicJwk }),
  }));
  if (start.status !== 201) throw new Error("KEY_ROTATION_START_FAILED");
  const issued = await start.json();
  const proof = await signResearchP256Proof(crypto, keys.signingPrivateKey, issued.signed_envelope);
  const verified = await harness.handler(new Request("https://gateway.test/key-rotation/verify", {
    method: "POST", headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({ challenge_id: issued.challenge_id, nonce: issued.signed_envelope.nonce, signature: proof }),
  }));
  if (verified.status !== 200) throw new Error("KEY_ROTATION_PROOF_FAILED");

  const payload = {
    protocol: "torro-bah-research-device-key-migration-v1", purpose: "offline_queue_key_migration",
    migration_id: "0123456789abcdef0123456789abcdef", user_id: USER_ID, vdc_id: VDC_ID,
    device_registration_id: DEVICE_ID, challenge_id: issued.challenge_id,
    previous_key_version: 1, successor_key_version: 2, migrated_item_count: 0,
    source_ciphertext_sha256: "a".repeat(64), target_ciphertext_sha256: "b".repeat(64),
  };
  const digestBytes = new Uint8Array(await crypto.subtle.digest("SHA-256",
    new TextEncoder().encode(canonicalizeResearchEnvelope(payload))));
  const digest = Array.from(digestBytes, b => b.toString(16).padStart(2, "0")).join("");
  const manifest = { ...payload, manifest_digest: digest };
  const envelope = {
    protocol: "torro-bah-research-device-key-activation-v1", purpose: "activate_migrated_device_key",
    user_id: USER_ID, vdc_id: VDC_ID, device_registration_id: DEVICE_ID,
    challenge_id: issued.challenge_id, previous_key_version: 1, successor_key_version: 2,
    migration_id: payload.migration_id, manifest_digest: digest, migrated_item_count: 0,
    source_ciphertext_sha256: payload.source_ciphertext_sha256,
    target_ciphertext_sha256: payload.target_ciphertext_sha256,
  };
  const activationSignature = await signResearchP256Proof(crypto, keys.signingPrivateKey, envelope);
  const request = () => new Request("https://gateway.test/key-rotation/activate", {
    method: "POST", headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({ device_id: DEVICE_ID, challenge_id: issued.challenge_id,
      manifest, signature: activationSignature }),
  });
  const denied = await harness.handler(request());
  if (denied.status !== 403 || harness.activationCalls !== 0 || harness.device?.key_version !== 1) {
    throw new Error("UNAPPROVED_SUCCESSOR_KEY_ACTIVATED");
  }
  harness.approveRotation();
  const invalidSignature = await harness.handler(new Request("https://gateway.test/key-rotation/activate", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      device_id: DEVICE_ID, challenge_id: issued.challenge_id, manifest,
      signature: (activationSignature.startsWith("A") ? "B" : "A") + activationSignature.slice(1),
    }),
  }));
  if (invalidSignature.status !== 400 || Number(harness.activationCalls) !== 0
    || Number(harness.device?.key_version) !== 1) {
    throw new Error("INVALID_SUCCESSOR_SIGNATURE_REACHED_ACTIVATION_RPC");
  }
  const activated = await harness.handler(request());
  if (activated.status !== 200 || Number(harness.activationCalls) !== 1 || Number(harness.device?.key_version) !== 2) {
    throw new Error("APPROVED_SUCCESSOR_KEY_ACTIVATION_FAILED:" + await activated.text());
  }
  const replay = await harness.handler(request());
  if (replay.status !== 200 || Number(harness.activationCalls) !== 2
    || Number(harness.device?.key_version) !== 2) {
    throw new Error("LOST_ACTIVATION_RECEIPT_RETRY_NOT_IDEMPOTENT");
  }
});


Deno.test("key retirement verification requires the owner's old key retired and successor active", async () => {
  let oldStatus = "retired";
  const deviceId = "e3000000-0000-4000-8000-000000000021";
  const userClient = {
    auth: { async getUser() { return { data: { user: { id: USER_ID } }, error: null }; } },
  };
  const keyRows = [
    { device_registration_id: deviceId, user_id: USER_ID, key_version: 1, status: "retired" },
    { device_registration_id: deviceId, user_id: USER_ID, key_version: 2, status: "active" },
  ];
  const serviceClient = {
    from(table: string) {
      const filters: Array<[string, unknown]> = [];
      return {
        select() { return this; },
        eq(field: string, value: unknown) { filters.push([field, value]); return this; },
        maybeSingle() {
          const rows: Array<Record<string, unknown>> = table === "research_device_registrations"
            ? [{ id: deviceId, user_id: USER_ID, status: "active", key_version: 2 }]
            : table === "research_device_key_versions"
            ? keyRows.map((row) => ({ ...row, status: row.key_version === 1 ? oldStatus : row.status }))
            : [];
          const row = rows.find((candidate) =>
            filters.every(([field, value]) => candidate[field] === value));
          return Promise.resolve({ data: row ?? null, error: null });
        },
      };
    },
  };
  const handler = createResearchDeviceGatewayHandler({
    createClientImpl: (_url: string, key: string) => key === "service-key" ? serviceClient : userClient,
    envReader: (name: string) => ({
      SUPABASE_URL: "https://example.supabase.co",
      SUPABASE_ANON_KEY: "anon-key",
      SUPABASE_SERVICE_ROLE_KEY: "service-key",
    } as Record<string, string>)[name],
    cryptoImpl: crypto,
  });
  const request = () => new Request("https://gateway.test/key-rotation/retirement/verify", {
    method: "POST",
    headers: { authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({ device_id: deviceId, old_key_version: 1, successor_key_version: 2 }),
  });
  const verified = await handler(request());
  const receipt = await verified.json();
  if (verified.status !== 200 || receipt.status !== "retired"
    || receipt.retired_key_version !== 1 || receipt.active_key_version !== 2) {
    throw new Error("SERVER_KEY_RETIREMENT_STATE_NOT_VERIFIED");
  }
  oldStatus = "active";
  const denied = await handler(request());
  if (denied.status !== 409) throw new Error("UNRETIRED_OLD_KEY_NOT_BLOCKED");
});

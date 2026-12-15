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
        || args.requested_permission !== "collect_research"
        || args.target_vdc_id !== VDC_ID) throw new Error("UNEXPECTED_PERMISSION_RPC");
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
      RESEARCH_DEVICE_ENROLMENT_ALLOWED_ORIGIN: "https://research.test",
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
    headers: { origin: "https://research.test", authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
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
  if (start.headers.get("access-control-allow-origin") !== "https://research.test") {
    throw new Error("ALLOWED_ORIGIN_HEADER_MISSING");
  }
  const started = await start.json();
  const fingerprint = await researchPublicKeyFingerprint(crypto, keys.signingPublicJwk);
  if (fingerprint !== harness.challenge?.signing_fingerprint) {
    throw new Error("SIGNING_FINGERPRINT_NOT_BOUND");
  }
  const signature = await signResearchP256Proof(crypto, keys.signingPrivateKey, started.signed_envelope);
  const verified = await harness.handler(new Request("https://gateway.test/enrolment/verify", {
    method: "POST",
    headers: { origin: "https://research.test", authorization: "Bearer synthetic-user-token", "content-type": "application/json" },
    body: JSON.stringify({
      challenge_id: started.challenge_id,
      nonce: started.signed_envelope.nonce,
      signature,
    }),
  }));
  if (verified.status !== 200) throw new Error("VERIFY_FAILED:" + await verified.text());
  if (verified.headers.get("access-control-allow-origin") !== "https://research.test") {
    throw new Error("VERIFY_ALLOWED_ORIGIN_HEADER_MISSING");
  }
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

Deno.test("gateway allows only the configured browser origin and rejects wildcard CORS", async () => {
  const harness = makeHarness();
  const preflight = await harness.handler(new Request("https://gateway.test/enrolment/start", {
    method: "OPTIONS",
    headers: { origin: "https://research.test" },
  }));
  if (preflight.status !== 204
    || preflight.headers.get("access-control-allow-origin") !== "https://research.test"
    || preflight.headers.get("access-control-allow-origin") === "*"
    || preflight.headers.get("vary") !== "Origin") {
    throw new Error("ALLOWED_ORIGIN_PREFLIGHT_INVALID");
  }

  const denied = await harness.handler(new Request("https://gateway.test/enrolment/start", {
    method: "POST",
    headers: {
      origin: "https://evil.test",
      authorization: "Bearer synthetic-user-token",
      "content-type": "application/json",
    },
    body: "{}",
  }));
  if (denied.status !== 403
    || denied.headers.get("access-control-allow-origin") !== null
    || await denied.text() !== JSON.stringify({ error: "ORIGIN_NOT_ALLOWED" })
    || harness.challenge !== null) {
    throw new Error("UNTRUSTED_ORIGIN_WAS_NOT_REJECTED");
  }
});


Deno.test("offline queue encryption binds ciphertext to the exact item context", async () => {
  const {
    createResearchQueueEncryptionKey,
    encryptResearchQueueItem,
    decryptResearchQueueItem,
  } = await import("../_shared/research-device-crypto.mjs");
  const key = await createResearchQueueEncryptionKey(crypto);
  const context = {
    user_id: USER_ID,
    vdc_id: VDC_ID,
    study_id: STUDY_ID,
    assignment_id: ASSIGNMENT_ID,
    device_id: DEVICE_ID,
    queue_item_id: "queue-item-001",
    schema_version: 1,
    key_version: 1,
  };
  const plaintext = JSON.stringify({ answer: "synthetic-only" });
  const encrypted = await encryptResearchQueueItem(crypto, key, plaintext, context);
  const decrypted = await decryptResearchQueueItem(crypto, key, encrypted, context);
  if (new TextDecoder().decode(decrypted) !== plaintext) {
    throw new Error("QUEUE_ENCRYPTION_ROUND_TRIP_FAILED");
  }

  let contextRejected = false;
  try {
    await decryptResearchQueueItem(crypto, key, encrypted, {
      ...context,
      queue_item_id: "queue-item-002",
    });
  } catch {
    contextRejected = true;
  }
  if (!contextRejected) throw new Error("QUEUE_CONTEXT_SUBSTITUTION_ACCEPTED");

  const altered = {
    ...encrypted,
    ciphertext: (encrypted.ciphertext[0] === "A" ? "B" : "A")
      + encrypted.ciphertext.slice(1),
  };
  let tamperRejected = false;
  try {
    await decryptResearchQueueItem(crypto, key, altered, context);
  } catch {
    tamperRejected = true;
  }
  if (!tamperRejected) throw new Error("ALTERED_QUEUE_CIPHERTEXT_ACCEPTED");
});

Deno.test("offline queue key agreement derives matching non-extractable keys", async () => {
  const {
    deriveResearchQueueEncryptionKey,
    encryptResearchQueueItem,
    decryptResearchQueueItem,
  } = await import("../_shared/research-device-crypto.mjs");
  const deviceA = await generateResearchDeviceKeyPairs(crypto);
  const deviceB = await generateResearchDeviceKeyPairs(crypto);
  const salt = crypto.getRandomValues(new Uint8Array(32));
  const context = {
    user_id: USER_ID,
    vdc_id: VDC_ID,
    study_id: STUDY_ID,
    assignment_id: ASSIGNMENT_ID,
    device_id: DEVICE_ID,
    queue_item_id: "shared-queue-key",
    schema_version: 1,
    key_version: 3,
  };
  const keyA = await deriveResearchQueueEncryptionKey(
    crypto, deviceA.agreementPrivateKey, deviceB.agreementPublicJwk, salt, context,
  );
  const keyB = await deriveResearchQueueEncryptionKey(
    crypto, deviceB.agreementPrivateKey, deviceA.agreementPublicJwk, salt, context,
  );
  if (keyA.extractable !== false || keyB.extractable !== false) {
    throw new Error("DERIVED_QUEUE_KEY_MUST_BE_NONEXTRACTABLE");
  }
  const encrypted = await encryptResearchQueueItem(
    crypto, keyA, "synthetic shared-key proof", context,
  );
  const decrypted = await decryptResearchQueueItem(crypto, keyB, encrypted, context);
  if (new TextDecoder().decode(decrypted) !== "synthetic shared-key proof") {
    throw new Error("ECDH_QUEUE_KEY_AGREEMENT_FAILED");
  }
});


Deno.test("offline queue key derivation is isolated by VDC and key version", async () => {
  const {
    deriveResearchQueueEncryptionKey,
    encryptResearchQueueItem,
    decryptResearchQueueItem,
  } = await import("../_shared/research-device-crypto.mjs");
  const deviceA = await generateResearchDeviceKeyPairs(crypto);
  const deviceB = await generateResearchDeviceKeyPairs(crypto);
  const salt = crypto.getRandomValues(new Uint8Array(32));
  const context = {
    user_id: USER_ID,
    vdc_id: VDC_ID,
    study_id: STUDY_ID,
    assignment_id: ASSIGNMENT_ID,
    device_id: DEVICE_ID,
    queue_item_id: "scope-isolation-check",
    schema_version: 1,
    key_version: 4,
  };
  const keyA = await deriveResearchQueueEncryptionKey(
    crypto, deviceA.agreementPrivateKey, deviceB.agreementPublicJwk, salt, context,
  );
  const peerKey = await deriveResearchQueueEncryptionKey(
    crypto, deviceB.agreementPrivateKey, deviceA.agreementPublicJwk, salt, context,
  );
  const wrongVdcKey = await deriveResearchQueueEncryptionKey(
    crypto, deviceB.agreementPrivateKey, deviceA.agreementPublicJwk, salt,
    { ...context, vdc_id: "30000000-0000-4000-8000-000000000003" },
  );
  const wrongVersionKey = await deriveResearchQueueEncryptionKey(
    crypto, deviceB.agreementPrivateKey, deviceA.agreementPublicJwk, salt,
    { ...context, key_version: 5 },
  );
  const encrypted = await encryptResearchQueueItem(
    crypto, keyA, "synthetic VDC-scoped payload", context,
  );
  for (const candidate of [wrongVdcKey, wrongVersionKey]) {
    let rejected = false;
    try {
      await decryptResearchQueueItem(crypto, candidate, encrypted, context);
    } catch {
      rejected = true;
    }
    if (!rejected) throw new Error("CROSS_SCOPE_OR_KEY_VERSION_DECRYPTION_ACCEPTED");
  }
  const decrypted = await decryptResearchQueueItem(crypto, peerKey, encrypted, context);
  if (new TextDecoder().decode(decrypted) !== "synthetic VDC-scoped payload") {
    throw new Error("MATCHING_SCOPE_PEER_DECRYPTION_FAILED");
  }
});

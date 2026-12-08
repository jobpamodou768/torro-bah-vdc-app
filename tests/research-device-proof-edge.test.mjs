import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { readFile } from "node:fs/promises";
import { fingerprintP256PublicKey, verifyP256ChallengeProof } from "../supabase/functions/_shared/device-proof-crypto.mjs";

const encoder = new TextEncoder();
const toBase64Url = bytes => Buffer.from(bytes).toString("base64url");

test("public-key fingerprints are derived deterministically from public JWK coordinates", async () => {
  const pair = await webcrypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]
  );
  const publicJwk = await webcrypto.subtle.exportKey("jwk", pair.publicKey);
  const first = await fingerprintP256PublicKey(publicJwk);
  const second = await fingerprintP256PublicKey(publicJwk);
  assert.match(first, /^[a-f0-9]{64}$/);
  assert.equal(first, second);
  await assert.rejects(
    fingerprintP256PublicKey(await webcrypto.subtle.exportKey("jwk", pair.privateKey)),
    /INVALID_PUBLIC_KEY_JWK/
  );
});

test("P-256 device proof accepts a valid signature over the exact challenge", async () => {
  const pair = await webcrypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]
  );
  const publicJwk = await webcrypto.subtle.exportKey("jwk", pair.publicKey);
  const challenge = "synthetic-one-time-device-challenge-0001";
  const signature = await webcrypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" }, pair.privateKey, encoder.encode(challenge)
  );
  assert.equal(await verifyP256ChallengeProof(publicJwk, challenge, toBase64Url(signature)), true);
});

test("P-256 device proof rejects a changed challenge", async () => {
  const pair = await webcrypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]
  );
  const publicJwk = await webcrypto.subtle.exportKey("jwk", pair.publicKey);
  const signature = await webcrypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" }, pair.privateKey, encoder.encode("original-challenge-value-0001")
  );
  assert.equal(await verifyP256ChallengeProof(publicJwk, "different-synthetic-device-challenge-0001", toBase64Url(signature)), false);
});

test("P-256 device proof rejects private JWK material and malformed signatures", async () => {
  const pair = await webcrypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]
  );
  const publicJwk = await webcrypto.subtle.exportKey("jwk", pair.publicKey);
  const privateJwk = await webcrypto.subtle.exportKey("jwk", pair.privateKey);
  await assert.rejects(
    verifyP256ChallengeProof(privateJwk, "synthetic-device-challenge-value-0001", "A".repeat(86)),
    /INVALID_DEVICE_PROOF_INPUT/
  );
  await assert.rejects(
    verifyP256ChallengeProof(publicJwk, "synthetic-device-challenge-value-0001", "not-a-signature"),
    /INVALID_ECDSA_SIGNATURE_LENGTH/
  );
});

test("Edge verifier authenticates the user, binds challenge and device, and calls only service RPCs", async () => {
  const source = await readFile(new URL("../supabase/functions/research-device-proof/index.ts", import.meta.url), "utf8");
  assert.match(source, /auth\.getUser\(\)/);
  assert.match(source, /challenge\.user_id !== actor\.id/);
  assert.match(source, /device\.user_id !== actor\.id/);
  assert.match(source, /challenge\.key_fingerprint !== device\.public_key_fingerprint/);
  assert.match(source, /fingerprintP256PublicKey\(device\.public_key_jwk\)/);
  assert.match(source, /fingerprintP256PublicKey\(device\.proof_signing_public_key_jwk\)/);
  assert.match(source, /research_fail_device_proof/);
  assert.match(source, /research_complete_device_proof/);
  assert.doesNotMatch(source, /console\.(log|error|warn)\s*\(/);
  assert.doesNotMatch(source, /SUPABASE_SERVICE_ROLE_KEY\s*\)/);
});

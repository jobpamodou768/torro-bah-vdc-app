import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import {
  canonicalizeResearchEnvelope,
  encodeResearchSignatureBase64Url,
  researchPublicKeyFingerprint,
  validateP256PublicJwk,
  verifyResearchP256Proof,
} from "../supabase/functions/_shared/research-device-crypto.mjs";

const cryptoImpl = webcrypto;

async function signedFixture(envelope) {
  const pair = await cryptoImpl.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  );
  const publicJwk = await cryptoImpl.subtle.exportKey("jwk", pair.publicKey);
  const fingerprint = await researchPublicKeyFingerprint(cryptoImpl, publicJwk);
  const bytes = new TextEncoder().encode(canonicalizeResearchEnvelope(envelope));
  const signature = await cryptoImpl.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    pair.privateKey,
    bytes,
  );
  return {
    publicJwk,
    fingerprint,
    signatureBase64Url: encodeResearchSignatureBase64Url(new Uint8Array(signature)),
  };
}

test("canonical envelope sorts object keys recursively and preserves array order", () => {
  assert.equal(
    canonicalizeResearchEnvelope({ z: 1, nested: { b: 2, a: 1 }, a: [3, 2] }),
    '{"a":[3,2],"nested":{"a":1,"b":2},"z":1}',
  );
});

test("canonical envelope rejects undefined, non-finite and unsafe integer values", () => {
  assert.throws(() => canonicalizeResearchEnvelope({ x: undefined }), /UNDEFINED/);
  assert.throws(() => canonicalizeResearchEnvelope({ x: Number.NaN }), /NONFINITE/);
  assert.throws(() => canonicalizeResearchEnvelope({ x: Number.MAX_SAFE_INTEGER + 1 }), /UNSAFE/);
});

test("P-256 proof verifies against exact canonical envelope and key fingerprint", async () => {
  const envelope = {
    protocol: "torro-bah-research-device-proof-v1",
    purpose: "device_enrolment",
    challenge_id: "synthetic-challenge",
    nonce: "synthetic-one-time-nonce",
    user_id: "synthetic-user",
    vdc_id: "synthetic-vdc",
    issued_at: "2026-12-11T12:00:00.000Z",
  };
  const fixture = await signedFixture(envelope);
  const result = await verifyResearchP256Proof({
    cryptoImpl,
    publicJwk: fixture.publicJwk,
    expectedFingerprint: fixture.fingerprint,
    signatureBase64Url: fixture.signatureBase64Url,
    signedEnvelope: envelope,
  });
  assert.equal(result.verified, true);
  assert.equal(result.publicKeyFingerprint, fixture.fingerprint);
});

test("proof rejects a modified envelope", async () => {
  const envelope = { purpose: "device_enrolment", challenge_id: "one", vdc_id: "vdc-a" };
  const fixture = await signedFixture(envelope);
  await assert.rejects(
    verifyResearchP256Proof({
      cryptoImpl,
      publicJwk: fixture.publicJwk,
      expectedFingerprint: fixture.fingerprint,
      signatureBase64Url: fixture.signatureBase64Url,
      signedEnvelope: { ...envelope, vdc_id: "vdc-b" },
    }),
    /SIGNATURE_INVALID/,
  );
});

test("proof rejects a fingerprint mismatch before signature acceptance", async () => {
  const envelope = { purpose: "device_enrolment", challenge_id: "one" };
  const fixture = await signedFixture(envelope);
  await assert.rejects(
    verifyResearchP256Proof({
      cryptoImpl,
      publicJwk: fixture.publicJwk,
      expectedFingerprint: "0".repeat(64),
      signatureBase64Url: fixture.signatureBase64Url,
      signedEnvelope: envelope,
    }),
    /FINGERPRINT_MISMATCH/,
  );
});

test("public JWK rejects private material and unexpected fields", async () => {
  const pair = await cryptoImpl.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  );
  const privateJwk = await cryptoImpl.subtle.exportKey("jwk", pair.privateKey);
  assert.throws(() => validateP256PublicJwk(privateJwk), /UNEXPECTED_FIELD/);
});

test("proof rejects malformed signature encoding and malformed public coordinates", async () => {
  const envelope = { purpose: "device_enrolment", challenge_id: "one" };
  const fixture = await signedFixture(envelope);
  await assert.rejects(
    verifyResearchP256Proof({
      cryptoImpl,
      publicJwk: fixture.publicJwk,
      expectedFingerprint: fixture.fingerprint,
      signatureBase64Url: "not-a-valid-64-byte-signature",
      signedEnvelope: envelope,
    }),
    /SIGNATURE_FORMAT_INVALID/,
  );
  assert.throws(
    () => validateP256PublicJwk({ kty: "EC", crv: "P-256", x: "AA", y: "AA" }),
    /COORDINATES_INVALID/,
  );
});

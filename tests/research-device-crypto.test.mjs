import test from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import {
  canonicalizeResearchEnvelope,
  createResearchQueueEncryptionKey,
  decryptResearchQueueItem,
  deriveResearchQueueEncryptionKey,
  encodeResearchSignatureBase64Url,
  encryptResearchQueueItem,
  generateResearchDeviceKeyPairs,
  researchPublicKeyFingerprint,
  signResearchP256Proof,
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
      signatureBase64Url: "AAAA",
      signedEnvelope: envelope,
    }),
    /SIGNATURE_FORMAT_INVALID/,
  );
  assert.throws(
    () => validateP256PublicJwk({ kty: "EC", crv: "P-256", x: "AA", y: "AA" }),
    /COORDINATES_INVALID/,
  );
});


test("device key generation keeps signing and agreement private keys non-extractable", async () => {
  const keys = await generateResearchDeviceKeyPairs(cryptoImpl);
  assert.equal(keys.signingPrivateKey.extractable, false);
  assert.equal(keys.agreementPrivateKey.extractable, false);
  assert.equal(keys.signingPrivateKey.algorithm.name, "ECDSA");
  assert.equal(keys.agreementPrivateKey.algorithm.name, "ECDH");
  assert.equal(keys.signingPublicJwk.crv, "P-256");
  assert.equal(keys.agreementPublicJwk.crv, "P-256");
  await assert.rejects(
    cryptoImpl.subtle.exportKey("pkcs8", keys.signingPrivateKey),
  );
  await assert.rejects(
    cryptoImpl.subtle.exportKey("pkcs8", keys.agreementPrivateKey),
  );
});

test("AES-256-GCM queue encryption binds ciphertext to VDC and assignment context", async () => {
  const key = await createResearchQueueEncryptionKey(cryptoImpl);
  const context = {
    user_id: "user-a",
    vdc_id: "vdc-a",
    study_id: "study-a",
    assignment_id: "assignment-a",
    device_id: "device-a",
    queue_item_id: "queue-a",
    schema_version: 1,
    key_version: 1,
  };
  const encrypted = await encryptResearchQueueItem(
    cryptoImpl, key, '{"synthetic":"record"}', context,
  );
  assert.equal(encrypted.algorithm, "AES-256-GCM");
  assert.equal(key.extractable, false);
  assert.equal(encrypted.iv.length > 0, true);
  assert.equal(
    new TextDecoder().decode(
      await decryptResearchQueueItem(cryptoImpl, key, encrypted, context),
    ),
    '{"synthetic":"record"}',
  );
  await assert.rejects(
    decryptResearchQueueItem(cryptoImpl, key, encrypted, { ...context, vdc_id: "vdc-b" }),
    /CONTEXT_MISMATCH/,
  );
  const tampered = { ...encrypted, ciphertext: encrypted.ciphertext.slice(0, -2) + "AA" };
  await assert.rejects(
    decryptResearchQueueItem(cryptoImpl, key, tampered, context),
  );
});

test("queue encryption refuses incomplete or invalid binding context", async () => {
  const key = await createResearchQueueEncryptionKey(cryptoImpl);
  await assert.rejects(
    encryptResearchQueueItem(cryptoImpl, key, "synthetic", { vdc_id: "vdc-a" }),
    /CONTEXT_INCOMPLETE/,
  );
});


test("HKDF derives a non-extractable queue key bound to device, VDC and assignment", async () => {
  const deviceKeys = await generateResearchDeviceKeyPairs(cryptoImpl);
  const salt = cryptoImpl.getRandomValues(new Uint8Array(32));
  const binding = {
    user_id: "user-a",
    vdc_id: "vdc-a",
    study_id: "study-a",
    assignment_id: "assignment-a",
    device_id: "device-a",
    schema_version: 1,
    key_version: 1,
  };
  const firstKey = await deriveResearchQueueEncryptionKey(
    cryptoImpl, deviceKeys.agreementPrivateKey, deviceKeys.agreementPublicJwk, salt, binding,
  );
  const restoredKey = await deriveResearchQueueEncryptionKey(
    cryptoImpl, deviceKeys.agreementPrivateKey, deviceKeys.agreementPublicJwk, salt, binding,
  );
  assert.equal(firstKey.extractable, false);
  assert.equal(restoredKey.extractable, false);
  const queueContext = { ...binding, queue_item_id: "record-001" };
  const encrypted = await encryptResearchQueueItem(
    cryptoImpl, firstKey, '{"synthetic":"offline"}', queueContext,
  );
  assert.equal(
    new TextDecoder().decode(
      await decryptResearchQueueItem(cryptoImpl, restoredKey, encrypted, queueContext),
    ),
    '{"synthetic":"offline"}',
  );

  const changedAssignmentKey = await deriveResearchQueueEncryptionKey(
    cryptoImpl,
    deviceKeys.agreementPrivateKey,
    deviceKeys.agreementPublicJwk,
    salt,
    { ...binding, assignment_id: "assignment-b" },
  );
  await assert.rejects(
    decryptResearchQueueItem(cryptoImpl, changedAssignmentKey, encrypted, queueContext),
  );
  const changedSalt = cryptoImpl.getRandomValues(new Uint8Array(32));
  const changedSaltKey = await deriveResearchQueueEncryptionKey(
    cryptoImpl, deviceKeys.agreementPrivateKey, deviceKeys.agreementPublicJwk,
    changedSalt, binding,
  );
  await assert.rejects(
    decryptResearchQueueItem(cryptoImpl, changedSaltKey, encrypted, queueContext),
  );
});


test("non-extractable device signing key creates a verifiable enrolment proof", async () => {
  const keys = await generateResearchDeviceKeyPairs(cryptoImpl);
  const envelope = {
    protocol: "torro-bah-research-device-proof-v1",
    purpose: "device_enrolment",
    challenge_id: "synthetic-signing-challenge",
    nonce: "synthetic-nonce",
    user_id: "synthetic-user",
    vdc_id: "synthetic-vdc",
  };
  const signatureBase64Url = await signResearchP256Proof(
    cryptoImpl, keys.signingPrivateKey, envelope,
  );
  const fingerprint = await researchPublicKeyFingerprint(
    cryptoImpl, keys.signingPublicJwk,
  );
  const result = await verifyResearchP256Proof({
    cryptoImpl,
    publicJwk: keys.signingPublicJwk,
    expectedFingerprint: fingerprint,
    signatureBase64Url,
    signedEnvelope: envelope,
  });
  assert.equal(result.verified, true);
  assert.equal(keys.signingPrivateKey.extractable, false);
});

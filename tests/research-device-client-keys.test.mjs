import test from "node:test";
import assert from "node:assert/strict";
import {
  generateResearchDeviceKeyMaterial,
  signResearchDeviceChallenge,
  createResearchDeviceEnrolmentPayload
} from "../research-client/device-keys.mjs";
import { verifyP256ChallengeProof, fingerprintP256PublicKey } from "../supabase/functions/_shared/device-proof-crypto.mjs";

test("PWA device key generation keeps private ECDH and ECDSA keys non-extractable", async () => {
  const keys = await generateResearchDeviceKeyMaterial();
  assert.equal(keys.encryptionPrivateKey.extractable, false);
  assert.equal(keys.signingPrivateKey.extractable, false);
  assert.equal(keys.assuranceLevel, "browser_non_hardware");
  assert.equal(keys.encryptionPublicKeyJwk.d, undefined);
  assert.equal(keys.signingPublicKeyJwk.d, undefined);
  assert.equal(keys.encryptionKeyFingerprint, await fingerprintP256PublicKey(keys.encryptionPublicKeyJwk));
  assert.equal(keys.signingKeyFingerprint, await fingerprintP256PublicKey(keys.signingPublicKeyJwk));
});

test("PWA device key signs the exact server challenge with a verifiable P-256 signature", async () => {
  const keys = await generateResearchDeviceKeyMaterial();
  const challenge = "synthetic-device-enrolment-challenge-0000000001";
  const signature = await signResearchDeviceChallenge(keys.signingPrivateKey, challenge);
  assert.equal(await verifyP256ChallengeProof(keys.signingPublicKeyJwk, challenge, signature), true);
  assert.equal(await verifyP256ChallengeProof(keys.signingPublicKeyJwk, challenge + "-tampered", signature), false);
});

test("PWA enrolment payload advertises browser assurance and public keys only", async () => {
  const keys = await generateResearchDeviceKeyMaterial();
  const payload = createResearchDeviceEnrolmentPayload(
    "a2020202-0202-4202-8202-a20202020202", "Synthetic test handset", keys
  );
  assert.equal(payload.p_platform, "pwa");
  assert.equal(payload.p_assurance_level, "browser_non_hardware");
  assert.equal(payload.p_public_key_jwk.d, undefined);
  assert.equal(payload.p_proof_signing_public_key_jwk.d, undefined);
  assert.equal(payload.p_public_key_fingerprint, keys.encryptionKeyFingerprint);
  assert.equal(payload.p_proof_signing_fingerprint, keys.signingKeyFingerprint);
});

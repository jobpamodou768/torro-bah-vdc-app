import { fingerprintP256PublicKey } from "../supabase/functions/_shared/device-proof-crypto.mjs";

const encoder = new TextEncoder();

function toBase64Url(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

export async function generateResearchDeviceKeyMaterial() {
  const [encryptionPair, signingPair] = await Promise.all([
    crypto.subtle.generateKey(
      { name: "ECDH", namedCurve: "P-256" }, false, ["deriveKey", "deriveBits"]
    ),
    crypto.subtle.generateKey(
      { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]
    )
  ]);

  const [encryptionPublicKeyJwk, signingPublicKeyJwk] = await Promise.all([
    crypto.subtle.exportKey("jwk", encryptionPair.publicKey),
    crypto.subtle.exportKey("jwk", signingPair.publicKey)
  ]);
  const [encryptionKeyFingerprint, signingKeyFingerprint] = await Promise.all([
    fingerprintP256PublicKey(encryptionPublicKeyJwk),
    fingerprintP256PublicKey(signingPublicKeyJwk)
  ]);

  return {
    platform: "pwa",
    assuranceLevel: "browser_non_hardware",
    encryptionPublicKeyJwk,
    signingPublicKeyJwk,
    encryptionKeyFingerprint,
    signingKeyFingerprint,
    encryptionPrivateKey: encryptionPair.privateKey,
    signingPrivateKey: signingPair.privateKey
  };
}

export async function signResearchDeviceChallenge(signingPrivateKey, challengeValue) {
  if (!signingPrivateKey || signingPrivateKey.type !== "private"
    || signingPrivateKey.algorithm?.name !== "ECDSA"
    || signingPrivateKey.algorithm?.namedCurve !== "P-256"
    || signingPrivateKey.extractable !== false
    || !signingPrivateKey.usages.includes("sign")
    || typeof challengeValue !== "string" || challengeValue.length < 32
    || challengeValue.length > 256) {
    throw new TypeError("INVALID_DEVICE_SIGNING_KEY_OR_CHALLENGE");
  }
  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    signingPrivateKey,
    encoder.encode(challengeValue)
  );
  return toBase64Url(new Uint8Array(signature));
}

export function createResearchDeviceEnrolmentPayload(vdcId, deviceLabel, keyMaterial) {
  if (typeof vdcId !== "string" || !vdcId.trim()
    || typeof deviceLabel !== "string" || !deviceLabel.trim()
    || !keyMaterial || keyMaterial.platform !== "pwa"
    || keyMaterial.assuranceLevel !== "browser_non_hardware") {
    throw new TypeError("INVALID_DEVICE_ENROLMENT_DETAILS");
  }
  return {
    p_vdc_id: vdcId,
    p_device_label: deviceLabel.trim(),
    p_platform: "pwa",
    p_public_key_jwk: keyMaterial.encryptionPublicKeyJwk,
    p_public_key_fingerprint: keyMaterial.encryptionKeyFingerprint,
    p_proof_signing_public_key_jwk: keyMaterial.signingPublicKeyJwk,
    p_proof_signing_fingerprint: keyMaterial.signingKeyFingerprint,
    p_assurance_level: "browser_non_hardware"
  };
}

const BASE64URL = /^[A-Za-z0-9_-]+$/;

export function decodeBase64Url(value) {
  if (typeof value !== "string" || !BASE64URL.test(value)) {
    throw new TypeError("INVALID_BASE64URL");
  }
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4);
  const binary = atob(padded);
  return Uint8Array.from(binary, character => character.charCodeAt(0));
}

export async function verifyP256ChallengeProof(publicKeyJwk, challengeValue, signatureBase64Url) {
  if (!publicKeyJwk || typeof publicKeyJwk !== "object"
    || publicKeyJwk.kty !== "EC" || publicKeyJwk.crv !== "P-256"
    || typeof publicKeyJwk.x !== "string" || typeof publicKeyJwk.y !== "string"
    || !BASE64URL.test(publicKeyJwk.x) || !BASE64URL.test(publicKeyJwk.y)
    || Object.prototype.hasOwnProperty.call(publicKeyJwk, "d")
    || typeof challengeValue !== "string" || challengeValue.length < 32
    || challengeValue.length > 256) {
    throw new TypeError("INVALID_DEVICE_PROOF_INPUT");
  }

  const signature = decodeBase64Url(signatureBase64Url);
  // Web Crypto ECDSA signatures use the fixed-width IEEE-P1363 r||s encoding.
  if (signature.byteLength !== 64) throw new TypeError("INVALID_ECDSA_SIGNATURE_LENGTH");

  const publicKey = await crypto.subtle.importKey(
    "jwk",
    { kty: "EC", crv: "P-256", x: publicKeyJwk.x, y: publicKeyJwk.y, ext: true },
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"]
  );
  const message = new TextEncoder().encode(challengeValue);
  return crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publicKey, signature, message);
}

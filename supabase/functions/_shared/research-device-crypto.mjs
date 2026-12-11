const encoder = new TextEncoder();

function assert(condition, message) {
  if (!condition) throw new TypeError(message);
}

function canonicalValue(value, depth = 0) {
  assert(depth <= 32, "CANONICAL_JSON_MAX_DEPTH_EXCEEDED");
  if (value === null || typeof value === "string" || typeof value === "boolean") return value;
  if (typeof value === "number") {
    assert(Number.isFinite(value), "CANONICAL_JSON_NONFINITE_NUMBER");
    assert(!Number.isInteger(value) || Number.isSafeInteger(value) || Object.is(value, -0),
      "CANONICAL_JSON_UNSAFE_NUMBER");
    return Object.is(value, -0) ? 0 : value;
  }
  if (Array.isArray(value)) return value.map((entry) => canonicalValue(entry, depth + 1));
  assert(typeof value === "object" && Object.getPrototypeOf(value) === Object.prototype,
    "CANONICAL_JSON_UNSUPPORTED_VALUE");
  const result = {};
  for (const key of Object.keys(value).sort()) {
    assert(key !== "__proto__" && key !== "constructor" && key !== "prototype",
      "CANONICAL_JSON_FORBIDDEN_PROPERTY");
    assert(value[key] !== undefined, "CANONICAL_JSON_UNDEFINED_VALUE");
    result[key] = canonicalValue(value[key], depth + 1);
  }
  return result;
}

export function canonicalizeResearchEnvelope(value) {
  return JSON.stringify(canonicalValue(value));
}

function decodeBase64Url(value) {
  assert(typeof value === "string" && /^[A-Za-z0-9_-]+$/.test(value),
    "DEVICE_CRYPTO_BASE64URL_INVALID");
  assert(value.length % 4 !== 1, "DEVICE_CRYPTO_BASE64URL_INVALID");
  const padded = value.replace(/-/g, "+").replace(/_/g, "/")
    + "=".repeat((4 - value.length % 4) % 4);
  let binary;
  try {
    binary = atob(padded);
  } catch {
    throw new TypeError("DEVICE_CRYPTO_BASE64URL_INVALID");
  }
  return Uint8Array.from(binary, (char) => char.charCodeAt(0));
}

function encodeBase64Url(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function hex(bytes) {
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function constantTimeTextEqual(left, right) {
  if (typeof left !== "string" || typeof right !== "string" || left.length !== right.length) {
    return false;
  }
  let difference = 0;
  for (let i = 0; i < left.length; i += 1) {
    difference |= left.charCodeAt(i) ^ right.charCodeAt(i);
  }
  return difference === 0;
}

export function validateP256PublicJwk(jwk) {
  assert(jwk && typeof jwk === "object" && !Array.isArray(jwk),
    "DEVICE_PUBLIC_JWK_INVALID");
  const allowed = new Set(["kty", "crv", "x", "y", "ext", "key_ops", "alg", "use"]);
  for (const key of Object.keys(jwk)) {
    assert(allowed.has(key), "DEVICE_PUBLIC_JWK_UNEXPECTED_FIELD");
  }
  assert(jwk.kty === "EC" && jwk.crv === "P-256", "DEVICE_PUBLIC_JWK_CURVE_INVALID");
  assert(typeof jwk.x === "string" && typeof jwk.y === "string",
    "DEVICE_PUBLIC_JWK_COORDINATES_REQUIRED");
  assert(decodeBase64Url(jwk.x).length === 32 && decodeBase64Url(jwk.y).length === 32,
    "DEVICE_PUBLIC_JWK_COORDINATES_INVALID");
  assert(!Object.hasOwn(jwk, "d"), "DEVICE_PRIVATE_KEY_MATERIAL_REJECTED");
  if (jwk.alg !== undefined) assert(jwk.alg === "ES256", "DEVICE_PUBLIC_JWK_ALGORITHM_INVALID");
  if (jwk.use !== undefined) assert(jwk.use === "sig", "DEVICE_PUBLIC_JWK_USE_INVALID");
  if (jwk.key_ops !== undefined) {
    assert(Array.isArray(jwk.key_ops) && jwk.key_ops.length === 1
      && jwk.key_ops[0] === "verify", "DEVICE_PUBLIC_JWK_KEY_OPS_INVALID");
  }
  if (jwk.ext !== undefined) assert(jwk.ext === true, "DEVICE_PUBLIC_JWK_EXT_INVALID");
  return {
    kty: "EC",
    crv: "P-256",
    x: jwk.x,
    y: jwk.y,
    ...(jwk.ext === undefined ? {} : { ext: true }),
    ...(jwk.key_ops === undefined ? {} : { key_ops: ["verify"] }),
    ...(jwk.alg === undefined ? {} : { alg: "ES256" }),
    ...(jwk.use === undefined ? {} : { use: "sig" }),
  };
}

export async function researchPublicKeyFingerprint(cryptoImpl, publicJwk) {
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  const jwk = validateP256PublicJwk(publicJwk);
  const canonical = canonicalizeResearchEnvelope({
    crv: jwk.crv, kty: jwk.kty, x: jwk.x, y: jwk.y,
  });
  return hex(new Uint8Array(await cryptoImpl.subtle.digest("SHA-256", encoder.encode(canonical))));
}

export async function verifyResearchP256Proof({
  cryptoImpl,
  publicJwk,
  expectedFingerprint,
  signatureBase64Url,
  signedEnvelope,
}) {
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  assert(/^[0-9a-f]{64}$/.test(expectedFingerprint ?? ""),
    "DEVICE_PUBLIC_KEY_FINGERPRINT_INVALID");
  const jwk = validateP256PublicJwk(publicJwk);
  const fingerprint = await researchPublicKeyFingerprint(cryptoImpl, jwk);
  assert(constantTimeTextEqual(fingerprint, expectedFingerprint),
    "DEVICE_PUBLIC_KEY_FINGERPRINT_MISMATCH");
  const signature = decodeBase64Url(signatureBase64Url);
  assert(signature.length === 64, "DEVICE_PROOF_SIGNATURE_FORMAT_INVALID");
  const key = await cryptoImpl.subtle.importKey(
    "jwk",
    jwk,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"],
  );
  const payload = encoder.encode(canonicalizeResearchEnvelope(signedEnvelope));
  const valid = await cryptoImpl.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    signature,
    payload,
  );
  assert(valid, "DEVICE_PROOF_SIGNATURE_INVALID");
  return { verified: true, publicKeyFingerprint: fingerprint };
}

export function encodeResearchSignatureBase64Url(signatureBytes) {
  return encodeBase64Url(signatureBytes);
}

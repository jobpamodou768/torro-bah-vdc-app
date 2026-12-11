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
    assert(Array.isArray(jwk.key_ops) && (jwk.key_ops.length === 0
      || (jwk.key_ops.length === 1 && jwk.key_ops[0] === "verify")),
      "DEVICE_PUBLIC_JWK_KEY_OPS_INVALID");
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


export async function generateResearchDeviceKeyPairs(cryptoImpl) {
  assert(cryptoImpl?.subtle && cryptoImpl?.getRandomValues, "WEBCRYPTO_UNAVAILABLE");
  const signing = await cryptoImpl.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" }, false, ["sign", "verify"],
  );
  const agreement = await cryptoImpl.subtle.generateKey(
    { name: "ECDH", namedCurve: "P-256" }, false, ["deriveBits"],
  );
  assert(signing.privateKey.extractable === false
    && agreement.privateKey.extractable === false, "DEVICE_PRIVATE_KEY_MUST_BE_NONEXTRACTABLE");
  const signingPublicJwk = validateP256PublicJwk(
    await cryptoImpl.subtle.exportKey("jwk", signing.publicKey),
  );
  const agreementExportedJwk = await cryptoImpl.subtle.exportKey("jwk", agreement.publicKey);
  // ECDH public JWKs may carry an ECDH-ES alg/use hint. The imported key is
  // explicitly constrained to ECDH P-256 below; omit cross-runtime hints.
  delete agreementExportedJwk.alg;
  delete agreementExportedJwk.use;
  const agreementPublicJwk = validateP256PublicJwk(agreementExportedJwk);
  return {
    signingPrivateKey: signing.privateKey,
    signingPublicJwk,
    agreementPrivateKey: agreement.privateKey,
    agreementPublicJwk,
  };
}

export async function createResearchQueueEncryptionKey(cryptoImpl) {
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  return cryptoImpl.subtle.generateKey(
    { name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"],
  );
}

function validateQueueContext(context) {
  const required = [
    "user_id", "vdc_id", "study_id", "assignment_id", "device_id",
    "queue_item_id", "schema_version", "key_version",
  ];
  assert(context && typeof context === "object" && !Array.isArray(context),
    "QUEUE_CONTEXT_INVALID");
  for (const key of required) {
    assert(context[key] !== undefined && context[key] !== null
      && String(context[key]).length > 0, "QUEUE_CONTEXT_INCOMPLETE");
  }
  assert(Number.isSafeInteger(context.schema_version) && context.schema_version > 0,
    "QUEUE_SCHEMA_VERSION_INVALID");
  assert(Number.isSafeInteger(context.key_version) && context.key_version > 0,
    "QUEUE_KEY_VERSION_INVALID");
  return Object.fromEntries(required.map((key) => [key, context[key]]));
}

export async function encryptResearchQueueItem(cryptoImpl, key, plaintext, context) {
  assert(cryptoImpl?.subtle && cryptoImpl?.getRandomValues, "WEBCRYPTO_UNAVAILABLE");
  assert(key && key.type === "secret" && key.extractable === false,
    "QUEUE_KEY_MUST_BE_NONEXTRACTABLE");
  assert(typeof plaintext === "string" || plaintext instanceof Uint8Array,
    "QUEUE_PLAINTEXT_INVALID");
  const aad = encoder.encode(canonicalizeResearchEnvelope(validateQueueContext(context)));
  const iv = cryptoImpl.getRandomValues(new Uint8Array(12));
  const data = typeof plaintext === "string" ? encoder.encode(plaintext) : plaintext;
  const ciphertext = await cryptoImpl.subtle.encrypt(
    { name: "AES-GCM", iv, additionalData: aad, tagLength: 128 }, key, data,
  );
  return {
    algorithm: "AES-256-GCM",
    iv: encodeBase64Url(iv),
    ciphertext: encodeBase64Url(new Uint8Array(ciphertext)),
    aad: new TextDecoder().decode(aad),
  };
}

export async function decryptResearchQueueItem(cryptoImpl, key, encrypted, context) {
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  assert(key && key.type === "secret" && key.extractable === false,
    "QUEUE_KEY_MUST_BE_NONEXTRACTABLE");
  assert(encrypted?.algorithm === "AES-256-GCM", "QUEUE_CIPHERTEXT_ALGORITHM_INVALID");
  const aad = encoder.encode(canonicalizeResearchEnvelope(validateQueueContext(context)));
  const aadText = new TextDecoder().decode(aad);
  assert(encrypted.aad === aadText, "QUEUE_CONTEXT_MISMATCH");
  const plaintext = await cryptoImpl.subtle.decrypt(
    {
      name: "AES-GCM",
      iv: decodeBase64Url(encrypted.iv),
      additionalData: aad,
      tagLength: 128,
    },
    key,
    decodeBase64Url(encrypted.ciphertext),
  );
  return new Uint8Array(plaintext);
}

export function decodeResearchBase64Url(value) {
  return decodeBase64Url(value);
}


export async function deriveResearchQueueEncryptionKey(
  cryptoImpl,
  agreementPrivateKey,
  agreementPublicJwk,
  saltBytes,
  context,
) {
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  assert(agreementPrivateKey?.type === "private"
    && agreementPrivateKey.extractable === false
    && agreementPrivateKey.algorithm?.name === "ECDH"
    && agreementPrivateKey.algorithm?.namedCurve === "P-256",
    "DEVICE_AGREEMENT_PRIVATE_KEY_INVALID");
  assert(saltBytes instanceof Uint8Array && saltBytes.length === 32,
    "QUEUE_KDF_SALT_INVALID");
  const binding = validateQueueContext({
    ...context,
    queue_item_id: "queue-key-derivation",
  });
  const publicJwk = validateP256PublicJwk(agreementPublicJwk);
  const peerPublicKey = await cryptoImpl.subtle.importKey(
    "jwk",
    publicJwk,
    { name: "ECDH", namedCurve: "P-256" },
    false,
    [],
  );
  const sharedSecret = new Uint8Array(await cryptoImpl.subtle.deriveBits(
    { name: "ECDH", public: peerPublicKey },
    agreementPrivateKey,
    256,
  ));
  try {
    const hkdfKey = await cryptoImpl.subtle.importKey(
      "raw",
      sharedSecret,
      "HKDF",
      false,
      ["deriveKey"],
    );
    const info = encoder.encode(canonicalizeResearchEnvelope({
      protocol: "torro-bah-research-offline-queue-key-v1",
      user_id: binding.user_id,
      vdc_id: binding.vdc_id,
      study_id: binding.study_id,
      assignment_id: binding.assignment_id,
      device_id: binding.device_id,
      key_version: binding.key_version,
    }));
    return await cryptoImpl.subtle.deriveKey(
      { name: "HKDF", hash: "SHA-256", salt: saltBytes, info },
      hkdfKey,
      { name: "AES-GCM", length: 256 },
      false,
      ["encrypt", "decrypt"],
    );
  } finally {
    sharedSecret.fill(0);
  }
}


export async function signResearchP256Proof(cryptoImpl, signingPrivateKey, signedEnvelope) {
  assert(cryptoImpl?.subtle, "WEBCRYPTO_UNAVAILABLE");
  assert(signingPrivateKey?.type === "private"
    && signingPrivateKey.extractable === false
    && signingPrivateKey.algorithm?.name === "ECDSA"
    && signingPrivateKey.algorithm?.namedCurve === "P-256"
    && signingPrivateKey.usages.includes("sign"),
    "DEVICE_SIGNING_PRIVATE_KEY_INVALID");
  const payload = encoder.encode(canonicalizeResearchEnvelope(signedEnvelope));
  const signature = await cryptoImpl.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    signingPrivateKey,
    payload,
  );
  return encodeBase64Url(new Uint8Array(signature));
}

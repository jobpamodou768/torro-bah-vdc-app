/* Device-held research envelope encryption primitives.
 * No persistence, network, enrolment, authorisation or collection is implemented here.
 */
const FORMAT = "TBVDC-RESEARCH-ENVELOPE";
const VERSION = 1;
const MAX_BYTES = 1024 * 1024;
const encoder = new TextEncoder();
const decoder = new TextDecoder("utf-8", { fatal: true });

function wc() {
  if (!globalThis.crypto?.subtle || !globalThis.crypto.getRandomValues) throw new Error("WEBCRYPTO_UNAVAILABLE");
  return globalThis.crypto;
}
function b64(bytes) {
  let s = "";
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}
function unb64(value, exact, max = MAX_BYTES + 16) {
  if (typeof value !== "string" || !value || value.length > Math.ceil(max * 4 / 3) + 8) throw new Error("INVALID_ENVELOPE_ENCODING");
  let s;
  try { s = atob(value); } catch { throw new Error("INVALID_ENVELOPE_ENCODING"); }
  const bytes = Uint8Array.from(s, c => c.charCodeAt(0));
  if ((exact !== undefined && bytes.length !== exact) || bytes.length > max) throw new Error("INVALID_ENVELOPE_LENGTH");
  return bytes;
}
function canonical(value) {
  if (value === null || typeof value !== "object") return JSON.stringify(value);
  if (Array.isArray(value)) return "[" + value.map(canonical).join(",") + "]";
  return "{" + Object.keys(value).sort().map(k => JSON.stringify(k) + ":" + canonical(value[k])).join(",") + "}";
}
function contextOf(value) {
  const fields = ["vdcId", "studyId", "interviewId", "fieldPurpose", "keyVersion"];
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("INVALID_ENCRYPTION_CONTEXT");
  for (const f of fields) if (typeof value[f] !== "string" || !value[f].trim() || value[f].length > 160) throw new Error("INVALID_ENCRYPTION_CONTEXT");
  if (value.schemaVersion !== VERSION) throw new Error("UNSUPPORTED_CONTEXT_VERSION");
  if (Object.keys(value).some(k => ![...fields, "schemaVersion"].includes(k))) throw new Error("UNEXPECTED_CONTEXT_FIELD");
  return Object.fromEntries([...fields.map(f => [f, value[f]]), ["schemaVersion", value.schemaVersion]]);
}
function aad(ctx, purpose, deviceId = "") {
  return encoder.encode(canonical({ format: FORMAT, version: VERSION, context: ctx, purpose, deviceId }));
}
function validateDeviceId(value) {
  if (typeof value !== "string" || !value.trim() || value.length > 160) throw new Error("INVALID_RECIPIENT_DEVICE");
}
function publicJwkOk(jwk) {
  const coordinate = value => typeof value === "string" && value.length === 43 && /^[A-Za-z0-9_-]+$/.test(value);
  if (!jwk || jwk.kty !== "EC" || jwk.crv !== "P-256" || !coordinate(jwk.x) || !coordinate(jwk.y) || "d" in jwk) throw new Error("INVALID_DEVICE_PUBLIC_KEY");
}
function privateKeyOk(key) {
  if (!key || key.type !== "private" || key.algorithm?.name !== "ECDH" || key.algorithm?.namedCurve !== "P-256" || key.extractable !== false || !key.usages.includes("deriveBits")) throw new Error("INVALID_DEVICE_PRIVATE_KEY");
}
async function keyPair() {
  const pair = await wc().subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, false, ["deriveBits"]);
  privateKeyOk(pair.privateKey);
  const jwk = await wc().subtle.exportKey("jwk", pair.publicKey);
  publicJwkOk(jwk);
  return Object.freeze({
    algorithm: "ECDH-P256",
    privateKey: pair.privateKey,
    publicKeyJwk: Object.freeze({ kty: "EC", crv: "P-256", x: jwk.x, y: jwk.y, ext: true, key_ops: [] })
  });
}

function proofPrivateKeyOk(key) {
  if (!key || key.type !== "private" || key.algorithm?.name !== "ECDSA" ||
      key.algorithm?.namedCurve !== "P-256" || key.extractable !== false ||
      !key.usages.includes("sign")) throw new Error("INVALID_DEVICE_PROOF_PRIVATE_KEY");
}
async function proofKeyPair() {
  const pair = await wc().subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, false, ["sign", "verify"]);
  proofPrivateKeyOk(pair.privateKey);
  const jwk = await wc().subtle.exportKey("jwk", pair.publicKey);
  publicJwkOk(jwk);
  return Object.freeze({
    algorithm: "ECDSA-P256-SHA256",
    privateKey: pair.privateKey,
    publicKeyJwk: Object.freeze({ kty: "EC", crv: "P-256", x: jwk.x, y: jwk.y, ext: true, key_ops: ["verify"] })
  });
}
async function importPublic(jwk) {
  publicJwkOk(jwk);
  return wc().subtle.importKey("jwk", { kty: "EC", crv: "P-256", x: jwk.x, y: jwk.y, ext: true, key_ops: [] }, { name: "ECDH", namedCurve: "P-256" }, true, []);
}
async function deriveWrappingKey(privateKey, publicKey, salt, ctx, deviceId) {
  const shared = await wc().subtle.deriveBits({ name: "ECDH", public: publicKey }, privateKey, 256);
  try {
    const material = await wc().subtle.importKey("raw", shared, "HKDF", false, ["deriveKey"]);
    return await wc().subtle.deriveKey({
      name: "HKDF", hash: "SHA-256", salt,
      info: aad(ctx, "research-dek-wrap-v1", deviceId)
    }, material, { name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]);
  } finally { new Uint8Array(shared).fill(0); }
}
async function wrapForDevice(dek, ctx, recipient) {
  if (!recipient) throw new Error("INVALID_RECIPIENT_DEVICE");
  validateDeviceId(recipient.deviceId);
  const publicKey = await importPublic(recipient.publicKeyJwk);
  const ephemeral = await keyPair();
  const salt = wc().getRandomValues(new Uint8Array(16));
  const nonce = wc().getRandomValues(new Uint8Array(12));
  const key = await deriveWrappingKey(ephemeral.privateKey, publicKey, salt, ctx, recipient.deviceId);
  const wrapped = await wc().subtle.encrypt({
    name: "AES-GCM", iv: nonce,
    additionalData: aad(ctx, "research-dek-envelope-v1", recipient.deviceId), tagLength: 128
  }, key, dek);
  return {
    deviceId: recipient.deviceId,
    algorithm: "ECDH-P256-HKDF-SHA256-A256GCM",
    ephemeralPublicKeyJwk: ephemeral.publicKeyJwk,
    salt: b64(salt), nonce: b64(nonce), wrappedDek: b64(new Uint8Array(wrapped))
  };
}
export async function createDeviceKeyPair() {
  return keyPair();
}

export async function createDeviceProofKeyPair() {
  return proofKeyPair();
}
export async function signDeviceProofChallenge({ privateKey, challengeValue }) {
  proofPrivateKeyOk(privateKey);
  if (typeof challengeValue !== "string" || !/^[a-f0-9]{64}$/.test(challengeValue)) {
    throw new Error("INVALID_DEVICE_PROOF_CHALLENGE");
  }
  const signature = new Uint8Array(await wc().subtle.sign(
    { name: "ECDSA", hash: "SHA-256" }, privateKey, encoder.encode(challengeValue)
  ));
  if (signature.length !== 64) throw new Error("INVALID_DEVICE_PROOF_SIGNATURE");
  return b64(signature).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}
export async function encryptResearchRecord({ payload, context, recipients }) {
  const ctx = contextOf(context);
  if (!Array.isArray(recipients) || recipients.length < 1 || recipients.length > 20) throw new Error("INVALID_RECIPIENT_SET");
  const ids = recipients.map(r => r?.deviceId);
  if (new Set(ids).size !== ids.length) throw new Error("DUPLICATE_RECIPIENT_DEVICE");
  let plaintext;
  try {
    const serialised = JSON.stringify(payload);
    if (typeof serialised !== "string") throw new Error("not_json");
    plaintext = encoder.encode(serialised);
  } catch { throw new Error("PAYLOAD_NOT_JSON_SERIALISABLE"); }
  if (!plaintext.length || plaintext.length > MAX_BYTES) { plaintext.fill(0); throw new Error("PAYLOAD_SIZE_INVALID"); }
  const dek = wc().getRandomValues(new Uint8Array(32));
  try {
    const key = await wc().subtle.importKey("raw", dek, { name: "AES-GCM" }, false, ["encrypt", "decrypt"]);
    const nonce = wc().getRandomValues(new Uint8Array(12));
    const ciphertext = await wc().subtle.encrypt({
      name: "AES-GCM", iv: nonce, additionalData: aad(ctx, "research-record-payload-v1"), tagLength: 128
    }, key, plaintext);
    const wrapped = [];
    for (const recipient of recipients) wrapped.push(await wrapForDevice(dek, ctx, recipient));
    return Object.freeze({
      format: FORMAT, version: VERSION, algorithm: "AES-256-GCM", context: ctx,
      payloadNonce: b64(nonce), payloadCiphertext: b64(new Uint8Array(ciphertext)),
      recipients: wrapped
    });
  } finally { plaintext.fill(0); dek.fill(0); }
}
export async function decryptResearchRecord({ envelope, context, deviceId, privateKey }) {
  const ctx = contextOf(context);
  validateDeviceId(deviceId);
  privateKeyOk(privateKey);
  if (!envelope || envelope.format !== FORMAT || envelope.version !== VERSION ||
      envelope.algorithm !== "AES-256-GCM" || canonical(contextOf(envelope.context)) !== canonical(ctx) ||
      !Array.isArray(envelope.recipients) || envelope.recipients.length < 1 || envelope.recipients.length > 20) throw new Error("INVALID_OR_MISMATCHED_ENVELOPE");
  const recipientIds = envelope.recipients.map(r => {
    validateDeviceId(r?.deviceId);
    return r.deviceId;
  });
  if (new Set(recipientIds).size !== recipientIds.length) throw new Error("INVALID_OR_MISMATCHED_ENVELOPE");
  const recipient = envelope.recipients.find(r => r.deviceId === deviceId);
  if (!recipient || recipient.algorithm !== "ECDH-P256-HKDF-SHA256-A256GCM") throw new Error("DEVICE_NOT_A_RECIPIENT");
  const salt = unb64(recipient.salt, 16, 16);
  const wrapNonce = unb64(recipient.nonce, 12, 12);
  const wrappedDek = unb64(recipient.wrappedDek, 48, 48);
  const ephemeral = await importPublic(recipient.ephemeralPublicKeyJwk);
  const wrappingKey = await deriveWrappingKey(privateKey, ephemeral, salt, ctx, deviceId);
  let dek;
  let plaintext;
  try {
    dek = new Uint8Array(await wc().subtle.decrypt({
      name: "AES-GCM", iv: wrapNonce,
      additionalData: aad(ctx, "research-dek-envelope-v1", deviceId), tagLength: 128
    }, wrappingKey, wrappedDek));
    if (dek.length !== 32) throw new Error("INVALID_WRAPPED_DATA_KEY");
    const dataKey = await wc().subtle.importKey("raw", dek, { name: "AES-GCM" }, false, ["decrypt"]);
    const payload = unb64(envelope.payloadCiphertext, undefined, MAX_BYTES + 16);
    plaintext = new Uint8Array(await wc().subtle.decrypt({
      name: "AES-GCM", iv: unb64(envelope.payloadNonce, 12, 12),
      additionalData: aad(ctx, "research-record-payload-v1"), tagLength: 128
    }, dataKey, payload));
    if (plaintext.length > MAX_BYTES) throw new Error("PAYLOAD_SIZE_INVALID");
    return JSON.parse(decoder.decode(plaintext));
  } catch { throw new Error("RESEARCH_RECORD_DECRYPTION_FAILED"); }
  finally { dek?.fill(0); plaintext?.fill(0); }
}
export const researchCryptoFormat = Object.freeze({
  name: FORMAT, version: VERSION, payloadAlgorithm: "AES-256-GCM",
  keyAgreement: "ECDH-P256", keyDerivation: "HKDF-SHA256",
  maxPayloadBytes: MAX_BYTES, maxRecipients: 20
});

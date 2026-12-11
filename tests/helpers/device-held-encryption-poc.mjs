import {
  createCipheriv, createDecipheriv, generateKeyPairSync,
  privateDecrypt, publicEncrypt, randomBytes
} from "node:crypto";

/** SYNTHETIC TEST FIXTURE ONLY. Not Android Keystore or application code. */
function canonicalContext(context) {
  const fields = ["vdcId", "studyId", "recordId", "purpose", "formatVersion"];
  for (const field of fields) {
    if (context?.[field] === undefined || context?.[field] === null || context?.[field] === "") {
      throw new Error("invalid_authenticated_context");
    }
  }
  return JSON.stringify({
    vdcId: context.vdcId, studyId: context.studyId, recordId: context.recordId,
    purpose: context.purpose, formatVersion: context.formatVersion
  });
}

export function createSyntheticDeviceIdentity() {
  const { publicKey, privateKey } = generateKeyPairSync("rsa", {
    modulusLength: 3072,
    publicKeyEncoding: { type: "spki", format: "pem" },
    privateKeyEncoding: { type: "pkcs8", format: "pem" }
  });
  return { publicKeyPem: publicKey, privateKeyPem: privateKey };
}

export function encryptForDevice({ plaintext, devicePublicKeyPem, context }) {
  if (typeof plaintext !== "string" || !devicePublicKeyPem) throw new Error("invalid_encryption_input");
  const aad = Buffer.from(canonicalContext(context));
  const dataKey = randomBytes(32);
  const nonce = randomBytes(12);
  const cipher = createCipheriv("aes-256-gcm", dataKey, nonce);
  cipher.setAAD(aad);
  const ciphertext = Buffer.concat([cipher.update(Buffer.from(plaintext, "utf8")), cipher.final()]);
  const tag = cipher.getAuthTag();
  const wrappedDataKey = publicEncrypt({
    key: devicePublicKeyPem, oaepHash: "sha256", padding: 4
  }, dataKey);
  dataKey.fill(0);
  return Object.freeze({
    algorithm: "RSA-OAEP-3072-SHA256+AES-256-GCM",
    context: JSON.parse(aad.toString("utf8")),
    nonce: nonce.toString("base64"),
    ciphertext: ciphertext.toString("base64"),
    tag: tag.toString("base64"),
    wrappedDataKey: wrappedDataKey.toString("base64")
  });
}

export function decryptOnDevice({ envelope, devicePrivateKeyPem, context }) {
  if (!envelope || !devicePrivateKeyPem) throw new Error("invalid_decryption_input");
  const aad = Buffer.from(canonicalContext(context));
  const dataKey = privateDecrypt({
    key: devicePrivateKeyPem, oaepHash: "sha256", padding: 4
  }, Buffer.from(envelope.wrappedDataKey, "base64"));
  try {
    if (dataKey.length !== 32) throw new Error("invalid_data_key");
    const decipher = createDecipheriv("aes-256-gcm", dataKey, Buffer.from(envelope.nonce, "base64"));
    decipher.setAAD(aad);
    decipher.setAuthTag(Buffer.from(envelope.tag, "base64"));
    return Buffer.concat([
      decipher.update(Buffer.from(envelope.ciphertext, "base64")), decipher.final()
    ]).toString("utf8");
  } catch {
    throw new Error("device_decryption_or_context_failure");
  } finally {
    dataKey.fill(0);
  }
}

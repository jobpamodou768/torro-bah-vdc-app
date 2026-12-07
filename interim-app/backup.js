/* Encrypted backup envelope for the local-only interim app.
 * AES-256-GCM with PBKDF2-SHA-256. No passphrase or key is stored.
 * Requires Web Crypto in a secure browser context.
 */
(() => {
  "use strict";
  const FORMAT = "torro-bah-vdc-encrypted-backup";
  const VERSION = 1;
  const ITERATIONS = 310000;
  const MAX_FILE_BYTES = 50 * 1024 * 1024;
  const encoder = new TextEncoder();
  const decoder = new TextDecoder("utf-8", { fatal: true });

  function cryptoApi() {
    if (!globalThis.crypto || !crypto.subtle || typeof crypto.getRandomValues !== "function") {
      throw new Error("Secure browser cryptography is unavailable. Open the app over HTTPS in a supported browser; no unencrypted backup will be created.");
    }
    return crypto;
  }
  function toBase64(bytes) {
    let binary = "";
    for (let i = 0; i < bytes.length; i += 0x8000) {
      binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    }
    return btoa(binary);
  }
  function fromBase64(value, label) {
    if (typeof value !== "string" || !/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(value)) {
      throw new Error("Backup " + label + " is malformed.");
    }
    const binary = atob(value);
    return Uint8Array.from(binary, char => char.charCodeAt(0));
  }
  async function deriveKey(passphrase, salt) {
    if (typeof passphrase !== "string" || passphrase.length < 12) {
      throw new Error("Use a backup passphrase of at least 12 characters.");
    }
    const api = cryptoApi();
    const material = await api.subtle.importKey("raw", encoder.encode(passphrase), "PBKDF2", false, ["deriveKey"]);
    return api.subtle.deriveKey(
      { name: "PBKDF2", salt, iterations: ITERATIONS, hash: "SHA-256" },
      material,
      { name: "AES-GCM", length: 256 },
      false,
      ["encrypt", "decrypt"]
    );
  }
  function validateEnvelope(envelope) {
    if (!envelope || envelope.format !== FORMAT || envelope.version !== VERSION ||
        envelope.kdf !== "PBKDF2-SHA-256" || envelope.cipher !== "AES-256-GCM" ||
        envelope.iterations !== ITERATIONS) {
      throw new Error("This encrypted backup format is unsupported or its security metadata has been changed.");
    }
    const salt = fromBase64(envelope.salt, "salt");
    const iv = fromBase64(envelope.iv, "initialisation vector");
    const ciphertext = fromBase64(envelope.ciphertext, "encrypted data");
    if (salt.length !== 16 || iv.length !== 12 || ciphertext.length < 17 || ciphertext.length > MAX_FILE_BYTES) {
      throw new Error("Backup encryption data has an invalid length.");
    }
    return { salt, iv, ciphertext };
  }
  async function decryptSnapshot(serialized, passphrase) {
    if (typeof serialized !== "string" || encoder.encode(serialized).length > MAX_FILE_BYTES) {
      throw new Error("Backup file is empty or exceeds the 50 MB limit.");
    }
    let envelope;
    try { envelope = JSON.parse(serialized); }
    catch (_) { throw new Error("The selected file is not a valid encrypted backup JSON file."); }
    const parts = validateEnvelope(envelope);
    try {
      const key = await deriveKey(passphrase, parts.salt);
      const plain = await cryptoApi().subtle.decrypt({ name: "AES-GCM", iv: parts.iv }, key, parts.ciphertext);
      const snapshot = JSON.parse(decoder.decode(plain));
      if (!snapshot || snapshot.format !== "torro-bah-vdc-local-backup" || snapshot.version !== 1 ||
          !snapshot.stores || typeof snapshot.stores !== "object" || Array.isArray(snapshot.stores)) {
        throw new Error("Decrypted contents are not a supported local VDC backup.");
      }
      return snapshot;
    } catch (error) {
      if (error && /supported local VDC backup/.test(error.message)) throw error;
      throw new Error("Backup could not be decrypted. Check the passphrase and confirm the file is intact.");
    }
  }
  async function createEncryptedBackup(passphrase) {
    const api = cryptoApi();
    if (typeof passphrase !== "string" || passphrase.length < 12) {
      throw new Error("Use a backup passphrase of at least 12 characters.");
    }
    const snapshot = await globalThis.TBRecords.exportSnapshot();
    const salt = api.getRandomValues(new Uint8Array(16));
    const iv = api.getRandomValues(new Uint8Array(12));
    const key = await deriveKey(passphrase, salt);
    const plaintext = encoder.encode(JSON.stringify(snapshot));
    const encrypted = await api.subtle.encrypt({ name: "AES-GCM", iv }, key, plaintext);
    return JSON.stringify({
      format: FORMAT, version: VERSION, kdf: "PBKDF2-SHA-256", iterations: ITERATIONS,
      cipher: "AES-256-GCM", salt: toBase64(salt), iv: toBase64(iv),
      ciphertext: toBase64(new Uint8Array(encrypted))
    }, null, 2);
  }
  async function previewEncryptedBackup(serialized, passphrase) {
    const snapshot = await decryptSnapshot(serialized, passphrase);
    const counts = {};
    let totalRecords = 0;
    for (const [name, records] of Object.entries(snapshot.stores)) {
      if (!Array.isArray(records)) throw new Error("Backup register is malformed: " + name);
      counts[name] = records.length;
      totalRecords += records.length;
    }
    const identity = snapshot.vdcIdentity;
    const identityVerified = !!identity && identity.id === "torro-bah-vdc" &&
      identity.name === "Torro Bah VDC" && identity.district === "Lower Baddib District" &&
      identity.region === "North Bank Region" && identity.country === "The Gambia";
    return {
      counts, totalRecords, identityVerified,
      exportedAt: typeof snapshot.exportedAt === "string" ? snapshot.exportedAt : "unknown",
      databaseVersion: Number.isInteger(snapshot.databaseVersion) ? snapshot.databaseVersion : "unknown"
    };
  }
  async function restoreEncryptedBackup(serialized, passphrase) {
    const snapshot = await decryptSnapshot(serialized, passphrase);
    return globalThis.TBRecords.restoreSnapshot(snapshot);
  }
  globalThis.TBBackup = Object.freeze({ createEncryptedBackup, previewEncryptedBackup, restoreEncryptedBackup });
})();
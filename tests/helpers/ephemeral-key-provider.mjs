import { createCipheriv, createDecipheriv, randomBytes } from "node:crypto";

/**
 * TEST FIXTURE ONLY.
 * Keys live in this process's memory and are never persisted.
 * Do not import this module from application/runtime code.
 */
export class EphemeralKeyProvider {
  #keys = new Map();
  #audit = [];
  #available = true;

  setAvailable(available) {
    this.#available = Boolean(available);
  }

  #assertAvailable() {
    if (!this.#available) throw new Error("key_provider_unavailable");
  }

  #auditEvent(scope, keyRef, operation, outcome, reason = null) {
    this.#audit.push({
      scope,
      keyRef,
      operation,
      outcome,
      reason,
      at: new Date().toISOString()
    });
  }

  createWrappingKey({ vdcId, keyRef }) {
    this.#assertAvailable();
    if (!vdcId || !keyRef) throw new Error("invalid_key_scope");
    const mapKey = `${vdcId}:${keyRef}`;
    if (this.#keys.has(mapKey)) throw new Error("key_ref_already_exists");
    const key = randomBytes(32);
    this.#keys.set(mapKey, {
      vdcId,
      keyRef,
      version: 1,
      activeVersion: 1,
      versions: new Map([[1, { key, state: "active" }]])
    });
    this.#auditEvent(vdcId, keyRef, "create", "success");
    return { vdcId, keyRef, version: 1, state: "active" };
  }

  #lookup(vdcId, keyRef, version) {
    const record = this.#keys.get(`${vdcId}:${keyRef}`);
    const item = record?.versions.get(version);
    if (!record || record.vdcId !== vdcId || !item) throw new Error("unknown_key");
    return { record, item };
  }

  wrapDataKey({ vdcId, keyRef, dataKey, context }) {
    this.#assertAvailable();
    const record = this.#keys.get(`${vdcId}:${keyRef}`);
    if (!record) throw new Error("unknown_key");
    const item = record.versions.get(record.activeVersion);
    if (item.state !== "active") throw new Error("key_not_active");
    if (!Buffer.isBuffer(dataKey) || dataKey.length !== 32) throw new Error("invalid_data_key");
    const aad = Buffer.from(JSON.stringify({ vdcId, keyRef, context }));
    const nonce = randomBytes(12);
    const cipher = createCipheriv("aes-256-gcm", item.key, nonce);
    cipher.setAAD(aad);
    const ciphertext = Buffer.concat([cipher.update(dataKey), cipher.final()]);
    const tag = cipher.getAuthTag();
    this.#auditEvent(vdcId, keyRef, "wrap", "success");
    return {
      version: record.activeVersion,
      nonce: nonce.toString("base64"),
      ciphertext: ciphertext.toString("base64"),
      tag: tag.toString("base64")
    };
  }

  unwrapDataKey({ vdcId, keyRef, envelope, context }) {
    this.#assertAvailable();
    const { item } = this.#lookup(vdcId, keyRef, envelope.version);
    if (item.state === "revoked") {
      this.#auditEvent(vdcId, keyRef, "unwrap", "denied", "key_revoked");
      throw new Error("key_revoked");
    }
    const aad = Buffer.from(JSON.stringify({ vdcId, keyRef, context }));
    try {
      const decipher = createDecipheriv(
        "aes-256-gcm",
        item.key,
        Buffer.from(envelope.nonce, "base64")
      );
      decipher.setAAD(aad);
      decipher.setAuthTag(Buffer.from(envelope.tag, "base64"));
      const plaintext = Buffer.concat([
        decipher.update(Buffer.from(envelope.ciphertext, "base64")),
        decipher.final()
      ]);
      this.#auditEvent(vdcId, keyRef, "unwrap", "success");
      return plaintext;
    } catch {
      this.#auditEvent(vdcId, keyRef, "unwrap", "denied", "integrity_or_context_failure");
      throw new Error("envelope_integrity_or_context_failure");
    }
  }

  rotateWrappingKey({ vdcId, keyRef }) {
    this.#assertAvailable();
    const record = this.#keys.get(`${vdcId}:${keyRef}`);
    if (!record) throw new Error("unknown_key");
    const old = record.versions.get(record.activeVersion);
    old.state = "decrypt_only";
    const version = record.activeVersion + 1;
    record.versions.set(version, { key: randomBytes(32), state: "active" });
    record.activeVersion = version;
    this.#auditEvent(vdcId, keyRef, "rotate", "success");
    return { vdcId, keyRef, version, state: "active" };
  }

  revokeWrappingKey({ vdcId, keyRef, version, reason }) {
    this.#assertAvailable();
    const { item } = this.#lookup(vdcId, keyRef, version);
    item.state = "revoked";
    this.#auditEvent(vdcId, keyRef, "revoke", "success", reason ?? "unspecified");
    return { vdcId, keyRef, version, state: "revoked" };
  }

  getKeyStatus({ vdcId, keyRef }) {
    this.#assertAvailable();
    const record = this.#keys.get(`${vdcId}:${keyRef}`);
    if (!record) throw new Error("unknown_key");
    return [...record.versions.entries()].map(([version, item]) => ({
      vdcId, keyRef, version, state: item.state
    }));
  }

  getAuditEvents() {
    return structuredClone(this.#audit);
  }
}

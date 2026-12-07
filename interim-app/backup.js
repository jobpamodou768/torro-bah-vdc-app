/* Encrypted local backup. Passphrases are never stored by this module.
 * AES-256-GCM encrypts the complete local snapshot; PBKDF2-HMAC-SHA-256 derives the key.
 */
(() => {
  "use strict";
  const FORMAT = "torro-bah-vdc-encrypted-backup";
  const VERSION = 1;
  const ITERATIONS = 600000;
  const MAX_BACKUP_BYTES = 50 * 1024 * 1024;
  // Leave room for Base64 expansion and the JSON encryption envelope.
  const MAX_PLAINTEXT_BYTES = 37 * 1024 * 1024;
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();

  function requireCrypto() {
    if (!globalThis.crypto || !crypto.subtle || !crypto.getRandomValues) {
      throw new Error("Secure browser encryption is unavailable. Open the app through HTTPS on a supported browser.");
    }
  }
  function toBase64(bytes) {
    let binary = "";
    for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    return btoa(binary);
  }
  function fromBase64(value) {
    if (typeof value !== "string" || !/^[A-Za-z0-9+/]*={0,2}$/.test(value)) throw new Error("Backup encoding is invalid.");
    const binary = atob(value);
    return Uint8Array.from(binary, char => char.charCodeAt(0));
  }
  function validatePassphrase(passphrase) {
    if (typeof passphrase !== "string" || passphrase.length < 12) throw new Error("Use a backup passphrase of at least 12 characters.");
    if (passphrase.length > 1024) throw new Error("Backup passphrase is too long.");
  }
  async function deriveKey(passphrase, salt) {
    const material = await crypto.subtle.importKey("raw", encoder.encode(passphrase), "PBKDF2", false, ["deriveKey"]);
    return crypto.subtle.deriveKey(
      { name: "PBKDF2", salt, iterations: ITERATIONS, hash: "SHA-256" },
      material,
      { name: "AES-GCM", length: 256 },
      false,
      ["encrypt", "decrypt"]
    );
  }
  function validateRecordMetadata(storeName, record, references) {
    if (!TBValidation.getSchema(storeName)) return;
    const legacy = record.legacyRecord === true;
    if (record.legacyRecord !== undefined && !legacy) {
      throw new Error("Backup record has an invalid legacy metadata marker in " + storeName + ".");
    }
    if (legacy && ["createdAt", "updatedAt", "status", "localOnly", "reference"].every(field =>
      record[field] !== undefined && record[field] !== null && record[field] !== "")) {
      throw new Error("Backup record is incorrectly marked as legacy despite complete system metadata in " + storeName + ".");
    }
    for (const field of ["createdAt", "updatedAt"]) {
      if (record[field] === undefined && legacy) continue;
      if (typeof record[field] !== "string" || !Number.isFinite(Date.parse(record[field])) ||
          new Date(record[field]).toISOString() !== record[field]) {
        throw new Error("Backup record has invalid " + field + " metadata in " + storeName + ".");
      }
    }
    if (record.createdAt !== undefined && record.updatedAt !== undefined &&
        Date.parse(record.updatedAt) < Date.parse(record.createdAt)) {
      throw new Error("Backup record updatedAt precedes createdAt in " + storeName + ".");
    }
    if ((!legacy && record.status !== "draft") || (legacy && record.status !== undefined && record.status !== "draft")) {
      throw new Error("Backup record has an unsupported internal status in " + storeName + ".");
    }
    if ((!legacy && record.localOnly !== true) || (legacy && record.localOnly !== undefined && record.localOnly !== true)) {
      throw new Error("Backup record has invalid localOnly metadata in " + storeName + ".");
    }
    if (record.vdcId !== undefined && record.vdcId !== null && typeof record.vdcId !== "string") {
      throw new Error("Backup record has invalid VDC metadata in " + storeName + ".");
    }
    const prefix = TBValidation.getSchema(storeName).referencePrefix || "REC";
    if ((!legacy && typeof record.reference !== "string") ||
        (record.reference !== undefined && (typeof record.reference !== "string" || !new RegExp("^" + prefix + "-\\d{4}-\\d{6}$").test(record.reference)))) {
      throw new Error("Backup record has a missing or invalid register reference in " + storeName + ".");
    }
    if (record.reference !== undefined) {
      if (references.has(record.reference)) throw new Error("Backup contains duplicate register references in " + storeName + ".");
      references.add(record.reference);
    }
  }
  function validateSnapshot(snapshot) {
    if (!snapshot || snapshot.format !== "torro-bah-vdc-local-backup" || snapshot.version !== 1 || !snapshot.stores) {
      throw new Error("Decrypted file is not a supported local VDC backup.");
    }
    if (typeof snapshot.exportedAt !== "string" || !Number.isFinite(Date.parse(snapshot.exportedAt)) ||
        !Number.isInteger(snapshot.databaseVersion) || snapshot.databaseVersion < 1) {
      throw new Error("Backup integrity metadata is missing or invalid. The export date or database version cannot be trusted.");
    }
    const identity = snapshot.vdcIdentity;
    const identityVerified = !!identity && identity.id === "torro-bah-vdc" &&
      identity.name === "Torro Bah VDC" && identity.district === "Lower Baddib District" &&
      identity.region === "North Bank Region" && identity.country === "The Gambia";
    const identityPresent = identity !== undefined && identity !== null;
    if (identityPresent && !identityVerified) {
      throw new Error("Backup VDC identity does not match Torro Bah VDC. Do not restore it here.");
    }
    const expected = TBRecords.stores.slice().sort();
    const actual = Object.keys(snapshot.stores).sort();
    const legacyV4 = expected.filter(name => name !== "handovers");
    const legacyV3 = expected.filter(name => !["evidenceLinks","handovers"].includes(name));
    const legacyV2 = expected.filter(name => !["recordCorrections","evidenceLinks","handovers"].includes(name));
    const isLegacyV4 = actual.length === legacyV4.length && actual.every((name, index) => name === legacyV4[index]);
    const isLegacyV3 = actual.length === legacyV3.length && actual.every((name, index) => name === legacyV3[index]);
    const isLegacyV2 = actual.length === legacyV2.length && actual.every((name, index) => name === legacyV2[index]);
    if (!isLegacyV4 && !isLegacyV3 && !isLegacyV2 && (actual.length !== expected.length || actual.some((name, index) => name !== expected[index]))) {
      throw new Error("Backup register structure does not match this app version.");
    }
    if (isLegacyV2) snapshot.stores.recordCorrections = [];
    if (isLegacyV3 || isLegacyV2) snapshot.stores.evidenceLinks = [];
    if (isLegacyV4 || isLegacyV3 || isLegacyV2) snapshot.stores.handovers = [];
    let total = 0;
    const counts = {};
    const financeStores = new Set(["financialEntries","paymentRequests","financialVerifications","financialApprovals","cashbookPeriods"]);
    for (const storeName of expected) {
      const records = snapshot.stores[storeName];
      if (!Array.isArray(records)) throw new Error("Backup register is malformed: " + storeName);
      if (financeStores.has(storeName) && records.length > 0) throw new Error("This preview cannot verify or restore backups containing finance records. Finance remains disabled until its independent controls are implemented and tested.");
      counts[storeName] = records.length;
      total += records.length;
      const ids = new Set();
      const references = new Set();
      for (const record of records) {
        if (!record || typeof record !== "object" || typeof record.id !== "string" || !record.id || ids.has(record.id)) {
          throw new Error("Backup contains a missing or duplicate record ID in " + storeName);
        }
        ids.add(record.id);
        validateRecordMetadata(storeName, record, references);
        if (TBValidation.getSchema(storeName)) {
          const businessData = { ...record };
          for (const key of ["id","createdAt","updatedAt","status","localOnly","vdcId","reference","legacyRecord"]) delete businessData[key];
          const errors = TBValidation.validate(storeName, businessData, false);
          if (errors.length) throw new Error("Backup record failed validation in " + storeName + ": " + errors.join(" "));
        }
      }
    }
    // Reject opaque reserved-store payloads and validate local audit links before preview.
    // This preview has no implemented sync queue or app metadata format.
    // Reject non-empty reserved stores rather than restoring opaque unsupported payloads.
    for (const reservedStore of ["syncQueue", "appMeta"]) {
      if (snapshot.stores[reservedStore].length) {
        throw new Error("Backup contains unsupported data in reserved register: " + reservedStore + ".");
      }
    }
    const allowedAuditStores = new Set(TBRecords.stores.filter(name => !["auditEvents","syncQueue","appMeta"].includes(name)));
    const auditIds = new Set();
    const auditByRecord = new Map();
    for (const event of snapshot.stores.auditEvents) {
      if (!event || typeof event !== "object" || typeof event.id !== "string" || !event.id ||
          !["record_created","record_updated"].includes(event.action) ||
          typeof event.store !== "string" || !allowedAuditStores.has(event.store) ||
          typeof event.recordId !== "string" || !event.recordId ||
          typeof event.occurredAt !== "string" || !Number.isFinite(Date.parse(event.occurredAt)) ||
          new Date(event.occurredAt).toISOString() !== event.occurredAt ||
          event.localOnly !== true) {
        throw new Error("Backup contains a malformed or unsupported audit event.");
      }
      if (auditIds.has(event.id)) throw new Error("Backup contains duplicate audit event IDs.");
      auditIds.add(event.id);
      const target = snapshot.stores[event.store].find(record => record.id === event.recordId);
      if (!target) throw new Error("Backup audit event points to a missing original record.");
      if (event.reference !== undefined && event.reference !== target.reference) {
        throw new Error("Backup audit event reference does not match its original record.");
      }
      if (event.action === "record_created") {
        if (event.reference !== target.reference) {
          throw new Error("Backup creation audit event is missing its matching record reference.");
        }
        if (target.createdAt !== undefined && event.occurredAt !== target.createdAt) {
          throw new Error("Backup creation audit timestamp does not match the original record creation time.");
        }
      }
      if (event.action === "record_updated") {
        const schema = globalThis.TBValidation.getSchema(event.store);
        const allowedFields = new Set(Object.keys(schema.fields));
        if (!Array.isArray(event.changedFields) || !event.changedFields.length ||
            event.changedFields.some(field => typeof field !== "string" || !allowedFields.has(field))) {
          throw new Error("Backup contains an invalid audit changed-fields list.");
        }
        if (target.createdAt !== undefined && Date.parse(event.occurredAt) < Date.parse(target.createdAt)) {
          throw new Error("Backup audit update predates its original record.");
        }
        if (target.updatedAt !== undefined && Date.parse(event.occurredAt) > Date.parse(target.updatedAt)) {
          throw new Error("Backup audit update occurs after the saved record update time.");
        }
      }
      const key = event.store + "::" + event.recordId;
      if (!auditByRecord.has(key)) auditByRecord.set(key, []);
      auditByRecord.get(key).push(event);
    }
    for (const events of auditByRecord.values()) {
      const creations = events.filter(event => event.action === "record_created");
      if (creations.length > 1) throw new Error("Backup contains multiple creation events for one record.");
      const updates = events.filter(event => event.action === "record_updated")
        .sort((left, right) => left.occurredAt.localeCompare(right.occurredAt));
      const creation = creations[0];
      if (updates.length && creation && updates[0].occurredAt < creation.occurredAt) {
        throw new Error("Backup record update history predates its creation event.");
      }
      const target = snapshot.stores[events[0].store].find(record => record.id === events[0].recordId);
      if (updates.length && updates[updates.length - 1].occurredAt !== target.updatedAt) {
        throw new Error("Backup latest audit update does not match the saved record update time.");
      }
      if (!updates.length && creation && target.updatedAt !== undefined && target.updatedAt !== creation.occurredAt) {
        throw new Error("Backup record update time has no matching edit event.");
      }
    }
    const versionKeys = new Set();
    for (const version of snapshot.stores.documentVersions) {
      const key = JSON.stringify([version.documentId, String(version.versionLabel || "").trim().toLowerCase()]);
      if (versionKeys.has(key)) throw new Error("Backup contains duplicate version labels for the same document.");
      versionKeys.add(key);
    }
    const correctableRegisters = new Set(TBValidation.getSchema("recordCorrections").fields.targetStore.values);
    for (const proposal of snapshot.stores.recordCorrections) {
      const original = correctableRegisters.has(proposal.targetStore)
        ? snapshot.stores[proposal.targetStore].find(item => item.id === proposal.targetRecordId)
        : null;
      if (!original || original.reference !== proposal.targetReference) {
        throw new Error("Backup correction proposal does not match an existing original record and reference.");
      }
    }
    const evidenceRegisters = new Set(TBValidation.getSchema("evidenceLinks").fields.targetStore.values);
    for (const evidence of snapshot.stores.evidenceLinks) {
      const target = evidenceRegisters.has(evidence.targetStore)
        ? snapshot.stores[evidence.targetStore].find(item => item.id === evidence.targetRecordId)
        : null;
      if (!target || target.reference !== evidence.targetReference) {
        throw new Error("Backup evidence reference does not match an existing target record and reference.");
      }
      if (evidence.documentRecordId &&
          !snapshot.stores.documents.some(item => item.id === evidence.documentRecordId)) {
        throw new Error("Backup evidence reference points to a missing document register record.");
      }
    }
    const linkTargets = {
      members: new Set(snapshot.stores.members.map(record => record.id)),
      documents: new Set(snapshot.stores.documents.map(record => record.id)),
      meetings: new Set(snapshot.stores.meetings.map(record => record.id)),
      resolutions: new Set(snapshot.stores.resolutions.map(record => record.id)),
      projects: new Set(snapshot.stores.projects.map(record => record.id)),
      activities: new Set(snapshot.stores.activities.map(record => record.id)),
      assets: new Set(snapshot.stores.assets.map(record => record.id)),
      stakeholders: new Set(snapshot.stores.stakeholders.map(record => record.id))
    };
    const recordLinks = {
      documentVersions: { documentId: "documents" },
      officerAppointments: { memberId: "members" },
      agendaItems: { meetingId: "meetings" },
      attendance: { meetingId: "meetings" },
      minutes: { meetingId: "meetings" },
      resolutions: { meetingId: "meetings" },
      actionItems: { sourceMeetingId: "meetings", resolutionId: "resolutions" },
      projectMilestones: { projectId: "projects" },
      progressUpdates: { projectId: "projects", activityId: "activities" },
      assetMovements: { assetId: "assets" },
      assetMaintenance: { assetId: "assets" },
      engagements: { stakeholderId: "stakeholders" }
    };
    for (const [storeName, links] of Object.entries(recordLinks)) {
      for (const record of snapshot.stores[storeName]) {
        for (const [field, targetStore] of Object.entries(links)) {
          const targetId = record[field];
          if (targetId !== undefined && targetId !== null && targetId !== "" && !linkTargets[targetStore].has(targetId)) {
            throw new Error("Backup contains a broken link: " + storeName + "." + field + " does not match an existing " + targetStore + " record.");
          }
        }
      }
    }
    return { exportedAt: snapshot.exportedAt, databaseVersion: snapshot.databaseVersion, counts, totalRecords: total, identityVerified, vdcName: identityVerified ? identity.name : null };
  }
  async function createEncryptedBackup(passphrase) {
    requireCrypto();
    validatePassphrase(passphrase);
    const snapshot = await TBRecords.exportSnapshot();
    validateSnapshot(snapshot);
    const salt = crypto.getRandomValues(new Uint8Array(16));
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const key = await deriveKey(passphrase, salt);
    const plaintext = encoder.encode(JSON.stringify(snapshot));
    if (plaintext.byteLength > MAX_PLAINTEXT_BYTES) {
      throw new Error("Backup data exceeds the safe plaintext limit for a 50 MB encrypted backup file. Reduce the archive size before exporting.");
    }
    const ciphertext = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, plaintext);
    const serialized = JSON.stringify({
      format: FORMAT,
      version: VERSION,
      cipher: "AES-256-GCM",
      kdf: "PBKDF2-HMAC-SHA-256",
      iterations: ITERATIONS,
      salt: toBase64(salt),
      iv: toBase64(iv),
      ciphertext: toBase64(new Uint8Array(ciphertext)),
      createdAt: new Date().toISOString()
    });
    if (encoder.encode(serialized).byteLength > MAX_BACKUP_BYTES) {
      throw new Error("Encrypted backup file exceeds the 50 MB limit. Reduce the archive size before exporting.");
    }
    return serialized;
  }
  async function decryptBackup(serialized, passphrase) {
    requireCrypto();
    validatePassphrase(passphrase);
    if (typeof serialized !== "string" || encoder.encode(serialized).byteLength > MAX_BACKUP_BYTES) {
      throw new Error("Backup file is too large or invalid. The maximum supported backup size is 50 MB.");
    }
    let envelope;
    try { envelope = JSON.parse(serialized); } catch (_) { throw new Error("The selected backup file is not valid JSON."); }
    if (!envelope || envelope.format !== FORMAT || envelope.version !== VERSION ||
        envelope.cipher !== "AES-256-GCM" || envelope.kdf !== "PBKDF2-HMAC-SHA-256" ||
        envelope.iterations !== ITERATIONS) {
      throw new Error("This backup format or encryption version is not supported.");
    }
    const salt = fromBase64(envelope.salt);
    const iv = fromBase64(envelope.iv);
    const ciphertext = fromBase64(envelope.ciphertext);
    if (salt.length !== 16 || iv.length !== 12 || ciphertext.length < 17) throw new Error("Backup encryption data is incomplete or malformed.");
    try {
      const key = await deriveKey(passphrase, salt);
      const plaintext = await crypto.subtle.decrypt({ name: "AES-GCM", iv }, key, ciphertext);
      const snapshot = JSON.parse(decoder.decode(plaintext));
      const summary = validateSnapshot(snapshot);
      return { snapshot, summary };
    } catch (error) {
      if (error && error.message && /Backup|register|record|supported|malformed|duplicate|validation/i.test(error.message)) throw error;
      throw new Error("Backup could not be decrypted or authenticated. Check the passphrase and file integrity.");
    }
  }
  async function previewEncryptedBackup(serialized, passphrase) {
    const result = await decryptBackup(serialized, passphrase);
    return { ...result.summary, encrypted: true, overwritePolicy: "restore-only-into-empty-device" };
  }
  async function restoreEncryptedBackup(serialized, passphrase) {
    const result = await decryptBackup(serialized, passphrase);
    if (!result.summary.identityVerified) {
      throw new Error("Restore blocked: this older backup has no verified VDC identity. It can be previewed for inspection, but cannot be restored safely into the Torro Bah VDC app.");
    }
    const restored = await TBRecords.restoreSnapshot(result.snapshot);
    return { ...restored, exportedAt: result.summary.exportedAt };
  }
  globalThis.TBBackup = Object.freeze({ createEncryptedBackup, previewEncryptedBackup, restoreEncryptedBackup });
})();

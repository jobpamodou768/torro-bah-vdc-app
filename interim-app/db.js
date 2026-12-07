/* Local-only record storage foundation. Not an authentication or server-side security boundary. */
(() => {
  "use strict";
  const DB_NAME = "torro-bah-interim-records";
  const DB_VERSION = 9;
  const STORES = [
    "members","memberStatusHistory","memberCorrectionReviews","officerAppointments","committees","meetings","agendaItems","attendance","minutes",
    "resolutions","actionItems","correspondence","documents","documentVersions","handovers",
    "projects","projectMilestones","activities","progressUpdates",
    "financialEntries","paymentRequests","financialVerifications","financialApprovals","cashbookPeriods",
    "assets","assetMovements","assetMaintenance","incomeActivities","visitors","stakeholders","engagements",
    "auditEvents","syncQueue","appMeta","recordCorrections","memberCorrectionReviews","evidenceLinks"
  ];
  const FINANCE_STORES = new Set(["financialEntries","paymentRequests","financialVerifications","financialApprovals","cashbookPeriods"]);
  const EVIDENCE_TARGET_STORES = new Set(STORES.filter(name => ![
    "financialEntries","paymentRequests","financialVerifications","financialApprovals","cashbookPeriods",
    "documents","documentVersions","auditEvents","syncQueue","appMeta","recordCorrections","evidenceLinks"
  ].includes(name)));
  const CORRECTABLE_STORES = new Set(STORES.filter(name => ![
    "financialEntries","paymentRequests","financialVerifications","financialApprovals","cashbookPeriods",
    "auditEvents","syncQueue","appMeta","recordCorrections"
  ].includes(name)));
  function requireFinanceWorkflow() {
    throw new Error("Finance registers are locked in this preview until independent verification, approval, rejection and audit controls are implemented and tested.");
  }
  let openPromise;

  function requestResult(request) {
    return new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error || new Error("Database request failed"));
    });
  }
  function transactionDone(tx) {
    return new Promise((resolve, reject) => {
      tx.oncomplete = () => resolve();
      tx.onabort = tx.onerror = () => reject(tx.error || new Error("Database transaction failed"));
    });
  }
  function newId() {
    if (globalThis.crypto && typeof globalThis.crypto.randomUUID === "function") return globalThis.crypto.randomUUID();
    return "tb-" + Date.now().toString(36) + "-" + Math.random().toString(36).slice(2);
  }
  function requireStore(name) {
    if (!STORES.includes(name) || name === "auditEvents" || name === "syncQueue" || name === "appMeta") {
      throw new Error("Unsupported or protected record register: " + name);
    }
  }
  const RECORD_LINKS = Object.freeze({
    documentVersions: { documentId: "documents" },
    officerAppointments: { memberId: "members" },
    memberStatusHistory: { memberId: "members" },
    memberCorrectionReviews: { memberId: "members" },
    agendaItems: { meetingId: "meetings" },
    attendance: { meetingId: "meetings" },
    minutes: { meetingId: "meetings" },
    resolutions: { meetingId: "meetings" },
    actionItems: { sourceMeetingId: "meetings", resolutionId: "resolutions" },
    projectMilestones: { projectId: "projects" },
    progressUpdates: { projectId: "projects", activityId: "activities" },
    assetMovements: { assetId: "assets" },
    assetMaintenance: { assetId: "assets" },
    incomeActivities: { linkedAssetId: "assets" },
    engagements: {
      stakeholderId: "stakeholders",
      linkedProjectId: "projects",
      correspondenceRecordId: "correspondence",
      visitorRecordId: "visitors",
      documentRecordId: "documents"
    }
  });
  async function validateEvidenceLink(record) {
    if (!EVIDENCE_TARGET_STORES.has(record.targetStore)) {
      throw new Error("Evidence references can only be linked to an eligible non-financial record.");
    }
    const target = await getRecord(record.targetStore, record.targetRecordId);
    if (!target || !target.reference || target.reference !== record.targetReference) {
      throw new Error("Evidence reference must point to an existing record with the matching register reference.");
    }
    if (record.documentRecordId) {
      const document = await getRecord("documents", record.documentRecordId);
      if (!document) throw new Error("The linked document register record could not be found.");
    }
  }
  async function validateCorrectionTarget(record) {
    if (record.targetStore === "recordCorrections" || !CORRECTABLE_STORES.has(record.targetStore)) {
      throw new Error("Correction proposals can only refer to an existing non-financial record register.");
    }
    const target = await getRecord(record.targetStore, record.targetRecordId);
    if (!target) throw new Error("The original record for this correction proposal could not be found.");
    if (!record.targetReference || record.targetReference !== target.reference) {
      throw new Error("The original record reference does not match the selected record.");
    }
  }
  async function validateRecordLinks(storeName, record) {
    const links = RECORD_LINKS[storeName] || {};
    for (const [field, targetStore] of Object.entries(links)) {
      const targetId = record[field];
      if (targetId === undefined || targetId === null || targetId === "") continue;
      const target = await getRecord(targetStore, targetId);
      if (!target) throw new Error(field + " must refer to an existing " + targetStore + " record.");
    }
  }
  function validateRecordMetadata(storeName, record, references) {
    if (!globalThis.TBValidation.getSchema(storeName)) return;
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
    if (record.archivedAt !== undefined &&
        (typeof record.archivedAt !== "string" || !Number.isFinite(Date.parse(record.archivedAt)) ||
         new Date(record.archivedAt).toISOString() !== record.archivedAt)) {
      throw new Error("Backup record has invalid archive metadata in " + storeName + ".");
    }
    const prefix = globalThis.TBValidation.getSchema(storeName).referencePrefix || "REC";
    if ((!legacy && typeof record.reference !== "string") ||
        (record.reference !== undefined && (typeof record.reference !== "string" || !new RegExp("^" + prefix + "-\\d{4}-\\d{6}$").test(record.reference)))) {
      throw new Error("Backup record has a missing or invalid register reference in " + storeName + ".");
    }
    if (record.reference !== undefined) {
      if (references.has(record.reference)) throw new Error("Backup contains duplicate register references in " + storeName + ".");
      references.add(record.reference);
    }
  }
  function validateSnapshotLinks(stores) {
    const linkTargets = {
      members: new Set(stores.members.map(record => record.id)),
      documents: new Set(stores.documents.map(record => record.id)),
      meetings: new Set(stores.meetings.map(record => record.id)),
      resolutions: new Set(stores.resolutions.map(record => record.id)),
      projects: new Set(stores.projects.map(record => record.id)),
      activities: new Set(stores.activities.map(record => record.id)),
      assets: new Set(stores.assets.map(record => record.id)),
      stakeholders: new Set(stores.stakeholders.map(record => record.id)),
      correspondence: new Set(stores.correspondence.map(record => record.id)),
      visitors: new Set(stores.visitors.map(record => record.id))
    };
    for (const proposal of stores.recordCorrections) {
      const targetStore = proposal.targetStore;
      if (!CORRECTABLE_STORES.has(targetStore) || !Array.isArray(stores[targetStore])) {
        throw new Error("Backup correction proposal points to an unsupported original register.");
      }
      const original = stores[targetStore].find(item => item.id === proposal.targetRecordId);
      if (!original || original.reference !== proposal.targetReference) {
        throw new Error("Backup correction proposal does not match an original record and reference.");
      }
    }
    for (const evidence of stores.evidenceLinks) {
      if (!EVIDENCE_TARGET_STORES.has(evidence.targetStore) || !Array.isArray(stores[evidence.targetStore])) {
        throw new Error("Backup evidence reference points to an unsupported target register.");
      }
      const target = stores[evidence.targetStore].find(item => item.id === evidence.targetRecordId);
      if (!target || target.reference !== evidence.targetReference) {
        throw new Error("Backup evidence reference does not match an existing target record.");
      }
      if (evidence.documentRecordId && !stores.documents.some(item => item.id === evidence.documentRecordId)) {
        throw new Error("Backup evidence reference points to a missing document register record.");
      }
    }
    for (const [storeName, links] of Object.entries(RECORD_LINKS)) {
      for (const record of stores[storeName]) {
        for (const [field, targetStore] of Object.entries(links)) {
          const targetId = record[field];
          if (targetId !== undefined && targetId !== null && targetId !== "" && !linkTargets[targetStore].has(targetId)) {
            throw new Error("Backup contains a broken link: " + storeName + "." + field + " does not match an existing " + targetStore + " record.");
          }
        }
      }
    }
  }
  function openDatabase() {
    if (!("indexedDB" in globalThis)) return Promise.reject(new Error("This browser does not support IndexedDB."));
    if (!openPromise) {
      openPromise = new Promise((resolve, reject) => {
        const request = indexedDB.open(DB_NAME, DB_VERSION);
        request.onupgradeneeded = (event) => {
          const db = request.result;
          const upgradeTx = request.transaction;
          // Version 8 adds the linked membership-status history register. This is additive:
          // retain existing stores and records, create missing registers, and repair indexes.
          for (const name of STORES) {
            const store = db.objectStoreNames.contains(name)
              ? upgradeTx.objectStore(name)
              : db.createObjectStore(name, { keyPath: "id" });
            for (const [indexName, keyPath] of [
              ["vdcId", "vdcId"], ["status", "status"], ["createdAt", "createdAt"],
              ["updatedAt", "updatedAt"], ["reference", "reference"]
            ]) {
              if (!store.indexNames.contains(indexName)) {
                store.createIndex(indexName, keyPath, { unique: false });
              }
            }
          }
          // Future structural changes must be added as explicit oldVersion
          // migrations here; never delete/recreate a store to change its shape.
          void event.oldVersion;
        };
        request.onsuccess = () => {
          const db = request.result;
          db.onversionchange = () => { db.close(); openPromise = null; };
          resolve(db);
        };
        request.onerror = () => { openPromise = null; reject(request.error || new Error("Could not open local database.")); };
        request.onblocked = () => { openPromise = null; reject(new Error("Database upgrade is blocked by another open app tab. Close other tabs and retry.")); };
      });
    }
    return openPromise;
  }
  async function addRecord(storeName, input) {
    requireStore(storeName);
    if (FINANCE_STORES.has(storeName)) requireFinanceWorkflow();
    if (storeName === "memberStatusHistory") throw new Error("Membership status history entries are created only by the atomic Membership Lifecycle workflow.");
    if (!input || typeof input !== "object" || Array.isArray(input)) throw new Error("A record object is required.");
    for (const key of ["id", "createdAt", "updatedAt", "status", "localOnly", "vdcId", "reference", "legacyRecord"]) {
      if (Object.prototype.hasOwnProperty.call(input, key)) throw new Error("System-managed field cannot be supplied: " + key);
    }
    if (!globalThis.TBValidation) throw new Error("Record validation is not loaded. Reload the app and try again.");
    const validationErrors = globalThis.TBValidation.validate(storeName, input, false);
    if (validationErrors.length) throw new Error(validationErrors.join(" "));
    await validateRecordLinks(storeName, input);
    if (storeName === "recordCorrections") await validateCorrectionTarget(input);
    if (storeName === "evidenceLinks") await validateEvidenceLink(input);
    const db = await openDatabase();
    const tx = db.transaction([storeName, "auditEvents"], "readwrite");
    const now = new Date().toISOString();
    const year = now.slice(0, 4);
    const prefix = (globalThis.TBValidation.getSchema(storeName) || {}).referencePrefix || "REC";
    const register = tx.objectStore(storeName);
    const existing = await requestResult(register.getAll());
    const pattern = new RegExp("^" + prefix + "-" + year + "-(\\d+)$");
    const highest = existing.reduce((max, item) => {
      const match = pattern.exec(String(item.reference || ""));
      return match ? Math.max(max, Number(match[1])) : max;
    }, 0);
    const record = {
      ...input, id: newId(), reference: prefix + "-" + year + "-" + String(highest + 1).padStart(6, "0"),
      createdAt: now, updatedAt: now, status: "draft", localOnly: true
    };
    const audit = { id: newId(), action: "record_created", store: storeName, recordId: record.id, reference: record.reference, occurredAt: now, localOnly: true };
    register.add(record);
    tx.objectStore("auditEvents").add(audit);
    await transactionDone(tx);
    return record;
  }
  async function getRecord(storeName, id) {
    requireStore(storeName);
    if (FINANCE_STORES.has(storeName)) requireFinanceWorkflow();
    const db = await openDatabase();
    const tx = db.transaction(storeName, "readonly");
    return requestResult(tx.objectStore(storeName).get(id));
  }
  async function listRecords(storeName, options = {}) {
    requireStore(storeName);
    if (FINANCE_STORES.has(storeName)) requireFinanceWorkflow();
    const db = await openDatabase();
    const tx = db.transaction(storeName, "readonly");
    const store = tx.objectStore(storeName);
    const records = options.status ? await requestResult(store.index("status").getAll(options.status)) : await requestResult(store.getAll());
    const visibleRecords = options.includeArchived ? records : records.filter(item => !item.archivedAt);
    const filtered = options.vdcId ? visibleRecords.filter(item => item.vdcId === options.vdcId) : visibleRecords;
    filtered.sort((a,b) => String(b.updatedAt || "").localeCompare(String(a.updatedAt || "")));
    return options.limit ? filtered.slice(0, Math.max(1, Number(options.limit))) : filtered;
  }
  async function updateDraft(storeName, id, changes) {
    requireStore(storeName);
    if (FINANCE_STORES.has(storeName)) requireFinanceWorkflow();
    if (storeName === "memberStatusHistory") throw new Error("Membership status history is immutable. Record a new transition through Membership Lifecycle instead.");
    if (!changes || typeof changes !== "object" || Array.isArray(changes)) throw new Error("A changes object is required.");
    if (["id","createdAt","updatedAt","status","localOnly","vdcId","reference","legacyRecord"].some((key) => Object.prototype.hasOwnProperty.call(changes, key))) {
      throw new Error("Identity, timestamps, status, VDC ownership and storage metadata cannot be changed through this operation.");
    }
    const current = await getRecord(storeName, id);
    if (!current) throw new Error("Record not found.");
    if (storeName === "members" && ["membershipStatus","statusEffectiveDate","statusChangeReason","statusChangeDetails"].some(key => Object.prototype.hasOwnProperty.call(changes, key))) throw new Error("Membership status must be changed through the dedicated transition workflow so its history and member record are saved together.");
    if (storeName === "recordCorrections" &&
        ["targetStore","targetRecordId","targetReference"].some(key => Object.prototype.hasOwnProperty.call(changes, key))) {
      throw new Error("The original record link on a correction proposal cannot be changed.");
    }
    if (current.archivedAt) throw new Error("Archived records must be restored before editing.");
    if (current.status !== "draft") throw new Error("Only draft records can be edited. Preserve submitted or approved records and create a traceable correction instead.");
    const updated = { ...current, ...changes, updatedAt: new Date().toISOString() };
    if (!globalThis.TBValidation) throw new Error("Record validation is not loaded. Reload the app and try again.");
    const businessData = { ...updated };
    for (const key of ["id","createdAt","updatedAt","status","localOnly","vdcId","reference","legacyRecord","archivedAt"]) delete businessData[key];
    const validationErrors = globalThis.TBValidation.validate(storeName, businessData, false);
    if (validationErrors.length) throw new Error(validationErrors.join(" "));
    await validateRecordLinks(storeName, updated);
    if (storeName === "recordCorrections") await validateCorrectionTarget(updated);
    if (storeName === "evidenceLinks") await validateEvidenceLink(updated);
    const db = await openDatabase();
    const tx = db.transaction([storeName, "auditEvents"], "readwrite");
    const store = tx.objectStore(storeName);
    const latest = await requestResult(store.get(id));
    if (!latest) { tx.abort(); throw new Error("Record not found."); }
    if (latest.archivedAt) { tx.abort(); throw new Error("Archived records must be restored before editing."); }
    if (latest.status !== "draft") { tx.abort(); throw new Error("Only draft records can be edited. Preserve submitted or approved records and create a traceable correction instead."); }
    const finalRecord = { ...latest, ...changes, updatedAt: new Date().toISOString() };
    const finalBusinessData = { ...finalRecord };
    for (const key of ["id","createdAt","updatedAt","status","localOnly","vdcId","reference","legacyRecord","archivedAt"]) delete finalBusinessData[key];
    const finalErrors = globalThis.TBValidation.validate(storeName, finalBusinessData, false);
    if (finalErrors.length) { tx.abort(); throw new Error(finalErrors.join(" ")); }
    store.put(finalRecord);
    tx.objectStore("auditEvents").add({
      id: newId(), action: "record_updated", store: storeName, recordId: id,
      changedFields: Object.keys(changes), occurredAt: finalRecord.updatedAt, localOnly: true
    });
    await transactionDone(tx);
    return finalRecord;
  }
  async function transitionMemberStatus(memberId, input) {
    if (!input || typeof input !== "object" || Array.isArray(input)) throw new Error("Status transition details are required.");
    const allowed = ["newStatus","effectiveDate","changeReason","changeDetails","recordedBy","decisionReference"];
    if (Object.keys(input).some(key => !allowed.includes(key))) throw new Error("Unsupported membership transition field.");
    const db = await openDatabase();
    const tx = db.transaction(["members","memberStatusHistory","auditEvents"], "readwrite");
    const done = transactionDone(tx);
    try {
      const members = tx.objectStore("members");
      const historyStore = tx.objectStore("memberStatusHistory");
      const member = await requestResult(members.get(memberId));
      if (!member) throw new Error("Member record not found.");
      if (member.archivedAt) throw new Error("Restore the member record before recording a status transition.");
      if (member.status !== "draft") throw new Error("Only local draft member records can be transitioned in this preview.");
      if (!member.membershipStatus) throw new Error("Set and verify the member's current status before recording a transition.");
      if (member.membershipStatus === "deceased") throw new Error("A deceased member record is terminal in this workflow and cannot be reinstated.");
      const entries = await requestResult(historyStore.getAll());
      const memberHistory = entries.filter(item => item.memberId === memberId && !item.archivedAt)
        .sort((a,b) => String(b.effectiveDate || "").localeCompare(String(a.effectiveDate || "")));
      const latestHistory = memberHistory[0];
      if (latestHistory && latestHistory.newStatus !== member.membershipStatus) throw new Error("The current member status does not match the latest status-history entry. Resolve the discrepancy through the correction and verification process first.");
      if (input.changeReason === "reinstatement" && !["inactive","suspended","pending"].includes(member.membershipStatus)) throw new Error("Reinstatement is only available from inactive, suspended or pending status.");
      if (input.changeReason === "temporary_suspension" && member.membershipStatus !== "active") throw new Error("Temporary suspension can only be recorded from active membership status.");
      if (input.changeReason === "voluntary_withdrawal" && member.membershipStatus !== "active") throw new Error("Voluntary withdrawal can only be recorded from active membership status.");
      const effectiveDate = input.effectiveDate;
      if (typeof effectiveDate !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(effectiveDate) ||
          !Number.isFinite(Date.parse(effectiveDate + "T00:00:00Z")) ||
          new Date(effectiveDate + "T00:00:00Z").toISOString().slice(0,10) !== effectiveDate) throw new Error("Enter a valid effective date in YYYY-MM-DD format.");
      if (member.joinedOn && effectiveDate < member.joinedOn) throw new Error("The effective date cannot be earlier than the member's joining date.");
      if (member.statusEffectiveDate && effectiveDate < member.statusEffectiveDate) throw new Error("A new status transition cannot predate the member's current recorded status date.");
      if (latestHistory && effectiveDate < latestHistory.effectiveDate) throw new Error("A new status transition cannot predate the latest recorded transition.");
      const historyInput = {
        memberId, effectiveDate, previousStatus: member.membershipStatus, newStatus: input.newStatus,
        changeReason: input.changeReason, changeDetails: input.changeDetails || "",
        recordedBy: input.recordedBy, decisionReference: input.decisionReference || ""
      };
      const errors = globalThis.TBValidation.validate("memberStatusHistory", historyInput, false);
      if (errors.length) throw new Error(errors.join(" "));
      if (!historyInput.recordedBy || !historyInput.recordedBy.trim()) throw new Error("Officer recording the status transition is required.");
      const updatedMember = { ...member, membershipStatus: input.newStatus, statusEffectiveDate: effectiveDate,
        statusChangeReason: input.changeReason, statusChangeDetails: input.changeDetails || "", updatedAt: new Date().toISOString() };
      const memberData = { ...updatedMember };
      for (const key of ["id","createdAt","updatedAt","status","localOnly","vdcId","reference","legacyRecord","archivedAt"]) delete memberData[key];
      const memberErrors = globalThis.TBValidation.validate("members", memberData, false);
      if (memberErrors.length) throw new Error(memberErrors.join(" "));
      const now = new Date().toISOString(), year = now.slice(0,4), pattern = new RegExp("^MSH-" + year + "-(\\d+)$");
      const highest = entries.reduce((max,item) => { const match = pattern.exec(String(item.reference || "")); return match ? Math.max(max,Number(match[1])) : max; },0);
      const historyRecord = { ...historyInput, id:newId(), reference:"MSH-" + year + "-" + String(highest+1).padStart(6,"0"),
        createdAt:now, updatedAt:now, status:"draft", localOnly:true };
      members.put(updatedMember);
      historyStore.add(historyRecord);
      const audit = tx.objectStore("auditEvents");
      audit.add({ id:newId(), action:"record_updated", store:"members", recordId:memberId,
        changedFields:["membershipStatus","statusEffectiveDate","statusChangeReason","statusChangeDetails"], occurredAt:now, localOnly:true });
      audit.add({ id:newId(), action:"record_created", store:"memberStatusHistory", recordId:historyRecord.id,
        reference:historyRecord.reference, occurredAt:now, localOnly:true });
      await done;
      return { member:updatedMember, history:historyRecord };
    } catch (error) {
      try { tx.abort(); } catch (_) {}
      await done.catch(() => {});
      throw error;
    }
  }
  async function archiveRecord(storeName, id) {
    requireStore(storeName);
    if (FINANCE_STORES.has(storeName)) requireFinanceWorkflow();
    if (storeName === "members") throw new Error("Member records are retained as permanent identity records. Use the membership status workflow instead of archiving a member.");
    if (storeName === "memberStatusHistory") throw new Error("Membership status history is retained permanently and cannot be archived.");
    if (["recordCorrections","evidenceLinks"].includes(storeName)) {
      throw new Error("Correction and evidence-reference records cannot be archived in this preview.");
    }
    const db = await openDatabase();
    const tx = db.transaction([storeName, "auditEvents"], "readwrite");
    const done = transactionDone(tx);
    try {
      const store = tx.objectStore(storeName);
      const record = await requestResult(store.get(id));
      if (!record) throw new Error("Record not found.");
      if (record.archivedAt) throw new Error("This record is already archived.");
      if (record.status !== "draft") throw new Error("Only local draft records can be archived in this preview.");
      const archivedAt = new Date().toISOString();
      store.put({ ...record, archivedAt });
      tx.objectStore("auditEvents").add({
        id: newId(), action: "record_archived", store: storeName, recordId: id,
        reference: record.reference, occurredAt: archivedAt, localOnly: true
      });
      await done;
      return { id, reference: record.reference, archivedAt };
    } catch (error) {
      try { tx.abort(); } catch (_) {}
      await done.catch(() => {});
      throw error;
    }
  }
  async function restoreArchivedRecord(storeName, id) {
    requireStore(storeName);
    if (FINANCE_STORES.has(storeName)) requireFinanceWorkflow();
    if (["recordCorrections","evidenceLinks"].includes(storeName)) {
      throw new Error("Correction and evidence-reference records cannot be restored through this operation.");
    }
    const db = await openDatabase();
    const tx = db.transaction([storeName, "auditEvents"], "readwrite");
    const done = transactionDone(tx);
    try {
      const store = tx.objectStore(storeName);
      const record = await requestResult(store.get(id));
      if (!record) throw new Error("Record not found.");
      if (!record.archivedAt) throw new Error("This record is not archived.");
      const restoredAt = new Date().toISOString();
      const restored = { ...record };
      delete restored.archivedAt;
      store.put(restored);
      tx.objectStore("auditEvents").add({
        id: newId(), action: "record_restored", store: storeName, recordId: id,
        reference: record.reference, occurredAt: restoredAt, localOnly: true
      });
      await done;
      return { id, reference: record.reference, restoredAt };
    } catch (error) {
      try { tx.abort(); } catch (_) {}
      await done.catch(() => {});
      throw error;
    }
  }
  async function listAuditEvents(limit = 100) {
    const db = await openDatabase();
    const tx = db.transaction("auditEvents", "readonly");
    const all = await requestResult(tx.objectStore("auditEvents").getAll());
    all.sort((a,b) => String(b.occurredAt || "").localeCompare(String(a.occurredAt || "")));
    return all.slice(0, Math.max(1, Number(limit)));
  }
  async function listRecordHistory(storeName, recordId) {
    requireStore(storeName);
    if (typeof recordId !== "string" || !recordId.trim()) {
      throw new Error("A valid record ID is required to read its local history.");
    }
    const db = await openDatabase();
    const tx = db.transaction("auditEvents", "readonly");
    const events = await requestResult(tx.objectStore("auditEvents").getAll());
    return events
      .filter(event => event && event.store === storeName && event.recordId === recordId)
      .sort((a, b) => {
        const byTime = String(a.occurredAt || "").localeCompare(String(b.occurredAt || ""));
        if (byTime) return byTime;
        // If two events share the same millisecond timestamp, keep creation
        // ahead of edits; use the ID only as a deterministic final tie-breaker.
        const rank = action => action === "record_created" ? 0 : action === "record_updated" ? 1 : 2;
        return rank(a.action) - rank(b.action) || String(a.id || "").localeCompare(String(b.id || ""));
      })
      .map(event => ({
        action: event.action,
        occurredAt: event.occurredAt,
        changedFields: Array.isArray(event.changedFields) ? event.changedFields.slice() : [], reference: event.reference
      }));
  }
  async function exportSnapshot() {
    const db = await openDatabase();
    const tx = db.transaction(STORES, "readonly");
    const records = {};
    await Promise.all(STORES.map(async (name) => {
      records[name] = await requestResult(tx.objectStore(name).getAll());
      if (globalThis.TBValidation.getSchema(name)) {
        for (const record of records[name]) {
          const requiredMetadata = ["createdAt", "updatedAt", "status", "localOnly", "reference"];
          if (requiredMetadata.some(field => record[field] === undefined || record[field] === null || record[field] === "")) {
            record.legacyRecord = true;
          }
        }
      }
    }));
    return { format: "torro-bah-vdc-local-backup", version: 1, vdcIdentity: { id: "torro-bah-vdc", name: "Torro Bah VDC", district: "Lower Baddib District", region: "North Bank Region", country: "The Gambia" }, exportedAt: new Date().toISOString(), databaseVersion: DB_VERSION, stores: records };
  }
  async function restoreSnapshot(snapshot) {
    if (!snapshot || snapshot.format !== "torro-bah-vdc-local-backup" || snapshot.version !== 1 || !snapshot.stores || typeof snapshot.stores !== "object") {
      throw new Error("Backup contents are not a supported Torro Bah VDC snapshot.");
    }
    if (typeof snapshot.exportedAt !== "string" || !Number.isFinite(Date.parse(snapshot.exportedAt)) ||
        !Number.isInteger(snapshot.databaseVersion) || snapshot.databaseVersion < 1) {
      throw new Error("Restore blocked: backup export date or database version metadata is invalid.");
    }
    const identity = snapshot.vdcIdentity;
    if (!identity || identity.id !== "torro-bah-vdc" || identity.name !== "Torro Bah VDC" ||
        identity.district !== "Lower Baddib District" || identity.region !== "North Bank Region" ||
        identity.country !== "The Gambia") {
      throw new Error("Restore blocked: this backup does not contain the verified Torro Bah VDC identity. Older or differently identified backups may be previewed, but cannot be restored by this app.");
    }
    for (const storeName of STORES) {
      for (const record of snapshot.stores[storeName] || []) {
        if (record && record.vdcId !== undefined && record.vdcId !== null && record.vdcId !== "" && record.vdcId !== "torro-bah-vdc") {
          throw new Error("Restore blocked: a record in " + storeName + " is labelled for a different VDC.");
        }
      }
    }
    const keys = Object.keys(snapshot.stores).sort();
    const expected = STORES.slice().sort();
    const legacyV3 = expected.filter(name => name !== "evidenceLinks");
    const legacyV2 = expected.filter(name => !["recordCorrections","evidenceLinks"].includes(name));
    const isLegacyV3 = keys.length === legacyV3.length && keys.every((key, index) => key === legacyV3[index]);
    const isLegacyV2 = keys.length === legacyV2.length && keys.every((key, index) => key === legacyV2[index]);
    if (!isLegacyV3 && !isLegacyV2 && (keys.length !== expected.length || keys.some((key, index) => key !== expected[index]))) {
      throw new Error("Backup register list does not match this app version.");
    }
    if (isLegacyV2) snapshot.stores.recordCorrections = [];
    if (isLegacyV3 || isLegacyV2) snapshot.stores.evidenceLinks = [];
    for (const name of STORES) {
      if (!Array.isArray(snapshot.stores[name])) throw new Error("Backup register is missing or malformed: " + name);
      if (FINANCE_STORES.has(name) && snapshot.stores[name].length > 0) requireFinanceWorkflow();
      const seen = new Set();
      const references = new Set();
      for (const record of snapshot.stores[name]) {
        if (!record || typeof record !== "object" || typeof record.id !== "string" || !record.id) throw new Error("Backup contains a record without a valid ID in " + name);
        if (seen.has(record.id)) throw new Error("Backup contains duplicate record IDs in " + name);
        seen.add(record.id);
        validateRecordMetadata(name, record, references);
        if (name !== "auditEvents" && name !== "syncQueue" && name !== "appMeta") {
          if (!globalThis.TBValidation) throw new Error("Record validation is unavailable; backup restore is blocked.");
          const businessData = { ...record };
          for (const key of ["id","createdAt","updatedAt","status","localOnly","vdcId","reference","legacyRecord","archivedAt"]) delete businessData[key];
          const errors = globalThis.TBValidation.validate(name, businessData, false);
          if (errors.length) throw new Error("Backup record failed validation in " + name + ": " + errors.join(" "));
        }
      }
    }
    // Audit history is operational metadata, not proof of identity or tamper resistance.
    // Validate its references and changed fields before accepting the snapshot.
    // This preview has no implemented sync queue or app metadata format.
    // Reject non-empty reserved stores rather than restoring opaque unsupported payloads.
    for (const reservedStore of ["syncQueue", "appMeta"]) {
      if (snapshot.stores[reservedStore].length) {
        throw new Error("Backup contains unsupported data in reserved register: " + reservedStore + ".");
      }
    }
    const allowedAuditStores = new Set(STORES.filter(name => !["auditEvents","syncQueue","appMeta"].includes(name)));
    const auditIds = new Set();
    const auditByRecord = new Map();
    for (const event of snapshot.stores.auditEvents) {
      if (!event || typeof event !== "object" || typeof event.id !== "string" || !event.id ||
          !["record_created","record_updated","record_archived","record_restored"].includes(event.action) ||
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
      if (event.action === "record_archived" || event.action === "record_restored") {
        if (event.reference !== target.reference) {
          throw new Error("Backup archive history reference does not match its original record.");
        }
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
      const lifecycle = events.filter(event => ["record_created","record_archived","record_restored"].includes(event.action))
        .sort((left,right) => left.occurredAt.localeCompare(right.occurredAt));
      let archived = false;
      let lastArchive = null;
      for (const event of lifecycle) {
        if (event.action === "record_archived") {
          if (archived) throw new Error("Backup contains repeated archive events without an intervening restore.");
          archived = true;
          lastArchive = event;
        } else if (event.action === "record_restored") {
          if (!archived) throw new Error("Backup contains a restore event without a preceding archive.");
          archived = false;
          lastArchive = null;
        }
      }
      const targetRecord = snapshot.stores[events[0].store].find(record => record.id === events[0].recordId);
      if (archived && (!targetRecord.archivedAt || !lastArchive || targetRecord.archivedAt !== lastArchive.occurredAt)) {
        throw new Error("Backup final archive state does not match the latest archive event.");
      }
      if (!archived && targetRecord.archivedAt) {
        throw new Error("Backup record is marked archived without a matching final archive event.");
      }
      if (updates.length && events.some(event => event.action === "record_updated") &&
          events.some(event => event.action === "record_created") &&
          updates[0].occurredAt < creation.occurredAt) {
        throw new Error("Backup record update history predates its creation event.");
      }
      if (updates.length && events[0] && updates[updates.length - 1].occurredAt !==
          snapshot.stores[events[0].store].find(record => record.id === events[0].recordId).updatedAt) {
        throw new Error("Backup latest audit update does not match the saved record update time.");
      }
      if (!updates.length && creation) {
        const target = snapshot.stores[events[0].store].find(record => record.id === events[0].recordId);
        if (target.updatedAt !== undefined && target.updatedAt !== creation.occurredAt) {
          throw new Error("Backup record update time has no matching edit event.");
        }
      }
    }
    validateSnapshotLinks(snapshot.stores);
    const db = await openDatabase();
    const tx = db.transaction(STORES, "readwrite");
    const done = transactionDone(tx);
    try {
      const counts = await Promise.all(STORES.map(name => requestResult(tx.objectStore(name).count())));
      if (counts.some(count => count > 0)) {
        tx.abort();
        await done.catch(() => {});
        throw new Error("Restore stopped: this device already contains local records. Export them first and use an empty browser profile/device for restoration. Existing data has not been overwritten.");
      }
      for (const name of STORES) {
        const store = tx.objectStore(name);
        for (const record of snapshot.stores[name]) store.add(record);
      }
      await done;
      return { restoredStores: STORES.length, restoredRecords: STORES.reduce((sum, name) => sum + snapshot.stores[name].length, 0) };
    } catch (error) {
      try { tx.abort(); } catch (_) {}
      await done.catch(() => {});
      throw error;
    }
  }
  async function databaseStatus() {
    const db = await openDatabase();
    return { name: DB_NAME, version: db.version, stores: Array.from(db.objectStoreNames), mode: "local-only", encrypted: false, syncEnabled: false };
  }
  globalThis.TBRecords = Object.freeze({
    stores: Object.freeze(STORES.slice()),
    open: openDatabase,
    status: databaseStatus,
    addRecord,
    getRecord,
    listRecords,
    updateDraft,
    transitionMemberStatus,
    archiveRecord,
    restoreArchivedRecord,
    listAuditEvents,
    listRecordHistory,
    exportSnapshot,
    restoreSnapshot
  });
})();
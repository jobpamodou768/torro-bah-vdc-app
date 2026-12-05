/* Run with: node tests/interim-backup-crypto.test.js
 * Uses Node's built-in Web Crypto API and assert; no dependencies or paid services.
 */
"use strict";
const assert = require("node:assert/strict");
const stores = [
  "members","officerAppointments","committees","meetings","agendaItems","attendance","minutes",
  "resolutions","actionItems","correspondence","documents","documentVersions","projects",
  "projectMilestones","activities","progressUpdates","financialEntries","paymentRequests",
  "financialVerifications","financialApprovals","cashbookPeriods","assets","assetMovements",
  "assetMaintenance","visitors","stakeholders","engagements","auditEvents","syncQueue","appMeta"
];
const snapshot = {
  format: "torro-bah-vdc-local-backup", version: 1, exportedAt: "2026-12-05T00:00:00.000Z",
  databaseVersion: 1, stores: Object.fromEntries(stores.map(name => [name, []]))
};
snapshot.stores.meetings.push({
  id: "synthetic-meeting-1", meetingTitle: "Synthetic test", meetingDate: "2026-12-05",
  venue: "Test venue", createdAt: "2026-12-05T00:00:00.000Z",
  updatedAt: "2026-12-05T00:00:00.000Z", status: "draft", localOnly: true
});
globalThis.TBRecords = {
  stores,
  exportSnapshot: async () => snapshot,
  restoreSnapshot: async value => ({
    restoredStores: stores.length,
    restoredRecords: stores.reduce((count, name) => count + value.stores[name].length, 0)
  })
};
globalThis.TBValidation = {
  getSchema: name => name === "meetings" ? { fields: { meetingTitle: {} } } : null,
  validate: (name, record) => name === "meetings" && record.meetingTitle ? [] : ["Invalid synthetic record"]
};
require("../interim-app/backup.js");

(async () => {
  const passphrase = "synthetic passphrase 2026";
  const encrypted = await TBBackup.createEncryptedBackup(passphrase);
  const preview = await TBBackup.previewEncryptedBackup(encrypted, passphrase);
  assert.equal(preview.totalRecords, 1);
  assert.equal(preview.counts.meetings, 1);
  assert.equal(preview.encrypted, true);
  await assert.rejects(() => TBBackup.previewEncryptedBackup(encrypted, "incorrect passphrase 2026"));
  const tampered = JSON.parse(encrypted);
  tampered.ciphertext = tampered.ciphertext.slice(0, -4) + "AAAA";
  await assert.rejects(() => TBBackup.previewEncryptedBackup(JSON.stringify(tampered), passphrase));
  const restored = await TBBackup.restoreEncryptedBackup(encrypted, passphrase);
  assert.equal(restored.restoredRecords, 1);
  assert.equal(restored.restoredStores, stores.length);
  await assert.rejects(() => TBBackup.createEncryptedBackup("short"));
  snapshot.stores.appMeta.push({ id: "synthetic-oversize-snapshot", payload: "x".repeat(38 * 1024 * 1024) });
  await assert.rejects(() => TBBackup.createEncryptedBackup(passphrase), /safe plaintext limit/);
  console.log("Encrypted backup crypto tests passed.");
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});

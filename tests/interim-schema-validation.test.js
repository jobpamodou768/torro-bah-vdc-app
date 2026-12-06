/* Run with: node tests/interim-schema-validation.test.js
 * Uses Node's built-in assert; no package installation or paid service required.
 */
"use strict";
const assert = require("node:assert/strict");
require("../interim-app/schemas.js");
const validate = globalThis.TBValidation.validate;

const validMeeting = {
  meetingTitle: "Monthly VDC meeting",
  meetingDate: "2026-12-05",
  venue: "Village Bantaba",
  meetingType: "ordinary",
  meetingStatus: "scheduled"
};
assert.deepEqual(validate("meetings", validMeeting), []);
assert.ok(validate("meetings", { ...validMeeting, meetingTitle: "" }).some(x => x.includes("Meeting title is required")));
assert.ok(validate("meetings", { ...validMeeting, meetingDate: "2026-02-31" }).some(x => x.includes("valid YYYY-MM-DD")));
assert.ok(validate("meetings", { ...validMeeting, meetingDate: "05/12/2026" }).length > 0);
assert.ok(validate("meetings", { ...validMeeting, meetingType: "invented" }).length > 0);
assert.ok(validate("members", { fullName: "A".repeat(161) }).length > 0);
assert.ok(validate("financialEntries", {
  entryDate: "2026-12-05", entryType: "income", description: "Test",
  amount: -1, currency: "GMD", preparedBy: "Synthetic test"
}).some(x => x.includes("Amount must be a valid number")));
assert.ok(validate("financialEntries", {
  entryDate: "2026-12-05", entryType: "income", description: "Test",
  amount: true, currency: "GMD", preparedBy: "Synthetic test"
}).some(x => x.includes("Amount must be a valid number")));
assert.ok(validate("financialEntries", {
  entryDate: "2026-12-05", entryType: "income", description: "Test",
  amount: "12.50", currency: "GMD", preparedBy: "Synthetic test"
}).length === 0);
assert.ok(validate("agendaItems", {
  meetingId: "synthetic-meeting", title: "Test agenda item", itemOrder: 1.5
}).some(x => x.includes("whole number")));
assert.ok(validate("agendaItems", {
  meetingId: "synthetic-meeting", title: "Test agenda item", itemOrder: true
}).some(x => x.includes("whole number")));
assert.deepEqual(validate("meetings", { meetingTitle: "Partial" }, true), []);
assert.ok(validate("meetings", { ...validMeeting, meetingTitle: "   " }).some(x => x.includes("Meeting title is required")));
assert.ok(validate("meetings", { ...validMeeting, status: "approved" }).some(x => x.includes("Unknown or protected field")));
assert.equal(Object.hasOwn(globalThis.TBValidation.getSchema("financialEntries").fields, "status"), false);
assert.equal(Object.hasOwn(globalThis.TBValidation.getSchema("financialEntries").fields, "workflowStatus"), true);
assert.equal(Object.keys(globalThis.TBValidation.schemas).length, 29);
console.log("Interim register schema validation tests passed.");

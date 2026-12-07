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
const validHandover = {
  handoverType: "change_of_office", handoverDate: "2026-12-07", venue: "Village Bantaba",
  outgoingOfficer: "Synthetic outgoing officer", outgoingPosition: "Outgoing Chairperson",
  incomingOfficer: "Synthetic incoming officer", incomingPosition: "Incoming Chairperson",
  handoverScope: "Synthetic test of handover register"
};
assert.deepEqual(validate("handovers", validHandover), []);
assert.ok(validate("handovers", { ...validHandover, incomingPosition: "" }).some(x => x.includes("Incoming position is required")));
assert.ok(validate("handovers", { ...validHandover, handoverDate: "2026-02-31" }).some(x => x.includes("valid YYYY-MM-DD")));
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
const validProjectDates = {
  name: "Synthetic project", startDate: "2026-01-01", targetEndDate: "2026-12-31"
};
assert.deepEqual(validate("projects", validProjectDates), []);
assert.ok(validate("projects", { ...validProjectDates, targetEndDate: "2025-12-31" }).some(x => x.includes("Target end date cannot be earlier than Start date")));
assert.ok(validate("projects", { name: "Historical project", targetEndDate: "1998-01-01" }).length === 0);
assert.ok(validate("cashbookPeriods", {
  periodStart: "2026-12-01", periodEnd: "2026-11-30", openingBalance: 0, preparedBy: "Synthetic"
}).some(x => x.includes("Period end cannot be earlier than Period start")));
assert.ok(validate("officerAppointments", {
  memberId: "synthetic-member", position: "Test role", appointedOn: "2026-06-01", termEnd: "2026-05-31"
}).some(x => x.includes("Term end cannot be earlier than Appointment date")));
assert.ok(validate("correspondence", {
  direction: "incoming", subject: "Test", correspondent: "Synthetic", correspondenceDate: "2026-12-10",
  followUpDate: "2026-12-09", confidentiality: "internal"
}).some(x => x.includes("Follow-up date cannot be earlier than Date")));
assert.deepEqual(validate("meetings", { meetingTitle: "Partial" }, true), []);
assert.ok(validate("meetings", { ...validMeeting, meetingTitle: "   " }).some(x => x.includes("Meeting title is required")));
assert.ok(validate("meetings", { ...validMeeting, status: "approved" }).some(x => x.includes("Unknown or protected field")));
assert.equal(Object.hasOwn(globalThis.TBValidation.getSchema("financialEntries").fields, "status"), false);
assert.equal(Object.hasOwn(globalThis.TBValidation.getSchema("financialEntries").fields, "workflowStatus"), true);
assert.equal(Object.keys(globalThis.TBValidation.schemas).length, 30);
console.log("Interim register schema validation tests passed.");

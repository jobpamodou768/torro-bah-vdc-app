const moduleInfo = {
  dashboard: ["Overview", "The local record foundation is available for preview. Do not enter real or sensitive VDC information until the security and recovery release gates are passed."],
  members: ["Members", "Preview register for member details. Real personal information must not be entered until authentication, access controls and encryption are complete.", "members"],
  officers: ["Officers", "Maintain officer appointments separately from the membership register, including position, appointment date, term details and appointment status. Each appointment remains linked to its member record.", "officerAppointments"],
  memberStatusHistory: ["Membership Status History", "Read-only history of membership transitions. New entries are created only when the Membership Lifecycle workflow updates a member's current status.", "memberStatusHistory"],
  memberLifecycle: ["Membership Lifecycle", "Record reinstatement, withdrawal, suspension, administrative inactivation and deceased status changes through one linked, traceable workflow. Historical member records are retained."],
  memberCorrectionReviews: ["Membership Correction & Verification", "Track membership discrepancies, proposed corrections, evidence checks and references to separately recorded VDC decisions. This register records the process; it does not change member records or itself grant approval.", "memberCorrectionReviews"],
  handovers: ["Handover & Transition", "Record outgoing and incoming officers, registers and documents transferred, assets and keys, finance record references, pending projects, unresolved matters, acknowledgements, witnesses and follow-up. This is a local draft record only; it is not a verified signature or formal approval.", "handovers"],
  meetings: ["Meetings", "Save meeting records as local drafts. Submission, review and approval workflows are not yet implemented.", "meetings"],
  decisions: ["Decisions & Actions", "Save resolution records as local drafts. A saved resolution is not proof of formal adoption; decision verification is not yet implemented.", "resolutions"],
  correspondence: ["Correspondence", "Register incoming and outgoing correspondence, including follow-up and confidentiality classification.", "correspondence"],
  documents: ["Documents", "Register document metadata and link document-register entries to related records as evidence references. Classification labels are descriptive only; this local preview does not enforce who can view them. Do not enter real confidential or restricted material. File upload and evidence verification are disabled.", "documents"],
  projects: ["Projects & Activities", "Create project records and maintain milestones, activity logs and progress updates through the related registers.", "projects"],
  finance: ["Finance", "Finance entry is deliberately disabled in this preview. Treasurer preparation, Secretary General verification, Chairperson approval/rejection and independent Auditor review must be implemented and tested as enforceable controls before any financial records are entered."],
  assets: ["Assets & Property", "Register ownership, condition, custody, productive use, income-generating potential, authorisation and inspection of community assets.", "assets"],
  incomeActivities: ["Income-Generating Activities", "Register village enterprises and income-generating activities, their operators, VDC authorisation, intended beneficiaries, oversight and performance notes. Actual income and expenditure must be recorded only through the separately controlled Finance module; this register stores finance reference numbers only.", "incomeActivities"],
  visitors: ["Visitors", "Maintain a dated visit log, purpose, VDC officers receiving visitors, outcomes and follow-up actions. Contact details are optional personal data; use synthetic test data until authentication, access controls and encryption are complete.", "visitors"],
  stakeholders: ["Stakeholder Directory", "Maintain a directory of government institutions, NGOs, donors, businesses, community groups and other partners, including relationship status, areas of interest and responsible VDC officer. Contact details are personal data; use synthetic test data only.", "stakeholders"],
  engagements: ["Stakeholder Engagements", "Record meetings, village and site visits, calls, correspondence, consultations, outcomes, commitments and follow-up responsibilities. These entries remain local drafts and do not prove a formal VDC commitment or approval.", "engagements"],
  followUps: ["Follow-up Register", "Review scheduled visitor, stakeholder and engagement actions in one place. This is a derived view of existing local records; it does not create duplicate records or verify completion."],
  reports: ["Reports", "Generate local aggregate register summaries with optional creation-date filters and print/save as PDF. Personal details, document contents and finance records are excluded."],
  backup: ["Backup & Settings", "Experimental encrypted export and restore are available for testing only. They do not encrypt live browser storage, and the backup workflow has not yet passed full browser and device testing. Do not use this preview as the only copy of any record."]
};

const grid = document.querySelector("#module-grid");
const shell = document.querySelector(".shell");
const sectionHeading = document.querySelector(".section-heading");
const backToSections = document.querySelector("#back-to-sections");
const title = document.querySelector("#detail-title");
const description = document.querySelector("#detail-description");
const formHost = document.querySelector("#record-form");
const listHost = document.querySelector("#record-list");

// App-wide action feedback: every interactive action gets a visible state.
// Local section messages refine this central status to completed, cancelled or failed.
const operationStatus = document.querySelector("#operation-status");
let operationTimer = null;
let operationNumber = 0;

// Only forms changed since their last successful reset/save are treated as unsaved.
// This helper is shared by navigation guards and the before-unload warning.
function findUnsavedForms() {
  return Array.from(document.querySelectorAll('form[data-dirty="true"]'));
}
function setOperationStatus(state, heading, detail) {
  if (!operationStatus) return;
  operationNumber += 1;
  if (operationTimer) clearTimeout(operationTimer);
  operationStatus.dataset.state = state;
  const stateNode = operationStatus.querySelector("[data-operation-state]");
  const headingNode = operationStatus.querySelector("[data-operation-heading]");
  const detailNode = operationStatus.querySelector("[data-operation-detail]");
  const timeNode = operationStatus.querySelector("[data-operation-time]");
  if (stateNode) stateNode.textContent = ({
    "idle":"READY","in-progress":"IN PROGRESS","completed":"COMPLETED",
    "cancelled":"CANCELLED","failed":"FAILED"
  })[state] || "STATUS";
  if (headingNode) headingNode.textContent = heading || "App activity";
  if (detailNode) detailNode.textContent = detail || "";
  if (timeNode) timeNode.textContent = "Updated " + new Date().toLocaleTimeString();
  if (state === "in-progress") {
    const current = operationNumber;
    operationTimer = setTimeout(() => {
      if (current === operationNumber) {
        setOperationStatus("failed", "No completion confirmation received",
          "The app did not report an outcome. Check the relevant register or Downloads before repeating this action; it may have completed without a confirmation.");
      }
    }, 30000);
  }
}
function classifyOperationMessage(message) {
  const value = String(message || "").trim();
  if (!value) return;
  if (/selected file or passphrase changed/i.test(value)) {
    setOperationStatus("idle", "Preview needs refreshing", value);
  } else if (/\b(error|failed|failure|could not|couldn't|not completed|did not complete|blocked|unsupported|invalid|mismatch|stopped|unavailable|required|already recorded|distinct label|too large|at least|not found|missing|choose .* first)\b/i.test(value)) {
    setOperationStatus("failed", "Action failed", value);
  } else if (/\b(cancelled|canceled|not saved|no change was made)\b/i.test(value)) {
    setOperationStatus("cancelled", "Action cancelled", value);
  } else if (/\b(validating|saving|encrypting|decrypting|restoring|reviewing|loading|checking|generating|preparing|building|verifying)\b/i.test(value)) {
    setOperationStatus("in-progress", "Action in progress", value);
  } else if (/\b(saved|restore complete|restored|generated|verified|preview only|report ready|no issues were detected|review complete)\b/i.test(value)) {
    setOperationStatus("completed", "Action completed", value);
  }
}
document.addEventListener("input", event => {
  const form = event.target && event.target.closest ? event.target.closest("form") : null;
  if (form) form.dataset.dirty = "true";
}, true);
document.addEventListener("change", event => {
  const form = event.target && event.target.closest ? event.target.closest("form") : null;
  if (form) form.dataset.dirty = "true";
}, true);
document.addEventListener("reset", event => {
  if (event.target && event.target.matches && event.target.matches("form")) event.target.dataset.dirty = "false";
}, true);
window.addEventListener("beforeunload", event => {
  if (!findUnsavedForms().length) return;
  event.preventDefault();
  event.returnValue = "";
});
document.addEventListener("click", event => {
  const target = event.target && event.target.closest ? event.target : event.target && event.target.parentElement;
  const button = target && target.closest ? target.closest("button") : null;
  if (!button || button.disabled) return;
  const dirtyForms = findUnsavedForms().filter(form => !form.contains(button));
  if (dirtyForms.length) {
    const count = dirtyForms.length;
    const proceed = window.confirm("You have " + count + " form(s) with unsaved information. If you continue, those entries will be discarded. Choose Cancel to stay and keep them. Continue?");
    if (!proceed) {
      event.preventDefault();
      event.stopImmediatePropagation();
      return;
    }
    dirtyForms.forEach(form => { form.dataset.dirty = "false"; });
    setOperationStatus("completed", "Unsaved information discarded after confirmation",
      "You confirmed leaving the form(s). The unsaved entries were not saved.");
  }
  if (button.closest("#module-grid")) return;
  const label = (button.textContent || button.getAttribute("aria-label") || "App action").trim();
  setOperationStatus("in-progress", label, "The app has received your request. Please wait for a completion, cancellation or failure message.");
}, true);
document.addEventListener("submit", event => {
  const form = event.target;
  const submitter = event.submitter;
  const label = submitter && submitter.textContent ? submitter.textContent.trim() : "Form submission";
  setOperationStatus("in-progress", label, "Validating the information and processing the request.");
}, true);
document.addEventListener("invalid", event => {
  const control = event.target;
  const label = control && (control.getAttribute("aria-label") || control.name || control.id) || "Required information";
  setOperationStatus("failed", "Form needs correction",
    label + ": " + (control.validationMessage || "Please check this field and try again."));
}, true);
const operationObserver = new MutationObserver(mutations => {
  const changedFeedback = new Set();
  let listChanged = false;
  let reportChanged = false;
  for (const mutation of mutations) {
    const target = mutation.target;
    const elementTarget = target && target.nodeType === 1 ? target : target && target.parentElement;
    const feedbackNode = elementTarget && elementTarget.closest
      ? elementTarget.closest(".form-feedback,.error-text") : null;
    if (feedbackNode) changedFeedback.add(feedbackNode);
    if (listHost && (target === listHost || listHost.contains(target))) listChanged = true;
    const reportHosts = Array.from(document.querySelectorAll(".report-output"));
    if (reportHosts.some(host => target === host || host.contains(target))) reportChanged = true;
    for (const added of Array.from(mutation.addedNodes || [])) {
      if (added.nodeType !== 1) continue;
      const reportHosts = Array.from(document.querySelectorAll(".report-output"));
      if (reportHosts.some(host => added === host || host.contains(added) || (added.contains && added.contains(host)))) reportChanged = true;
      if (added.matches && added.matches(".form-feedback,.error-text")) changedFeedback.add(added);
      if (added.querySelectorAll) added.querySelectorAll(".form-feedback,.error-text").forEach(node => changedFeedback.add(node));
    }
  }
  for (const node of changedFeedback) classifyOperationMessage(node.textContent || "");
  const reportHosts = Array.from(document.querySelectorAll(".report-output"));
  const reportText = reportHosts.map(host => host.textContent || "").join(" ");
  const reportHasError = reportHosts.some(host => host.querySelector(".error-text"));
  const reportHasResult = reportHosts.some(host =>
    host.querySelector(".report-group,.report-summary,.report-footnote") ||
    /action\(s\) shown|read-only consistency review|checked \d+ visitor|no follow-up actions match/i.test(host.textContent || "")
  );
  if (reportChanged && reportHosts.length && operationStatus && operationStatus.dataset.state === "in-progress" &&
      !reportHasError && reportHasResult) {
    setOperationStatus("completed", "Report or review completed",
      "The requested summary or review has been generated. Check the results displayed in this section.");
  }
  const listText = listHost && listHost.textContent || "";
  if (listChanged && (listText.includes("active record(s) shown") || (listHost && listHost.querySelector(".empty-state")))) {
    const heading = operationStatus && operationStatus.querySelector("[data-operation-heading]");
    if (operationStatus && operationStatus.dataset.state === "in-progress" &&
        /\b(archive|restore|save|refresh|record)\b/i.test(heading ? heading.textContent : "")) {
      setOperationStatus("completed", "Register updated",
        "The register has refreshed. Check the displayed records and references to confirm the result.");
    }
  }
});
operationObserver.observe(document.body, { childList:true, subtree:true, characterData:true });
const nativeConfirm = window.confirm.bind(window);
window.confirm = message => {
  const accepted = nativeConfirm(message);
  if (!accepted) setOperationStatus("cancelled", "Action cancelled", "No change was made because you declined the confirmation.");
  return accepted;
};
const nativeAlert = window.alert.bind(window);
window.alert = message => {
  setOperationStatus("failed", "Action needs attention", String(message || "The app reported a problem."));
  return nativeAlert(message);
};
const nativeOpen = window.open.bind(window);
window.open = (...args) => {
  const opened = nativeOpen(...args);
  const heading = operationStatus && operationStatus.querySelector("[data-operation-heading]");
  if (heading && /\bprint\b/i.test(heading.textContent || "")) {
    if (opened) {
      setOperationStatus("completed", "Print view opened",
        "The print view is ready. The app will ask you to confirm whether printing or saving actually succeeded.");
      try {
        opened.addEventListener("afterprint", () => {
          const didComplete = nativeConfirm("Did you successfully print or save the document? Choose OK for yes, or Cancel if you cancelled or it failed.");
          if (didComplete) setOperationStatus("completed", "Print or PDF output confirmed",
            "You confirmed that the document was printed or saved. Keep the output in your chosen location.");
          else setOperationStatus("cancelled", "Print or PDF action cancelled",
            "You reported that printing or saving was cancelled or did not succeed.");
        }, { once:true });
      } catch (_) {
        setOperationStatus("completed", "Print view opened",
          "The print view opened, but this browser cannot confirm the final print result. Check the saved or printed output yourself.");
      }
    } else setOperationStatus("failed", "Print view could not open",
      "The browser blocked the print window. Allow pop-ups for this app and try again.");
  }
  return opened;
};
const nativePrint = window.print.bind(window);
let mainWindowPrintPending = false;
window.addEventListener("afterprint", () => {
  if (!mainWindowPrintPending) return;
  mainWindowPrintPending = false;
  const didComplete = nativeConfirm("Did you successfully print or save the document? Choose OK for yes, or Cancel if you cancelled or it failed.");
  if (didComplete) setOperationStatus("completed", "Print or PDF output confirmed",
    "You confirmed that the document was printed or saved. Keep the output in your chosen location.");
  else setOperationStatus("cancelled", "Print or PDF action cancelled",
    "You reported that printing or saving was cancelled or did not succeed.");
});
window.print = () => {
  mainWindowPrintPending = true;
  setOperationStatus("in-progress", "Print dialog opened", "Choose a printer or Save as PDF. The app will ask you to confirm the result after the print interface closes.");
  try {
    nativePrint();
  } catch (error) {
    mainWindowPrintPending = false;
    setOperationStatus("failed", "Print action failed", error.message || "The print interface could not be opened.");
    throw error;
  }
};


function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function escapePrintText(value) {
  return String(value ?? "").replace(/[&<>"']/g, character => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  })[character]);
}

function printSignatureBlock(entries, note) {
  const rows = entries.map(entry =>
    "<div class=\"signature-entry\"><strong>" + escapePrintText(entry.role) + "</strong>" +
    (entry.name ? "<p class=\"signature-name\">Name: " + escapePrintText(entry.name) + "</p>" : "<p class=\"signature-name\">Name: __________________________________</p>") +
    "<p>Signature / thumbprint: ______________________________</p><p>Date: __________________</p></div>"
  ).join("");
  return "<section class=\"signature-block\" style=\"margin-top:24px;break-inside:avoid;page-break-inside:avoid\"><h2 style=\"margin:0 0 12px\">Signatures &amp; acknowledgements</h2>" + rows +
    (note ? "<p class=\"signature-note\">" + escapePrintText(note) + "</p>" : "") + "</section>";
}

function printRecordMetadata(record, referenceLabel) {
  const reference = escapePrintText(record.reference || "Local draft — no reference recorded");
  const generated = escapePrintText(new Date().toLocaleString());
  return "<p class=\"print-meta\"><strong>" + escapePrintText(referenceLabel || "Record reference") +
    ":</strong> " + reference + " &nbsp; <strong>Print generated:</strong> " + generated + "</p>";
}

function printHandoverRecord(record, schema) {
  const printWindow = window.open("", "_blank");
  if (!printWindow) {
    window.alert("The print window was blocked. Allow pop-ups for this app and try again.");
    return;
  }
  const rows = Object.entries(schema.fields)
    .filter(([key]) => record[key] !== undefined && record[key] !== null && String(record[key]).trim() !== "")
    .map(([key, rule]) => "<section class=\"field\"><h3>" + escapePrintText(rule.label) +
      "</h3><p>" + escapePrintText(record[key]).replace(/\n/g, "<br>") + "</p></section>").join("");
  const created = escapePrintText(record.createdAt ? new Date(record.createdAt).toLocaleString() : "Not recorded");
  const html = "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><base href=\"" + escapePrintText(new URL("./", window.location.href).href) + "\"><title>Torro Bah VDC Handover Record</title><style>" +
    "body{font:14px/1.55 Arial,sans-serif;color:#24332b;margin:28px auto;max-width:850px;padding:0 20px}" +
    "header{display:flex;align-items:center;gap:16px;border-bottom:3px solid #d9a83d;padding-bottom:14px;margin-bottom:22px}" +
    "header img{width:76px;height:76px;object-fit:contain;background:#0b3525;border-radius:10px}" +
    "h1{font-size:21px;color:#0b3525;margin:0}header p{margin:3px 0;color:#40594a;font-size:12px}" +
    ".draft{padding:10px;border:1px solid #d9a83d;background:#fff8e8;font-weight:bold;margin:0 0 18px}" +
    ".field{padding:8px 0;border-bottom:1px solid #dfe7e0;break-inside:avoid}.field h3{font-size:12px;color:#52665a;margin:0 0 4px}.field p{white-space:normal;margin:0;overflow-wrap:anywhere}" +
    ".signature-block{margin-top:24px;break-inside:avoid;page-break-inside:avoid}.signature-entry{display:inline-block;vertical-align:top;width:47%;min-width:260px;margin:10px 2% 8px 0;padding:10px 0;border-top:1px solid #9aaa9f;break-inside:avoid}.signature-entry p{margin:10px 0 4px}.signature-name{min-height:18px}.signature-note{font-size:11px;color:#68786e}.foot{margin-top:22px;padding-top:10px;border-top:1px solid #dfe7e0;font-size:11px;color:#68786e}" +
    "@media print{body{margin:0 auto;padding:0;widows:3;orphans:3}header{break-inside:avoid;page-break-inside:avoid}.draft,.classification,.print-meta,.foot{break-inside:avoid;page-break-inside:avoid}h1,h2,h3{break-after:avoid;page-break-after:avoid}.field{break-inside:avoid;page-break-inside:avoid}table{break-inside:auto;page-break-inside:auto}thead{display:table-header-group}tfoot{display:table-footer-group}tr{break-inside:avoid;page-break-inside:avoid}@page{size:auto;margin:18mm 16mm 20mm;@bottom-right{content:\"Page \" counter(page) \" of \" counter(pages);font:9px Arial,sans-serif;color:#68786e}}}" +
    "</style></head><body><header><img src=\"./assets/torro-bah-vdc-icon.svg\" alt=\"Torro Bah VDC emblem\"><div><p>TORRO BAH VILLAGE DEVELOPMENT COMMITTEE</p><h1>Handover &amp; Transition Record</h1><p>Torro Bah · Lower Baddib District · North Bank Region · The Gambia</p></div></header>" +
    "<p class=\"draft\">LOCAL DRAFT — NOT A VERIFIED SIGNATURE, FORMAL APPROVAL OR PROOF THAT THE HANDOVER WAS COMPLETED</p>" +
    printRecordMetadata(record, "Record reference") + "<p><strong>Saved:</strong> " + created + "</p>" +
    rows + printSignatureBlock([
      {role:"Outgoing Chairperson / Lead Officer",name:record.outgoingChairperson},
      {role:"Incoming Chairperson / Lead Officer",name:record.incomingChairperson},
      {role:"Outgoing officers' representative"},
      {role:"Incoming officers' representative"},
      {role:"Handover record prepared by",name:record.preparedBy},
      {role:"Witness"}
    ], "Each person should sign only after personally checking the handover details. Add further witness or officer signature pages if required.") +
    "<p class=\"foot\">Generated from the Torro Bah VDC interim record-keeping app. Verify the details, supporting documents and acknowledgements through the VDC's proper process before treating this as an official handover instrument.</p>" +
    "<script>window.addEventListener('load',function(){window.print();});<\/script></body></html>";
  printWindow.document.open();
  printWindow.document.write(html);
  printWindow.document.close();
}

async function printMeetingMinutes(record) {
  const meeting = (await TBRecords.listRecords("meetings")).find(item => item.id === record.meetingId);
  const attendance = (await TBRecords.listRecords("attendance"))
    .filter(item => item.meetingId === record.meetingId);
  const printWindow = window.open("", "_blank");
  if (!printWindow) {
    window.alert("The print window was blocked. Allow pop-ups for this app and try again.");
    return;
  }
  const e = escapePrintText;
  const meetingRows = meeting ? [
    ["Meeting title", meeting.meetingTitle], ["Meeting date", meeting.meetingDate],
    ["Start time", meeting.startTime], ["Venue", meeting.venue], ["Meeting type", meeting.meetingType],
    ["Meeting status", meeting.meetingStatus]
  ].filter(([,value]) => value) : [];
  const meetingHtml = meetingRows.map(([label,value]) =>
    "<p><strong>" + e(label) + ":</strong> " + e(value) + "</p>").join("");
  const attendanceRows = attendance.map(item => "<tr><td>" + e(item.personName) +
    "</td><td>" + e(item.attendanceStatus) + "</td><td>" + e(item.arrivalTime || "") +
    "</td><td>" + e(item.notes || "") + "</td></tr>").join("");
  const attendanceHtml = "<h2>Attendance register</h2><table><thead><tr><th>Name</th><th>Status</th><th>Arrival</th><th>Notes</th></tr></thead><tbody>" +
    (attendanceRows || "<tr><td colspan=\"4\">No attendance entries are linked to this meeting.</td></tr>") +
    "</tbody></table>";
  const html = "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><base href=\"" +
    e(new URL("./", window.location.href).href) + "\"><title>Torro Bah VDC Meeting Minutes</title><style>" +
    "body{font:14px/1.55 Arial,sans-serif;color:#24332b;margin:28px auto;max-width:850px;padding:0 20px}" +
    "header{display:flex;align-items:center;gap:16px;border-bottom:3px solid #d9a83d;padding-bottom:14px;margin-bottom:22px}" +
    "header img{width:76px;height:76px;object-fit:contain;background:#0b3525;border-radius:10px}h1{font-size:21px;color:#0b3525;margin:0}header p{margin:3px 0;color:#40594a;font-size:12px}" +
    ".draft{padding:10px;border:1px solid #d9a83d;background:#fff8e8;font-weight:bold}.body{white-space:pre-wrap;overflow-wrap:anywhere;border-top:1px solid #dfe7e0;padding-top:12px}" +
    "table{width:100%;border-collapse:collapse;margin:12px 0 22px}th,td{text-align:left;border:1px solid #dfe7e0;padding:7px;vertical-align:top}th{background:#eef3ee}" +
    ".foot{margin-top:22px;padding-top:10px;border-top:1px solid #dfe7e0;font-size:11px;color:#68786e}@media print{body{margin:0 auto;padding:0;widows:3;orphans:3}header{break-inside:avoid;page-break-inside:avoid}.draft,.classification,.print-meta,.foot{break-inside:avoid;page-break-inside:avoid}h1,h2,h3{break-after:avoid;page-break-after:avoid}.field{break-inside:avoid;page-break-inside:avoid}table{break-inside:auto;page-break-inside:auto}thead{display:table-header-group}tfoot{display:table-footer-group}tr{break-inside:avoid;page-break-inside:avoid}@page{size:auto;margin:18mm 16mm 20mm;@bottom-right{content:\"Page \" counter(page) \" of \" counter(pages);font:9px Arial,sans-serif;color:#68786e}}}" +
    "</style></head><body><header><img src=\"./assets/torro-bah-vdc-icon.svg\" alt=\"Torro Bah VDC emblem\"><div><p>TORRO BAH VILLAGE DEVELOPMENT COMMITTEE</p><h1>Meeting Minutes &amp; Attendance</h1><p>Torro Bah · Lower Baddib District · North Bank Region · The Gambia</p></div></header>" +
    "<p class=\"draft\">LOCAL DRAFT — NOT A SIGNED, APPROVED OR VERIFIED COPY OF THE OFFICIAL MINUTES</p>" +
    printRecordMetadata(record, "Minutes reference") + "<p><strong>Prepared by:</strong> " + e(record.preparedBy || "Not recorded") + " &nbsp; <strong>Minutes date:</strong> " + e(record.minutesDate || "Not recorded") + "</p>" +
    "<h2>Meeting details</h2>" + (meetingHtml || "<p>No linked meeting details were found. Check the meeting record ID.</p>") +
    "<h2>Minutes</h2><div class=\"body\">" + e(record.minutesText || "") + "</div>" +
    attendanceHtml +
    "<p><strong>Review status recorded:</strong> " + e(record.approvalStatus || "Not stated") + " (source field only; not independently verified)</p>" +
    printSignatureBlock([
      {role:"Minutes prepared by — Secretary",name:record.preparedBy},
      {role:"Reviewed by — Chairperson / authorised reviewer",name:record.reviewedBy}
    ], "A signature records a person's acknowledgement; it does not replace a properly minuted VDC decision or approval procedure.") +
    "<p class=\"foot\">Generated from the Torro Bah VDC interim record-keeping app. Confirm the meeting details, attendance and approval through the VDC's proper process before treating this as an official record.</p>" +
    "<script>window.addEventListener('load',function(){window.print();});<\/script></body></html>";
  printWindow.document.open();
  printWindow.document.write(html);
  printWindow.document.close();
}

async function printAttendanceSheet(record) {
  const attendance = (await TBRecords.listRecords("attendance")).filter(item => item.meetingId === record.id);
  const e = escapePrintText;
  const rows = attendance.map(item => "<tr><td>" + e(item.personName) + "</td><td>" +
    e(item.attendanceStatus) + "</td><td>" + e(item.arrivalTime || "") + "</td><td>" +
    e(item.notes || "") + "</td><td class=\"sign-cell\"></td></tr>").join("");
  const printWindow = window.open("", "_blank");
  if (!printWindow) {
    window.alert("The print window was blocked. Allow pop-ups for this app and try again.");
    return;
  }
  const html = "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><base href=\"" +
    e(new URL("./", window.location.href).href) + "\"><title>Torro Bah VDC Attendance Sheet</title><style>" +
    "body{font:14px/1.5 Arial,sans-serif;color:#24332b;margin:28px auto;max-width:850px;padding:0 20px}" +
    "header{display:flex;align-items:center;gap:16px;border-bottom:3px solid #d9a83d;padding-bottom:14px;margin-bottom:22px}header img{width:76px;height:76px;object-fit:contain;background:#0b3525;border-radius:10px}" +
    "h1{font-size:21px;color:#0b3525;margin:0}header p{margin:3px 0;color:#40594a;font-size:12px}.draft{padding:10px;border:1px solid #d9a83d;background:#fff8e8;font-weight:bold}" +
    "table{width:100%;border-collapse:collapse;margin-top:18px}th,td{border:1px solid #dfe7e0;padding:9px;text-align:left}th{background:#eef3ee}.foot{margin-top:22px;font-size:11px;color:#68786e}@media print{body{margin:0 auto;padding:0;widows:3;orphans:3}header{break-inside:avoid;page-break-inside:avoid}.draft,.classification,.print-meta,.foot{break-inside:avoid;page-break-inside:avoid}h1,h2,h3{break-after:avoid;page-break-after:avoid}.field{break-inside:avoid;page-break-inside:avoid}table{break-inside:auto;page-break-inside:auto}thead{display:table-header-group}tfoot{display:table-footer-group}tr{break-inside:avoid;page-break-inside:avoid}@page{size:auto;margin:18mm 16mm 20mm;@bottom-right{content:\"Page \" counter(page) \" of \" counter(pages);font:9px Arial,sans-serif;color:#68786e}}}" +
    "</style></head><body><header><img src=\"./assets/torro-bah-vdc-icon.svg\" alt=\"Torro Bah VDC emblem\"><div><p>TORRO BAH VILLAGE DEVELOPMENT COMMITTEE</p><h1>Meeting Attendance Sheet</h1><p>Torro Bah · Lower Baddib District · North Bank Region · The Gambia</p></div></header>" +
    "<p class=\"draft\">LOCAL DRAFT — SIGNATURES AND ATTENDANCE HAVE NOT BEEN VERIFIED BY THIS APP</p>" +
    printRecordMetadata(record, "Meeting reference") + "<p><strong>Meeting:</strong> " + e(record.meetingTitle) + " &nbsp; <strong>Date:</strong> " + e(record.meetingDate) +
    " &nbsp; <strong>Venue:</strong> " + e(record.venue) + "</p><table><thead><tr><th>Person name</th><th>Attendance</th><th>Arrival time</th><th>Notes</th><th>Signature / thumbprint</th></tr></thead><tbody>" +
    (rows || "<tr><td colspan=\"5\">No attendance entries have been saved for this meeting.</td></tr>") +
    "</tbody></table><p class=\"foot\">Generated from local preview records. This sheet is not a signed attendance register.</p>" +
    "<script>window.addEventListener('load',function(){window.print();});<\/script></body></html>";
  printWindow.document.open(); printWindow.document.write(html); printWindow.document.close();
}

function printRegisterEntry(record, kind) {
  const confidential = ["confidential", "restricted"].includes(String(record.confidentiality || "").toLowerCase());
  if (confidential && !window.confirm("WARNING: This record is classified as " + record.confidentiality.toUpperCase() + ". The classification label does not protect the printed copy. Anyone who obtains the printout may read it. Print only if you are authorised and can secure the paper or PDF. Continue?")) return;
  const printWindow = window.open("", "_blank");
  if (!printWindow) {
    window.alert("The print window was blocked. Allow pop-ups for this app and try again.");
    return;
  }
  const e = escapePrintText;
  const correspondence = kind === "correspondence";
  const fields = correspondence ? [
    ["Direction", record.direction],
    ["Subject", record.subject], ["From / To", record.correspondent],
    ["Correspondence date", record.correspondenceDate], ["External reference number", record.referenceNumber],
    ["Responsible officer", record.assignedTo], ["Follow-up date", record.followUpDate],
    ["Summary", record.summary]
  ] : [
    ["Document title", record.title],
    ["Category", record.documentCategory], ["Document date", record.documentDate],
    ["Description", record.description], ["File name (metadata only)", record.fileName],
    ["Linked record ID", record.linkedRecordId]
  ];
  const content = fields.filter(([,value]) => value !== undefined && value !== null && String(value).trim() !== "")
    .map(([label,value]) => "<section class=\"field\"><h3>" + e(label) + "</h3><p>" + e(value).replace(/\n/g, "<br>") + "</p></section>").join("");
  const classification = e(record.confidentiality || "Not classified");
  const titleText = correspondence ? "Correspondence Register Entry" : "Document Register Entry";
  const warning = correspondence
    ? "LOCAL DRAFT — THIS IS REGISTER METADATA, NOT THE ORIGINAL LETTER. CONTENTS, ISSUANCE, RECEIPT AND AUTHENTICITY HAVE NOT BEEN VERIFIED."
    : "LOCAL DRAFT — THIS IS A DOCUMENT REGISTER ENTRY, NOT THE DOCUMENT ITSELF. THE FILE IS NOT STORED, UPLOADED OR VERIFIED BY THIS REGISTER.";
  const html = "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><base href=\"" +
    e(new URL("./", window.location.href).href) + "\"><title>Torro Bah VDC " + titleText + "</title><style>" +
    "body{font:14px/1.55 Arial,sans-serif;color:#24332b;margin:28px auto;max-width:850px;padding:0 20px}" +
    "header{display:flex;align-items:center;gap:16px;border-bottom:3px solid #d9a83d;padding-bottom:14px;margin-bottom:22px}" +
    "header img{width:76px;height:76px;object-fit:contain;background:#0b3525;border-radius:10px}h1{font-size:21px;color:#0b3525;margin:0}header p{margin:3px 0;color:#40594a;font-size:12px}" +
    ".draft{padding:10px;border:1px solid #d9a83d;background:#fff8e8;font-weight:bold;margin:0 0 16px}.classification{padding:8px;border:1px solid #b9c8bd;margin:0 0 16px;font-weight:bold}" +
    ".field{padding:8px 0;border-bottom:1px solid #dfe7e0;break-inside:avoid}.field h3{font-size:12px;color:#52665a;margin:0 0 4px}.field p{white-space:normal;margin:0;overflow-wrap:anywhere}" +
    ".foot{margin-top:22px;padding-top:10px;border-top:1px solid #dfe7e0;font-size:11px;color:#68786e}@media print{body{margin:0 auto;padding:0;widows:3;orphans:3}header{break-inside:avoid;page-break-inside:avoid}.draft,.classification,.print-meta,.foot{break-inside:avoid;page-break-inside:avoid}h1,h2,h3{break-after:avoid;page-break-after:avoid}.field{break-inside:avoid;page-break-inside:avoid}table{break-inside:auto;page-break-inside:auto}thead{display:table-header-group}tfoot{display:table-footer-group}tr{break-inside:avoid;page-break-inside:avoid}@page{size:auto;margin:18mm 16mm 20mm;@bottom-right{content:\"Page \" counter(page) \" of \" counter(pages);font:9px Arial,sans-serif;color:#68786e}}}" +
    "</style></head><body><header><img src=\"./assets/torro-bah-vdc-icon.svg\" alt=\"Torro Bah VDC emblem\"><div><p>TORRO BAH VILLAGE DEVELOPMENT COMMITTEE</p><h1>" + titleText + "</h1><p>Torro Bah · Lower Baddib District · North Bank Region · The Gambia</p></div></header>" +
    "<p class=\"draft\">" + warning + "</p><p class=\"classification\">CONFIDENTIALITY CLASSIFICATION: " + classification.toUpperCase() + " — LABEL ONLY; THIS APP DOES NOT ENFORCE PRINT OR VIEW ACCESS.</p>" +
    printRecordMetadata(record, "Record reference") + content + "<p class=\"foot\">Generated from the Torro Bah VDC interim record-keeping app. Local record only. Check the source record and follow VDC handling rules before relying on or distributing this printout.</p>" +
    "<script>window.addEventListener('load',function(){window.print();});<\/script></body></html>";
  printWindow.document.open();
  printWindow.document.write(html);
  printWindow.document.close();
}

function printBrandedRegisterRecord(record, schema, storeName) {
  const classification = String(record.confidentiality || record.privacyClassification || "").toLowerCase();
  const restricted = ["confidential", "restricted"].includes(classification);
  if (restricted && !window.confirm("WARNING: This record is classified as " + classification.toUpperCase() + ". The label does not protect a printed copy. Print only if authorised and able to secure it. Continue?")) return;
  const printWindow = window.open("", "_blank");
  if (!printWindow) {
    window.alert("The print window was blocked. Allow pop-ups for this app and try again.");
    return;
  }
  const excludedFieldsByStore = {
    visitors: new Set(["visitorName", "contactDetails", "purpose", "areasDiscussed", "outcome", "otherOfficersPresent", "followUpCompletionNote"]),
    stakeholders: new Set(["name", "contactPerson", "position", "contactDetails", "areasOfInterest", "engagementNotes", "location", "nextFollowUpCompletionNote"]),
    engagements: new Set(["stakeholderName", "participants", "subject", "summary", "outcome", "commitments", "notes", "followUpCompletionNote"])
  };
  const excludedFields = new Set(["contactDetails", "phone", "email", ...(excludedFieldsByStore[storeName] || [])]);
  const rows = Object.entries(schema.fields)
    .filter(([key]) => !excludedFields.has(key) && record[key] !== undefined && record[key] !== null && String(record[key]).trim() !== "")
    .map(([key, rule]) => "<section class=\"field\"><h3>" + escapePrintText(rule.label) +
      "</h3><p>" + escapePrintText(record[key]).replace(/\n/g, "<br>") + "</p></section>").join("");
  const followUpCaveat = ["visitors", "stakeholders", "engagements"].includes(storeName)
    ? "<p class=\"foot\">Follow-up status, dates and responsible officers are copied from local records. A recorded completion is not independent verification that the action occurred.</p>"
    : "";
  const label = classification ? classification.toUpperCase() : "NOT CLASSIFIED";
  const titleText = schema.title + " Register Entry";
  const html = "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><base href=\"" +
    escapePrintText(new URL("./", window.location.href).href) + "\"><title>Torro Bah VDC " + escapePrintText(titleText) + "</title><style>" +
    "body{font:14px/1.55 Arial,sans-serif;color:#24332b;margin:28px auto;max-width:850px;padding:0 20px}" +
    "header{display:flex;align-items:center;gap:16px;border-bottom:3px solid #d9a83d;padding-bottom:14px;margin-bottom:22px}" +
    "header img{width:76px;height:76px;object-fit:contain;background:#0b3525;border-radius:10px}h1{font-size:21px;color:#0b3525;margin:0}header p{margin:3px 0;color:#40594a;font-size:12px}" +
    ".draft{padding:10px;border:1px solid #d9a83d;background:#fff8e8;font-weight:bold;margin:0 0 16px}.classification{padding:8px;border:1px solid #b9c8bd;margin:0 0 16px;font-weight:bold}" +
    ".field{padding:8px 0;border-bottom:1px solid #dfe7e0;break-inside:avoid}.field h3{font-size:12px;color:#52665a;margin:0 0 4px}.field p{white-space:normal;margin:0;overflow-wrap:anywhere}" +
    ".foot{margin-top:22px;padding-top:10px;border-top:1px solid #dfe7e0;font-size:11px;color:#68786e}@media print{body{margin:0 auto;padding:0;widows:3;orphans:3}header{break-inside:avoid;page-break-inside:avoid}.draft,.classification,.print-meta,.foot{break-inside:avoid;page-break-inside:avoid}h1,h2,h3{break-after:avoid;page-break-after:avoid}.field{break-inside:avoid;page-break-inside:avoid}table{break-inside:auto;page-break-inside:auto}thead{display:table-header-group}tfoot{display:table-footer-group}tr{break-inside:avoid;page-break-inside:avoid}@page{size:auto;margin:18mm 16mm 20mm;@bottom-right{content:\"Page \" counter(page) \" of \" counter(pages);font:9px Arial,sans-serif;color:#68786e}}}" +
    "</style></head><body><header><img src=\"./assets/torro-bah-vdc-icon.svg\" alt=\"Torro Bah VDC emblem\"><div><p>TORRO BAH VILLAGE DEVELOPMENT COMMITTEE</p><h1>" + escapePrintText(titleText) + "</h1><p>Torro Bah · Lower Baddib District · North Bank Region · The Gambia</p></div></header>" +
    "<p class=\"draft\">LOCAL DRAFT — THIS PRINT IS GENERATED FROM A LOCAL PREVIEW RECORD. IT DOES NOT PROVE FORMAL ADOPTION, APPROVAL, COMPLETION, RECEIPT OR INDEPENDENT VERIFICATION.</p>" +
    "<p class=\"classification\">PRIVACY CLASSIFICATION: " + escapePrintText(label) + " — LABEL ONLY; THE APP DOES NOT ENFORCE VIEW OR PRINT ACCESS.</p>" +
    printRecordMetadata(record, "Record reference") + rows +
    (storeName === "resolutions" ? printSignatureBlock([
      {role:"Chairperson / authorised presiding officer"},
      {role:"Secretary / minutes custodian"}
    ], "Complete signatures only after confirming the resolution was duly adopted and recorded.") :
    storeName === "correspondence" && record.direction === "outgoing" ? printSignatureBlock([
      {role:"Authorised issuing officer",name:record.assignedTo},
      {role:"Chairperson / delegated signatory"}
    ], "Sign only where the issuing officer has authority under the VDC's procedures. Incoming correspondence does not receive an outgoing-signature block.") :
    storeName === "projects" ? printSignatureBlock([
      {role:"Responsible project officer",name:record.responsibleOfficer},
      {role:"Chairperson / authorised approving officer"}
    ], "Use for project record preparation and any required authorisation. A signature alone does not establish funding approval or project completion.") :
    storeName === "assets" ? printSignatureBlock([
      {role:"Asset custodian",name:record.custodian},
      {role:"Officer responsible for operation",name:record.operatingResponsible},
      {role:"Chairperson / authorised officer"}
    ], "Sign to acknowledge custody, operational responsibility or review as applicable. Record any transfer or exception separately.") : "") +
    "<p class=\"foot\">Personal contact fields and identifying or narrative details are deliberately omitted from visitor, stakeholder and engagement printouts. Generated by the Torro Bah VDC interim record-keeping app. Verify source records and follow VDC procedures before relying on or distributing this copy.</p>" + followUpCaveat +
    "<script>window.addEventListener('load',function(){window.print();});<\/script></body></html>";
  printWindow.document.open();
  printWindow.document.write(html);
  printWindow.document.close();
}

const engagementRecordLinkTargets = Object.freeze({
  linkedProjectId: { store: "projects", blank: "No linked project (optional)", label: item => item.name || "Project", date: item => item.startDate || "" },
  correspondenceRecordId: { store: "correspondence", blank: "No linked correspondence (optional)", label: item => (item.subject || "Correspondence") + (item.direction ? " · " + item.direction : ""), date: item => item.correspondenceDate || "" },
  visitorRecordId: { store: "visitors", blank: "No linked visitor record (optional)", label: item => item.visitorName || "Visitor", date: item => item.visitDate || "" },
  documentRecordId: { store: "documents", blank: "No linked document register entry (optional)", label: item => item.title || "Document", date: item => item.documentDate || "" }
});

async function engagementRecordLinkControl(fieldName, selectedId = "") {
  const config = engagementRecordLinkTargets[fieldName];
  if (!config) throw new Error("Unsupported engagement record link field.");
  const control = element("select", "field-control");
  control.name = fieldName;
  control.id = "field-" + fieldName;
  control.autocomplete = "off";
  const blank = element("option", "", config.blank);
  blank.value = "";
  control.append(blank);
  const records = await TBRecords.listRecords(config.store, { includeArchived: true });
  for (const record of records) {
    const archived = Boolean(record.archivedAt);
    const title = config.label(record);
    const date = config.date(record);
    const label = title + (record.reference ? " · " + record.reference : "") +
      (date ? " · " + date : "") + (archived ? " · archived" : "");
    const option = element("option", "", label);
    option.value = record.id;
    option.disabled = archived && record.id !== selectedId;
    control.append(option);
  }
  if (selectedId && !records.some(item => item.id === selectedId)) {
    const missing = element("option", "", "Previously linked record (unavailable)");
    missing.value = selectedId;
    control.append(missing);
  }
  control.value = selectedId || "";
  return control;
}

async function memberAppointmentLinkControl(selectedId = "") {
  const control = element("select", "field-control");
  control.name = "memberId";
  control.id = "field-memberId";
  control.autocomplete = "off";
  const blank = element("option", "", "Choose a member");
  blank.value = "";
  control.append(blank);
  const members = await TBRecords.listRecords("members", { includeArchived: true });
  for (const member of members) {
    const archived = Boolean(member.archivedAt);
    const label = (member.fullName || "Unnamed member") +
      (member.membershipNumber ? " · " + member.membershipNumber : "") +
      (member.reference ? " · " + member.reference : "") + (archived ? " · archived" : "");
    const option = element("option", "", label);
    option.value = member.id;
    option.disabled = archived && member.id !== selectedId;
    control.append(option);
  }
  if (selectedId && !members.some(item => item.id === selectedId)) {
    const missing = element("option", "", "Previously linked member (record unavailable)");
    missing.value = selectedId;
    control.append(missing);
  }
  control.value = selectedId || "";
  return control;
}

async function stakeholderLinkControl(selectedId = "") {
  const control = element("select", "field-control");
  control.name = "stakeholderId";
  control.id = "field-stakeholderId";
  control.autocomplete = "off";
  const blank = element("option", "", "No linked stakeholder (optional)");
  blank.value = "";
  control.append(blank);
  const stakeholders = await TBRecords.listRecords("stakeholders", { includeArchived: true });
  for (const stakeholder of stakeholders) {
    const archived = Boolean(stakeholder.archivedAt);
    const label = stakeholder.name + (stakeholder.reference ? " · " + stakeholder.reference : "") +
      (stakeholder.stakeholderType ? " · " + stakeholder.stakeholderType.replaceAll("_", " ") : "") +
      (archived ? " · archived" : "");
    const option = element("option", "", label);
    option.value = stakeholder.id;
    option.disabled = archived && stakeholder.id !== selectedId;
    control.append(option);
  }
  if (selectedId && !stakeholders.some(item => item.id === selectedId)) {
    const missing = element("option", "", "Previously linked stakeholder (record unavailable)");
    missing.value = selectedId;
    control.append(missing);
  }
  control.value = selectedId || "";
  return control;
}

function fieldControl(key, rule) {
  let control;
  if (rule.type === "choice") {
    control = element("select", "field-control");
    const blank = element("option", "", "Choose " + rule.label.toLowerCase());
    blank.value = "";
    control.append(blank);
    for (const value of rule.values) {
      const option = element("option", "", value.replaceAll("_", " "));
      option.value = value;
      control.append(option);
    }
  } else if (rule.type === "text" && rule.max > 500) {
    control = element("textarea", "field-control");
    control.rows = 3;
  } else {
    control = element("input", "field-control");
    control.type = rule.type === "date" ? "date" : (rule.type === "number" || rule.type === "money" ? "number" : "text");
    if (control.type === "number") {
      control.min = String(rule.min ?? 0);
      control.step = rule.type === "money" ? "0.01" : "1";
      if (rule.type === "money") control.inputMode = "decimal";
    }
  }
  control.name = key;
  control.id = "field-" + key;
  control.required = Boolean(rule.required);
  if (rule.max) control.maxLength = rule.max;
  control.autocomplete = "off";
  return control;
}

function appendFollowUpReview(card, storeName, record) {
  let date = "";
  let responsible = "";
  let label = "";
  let status = "";
  let completedDate = "";
  let completedBy = "";
  let completionNote = "";
  if (storeName === "visitors" || storeName === "engagements") {
    if (record.followUpRequired !== "yes") return;
    date = record.followUpDate || "";
    responsible = storeName === "visitors" ? record.followUpResponsible || "" : record.responsibleOfficer || "";
    label = storeName === "visitors" ? "Visitor follow-up" : "Engagement follow-up";
    status = record.followUpStatus || "pending";
    completedDate = record.followUpCompletedDate || "";
    completedBy = record.followUpCompletedBy || "";
    completionNote = record.followUpCompletionNote || "";
  } else if (storeName === "stakeholders" && record.nextFollowUpDate) {
    date = record.nextFollowUpDate;
    responsible = record.responsibleOfficer || "";
    label = "Stakeholder review";
    status = record.nextFollowUpStatus || "pending";
    completedDate = record.nextFollowUpCompletedDate || "";
    completedBy = record.nextFollowUpCompletedBy || "";
    completionNote = record.nextFollowUpCompletionNote || "";
  } else {
    return;
  }
  if (status === "completed") {
    card.append(element("p", "info-strip", label + " · RECORDED COMPLETED" +
      (completedDate ? " · Completed: " + completedDate : "") +
      (completedBy ? " · Recorded by: " + completedBy : "")));
    if (completionNote) card.append(element("p", "muted", "Completion note: " + completionNote));
    card.append(element("small", "record-meta", "Completion is a locally recorded status, not independent verification or proof of the underlying action."));
    return;
  }
  const today = new Date();
  const todayKey = [today.getFullYear(), String(today.getMonth() + 1).padStart(2, "0"), String(today.getDate()).padStart(2, "0")].join("-");
  const state = date && date < todayKey ? "OVERDUE" : date === todayKey ? "DUE TODAY" : "SCHEDULED";
  const detail = label + " · PENDING — " + state + " · Due: " + (date || "date not recorded") +
    (responsible ? " · Responsible: " + responsible : " · Responsible officer not recorded");
  card.append(element("p", state === "OVERDUE" ? "warning-strip" : "info-strip", detail));
  card.append(element("small", "record-meta", "No completion has been recorded. Date-based status does not confirm that the action has been attempted or completed."));
}

async function renderRecords(storeName, schema, focusRecordId = "") {
  listHost.replaceChildren();
  const heading = element("h3", "subheading", "Saved preview records");
  listHost.append(heading);
  try {
    const allActiveRecords = await TBRecords.listRecords(storeName);
    const records = focusRecordId ? allActiveRecords : allActiveRecords.slice(0, 20);
    const relatedEngagements = storeName === "stakeholders"
      ? await TBRecords.listRecords("engagements", { includeArchived: true })
      : [];
    const relatedAppointments = storeName === "members"
      ? await TBRecords.listRecords("officerAppointments", { includeArchived: true })
      : [];
    const relatedStatusHistory = storeName === "members"
      ? await TBRecords.listRecords("memberStatusHistory", { includeArchived: true })
      : [];
    const relatedCorrectionReviews = storeName === "members"
      ? await TBRecords.listRecords("memberCorrectionReviews", { includeArchived: true })
      : [];
    const engagementLinkRecords = storeName === "engagements" ? {
      stakeholders: await TBRecords.listRecords("stakeholders", { includeArchived: true }),
      projects: await TBRecords.listRecords("projects", { includeArchived: true }),
      correspondence: await TBRecords.listRecords("correspondence", { includeArchived: true }),
      visitors: await TBRecords.listRecords("visitors", { includeArchived: true }),
      documents: await TBRecords.listRecords("documents", { includeArchived: true })
    } : null;
    const archivedRecords = await TBRecords.listRecords(storeName, { includeArchived: true });
    const archivedOnly = archivedRecords.filter(item => item.archivedAt).sort((a,b) => String(b.archivedAt).localeCompare(String(a.archivedAt)));
    listHost.append(element("p", "muted", records.length + " active record(s) shown; " + archivedOnly.length + " archived record(s) on this device. Local to this browser."));
    if (!records.length && !archivedOnly.length) {
      listHost.append(element("p", "empty-state", "No records saved in this register yet."));
      return;
    }
    for (const record of records) {
      const card = element("article", "record-card");
      card.dataset.recordId = record.id;
      if (record.id === focusRecordId) card.classList.add("focused-record");
      const firstField = Object.entries(schema.fields).find(([key]) => record[key] !== undefined && record[key] !== "");
      card.append(element("strong", "", firstField ? String(record[firstField[0]]) : "Saved record"));
      const secondField = Object.entries(schema.fields).find(([key]) => key !== (firstField && firstField[0]) && record[key] !== undefined && record[key] !== "");
      if (secondField) card.append(element("p", "muted", secondField[1].label + ": " + String(record[secondField[0]])));
      appendFollowUpReview(card, storeName, record);
      if (storeName === "members") {
        if (record.statusEffectiveDate || record.statusChangeReason) {
          const statusText = (record.statusChangeReason || "").replaceAll("_", " ");
          const statusInfo = element("p", "muted", "Current status recorded from: " +
            (record.statusEffectiveDate || "Date not recorded") +
            (statusText ? " · Reason: " + statusText : "") +
            (record.statusChangeDetails ? " — " + record.statusChangeDetails : ""));
          card.append(statusInfo);
        }
        const statusEntries = relatedStatusHistory
          .filter(item => item.memberId === record.id)
          .sort((left, right) => String(right.effectiveDate || "").localeCompare(String(left.effectiveDate || "")));
        const statusPanel = element("details", "record-history");
        statusPanel.append(element("summary", "", "Membership status history (" + statusEntries.length + ")"));
        statusPanel.append(element("p", "muted", "Each transition is kept as a separate linked record. Add a new entry for each change; do not overwrite an earlier transition."));
        if (!statusEntries.length) {
          statusPanel.append(element("p", "empty-state", "No separate status-history entries are recorded for this member."));
        } else {
          const statusList = element("ol", "history-list");
          for (const entry of statusEntries) {
            const item = element("li", "");
            item.append(element("strong", "", (entry.previousStatus || "Unknown").toUpperCase() + " → " + (entry.newStatus || "Unknown").toUpperCase()));
            item.append(element("p", "muted", "Effective: " + (entry.effectiveDate || "Not recorded") + " · Reason: " + (entry.changeReason || "Not recorded").replaceAll("_", " ") + " · Reference: " + (entry.reference || "No reference")));
            if (entry.recordedBy) item.append(element("p", "muted", "Recorded by: " + entry.recordedBy));
            if (entry.changeDetails) item.append(element("p", "muted", entry.changeDetails));
            if (entry.decisionReference) item.append(element("p", "muted", "Supporting reference: " + entry.decisionReference));
            statusList.append(item);
          }
          statusPanel.append(statusList);
        }
        card.append(statusPanel);
        const correctionReviews = relatedCorrectionReviews
          .filter(item => item.memberId === record.id)
          .sort((left, right) => String(right.checkedDate || right.createdAt || "").localeCompare(String(left.checkedDate || left.createdAt || "")));
        const correctionPanel = element("details", "record-history");
        correctionPanel.append(element("summary", "", "Correction & verification records (" + correctionReviews.length + ")"));
        correctionPanel.append(element("p", "muted", "These records document discrepancies, evidence checks and references to VDC decisions. They do not change this member record or independently authorise a correction."));
        if (!correctionReviews.length) {
          correctionPanel.append(element("p", "empty-state", "No correction or verification records are linked to this member."));
        } else {
          const correctionList = element("ol", "history-list");
          for (const review of correctionReviews) {
            const item = element("li", "");
            item.append(element("strong", "", (review.reference || "Correction review") + " · " + (review.issueType || "Issue").replaceAll("_", " ")));
            item.append(element("p", "muted", "Verification: " + (review.verificationOutcome || "Not recorded").replaceAll("_", " ") +
              " · VDC decision: " + (review.decisionOutcome || "Not recorded").replaceAll("_", " ")));
            item.append(element("p", "muted", "Checked: " + (review.checkedDate || "Not yet checked") +
              " · Checker: " + (review.checkedBy || "Not recorded")));
            if (review.decisionReference) item.append(element("p", "muted", "Decision reference: " + review.decisionReference));
            if (review.archivedAt) item.append(element("p", "muted", "This review record is archived."));
            correctionList.append(item);
          }
          correctionPanel.append(correctionList);
        }
        card.append(correctionPanel);
        const appointments = relatedAppointments
          .filter(item => item.memberId === record.id)
          .sort((left, right) => String(right.appointedOn || "").localeCompare(String(left.appointedOn || "")));
        const activeAppointments = appointments.filter(item => !item.archivedAt && item.appointmentStatus === "active");
        if (record.membershipStatus === "deceased" && activeAppointments.length) {
          card.append(element("p","warning-strip","This member is recorded as deceased and has "+activeAppointments.length+" active officer appointment record(s). Review each appointment separately and record the appropriate formal end decision; the app has not ended them automatically."));
        }
        const appointmentPanel = element("details", "record-history");
        appointmentPanel.append(element("summary", "", "Officer appointment history (" + appointments.length + ")"));
        appointmentPanel.append(element("p", "muted", "Appointment records are retained separately from the member record. Ending or archiving an appointment does not erase the member's history."));
        if (!appointments.length) {
          appointmentPanel.append(element("p", "empty-state", "No officer appointments are linked to this member."));
        } else {
          const appointmentList = element("ol", "history-list");
          for (const appointment of appointments) {
            const item = element("li", "");
            item.append(element("strong", "", (appointment.position || "Officer position") +
              (appointment.archivedAt ? " · ARCHIVED" : "") +
              (appointment.appointmentStatus ? " · " + appointment.appointmentStatus.replaceAll("_", " ").toUpperCase() : "")));
            item.append(element("p", "muted", "Appointed: " + (appointment.appointedOn || "Not recorded") +
              " · Scheduled term end: " + (appointment.termEnd || "Not set") +
              " · Effective end: " + (appointment.endedOn || "Not recorded") +
              " · Reference: " + (appointment.reference || "No reference")));
            if (appointment.endReason) {
              const reason = appointment.endReason.replaceAll("_", " ");
              item.append(element("p", "muted", "End reason: " + reason +
                (appointment.endReasonDetails ? " — " + appointment.endReasonDetails : "")));
            }
            if (appointment.appointedBy) item.append(element("p", "muted", "Appointed by: " + appointment.appointedBy));
            appointmentList.append(item);
          }
          appointmentPanel.append(appointmentList);
        }
        card.append(appointmentPanel);
      }
      if (storeName === "engagements") {
        const links = [
          ["stakeholderId", "stakeholders", "Stakeholder", item => item.name],
          ["linkedProjectId", "projects", "Project", item => item.name],
          ["correspondenceRecordId", "correspondence", "Correspondence", item => item.subject],
          ["visitorRecordId", "visitors", "Visitor", item => item.visitorName],
          ["documentRecordId", "documents", "Document", item => item.title]
        ];
        const linked = links.filter(([field]) => record[field]);
        if (linked.length) {
          const relatedPanel = element("details", "record-history");
          relatedPanel.append(element("summary", "", "Related VDC records (" + linked.length + ")"));
          const relatedList = element("ul", "history-list");
          for (const [field, targetStore, label, getTitle] of linked) {
            const target = engagementLinkRecords[targetStore].find(item => item.id === record[field]);
            const item = element("li", "");
            if (!target) {
              item.append(element("span", "", label + ": linked record unavailable"));
            } else {
              item.append(element("strong", "", label + ": " + (getTitle(target) || "Untitled record") + (target.archivedAt ? " · ARCHIVED" : "")));
              item.append(element("p", "muted", (target.reference || "No reference") + (target.createdAt ? " · Saved " + new Date(target.createdAt).toLocaleDateString() : "")));
            }
            relatedList.append(item);
          }
          relatedPanel.append(relatedList);
          card.append(relatedPanel);
        }
      }
      if (storeName === "stakeholders") {
        const linkedHistory = relatedEngagements
          .filter(item => item.stakeholderId === record.id)
          .sort((left, right) => String(right.engagementDate || "").localeCompare(String(left.engagementDate || "")));
        const historyPanel = element("details", "record-history");
        historyPanel.append(element("summary", "", "Linked engagement history (" + linkedHistory.length + ")"));
        historyPanel.append(element("p", "muted", "Only engagements linked by this stakeholder's record ID appear here. Archived entries are labelled and retained for context."));
        if (!linkedHistory.length) {
          historyPanel.append(element("p", "empty-state", "No engagement records are linked to this stakeholder yet."));
        } else {
          const historyList = element("ol", "history-list");
          for (const engagement of linkedHistory) {
            const item = element("li", "");
            item.append(element("strong", "", (engagement.subject || "Engagement") + (engagement.archivedAt ? " · ARCHIVED" : "")));
            item.append(element("p", "muted", (engagement.engagementDate || "Date not recorded") + " · " + (engagement.engagementType || "Type not recorded") + " · " + (engagement.reference || "No reference")));
            if (engagement.outcome) item.append(element("p", "muted", "Recorded outcome: " + engagement.outcome));
            historyList.append(item);
          }
          historyPanel.append(historyList);
        }
        card.append(historyPanel);
      }
      card.append(element("small", "record-meta", "Saved locally · " + new Date(record.createdAt).toLocaleString()));
      if (record.privacyClassification || record.confidentiality) {
        const classificationNames = { public: "Public", member: "Member", internal: "Internal", confidential: "Confidential", restricted: "Restricted" };
        const label = record.privacyClassification || record.confidentiality;
        card.append(element("p", "info-strip", "Privacy classification: " + (classificationNames[label] || label) + ". This label does not restrict access on this device."));
      }
      const historyDetails = element("details", "record-history");
      const historySummary = element("summary", "", "View local change history");
      historyDetails.append(historySummary);
      historyDetails.append(element("p", "muted", "This is an app-recorded local activity trail. It does not verify the identity or authority of a person and is not proof of submission, review or approval."));
      const historyList = element("ol", "history-list");
      const history = await TBRecords.listRecordHistory(storeName, record.id);
      if (!history.length) {
        historyList.append(element("li", "muted", "No local history events are recorded for this item."));
      } else {
        for (const event of history) {
          const actionLabel = event.action === "record_created" ? "Record created as a local draft" :
            event.action === "record_updated" ? "Draft record edited" :
            event.action === "record_archived" ? "Record archived (retained locally)" :
            event.action === "record_restored" ? "Record restored to active register" : "Recorded local event";
          const item = element("li", "");
          item.append(element("strong", "", actionLabel));
          if (event.occurredAt) item.append(element("small", "record-meta", new Date(event.occurredAt).toLocaleString()));
          if (event.changedFields.length) item.append(element("p", "muted", "Fields changed: " + event.changedFields.join(", ")));
          historyList.append(item);
        }
      }
      historyDetails.append(historyList);
      card.append(historyDetails);

      if (record.status === "draft" && storeName !== "recordCorrections" && storeName !== "memberStatusHistory") {
        const editDetails = element("details", "record-history");
        editDetails.append(element("summary", "", "Edit this local draft"));
        editDetails.append(element("p", "muted", "Only local draft records can be edited. Each saved edit is recorded in the local change history. This is not a verified identity or approval trail."));
        const editForm = element("form", "record-entry-form");
        const editControls = {};
        for (const [fieldName, rule] of Object.entries(schema.fields)) {
          if (storeName === "members" && ["membershipStatus","statusEffectiveDate","statusChangeReason","statusChangeDetails"].includes(fieldName)) continue;
          const wrapper = element("div", "form-field");
          const label = element("label", "field-label", rule.label + (rule.required ? " *" : ""));
          const control = ["officerAppointments","memberStatusHistory","memberCorrectionReviews"].includes(storeName) && fieldName === "memberId"
            ? await memberAppointmentLinkControl(record[fieldName] || "")
            : storeName === "engagements" && fieldName === "stakeholderId"
              ? await stakeholderLinkControl(record[fieldName] || "")
              : storeName === "engagements" && Object.prototype.hasOwnProperty.call(engagementRecordLinkTargets, fieldName)
                ? await engagementRecordLinkControl(fieldName, record[fieldName] || "")
                : fieldControl(fieldName, rule);
          label.htmlFor = control.id;
          if (!(storeName === "engagements" && fieldName === "stakeholderId")) {
            control.value = record[fieldName] === undefined || record[fieldName] === null ? "" : String(record[fieldName]);
          }
          editControls[fieldName] = control;
          wrapper.append(label, control);
          editForm.append(wrapper);
        }
        const editSave = element("button", "primary-button", "Save draft changes");
        editSave.type = "submit";
        const editFeedback = element("p", "form-feedback");
        editFeedback.setAttribute("aria-live", "polite");
        editForm.append(editSave, editFeedback);
        editForm.addEventListener("submit", async event => {
          event.preventDefault();
          const changes = {};
          for (const [fieldName, rule] of Object.entries(schema.fields)) {
            if (storeName === "members" && ["membershipStatus","statusEffectiveDate","statusChangeReason","statusChangeDetails"].includes(fieldName)) continue;
            const value = editControls[fieldName].value.trim();
            changes[fieldName] = value === "" ? "" :
              (rule.type === "number" || rule.type === "money" ? Number(value) : value);
          }
          editSave.disabled = true;
          editFeedback.textContent = "Validating and saving draft changes…";
          try {
            await TBRecords.updateDraft(storeName, record.id, changes);
            editFeedback.textContent = "Draft changes saved and local change history updated.";
            await renderRecords(storeName, schema, focusRecordId);
          } catch (error) {
            editFeedback.textContent = error.message;
          } finally {
            editSave.disabled = false;
          }
        });
        editDetails.append(editForm);
        if (record.id === focusRecordId) editDetails.open = true;
        card.append(editDetails);
      }

      if (storeName === "documents") {
        const versionDetails = element("details", "record-history");
        versionDetails.append(element("summary", "", "Document version history"));
        versionDetails.append(element("p", "muted", "Version entries record a change label and description only. They do not store files, prove which file is current or verify document authenticity."));
        const versions = (await TBRecords.listRecords("documentVersions"))
          .filter(item => item.documentId === record.id)
          .sort((left, right) => (left.changedOn || "").localeCompare(right.changedOn || "") || (left.createdAt || "").localeCompare(right.createdAt || ""));
        if (!versions.length) {
          versionDetails.append(element("p", "muted", "No version entries recorded for this document."));
        } else {
          const versionList = element("ol", "history-list");
          for (const version of versions) {
            const item = element("li", "");
            item.append(element("strong", "", version.versionLabel + (version.changedOn ? " · " + version.changedOn : "")));
            if (version.changeSummary) item.append(element("p", "muted", version.changeSummary));
            if (version.fileName) item.append(element("small", "record-meta", "File name recorded: " + version.fileName + " (file not stored)"));
            versionList.append(item);
          }
          versionDetails.append(versionList);
        }
        const versionForm = element("form", "record-entry-form");
        const versionFields = [
          ["versionLabel", "Version label (e.g. 1.0 or Revised copy)", "text", true, 40],
          ["changedOn", "Change date", "date", true],
          ["changeSummary", "What changed", "textarea", false],
          ["fileName", "File name (metadata only)", "text", false, 240]
        ];
        const versionControls = {};
        for (const [name, labelText, type, required, max] of versionFields) {
          const wrapper = element("div", "form-field");
          wrapper.append(element("label", "field-label", labelText + (required ? " *" : "")));
          const control = element(type === "textarea" ? "textarea" : "input", "field-control");
          if (type !== "textarea") control.type = type;
          else control.rows = 3;
          if (max) control.maxLength = max;
          control.name = name;
          control.required = required;
          versionControls[name] = control;
          wrapper.append(control);
          versionForm.append(wrapper);
        }
        const versionSave = element("button", "primary-button", "Add version entry");
        versionSave.type = "submit";
        const versionFeedback = element("p", "form-feedback");
        versionFeedback.setAttribute("aria-live", "polite");
        versionForm.append(versionSave, versionFeedback);
        versionForm.addEventListener("submit", async event => {
          event.preventDefault();
          const versionLabel = versionControls.versionLabel.value.trim();
          const duplicateVersion = versions.find(item => item.versionLabel.trim().toLocaleLowerCase() === versionLabel.toLocaleLowerCase());
          if (duplicateVersion) {
            versionFeedback.textContent = "That version label is already recorded for this document. Use a distinct label.";
            return;
          }
          versionSave.disabled = true;
          versionFeedback.textContent = "Saving version metadata…";
          try {
            await TBRecords.addRecord("documentVersions", {
              documentId: record.id,
              versionLabel,
              changedOn: versionControls.changedOn.value,
              changeSummary: versionControls.changeSummary.value.trim(),
              fileName: versionControls.fileName.value.trim()
            });
            versionFeedback.textContent = "Version entry saved locally. No file was uploaded or verified.";
            await renderRecords(storeName, schema);
          } catch (error) {
            versionFeedback.textContent = error.message;
          } finally {
            versionSave.disabled = false;
          }
        });
        versionDetails.append(versionForm);
        card.append(versionDetails);
      }

      if (TBValidation.getSchema("evidenceLinks").fields.targetStore.values.includes(storeName)) {
        const evidenceDetails = element("details", "record-history");
        evidenceDetails.append(element("summary", "", "Link an evidence reference"));
        evidenceDetails.append(element("p", "warning-strip", "Record an evidence description only. Classification is a label, not access control. Do not include confidential details or restricted financial information. No file is uploaded, inspected, authenticated or verified."));
        const evidenceForm = element("form", "record-entry-form");
        const docs = await TBRecords.listRecords("documents");
        const evidenceFields = [
          ["evidenceType", "Evidence type", "choice", ["signed_minutes","attendance_sheet","receipt","quotation","invoice","project_photo","completion_certificate","correspondence","other"], true],
          ["evidenceTitle", "Evidence title / description", "text", null, true],
          ["evidenceDate", "Evidence date", "date", null, false],
          ["source", "Source / issuer", "text", null, false],
          ["documentRecordId", "Linked document register entry (optional)", "document", docs, false],
          ["confidentiality", "Classification label", "choice", ["public","member","internal","confidential","restricted"], true],
          ["notes", "Notes (not verification)", "textarea", null, false]
        ];
        const evidenceControls = {};
        for (const [name, labelText, type, values, required] of evidenceFields) {
          const wrapper = element("div", "form-field");
          wrapper.append(element("label", "field-label", labelText + (required ? " *" : "")));
          let control;
          if (type === "choice" || type === "document") {
            control = element("select", "field-control");
            const blank = element("option", "", type === "document" ? "No document register entry linked" : "Choose " + labelText.toLowerCase());
            blank.value = "";
            control.append(blank);
            const options = type === "document" ? values.map(item => ({value:item.id,label:item.reference+" · "+item.title})) : values.map(value => ({value,label:value.replaceAll("_"," ")}));
            for (const optionData of options) {
              const option = element("option", "", optionData.label);
              option.value = optionData.value;
              control.append(option);
            }
          } else if (type === "textarea") {
            control = element("textarea", "field-control");
            control.rows = 3;
          } else {
            control = element("input", "field-control");
            control.type = type;
            if (type === "text") control.maxLength = name === "evidenceTitle" ? 240 : 180;
          }
          control.name = name;
          control.required = required;
          evidenceControls[name] = control;
          wrapper.append(control);
          evidenceForm.append(wrapper);
        }
        const evidenceSave = element("button", "primary-button", "Save evidence reference");
        evidenceSave.type = "submit";
        const evidenceFeedback = element("p", "form-feedback");
        evidenceFeedback.setAttribute("aria-live", "polite");
        evidenceForm.append(evidenceSave, evidenceFeedback);
        evidenceForm.addEventListener("submit", async event => {
          event.preventDefault();
          evidenceSave.disabled = true;
          evidenceFeedback.textContent = "Saving metadata-only evidence reference…";
          try {
            await TBRecords.addRecord("evidenceLinks", {
              targetStore: storeName, targetRecordId: record.id, targetReference: record.reference,
              evidenceType: evidenceControls.evidenceType.value,
              evidenceTitle: evidenceControls.evidenceTitle.value.trim(),
              evidenceDate: evidenceControls.evidenceDate.value,
              source: evidenceControls.source.value.trim(),
              documentRecordId: evidenceControls.documentRecordId.value,
              notes: evidenceControls.notes.value.trim(),
              confidentiality: evidenceControls.confidentiality.value
            });
            evidenceFeedback.textContent = "Evidence reference saved locally. No file was uploaded or verified.";
            await renderRecords(storeName, schema);
          } catch (error) {
            evidenceFeedback.textContent = error.message;
          } finally {
            evidenceSave.disabled = false;
          }
        });
        evidenceDetails.append(evidenceForm);
        const linkedEvidence = (await TBRecords.listRecords("evidenceLinks")).filter(item =>
          item.targetStore === storeName && item.targetRecordId === record.id
        );
        if (linkedEvidence.length) {
          evidenceDetails.append(element("h4", "subheading", "Recorded evidence references"));
          for (const evidence of linkedEvidence) {
            const evidenceCard = element("div", "record-card");
            evidenceCard.append(element("strong", "", evidence.reference + " · " + evidence.evidenceTitle));
            evidenceCard.append(element("p", "", "Type: " + evidence.evidenceType.replaceAll("_", " ")));
            if (evidence.evidenceDate) evidenceCard.append(element("p", "muted", "Evidence date: " + evidence.evidenceDate));
            if (evidence.source) evidenceCard.append(element("p", "muted", "Source / issuer: " + evidence.source));
            if (evidence.documentRecordId) {
              const linkedDoc = docs.find(item => item.id === evidence.documentRecordId);
              evidenceCard.append(element("p", "muted", linkedDoc ? "Document register: " + linkedDoc.reference + " · " + linkedDoc.title : "Linked document register entry is unavailable"));
            }
            evidenceCard.append(element("p", "info-strip", "Classification label: " + evidence.confidentiality + " · This label does not restrict access · File not uploaded or verified"));
            if (evidence.notes) evidenceCard.append(element("p", "muted", "Notes: " + evidence.notes));
            evidenceDetails.append(evidenceCard);
          }
        }
        card.append(evidenceDetails);
      }

      if (storeName !== "recordCorrections") {
        const correctionDetails = element("details", "record-history");
        correctionDetails.append(element("summary", "", "Prepare a correction proposal"));
        correctionDetails.append(element("p", "muted", "This creates a separate local draft proposal. It does not change the original record and is not submitted, reviewed or approved."));
        const correctionForm = element("form", "record-entry-form");
        const fields = [
          ["reason", "Reason for proposed correction", 3],
          ["proposedChanges", "Describe the proposed corrected information", 5],
          ["supportingEvidenceNotes", "Supporting evidence notes (no file upload)", 3]
        ];
        const controls = {};
        for (const [name, labelText, rows] of fields) {
          const wrapper = element("div", "form-field");
          const label = element("label", "field-label", labelText + (name !== "supportingEvidenceNotes" ? " *" : ""));
          const control = element("textarea", "field-control");
          control.name = name;
          control.rows = rows;
          control.required = name !== "supportingEvidenceNotes";
          controls[name] = control;
          wrapper.append(label, control);
          correctionForm.append(wrapper);
        }
        const proposalButton = element("button", "primary-button", "Save correction proposal draft");
        proposalButton.type = "submit";
        const proposalFeedback = element("p", "form-feedback");
        proposalFeedback.setAttribute("aria-live", "polite");
        correctionForm.append(proposalButton, proposalFeedback);
        correctionForm.addEventListener("submit", async (event) => {
          event.preventDefault();
          proposalButton.disabled = true;
          proposalFeedback.textContent = "Saving separate proposal…";
          try {
            await TBRecords.addRecord("recordCorrections", {
              targetStore: storeName, targetRecordId: record.id, targetReference: record.reference,
              reason: controls.reason.value.trim(), proposedChanges: controls.proposedChanges.value.trim(),
              supportingEvidenceNotes: controls.supportingEvidenceNotes.value.trim(),
              preparedOn: new Date().toISOString().slice(0, 10)
            });
            proposalFeedback.textContent = "Correction proposal saved separately. Original record was not changed.";
            controls.reason.value = "";
            controls.proposedChanges.value = "";
            controls.supportingEvidenceNotes.value = "";
            await renderRecords(storeName, schema);
          } catch (error) {
            proposalFeedback.textContent = error.message;
          } finally {
            proposalButton.disabled = false;
          }
        });
        correctionDetails.append(correctionForm);
        const proposals = (await TBRecords.listRecords("recordCorrections")).filter(item =>
          item.targetStore === storeName && item.targetRecordId === record.id
        );
        if (proposals.length) {
          correctionDetails.append(element("h4", "subheading", "Separate correction proposals"));
          for (const proposal of proposals) {
            const proposalCard = element("div", "record-card");
            proposalCard.append(element("strong", "", proposal.reference + " · Local draft proposal"));
            proposalCard.append(element("p", "", "Reason: " + proposal.reason));
            proposalCard.append(element("p", "", "Proposed information: " + proposal.proposedChanges));
            if (proposal.supportingEvidenceNotes) proposalCard.append(element("p", "muted", "Evidence notes: " + proposal.supportingEvidenceNotes));
            proposalCard.append(element("small", "record-meta", "Prepared " + proposal.preparedOn + " · Original record remains unchanged"));
            correctionDetails.append(proposalCard);
          }
        }
        card.append(correctionDetails);
      }
      if (record.status === "draft" && !["members","recordCorrections","evidenceLinks","memberStatusHistory"].includes(storeName)) {
        const archiveButton = element("button", "secondary-button", "Archive this draft");
        archiveButton.type = "button";
        archiveButton.addEventListener("click", async () => {
          if (!window.confirm("Archive " + record.reference + "? The record will be hidden from the active list but retained in this browser and can be restored. No record will be deleted.")) return;
          archiveButton.disabled = true;
          try {
            await TBRecords.archiveRecord(storeName, record.id);
            await renderRecords(storeName, schema);
          } catch (error) {
            window.alert("Archive was not completed: " + error.message);
            archiveButton.disabled = false;
          }
        });
        card.append(archiveButton);
      }
      if (storeName === "handovers") {
        const printButton = element("button", "secondary-button", "Print branded handover draft");
        printButton.type = "button";
        printButton.addEventListener("click", () => printHandoverRecord(record, schema));
        card.append(printButton);
      }
      if (storeName === "minutes") {
        const printButton = element("button", "secondary-button", "Print branded minutes + attendance");
        printButton.type = "button";
        printButton.addEventListener("click", () => printMeetingMinutes(record));
        card.append(printButton);
      }
      if (storeName === "meetings") {
        const printButton = element("button", "secondary-button", "Print meeting attendance sheet");
        printButton.type = "button";
        printButton.addEventListener("click", () => printAttendanceSheet(record));
        card.append(printButton);
      }
      if (storeName === "correspondence" || storeName === "documents") {
        const printButton = element("button", "secondary-button",
          storeName === "correspondence" ? "Print branded correspondence register entry" : "Print branded document register entry");
        printButton.type = "button";
        printButton.addEventListener("click", () => printRegisterEntry(record, storeName));
        card.append(printButton);
      }
      const printableRegisters = ["committees","agendaItems","resolutions","actionItems","projects","projectMilestones","activities","progressUpdates","assets","incomeActivities","visitors","stakeholders","engagements"];
      if (printableRegisters.includes(storeName)) {
        const printButton = element("button", "secondary-button", "Print branded " + schema.title.toLowerCase() + " entry");
        printButton.type = "button";
        printButton.addEventListener("click", () => printBrandedRegisterRecord(record, schema, storeName));
        card.append(printButton);
      }
      listHost.append(card);
      if (record.id === focusRecordId) card.scrollIntoView({ behavior: "smooth", block: "center" });
    }
    if (archivedOnly.length) {
      const archiveSection = element("section", "archive-section");
      archiveSection.append(element("h3", "subheading", "Archived records"));
      archiveSection.append(element("p", "muted", "Archived drafts remain stored with their original IDs and references. Linked records are not deleted. Restore returns a record to the active list."));
      for (const record of archivedOnly) {
        const archivedCard = element("article", "record-card");
        const firstField = Object.entries(schema.fields).find(([key]) => record[key] !== undefined && record[key] !== "");
        archivedCard.append(element("strong", "", record.reference + " · " + (firstField ? String(record[firstField[0]]) : "Archived record")));
        archivedCard.append(element("small", "record-meta", "Archived " + new Date(record.archivedAt).toLocaleString()));
        const restoreButton = element("button", "primary-button", "Restore record");
        restoreButton.type = "button";
        restoreButton.addEventListener("click", async () => {
          if (!window.confirm("Restore " + record.reference + " to the active register? Its original reference and linked records will be preserved.")) return;
          restoreButton.disabled = true;
          try {
            await TBRecords.restoreArchivedRecord(storeName, record.id);
            await renderRecords(storeName, schema);
          } catch (error) {
            window.alert("Restore was not completed: " + error.message);
            restoreButton.disabled = false;
          }
        });
        archivedCard.append(restoreButton);
        archiveSection.append(archivedCard);
      }
      listHost.append(archiveSection);
    }
  } catch (error) {
    listHost.append(element("p", "error-text", error.message));
  }
}

const REPORT_GROUPS = [
  ["Membership & officers", ["members", "memberStatusHistory", "memberCorrectionReviews", "officerAppointments", "committees"]],
  ["Meetings & attendance", ["meetings", "agendaItems", "attendance", "minutes"]],
  ["Decisions & actions", ["resolutions", "actionItems", "recordCorrections"]],
  ["Correspondence", ["correspondence"]],
  ["Documents & evidence", ["documents", "documentVersions", "evidenceLinks"]],
  ["Projects & activities", ["projects", "projectMilestones", "activities", "progressUpdates"]],
  ["Assets & property", ["assets", "assetMovements", "assetMaintenance", "incomeActivities"]],
  ["Visitors & stakeholders", ["visitors", "stakeholders", "engagements"]]
];
const REPORT_LABELS = {
  members: "Members", memberStatusHistory: "Membership status history", memberCorrectionReviews: "Membership correction & verification", officerAppointments: "Officer appointments", committees: "Committees",
  meetings: "Meetings", agendaItems: "Agenda items", attendance: "Attendance", minutes: "Minutes",
  resolutions: "Resolutions", actionItems: "Action items", recordCorrections: "Correction proposals", correspondence: "Correspondence",
  documents: "Documents", documentVersions: "Document versions", evidenceLinks: "Evidence references", projects: "Projects",
  projectMilestones: "Project milestones", activities: "Activities", progressUpdates: "Progress updates",
  assets: "Assets", assetMovements: "Asset movements", assetMaintenance: "Asset maintenance", incomeActivities: "Income-generating activities",
  visitors: "Visitor records", stakeholders: "Stakeholders", engagements: "Engagements"
};

async function buildMembershipLifecycleControls() {
  const wrap = element("section", "report-workspace");
  wrap.append(element("p","info-strip","Use this workflow for each change after a member is first registered. It updates the current member status and creates the linked history entry in one database transaction. It does not certify the VDC decision or replace minutes/resolutions."));
  wrap.append(element("p","warning-strip","A deceased status is terminal in this workflow. It cannot be reinstated. Do not archive member records; use status changes so their identity and linked history remain available. Active officer appointments are not automatically ended—record appointment decisions separately."));
  const members = await TBRecords.listRecords("members");
  const eligible = members.filter(m => m.membershipStatus && m.membershipStatus !== "deceased");
  const form = element("form","record-entry-form");
  const addField=(labelText,control)=>{const w=element("div","form-field");const l=element("label","field-label",labelText);w.append(l,control);form.append(w);};
  const memberSelect=element("select","field-control");
  memberSelect.required=true;
  memberSelect.append(new Option("Select a member",""));
  for(const m of eligible){const o=new Option((m.fullName||"Unnamed member")+" · "+(m.membershipNumber||m.reference)+" · "+m.membershipStatus,m.id);memberSelect.append(o);}
  addField("Member",memberSelect);
  const current=element("p","muted","Select a member to see the current recorded status.");
  form.append(current);
  const statusSelect=fieldControl("newStatus",TBValidation.getSchema("memberStatusHistory").fields.newStatus);
  addField("New membership status",statusSelect);
  const reasonSelect=fieldControl("changeReason",TBValidation.getSchema("memberStatusHistory").fields.changeReason);
  for (const option of [...reasonSelect.options]) if (option.value === "initial_registration") option.remove();
  addField("Reason for change",reasonSelect);
  const dateInput=fieldControl("effectiveDate",TBValidation.getSchema("memberStatusHistory").fields.effectiveDate);
  dateInput.required=true;
  addField("Effective date",dateInput);
  const byInput=fieldControl("recordedBy",TBValidation.getSchema("memberStatusHistory").fields.recordedBy);
  byInput.required=true;
  addField("Officer recording the change",byInput);
  const details=fieldControl("changeDetails",TBValidation.getSchema("memberStatusHistory").fields.changeDetails);
  addField("Explanation / decision context",details);
  const ref=fieldControl("decisionReference",TBValidation.getSchema("memberStatusHistory").fields.decisionReference);
  addField("VDC minute / resolution / supporting reference (if available)",ref);
  const guidance=element("p","muted","Select a reason that matches the new status. Withdrawal and administrative inactivation both lead to inactive; reinstatement leads to active; temporary suspension leads to suspended; deceased leads to deceased; pending review leads to pending. Use Other only with an explanation.");
  form.append(guidance);
  const submit=element("button","primary-button","Record status change and history");submit.type="submit";
  const feedback=element("p","form-feedback");feedback.setAttribute("aria-live","polite");
  form.append(submit,feedback);
  memberSelect.addEventListener("change",()=>{
    const m=eligible.find(x=>x.id===memberSelect.value);
    current.textContent=m?"Current recorded status: "+m.membershipStatus+" · Member reference: "+m.reference:"Select a member to see the current recorded status.";
  });
  reasonSelect.addEventListener("change",()=>{
    const expected={temporary_suspension:"suspended",voluntary_withdrawal:"inactive",administrative_inactivation:"inactive",deceased:"deceased",reinstatement:"active",pending_review:"pending"};
    if(expected[reasonSelect.value])statusSelect.value=expected[reasonSelect.value];
    details.required=reasonSelect.value==="other";
  });
  form.addEventListener("submit",async event=>{
    event.preventDefault();submit.disabled=true;feedback.textContent="Checking status and saving the linked history entry…";
    try{
      const result=await TBRecords.transitionMemberStatus(memberSelect.value,{
        newStatus:statusSelect.value,effectiveDate:dateInput.value,changeReason:reasonSelect.value,
        changeDetails:details.value.trim(),recordedBy:byInput.value.trim(),decisionReference:ref.value.trim()
      });
      feedback.textContent="Status changed to "+result.member.membershipStatus+". History entry "+result.history.reference+" saved with it.";
      const updated=await TBRecords.listRecords("members");eligible.splice(0,eligible.length,...updated.filter(m=>m.membershipStatus&&m.membershipStatus!=="deceased"));
      memberSelect.value="";current.textContent="Select a member to see the current recorded status.";form.reset();details.required=false;
    }catch(error){feedback.textContent=error.message;}
    finally{submit.disabled=false;}
  });
  wrap.append(form);
  wrap.append(element("p","muted",eligible.length+" eligible member record(s) with a current status are available. Members with no current status must first be reviewed in the Members register. Archived member records are not included."));
  return wrap;
}

async function buildMembershipSummaryControls() {
  const wrap = element("section", "report-workspace");
  wrap.append(element("p", "info-strip", "Prepare a separate, privacy-safe membership summary. It contains aggregate counts only and excludes member names, membership numbers, contact details, notes and individual status histories."));
  const preview = element("div", "report-output");
  const print = element("button", "primary-button", "Print membership summary / Save as PDF");
  print.type = "button";
  const refresh = element("button", "secondary-button", "Refresh summary");
  refresh.type = "button";
  const toolbar = element("div", "report-toolbar");
  toolbar.append(refresh, print);
  wrap.append(toolbar, preview);
  let summaryRows = [];
  let total = 0;
  async function generate() {
    preview.replaceChildren(element("p", "muted", "Reading local membership register…"));
    try {
      const members = await TBRecords.listRecords("members");
      const statuses = ["active", "pending", "suspended", "inactive", "deceased"];
      const counts = new Map(statuses.map(status => [status, 0]));
      counts.set("not recorded", 0);
      for (const member of members) {
        const status = statuses.includes(member.membershipStatus) ? member.membershipStatus : "not recorded";
        counts.set(status, (counts.get(status) || 0) + 1);
      }
      total = members.length;
      summaryRows = [...counts.entries()].map(([status, count]) => [status, count]);
      const section = element("section", "report-group");
      section.append(element("h3", "subheading", "Membership totals"));
      const stat = element("div", "report-stat");
      stat.append(element("span", "muted", "Active, non-archived member records"), element("strong", "", String(total)));
      section.append(stat);
      const table = element("table", "report-table");
      const head = element("thead");
      const header = element("tr");
      header.append(element("th", "", "Current recorded status"), element("th", "", "Number of records"));
      head.append(header);
      const body = element("tbody");
      for (const [status, count] of summaryRows) {
        const row = element("tr");
        row.append(element("td", "", status.replaceAll("_", " ")), element("td", "number-cell", String(count)));
        body.append(row);
      }
      table.append(head, body);
      section.append(table);
      section.append(element("p", "muted", "Archived member records are excluded. Status figures reflect the current status recorded on each member record; historical transitions are maintained separately."));
      preview.replaceChildren(section);
    } catch (error) {
      preview.replaceChildren(element("p", "error-text", "Membership summary could not be generated: " + error.message));
    }
  }
  print.addEventListener("click", () => {
    const printWindow = window.open("", "_blank");
    if (!printWindow) {
      window.alert("The print window was blocked. Allow pop-ups for this app and try again.");
      return;
    }
    const e = escapePrintText;
    const reportingDate = e(new Date().toLocaleDateString());
    const generatedAt = e(new Date().toLocaleString());
    const rows = summaryRows.map(([status, count]) =>
      "<tr><td>" + e(status.replaceAll("_", " ")) + "</td><td class=\"number\">" + e(count) + "</td></tr>"
    ).join("");
    const html = "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><base href=\"" +
      e(new URL("./", window.location.href).href) + "\"><title>Torro Bah VDC Membership Register Summary</title><style>" +
      "body{font:14px/1.55 Arial,sans-serif;color:#24332b;margin:28px auto;max-width:850px;padding:0 20px}" +
      "header{display:flex;align-items:center;gap:16px;border-bottom:3px solid #d9a83d;padding-bottom:14px;margin-bottom:22px}" +
      "header img{width:76px;height:76px;object-fit:contain;background:#0b3525;border-radius:10px}h1{font-size:21px;color:#0b3525;margin:0}header p{margin:3px 0;color:#40594a;font-size:12px}" +
      ".draft{padding:10px;border:1px solid #d9a83d;background:#fff8e8;font-weight:bold;margin:0 0 16px}.meta{margin:8px 0 18px}" +
      ".total{font-size:18px;font-weight:bold;padding:12px;border:1px solid #dfe7e0;margin:18px 0}table{width:100%;border-collapse:collapse;margin:12px 0 22px}th,td{border:1px solid #dfe7e0;padding:9px;text-align:left}th{background:#eef3ee}.number{text-align:right;font-variant-numeric:tabular-nums}" +
      ".foot{margin-top:22px;padding-top:10px;border-top:1px solid #dfe7e0;font-size:11px;color:#68786e}@media print{body{margin:0 auto;padding:0}header,.draft,.total,.foot{break-inside:avoid;page-break-inside:avoid}thead{display:table-header-group}tr{break-inside:avoid;page-break-inside:avoid}@page{size:auto;margin:18mm 16mm 20mm;@bottom-right{content:\"Page \" counter(page) \" of \" counter(pages);font:9px Arial,sans-serif;color:#68786e}}}" +
      "</style></head><body><header><img src=\"./assets/torro-bah-vdc-icon.svg\" alt=\"Torro Bah VDC emblem\"><div><p>TORRO BAH VILLAGE DEVELOPMENT COMMITTEE</p><h1>Membership Register Summary</h1><p>Torro Bah · Lower Baddib District · North Bank Region · The Gambia</p></div></header>" +
      "<p class=\"draft\">LOCAL PREVIEW SUMMARY — NOT A CERTIFIED MEMBERSHIP ROLL OR FORMAL VDC RESOLUTION</p>" +
      "<p class=\"meta\"><strong>Reporting date:</strong> " + reportingDate + " &nbsp; <strong>Generated:</strong> " + generatedAt + "</p>" +
      "<div class=\"total\">Active, non-archived member records counted: " + e(total) + "</div>" +
      "<h2>Current membership status distribution</h2><table><thead><tr><th>Status</th><th>Number of records</th></tr></thead><tbody>" + rows + "</tbody></table>" +
      "<p class=\"foot\">This summary is generated from the local browser profile only. It may be incomplete and has not been independently checked, approved or certified by the VDC. Archived records and records stored on other devices or browser profiles are not included. Status figures show current recorded values, not historical membership status on the reporting date. Verify against the VDC's authorised membership records before official use.</p>" +
      "<script>window.addEventListener('load',function(){window.print();});<\\/script></body></html>";
    printWindow.document.open();
    printWindow.document.write(html);
    printWindow.document.close();
  });
  refresh.addEventListener("click", generate);
  await generate();
  return wrap;
}

async function buildMembershipReconciliationControls() {
  const wrap = element("section", "report-workspace");
  wrap.append(element("h3", "subheading", "Membership reconciliation review"));
  wrap.append(element("p", "warning-strip", "This is a read-only quality check of active records on this device. It identifies possible duplicate membership numbers and incomplete entries; it does not change, merge, delete or certify any record. Review each finding against the VDC's authorised membership documents before making corrections."));
  const output = element("div", "report-output");
  const refresh = element("button", "secondary-button", "Run reconciliation again");
  refresh.type = "button";
  wrap.append(refresh, output);
  function appendIssueSection(titleText, entries, emptyText) {
    const section = element("section", "report-group");
    section.append(element("h4", "", titleText));
    if (!entries.length) {
      section.append(element("p", "muted", emptyText));
    } else {
      for (const entry of entries) {
        const card = element("article", "record-card");
        card.append(element("strong", "", entry.title));
        if (entry.detail) card.append(element("p", "muted", entry.detail));
        if (entry.missing && entry.missing.length) {
          card.append(element("p", "", "Missing: " + entry.missing.join(", ")));
        }
        section.append(card);
      }
    }
    output.append(section);
  }
  async function run() {
    output.replaceChildren(element("p", "muted", "Checking member records…"));
    refresh.disabled = true;
    try {
      const members = await TBRecords.listRecords("members");
      const byNumber = new Map();
      const missingNumbers = [];
      const incomplete = [];
      for (const member of members) {
        const number = String(member.membershipNumber || "").trim();
        if (!number) {
          missingNumbers.push(member);
        } else {
          const key = number.toLocaleUpperCase();
          if (!byNumber.has(key)) byNumber.set(key, []);
          byNumber.get(key).push(member);
        }
        const missing = [];
        if (!String(member.fullName || "").trim()) missing.push("Full name");
        if (!String(member.joinedOn || "").trim()) missing.push("Date joined");
        if (!String(member.membershipStatus || "").trim()) missing.push("Membership status");
        if (missing.length) incomplete.push({ member, missing });
      }
      const duplicates = [...byNumber.entries()].filter(([, group]) => group.length > 1);
      output.replaceChildren();
      const stats = element("div", "report-summary");
      for (const [label, count] of [
        ["Active member records checked", members.length],
        ["Duplicate membership-number groups", duplicates.length],
        ["Records missing membership numbers", missingNumbers.length],
        ["Records missing core details", incomplete.length]
      ]) {
        const tile = element("div", "report-stat");
        tile.append(element("span", "muted", label), element("strong", "", String(count)));
        stats.append(tile);
      }
      output.append(stats);
      const identify = member => {
        const name = String(member.fullName || "Name not recorded");
        const ref = String(member.reference || "No record reference");
        return name + " · " + ref;
      };
      appendIssueSection("Possible duplicate membership numbers",
        duplicates.map(([number, group]) => ({
          title: "Membership number " + number + " appears on " + group.length + " records",
          detail: group.map(identify).join(" | ")
        })),
        "No duplicate membership numbers were found among active records.");
      appendIssueSection("Membership numbers not recorded",
        missingNumbers.map(member => ({ title: identify(member), detail: "No membership number is recorded." })),
        "Every active member record has a membership number recorded.");
      appendIssueSection("Incomplete core member details",
        incomplete.map(({member, missing}) => ({ title: identify(member), missing })),
        "No missing core details were detected in the fields checked.");
      output.append(element("p", "report-footnote", "Checks are limited to active, non-archived records in this browser profile. Duplicate comparison ignores leading/trailing spaces and letter case, but does not prove that two records refer to the same person. The check does not validate identity, eligibility, membership approval or the accuracy of source documents. Archived records and other devices are excluded."));
    } catch (error) {
      output.replaceChildren(element("p", "error-text", "Reconciliation could not be completed: " + error.message));
    } finally {
      refresh.disabled = false;
    }
  }
  refresh.addEventListener("click", run);
  await run();
  return wrap;
}

async function buildReportControls() {
  const wrap = element("div", "report-workspace");
  wrap.append(element("p", "info-strip", "Aggregate report only. It displays register names, counts, draft counts and the latest update time; it does not display record fields, names, contact details, correspondence text, document contents, privacy classifications or finance records. Counts are read from this browser profile and may be incomplete."));
  const toolbar = element("div", "report-toolbar");
  const fromLabel = element("label", "field-label", "Records created from");
  const fromDate = element("input", "field-control");
  fromDate.type = "date";
  fromDate.setAttribute("aria-label", "Records created from date");
  const toLabel = element("label", "field-label", "Records created to");
  const toDate = element("input", "field-control");
  toDate.type = "date";
  toDate.setAttribute("aria-label", "Records created to date");
  const refresh = element("button", "secondary-button", "Apply filters / Refresh");
  const print = element("button", "primary-button", "Print / Save as PDF");
  toolbar.append(fromLabel, fromDate, toLabel, toDate, refresh, print);
  const summary = element("div", "report-summary");
  const output = element("div", "report-output");
  wrap.append(toolbar, summary, output);
  async function generate() {
    if (fromDate.value && toDate.value && fromDate.value > toDate.value) {
      output.replaceChildren(element("p", "error-text", "The start date cannot be later than the end date."));
      return;
    }
    refresh.disabled = true;
    output.replaceChildren(element("p", "muted", "Reading local registers…"));
    summary.replaceChildren();
    try {
      const rows = [];
      let total = 0;
      let drafts = 0;
      let latest = null;
      let visitorFollowUps = 0;
      let visitorFollowUpsCompleted = 0;
      let engagementFollowUps = 0;
      let engagementFollowUpsCompleted = 0;
      let stakeholderNextReviews = 0;
      let stakeholderReviewsCompleted = 0;
      let followUpsOverdue = 0;
      let followUpsNeedingDetails = 0;
      const reportToday = new Date().toISOString().slice(0, 10);
      const memberStatuses = new Map();
      const appointmentPositions = new Map();
      const appointmentStatuses = new Map();
      const statusTransitions = new Map();
      const statusChangeReasons = new Map();
      let membersCounted = 0;
      let appointmentsCounted = 0;
      let statusChangesCounted = 0;
      const visitorCategories = new Map();
      const stakeholderTypes = new Map();
      const stakeholderStatuses = new Map();
      const engagementTypes = new Map();
      const engagementLinks = { stakeholder: 0, project: 0, correspondence: 0, visitor: 0, document: 0 };
      let engagementsWithCommitments = 0;
      const increment = (map, key) => {
        if (!key) return;
        map.set(key, (map.get(key) || 0) + 1);
      };
      for (const [group, stores] of REPORT_GROUPS) {
        const groupRows = [];
        for (const store of stores) {
          const allRecords = await TBRecords.listRecords(store);
          const records = allRecords.filter(record => {
            const createdDate = String(record.createdAt || "").slice(0, 10);
            if (fromDate.value && (!createdDate || createdDate < fromDate.value)) return false;
            if (toDate.value && (!createdDate || createdDate > toDate.value)) return false;
            return true;
          });
          const draftCount = records.filter(record => record.status === "draft").length;
          if (store === "members") {
            membersCounted += records.length;
            records.forEach(record => increment(memberStatuses, record.membershipStatus || "not recorded"));
          }
          if (store === "officerAppointments") {
            appointmentsCounted += records.length;
            records.forEach(record => {
              increment(appointmentPositions, record.position || "not recorded");
              increment(appointmentStatuses, record.appointmentStatus || "not recorded");
            });
          }
          if (store === "memberStatusHistory") {
            statusChangesCounted += records.length;
            records.forEach(record => {
              const transition = (record.previousStatus || "unknown") + " → " + (record.newStatus || "unknown");
              increment(statusTransitions, transition);
              increment(statusChangeReasons, record.changeReason || "not recorded");
            });
          }
          if (["visitors","engagements","stakeholders"].includes(store)) {
            for (const record of records) {
              const stakeholderScheduled = store === "stakeholders" && Boolean(record.nextFollowUpDate || record.nextFollowUpStatus || record.nextFollowUpCompletedDate || record.nextFollowUpCompletedBy);
              const required = store === "stakeholders" ? stakeholderScheduled : record.followUpRequired === "yes";
              const dueDate = store === "stakeholders" ? record.nextFollowUpDate : record.followUpDate;
              const officer = store === "stakeholders" ? record.responsibleOfficer : (store === "visitors" ? record.followUpResponsible : record.responsibleOfficer);
              const status = store === "stakeholders" ? record.nextFollowUpStatus : record.followUpStatus;
              const completedDate = store === "stakeholders" ? record.nextFollowUpCompletedDate : record.followUpCompletedDate;
              const completedBy = store === "stakeholders" ? record.nextFollowUpCompletedBy : record.followUpCompletedBy;
              if (required && status !== "completed" && typeof dueDate === "string" && /^\\d{4}-\\d{2}-\\d{2}$/.test(dueDate) && dueDate < reportToday) followUpsOverdue++;
              if (required && (!dueDate || !/^\\d{4}-\\d{2}-\\d{2}$/.test(dueDate) || !String(officer || "").trim() ||
                  (status === "completed" && (!completedDate || !/^\\d{4}-\\d{2}-\\d{2}$/.test(completedDate) || !String(completedBy || "").trim())))) followUpsNeedingDetails++;
            }
          }
          if (store === "visitors") {
            visitorFollowUps += records.filter(record => record.followUpRequired === "yes" && record.followUpStatus !== "completed").length;
            visitorFollowUpsCompleted += records.filter(record => record.followUpRequired === "yes" && record.followUpStatus === "completed").length;
            records.forEach(record => increment(visitorCategories, record.visitorCategory));
          }
          if (store === "engagements") {
            engagementFollowUps += records.filter(record => record.followUpRequired === "yes" && record.followUpStatus !== "completed").length;
            engagementFollowUpsCompleted += records.filter(record => record.followUpRequired === "yes" && record.followUpStatus === "completed").length;
            records.forEach(record => {
              increment(engagementTypes, record.engagementType);
              if (record.commitments && record.commitments.trim()) engagementsWithCommitments++;
              if (record.stakeholderId) engagementLinks.stakeholder++;
              if (record.linkedProjectId) engagementLinks.project++;
              if (record.correspondenceRecordId) engagementLinks.correspondence++;
              if (record.visitorRecordId) engagementLinks.visitor++;
              if (record.documentRecordId) engagementLinks.document++;
            });
          }
          if (store === "stakeholders") {
            stakeholderNextReviews += records.filter(record => Boolean(record.nextFollowUpDate) && record.nextFollowUpStatus !== "completed").length;
            stakeholderReviewsCompleted += records.filter(record => Boolean(record.nextFollowUpDate) && record.nextFollowUpStatus === "completed").length;
            records.forEach(record => {
              increment(stakeholderTypes, record.stakeholderType);
              increment(stakeholderStatuses, record.relationshipStatus);
            });
          }
          const timestamps = records.map(record => Date.parse(record.updatedAt)).filter(Number.isFinite);
          const storeLatest = timestamps.length ? Math.max(...timestamps) : null;
          if (storeLatest && (!latest || storeLatest > latest)) latest = storeLatest;
          total += records.length;
          drafts += draftCount;
          groupRows.push({ label: REPORT_LABELS[store] || store, count: records.length, drafts: draftCount });
        }
        rows.push({ group, stores: groupRows });
      }
      const period = fromDate.value || toDate.value
        ? (fromDate.value || "Beginning") + " to " + (toDate.value || "Today")
        : "All available dates";
      const stats = [
        ["Members counted in selected period", String(membersCounted)],
        ["Officer appointments counted", String(appointmentsCounted)],
        ["Recorded membership status changes", String(statusChangesCounted)],
        ["Records counted", String(total)],
        ["Records marked draft", String(drafts)],
        ["Reporting period", period],
        ["Finance registers", "Excluded / locked"],
        ["Visitor follow-ups still outstanding", String(visitorFollowUps)],
        ["Visitor follow-ups recorded completed", String(visitorFollowUpsCompleted)],
        ["Engagement follow-ups still outstanding", String(engagementFollowUps)],
        ["Engagement follow-ups recorded completed", String(engagementFollowUpsCompleted)],
        ["Stakeholder reviews still outstanding", String(stakeholderNextReviews)],
        ["Stakeholder reviews recorded completed", String(stakeholderReviewsCompleted)],
        ["Follow-up actions overdue", String(followUpsOverdue)],
        ["Follow-up records needing date, officer or completion details", String(followUpsNeedingDetails)],
        ["Latest update in period", latest ? new Date(latest).toLocaleString() : "No matching records"]
      ];
      for (const [label, value] of stats) {
        const card = element("div", "report-stat");
        card.append(element("span", "muted", label), element("strong", "", value));
        summary.append(card);
      }
      output.replaceChildren(element("p","muted","Follow-up figures above are calculated only from active records created within the selected reporting period. Overdue is compared with the device's current date. These aggregate counts are indicators, not a substitute for the privacy-safe Consistency Review in the Follow-up Register; they do not verify completion or record accuracy."));
      output.append(element("h3", "subheading", "Register totals"));
      for (const group of rows) {
        const section = element("section", "report-group");
        section.append(element("h4", "", group.group));
        const table = element("table", "report-table");
        const thead = element("thead");
        const header = element("tr");
        for (const label of ["Register", "Records created in period", "Drafts"]) header.append(element("th", "", label));
        thead.append(header);
        const tbody = element("tbody");
        for (const row of group.stores) {
          const tr = element("tr");
          tr.append(element("td", "", row.label), element("td", "number-cell", String(row.count)), element("td", "number-cell", String(row.drafts)));
          tbody.append(tr);
        }
        table.append(thead, tbody);
        section.append(table);
        output.append(section);
      }
      function appendBreakdown(titleText, map, labels = {}) {
        const entries = [...map.entries()].sort((left, right) => right[1] - left[1] || left[0].localeCompare(right[0]));
        const section = element("section", "report-group");
        section.append(element("h4", "", titleText));
        if (!entries.length) {
          section.append(element("p", "muted", "No matching records in this category."));
        } else {
          const table = element("table", "report-table");
          const head = element("thead");
          const header = element("tr");
          header.append(element("th", "", "Category"), element("th", "", "Count"));
          head.append(header);
          const body = element("tbody");
          for (const [key, count] of entries) {
            const row = element("tr");
            row.append(element("td", "", labels[key] || key.replaceAll("_", " ")), element("td", "number-cell", String(count)));
            body.append(row);
          }
          table.append(head, body);
          section.append(table);
        }
        output.append(section);
      }
      output.append(element("h3", "subheading", "Membership & officer overview"));
      output.append(element("p", "muted", "These figures count active, non-archived records created within the selected reporting period. Status distribution reflects the current status value on those member records, not a reconstruction of historical status at the start or end of the period."));
      appendBreakdown("Members by current recorded status", memberStatuses);
      appendBreakdown("Officer appointments by position", appointmentPositions);
      appendBreakdown("Officer appointments by recorded status", appointmentStatuses);
      appendBreakdown("Membership status transitions recorded", statusTransitions);
      appendBreakdown("Membership status changes by reason", statusChangeReasons, {
        initial_registration: "Initial registration", temporary_suspension: "Temporary suspension",
        voluntary_withdrawal: "Voluntary withdrawal", administrative_inactivation: "Administrative inactivation",
        deceased: "Deceased", reinstatement: "Reinstatement", pending_review: "Pending review", other: "Other"
      });
      output.append(element("h3", "subheading", "Visitor, stakeholder & engagement overview"));
      appendBreakdown("Visitor records by category", visitorCategories);
      appendBreakdown("Stakeholder directory by type", stakeholderTypes);
      appendBreakdown("Stakeholder relationship status", stakeholderStatuses);
      appendBreakdown("Engagement records by type", engagementTypes);
      const linkageSection = element("section", "report-group");
      linkageSection.append(element("h4", "", "Engagement traceability"));
      const linkageTable = element("table", "report-table");
      const linkageHead = element("thead");
      const linkageHeader = element("tr");
      linkageHeader.append(element("th", "", "Linked register"), element("th", "", "Engagements linked"));
      linkageHead.append(linkageHeader);
      const linkageBody = element("tbody");
      for (const [label, count] of [
        ["Stakeholder directory", engagementLinks.stakeholder],
        ["Projects", engagementLinks.project],
        ["Correspondence", engagementLinks.correspondence],
        ["Visitor records", engagementLinks.visitor],
        ["Document register", engagementLinks.document]
      ]) {
        const row = element("tr");
        row.append(element("td", "", label), element("td", "number-cell", String(count)));
        linkageBody.append(row);
      }
      linkageTable.append(linkageHead, linkageBody);
      linkageSection.append(linkageTable);
      linkageSection.append(element("p", "muted", "Engagements with a commitments field recorded: " + engagementsWithCommitments + ". This counts entries containing text; it does not verify that a commitment was authorised, accepted or fulfilled."));
      output.append(linkageSection);
      output.append(element("p", "report-footnote", "Generated " + new Date().toLocaleString() + ". Date filters use each record's creation date; latest update is shown for matching records and may have occurred after the selected creation period. This report reflects local browser data only; it is not a signed, approved or independently verified VDC report."));
      output.append(element("p", "report-footnote", "Excluded from report content: all financial registers, member and officer names, membership numbers, contact details, correspondence summaries, document contents, visitor contact details, privacy-classification values and confidential narrative fields. The report still counts records in classified registers; classification labels do not remove them from aggregate totals. Records in other browser profiles or devices are not included."));
    } catch (error) {
      output.replaceChildren(element("p", "error-text", "Report could not be generated: " + error.message));
    } finally {
      refresh.disabled = false;
    }
  }
  refresh.addEventListener("click", generate);
  print.addEventListener("click", () => window.print());
  await generate();
  return wrap;
}

function buildBackupControls() {
  let pendingSerialized = null;
  let previewGeneration = 0;
  const wrap = element("div", "backup-workspace");
  const exportSection = element("section", "backup-section");
  exportSection.append(element("h3", "subheading", "Create encrypted backup"));
  exportSection.append(element("p", "warning-strip", "IMPORTANT: this is a full local-data backup, not a privacy-filtered export. It includes every supported local register and its saved field values, including names, contact details, free-text notes, confidential content and privacy-classification labels if any have been entered. Classification labels do not exclude records. Audit history and local app metadata are included. Finance registers are locked and must remain empty. AES-256-GCM authenticated encryption protects the exported file and detects changes to its encrypted contents; live browser storage remains unencrypted and accessible to anyone with access to this browser profile. The app cannot recover a lost passphrase. Use synthetic test data only until the app security release gates are passed."));
  exportSection.append(element("p", "muted", "The backup file is encrypted with a passphrase you choose. The app does not store or recover that passphrase. After export, confirm the file is actually present in Downloads, then keep at least two verified copies in separate locations (for example, the device and a separately controlled USB drive). Keep the passphrase separately from both copies. Maintain an independent backup log with the UTC filename, export date, file size, storage locations, custodian and last successful test-restore date. Do not clear browser data or reset the device until you have verified the backup file."));
  const exportPass = element("input", "field-control");
  exportPass.type = "password"; exportPass.autocomplete = "new-password"; exportPass.placeholder = "Backup passphrase (at least 12 characters)";
  const confirmPass = element("input", "field-control");
  confirmPass.type = "password"; confirmPass.autocomplete = "new-password"; confirmPass.placeholder = "Confirm backup passphrase";
  const exportButton = element("button", "primary-button", "Create and download encrypted backup");
  const exportFeedback = element("p", "form-feedback"); exportFeedback.setAttribute("aria-live", "polite");
  exportSection.append(exportPass, confirmPass, exportButton, exportFeedback);
  exportButton.addEventListener("click", async () => {
    exportButton.disabled = true; exportFeedback.textContent = "Encrypting local records…";
    try {
      if (exportPass.value !== confirmPass.value) throw new Error("The two passphrases do not match.");
      const serialized = await TBBackup.createEncryptedBackup(exportPass.value);
      const backupStamp = new Date().toISOString().replace(/[-:]/g, "").replace(/\.\d{3}Z$/, "Z");
      const fileName = "torro-bah-vdc-encrypted-backup-" + backupStamp + ".tbvdcbackup";
      if (window.TorroBahBackupExport && typeof window.TorroBahBackupExport.saveBackup === "function") {
        const saveResult = await window.TorroBahBackupExport.saveBackup({ fileName, data: serialized });
        if (!saveResult || saveResult.verified !== true) {
          throw new Error("Android did not confirm an exact read-back match. Do not rely on this backup file.");
        }
        exportFeedback.textContent = "Encrypted backup saved and verified by reading the file back from Android (" + saveResult.byteLength + " bytes). Still run Decrypt and preview with your passphrase before relying on it. Keep the passphrase separately.";
      } else {
        const blob = new Blob([serialized], { type: "application/json" });
        const url = URL.createObjectURL(blob);
        const link = element("a");
        link.href = url; link.download = fileName;
        document.body.append(link); link.click(); link.remove();
        setTimeout(() => URL.revokeObjectURL(url), 60000);
        exportFeedback.textContent = "Download requested. The app cannot confirm that your browser saved the file. Open Downloads, check the file size, and run a fresh preview with the passphrase to verify that it decrypts before relying on it. Keep the passphrase separately; the app cannot recover it.";
      }
      exportPass.value = ""; confirmPass.value = "";
    } catch (error) { exportFeedback.textContent = error.message; }
    finally { exportButton.disabled = false; }
  });
  const restoreSection = element("section", "backup-section");
  restoreSection.append(element("h3", "subheading", "Preview and restore a backup"));
  restoreSection.append(element("p", "muted", "Select a backup file and enter its passphrase. Preview decrypts the file and checks its authenticated encryption integrity and basic backup structure without changing local records. Full register, link and audit-history validation runs during restoration. It checks the embedded Torro Bah VDC identity and displays register counts only, not names, contact details or narrative field values. Restore is allowed only for a verified Torro Bah backup and only when every local register on this device is empty. Older backups without a VDC identity can be previewed but cannot be restored here."));
  const file = element("input", "field-control"); file.type = "file"; file.accept = ".tbvdcbackup,.json,application/json";
  const importPass = element("input", "field-control"); importPass.type = "password"; importPass.autocomplete = "current-password"; importPass.placeholder = "Backup passphrase";
  const previewButton = element("button", "secondary-button", "Decrypt and preview backup");
  const restoreButton = element("button", "primary-button", "Restore into empty device"); restoreButton.disabled = true;
  const restoreFeedback = element("p", "form-feedback"); restoreFeedback.setAttribute("aria-live", "polite");
  restoreSection.append(file, importPass, previewButton, restoreButton, restoreFeedback);
  function invalidatePendingPreview() {
    previewGeneration += 1;
    pendingSerialized = null;
    restoreButton.disabled = true;
    restoreFeedback.textContent = "The selected file or passphrase changed. Preview the backup again before restoring.";
  }
  file.addEventListener("change", invalidatePendingPreview);
  importPass.addEventListener("input", invalidatePendingPreview);
  previewButton.addEventListener("click", async () => {
    const generation = ++previewGeneration;
    previewButton.disabled = true; restoreButton.disabled = true; pendingSerialized = null;
    restoreFeedback.textContent = "Decrypting and checking backup…";
    try {
      if (!file.files || !file.files[0]) throw new Error("Choose a backup file first.");
      const selectedFile = file.files[0];
      if (selectedFile.size > 50 * 1024 * 1024) throw new Error("Backup file is too large. The maximum supported encrypted backup file size is 50 MB.");
      const passphrase = importPass.value;
      const serialized = await selectedFile.text();
      const summary = await TBBackup.previewEncryptedBackup(serialized, passphrase);
      if (generation !== previewGeneration || file.files[0] !== selectedFile || importPass.value !== passphrase) {
        throw new Error("The selected file or passphrase changed during preview. Preview the backup again.");
      }
      pendingSerialized = serialized;
      const nonempty = Object.entries(summary.counts).filter(([,count]) => count > 0).map(([name,count]) => name + ": " + count).join(", ");
      const identityStatus = summary.identityVerified
        ? "VDC identity verified: Torro Bah VDC, Lower Baddib District, North Bank Region, The Gambia."
        : "WARNING: this older backup has no VDC identity marker. It may belong to another VDC; restoration is blocked.";
      restoreFeedback.textContent = identityStatus + " " + summary.totalRecords + " total record(s). " + (nonempty || "No records in the backup.") + ". Export date: " + summary.exportedAt + "; source database version: " + summary.databaseVersion + ". Counts only; no record field values are displayed. Preview only; nothing has been restored.";
      restoreButton.disabled = !summary.identityVerified;
    } catch (error) { restoreFeedback.textContent = error.message; }
    finally { previewButton.disabled = false; }
  });
  restoreButton.addEventListener("click", async () => {
    if (!pendingSerialized) return;
    if (!window.confirm("Restore these records only if this browser/device is empty? Existing local records will not be overwritten.")) return;
    restoreButton.disabled = true; restoreFeedback.textContent = "Restoring records…";
    try {
      const result = await TBBackup.restoreEncryptedBackup(pendingSerialized, importPass.value);
      restoreFeedback.textContent = "Restore complete: " + result.restoredRecords + " record(s) across " + result.restoredStores + " registers.";
      pendingSerialized = null; previewGeneration += 1; importPass.value = ""; file.value = "";
    } catch (error) {
      pendingSerialized = null;
      previewGeneration += 1;
      restoreButton.disabled = true;
      restoreFeedback.textContent = "Restore did not complete: " + error.message + " No successful restoration is being reported. Check the device's local registers before trying again; preview the backup again before any retry.";
    }
  });
  wrap.append(exportSection, restoreSection);
  return wrap;
}

async function buildFollowUpRegister() {
  const wrap = element("section", "follow-up-workspace");
  wrap.append(element("p", "info-strip", "Central review of scheduled visitor follow-ups, stakeholder reviews and engagement actions. Each item opens its original record; this register does not create duplicate records."));
  wrap.append(element("p", "muted", "Privacy-safe summary: names, contact details and discussion notes are not displayed here. Only active records saved in this browser are included. Completion is a locally recorded status, not independent verification."));
  const toolbar = element("div", "report-toolbar");
  const filterLabel = element("label", "field-label", "Review category");
  const filter = element("select", "field-control");
  [
    ["outstanding","All outstanding"],
    ["overdue","Overdue"],
    ["today","Due today"],
    ["upcoming","Upcoming"],
    ["incomplete","Missing date or responsible officer"],
    ["completed","Recorded completed"],
    ["all","All scheduled actions"]
  ].forEach(([value,label]) => {
    const option=element("option","",label); option.value=value; filter.append(option);
  });
  filterLabel.append(filter);
  const refresh = element("button","secondary-button","Refresh register");
  const integrityButton = element("button","secondary-button","Run read-only consistency review");
  toolbar.append(filterLabel,refresh,integrityButton);
  const summary = element("div","report-summary");
  const output = element("div","report-output");
  const integrityOutput = element("div","report-output");
  wrap.append(toolbar,summary,output,integrityOutput);
  integrityOutput.append(element("p","muted","Consistency review has not been run. It will inspect local visitor, stakeholder and engagement records without changing them."));

  async function runConsistencyReview() {
    integrityButton.disabled=true;
    integrityOutput.replaceChildren(element("p","muted","Checking dates, follow-up fields, completion details and linked records…"));
    try {
      const [visitors,stakeholders,engagements,allVisitors,allStakeholders,projects,correspondence,documents]=await Promise.all([
        TBRecords.listRecords("visitors"),
        TBRecords.listRecords("stakeholders"),
        TBRecords.listRecords("engagements"),
        TBRecords.listRecords("visitors",{includeArchived:true}),
        TBRecords.listRecords("stakeholders",{includeArchived:true}),
        TBRecords.listRecords("projects",{includeArchived:true}),
        TBRecords.listRecords("correspondence",{includeArchived:true}),
        TBRecords.listRecords("documents",{includeArchived:true})
      ]);
      const findings=[];
      const validDate=value=>typeof value==="string"&&/^\\d{4}-\\d{2}-\\d{2}$/.test(value)&&(()=>{const d=new Date(value+"T00:00:00Z");return Number.isFinite(d.getTime())&&d.toISOString().slice(0,10)===value;})();
      const add=(store,record,message)=>findings.push({store,id:record.id,reference:record.reference||"No reference",message});
      const checkFollowUp=(store,record,trigger,dateField,officerField,statusField,completedDateField,completedByField,noteField)=>{
        const scheduled=record[trigger]==="yes"||(store==="stakeholders"&&Boolean(record[dateField]));
        const completed=record[statusField]==="completed";
        const pending=record[statusField]==="pending";
        const hasCompletion=Boolean(record[completedDateField]||record[completedByField]||record[noteField]);
        if(record[trigger]==="yes"&&!validDate(record[dateField]))add(store,record,"Follow-up marked required but due date is missing or invalid");
        if(scheduled&&!String(record[officerField]||"").trim())add(store,record,"Scheduled follow-up has no responsible officer");
        if(completed&&!scheduled)add(store,record,"Marked completed without a scheduled follow-up");
        if(completed&&!validDate(record[completedDateField]))add(store,record,"Completed action has no valid completion date");
        if(completed&&!String(record[completedByField]||"").trim())add(store,record,"Completed action has no recording officer");
        if(pending&&hasCompletion)add(store,record,"Pending action still contains completion details");
        if(!scheduled&&hasCompletion&&!completed)add(store,record,"Completion details exist without a scheduled action");
        if(completed&&validDate(record[dateField])&&validDate(record[completedDateField])&&record[completedDateField]<record[dateField])add(store,record,"Completion date is earlier than the scheduled due date");
      };
      for(const r of visitors){
        if(!validDate(r.visitDate))add("visitors",r,"Visit date is missing or invalid");
        const timePattern=/^(?:[01]\\d|2[0-3]):[0-5]\\d$/;
        if(r.arrivalTime&&!timePattern.test(r.arrivalTime))add("visitors",r,"Arrival time is not valid 24-hour HH:MM");
        if(r.departureTime&&!timePattern.test(r.departureTime))add("visitors",r,"Departure time is not valid 24-hour HH:MM");
        if(r.arrivalTime&&r.departureTime&&timePattern.test(r.arrivalTime)&&timePattern.test(r.departureTime)&&r.departureTime<=r.arrivalTime)add("visitors",r,"Departure time is not later than arrival time");
        if(r.followUpRequired==="yes"&&validDate(r.visitDate)&&validDate(r.followUpDate)&&r.followUpDate<r.visitDate)add("visitors",r,"Follow-up date is earlier than the visit date");
        checkFollowUp("visitors",r,"followUpRequired","followUpDate","followUpResponsible","followUpStatus","followUpCompletedDate","followUpCompletedBy","followUpCompletionNote");
      }
      for(const r of stakeholders){
        if(r.firstContactDate&&r.lastEngagementDate&&validDate(r.firstContactDate)&&validDate(r.lastEngagementDate)&&r.lastEngagementDate<r.firstContactDate)add("stakeholders",r,"Last engagement date is earlier than first contact");
        if(r.lastEngagementDate&&r.nextFollowUpDate&&validDate(r.lastEngagementDate)&&validDate(r.nextFollowUpDate)&&r.nextFollowUpDate<r.lastEngagementDate)add("stakeholders",r,"Next follow-up date is earlier than last engagement");
        if(r.firstContactDate&&r.nextFollowUpDate&&validDate(r.firstContactDate)&&validDate(r.nextFollowUpDate)&&r.nextFollowUpDate<r.firstContactDate)add("stakeholders",r,"Next follow-up date is earlier than first contact");
        if(r.nextFollowUpDate||r.nextFollowUpStatus||r.nextFollowUpCompletedDate||r.nextFollowUpCompletedBy||r.nextFollowUpCompletionNote){
          checkFollowUp("stakeholders",r,"nextFollowUpDate","nextFollowUpDate","responsibleOfficer","nextFollowUpStatus","nextFollowUpCompletedDate","nextFollowUpCompletedBy","nextFollowUpCompletionNote");
        }
      }
      const targets={stakeholderId:new Set(allStakeholders.map(r=>r.id)),linkedProjectId:new Set(projects.map(r=>r.id)),correspondenceRecordId:new Set(correspondence.map(r=>r.id)),visitorRecordId:new Set(allVisitors.map(r=>r.id)),documentRecordId:new Set(documents.map(r=>r.id))};
      for(const r of engagements){
        if(!validDate(r.engagementDate))add("engagements",r,"Engagement date is missing or invalid");
        if(r.followUpRequired==="yes"&&validDate(r.engagementDate)&&validDate(r.followUpDate)&&r.followUpDate<r.engagementDate)add("engagements",r,"Follow-up date is earlier than engagement date");
        checkFollowUp("engagements",r,"followUpRequired","followUpDate","responsibleOfficer","followUpStatus","followUpCompletedDate","followUpCompletedBy","followUpCompletionNote");
        for(const [field,set] of Object.entries(targets))if(r[field]&&!set.has(r[field]))add("engagements",r,"Linked "+field.replace(/Id$/,"")+" record is missing from its register (it may have been removed or not restored)");
      }
      const counts={visitors:visitors.length,stakeholders:stakeholders.length,engagements:engagements.length};
      integrityOutput.replaceChildren();
      integrityOutput.append(element("h3","subheading","Read-only consistency review"));
      integrityOutput.append(element("p","muted","Checked "+counts.visitors+" visitor, "+counts.stakeholders+" stakeholder and "+counts.engagements+" engagement record(s). Archived linked targets were included when checking references. No records were edited, repaired, archived or deleted."));
      const stats=element("div","report-summary");
      [[ "Findings",findings.length ],["Visitor records",counts.visitors],["Stakeholders",counts.stakeholders],["Engagements",counts.engagements]].forEach(([label,value])=>{const tile=element("div","report-stat");tile.append(element("strong","",String(value)),element("span","",label));stats.append(tile);});
      integrityOutput.append(stats);
      if(!findings.length)integrityOutput.append(element("p","info-strip","No issues were detected by these checks. This does not certify the accuracy or completeness of the records."));
      else{
        integrityOutput.append(element("p","warning-strip",findings.length+" potential consistency issue(s) found. Review each original record before making any correction."));
        for(const item of findings){
          const card=element("article","record-card");
          card.append(element("strong","",item.store+" · "+item.reference));
          card.append(element("p","muted",item.message));
          const open=element("button","secondary-button","Open source record");
          open.type="button";open.addEventListener("click",()=>showModule(item.store,item.id));
          card.append(open);integrityOutput.append(card);
        }
      }
      integrityOutput.append(element("p","muted","Privacy-safe output: this review shows register type, reference and issue only. It does not display visitor or stakeholder names, contact details or narrative notes. It does not automatically correct legacy records."));
    }catch(error){integrityOutput.replaceChildren(element("p","error-text","Consistency review could not be completed: "+error.message));}
    finally{integrityButton.disabled=false;}
  }

  async function render() {
    refresh.disabled=true;
    output.replaceChildren(element("p","muted","Reviewing local follow-up records…"));
    try {
      const [visitors,stakeholders,engagements]=await Promise.all([
        TBRecords.listRecords("visitors"),
        TBRecords.listRecords("stakeholders"),
        TBRecords.listRecords("engagements")
      ]);
      const actions=[];
      visitors.filter(r=>r.followUpRequired==="yes").forEach(r=>actions.push({
        store:"visitors",type:"Visitor follow-up",date:r.followUpDate||"",
        responsible:r.followUpResponsible||"",status:r.followUpStatus==="completed"?"completed":"pending",
        completedDate:r.followUpCompletedDate||"",completedBy:r.followUpCompletedBy||"",
        reference:r.reference||"No reference",id:r.id
      }));
      stakeholders.filter(r=>Boolean(r.nextFollowUpDate)||r.nextFollowUpStatus==="completed").forEach(r=>actions.push({
        store:"stakeholders",type:"Stakeholder review",date:r.nextFollowUpDate||"",
        responsible:r.responsibleOfficer||"",status:r.nextFollowUpStatus==="completed"?"completed":"pending",
        completedDate:r.nextFollowUpCompletedDate||"",completedBy:r.nextFollowUpCompletedBy||"",
        reference:r.reference||"No reference",id:r.id
      }));
      engagements.filter(r=>r.followUpRequired==="yes").forEach(r=>actions.push({
        store:"engagements",type:"Engagement follow-up",date:r.followUpDate||"",
        responsible:r.responsibleOfficer||"",status:r.followUpStatus==="completed"?"completed":"pending",
        completedDate:r.followUpCompletedDate||"",completedBy:r.followUpCompletedBy||"",
        reference:r.reference||"No reference",id:r.id
      }));
      const today=new Date();
      const todayKey=[today.getFullYear(),String(today.getMonth()+1).padStart(2,"0"),String(today.getDate()).padStart(2,"0")].join("-");
      actions.forEach(action=>{
        action.incomplete=action.status!=="completed"&&(!action.date||!action.responsible);
        action.state=action.status==="completed"?"RECORDED COMPLETED":
          action.incomplete?"NEEDS DETAILS":
          action.date<todayKey?"OVERDUE":
          action.date===todayKey?"DUE TODAY":"UPCOMING";
      });
      actions.sort((a,b)=>{
        const rank={"OVERDUE":0,"DUE TODAY":1,"NEEDS DETAILS":2,"UPCOMING":3,"RECORDED COMPLETED":4};
        if(rank[a.state]!==rank[b.state])return rank[a.state]-rank[b.state];
        if(!a.date&&!b.date)return a.reference.localeCompare(b.reference);
        if(!a.date)return -1;
        if(!b.date)return 1;
        return a.date.localeCompare(b.date);
      });
      const outstanding=actions.filter(a=>a.status!=="completed");
      const overdue=actions.filter(a=>a.state==="OVERDUE").length;
      const dueToday=actions.filter(a=>a.state==="DUE TODAY").length;
      const incomplete=actions.filter(a=>a.incomplete).length;
      const completed=actions.filter(a=>a.status==="completed").length;
      summary.replaceChildren();
      [["Outstanding",outstanding.length],["Overdue",overdue],["Due today",dueToday],["Needs details",incomplete],["Recorded completed",completed]].forEach(([label,value])=>{
        const tile=element("div","report-stat"); tile.append(element("strong","",String(value)),element("span","",label)); summary.append(tile);
      });
      const visible=actions.filter(a=>{
        if(filter.value==="all")return true;
        if(filter.value==="completed")return a.status==="completed";
        if(filter.value==="outstanding")return a.status!=="completed";
        if(filter.value==="overdue")return a.state==="OVERDUE";
        if(filter.value==="today")return a.state==="DUE TODAY";
        if(filter.value==="upcoming")return a.state==="UPCOMING";
        if(filter.value==="incomplete")return a.incomplete;
        return false;
      });
      output.replaceChildren();
      output.append(element("p","muted",visible.length+" action(s) shown. Outstanding items are ordered by urgency."));
      if(!visible.length) {
        output.append(element("p","empty-state","No follow-up actions match this review category."));
        return;
      }
      for(const action of visible) {
        const card=element("article","record-card");
        card.append(element("strong","",action.type+" · "+action.reference));
        card.append(element("p","muted","Due: "+(action.date||"Not recorded")+" · Responsible officer: "+(action.responsible||"Not recorded")));
        const stateClass=action.state==="OVERDUE"||action.state==="NEEDS DETAILS"?"warning-strip":"info-strip";
        card.append(element("p",stateClass,action.state));
        if(action.status==="completed") {
          card.append(element("small","record-meta","Completion recorded "+(action.completedDate||"without a date")+(action.completedBy?" by "+action.completedBy:"")+". This is not independent verification."));
        } else if(action.incomplete) {
          const gaps=[];
          if(!action.date)gaps.push("due date");
          if(!action.responsible)gaps.push("responsible officer");
          card.append(element("p","muted","Missing: "+gaps.join(" and ")+". Open the source record to review and complete these fields."));
        }
        const open=element("button","secondary-button","Open source record");
        open.type="button";
        open.addEventListener("click",()=>showModule(action.store,action.id));
        card.append(open);
        output.append(card);
      }
      output.append(element("p","muted","This register does not expose visitor or stakeholder names, contact details, or narrative notes. Update dates, responsibility and completion in the original source record."));
    } catch(error) {
      output.replaceChildren(element("p","error-text","Could not load follow-up actions: "+error.message));
    } finally { refresh.disabled=false; }
  }
  filter.addEventListener("change",render);
  refresh.addEventListener("click",render);
  integrityButton.addEventListener("click",runConsistencyReview);
  await render();
  return wrap;
}

async function showModule(key, focusRecordId = "") {
  const detail = moduleInfo[key];
  if (!detail) return;
  const isDetailPage = key !== "dashboard";
  shell.classList.toggle("is-module-page", isDetailPage);
  if (backToSections) backToSections.hidden = !isDetailPage;
  if (sectionHeading) sectionHeading.hidden = isDetailPage;
  grid.querySelectorAll("button").forEach((item) => {
    const selected = item.dataset.module === key;
    item.classList.toggle("active", selected);
    item.setAttribute("aria-pressed", String(selected));
  });
  title.textContent = detail[0];
  description.textContent = detail[1];
  formHost.replaceChildren();
  listHost.replaceChildren();

  if (key === "backup") {
    formHost.append(buildBackupControls());
    return;
  }

  if (key === "memberLifecycle") {
    formHost.append(await buildMembershipLifecycleControls());
    return;
  }

  if (key === "memberStatusHistory") {
    formHost.append(element("p","info-strip","This is a read-only register. New history entries are created together with the current member status through Membership Lifecycle. Existing entries are retained and cannot be edited or archived."));
    const historySchema = TBValidation.getSchema("memberStatusHistory");
    await renderRecords("memberStatusHistory", historySchema);
    return;
  }

  if (key === "followUps") {
    formHost.append(await buildFollowUpRegister());
    return;
  }

  if (key === "members") {
    formHost.append(await buildMembershipSummaryControls());
  }
  if (key === "members") {
    formHost.append(await buildMembershipReconciliationControls());
  }

  if (key === "reports") {
    formHost.append(await buildReportControls());
    return;
  }

  if (key === "dashboard") {
    try {
      const status = await TBRecords.status();
      formHost.append(element("p", "info-strip", "Storage: " + status.mode + " · Encryption: " + (status.encrypted ? "enabled" : "not enabled") + " · Sync: " + (status.syncEnabled ? "enabled" : "off")));
      formHost.append(element("p", "muted", "The database is local to this browser/device. Clearing browser data or losing the device may permanently remove records. Encrypted backup creation and restore are available for testing, but have not yet passed browser and Android recovery tests. Export a backup to another storage location and verify it before clearing browser data or changing devices."));
    } catch (error) {
      formHost.append(element("p", "error-text", error.message));
    }
    return;
  }

  const storeName = detail[2];
  if (!storeName) {
    formHost.append(element("p", "muted", key === "finance" ? "No finance data-entry form is available in this preview." : "This section is not yet connected to a record register."));
    return;
  }
  const schema = TBValidation.getSchema(storeName);
  if (!schema) {
    formHost.append(element("p", "error-text", "The register schema is not available."));
    return;
  }

  const form = element("form", "record-entry-form");
  form.noValidate = false;
  form.append(element("h3", "subheading", "New " + schema.title.toLowerCase() + " record"));
  form.append(element("p", "info-strip", "Every record saved here remains a local draft. This preview has no formal submission, review, approval, signature or evidence-verification workflow."));
  if (storeName === "officerAppointments") {
    form.append(element("p", "info-strip", "Keep the original appointment record. When the appointment has actually ended, set its status to ended and record the effective end date and reason. A scheduled term end is not the same as the actual end date. Use suspended for a temporary suspension; do not enter end details for an active or suspended appointment."));
  }
  if (storeName === "members") {
    form.append(element("p", "info-strip", "When a member's status changes, record the effective date and reason alongside the current status. Use the separate Membership Status History register to preserve each transition over time."));
  }
  if (storeName === "memberStatusHistory") {
    form.append(element("p", "info-strip", "Create one new entry for each status transition. Select the linked member, record both the previous and new status, the effective date, reason and officer recording it. Keep earlier entries; do not edit an old entry to represent a later change."));
  }
  if (storeName === "memberCorrectionReviews") {
    form.append(element("p", "warning-strip", "This register records a proposed correction and any evidence review or VDC decision reference. It never changes the linked member record. Only record an authorisation when a real VDC decision exists and can be referenced; this local entry is not itself an approval."));
  }
  if (["members","memberStatusHistory","memberCorrectionReviews","officerAppointments","attendance","minutes","handovers","resolutions","visitors","stakeholders","engagements","documents","correspondence"].includes(storeName)) {
    form.append(element("p", "warning-strip", "Privacy warning: this register may contain personal, confidential or sensitive community information. Classification is only a label; anyone with access to this browser profile may still view the record. Use synthetic test data only. Do not enter real names, contact details, private meeting matters or restricted financial information."));
  }
  for (const [fieldName, rule] of Object.entries(schema.fields)) {
    const wrapper = element("div", "form-field");
    const label = element("label", "field-label", rule.label + (rule.required ? " *" : ""));
    label.htmlFor = "field-" + fieldName;
    const control = ["officerAppointments","memberStatusHistory"].includes(storeName) && fieldName === "memberId"
      ? await memberAppointmentLinkControl()
      : storeName === "engagements" && fieldName === "stakeholderId"
        ? await stakeholderLinkControl()
        : storeName === "engagements" && Object.prototype.hasOwnProperty.call(engagementRecordLinkTargets, fieldName)
          ? await engagementRecordLinkControl(fieldName)
          : fieldControl(fieldName, rule);
    wrapper.append(label, control);
    form.append(wrapper);
  }
  const save = element("button", "primary-button", "Save local draft");
  save.type = "submit";
  form.append(save);
  const feedback = element("p", "form-feedback");
  feedback.setAttribute("aria-live", "polite");
  form.append(feedback);
  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    const values = {};
    for (const [fieldName, rule] of Object.entries(schema.fields)) {
      const control = form.elements.namedItem(fieldName);
      const value = control.value.trim();
      if (value === "") continue;
      values[fieldName] = rule.type === "number" || rule.type === "money" ? Number(value) : value;
    }
    const duplicateRules = {
      handovers: { fields: ["handoverDate","venue","outgoingChairperson","incomingChairperson"], label: "handover date, venue and leadership transition" },
      members: { fields: ["fullName"], date: "joinedOn", label: "member name" },
      officerAppointments: { fields: ["memberId", "position"], date: "appointedOn", label: "officer appointment" },
      meetings: { fields: ["meetingTitle", "venue"], date: "meetingDate", label: "meeting title and venue" },
      resolutions: { fields: ["title"], date: "adoptedOn", label: "resolution title" },
      correspondence: { fields: ["direction", "subject", "correspondent"], date: "correspondenceDate", label: "correspondence subject and correspondent" },
      documents: { fields: ["title", "documentCategory"], date: "documentDate", label: "document title and category" },
      projects: { fields: ["name"], date: "startDate", label: "project name" },
      activities: { fields: ["title"], date: "activityDate", label: "activity title" },
      assets: { fields: ["assetName", "assetCategory"], label: "asset name and category" },
      visitors: { fields: ["visitorName"], date: "visitDate", label: "visitor name" },
      stakeholders: { fields: ["name", "stakeholderType"], label: "stakeholder name and type" },
      engagements: { fields: ["subject", "engagementType"], date: "engagementDate", label: "engagement subject and date" }
    };
    const duplicateRule = duplicateRules[storeName];
    if (duplicateRule) {
      const existingRecords = await TBRecords.listRecords(storeName);
      const normalize = value => String(value || "").trim().toLocaleLowerCase();
      const possibleDuplicates = existingRecords.filter(item =>
        duplicateRule.fields.every(field => normalize(item[field]) === normalize(values[field])) &&
        (!duplicateRule.date || !values[duplicateRule.date] || !item[duplicateRule.date] || item[duplicateRule.date] === values[duplicateRule.date])
      );
      if (possibleDuplicates.length) {
        const matches = possibleDuplicates.slice(0, 5).map(item => {
          const titleField = duplicateRule.fields[0];
          const dateText = duplicateRule.date && item[duplicateRule.date] ? " (" + item[duplicateRule.date] + ")" : "";
          return item.reference + " — " + String(item[titleField] || duplicateRule.label) + dateText;
        }).join("\n");
        const proceed = window.confirm(
          "Possible matching " + duplicateRule.label + " record(s) already exist:\n\n" + matches +
          "\n\nThis is a field comparison only, not full duplicate detection. Review the existing records before deciding whether to save another."
        );
        if (!proceed) {
          feedback.textContent = "Not saved. Review the possible matching records first.";
          return;
        }
      }
    }
    save.disabled = true;
    feedback.textContent = "Saving to this device…";
    try {
      const savedRecord = await TBRecords.addRecord(storeName, values);
      feedback.textContent = "Saved successfully as " + savedRecord.reference + ". The form is cleared only because the save succeeded; the saved record is listed below. This is not a secure backup.";
      form.reset();
      await renderRecords(storeName, schema);
    } catch (error) {
      feedback.textContent = error.message;
    } finally {
      save.disabled = false;
    }
  });
  formHost.append(form);
  await renderRecords(storeName, schema, focusRecordId);
}

backToSections.addEventListener("click", () => {
  if (findUnsavedForms().length) {
    const proceed = window.confirm("You have unsaved information in this section. Return to all sections and discard it? Choose Cancel to stay here.");
    if (!proceed) return;
    findUnsavedForms().forEach(form => { form.dataset.dirty = "false"; });
  }
  showModule("dashboard").then(() => {
    setOperationStatus("completed", "Returned to all sections", "Choose another section from the workspace.");
    window.scrollTo({ top: 0, behavior: "smooth" });
  }).catch(error => setOperationStatus("failed", "Could not return to sections", error.message));
});

grid.addEventListener("click", (event) => {
  const button = event.target.closest("button[data-module]");
  if (button) {
    const label = button.textContent.trim().replace(/\s+/g, " ");
    setOperationStatus("in-progress", "Opening " + label, "Loading this section and its local records.");
    showModule(button.dataset.module).then(() => {
      if (button.dataset.module !== "dashboard") window.scrollTo({ top: 0, behavior: "smooth" });
      const sectionError = formHost.querySelector(".error-text") || listHost.querySelector(".error-text");
      if (sectionError) setOperationStatus("failed", label + " could not load fully", sectionError.textContent);
      else setOperationStatus("completed", label + " opened", "The section is ready. Review the information and available actions below.");
    }).catch(error => {
      setOperationStatus("failed", "Could not open " + label, error.message);
    });
  }
});
showModule("dashboard").then(() => {
  const sectionError = formHost.querySelector(".error-text") || listHost.querySelector(".error-text");
  if (sectionError) setOperationStatus("failed", "App loaded with an error", sectionError.textContent);
  else setOperationStatus("completed", "App ready", "The Torro Bah VDC workspace has loaded. Actions will show their progress and result here.");
}).catch(error => {
  setOperationStatus("failed", "App could not load", error.message);
});

if ("serviceWorker" in navigator && location.protocol.startsWith("http")) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("./sw.js").catch(() => {
      // Offline caching is optional during this development preview.
    });
  });
}

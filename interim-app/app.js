const moduleInfo = {
  dashboard: ["Overview", "The local record foundation is available for preview. Do not enter real or sensitive VDC information until the security and recovery release gates are passed."],
  members: ["Members & Officers", "Preview register for member details. Real personal information must not be entered until authentication, access controls and encryption are complete.", "members"],
  meetings: ["Meetings", "Create and review meeting records. Agendas, attendance and minutes will be linked in later stages.", "meetings"],
  decisions: ["Decisions & Actions", "Record formal resolutions. Action tracking and links to originating meetings will be expanded in a later stage.", "resolutions"],
  correspondence: ["Correspondence", "Register incoming and outgoing correspondence, including follow-up and confidentiality classification.", "correspondence"],
  documents: ["Documents", "Register document metadata. File upload, version management and confidentiality-based access are not yet enabled.", "documents"],
  projects: ["Projects & Activities", "Create project records. Milestones, activity logs and progress reporting will be expanded in later stages.", "projects"],
  finance: ["Finance", "Finance entry is deliberately disabled in this preview. Treasurer preparation, Secretary General verification, Chairperson approval/rejection and independent Auditor review must be implemented and tested as enforceable controls before any financial records are entered."],
  assets: ["Assets & Property", "Register community assets and property. Movement and maintenance sub-registers will be added in a later stage.", "assets"],
  visitors: ["Visitors & Stakeholders", "Preview register for visits. Contact information is personal data and must not be entered until access controls and encryption are complete.", "visitors"],
  reports: ["Reports", "Printable summaries will be built after the registers and reporting rules are complete."],
  backup: ["Backup & Settings", "Encrypted export, restore, recovery checks and device-protection guidance are not yet available. Do not use this preview as the only copy of any record."]
};

const grid = document.querySelector("#module-grid");
const title = document.querySelector("#detail-title");
const description = document.querySelector("#detail-description");
const formHost = document.querySelector("#record-form");
const listHost = document.querySelector("#record-list");

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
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

async function renderRecords(storeName, schema) {
  listHost.replaceChildren();
  const heading = element("h3", "subheading", "Saved preview records");
  listHost.append(heading);
  try {
    const records = await TBRecords.listRecords(storeName, { limit: 20 });
    listHost.append(element("p", "muted", records.length + " record(s) on this device. This list is local to this browser."));
    if (!records.length) {
      listHost.append(element("p", "empty-state", "No records saved in this register yet."));
      return;
    }
    for (const record of records) {
      const card = element("article", "record-card");
      const firstField = Object.entries(schema.fields).find(([key]) => record[key] !== undefined && record[key] !== "");
      card.append(element("strong", "", firstField ? String(record[firstField[0]]) : "Saved record"));
      const secondField = Object.entries(schema.fields).find(([key]) => key !== (firstField && firstField[0]) && record[key] !== undefined && record[key] !== "");
      if (secondField) card.append(element("p", "muted", secondField[1].label + ": " + String(record[secondField[0]])));
      card.append(element("small", "record-meta", "Saved locally · " + new Date(record.createdAt).toLocaleString()));
      listHost.append(card);
    }
  } catch (error) {
    listHost.append(element("p", "error-text", error.message));
  }
}

async function showModule(key) {
  const detail = moduleInfo[key];
  if (!detail) return;
  grid.querySelectorAll("button").forEach((item) => {
    const selected = item.dataset.module === key;
    item.classList.toggle("active", selected);
    item.setAttribute("aria-pressed", String(selected));
  });
  title.textContent = detail[0];
  description.textContent = detail[1];
  formHost.replaceChildren();
  listHost.replaceChildren();

  if (key === "dashboard") {
    try {
      const status = await TBRecords.status();
      formHost.append(element("p", "info-strip", "Storage: " + status.mode + " · Encryption: " + (status.encrypted ? "enabled" : "not enabled") + " · Sync: " + (status.syncEnabled ? "enabled" : "off")));
      formHost.append(element("p", "muted", "The database is local to this browser/device. Clearing browser data or losing the device may permanently remove records until encrypted backup and restore are implemented."));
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
  for (const [fieldName, rule] of Object.entries(schema.fields)) {
    const wrapper = element("div", "form-field");
    const label = element("label", "field-label", rule.label + (rule.required ? " *" : ""));
    label.htmlFor = "field-" + fieldName;
    wrapper.append(label, fieldControl(fieldName, rule));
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
    save.disabled = true;
    feedback.textContent = "Saving to this device…";
    try {
      await TBRecords.addRecord(storeName, values);
      feedback.textContent = "Saved on this device. This is not a secure backup.";
      form.reset();
      await renderRecords(storeName, schema);
    } catch (error) {
      feedback.textContent = error.message;
    } finally {
      save.disabled = false;
    }
  });
  formHost.append(form);
  await renderRecords(storeName, schema);
}

grid.addEventListener("click", (event) => {
  const button = event.target.closest("button[data-module]");
  if (button) showModule(button.dataset.module);
});
showModule("dashboard");

if ("serviceWorker" in navigator && location.protocol.startsWith("http")) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("./sw.js").catch(() => {
      // Offline caching is optional during this development preview.
    });
  });
}

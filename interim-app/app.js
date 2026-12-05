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
  backup: ["Backup & Settings", "Experimental encrypted export and restore are available for testing only. They do not encrypt live browser storage, and the backup workflow has not yet passed full browser and device testing. Do not use this preview as the only copy of any record."]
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

function buildBackupControls() {
  let pendingSerialized = null;
  let previewGeneration = 0;
  const wrap = element("div", "backup-workspace");
  const exportSection = element("section", "backup-section");
  exportSection.append(element("h3", "subheading", "Create encrypted backup"));
  exportSection.append(element("p", "muted", "The backup file is encrypted with a passphrase you choose. The app does not store or recover that passphrase. After export, confirm the file is actually present in Downloads, then keep another copy in a separate safe location and store the passphrase separately. Do not clear browser data or reset the device until you have verified the backup file."));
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
      const blob = new Blob([serialized], { type: "application/json" });
      const url = URL.createObjectURL(blob);
      const link = element("a");
      link.href = url; link.download = "torro-bah-vdc-encrypted-backup-" + new Date().toISOString().slice(0,10) + ".tbvdcbackup";
      document.body.append(link); link.click(); link.remove();
      setTimeout(() => URL.revokeObjectURL(url), 1500);
      exportFeedback.textContent = "Backup file prepared. Check your Downloads folder and confirm the file is present before relying on it. Keep the passphrase separately; the app cannot recover it.";
      exportPass.value = ""; confirmPass.value = "";
    } catch (error) { exportFeedback.textContent = error.message; }
    finally { exportButton.disabled = false; }
  });
  const restoreSection = element("section", "backup-section");
  restoreSection.append(element("h3", "subheading", "Preview and restore a backup"));
  restoreSection.append(element("p", "muted", "Select a backup file and enter its passphrase. Preview decrypts and checks the file without changing local records. Restore is allowed only when every local register on this device is empty."));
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
      restoreFeedback.textContent = "Backup verified. " + summary.totalRecords + " total record(s). " + (nonempty || "No records in the backup.") + ". Export date: " + (summary.exportedAt || "unknown") + ". Preview only; nothing has been restored.";
      restoreButton.disabled = false;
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
    } catch (error) { restoreFeedback.textContent = error.message; restoreButton.disabled = false; }
  });
  wrap.append(exportSection, restoreSection);
  return wrap;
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

  if (key === "backup") {
    formHost.append(buildBackupControls());
    return;
  }

  if (key === "dashboard") {
    try {
      const status = await TBRecords.status();
      formHost.append(element("p", "info-strip", "Storage: " + status.mode + " · Encryption: " + (status.encrypted ? "enabled" : "not enabled") + " · Sync: " + (status.syncEnabled ? "enabled" : "off")));
      formHost.append(element("p", "muted", "The database is local to this browser/device. Clearing browser data or losing the device may permanently remove records. Experimental encrypted backups are available for testing but are not yet a verified recovery solution."));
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

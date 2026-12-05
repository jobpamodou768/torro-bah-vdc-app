const moduleInfo = {
  dashboard: ["Overview", "The application foundation is being prepared. No real VDC records are being collected or stored at this stage."],
  members: ["Members & Officers", "Planned register for members, officer appointments, role history and committee assignments. Access to personal details will be restricted."],
  meetings: ["Meetings", "Planned meeting records include schedules, agendas, attendance, apologies, minutes and supporting documents."],
  decisions: ["Decisions & Actions", "Planned register for numbered resolutions, originating meetings, responsible persons, deadlines, progress and closure evidence."],
  correspondence: ["Correspondence", "Planned incoming and outgoing correspondence register with references, responsible officers and follow-up dates."],
  documents: ["Documents", "Planned document filing with categories, version history, linked records and confidentiality-based access."],
  projects: ["Projects & Activities", "Planned project and activity records with milestones, assigned officers, progress updates and completion evidence."],
  finance: ["Finance", "Finance will preserve separation of duties: Treasurer prepares, Secretary General verifies, Chairperson approves or rejects, and Auditor independently audits. This module is not enabled yet."],
  assets: ["Assets & Property", "Planned asset register with identifiers, location, condition, custodian, maintenance and movement history."],
  visitors: ["Visitors & Stakeholders", "Planned visitor and stakeholder records with restricted contact information and engagement follow-up."],
  reports: ["Reports", "Planned printable summaries for governance, meetings, actions, projects, assets and finance."],
  backup: ["Backup & Settings", "Encrypted export, restore, recovery checks and device-protection guidance must be completed before real records are accepted."]
};

const grid = document.querySelector("#module-grid");
const title = document.querySelector("#detail-title");
const description = document.querySelector("#detail-description");

grid.addEventListener("click", (event) => {
  const button = event.target.closest("button[data-module]");
  if (!button) return;
  const key = button.dataset.module;
  const detail = moduleInfo[key];
  if (!detail) return;

  grid.querySelectorAll("button").forEach((item) => {
    const selected = item === button;
    item.classList.toggle("active", selected);
    item.setAttribute("aria-pressed", String(selected));
  });
  title.textContent = detail[0];
  description.textContent = detail[1];
});

if ("serviceWorker" in navigator && location.protocol.startsWith("http")) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("./sw.js").catch(() => {
      // Offline caching is optional during this development preview.
    });
  });
}
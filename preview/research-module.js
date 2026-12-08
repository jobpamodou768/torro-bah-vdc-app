(function () {
  "use strict";

  const visibleRoles = new Set([
    "secretary_general","chairperson","system_admin",
    "research_coordinator","research_enumerator","research_auditor"
  ]);
  const visiblePermissions = new Set([
    "manage_research","collect_research","review_research",
    "view_research_reports","audit_research"
  ]);

  let availablePages = new Set(["overview"]);
  let activeResearchClient = null;
  let activeResearchVdcId = null;

  function setPage(page) {
    if (!availablePages.has(page)) page = "overview";
    document.querySelectorAll("[data-research-page]").forEach(button => {
      const allowed = availablePages.has(button.dataset.researchPage);
      button.hidden = !allowed;
      const active = allowed && button.dataset.researchPage === page;
      button.classList.toggle("active", active);
      button.setAttribute("aria-selected", String(active));
    });
    document.querySelectorAll("[data-research-panel]").forEach(panel => {
      const allowed = availablePages.has(panel.dataset.researchPanel);
      panel.hidden = !allowed || panel.dataset.researchPanel !== page;
    });
  }

  function status(message, state = "info") {
    const node = document.getElementById("researchModuleStatus");
    if (!node) return;
    node.textContent = message;
    node.dataset.state = state;
  }

  function studiesMessage(message, state = "info") {
    const node = document.getElementById("researchStudiesMessage");
    if (!node) return;
    node.textContent = message;
    node.dataset.state = state;
  }

  function renderStudies(studies) {
    const list = document.getElementById("researchStudiesList");
    if (!list) return;
    list.replaceChildren();
    if (!Array.isArray(studies) || studies.length === 0) {
      const empty = document.createElement("p");
      empty.className = "hint";
      empty.textContent = "No research projects have been created yet.";
      list.append(empty);
      return;
    }

    for (const study of studies) {
      const card = document.createElement("article");
      card.className = "research-study-card";
      const heading = document.createElement("h4");
      heading.textContent = study.title || "Untitled research project";
      const code = document.createElement("p");
      code.className = "research-study-meta";
      code.textContent = (study.study_code || "No code") + " · " + (study.status || "unknown");
      const purpose = document.createElement("p");
      purpose.textContent = study.purpose || "No purpose recorded.";
      const dates = document.createElement("small");
      dates.textContent = [
        study.start_date ? "Start: " + study.start_date : "",
        study.end_date ? "End: " + study.end_date : ""
      ].filter(Boolean).join(" · ") || "No dates specified";
      card.append(heading, code, purpose, dates);
      list.append(card);
    }
  }

  async function loadStudies() {
    const workspace = document.getElementById("researchStudyWorkspace");
    const locked = document.getElementById("researchStudiesLockedNote");
    if (!activeResearchClient || !activeResearchVdcId) return false;

    studiesMessage("Checking project-management permission and loading projects...");
    const { data, error } = await activeResearchClient.rpc("research_list_studies", {
      p_vdc_id: activeResearchVdcId
    });
    if (error) {
      if (workspace) workspace.hidden = true;
      if (locked) locked.hidden = false;
      studiesMessage(
        "Project management is not available. The Research database may not be installed, or this account may not have the required permission.",
        "warning"
      );
      status("Research project services could not be verified. Project creation remains disabled.", "warning");
      return false;
    }

    if (workspace) workspace.hidden = false;
    if (locked) locked.hidden = true;
    renderStudies(data);
    studiesMessage("Project-management service verified. You may create a research project.", "success");
    status("Research project management is connected. Fieldwork and respondent-data collection remain disabled.", "success");
    return true;
  }

  function bindStudyCreationForm() {
    const form = document.getElementById("researchStudyForm");
    if (!form || form.dataset.bound === "true") return;
    form.dataset.bound = "true";

    form.addEventListener("submit", async event => {
      event.preventDefault();
      if (!activeResearchClient || !activeResearchVdcId) {
        studiesMessage("Research project service is not available.", "warning");
        return;
      }

      const code = String(form.elements.namedItem("study_code")?.value || "").trim().toUpperCase();
      const title = String(form.elements.namedItem("title")?.value || "").trim();
      const purpose = String(form.elements.namedItem("purpose")?.value || "").trim();
      const methodology = String(form.elements.namedItem("methodology")?.value || "").trim();
      const startDate = String(form.elements.namedItem("start_date")?.value || "").trim() || null;
      const endDate = String(form.elements.namedItem("end_date")?.value || "").trim() || null;
      const button = document.getElementById("researchCreateStudyButton");

      if (!/^[A-Z0-9][A-Z0-9_-]{2,39}$/.test(code)) {
        studiesMessage("Enter a project code of 3–40 characters using uppercase letters, numbers, hyphens or underscores.", "warning");
        return;
      }
      if (title.length < 3 || title.length > 160) {
        studiesMessage("The project title must contain 3–160 characters.", "warning");
        return;
      }
      if (purpose.length < 10 || purpose.length > 4000) {
        studiesMessage("The project purpose must contain 10–4,000 characters.", "warning");
        return;
      }
      if (methodology.length > 4000) {
        studiesMessage("The methodology must not exceed 4,000 characters.", "warning");
        return;
      }
      if (startDate && endDate && endDate < startDate) {
        studiesMessage("The planned end date cannot be earlier than the start date.", "warning");
        return;
      }

      if (button) button.disabled = true;
      studiesMessage("Creating research project...");
      try {
        const { data, error } = await activeResearchClient.rpc("research_create_study", {
          p_vdc_id: activeResearchVdcId,
          p_study_code: code,
          p_title: title,
          p_purpose: purpose,
          p_methodology: methodology || null,
          p_start_date: startDate,
          p_end_date: endDate
        });
        if (error) {
          studiesMessage(
            error.code === "23505"
              ? "That project code is already in use. Choose a different code."
              : "The project could not be created. Check your permission and the information entered, then try again.",
            "error"
          );
          return;
        }
        if (!data) {
          studiesMessage("The service did not return a project reference. Please refresh the project list before retrying.", "error");
          return;
        }
        form.reset();
        studiesMessage("Research project created successfully. Reference: " + String(data), "success");
        await loadStudies();
        studiesMessage("Research project created successfully.", "success");
      } catch {
        studiesMessage("A connection error prevented project creation. No success has been recorded; check the project list before retrying.", "error");
      } finally {
        if (button) button.disabled = false;
      }
    });
  }

  async function initializeResearchModule(context = {}) {
    const tab = document.getElementById("researchTab");
    const panel = document.getElementById("research");
    const group = tab?.closest(".nav-group");
    const client = context.supabaseClient;
    const user = context.user;
    const vdcId = context.vdcId;
    const roleCodes = Array.isArray(context.roleCodes) ? context.roleCodes : [];
    if (!tab || !panel || !client || !user?.id || !vdcId) {
      if (tab) tab.hidden = true;
      if (group) group.hidden = true;
      return;
    }

    let granted = new Set();
    try {
      const { data, error } = await client.rpc("get_my_vdc_permissions", {
        target_vdc_id: vdcId
      });
      if (!error && Array.isArray(data)) {
        granted = new Set(data.map(row => row.permission_code).filter(Boolean));
      }
    } catch {
      // The backend study RPC remains the authoritative permission check.
    }

    const roles = new Set(roleCodes);
    const seniorOfficer = ["secretary_general","chairperson","system_admin"].some(role => roles.has(role));
    const manager = seniorOfficer || roles.has("research_coordinator") || granted.has("manage_research");
    const collector = manager || roles.has("research_enumerator") || granted.has("collect_research");
    const reviewer = manager || seniorOfficer || roles.has("research_auditor")
      || granted.has("review_research") || granted.has("view_research_reports") || granted.has("audit_research");
    const auditor = manager || seniorOfficer || roles.has("research_auditor") || granted.has("audit_research");
    availablePages = new Set(["overview"]);
    if (manager) availablePages.add("studies");
    if (collector) {
      availablePages.add("fieldwork");
      availablePages.add("offline");
    }
    if (manager) availablePages.add("devices");
    if (reviewer) availablePages.add("reports");
    if (auditor) availablePages.add("privacy");
    const canView = availablePages.size > 1 || Array.from(roles).some(role => visibleRoles.has(role))
      || Array.from(granted).some(permission => visiblePermissions.has(permission));
    tab.hidden = !canView;
    if (group) group.hidden = !canView;
    if (!canView) return;

    if (panel.dataset.researchInitialized !== "true") {
      panel.querySelectorAll("[data-research-page]").forEach(button => {
        button.addEventListener("click", () => setPage(button.dataset.researchPage));
      });
      panel.dataset.researchInitialized = "true";
    }
    setPage("overview");

    activeResearchClient = client;
    activeResearchVdcId = vdcId;
    bindStudyCreationForm();
    const studyWorkspace = document.getElementById("researchStudyWorkspace");
    const studyLockedNote = document.getElementById("researchStudiesLockedNote");
    if (studyWorkspace) studyWorkspace.hidden = true;
    if (studyLockedNote) studyLockedNote.hidden = false;

    status(
      "Research services are being checked. Do not enter respondent information until fieldwork approval is enabled.",
      "warning"
    );

    if (manager) await loadStudies();
    else status("Research workspace is available. Project creation requires the manage_research permission.", "warning");
  }

  window.initializeResearchModule = initializeResearchModule;
})();

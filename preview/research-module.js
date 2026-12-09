(function () {
  "use strict";

  const visibleRoles = new Set([
    "secretary_general","chairperson","system_admin",
    "research_coordinator","research_enumerator","research_auditor"
  ]);
  const visiblePermissions = new Set([
    "create_research_projects","approve_research_projects","audit_research_history",
    "manage_research","collect_research","review_research",
    "view_research_reports","audit_research","manage_research_devices"
  ]);

  let availablePages = new Set(["overview"]);
  let activeResearchClient = null;
  let activeResearchVdcId = null;
  let activeResearchUserId = null;
  let activeResearchPermissions = new Set();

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
      panel.hidden = !availablePages.has(panel.dataset.researchPanel)
        || panel.dataset.researchPanel !== page;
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

  async function approveStudy(studyId, button) {
    if (!activeResearchClient || !activeResearchVdcId
      || !activeResearchPermissions.has("approve_research_projects")) return;
    if (!window.confirm("Approve this research project? Approval records your decision and cannot be silently reversed.")) return;
    button.disabled = true;
    studiesMessage("Submitting approval...");
    try {
      const { error } = await activeResearchClient.rpc("research_approve_study", {
        p_vdc_id: activeResearchVdcId,
        p_study_id: studyId
      });
      if (error) {
        studiesMessage(
          error.message?.includes("SELF_APPROVAL")
            ? "The project creator cannot approve their own project."
            : "Approval was not recorded. Check your authority and the project status.",
          "error"
        );
        return;
      }
      await loadStudies();
      studiesMessage("Project approval recorded successfully.", "success");
    } catch {
      studiesMessage("A connection error prevented approval. Refresh the project list before retrying.", "error");
    } finally {
      button.disabled = false;
    }
  }

  async function rejectStudy(studyId, button) {
    if (!activeResearchClient || !activeResearchVdcId
      || !activeResearchPermissions.has("approve_research_projects")) return;
    const reason = window.prompt("Enter the written reason for rejecting this research project (at least 5 characters):");
    if (reason === null) return;
    if (reason.trim().length < 5 || reason.trim().length > 2000) {
      studiesMessage("A written rejection reason of 5–2,000 characters is required.", "warning");
      return;
    }
    if (!window.confirm("Submit this rejection? The reason will be retained in the immutable project history.")) return;
    button.disabled = true;
    studiesMessage("Submitting project rejection...");
    try {
      const { error } = await activeResearchClient.rpc("research_reject_study", {
        p_vdc_id: activeResearchVdcId,
        p_study_id: studyId,
        p_reason: reason.trim()
      });
      if (error) {
        studiesMessage(
          error.message?.includes("SELF_DECISION")
            ? "The project creator cannot decide their own submission."
            : "Rejection was not recorded. Check your authority, reason and project status.",
          "error"
        );
        return;
      }
      await loadStudies();
      studiesMessage("Project rejection and written reason recorded successfully.", "success");
    } catch {
      studiesMessage("A connection error prevented rejection. Refresh the project list before retrying.", "error");
    } finally {
      button.disabled = false;
    }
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

      if (study.status === "pending_approval"
        && activeResearchPermissions.has("approve_research_projects")
        && study.created_by !== activeResearchUserId) {
        const approve = document.createElement("button");
        approve.type = "button";
        approve.className = "primary";
        approve.textContent = "Review and approve";
        approve.addEventListener("click", () => approveStudy(study.id, approve));
        card.append(approve);
        const reject = document.createElement("button");
        reject.type = "button";
        reject.className = "danger";
        reject.textContent = "Reject with written reason";
        reject.addEventListener("click", () => rejectStudy(study.id, reject));
        card.append(reject);
      }
      list.append(card);
    }
  }

  async function loadStudies() {
    const workspace = document.getElementById("researchStudyWorkspace");
    const locked = document.getElementById("researchStudiesLockedNote");
    if (!activeResearchClient || !activeResearchVdcId) return false;

    studiesMessage("Checking project access and loading projects...");
    const { data, error } = await activeResearchClient.rpc("research_list_studies", {
      p_vdc_id: activeResearchVdcId
    });
    if (error) {
      if (workspace) workspace.hidden = true;
      if (locked) locked.hidden = false;
      studiesMessage("Research project services are unavailable or this account lacks project access.", "warning");
      status("Research project services could not be verified. No project action is enabled.", "warning");
      return false;
    }

    if (workspace) workspace.hidden = false;
    if (locked) locked.hidden = true;
    const form = document.getElementById("researchStudyForm");
    if (form) form.hidden = !activeResearchPermissions.has("create_research_projects");
    renderStudies(data);
    const canCreate = activeResearchPermissions.has("create_research_projects");
    const canApprove = activeResearchPermissions.has("approve_research_projects");
    const canAudit = activeResearchPermissions.has("audit_research_history");
    studiesMessage(
      canCreate ? "Project service verified. New projects will require independent Chairperson approval."
        : canApprove ? "Project register loaded. Review pending submissions and approve only projects created by another officer."
        : canAudit ? "Read-only research project register access is active."
        : "Project register loaded.",
      "success"
    );
    status("Research project registry is connected. Respondent data collection remains disabled.", "success");
    return true;
  }

  function bindStudyCreationForm() {
    const form = document.getElementById("researchStudyForm");
    if (!form || form.dataset.bound === "true") return;
    form.dataset.bound = "true";

    form.addEventListener("submit", async event => {
      event.preventDefault();
      if (!activeResearchClient || !activeResearchVdcId
        || !activeResearchPermissions.has("create_research_projects")) {
        studiesMessage("This account is not authorised to submit research projects.", "warning");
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
      studiesMessage("Submitting research project for independent approval...");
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
            error.code === "23505" ? "That project code is already in use. Choose a different code."
              : "The project could not be submitted. Check your permission and the information entered.",
            "error"
          );
          return;
        }
        if (!data) {
          studiesMessage("The service returned no project reference. Refresh the project list before retrying.", "error");
          return;
        }
        form.reset();
        await loadStudies();
        studiesMessage("Research project submitted and awaiting independent Chairperson approval.", "success");
      } catch {
        studiesMessage("A connection error prevented submission. Check the project list before retrying.", "error");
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

    const roles = new Set(roleCodes);
    // Show the Research entry immediately to recognised governance roles.
    // Do not make menu visibility wait for a permissions RPC that may be slow.
    const roleCanView = roleCodes.some(role => visibleRoles.has(role));
    if (roleCanView) {
      tab.hidden = false;
      if (group) group.hidden = false;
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
      // All sensitive project operations are checked again by backend RPCs.
    }

    activeResearchClient = client;
    activeResearchVdcId = vdcId;
    activeResearchUserId = user.id;
    activeResearchPermissions = granted;

    const canCreate = granted.has("create_research_projects");
    const canApprove = granted.has("approve_research_projects");
    const canAudit = granted.has("audit_research_history");
    const canCollect = roles.has("research_enumerator") || granted.has("collect_research");
    const canManageDevices = roles.has("research_coordinator") || granted.has("manage_research_devices");
    const canReviewReports = roles.has("research_auditor") || granted.has("review_research")
      || granted.has("view_research_reports") || granted.has("audit_research")
      || canApprove || canAudit;
    const canViewAudit = roles.has("research_auditor") || granted.has("audit_research") || canAudit;
    availablePages = new Set(["overview"]);
    if (canCreate || canApprove || canAudit) availablePages.add("studies");
    if (canCollect) {
      availablePages.add("fieldwork");
      availablePages.add("offline");
    }
    if (canCreate || canManageDevices) availablePages.add("devices");
    if (canReviewReports) availablePages.add("reports");
    if (canViewAudit) availablePages.add("privacy");
    const canView = availablePages.size > 1
      || roleCodes.some(role => visibleRoles.has(role))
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
    bindStudyCreationForm();
    const studyWorkspace = document.getElementById("researchStudyWorkspace");
    const studyLockedNote = document.getElementById("researchStudiesLockedNote");
    if (studyWorkspace) studyWorkspace.hidden = true;
    if (studyLockedNote) studyLockedNote.hidden = false;

    status("Checking Research access. Respondent data collection remains disabled until its own safeguards and approvals are completed.", "warning");
    if (canCreate || canApprove || canAudit) await loadStudies();
    else status("No research project permission is assigned to this account.", "warning");
  }


  // Resilient main-navigation fallback: the Research tab can become visible
  // after sign-in, so handle its click at document level as well as through
  // the shared navigation listener. This only changes the visible panel.
  document.addEventListener("click", event => {
    const target = event.target;
    if (!(target instanceof Element)) return;
    const button = target.closest("#researchTab");
    if (!button || button.hidden) return;
    event.preventDefault();
    document.querySelectorAll(".tab").forEach(item => {
      item.classList.toggle("active", item.dataset.tab === "research");
    });
    document.querySelectorAll(".panel").forEach(item => {
      item.classList.toggle("active", item.id === "research");
    });
    const panel = document.getElementById("research");
    if (panel) requestAnimationFrame(() => panel.scrollIntoView({ behavior: "smooth", block: "start" }));
  }, true);

  window.initializeResearchModule = initializeResearchModule;
})();

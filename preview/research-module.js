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
      // Role-code fallback is intentionally limited to recognised VDC officers.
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

    status(
      "Security foundation verified in isolated testing. This Preview does not yet have the Research database and approved collection interface. Do not enter respondent information.",
      "warning"
    );

    try {
      const { data, error } = await client
        .from("research_studies")
        .select("id")
        .eq("vdc_id", vdcId)
        .limit(1);
      if (error) {
        status(
          "Research services are not installed or not accessible in this Preview. All fieldwork and data-entry controls remain disabled.",
          "warning"
        );
        return;
      }
      status(
        "Research database is reachable, but the collection interface, governance workflow and release approval are not complete. Data entry remains disabled.",
        "warning"
      );
    } catch {
      status(
        "Research services could not be verified. No collection controls are enabled.",
        "warning"
      );
    }
  }

  window.initializeResearchModule = initializeResearchModule;
})();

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

  function setPage(page) {
    document.querySelectorAll("[data-research-page]").forEach(button => {
      const active = button.dataset.researchPage === page;
      button.classList.toggle("active", active);
      button.setAttribute("aria-selected", String(active));
    });
    document.querySelectorAll("[data-research-panel]").forEach(panel => {
      panel.hidden = panel.dataset.researchPanel !== page;
    });
  }

  function status(message, state = "info") {
    const node = document.getElementById("researchModuleStatus");
    if (!node) return;
    node.textContent = message;
    node.dataset.state = state;
  }

  async function initializeResearchModule() {
    const tab = document.getElementById("researchTab");
    const panel = document.getElementById("research");
    const group = tab?.closest(".nav-group");
    if (!tab || !panel || !window.supabaseClient || !currentUser?.id || !currentVdcId) {
      if (tab) tab.hidden = true;
      if (group) group.hidden = true;
      return;
    }

    let granted = new Set();
    try {
      const { data, error } = await supabaseClient.rpc("get_my_vdc_permissions", {
        target_vdc_id: currentVdcId
      });
      if (!error && Array.isArray(data)) {
        granted = new Set(data.map(row => row.permission_code).filter(Boolean));
      }
    } catch {
      // Role-code fallback is intentionally limited to recognised VDC officers.
    }

    const roles = new Set(Array.from(currentRoleCodes || []));
    const canView = Array.from(roles).some(role => visibleRoles.has(role))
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
      const { data, error } = await supabaseClient
        .from("research_studies")
        .select("id")
        .eq("vdc_id", currentVdcId)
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
      const count = document.getElementById("researchStudyAvailability");
      if (count) count.textContent = "Available";
    } catch {
      status(
        "Research services could not be verified. No collection controls are enabled.",
        "warning"
      );
    }
  }

  window.initializeResearchModule = initializeResearchModule;
})();

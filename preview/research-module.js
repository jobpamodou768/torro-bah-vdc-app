(function () {
  "use strict";

  const visibleRoles = new Set([
    "secretary_general","chairperson","system_admin",
    "research_coordinator","research_enumerator","research_auditor"
  ]);
  const visiblePermissions = new Set([
    "create_research_projects","approve_research_projects","audit_research_history",
    "manage_research","collect_research","review_research",
    "view_research_reports","audit_research","manage_research_devices",
    "manage_research_enumerator_assignments","request_research_fieldwork","authorize_research_fieldwork"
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
    const canRequestFieldwork = granted.has("request_research_fieldwork");
    const canAuthorizeFieldwork = granted.has("authorize_research_fieldwork");
    const canManageEnumeratorAssignments = granted.has("manage_research_enumerator_assignments");
    const canManageDevices = roles.has("research_coordinator") || granted.has("manage_research_devices");
    const canReviewReports = roles.has("research_auditor") || granted.has("review_research")
      || granted.has("view_research_reports") || granted.has("audit_research")
      || canApprove || canAudit;
    const canViewAudit = roles.has("research_auditor") || granted.has("audit_research") || canAudit;
    const canViewQuality = canReviewReports || canCreate || canApprove || canAudit;
    const canUseAiWorkspace = canCreate || granted.has("manage_research");
    availablePages = new Set(["overview"]);
    if (canCreate || canApprove || canAudit) availablePages.add("studies");
    // Keep the dynamically added Governance tab in the base page allow-list.
    if (canCreate || canApprove || canAudit || granted.has("manage_research_governance")) availablePages.add("governance");
    if (canCollect || canRequestFieldwork || canAuthorizeFieldwork || canManageEnumeratorAssignments || canAudit) availablePages.add("fieldwork");
    if (canCollect) availablePages.add("offline");
    if (canCreate || canManageDevices || granted.has("collect_research")) availablePages.add("devices");
    if (canReviewReports) availablePages.add("reports");
    if (canViewQuality) availablePages.add("quality");
    if (canUseAiWorkspace) availablePages.add("ai_workspace");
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


// Governance Decision Register extension.
// Adds the protected decision register without enabling respondent fieldwork.
(function () {
  "use strict";
  const originalInitialize = window.initializeResearchModule;
  if (typeof originalInitialize !== "function" || window.__researchGovernanceExtensionLoaded) return;
  window.__researchGovernanceExtensionLoaded = true;

  function node(tag, text, className) {
    const el = document.createElement(tag);
    if (text !== undefined) el.textContent = text;
    if (className) el.className = className;
    return el;
  }

  async function initialiseGovernance(context) {
    const panel = document.getElementById("research");
    const nav = panel?.querySelector(".research-subnav");
    if (!panel || !nav || !context?.supabaseClient || !context?.vdcId || !context?.user?.id) return;
    const client = context.supabaseClient;
    const vdcId = context.vdcId;
    const userId = context.user.id;
    let permissions = [];
    try {
      const result = await client.rpc("get_my_vdc_permissions", { target_vdc_id: vdcId });
      if (!result.error && Array.isArray(result.data)) permissions = result.data.map(x => x.permission_code);
    } catch { /* Backend RPCs remain the authority for every action. */ }

    const canManage = permissions.includes("manage_research_governance");
    const canEndorse = permissions.includes("approve_research_projects");
    const canAudit = permissions.includes("audit_research_history");
    const canView = canManage || canEndorse || canAudit || permissions.includes("create_research_projects");
    let tab = nav.querySelector('[data-research-page="governance"]');
    let page = panel.querySelector('[data-research-panel="governance"]');
    if (!tab) {
      tab = node("button", "Governance decisions");
      tab.type = "button";
      tab.dataset.researchPage = "governance";
      tab.setAttribute("aria-selected", "false");
      nav.append(tab);
    }
    if (!page) {
      page = node("section");
      page.className = "research-page";
      page.dataset.researchPanel = "governance";
      page.hidden = true;
      const heading = node("h3", "Governance Decision Register");
      const intro = node("p", "Record proposed research governance decisions, supporting reasons and evidence. Endorsement is a separate Chairperson action. This register does not authorise fieldwork.");
      intro.className = "hint";
      const access = node("p", "Checking access...");
      access.id = "researchGovernanceMessage";
      access.className = "notice";
      access.setAttribute("role", "status");
      const form = node("form");
      form.id = "researchGovernanceForm";
      form.className = "research-study-form";
      const field = (labelText, name, tagName, placeholder, required, maxLength) => {
        const wrap = node("div", undefined, "field");
        const label = node("label", labelText);
        const input = node(tagName);
        input.name = name;
        input.required = !!required;
        input.maxLength = maxLength;
        if (placeholder) input.placeholder = placeholder;
        if (tagName === "textarea") input.rows = name === "decision_text" ? 5 : 3;
        wrap.append(label, input);
        form.append(wrap);
        return input;
      };
      field("Decision code *", "decision_code", "input", "GOV-001", true, 40);
      field("Decision title *", "title", "input", "Short descriptive title", true, 180);
      field("Proposed decision text *", "decision_text", "textarea", "State the exact proposed decision.", true, 10000);
      field("Rationale", "rationale", "textarea", "Why is this decision proposed?", false, 4000);
      field("Evidence references (one per line)", "evidence", "textarea", "Minutes, resolution references or supporting document IDs.", false, 4000);
      const dates = node("div", undefined, "research-study-date-grid");
      for (const [labelText, name] of [["Effective from","effective_from"],["Effective until","effective_until"]]) {
        const wrap = node("div");
        const label = node("label", labelText);
        const input = node("input");
        input.type = "date";
        input.name = name;
        wrap.append(label,input);
        dates.append(wrap);
      }
      form.append(dates);
      const save = node("button","Save draft");
      save.type = "submit";
      save.className = "primary";
      form.append(save);
      const listHeading = node("h3","Decision proposals and history");
      const list = node("div");
      list.id = "researchGovernanceList";
      list.className = "research-study-list";
      page.append(heading,intro,access,form,listHeading,list);
      const studiesPage = panel.querySelector('[data-research-panel="studies"]');
      if (studiesPage) studiesPage.after(page); else panel.append(page);
    }

    // Rebind handlers when the signed-in account changes in the same browser session.
    page.__governanceAbortController?.abort();
    const controller = new AbortController();
    page.__governanceAbortController = controller;

    tab.hidden = !canView;
    page.hidden = true;
    const form = page.querySelector("#researchGovernanceForm");
    form.hidden = !canManage;
    const message = page.querySelector("#researchGovernanceMessage");
    const list = page.querySelector("#researchGovernanceList");
    if (!canView) return;

    async function load() {
      message.textContent = "Loading VDC governance decisions...";
      const { data, error } = await client.from("research_governance_decisions")
        .select("id,decision_code,title,decision_text,rationale,evidence,status,proposed_by,submitted_at,endorsed_by,endorsed_at,endorsement_note,rejection_reason,effective_from,effective_until,version_no,created_at")
        .eq("vdc_id",vdcId).order("decision_code",{ascending:true}).order("version_no",{ascending:false});
      if (error) {
        message.textContent = "The governance register could not be loaded. Check account access and database connectivity.";
        message.dataset.state = "warning";
        return;
      }
      let auditEvents = [];
      let auditLoadError = false;
      if (Array.isArray(data) && data.length) {
        const eventResult = await client.from("research_governance_events")
          .select("id,decision_id,actor_user_id,event_type,event_data,occurred_at")
          .eq("vdc_id",vdcId)
          .in("decision_id",data.map(item => item.id))
          .order("occurred_at",{ascending:true});
        if (!eventResult.error && Array.isArray(eventResult.data)) auditEvents = eventResult.data;
        else auditLoadError = true;
      }
      message.textContent = canManage
        ? "You may prepare and submit proposals. The Chairperson must independently endorse or reject them."
        : canEndorse
          ? "Review submitted proposals. Your own proposals cannot be endorsed by you."
          : "Read-only governance history access.";
      message.dataset.state = auditLoadError ? "warning" : "success";
      if (auditLoadError) message.textContent = "Decisions loaded, but the audit timeline could not be verified. Check audit-history access.";
      list.replaceChildren();
      if (!data?.length) {
        list.append(node("p","No governance decisions have been recorded yet.","hint"));
        return;
      }
      for (const item of data) {
        const card = node("article",undefined,"research-study-card");
        card.append(node("h4",item.title));
        card.append(node("p",item.decision_code+" · Version "+item.version_no+" · "+item.status));
        card.append(node("p",item.decision_text));
        if (item.rationale) card.append(node("p","Rationale: "+item.rationale));
        if (item.rejection_reason) card.append(node("p","Rejection reason: "+item.rejection_reason));
        if (item.endorsement_note) card.append(node("p","Endorsement note: "+item.endorsement_note));
        if (item.effective_from || item.effective_until) card.append(node("small","Effective: "+(item.effective_from||"not set")+" to "+(item.effective_until||"not set")));
        if (Array.isArray(item.evidence) && item.evidence.length) card.append(node("small","Evidence: "+item.evidence.join(" · ")));
        const itemEvents = auditEvents.filter(entry => entry.decision_id === item.id);
        const historyHeading = node("h5","Audit history");
        const history = node("ol",undefined,"research-governance-history");
        if (!itemEvents.length) history.append(node("li","No audit events are available."));
        for (const entry of itemEvents) {
          const when = entry.occurred_at ? new Date(entry.occurred_at) : null;
          const timestamp = when && !Number.isNaN(when.getTime())
            ? new Intl.DateTimeFormat(undefined,{dateStyle:"medium",timeStyle:"short"}).format(when)
            : "Time unavailable";
          const actor = entry.actor_user_id ? " · Actor reference: "+entry.actor_user_id : "";
          const detail = entry.event_data && (entry.event_data.reason || entry.event_data.note);
          history.append(node("li",timestamp+" · "+entry.event_type.replaceAll("_"," ")+actor+(detail ? " · "+String(detail) : "")));
        }
        card.append(historyHeading,history);
        if (item.status==="draft" && canManage && item.proposed_by===userId) {
          const submit = node("button","Submit for Chairperson review");
          submit.type="button"; submit.className="primary";
          submit.addEventListener("click",async()=>{
            if (!window.confirm("Submit this proposal for independent Chairperson review?")) return;
            submit.disabled=true;
            const result=await client.rpc("research_governance_submit",{p_vdc_id:vdcId,p_decision_id:item.id});
            submit.disabled=false;
            if(result.error){message.textContent="Submission was not recorded. Refresh and check the proposal status.";message.dataset.state="error";return;}
            message.textContent="Proposal submitted for independent review.";
            await load();
          });
          card.append(submit);
        }
        if (item.status==="submitted" && canEndorse && item.proposed_by!==userId) {
          const note=node("textarea"); note.rows=2; note.maxLength=2000; note.placeholder="Optional endorsement note";
          const approve=node("button","Endorse decision"); approve.type="button"; approve.className="primary";
          approve.addEventListener("click",async()=>{
            if (!window.confirm("Endorse this governance proposal? This records your independent decision.")) return;
            approve.disabled=true;
            const result=await client.rpc("research_governance_endorse",{p_vdc_id:vdcId,p_decision_id:item.id,p_note:note.value.trim()||null});
            approve.disabled=false;
            if(result.error){message.textContent="Endorsement was not recorded. Check authority and proposal status.";message.dataset.state="error";return;}
            message.textContent="Governance endorsement recorded.";
            await load();
          });
          const reject=node("button","Reject with written reason"); reject.type="button"; reject.className="danger";
          reject.addEventListener("click",async()=>{
            const reason=window.prompt("Enter the written reason for rejection (at least 5 characters).");
            if(reason===null)return;
            if(reason.trim().length<5||reason.trim().length>2000){message.textContent="A rejection reason of 5–2,000 characters is required.";message.dataset.state="warning";return;}
            if(!window.confirm("Record this rejection and written reason?"))return;
            reject.disabled=true;
            const result=await client.rpc("research_governance_reject",{p_vdc_id:vdcId,p_decision_id:item.id,p_reason:reason.trim()});
            reject.disabled=false;
            if(result.error){message.textContent="Rejection was not recorded. Check authority and proposal status.";message.dataset.state="error";return;}
            message.textContent="Rejection and written reason recorded.";
            await load();
          });
          card.append(note,approve,reject);
        }
        list.append(card);
      }
    }

    {
      form.addEventListener("submit",async event=>{
        event.preventDefault();
        if(!canManage){message.textContent="This account cannot create governance proposals.";return;}
        const values=new FormData(form);
        const evidence=String(values.get("evidence")||"").split("\n").map(x=>x.trim()).filter(Boolean);
        const payload={
          p_vdc_id:vdcId,
          p_decision_code:String(values.get("decision_code")||"").trim().toUpperCase(),
          p_title:String(values.get("title")||"").trim(),
          p_decision_text:String(values.get("decision_text")||"").trim(),
          p_rationale:String(values.get("rationale")||"").trim()||null,
          p_evidence:evidence,
          p_effective_from:String(values.get("effective_from")||"")||null,
          p_effective_until:String(values.get("effective_until")||"")||null
        };
        const save=form.querySelector("button[type=submit]");
        save.disabled=true;
        try {
          const result=await client.rpc("research_governance_create",payload);
          if(result.error){
            message.textContent="Draft was not saved. Check the decision code, required fields and permission.";
            message.dataset.state="error";
            return;
          }
          form.reset();
          await load();
          // load() updates the register status, so show the save receipt after it finishes.
          message.textContent="Success: governance proposal saved as a draft. It is available below and can be submitted when ready for independent Chairperson review.";
          message.dataset.state="success";
        } catch {
          message.textContent="The save could not be confirmed because of a connection error. Refresh the register before trying again.";
          message.dataset.state="error";
        } finally {
          save.disabled=false;
        }
      },{signal:controller.signal});
    }

    {
      tab.addEventListener("click",()=>{
        panel.querySelectorAll("[data-research-panel]").forEach(el=>el.hidden=el!==page);
        panel.querySelectorAll("[data-research-page]").forEach(el=>{
          const active=el===tab; el.classList.toggle("active",active);el.setAttribute("aria-selected",String(active));
        });
        page.hidden=false;
      },{signal:controller.signal});
    }
    await load();
  }

  window.initializeResearchModule = async function(context={}) {
    await originalInitialize(context);
    await initialiseGovernance(context);
  };
})();


// Fieldwork authorization extension. This records independent permission only;
// it does not expose respondent data-entry or activate collection.
(function () {
  "use strict";
  const previousInitialize = window.initializeResearchModule;
  if (typeof previousInitialize !== "function" || window.__researchFieldworkGateLoaded) return;
  window.__researchFieldworkGateLoaded = true;

  function element(tag, text, className) {
    const el = document.createElement(tag);
    if (text !== undefined) el.textContent = text;
    if (className) el.className = className;
    return el;
  }

  async function initializeFieldworkGate(context) {
    const client = context?.supabaseClient;
    const vdcId = context?.vdcId;
    const userId = context?.user?.id;
    if (!client || !vdcId || !userId) return;
    let permissions = [];
    try {
      const result = await client.rpc("get_my_vdc_permissions", {target_vdc_id:vdcId});
      if (!result.error && Array.isArray(result.data)) permissions = result.data.map(x=>x.permission_code);
    } catch { /* RPCs remain the authority for every write. */ }
    const canRequest = permissions.includes("request_research_fieldwork");
    const canAuthorize = permissions.includes("authorize_research_fieldwork");
    const canAudit = permissions.includes("audit_research_history");
    if (!canRequest && !canAuthorize && !canAudit) return;

    const panel = document.querySelector('[data-research-panel="fieldwork"]');
    if (!panel) return;
    let workspace = panel.querySelector("#researchFieldworkAuthorizationWorkspace");
    if (!workspace) {
      workspace = element("section");
      workspace.id = "researchFieldworkAuthorizationWorkspace";
      const heading = element("h4","Fieldwork authorization register");
      const warning = element("p","A project approval is not fieldwork permission. The Chairperson must independently authorize a complete request before any fieldwork can be considered. Reference IDs are not automatically verified; the reviewer must inspect the underlying evidence.");
      warning.className = "notice warning";
      const message = element("p","Checking fieldwork authorization access...");
      message.id = "researchFieldworkAuthorizationMessage";
      message.className = "notice";
      message.setAttribute("role","status");
      const form = element("form");
      form.id = "researchFieldworkAuthorizationForm";
      form.className = "research-study-form";
      const field = (labelText,name,type,placeholder) => {
        const wrap=element("div",undefined,"field");
        const label=element("label",labelText);
        let input;
        if(type==="select") input=element("select");
        else input=element(type==="textarea"?"textarea":"input");
        input.name=name;
        if(type==="date") input.type="date";
        if(type==="textarea") input.rows=2;
        input.required=true;
        if(placeholder) input.placeholder=placeholder;
        wrap.append(label,input); form.append(wrap); return input;
      };
      const study=field("Approved research project *","study_id","select");
      study.append(element("option","Choose an approved project")); study.options[0].value="";
      field("Request reference *","request_no","text","FW-REQ-001");
      field("Fieldwork start date *","fieldwork_start","date");
      field("Fieldwork end date *","fieldwork_end","date");
      field("Ethics clearance reference *","ethics_clearance_ref","text","Reference to approval document");
      field("Informed-consent protocol reference *","consent_protocol_ref","text","Reference to approved consent protocol");
      field("Approved questionnaire / instrument reference *","approved_instrument_ref","text","Reference to approved instrument");
      field("Enumerator assignment plan reference *","enumerator_plan_ref","text","Reference to named, approved enumerator plan");
      field("Fieldwork safety plan reference *","safety_plan_ref","text","Reference to fieldwork risk and safety plan");
      const submit=element("button","Submit for Chairperson authorization");
      submit.type="submit"; submit.className="primary"; form.append(submit);
      const list=element("div",undefined,"research-study-list"); list.id="researchFieldworkAuthorizationList";
      workspace.append(heading,warning,message,form,element("h4","Requests and decision history"),list);
      panel.append(workspace);
    }
    workspace.__fieldworkAbortController?.abort();
    const controller=new AbortController();
    workspace.__fieldworkAbortController=controller;
    const form=workspace.querySelector("#researchFieldworkAuthorizationForm");
    const message=workspace.querySelector("#researchFieldworkAuthorizationMessage");
    const list=workspace.querySelector("#researchFieldworkAuthorizationList");
    form.hidden=!canRequest;
    form.addEventListener("submit",async event=>{
      event.preventDefault();
      if(!canRequest){message.textContent="This account cannot request fieldwork authorization.";return;}
      const v=new FormData(form);
      const start=String(v.get("fieldwork_start")||"");
      const end=String(v.get("fieldwork_end")||"");
      if(!start||!end||end<start){message.textContent="Enter a valid fieldwork date range.";message.dataset.state="warning";return;}
      const safeguards={
        ethics_clearance_ref:String(v.get("ethics_clearance_ref")||"").trim(),
        consent_protocol_ref:String(v.get("consent_protocol_ref")||"").trim(),
        approved_instrument_ref:String(v.get("approved_instrument_ref")||"").trim(),
        enumerator_plan_ref:String(v.get("enumerator_plan_ref")||"").trim(),
        safety_plan_ref:String(v.get("safety_plan_ref")||"").trim()
      };
      if(Object.values(safeguards).some(x=>x.length<3)){
        message.textContent="All five supporting evidence references are required.";message.dataset.state="warning";return;
      }
      const button=form.querySelector("button[type=submit]");button.disabled=true;
      message.textContent="Submitting fieldwork authorization request...";
      try{
        const result=await client.rpc("research_request_fieldwork",{
          p_vdc_id:vdcId,p_study_id:String(v.get("study_id")||""),
          p_request_no:String(v.get("request_no")||"").trim().toUpperCase(),
          p_fieldwork_start:start,p_fieldwork_end:end,p_safeguards:safeguards
        });
        if(result.error){message.textContent="Request was not recorded. Confirm that the project is approved and all references and dates are valid.";message.dataset.state="error";return;}
        form.reset();
        message.textContent="Success: fieldwork authorization request submitted for independent Chairperson review.";
        message.dataset.state="success";
        await loadRequests();
      }catch{message.textContent="The request could not be confirmed. Refresh the register before retrying.";message.dataset.state="error";}
      finally{button.disabled=false;}
    },{signal:controller.signal});

    async function loadRequests(){
      message.textContent="Loading fieldwork authorization requests...";
      const result=await client.from("research_fieldwork_authorizations")
        .select("id,study_id,request_no,fieldwork_start,fieldwork_end,offline_upload_deadline_at,safeguards,status,requested_by,requested_at,decided_by,decided_at,decision_note,rejection_reason,revocation_reason")
        .eq("vdc_id",vdcId).order("requested_at",{ascending:false});
      if(result.error){message.textContent="Authorization records could not be loaded. Check the account's VDC access.";message.dataset.state="warning";return;}
      let studies=[];
      const studyResult=await client.rpc("research_list_studies",{p_vdc_id:vdcId});
      if(!studyResult.error&&Array.isArray(studyResult.data)) studies=studyResult.data;
      const approved=studies.filter(x=>x.status==="approved");
      const select=form.elements.namedItem("study_id");
      if(select){
        const current=select.value;
        select.replaceChildren(element("option","Choose an approved project"));
        select.options[0].value="";
        for(const study of approved){const option=element("option",study.study_code+" · "+study.title);option.value=study.id;select.append(option);}
        select.value=current;
      }
      const ids=(result.data||[]).map(x=>x.id);
      let events=[];
      if(ids.length){
        const history=await client.from("research_fieldwork_authorization_events")
          .select("authorization_id,actor_user_id,event_type,event_data,occurred_at")
          .eq("vdc_id",vdcId).in("authorization_id",ids).order("occurred_at",{ascending:true});
        if(!history.error) events=history.data||[];
      }
      list.replaceChildren();
      if(!result.data?.length) list.append(element("p","No fieldwork authorization requests have been submitted.","hint"));
      for(const item of result.data||[]){
        const card=element("article",undefined,"research-study-card");
        const study=studies.find(x=>x.id===item.study_id);
        card.append(element("h5",(study?.study_code||"Research project")+" · "+item.request_no));
        card.append(element("p","Status: "+item.status+" · "+item.fieldwork_start+" to "+item.fieldwork_end));
        card.append(element("p",item.offline_upload_deadline_at?"Explicit offline upload deadline (UTC): "+new Date(item.offline_upload_deadline_at).toISOString():"Offline upload grace: none (uploads after the authorised window are not permitted)."));
        const refs=item.safeguards||{};
        for(const [label,key] of [["Ethics clearance","ethics_clearance_ref"],["Consent protocol","consent_protocol_ref"],["Approved instrument","approved_instrument_ref"],["Enumerator plan","enumerator_plan_ref"],["Safety plan","safety_plan_ref"]]){
          card.append(element("small",label+": "+String(refs[key]||"Missing")));
        }
        if(item.rejection_reason)card.append(element("p","Rejection reason: "+item.rejection_reason));
        if(item.revocation_reason)card.append(element("p","Revocation reason: "+item.revocation_reason));
        if(item.decision_note)card.append(element("p","Decision note: "+item.decision_note));
        const historyHeading=element("h5","Authorization audit history");
        const historyList=element("ol",undefined,"research-governance-history");
        const itemEvents=events.filter(x=>x.authorization_id===item.id);
        if(!itemEvents.length)historyList.append(element("li","No audit events available."));
        for(const ev of itemEvents){
          const stamp=ev.occurred_at?new Date(ev.occurred_at).toLocaleString():"Time unavailable";
          historyList.append(element("li",stamp+" · "+ev.event_type+" · Account reference: "+ev.actor_user_id));
        }
        card.append(historyHeading,historyList);
        if(item.status==="authorized"&&canAuthorize){
          const revoke=element("button","Revoke fieldwork authorization");revoke.type="button";revoke.className="danger";
          revoke.addEventListener("click",async()=>{
            const reason=window.prompt("Enter the written reason for revoking this authorization (at least 5 characters).");
            if(reason===null)return;
            if(reason.trim().length<5||reason.trim().length>2000){message.textContent="A revocation reason of 5–2,000 characters is required.";message.dataset.state="warning";return;}
            if(!window.confirm("Revoke this fieldwork authorization? This will be retained in the audit history."))return;
            revoke.disabled=true;
            const decision=await client.rpc("research_revoke_fieldwork",{p_vdc_id:vdcId,p_authorization_id:item.id,p_reason:reason.trim()});
            revoke.disabled=false;
            if(decision.error){message.textContent="Revocation was not recorded. Check your authority and the authorization status.";message.dataset.state="error";return;}
            message.textContent="Success: fieldwork authorization revoked and reason recorded.";message.dataset.state="success";await loadRequests();
          });
          card.append(revoke);
        }
        if(item.status==="pending_review"&&canAuthorize&&item.requested_by!==userId){
          const approve=element("button","Authorize fieldwork");approve.type="button";approve.className="primary";
          approve.addEventListener("click",async()=>{
            const deadlineText=window.prompt("Optional offline-upload deadline in UTC (ISO 8601 ending in Z), e.g. 2026-12-20T18:00:00Z. Leave blank for NO post-expiry upload grace. This never extends permission to collect data.");
            if(deadlineText===null)return;
            const deadlineValue=deadlineText.trim();
            let uploadDeadline=null;
            if(deadlineValue){
              const parsed=Date.parse(deadlineValue);
              if(!deadlineValue.endsWith("Z")||!Number.isFinite(parsed)||parsed<=Date.now()){
                message.textContent="Enter a future UTC ISO 8601 timestamp ending in Z, or leave blank for no upload grace.";
                message.dataset.state="warning";return;
              }
              uploadDeadline=new Date(parsed).toISOString();
            }
            if(!window.confirm("Authorize this fieldwork request after independently checking all supporting evidence? "+(uploadDeadline?"The explicitly approved offline-upload deadline will be "+uploadDeadline+". ":"No post-expiry upload grace will be allowed. ")+"This does not enable respondent data entry."))return;
            approve.disabled=true;
            const decision=await client.rpc("research_decide_fieldwork",{p_vdc_id:vdcId,p_authorization_id:item.id,p_authorize:true,p_note:null,p_offline_upload_deadline_at:uploadDeadline});
            approve.disabled=false;
            if(decision.error){message.textContent="Authorization was not recorded. Check your authority and the request status.";message.dataset.state="error";return;}
            message.textContent="Success: fieldwork authorization decision recorded.";message.dataset.state="success";await loadRequests();
          });
          const reject=element("button","Reject with written reason");reject.type="button";reject.className="danger";
          reject.addEventListener("click",async()=>{
            const reason=window.prompt("Enter the written reason for rejecting this request (at least 5 characters).");
            if(reason===null)return;
            if(reason.trim().length<5||reason.trim().length>2000){message.textContent="A written rejection reason of 5–2,000 characters is required.";message.dataset.state="warning";return;}
            if(!window.confirm("Record this rejection and its written reason?"))return;
            reject.disabled=true;
            const decision=await client.rpc("research_decide_fieldwork",{p_vdc_id:vdcId,p_authorization_id:item.id,p_authorize:false,p_note:reason.trim()});
            reject.disabled=false;
            if(decision.error){message.textContent="Rejection was not recorded. Check your authority and the request status.";message.dataset.state="error";return;}
            message.textContent="Success: fieldwork request rejected and reason recorded.";message.dataset.state="success";await loadRequests();
          });
          card.append(approve,reject);
        }
        list.append(card);
      }
      message.textContent="Fieldwork authorization register loaded. Respondent data collection remains disabled.";
      message.dataset.state="success";
    }
    await loadRequests();
  }


  async function initializeEnumeratorAssignmentControls(context){
    const client=context?.supabaseClient,vdcId=context?.vdcId,userId=context?.user?.id;
    if(!client||!vdcId||!userId)return;
    let permissions=[];
    try{const p=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});if(!p.error&&Array.isArray(p.data))permissions=p.data.map(x=>x.permission_code);}catch{}
    const canManage=permissions.includes("manage_research_enumerator_assignments");
    const canAudit=permissions.includes("audit_research_history");
    if(!canManage&&!canAudit)return;
    const panel=document.querySelector('[data-research-panel="fieldwork"]');
    if(!panel)return;
    let section=panel.querySelector("#researchEnumeratorAssignmentWorkspace");
    if(!section){
      section=element("section");section.id="researchEnumeratorAssignmentWorkspace";
      section.className="research-study-section";
      section.append(element("h4","Enumerator assignments and eligibility"));
      const note=element("p","Only approved, active Torro Bah VDC member accounts can be assigned. Training and safeguarding evidence references are mandatory; their underlying documents must be checked by the Secretary General. Assignments never override fieldwork authorization or enable data entry by themselves.");
      note.className="notice warning";section.append(note);
      const status=element("p","Loading enumerator assignment controls...");status.id="researchEnumeratorAssignmentMessage";status.className="notice";status.setAttribute("role","status");section.append(status);
      const form=element("form");form.id="researchEnumeratorAssignmentForm";form.className="research-study-form";
      const addField=(label,name,type,placeholder)=>{
        const wrap=element("div",undefined,"field");wrap.append(element("label",label));
        const input=element(type==="select"?"select":"input");input.name=name;
        if(type==="date")input.type="date";if(placeholder)input.placeholder=placeholder;
        input.required=true;wrap.append(input);form.append(wrap);return input;
      };
      addField("Authorized fieldwork request *","authorization_id","select");
      addField("Approved VDC member / enumerator *","enumerator_user_id","select");
      addField("Assignment start date *","assignment_start","date");
      addField("Assignment end date *","assignment_end","date");
      addField("Training evidence reference *","training_evidence_ref","text","Verified training certificate or register reference");
      addField("Safeguarding check reference *","safeguarding_check_ref","text","Verified safeguarding clearance reference");
      const submit=element("button","Assign enumerator");submit.type="submit";submit.className="primary";form.append(submit);
      const list=element("div",undefined,"research-study-list");list.id="researchEnumeratorAssignmentList";
      section.append(form,element("h5","Current assignments and audit history"),list);panel.append(section);
    }
    section.__assignmentAbortController?.abort();
    const controller=new AbortController();section.__assignmentAbortController=controller;
    const form=section.querySelector("#researchEnumeratorAssignmentForm");
    const status=section.querySelector("#researchEnumeratorAssignmentMessage");
    const list=section.querySelector("#researchEnumeratorAssignmentList");
    form.hidden=!canManage;
    form.addEventListener("submit",async event=>{
      event.preventDefault();if(!canManage)return;
      const v=new FormData(form);const start=String(v.get("assignment_start")||""),end=String(v.get("assignment_end")||"");
      if(!start||!end||end<start){status.textContent="Enter a valid assignment date range.";status.dataset.state="warning";return;}
      const submit=form.querySelector("button[type=submit]");submit.disabled=true;
      status.textContent="Checking eligibility and saving assignment...";
      try{
        const result=await client.rpc("research_manage_enumerator_assignment",{
          p_vdc_id:vdcId,p_study_id:String(form.dataset.studyId||""),
          p_authorization_id:String(v.get("authorization_id")||""),
          p_enumerator_user_id:String(v.get("enumerator_user_id")||""),
          p_start:start,p_end:end,
          p_training_ref:String(v.get("training_evidence_ref")||"").trim(),
          p_safeguarding_ref:String(v.get("safeguarding_check_ref")||"").trim(),
          p_action:"assign",p_reason:null
        });
        if(result.error){status.textContent="Assignment not saved. Check that the member has an active approved VDC account, the fieldwork authorization is current, and evidence references are valid.";status.dataset.state="error";return;}
        form.reset();await loadAssignments();status.textContent="Success: enumerator assignment recorded. Respondent data entry remains locked.";status.dataset.state="success";
      }catch{status.textContent="Assignment could not be confirmed. Refresh the register before retrying.";status.dataset.state="error";}
      finally{submit.disabled=false;}
    },{signal:controller.signal});
    async function loadAssignments(){
      const [authResult,memberResult,assignmentResult]=await Promise.all([
        client.from("research_fieldwork_authorizations").select("id,study_id,request_no,fieldwork_start,fieldwork_end,status").eq("vdc_id",vdcId).eq("status","authorized"),
        canManage?client.from("members").select("user_id,full_name").eq("vdc_id",vdcId).eq("status","approved"):Promise.resolve({data:[],error:null}),
        client.from("research_enumerator_assignments").select("id,study_id,fieldwork_authorization_id,enumerator_user_id,assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status,status_reason,created_at").eq("vdc_id",vdcId).order("created_at",{ascending:false})
      ]);
      if(assignmentResult.error){status.textContent="Enumerator assignments could not be loaded. Check VDC access.";status.dataset.state="warning";return;}
      const authSelect=form.elements.namedItem("authorization_id"),memberSelect=form.elements.namedItem("enumerator_user_id");
      if(authSelect){
        authSelect.replaceChildren(element("option","Choose authorized fieldwork"));authSelect.options[0].value="";
        for(const a of authResult.data||[]){const o=element("option",a.request_no+" · "+a.fieldwork_start+" to "+a.fieldwork_end);o.value=a.id;o.dataset.studyId=a.study_id;authSelect.append(o);}
        authSelect.addEventListener("change",()=>{form.dataset.studyId=authSelect.selectedOptions[0]?.dataset.studyId||"";},{signal:controller.signal});
      }
      if(memberSelect){
        memberSelect.replaceChildren(element("option","Choose approved VDC member"));memberSelect.options[0].value="";
        if(!memberResult.error)for(const m of memberResult.data||[]){if(!m.user_id)continue;const o=element("option",(m.full_name||"Approved member")+" · "+m.user_id.slice(0,8));o.value=m.user_id;memberSelect.append(o);}
      }
      const rows=assignmentResult.data||[],ids=rows.map(x=>x.id);let events=[];
      if(ids.length){const h=await client.from("research_enumerator_assignment_events").select("assignment_id,actor_user_id,event_type,event_data,occurred_at").eq("vdc_id",vdcId).in("assignment_id",ids).order("occurred_at",{ascending:true});if(!h.error)events=h.data||[];}
      list.replaceChildren();
      if(!rows.length)list.append(element("p","No enumerators have been assigned.","hint"));
      for(const item of rows){
        const card=element("article",undefined,"research-study-card");
        const req=(authResult.data||[]).find(x=>x.id===item.fieldwork_authorization_id);
        card.append(element("h5",(req?.request_no||"Fieldwork")+" · "+item.enumerator_user_id));
        card.append(element("p","Status: "+item.status+" · "+item.assignment_start+" to "+item.assignment_end));
        card.append(element("small","Training evidence: "+item.training_evidence_ref));
        card.append(element("small","Safeguarding check: "+item.safeguarding_check_ref));
        if(item.status_reason)card.append(element("p","Status reason: "+item.status_reason));
        if(canManage&&item.status!=="revoked"){
          const actions=item.status==="active"?["suspend","revoke"]:["reinstate","revoke"];
          for(const action of actions){
            const button=element("button",action==="suspend"?"Suspend assignment":action==="reinstate"?"Reinstate assignment":"Revoke assignment");
            button.type="button";button.className=action==="revoke"?"danger":"secondary";
            button.addEventListener("click",async()=>{
              const reason=action==="reinstate"?"":window.prompt("Enter the written reason for "+action+" (at least 5 characters).");
              if(reason===null)return;if(action!=="reinstate"&&(reason.trim().length<5||reason.trim().length>2000)){status.textContent="A reason of 5–2,000 characters is required.";status.dataset.state="warning";return;}
              if(!window.confirm("Confirm "+action+" for this enumerator assignment?"))return;
              button.disabled=true;
              const result=await client.rpc("research_manage_enumerator_assignment",{
                p_vdc_id:vdcId,p_study_id:item.study_id,p_authorization_id:item.id,
                p_enumerator_user_id:null,p_start:null,p_end:null,p_training_ref:null,p_safeguarding_ref:null,
                p_action:action,p_reason:reason?.trim()||null
              });
              button.disabled=false;
              if(result.error){status.textContent="Assignment status was not changed. Check authorization and current fieldwork dates.";status.dataset.state="error";return;}
              await loadAssignments();status.textContent="Success: enumerator assignment "+action+"d and audit history updated.";status.dataset.state="success";
            },{signal:controller.signal});
            card.append(button);
          }
        }
        const history=element("ol",undefined,"research-governance-history");
        for(const ev of events.filter(x=>x.assignment_id===item.id)){history.append(element("li",(ev.occurred_at?new Date(ev.occurred_at).toLocaleString():"Time unavailable")+" · "+ev.event_type+" · "+ev.actor_user_id));}
        card.append(element("h5","Assignment audit history"),history);list.append(card);
      }
      status.textContent="Enumerator assignment register loaded. Data entry remains disabled.";status.dataset.state="success";
    }
    if(canManage)await loadAssignments();else await loadAssignments();
  }


  async function initializeParticipantConsentWorkspace(context){
    const client=context?.supabaseClient,vdcId=context?.vdcId,userId=context?.user?.id;
    if(!client||!vdcId||!userId)return;
    let permissions=[];
    try{const p=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});if(!p.error&&Array.isArray(p.data))permissions=p.data.map(x=>x.permission_code);}catch{}
    const canManage=permissions.includes("manage_research_enumerator_assignments");
    const canAudit=permissions.includes("audit_research_history");
    const canEnumerate=permissions.includes("collect_research")||context?.roleCodes?.includes("research_enumerator");
    if(!canManage&&!canAudit&&!canEnumerate)return;
    const panel=document.querySelector('[data-research-panel="fieldwork"]');if(!panel)return;
    let section=panel.querySelector("#researchParticipantConsentWorkspace");
    if(!section){
      section=element("section");section.id="researchParticipantConsentWorkspace";section.className="research-study-section";
      section.append(element("h4","Participant informed consent and withdrawal"));
      const warning=element("p","Before asking any research questions, explain the approved consent information in the participant’s preferred accessible format. Participation must be voluntary. Record only a pseudonymous reference—never a participant name, phone number, address or free-text personal details. Declining must not be penalised.");
      warning.className="notice warning";section.append(warning);
      const message=element("p","Checking assigned fieldwork access...");message.id="researchParticipantConsentMessage";message.className="notice";message.setAttribute("role","status");section.append(message);
      const form=element("form");form.id="researchParticipantConsentForm";form.className="research-study-form";
      const add=(label,name,type,options)=>{
        const wrap=element("div",undefined,"field");wrap.append(element("label",label));
        let input;
        if(type==="select"){input=element("select");for(const [value,title] of options){const o=element("option",title);o.value=value;input.append(o);}}
        else{input=element("input");input.type=type;}
        input.name=name;input.required=true;wrap.append(input);form.append(wrap);return input;
      };
      add("Your active authorized assignment *","assignment_id","select",[]);
      add("Pseudonymous participant reference *","participant_ref","text");
      const protocol=add("Approved consent protocol reference","protocol_ref","text");
      protocol.readOnly=true;protocol.setAttribute("aria-readonly","true");
      add("Consent document version *","consent_version","text");
      add("Participant decision *","decision","select",[["agreed","Agreed voluntarily"],["declined","Declined participation"]]);
      add("Consent method *","method","select",[["written","Written"],["verbal","Verbal"],["accessible_format","Accessible format"]]);
      const submit=element("button","Record consent decision");submit.type="submit";submit.className="primary";form.append(submit);
      const withdrawal=element("form");withdrawal.id="researchParticipantWithdrawalForm";withdrawal.className="research-study-form";
      withdrawal.append(element("h5","Record a participant withdrawal"));
      const addW=(label,name,options)=>{
        const wrap=element("div",undefined,"field");wrap.append(element("label",label));
        const input=element("select");input.name=name;input.required=true;
        for(const [value,title] of options){const o=element("option",title);o.value=value;input.append(o);}
        wrap.append(input);withdrawal.append(wrap);return input;
      };
      addW("Participant consent record *","consent_id",[]);
      addW("Withdrawal scope *","scope",[["future_collection_only","Stop future participation"],["future_and_existing_data_review","Stop future participation and review previously collected data"]]);
      addW("Withdrawal communicated by *","channel",[["participant","Participant"],["guardian","Guardian"],["authorized_representative","Authorized representative"]]);
      const withdraw=element("button","Record withdrawal");withdraw.type="submit";withdraw.className="danger";withdrawal.append(withdraw);
      const list=element("div",undefined,"research-study-list");list.id="researchParticipantConsentList";
      section.append(form,withdrawal,element("h5","Consent and withdrawal register"),list);panel.append(section);
    }
    section.__consentAbortController?.abort();const controller=new AbortController();section.__consentAbortController=controller;
    const form=section.querySelector("#researchParticipantConsentForm"),withdrawal=section.querySelector("#researchParticipantWithdrawalForm");
    const message=section.querySelector("#researchParticipantConsentMessage"),list=section.querySelector("#researchParticipantConsentList");
    const protocol=form.elements.namedItem("protocol_ref"),assignmentSelect=form.elements.namedItem("assignment_id"),consentSelect=withdrawal.elements.namedItem("consent_id");
    form.hidden=true;withdrawal.hidden=true;
    let activeAssignments=[],availableConsents=[];
    async function loadConsentWorkspace(){
      const [assignmentsResult,authorizationResult,consentsResult]=await Promise.all([
        client.from("research_enumerator_assignments").select("id,study_id,fieldwork_authorization_id,enumerator_user_id,assignment_start,assignment_end,status").eq("vdc_id",vdcId),
        client.from("research_fieldwork_authorizations").select("id,study_id,safeguards,status,fieldwork_start,fieldwork_end").eq("vdc_id",vdcId),
        client.from("research_participant_consents").select("id,study_id,fieldwork_authorization_id,recorded_by,participant_ref,consent_version,consent_decision,consent_method,consented_at,withdrawn_at,withdrawal_scope,withdrawal_channel").eq("vdc_id",vdcId).order("consented_at",{ascending:false})
      ]);
      if(assignmentsResult.error||authorizationResult.error||consentsResult.error){
        form.hidden=true;withdrawal.hidden=true;list.replaceChildren();
        const reason=assignmentsResult.error?"Assigned fieldwork access could not be checked.":authorizationResult.error?"Fieldwork authorization and consent protocol could not be verified.":"The consent register could not be loaded; consent entry and withdrawal are locked until it can be checked.";
        message.textContent=reason;message.dataset.state="error";return;
      }
      const allAssignments=assignmentsResult.data||[];
      activeAssignments=allAssignments.filter(a=>a.enumerator_user_id===userId&&a.status==="active"
        &&a.assignment_start<=new Date().toISOString().slice(0,10)&&a.assignment_end>=new Date().toISOString().slice(0,10));
      const auths=authorizationResult.data||[];
      const today=new Date().toISOString().slice(0,10);
      activeAssignments=activeAssignments.filter(a=>{
        const auth=auths.find(x=>x.id===a.fieldwork_authorization_id);
        return auth&&auth.status==="authorized"&&auth.fieldwork_start<=today&&auth.fieldwork_end>=today;
      });
      assignmentSelect.replaceChildren();
      assignmentSelect.append(element("option","Choose an active assignment"));
      assignmentSelect.options[0].value="";
      for(const a of activeAssignments){
        const auth=auths.find(x=>x.id===a.fieldwork_authorization_id);
        if(!auth||auth.status!=="authorized"||auth.fieldwork_start>today||auth.fieldwork_end<today)continue;
        const option=element("option","Study "+a.study_id.slice(0,8)+" · "+a.assignment_start+" to "+a.assignment_end);
        option.value=a.id;option.dataset.protocol=String(auth.safeguards?.consent_protocol_ref||"");option.dataset.study=a.study_id;option.dataset.authorization=a.fieldwork_authorization_id;
        assignmentSelect.append(option);
      }
      assignmentSelect.onchange=()=>{protocol.value=assignmentSelect.selectedOptions[0]?.dataset.protocol||"";};
      const canRecord=assignmentSelect.options.length>1;
      form.hidden=!canRecord;
      availableConsents=consentsResult.data||[];
      const canWithdraw=canManage||(canEnumerate&&activeAssignments.length>0);
      withdrawal.hidden=!canWithdraw;
      const visibleConsents=(canManage||canAudit)?availableConsents:availableConsents.filter(c=>
        c.recorded_by===userId&&activeAssignments.some(a=>a.study_id===c.study_id&&a.fieldwork_authorization_id===c.fieldwork_authorization_id));
      consentSelect.replaceChildren();
      consentSelect.append(element("option","Choose an active consent record"));consentSelect.options[0].value="";
      for(const c of visibleConsents.filter(x=>x.consent_decision==="agreed"&&!x.withdrawn_at)){
        const option=element("option",c.participant_ref+" · "+c.consent_version);option.value=c.id;consentSelect.append(option);
      }
      list.replaceChildren();
      if(!visibleConsents.length)list.append(element("p","No participant consent records are available within your current access scope.","hint"));
      for(const c of visibleConsents){
        const card=element("article",undefined,"research-study-card");
        card.append(element("h5",c.participant_ref));
        card.append(element("p","Decision: "+c.consent_decision+" · Version: "+c.consent_version+" · Method: "+c.consent_method));
        card.append(element("p","Recorded: "+(c.consented_at?new Date(c.consented_at).toLocaleString():"Time unavailable")));
        if(c.withdrawn_at)card.append(element("p","Withdrawn: "+c.withdrawal_scope+" · Channel: "+c.withdrawal_channel));
        list.append(card);
      }
      message.textContent=canRecord?"Active assigned fieldwork verified. Record consent before any questionnaire activity.":canManage?"No active enumerator assignment is available for consent recording.":"No current enumerator assignment is available; consent entry is locked.";
      message.dataset.state=canRecord?"success":"warning";
    }
    form.addEventListener("submit",async event=>{
      event.preventDefault();const v=new FormData(form),option=assignmentSelect.selectedOptions[0];
      if(!option?.value||!protocol.value){message.textContent="Choose an active assignment with an approved consent protocol.";message.dataset.state="warning";return;}
      const submit=form.querySelector("button[type=submit]");submit.disabled=true;
      try{
        const result=await client.rpc("research_record_participant_consent",{
          p_vdc_id:vdcId,p_study_id:option.dataset.study,p_authorization_id:option.dataset.authorization,
          p_participant_ref:String(v.get("participant_ref")||"").trim().toUpperCase(),
          p_protocol_ref:protocol.value,p_consent_version:String(v.get("consent_version")||"").trim(),
          p_decision:String(v.get("decision")||""),p_method:String(v.get("method")||"")
        });
        if(result.error){message.textContent="Consent was not recorded. Check the pseudonymous reference, active assignment, protocol and fieldwork authorization.";message.dataset.state="error";return;}
        form.reset();await loadConsentWorkspace();message.textContent="Success: participant consent decision recorded. No questionnaire answers have been collected.";message.dataset.state="success";
      }catch{message.textContent="Consent could not be confirmed. Refresh the register before retrying.";message.dataset.state="error";}
      finally{submit.disabled=false;}
    },{signal:controller.signal});
    withdrawal.addEventListener("submit",async event=>{
      event.preventDefault();const v=new FormData(withdrawal);
      if(!String(v.get("consent_id")||"")){message.textContent="Choose an active consent record.";message.dataset.state="warning";return;}
      const submit=withdrawal.querySelector("button[type=submit]");submit.disabled=true;
      try{
        const result=await client.rpc("research_withdraw_participant_consent",{
          p_vdc_id:vdcId,p_consent_id:String(v.get("consent_id")||""),
          p_scope:String(v.get("scope")||""),p_channel:String(v.get("channel")||"")
        });
        if(result.error){message.textContent="Withdrawal was not recorded. Check your assignment or Secretary General authority.";message.dataset.state="error";return;}
        await loadConsentWorkspace();message.textContent="Success: participant withdrawal recorded and retained in the audit history.";message.dataset.state="success";
      }catch{message.textContent="Withdrawal could not be confirmed. Refresh the register before retrying.";message.dataset.state="error";}
      finally{submit.disabled=false;}
    },{signal:controller.signal});
    await loadConsentWorkspace();
  }

  async function initializeResearchQualityWorkspace(context={}){
    const client=context?.supabaseClient,vdcId=context?.vdcId;
    if(!client||!vdcId)return;
    const tab=document.querySelector('[data-research-page="quality"]');
    const panel=document.querySelector('[data-research-panel="quality"]');
    if(!tab||tab.hidden||!panel)return;
    const message=panel.querySelector("#researchQualityMessage");
    const summary=panel.querySelector("#researchQualitySummary");
    const warnings=panel.querySelector("#researchQualityWarnings");
    const refresh=panel.querySelector("#researchQualityRefresh");
    if(!message||!summary||!warnings)return;
    let permissionResult;
    try{
      permissionResult=await client.rpc("get_my_vdc_permissions",{p_vdc_id:vdcId});
    }catch{
      message.textContent="Quality dashboard permission could not be verified. No metadata is displayed.";
      message.dataset.state="error";summary.replaceChildren();warnings.replaceChildren();return;
    }
    if(permissionResult.error){
      message.textContent="Quality dashboard permission could not be verified. No metadata is displayed.";
      message.dataset.state="error";summary.replaceChildren();warnings.replaceChildren();return;
    }
    const permissions=new Set((permissionResult.data||[]).map(x=>x.permission_code));
    const roles=new Set(context?.roleCodes||[]);
    const canView=permissions.has("view_research_reports")||permissions.has("review_research")
      ||permissions.has("audit_research")||permissions.has("audit_research_history")
      ||permissions.has("create_research_projects")||permissions.has("approve_research_projects")
      ||roles.has("research_auditor");
    if(!canView)return;

    const load=async()=>{
      message.textContent="Checking VDC study, questionnaire and fieldwork metadata...";
      message.dataset.state="info";
      summary.replaceChildren();warnings.replaceChildren();
      try{
        const [studiesResult,instrumentsResult,authorizationsResult,assignmentsResult]=await Promise.all([
          client.from("research_studies").select("id,title,purpose,methodology,start_date,end_date,status").eq("vdc_id",vdcId),
          client.from("research_instruments").select("id,study_id,instrument_code,instrument_version,title,purpose,question_schema,status,created_by,approved_by").eq("vdc_id",vdcId),
          client.from("research_fieldwork_authorizations").select("id,study_id,fieldwork_start,fieldwork_end,safeguards,status").eq("vdc_id",vdcId),
          client.from("research_enumerator_assignments").select("id,study_id,fieldwork_authorization_id,assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status").eq("vdc_id",vdcId)
        ]);
        if(studiesResult.error||instrumentsResult.error||authorizationsResult.error||assignmentsResult.error){
          message.textContent="Quality checks could not read all required VDC metadata. No readiness result is shown until access and schema checks succeed.";
          message.dataset.state="error";
          return;
        }
        const studies=studiesResult.data||[];
        const instruments=instrumentsResult.data||[];
        const authorizations=authorizationsResult.data||[];
        const assignments=assignmentsResult.data||[];
        const today=new Date().toISOString().slice(0,10);
        const approvedInstruments=instruments.filter(i=>i.status==="approved"&&i.approved_by&&i.created_by&&i.approved_by!==i.created_by);
        const studyWarnings=studies.filter(s=>!String(s.title||"").trim()||!String(s.purpose||"").trim()
          ||!String(s.methodology||"").trim()||!s.start_date||!s.end_date||s.start_date>s.end_date
          ||(["approved","active"].includes(s.status)&&!approvedInstruments.some(i=>i.study_id===s.id)));
        const instrumentWarnings=[];
        for(const instrument of instruments){
          const questions=Array.isArray(instrument.question_schema)?instrument.question_schema:[];
          const ids=new Set();
          let invalid=!String(instrument.title||"").trim()||!String(instrument.purpose||"").trim()||!questions.length;
          for(const question of questions){
            const id=String(question?.id||"").trim();
            if(!/^[a-z][a-z0-9_]{1,39}$/.test(id)||ids.has(id))invalid=true;
            if(id)ids.add(id);
            if(!String(question?.label||"").trim()||!String(question?.type||"").trim()
              ||typeof question?.required!=="boolean")invalid=true;
            if(["single_choice","multi_choice"].includes(question?.type)
              &&(!Array.isArray(question.options)||question.options.length<2))invalid=true;
          }
          if(invalid||(instrument.status==="approved"&&(!instrument.approved_by||instrument.approved_by===instrument.created_by))){
            instrumentWarnings.push(instrument);
          }
        }
        const authById=new Map(authorizations.map(a=>[a.id,a]));
        const activeAuthorizations=authorizations.filter(a=>a.status==="authorized"&&a.fieldwork_start<=today&&a.fieldwork_end>=today);
        const authorizationWarnings=authorizations.filter(a=>a.status==="authorized"
          &&(!a.fieldwork_start||!a.fieldwork_end||a.fieldwork_start>a.fieldwork_end||a.fieldwork_end<today
            ||!String(a.safeguards?.consent_protocol_ref||"").trim()));
        const activeAssignments=assignments.filter(a=>a.status==="active"&&a.assignment_start<=today&&a.assignment_end>=today);
        const assignmentWarnings=assignments.filter(a=>{
          if(a.status!=="active")return false;
          const authorization=authById.get(a.fieldwork_authorization_id);
          return !a.assignment_start||!a.assignment_end||a.assignment_start>a.assignment_end
            ||a.assignment_start>today||a.assignment_end<today
            ||!String(a.training_evidence_ref||"").trim()||!String(a.safeguarding_check_ref||"").trim()
            ||!authorization||authorization.study_id!==a.study_id||authorization.status!=="authorized"
            ||authorization.fieldwork_start>today||authorization.fieldwork_end<today
            ||a.assignment_start<authorization.fieldwork_start||a.assignment_end>authorization.fieldwork_end;
        });
        const cards=[
          ["Studies",String(studies.length),studyWarnings.length+" need metadata or approval review."],
          ["Questionnaires",String(instruments.length),instrumentWarnings.length+" need schema or independent-approval review."],
          ["Fieldwork",String(activeAuthorizations.length),authorizationWarnings.length+" authorized records need consent/date review."],
          ["Assignments",String(activeAssignments.length),assignmentWarnings.length+" active records need evidence or authorization review."]
        ];
        for(const [heading,value,detail] of cards){
          const card=element("article",undefined,"research-overview-card");
          card.append(element("h4",heading));
          card.append(element("p",value,"research-quality-value"));
          card.append(element("p",detail,"hint"));
          summary.append(card);
        }
        const issues=[
          ...studyWarnings.map(x=>["Study",x.id,"Complete purpose, methodology, dates and independent approved questionnaire."]),
          ...instrumentWarnings.map(x=>["Questionnaire",x.id,"Review question identifiers, labels, types, required flags, options and independent approval."]),
          ...authorizationWarnings.map(x=>["Authorization",x.id,"Check fieldwork dates and the approved consent protocol reference."]),
          ...assignmentWarnings.map(x=>["Assignment",x.id,"Check current authorization, assignment dates, training evidence and safeguarding evidence."])
        ];
        if(!issues.length)warnings.append(element("p","No metadata quality warnings were found in the records visible to this account.","notice success"));
        else for(const [kind,id,detail] of issues){
          const item=element("article",undefined,"research-study-card");
          item.append(element("strong",kind+" "+String(id||"").slice(0,8)));
          item.append(element("p",detail));
          warnings.append(item);
        }
        if(!studies.length&&!instruments.length&&!authorizations.length&&!assignments.length){
          warnings.append(element("p","No metadata records are visible under the current permission scope. This does not prove that no VDC records exist.","notice"));
        }
        message.textContent="Metadata-only check completed. Counts reflect records visible under your current VDC permissions; no respondent answers, participant identifiers or personal details were read.";
        message.dataset.state=issues.length?"warning":"success";
      }catch{
        summary.replaceChildren();warnings.replaceChildren();
        message.textContent="Quality checks could not be confirmed. Refresh after the metadata access issue is resolved.";
        message.dataset.state="error";
      }
    };
    if(refresh&&!refresh.dataset.bound){
      refresh.dataset.bound="true";
      refresh.addEventListener("click",load);
    }
    await load();
  }

  window.initializeResearchModule=async function(context={}){
    await previousInitialize(context);
    await initializeFieldworkGate(context);
    await initializeEnumeratorAssignmentControls(context);
    await initializeParticipantConsentWorkspace(context);
    await initializeResearchQualityWorkspace(context);
    if(typeof window.initializeResearchAiWorkspace==="function"){
      await window.initializeResearchAiWorkspace(context);
    }
  };
})();

(function(){
"use strict";
const previous=window.initializeResearchModule;
if(typeof previous!=="function"||window.__researchInstrumentUiLoaded)return;
window.__researchInstrumentUiLoaded=true;
const make=(tag,attrs={},text="")=>{const n=document.createElement(tag);for(const [k,v] of Object.entries(attrs)){if(k==="class")n.className=v;else n.setAttribute(k,v);}if(text)n.textContent=text;return n;};
window.initializeResearchModule=async function(context={}){
 await previous(context);
 const client=context.supabaseClient,vdcId=context.vdcId,userId=context.user?.id;
 if(!client||!vdcId||!userId)return;
 const parent=document.getElementById("researchStudyWorkspace");
 if(!parent)return;
 let permissions=[];
 try{const p=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});if(p.error)return;permissions=(p.data||[]).map(x=>x.permission_code);}
 catch{return;}
 const manage=permissions.includes("manage_research_instruments"),approve=permissions.includes("approve_research_instruments"),audit=permissions.includes("audit_research_history");
 if(!manage&&!approve&&!audit)return;
 document.getElementById("researchInstrumentWorkspace")?.remove();
 let host=null;
 if(!host){
  host=make("section",{id:"researchInstrumentWorkspace",class:"research-instrument-workspace"});
  host.append(make("h3",{},"Questionnaire builder and approval"));
  host.append(make("p",{class:"hint"},"Create versioned instruments only for approved projects. Chairperson approval is independent. Respondent answers cannot be entered here."));
  host.append(make("p",{class:"hint"},"Privacy safeguard: do not ask for names, phone numbers, email addresses or physical addresses. Free-text questions need additional privacy review."));
  const form=make("form",{id:"researchInstrumentForm",class:"research-study-form"});
  const addField=(label,name,type="text",required=true,max=2000)=>{const l=make("label",{},label);const input=make(type==="textarea"?"textarea":"input",{name,required:String(required),maxlength:String(max)});if(type!=="textarea")input.type=type;l.append(input);form.append(l);return input;};
  const study=make("select",{name:"study_id",required:"required"});const sl=make("label",{},"Approved research project");sl.append(study);form.append(sl);
  addField("Instrument code","instrument_code","text",true,40).pattern="[A-Z0-9][A-Z0-9_-]{2,39}";
  addField("Version","instrument_version","text",true,40);
  addField("Questionnaire title","title","text",true,160);
  addField("Purpose","purpose","textarea",true,2000);
  form.append(make("h4",{},"Question definitions"));
  const questions=make("div",{id:"researchInstrumentQuestions"});form.append(questions);
  const add=make("button",{type:"button",id:"researchInstrumentAddQuestion"},"Add question");form.append(add);
  form.append(make("button",{type:"submit",class:"primary"},"Save questionnaire draft"));
  host.append(form,make("p",{id:"researchInstrumentMessage",class:"notice",role:"status"}),make("h4",{},"Questionnaire register"),make("div",{id:"researchInstrumentList",class:"research-study-list"}));
  parent.append(host);
 }
 const form=host.querySelector("#researchInstrumentForm"),study=form.elements.namedItem("study_id"),questions=host.querySelector("#researchInstrumentQuestions"),message=host.querySelector("#researchInstrumentMessage"),list=host.querySelector("#researchInstrumentList");
 form.hidden=!manage;host.querySelector("#researchInstrumentAddQuestion").hidden=!manage;
 const say=(t,state="info")=>{message.textContent=t;message.dataset.state=state;};
 let studies=[];
 try{const res=await client.rpc("research_list_studies",{p_vdc_id:vdcId});if(res.error)throw res.error;studies=(res.data||[]).filter(x=>x.status==="approved");study.replaceChildren(make("option",{value:""},"Choose approved project"));for(const s of studies)study.append(make("option",{value:s.id},(s.study_code||"")+" · "+s.title));}
 catch{say("Approved project list unavailable. No instrument can be created.","warning");}
 function addQuestion(){
  if(questions.children.length>=100){say("Maximum 100 questions per version.","warning");return;}
  const box=make("fieldset",{class:"research-question-editor"});box.append(make("legend",{},"Question "+(questions.children.length+1)));
  const add=(label,name,type="text",max=300)=>{const l=make("label",{},label),x=make(type==="textarea"?"textarea":"input",{name,required:"required",maxlength:String(max)});if(type!=="textarea")x.type=type;l.append(x);box.append(l);return x;};
  add("Question wording","label","textarea",300);const id=add("Question ID (lowercase)","id","text",40);id.pattern="[a-z][a-z0-9_]{1,39}";
  const type=make("select",{name:"type"});for(const t of ["text","integer","decimal","boolean","single_choice","multi_choice","date"])type.append(make("option",{value:t},t));const tl=make("label",{},"Answer type");tl.append(type);box.append(tl);
  const req=make("input",{type:"checkbox",name:"required",checked:"checked"});const rl=make("label",{},"Required question (unless respondent declines)");rl.prepend(req);box.append(rl);
  const decline=make("input",{type:"checkbox",name:"allow_decline",checked:"checked"});const dl=make("label",{},"Allow respondent to skip or decline this question");dl.prepend(decline);box.append(dl);
  const addSelect=(label,name,choices,selected)=>{const l=make("label",{},label),x=make("select",{name});for(const [value,text] of choices)x.append(make("option",{value},text));x.value=selected;l.append(x);box.append(l);return x;};
  const storage=addSelect("Answer storage class","storage_class",[["protected_encrypted","Protected — encrypted respondent-level storage"],["aggregate_only","Aggregate-only — no respondent-level answer retained"]],"protected_encrypted");
  const sensitivity=addSelect("Sensitivity category","sensitivity_category",[["none","Not identified as sensitive"],["health","Health"],["financial","Financial"],["political","Political"],["legal","Legal"],["biometric","Biometric"],["location","Precise location"],["other_sensitive","Other sensitive information"]],"none");
  addSelect("Risk level","risk_level",[["low","Low"],["moderate","Moderate"],["high","High"]],"moderate");
  const sensitivityReason=add("Sensitivity justification (required for sensitive questions)","sensitivity_justification","textarea",500);sensitivityReason.required=false;
  const aggregateReason=add("Why is aggregate-only storage safe for this low-risk question?","aggregation_justification","textarea",500);aggregateReason.required=false;
  box.append(make("p",{class:"hint"},"Default is protected encrypted storage. Sensitive questions must be optional, allow decline, and include a justification. Aggregate-only is restricted to explicitly low-risk closed-choice or yes/no questions and requires a rationale; Chairperson approval covers the complete classification."));
  sensitivity.addEventListener("change",()=>{if(sensitivity.value!=="none"){req.checked=false;decline.checked=true;storage.value="protected_encrypted";}});
  storage.addEventListener("change",()=>{if(storage.value==="aggregate_only"&&sensitivity.value!=="none")storage.value="protected_encrypted";});
  const opts=add("Choice options (one per line)","options","textarea",3000);opts.required=false;opts.hidden=true;type.addEventListener("change",()=>opts.hidden=!["single_choice","multi_choice"].includes(type.value));
  const rm=make("button",{type:"button"},"Remove question");rm.addEventListener("click",()=>{box.remove();[...questions.children].forEach((q,i)=>q.querySelector("legend").textContent="Question "+(i+1));});box.append(rm);questions.append(box);
 }
 if(manage){if(!questions.children.length)addQuestion();host.querySelector("#researchInstrumentAddQuestion").onclick=addQuestion;}
 async function refresh(){
  list.replaceChildren();const res=await client.from("research_instruments").select("id,study_id,instrument_code,instrument_version,title,purpose,question_schema,status,created_by,approved_at,approval_note").eq("vdc_id",vdcId).order("created_at",{ascending:false});
  if(res.error){say("Questionnaire register could not be loaded.","warning");return;}
  const rows=res.data||[];if(!rows.length)list.append(make("p",{class:"hint"},"No questionnaire versions have been created."));
  for(const item of rows){
   const card=make("article",{class:"research-study-card"});card.append(make("h4",{},item.title),make("p",{class:"research-study-meta"},item.instrument_code+" · v"+item.instrument_version+" · "+item.status),make("p",{},item.purpose),make("p",{class:"research-study-meta"},(item.question_schema||[]).length+" questions"));
   const questionReview=make("ol",{class:"research-instrument-question-review"});for(const q of item.question_schema||[]){const detail=make("li",{},q.label+" · "+q.type+" · "+(q.required?"Required unless declined":"Optional")+" · "+(q.storage_class||"protected_encrypted")+" · sensitivity: "+(q.sensitivity_category||"none"));if(q.sensitivity_justification)detail.append(make("small",{},"Sensitivity rationale: "+q.sensitivity_justification));if(q.aggregation_justification)detail.append(make("small",{},"Aggregate-only rationale: "+q.aggregation_justification));if(Array.isArray(q.options)&&q.options.length)detail.append(make("small",{},"Options: "+q.options.join(", ")));questionReview.append(detail);}card.append(questionReview);
   if(item.approval_note)card.append(make("p",{},"Decision note: "+item.approval_note));
   if(manage&&item.created_by===userId&&item.status==="draft"){const b=make("button",{type:"button",class:"primary"},"Submit for approval");b.onclick=async()=>{b.disabled=true;const x=await client.rpc("research_submit_instrument",{p_vdc_id:vdcId,p_instrument_id:item.id});if(x.error){say("Submission failed. Check the draft and access.","error");b.disabled=false;return;}await refresh();say("Questionnaire submitted for independent Chairperson approval.","success");};card.append(b);}
   if(approve&&!manage&&item.status==="submitted"&&item.created_by!==userId){const note=make("textarea",{rows:"2",maxlength:"2000","aria-label":"Approval note or rejection reason"});note.placeholder="Rejection requires a written reason (at least 5 characters).";const yes=make("button",{type:"button",class:"primary"},"Approve questionnaire");yes.onclick=async()=>{yes.disabled=true;const x=await client.rpc("research_decide_instrument",{p_vdc_id:vdcId,p_instrument_id:item.id,p_decision:"approve",p_note:note.value.trim()||null});if(x.error){say("Approval not recorded; backend authority check failed.","error");yes.disabled=false;return;}await refresh();say("Questionnaire approved and decision logged.","success");};const no=make("button",{type:"button",class:"danger"},"Reject with reason");no.onclick=async()=>{if(note.value.trim().length<5){say("A written rejection reason of at least 5 characters is required.","warning");return;}no.disabled=true;const x=await client.rpc("research_decide_instrument",{p_vdc_id:vdcId,p_instrument_id:item.id,p_decision:"reject",p_note:note.value.trim()});if(x.error){say("Rejection not recorded. Check authority and status.","error");no.disabled=false;return;}await refresh();say("Questionnaire rejected; written reason retained.","success");};card.append(note,yes,no);}
   if(audit)card.append(make("small",{class:"research-study-meta"},"Auditor history view · read-only"));list.append(card);
  }
  if(audit&&!manage&&!approve)say("Auditor access is read-only.","success");
 }
 if(manage&&!form.dataset.bound){form.dataset.bound="true";form.addEventListener("submit",async e=>{e.preventDefault();const v=new FormData(form),schema=[...questions.children].map(q=>{const get=n=>q.querySelector('[name="'+n+'"]');const x={id:get("id").value.trim(),label:get("label").value.trim(),type:get("type").value,required:get("required").checked,allow_decline:get("allow_decline").checked,storage_class:get("storage_class").value,sensitivity_category:get("sensitivity_category").value,risk_level:get("risk_level").value,sensitivity_justification:get("sensitivity_justification").value.trim()||null,aggregation_justification:get("aggregation_justification").value.trim()||null};if(["single_choice","multi_choice"].includes(x.type))x.options=get("options").value.split("\n").map(z=>z.trim()).filter(Boolean);return x;});if(!study.value||!schema.length||schema.some(x=>x.label.length<3||x.label.length>300||!/^[a-z][a-z0-9_]{1,39}$/.test(x.id)||x.sensitivity_category!=="none"&&(x.required||!x.allow_decline||x.storage_class!=="protected_encrypted"||(x.sensitivity_justification||"").length<10)||x.storage_class==="aggregate_only"&&(!["boolean","single_choice","multi_choice"].includes(x.type)||x.sensitivity_category!=="none"||x.risk_level!=="low"||(x.aggregation_justification||"").length<10))||new Set(schema.map(x=>x.id)).size!==schema.length){say("Check privacy classification: sensitive questions must be optional, declinable and justified; aggregate-only requires low-risk closed-choice/boolean data and a written rationale.","warning");return;}const b=form.querySelector('[type="submit"]');b.disabled=true;say("Saving questionnaire draft...");try{const x=await client.rpc("research_create_instrument",{p_vdc_id:vdcId,p_study_id:study.value,p_code:String(v.get("instrument_code")).trim().toUpperCase(),p_version:String(v.get("instrument_version")).trim(),p_title:String(v.get("title")).trim(),p_purpose:String(v.get("purpose")).trim(),p_question_schema:schema});if(x.error){say("Draft not saved. Check required fields, approved project and version uniqueness.","error");return;}form.reset();questions.replaceChildren();addQuestion();await refresh();say("Questionnaire draft saved. Submit it when ready for independent approval.","success");}catch{say("Connection error prevented saving. Refresh before retrying.","error");}finally{b.disabled=false;}});}
 await refresh();
};
})();


// Delegated research administrative authority workspace.
// Delegation is a narrow administrative capability, not fieldwork or publication approval.
(function(){
 "use strict";
 const previous=window.initializeResearchModule;
 if(typeof previous!=="function"||window.__researchDelegatedAuthorityUiLoaded)return;
 window.__researchDelegatedAuthorityUiLoaded=true;
 const el=(tag,attrs={},value)=>{const n=document.createElement(tag);for(const [k,v] of Object.entries(attrs)){if(k==="class")n.className=v;else n.setAttribute(k,v);}if(value!==undefined)n.textContent=value;return n;};
 window.initializeResearchModule=async function(context={}){
  await previous(context);
  const client=context.supabaseClient,vdcId=context.vdcId,userId=context.user?.id;
  if(!client||!vdcId||!userId)return;
  let permissions=[];
  try{const p=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});if(p.error)return;permissions=(p.data||[]).map(x=>x.permission_code);}
  catch{return;}
  const canManage=permissions.includes("manage_delegations");
  const canAudit=permissions.includes("audit_research_history");
  // RLS permits a delegate to discover only their own authority. A delegate
  // need not receive manage_delegations or audit permissions to use it.
  const own=await client.from("research_governance_authorities")
   .select("id,vdc_id,granted_by,delegated_to,authority_reference,authority_basis,decision_scope,starts_on,ends_on,status,approved_by,approved_at,rejection_reason,revoked_by,revoked_at,revocation_reason,created_at")
   .eq("vdc_id",vdcId).order("created_at",{ascending:false});
  if(own.error)return;
  const isDelegate=(own.data||[]).some(x=>x.delegated_to===userId);
  if(!canManage&&!canAudit&&!isDelegate)return;
  const host=document.querySelector(canManage||canAudit?'[data-research-panel="governance"]':'[data-research-panel="overview"]');
  if(!host)return;
  if(isDelegate&&!canManage&&!canAudit){
   const navButton=document.getElementById("researchTab");
   if(navButton){navButton.hidden=false;const group=navButton.closest(".nav-group");if(group)group.hidden=false;}
  }
  host.querySelector("#researchDelegatedAuthorityWorkspace")?.remove();
  const section=el("section",{id:"researchDelegatedAuthorityWorkspace",class:"research-instrument-workspace"});
  section.append(el("h3",{},"Delegated administrative authority"));
  section.append(el("p",{class:"notice warning"},"This authority permits only the named officer to record administrative Research Governance decisions within the approved scope and dates. It does not approve projects or questionnaires, authorise fieldwork, or approve publication."));
  const message=el("p",{class:"notice",role:"status"},"Loading delegation register...");
  section.append(message);
  const form=el("form",{class:"research-study-form"});
  const field=(label,name,type="text",required=true,max=2000)=>{
   const wrap=el("label",{},label),input=el(type==="textarea"?"textarea":"input",{name,required:String(required),maxlength:String(max)});
   if(type!=="textarea")input.type=type;
   wrap.append(input);form.append(wrap);return input;
  };
  if(canManage){
   form.append(el("h4",{},"Propose a delegation"));
   field("Delegate's authenticated account UUID","delegate_user_id","text",true,36).pattern="^[0-9a-fA-F-]{36}$";
   field("Authority / resolution reference","authority_reference","text",true,200);
   field("Basis for delegation","authority_basis","textarea",true,2000);
   field("Exact permitted scope","decision_scope","textarea",true,2000);
   field("Starts on","starts_on","date",true,10);
   field("Ends on","ends_on","date",true,10);
   const submit=el("button",{type:"submit",class:"primary"},"Review and submit delegation");
   form.append(submit);
   const review=el("p",{class:"hint"},"Submission creates a pending proposal. A different authorised officer must approve it; neither proposer nor delegate can approve it.");
   form.append(review);
   form.addEventListener("submit",async e=>{
    e.preventDefault();const v=new FormData(form);
    const payload={p_vdc_id:vdcId,p_delegated_to:String(v.get("delegate_user_id")).trim(),p_authority_reference:String(v.get("authority_reference")).trim(),p_authority_basis:String(v.get("authority_basis")).trim(),p_decision_scope:String(v.get("decision_scope")).trim(),p_starts_on:String(v.get("starts_on")),p_ends_on:String(v.get("ends_on"))};
    if(payload.p_delegated_to===userId){message.textContent="You cannot delegate this authority to yourself.";message.dataset.state="warning";return;}
    if(payload.p_ends_on<payload.p_starts_on){message.textContent="The end date cannot be earlier than the start date.";message.dataset.state="warning";return;}
    if(!window.confirm("Submit this exact, limited authority for independent approval?"))return;
    submit.disabled=true;
    try{const r=await client.rpc("research_governance_authority_propose",payload);if(r.error){message.textContent="Delegation was not submitted. Verify the delegate account UUID, authority basis, dates and permission.";message.dataset.state="error";return;}form.reset();await refresh();message.textContent="Success: delegation proposal submitted for independent approval. No authority is active yet.";message.dataset.state="success";}
    catch{message.textContent="Submission could not be confirmed. Refresh the register before retrying.";message.dataset.state="error";}
    finally{submit.disabled=false;}
   });
  }
  section.append(form);
  const list=el("div",{class:"research-study-list"});
  section.append(el("h4",{},"Authority register"),list);
  const record=el("form",{class:"research-study-form"});
  const recordHeading=el("h4",{},"Record an administrative decision");
  const authority=el("select",{name:"authority_id",required:"required"});
  const title=el("input",{name:"title",required:"required",maxlength:"180"});
  const code=el("input",{name:"decision_code",required:"required",maxlength:"40"});
  const decision=el("textarea",{name:"decision_text",required:"required",maxlength:"10000"});
  const rationale=el("textarea",{name:"rationale",maxlength:"2000"});
  const evidence=el("textarea",{name:"evidence",maxlength:"4000"});
  const from=el("input",{name:"effective_from",type:"date"});
  const until=el("input",{name:"effective_until",type:"date"});
  for(const [label,input] of [["Your active authority",authority],["Decision code",code],["Title",title],["Decision text",decision],["Rationale (optional)",rationale],["Evidence references, one per line",evidence],["Effective from (optional)",from],["Effective until (optional)",until]]){const l=el("label",{},label);l.append(input);record.append(l);}
  const save=el("button",{type:"submit",class:"primary"},"Review and record decision");record.append(recordHeading,save);
  record.addEventListener("submit",async e=>{
   e.preventDefault();const v=new FormData(record),authId=String(v.get("authority_id")||"");
   const payload={p_vdc_id:vdcId,p_authority_id:authId,p_decision_code:String(v.get("decision_code")).trim().toUpperCase(),p_title:String(v.get("title")).trim(),p_decision_text:String(v.get("decision_text")).trim(),p_rationale:String(v.get("rationale")).trim()||null,p_evidence:String(v.get("evidence")).split("\n").map(x=>x.trim()).filter(Boolean),p_effective_from:String(v.get("effective_from"))||null,p_effective_until:String(v.get("effective_until"))||null};
   if(payload.p_effective_from&&payload.p_effective_until&&payload.p_effective_until<payload.p_effective_from){message.textContent="The effective-until date cannot be earlier than effective-from.";message.dataset.state="warning";return;}
   if(!window.confirm("Record this administrative decision under the selected approved authority? The entry and audit event will be retained."))return;
   save.disabled=true;
   try{const r=await client.rpc("research_governance_record_admin_decision_v2",payload);if(r.error){message.textContent="Decision was not recorded. The authority may be expired, revoked, out of scope or not assigned to this account.";message.dataset.state="error";return;}record.reset();await refresh();message.textContent="Success: administrative decision recorded and audit event retained.";message.dataset.state="success";}
   catch{message.textContent="The result could not be confirmed. Refresh the register before retrying.";message.dataset.state="error";}
   finally{save.disabled=false;}
  });
  record.hidden=true;
  section.append(record);
  host.append(section);
  async function refresh(){
   list.replaceChildren();authority.replaceChildren(el("option",{value:""},"Choose your active authority"));
   const q=await client.from("research_governance_authorities").select("id,vdc_id,granted_by,delegated_to,authority_reference,authority_basis,decision_scope,starts_on,ends_on,status,approved_by,approved_at,rejection_reason,revoked_by,revoked_at,revocation_reason,created_at").eq("vdc_id",vdcId).order("created_at",{ascending:false});
   if(q.error){message.textContent="Authority register could not be loaded. Check delegation or audit access.";message.dataset.state="warning";return;}
   const rows=q.data||[];
   if(!rows.length)list.append(el("p",{class:"hint"},"No delegation proposals or active authorities exist."));
   for(const item of rows){
    const card=el("article",{class:"research-study-card"});
    card.append(el("h4",{},item.authority_reference),el("p",{class:"research-study-meta"},item.status+" · "+item.starts_on+" to "+item.ends_on),el("p",{},"Delegate account: "+item.delegated_to),el("p",{},"Basis: "+item.authority_basis),el("p",{},"Permitted scope: "+item.decision_scope));
    if(item.rejection_reason)card.append(el("p",{},"Rejection reason: "+item.rejection_reason));
    if(item.revocation_reason)card.append(el("p",{},"Revocation reason: "+item.revocation_reason));
    if(item.status==="pending_approval"&&canManage&&item.granted_by!==userId&&item.delegated_to!==userId){
     const reason=el("textarea",{maxlength:"2000",rows:"2",placeholder:"Required written reason if rejecting"});
     const approve=el("button",{type:"button",class:"primary"},"Approve delegation");
     approve.onclick=()=>decide(item,true,null,approve);
     const reject=el("button",{type:"button",class:"danger"},"Reject delegation");
     reject.onclick=()=>{if(reason.value.trim().length<5){message.textContent="Enter a written rejection reason of at least 5 characters.";message.dataset.state="warning";return;}decide(item,false,reason.value.trim(),reject);};
     card.append(reason,approve,reject);
    }
    if(item.status==="active"&&item.delegated_to===userId){const opt=el("option",{value:item.id},item.authority_reference+" · active until "+item.ends_on);authority.append(opt);}
    if(item.status==="active"&&canManage){
     const revoke=el("button",{type:"button",class:"danger"},"Revoke authority");
     revoke.onclick=async()=>{const why=window.prompt("Enter the written reason for revocation (at least 5 characters).");if(why===null)return;if(why.trim().length<5){message.textContent="A written revocation reason of at least 5 characters is required.";message.dataset.state="warning";return;}if(!window.confirm("Revoke this active authority now?"))return;revoke.disabled=true;const x=await client.rpc("research_governance_authority_revoke",{p_vdc_id:vdcId,p_authority_id:item.id,p_reason:why.trim()});if(x.error){message.textContent="Revocation was not recorded. Check authority and status.";message.dataset.state="error";revoke.disabled=false;return;}await refresh();message.textContent="Success: authority revoked; further use is blocked and the event retained.";message.dataset.state="success";};
     card.append(revoke);
    }
    list.append(card);
   }
   if(rows.some(x=>x.delegated_to===userId&&x.status==="active"&&x.starts_on<=new Date().toISOString().slice(0,10)&&x.ends_on>=new Date().toISOString().slice(0,10)))record.hidden=false;
   else record.hidden=true;
   if(!rows.length||!canManage)message.textContent=canAudit?"Read-only authority and audit visibility is active.":"Delegation register loaded.";
   else message.textContent="Authority register loaded. Pending proposals require an independent approver; active scope and dates are enforced by the database.";
   message.dataset.state="success";
  }
  async function decide(item,approve,reason,button){
   if(!window.confirm(approve?"Approve this delegation independently?":"Reject this delegation and retain the written reason?"))return;
   button.disabled=true;
   const x=await client.rpc("research_governance_authority_decide",{p_vdc_id:vdcId,p_authority_id:item.id,p_approve:approve,p_reason:reason});
   if(x.error){message.textContent="Decision not recorded. The proposer and delegate cannot approve this authority.";message.dataset.state="error";button.disabled=false;return;}
   await refresh();message.textContent=approve?"Success: delegation independently approved and active within its dates.":"Success: delegation rejected and reason retained.";message.dataset.state="success";
  }
  await refresh();
 };
})();

// Statistical Indicator Catalogue UI extension.
// It uses the existing VDC permission registry and database RPCs; no client-side writes.
(function () {
  "use strict";
  const previousInitialize = window.initializeResearchModule;
  if (typeof previousInitialize !== "function" || window.__researchIndicatorCatalogueLoaded) return;
  window.__researchIndicatorCatalogueLoaded = true;

  function el(tag, text, className) {
    const node = document.createElement(tag);
    if (text !== undefined && text !== null) node.textContent = text;
    if (className) node.className = className;
    return node;
  }
  function setMessage(node, text, state) {
    if (!node) return;
    node.textContent = text;
    node.dataset.state = state || "info";
  }
  function qualityPolicyError(policy) {
    if (!policy || typeof policy !== "object" || Array.isArray(policy)) {
      return "Quality policy must be a JSON object.";
    }
    const required = [
      "maximum_invalid_rate", "maximum_missing_rate", "minimum_valid_count",
      "minimum_valid_denominator", "policy_version"
    ];
    const keys = Object.keys(policy).sort();
    if (keys.length !== required.length || keys.some((key, index) => key !== required[index])) {
      return "Use exactly the five required research-quality-v1 policy fields.";
    }
    if (policy.policy_version !== "research-quality-v1") {
      return "Unsupported quality policy version. Use research-quality-v1.";
    }
    for (const field of ["minimum_valid_count", "minimum_valid_denominator"]) {
      if (!Number.isSafeInteger(policy[field]) || policy[field] < 5 || policy[field] > 2147483647) {
        return field + " must be a whole number of at least five.";
      }
    }
    for (const field of ["maximum_missing_rate", "maximum_invalid_rate"]) {
      if (typeof policy[field] !== "number" || !Number.isFinite(policy[field])
        || policy[field] < 0 || policy[field] > 1) {
        return field + " must be a number between zero and one.";
      }
    }
    return null;
  }

  function parseJsonField(form, name, expectedType) {
    const raw = String(new FormData(form).get(name) || "").trim();
    const value = JSON.parse(raw);
    if (value === null || typeof value !== "object" || Array.isArray(value) !== (expectedType === "array")) {
      throw new Error(name + " must be a JSON " + expectedType + ".");
    }
    return value;
  }

  let initializationGeneration = 0;
  let activeIndicatorContextKey = null;

  async function initialise(context) {
    const panel = document.getElementById("research");
    const nav = panel?.querySelector(".research-subnav");
    const tab = nav?.querySelector('[data-research-page="indicators"]');
    const page = panel?.querySelector('[data-research-panel="indicators"]');
    if (!panel || !page) return;

    // Abort the previous session before validating the replacement context.
    // A sign-out or expired session has no user/VDC values, but must still
    // detach old handlers and clear any data already rendered for that session.
    page.__indicatorAbortController?.abort();
    if (!nav || !tab || !context?.supabaseClient || !context?.vdcId || !context?.user?.id) {
      if (tab) tab.hidden = true;
      page.hidden = true;
      const staleList = document.getElementById("researchIndicatorList");
      if (staleList) staleList.replaceChildren();
      const staleWorkspace = document.getElementById("researchIndicatorsWorkspace");
      if (staleWorkspace) staleWorkspace.hidden = true;
      return;
    }

    const controller = new AbortController();
    page.__indicatorAbortController = controller;
    const client = context.supabaseClient;
    const vdcId = context.vdcId;
    const userId = context.user.id;
    function indicatorRpc(name, args) {
      const request = client.rpc(name, args);
      return typeof request?.abortSignal === "function" ? request.abortSignal(controller.signal) : request;
    }
    async function safeIndicatorRpc(name, args) {
      try { return await indicatorRpc(name, args); }
      catch { return { data: null, error: { message: "The indicator request could not be completed." } }; }
    }
    let permissions = [];
    try {
      const result = await indicatorRpc("get_my_vdc_permissions", { target_vdc_id: vdcId });
      if (!result.error && Array.isArray(result.data)) permissions = result.data.map(x => x.permission_code);
    } catch { /* Server RPCs remain authoritative for every operation. */ }

    if (controller.signal.aborted) return;
    const canManage = permissions.includes("manage_research_indicators");
    const canReview = permissions.includes("review_research_indicators") && !canManage;
    const canAudit = permissions.includes("audit_research_history");
    const canView = canManage || canReview || canAudit;
    tab.hidden = !canView;
    if (!canView) {
      page.hidden = true;
      const staleList = document.getElementById("researchIndicatorList");
      if (staleList) staleList.replaceChildren();
      const staleWorkspace = document.getElementById("researchIndicatorsWorkspace");
      const staleLocked = document.getElementById("researchIndicatorsLocked");
      if (staleWorkspace) staleWorkspace.hidden = true;
      if (staleLocked) staleLocked.hidden = false;
      return;
    }

    const message = document.getElementById("researchIndicatorsStatus");
    const workspace = document.getElementById("researchIndicatorsWorkspace");
    const locked = document.getElementById("researchIndicatorsLocked");
    const createForm = document.getElementById("researchIndicatorCreateForm");
    const bindingForm = document.getElementById("researchIndicatorBindingForm");
    const list = document.getElementById("researchIndicatorList");
    if (workspace) workspace.hidden = false;
    if (locked) locked.hidden = true;
    if (createForm) createForm.hidden = !canManage;
    if (bindingForm) bindingForm.hidden = !canManage;
    if (list) list.replaceChildren();

    // The catalogue tab is outside the original page allow-list. Handle its navigation
    // in capture phase so the older page switcher cannot immediately hide it.
    if (tab.dataset.indicatorBound !== "true") {
      tab.dataset.indicatorBound = "true";
      tab.addEventListener("click", event => {
        event.preventDefault();
        event.stopImmediatePropagation();
        panel.querySelectorAll("[data-research-page]").forEach(button => {
          const active = button === tab;
          button.classList.toggle("active", active);
          button.setAttribute("aria-selected", String(active));
        });
        panel.querySelectorAll("[data-research-panel]").forEach(section => {
          section.hidden = section !== page;
        });
        page.hidden = false;
      }, true);
    }

    let approvedInstruments = [];
    async function load() {
      setMessage(message, "Loading VDC indicator definitions and versions...", "info");
      let results;
      try {
        results = await Promise.all([
        client.from("research_indicator_definitions")
          .select("id,indicator_code,created_by,created_at,retired_at")
          .eq("vdc_id", vdcId).order("created_at", { ascending: false }).abortSignal(controller.signal),
        client.from("research_indicator_versions")
          .select("id,vdc_id,indicator_id,version_no,title,domain_code,definition_text,unit_code,numerator_definition,denominator_definition,population_definition,reference_period,geography_level,disaggregation_schema,missing_value_rules,quality_rules,disclosure_rules,methodology_ref,formula_spec,definition_digest,status,created_by,submitted_at,reviewed_by,reviewed_at,review_note,supersedes_version_id,created_at")
          .eq("vdc_id", vdcId).order("created_at", { ascending: false }).abortSignal(controller.signal),
        client.from("research_indicator_source_bindings")
          .select("id,vdc_id,indicator_version_id,instrument_id,study_id,instrument_version,instrument_digest,question_id,source_role")
          .eq("vdc_id", vdcId).abortSignal(controller.signal),
        canAudit ? client.from("research_indicator_events")
          .select("id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data,occurred_at,validation_run_id")
          .eq("vdc_id", vdcId).order("occurred_at", { ascending: false }).limit(100).abortSignal(controller.signal)
          : Promise.resolve({ data: [], error: null }),
        client.from("research_indicator_validation_runs")
          .select("id,vdc_id,indicator_id,indicator_version_id,actor_user_id,candidate_digest,validator_version,rule_set_version,rule_set_digest,status,blocking_count,warning_count,findings,created_at")
          .eq("vdc_id", vdcId).order("created_at", { ascending: false }).limit(100).abortSignal(controller.signal)
        ]);
      } catch {
        if (!controller.signal.aborted) setMessage(message, "The indicator register could not be reached. Check your connection, then refresh before retrying.", "error");
        return;
      }
      if (controller.signal.aborted) return;
      const [definitionsResult, versionsResult, sourcesResult, eventsResult, validationRunsResult] = results;
      if (definitionsResult.error || versionsResult.error || sourcesResult.error) {
        setMessage(message, "The indicator register could not be verified. No action is enabled; check VDC permissions and migration status.", "error");
        return;
      }
      const definitions = definitionsResult.data || [];
      const versions = versionsResult.data || [];
      const sources = sourcesResult.data || [];
      const events = eventsResult.error ? [] : (eventsResult.data || []);
      const validationRuns = validationRunsResult.error ? [] : (validationRunsResult.data || []);
      const auditList = document.getElementById("researchIndicatorAuditList");
      const auditSection = document.getElementById("researchIndicatorAuditSection");
      if (auditSection) auditSection.hidden = !canAudit;
      if (canManage) {
        const instrumentsResult = await client.from("research_instruments")
          .select("id,study_id,instrument_code,instrument_version,title,content_digest,question_schema")
          .eq("vdc_id", vdcId).eq("status", "approved").order("created_at", { ascending: false}).abortSignal(controller.signal);
        if (instrumentsResult.error) {
          setMessage(message, "Approved questionnaires could not be loaded. Drafts can be reviewed, but source binding is unavailable.", "warning");
          approvedInstruments = [];
        } else approvedInstruments = instrumentsResult.data || [];
      }
      // The approved-questionnaire read is a separate await after the parallel
      // catalogue reads. Recheck the session before touching any shared UI.
      if (controller.signal.aborted) return;

      const versionSelect = bindingForm?.elements.namedItem("indicator_version_id");
      const instrumentSelect = bindingForm?.elements.namedItem("instrument_id");
      const selectedVersionId = versionSelect?.value || "";
      const selectedInstrumentId = instrumentSelect?.value || "";
      if (versionSelect) {
        versionSelect.replaceChildren(el("option", "Select draft indicator"));
        versions.filter(v => v.status === "draft").forEach(v => {
          const option = el("option", v.title + " · v" + v.version_no);
          option.value = v.id;
          versionSelect.append(option);
        });
        if (versions.some(v => v.id === selectedVersionId && v.status === "draft")) versionSelect.value = selectedVersionId;
      }
      if (instrumentSelect) {
        instrumentSelect.replaceChildren(el("option", "Select approved questionnaire"));
        approvedInstruments.forEach(item => {
          const option = el("option", item.instrument_code + " · " + item.instrument_version + " · " + item.title);
          option.value = item.id;
          instrumentSelect.append(option);
        });
        if (approvedInstruments.some(v => v.id === selectedInstrumentId)) instrumentSelect.value = selectedInstrumentId;
      }

      list.replaceChildren();
      const qualitySummary = document.getElementById("researchIndicatorQualitySummary");
      if (qualitySummary) {
        qualitySummary.replaceChildren();
        qualitySummary.append(el("h3", "Metadata quality overview"));
        if (validationRunsResult.error) {
          qualitySummary.append(el("p", "Validation history is unavailable under the current permissions or migration state. Counts are not estimated.", "hint"));
        } else {
          const passedRuns=validationRuns.filter(run=>run.status==="passed").length;
          const blockedRuns=validationRuns.filter(run=>run.status==="blocked").length;
          const warnings=validationRuns.reduce((total,run)=>total+Number(run.warning_count||0),0);
          const blocking=validationRuns.reduce((total,run)=>total+Number(run.blocking_count||0),0);
          const metrics=el("div",undefined,"research-quality-metrics");
          metrics.append(
            el("p", "Validation attempts: "+validationRuns.length),
            el("p", "Passed: "+passedRuns),
            el("p", "Blocked: "+blockedRuns),
            el("p", "Warnings recorded: "+warnings),
            el("p", "Blocking findings recorded: "+blocking)
          );
          const ruleCounts=new Map();
          validationRuns.forEach(run=>{
            (Array.isArray(run.findings)?run.findings:[]).forEach(finding=>{
              const code=String(finding.code||"unspecified_finding");
              const current=ruleCounts.get(code)||{code,total:0,block:0,warn:0};
              current.total+=1;
              if(finding.severity==="block")current.block+=1;
              else if(finding.severity==="warn"||finding.severity==="warning")current.warn+=1;
              ruleCounts.set(code,current);
            });
          });
          const ruleHeading=el("h4","Most frequent recorded metadata findings");
          const ruleList=el("ul");
          [...ruleCounts.values()].sort((a,b)=>b.total-a.total||a.code.localeCompare(b.code)).slice(0,8).forEach(item=>{
            ruleList.append(el("li",item.code+" · "+item.total+" occurrence(s) · "+item.block+" blocking · "+item.warn+" warning(s)"));
          });
          if(!ruleCounts.size)ruleList.append(el("li","No individual metadata findings recorded in this history window."));
          const ruleDimensions={
            formula_operation_unsupported:"methodology",
            ratio_denominator_missing:"methodology",
            missing_states_not_distinct:"missingness",
            quality_rules_missing:"validity",
            small_cell_suppression_missing:"disclosure",
            small_cell_threshold_invalid:"disclosure",
            disaggregation_identifier_invalid:"disaggregation",
            disaggregation_identifier_duplicated:"disaggregation",
            numerator_source_missing:"source_lineage",
            denominator_source_missing:"source_lineage",
            source_binding_missing:"source_lineage",
            source_lineage_invalid:"source_lineage"
          };
          const dimensionCounts=new Map();
          ruleCounts.forEach(item=>{
            const dimension=ruleDimensions[item.code]||"unclassified";
            const current=dimensionCounts.get(dimension)||{dimension,total:0,block:0,warn:0,codes:[]};
            current.total+=item.total;
            current.block+=item.block;
            current.warn+=item.warn;
            current.codes.push(item.code);
            dimensionCounts.set(dimension,current);
          });
          const dimensionHeading=el("h4","Findings by quality dimension");
          const dimensionList=el("ul");
          [...dimensionCounts.values()].sort((a,b)=>b.total-a.total||a.dimension.localeCompare(b.dimension)).forEach(item=>{
            dimensionList.append(el("li",item.dimension.replaceAll("_"," ")+" · "+item.total+" occurrence(s) · "+item.block+" blocking · "+item.warn+" warning(s) · rules: "+item.codes.sort().join(", ")));
          });
          if(!dimensionCounts.size)dimensionList.append(el("li","No dimension-level findings recorded in this history window."));
          qualitySummary.append(metrics,ruleHeading,ruleList,dimensionHeading,dimensionList,el("small","Based on the latest "+validationRuns.length+" accessible validation runs (maximum 100); these are attempt counts, not unique indicators or a publication-readiness score. Finding counts are occurrences, not unique indicators. Dimensions use the immutable metadata-rules-v1 taxonomy; unknown rule codes are shown as unclassified."));
        }
      }
      if (!definitions.length) list.append(el("p", "No indicator definitions have been created for this VDC.", "hint"));
      for (const definition of definitions) {
        const card = el("article", undefined, "research-study-card");
        card.append(el("h4", definition.indicator_code));
        const ownVersions = versions.filter(v => v.indicator_id === definition.id);
        if (!ownVersions.length) card.append(el("p", "No versions recorded."));
        for (const version of ownVersions) {
          const sourceRows = sources.filter(s => s.indicator_version_id === version.id);
          const block = el("div");
          block.append(el("p", version.title + " · version " + version.version_no + " · " + version.status, "research-study-meta"));
          block.append(el("p", version.definition_text));
          block.append(el("small", "Unit: " + version.unit_code + " · Geography: " + version.geography_level + " · Period: " + version.reference_period));
          if (version.definition_digest) block.append(el("small", "Definition SHA-256: " + version.definition_digest));
          const sourceList = el("ul");
          if (sourceRows.length) sourceRows.forEach(s => {
            const item = el("li", s.question_id + " · " + s.source_role + " · instrument " + s.instrument_version);
            if (canManage && version.status === "draft") {
              const unbind = el("button", "Remove binding", "danger");
              unbind.type = "button";
              unbind.addEventListener("click", async () => {
                if (!window.confirm("Remove this source binding from the draft? The removal will be recorded in the audit history.")) return;
                unbind.disabled = true;
                const result = await safeIndicatorRpc("research_indicator_unbind_source", { p_vdc_id: vdcId, p_source_binding_id: s.id });
                if (controller.signal.aborted) return;
                if (result.error) setMessage(message, "Source binding was not removed. Only draft bindings can be changed.", "error");
                else { await load(); if (controller.signal.aborted) return; setMessage(message, "Success: source binding removed and audit event recorded.", "success"); }
                unbind.disabled = false;
              }, { signal: controller.signal });
              item.append(" ", unbind);
            }
            sourceList.append(item);
          });
          else sourceList.append(el("li", "No source questions bound."));
          block.append(sourceList);

          const versionRuns=validationRuns.filter(run=>run.indicator_version_id===version.id);
          const validationHistory=el("div",undefined,"research-locked-note");
          validationHistory.append(el("strong","Metadata validation history"));
          if (validationRunsResult.error) validationHistory.append(el("p","Validation history is unavailable. Check the audit/read permission and database migration status."));
          else if (!versionRuns.length) validationHistory.append(el("p","No validation runs recorded for this version."));
          else {
            const historyItems=el("ul");
            versionRuns.slice(0,5).forEach(run=>{
              const item=el("li");
              const details=el("details");
              const summary=el("summary",run.status+" · "+new Date(run.created_at).toLocaleString()
                +" · "+run.blocking_count+" blocking · "+run.warning_count+" warnings");
              details.append(summary);
              details.append(el("small","Validator "+run.validator_version+" · rule set "+(run.rule_set_version||"not recorded")+" · rule digest "+(run.rule_set_digest||"unavailable").slice(0,12)+" · candidate digest "+run.candidate_digest.slice(0,12)));
              const findings=Array.isArray(run.findings)?run.findings:[];
              if (findings.length) {
                const findingList=el("ul");
                findings.forEach(finding=>{
                  findingList.append(el("li",(finding.severity||"finding").toUpperCase()+" · "+(finding.message||finding.code||"Unspecified finding")));
                });
                details.append(findingList);
              } else details.append(el("p","No individual findings were recorded."));
              item.append(details);
              historyItems.append(item);
            });
            validationHistory.append(historyItems);
          }
          block.append(validationHistory);

          if (canManage && version.status === "draft") {
            const edit = el("button", "Edit draft details", "secondary");
            edit.type = "button";
            edit.addEventListener("click", () => {
              const fields = ["title","domain_code","definition_text","unit_code","numerator_definition","denominator_definition","population_definition","reference_period","geography_level","disaggregation_schema","missing_value_rules","quality_rules","disclosure_rules","methodology_ref","formula_spec"];
              const values = {
                title:version.title,domain_code:version.domain_code,definition_text:version.definition_text,unit_code:version.unit_code,
                numerator_definition:version.numerator_definition,denominator_definition:version.denominator_definition || "",
                population_definition:version.population_definition,reference_period:version.reference_period,geography_level:version.geography_level,
                disaggregation_schema:JSON.stringify(version.disaggregation_schema || []),
                missing_value_rules:JSON.stringify(version.missing_value_rules || {}),
                quality_rules:JSON.stringify(version.quality_rules || {}),
                disclosure_rules:JSON.stringify(version.disclosure_rules || {}),
                methodology_ref:version.methodology_ref || "",formula_spec:JSON.stringify(version.formula_spec || {})
              };
              fields.forEach(name => { const input=createForm.elements.namedItem(name); if(input) input.value=values[name]; });
              createForm.elements.namedItem("indicator_code").value=definition.indicator_code;
              createForm.elements.namedItem("indicator_code").disabled=true;
              createForm.elements.namedItem("version_id").value=version.id;
              createForm.querySelector("h4").textContent="Edit indicator draft";
              createForm.querySelector('button[type="submit"]').textContent="Save draft changes";
              createForm.scrollIntoView({behavior:"smooth",block:"start"});
              setMessage(message,"Editing draft version "+version.version_no+". Changes remain a draft until separately submitted.","info");
            }, { signal: controller.signal });
            block.append(edit);
          }
          if ((canManage && version.status === "draft") || (canReview && version.status === "submitted")) {
            const validate = el("button", "Run metadata quality checks", "secondary");
            validate.type = "button";
            const validationBox = el("div", undefined, "research-locked-note");
            validationBox.hidden = true;
            validate.addEventListener("click", async () => {
              validate.disabled = true;
              validationBox.replaceChildren(el("p","Running deterministic metadata and source-lineage checks..."));
              validationBox.hidden = false;
              const result = await safeIndicatorRpc("research_indicator_validate_draft", { p_vdc_id:vdcId, p_version_id:version.id });
              if (controller.signal.aborted) return;
              validationBox.replaceChildren();
              if (result.error || !result.data) {
                validationBox.append(el("p","Validation unavailable. No submission or approval should proceed until the database check succeeds."));
                setMessage(message,"Metadata validation could not be completed. Check the VDC permission and migration status.","error");
              } else {
                if (result.data.validation_run_id) validationBox.append(el("small","Saved to immutable validation history: "+result.data.validation_run_id));
                if (result.data.rule_set_version && result.data.rule_set_digest) validationBox.append(el("small","Rule set "+result.data.rule_set_version+" · SHA-256 "+result.data.rule_set_digest));
                const findings = Array.isArray(result.data.findings) ? result.data.findings : [];
                if (result.data.valid === true) {
                  validationBox.append(el("strong","Passed: metadata checks completed."));
                  if (result.data.warning_count) validationBox.append(el("p",result.data.warning_count+" warning(s) require authorised review."));
                  else validationBox.append(el("p","No blocking findings were returned. This is not indicator approval or publication endorsement."));
                  setMessage(message,"Metadata quality checks passed for this exact version.","success");
                } else {
                  validationBox.append(el("strong","Blocked: correct the following metadata issues."));
                  const findingsList=el("ul");
                  findings.filter(item=>item.severity==="block").forEach(item=>findingsList.append(el("li",item.message || item.code)));
                  validationBox.append(findingsList);
                  setMessage(message,"Metadata quality checks found blocking issues. Correct the draft before submission.","error");
                }
              }
              validate.disabled = false;
            }, { signal: controller.signal });
            block.append(validate,validationBox);
          }

          if (canManage && version.status === "draft") {
            const submit = el("button", "Submit for independent review", "primary");
            submit.type = "button";
            submit.addEventListener("click", async () => {
              if (sourceRows.length === 0 || !sourceRows.some(s => s.source_role === "numerator")
                || (version.denominator_definition && !sourceRows.some(s => s.source_role === "denominator"))) {
                setMessage(message, "Bind the required numerator and denominator questions before submission.", "warning");
                return;
              }
              const policyError = qualityPolicyError(version.quality_rules);
              if (policyError) {
                setMessage(message, "Submission blocked: " + policyError, "warning");
                return;
              }
              submit.disabled = true;
              setMessage(message,"Running metadata and source-lineage quality checks...", "info");
              const validation = await safeIndicatorRpc("research_indicator_validate_draft", { p_vdc_id:vdcId, p_version_id:version.id });
              if (controller.signal.aborted) return;
              if (validation.error || !validation.data) {
                setMessage(message,"Quality validation could not be completed. Submission is blocked until the database validation service is available.","error");
                submit.disabled = false;
                return;
              }
              const findings = Array.isArray(validation.data.findings) ? validation.data.findings : [];
              if (validation.data.valid !== true) {
                const reasons = findings.filter(item=>item.severity==="block").map(item=>item.message).filter(Boolean);
                setMessage(message,"Submission blocked by metadata validation: "+(reasons.join(" ") || "Correct the reported definition and source issues."),"error");
                submit.disabled = false;
                return;
              }
              if (!window.confirm("Metadata validation passed. Submit this indicator version for independent technical/statistical review? The version and source bindings will become immutable.")) {
                submit.disabled = false;
                return;
              }
              const result = await safeIndicatorRpc("research_indicator_submit", { p_vdc_id: vdcId, p_version_id: version.id });
              if (controller.signal.aborted) return;
              if (result.error) setMessage(message, "Submission failed. The database rechecks all metadata and source-lineage rules before freezing the version.", "error");
              else { await load(); if (controller.signal.aborted) return; setMessage(message, "Success: metadata validation passed; indicator version submitted and frozen for independent review.", "success"); }
              submit.disabled = false;
            }, { signal: controller.signal });
            block.append(submit);
          }
          if (canReview && version.status === "submitted" && version.created_by !== userId) {
            const approve = el("button", "Approve version", "primary");
            approve.type = "button";
            approve.addEventListener("click", async () => {
              if (!window.confirm("Approve this indicator definition after independent technical review?")) return;
              approve.disabled = true;
              const result = await safeIndicatorRpc("research_indicator_decide", { p_vdc_id: vdcId, p_version_id: version.id, p_decision: "approve", p_note: "Independent technical/statistical review recorded." });
              if (controller.signal.aborted) return;
              if (result.error) setMessage(message, "Approval failed. This account may not be an independent reviewer for this VDC.", "error");
              else { await load(); if (controller.signal.aborted) return; setMessage(message, "Success: indicator version approved. Publication and calculation remain disabled.", "success"); }
              approve.disabled = false;
            }, { signal: controller.signal });
            const reject = el("button", "Reject with written reason", "danger");
            reject.type = "button";
            reject.addEventListener("click", async () => {
              const reason = window.prompt("Enter the written rejection reason (5–2,000 characters).");
              if (reason === null) return;
              if (reason.trim().length < 5 || reason.trim().length > 2000) {
                setMessage(message, "A written reason of 5–2,000 characters is required.", "warning"); return;
              }
              if (!window.confirm("Record this rejection and retain its written reason?")) return;
              reject.disabled = true;
              const result = await safeIndicatorRpc("research_indicator_decide", { p_vdc_id: vdcId, p_version_id: version.id, p_decision: "reject", p_note: reason.trim() });
              if (controller.signal.aborted) return;
              if (result.error) setMessage(message, "Rejection failed. Confirm independent reviewer authority.", "error");
              else { await load(); if (controller.signal.aborted) return; setMessage(message, "Success: rejection and reason recorded in the indicator history.", "success"); }
              reject.disabled = false;
            }, { signal: controller.signal });
            block.append(approve, reject);
          }
          if (canManage && ["approved","rejected"].includes(version.status)) {
            const revise = el("button", "Create next version", "secondary");
            revise.type = "button";
            revise.addEventListener("click", async () => {
              if (!window.confirm("Create a new draft version? Previous approved/rejected versions remain unchanged; source bindings must be added again.")) return;
              revise.disabled = true;
              const result = await safeIndicatorRpc("research_indicator_create_revision", { p_vdc_id: vdcId, p_source_version_id: version.id });
              if (controller.signal.aborted) return;
              if (result.error) setMessage(message, "Revision could not be created. Check indicator status and permission.", "error");
              else { await load(); if (controller.signal.aborted) return; setMessage(message, "Success: new draft version created with supersession history. Rebind and verify its source questions.", "success"); }
              revise.disabled = false;
            }, { signal: controller.signal });
          }
          if (canReview && version.status === "approved") {
            const retire = el("button", "Retire approved version", "danger");
            retire.type = "button";
            retire.addEventListener("click", async () => {
              const reason = window.prompt("Enter a written retirement reason (5–2,000 characters).");
              if (reason === null) return;
              if (reason.trim().length < 5 || reason.trim().length > 2000) { setMessage(message, "A written retirement reason is required.", "warning"); return; }
              if (!window.confirm("Retire this approved indicator version?")) return;
              retire.disabled = true;
              const result = await safeIndicatorRpc("research_indicator_retire", { p_vdc_id: vdcId, p_version_id: version.id, p_note: reason.trim() });
              if (controller.signal.aborted) return;
              if (result.error) setMessage(message, "Retirement failed. Confirm independent review authority.", "error");
              else { await load(); if (controller.signal.aborted) return; setMessage(message, "Success: indicator version retired and history retained.", "success"); }
              retire.disabled = false;
            }, { signal: controller.signal });
          }
          card.append(block);
        }
        list.append(card);
      }
      if (auditList) {
        auditList.replaceChildren();
        if (!canAudit) auditList.hidden = true;
        else {
          auditList.hidden = false;
          const visibleEvents = events.slice(0,100);
          if (!visibleEvents.length) auditList.append(el("p","No indicator audit events are recorded yet.","hint"));
          visibleEvents.forEach(item => {
            const row=el("article",undefined,"research-study-card");
            row.append(el("strong",item.event_type.replaceAll("_"," ")));
            row.append(el("small",new Date(item.occurred_at).toLocaleString()));
            row.append(el("p","Version: "+(item.indicator_version_id || "Definition-level event")+" · Actor: "+item.actor_user_id));
            const details=item.event_data && Object.keys(item.event_data).length ? JSON.stringify(item.event_data) : "";
            if(details) row.append(el("small",details));
            auditList.append(row);
          });
          if(eventsResult.error) setMessage(message,"Register loaded, but audit history could not be retrieved. Check audit-history permission.","warning");
        }
      }
      setMessage(message, validationRunsResult.error
        ? "Indicator register loaded, but validation history could not be retrieved."
        : canManage
          ? "Indicator register loaded. Draft editing and source management are enabled; independent review requires a separate permission."
          : canReview ? "Read and independently review submitted indicator definitions. Your own submissions cannot be approved."
          : "Read-only indicator register access is active.", validationRunsResult.error ? "warning" : "success");
    }

    if (createForm && canManage) {
      createForm.addEventListener("submit", async event => {
        event.preventDefault();
        const button = createForm.querySelector('button[type="submit"]');
        const value = name => String(new FormData(createForm).get(name) || "").trim();
        let disaggregation, missing, quality, disclosure, formula;
        try {
          disaggregation = parseJsonField(createForm, "disaggregation_schema", "array");
          missing = parseJsonField(createForm, "missing_value_rules", "object");
          quality = parseJsonField(createForm, "quality_rules", "object");
          disclosure = parseJsonField(createForm, "disclosure_rules", "object");
          formula = parseJsonField(createForm, "formula_spec", "object");
        } catch (error) { setMessage(message, error.message, "warning"); return; }
        const fields = {
          p_vdc_id:vdcId,p_title:value("title"),p_domain_code:value("domain_code"),
          p_definition_text:value("definition_text"),p_unit_code:value("unit_code"),
          p_numerator_definition:value("numerator_definition"),p_denominator_definition:value("denominator_definition") || null,
          p_population_definition:value("population_definition"),p_reference_period:value("reference_period"),
          p_geography_level:value("geography_level"),p_disaggregation_schema:disaggregation,
          p_missing_value_rules:missing,p_quality_rules:quality,p_disclosure_rules:disclosure,
          p_methodology_ref:value("methodology_ref") || null,p_formula_spec:formula
        };
        const versionId=value("version_id");
        const editing=Boolean(versionId);
        const payload=editing ? {...fields,p_version_id:versionId} : {...fields,p_indicator_code:value("indicator_code").toUpperCase()};
        if (!window.confirm(editing ? "Save these changes to the draft? Submitted and approved versions cannot be edited." : "Create this VDC indicator as a draft? It will not be published or calculated.")) return;
        button.disabled = true;
        try {
          const result = await indicatorRpc(editing ? "research_indicator_update_draft" : "research_indicator_create_draft", payload);
          if (controller.signal.aborted) return;
          if (result.error) setMessage(message, editing ? "Draft changes were not saved. Only an existing draft can be edited." : "Draft was not created. Check the code, definition fields and your VDC permission.", "error");
          else {
            createForm.reset();
            createForm.elements.namedItem("indicator_code").disabled=false;
            createForm.elements.namedItem("version_id").value="";
            createForm.querySelector("h4").textContent="Create indicator draft";
            button.textContent="Create draft indicator";
            await load();
            if (!controller.signal.aborted) setMessage(message, editing ? "Success: draft changes saved. Its source bindings remain editable until submission." : "Success: indicator draft created. Bind approved questionnaire questions before submission.", "success");
          }
        } catch {
          if (!controller.signal.aborted) setMessage(message, editing ? "Draft changes were not saved because the connection failed. Refresh before retrying." : "Draft was not created because the connection failed. Check the register before retrying.", "error");
        } finally { if (!controller.signal.aborted) button.disabled = false; }
      }, { signal: controller.signal });
    }

    if (bindingForm && canManage) {
      bindingForm.addEventListener("submit", async event => {
        event.preventDefault();
        const value = name => String(new FormData(bindingForm).get(name) || "").trim();
        const instrument = approvedInstruments.find(x => x.id === value("instrument_id"));
        if (!instrument) { setMessage(message, "Select an approved questionnaire.", "warning"); return; }
        const version = value("indicator_version_id");
        const questionId = value("question_id");
        const exists = Array.isArray(instrument.question_schema)
          && instrument.question_schema.filter(q => q && q.id === questionId).length === 1;
        if (!exists) { setMessage(message, "That stable question ID does not exist exactly once in the selected approved questionnaire.", "warning"); return; }
        const button = bindingForm.querySelector('button[type="submit"]');
        if (button) button.disabled = true;
        try {
          const result = await indicatorRpc("research_indicator_bind_source", {
            p_vdc_id: vdcId, p_version_id: version, p_instrument_id: instrument.id,
            p_study_id: instrument.study_id, p_instrument_version: instrument.instrument_version,
            p_instrument_digest: instrument.content_digest, p_question_id: questionId,
            p_source_role: value("source_role")
          });
          if (controller.signal.aborted) return;
          if (result.error) setMessage(message, "Question binding failed. Verify the draft, exact instrument version and VDC scope.", "error");
          else { bindingForm.elements.namedItem("question_id").value = ""; await load(); if (!controller.signal.aborted) setMessage(message, "Success: exact approved questionnaire question bound to this draft.", "success"); }
        } catch {
          if (!controller.signal.aborted) setMessage(message, "Question binding failed because the connection was interrupted. Refresh the register before retrying.", "error");
        } finally { if (button && !controller.signal.aborted) button.disabled = false; }
      }, { signal: controller.signal });
    }
    await load();
  }

  window.initializeResearchModule = async function(context = {}) {
    const generation = ++initializationGeneration;
    const page = document.querySelector('#research [data-research-panel="indicators"]');
    const nextContextKey = context?.user?.id && context?.vdcId
      ? JSON.stringify([context.user.id, context.vdcId])
      : null;
    const contextChanged = nextContextKey !== activeIndicatorContextKey;
    activeIndicatorContextKey = nextContextKey;
    // Fail closed immediately while a replacement session is being resolved.
    // This also aborts any pending reads/writes from the previous VDC context.
    page?.__indicatorAbortController?.abort();
    if (page) {
      page.hidden = true;
      const list = document.getElementById("researchIndicatorList");
      if (list) list.replaceChildren();
      const workspace = document.getElementById("researchIndicatorsWorkspace");
      if (workspace) workspace.hidden = true;
    }
    // Form controls are static DOM nodes, so aborting their listeners does not
    // detach a pending submit button. Restore them on reinitialization; when
    // identity/VDC changes, also discard any unsaved values from the old scope.
    for (const formId of ["researchIndicatorCreateForm", "researchIndicatorBindingForm"]) {
      const form = document.getElementById(formId);
      const submitButton = form?.querySelector('button[type="submit"]');
      if (submitButton) submitButton.disabled = false;
      if (form && contextChanged) form.reset();
    }
    if (contextChanged) {
      const createForm = document.getElementById("researchIndicatorCreateForm");
      if (createForm) {
        const code = createForm.elements.namedItem("indicator_code");
        const version = createForm.elements.namedItem("version_id");
        if (code) code.disabled = false;
        if (version) version.value = "";
        const heading = createForm.querySelector("h4");
        if (heading) heading.textContent = "Create indicator draft";
        const button = createForm.querySelector('button[type="submit"]');
        if (button) button.textContent = "Create draft indicator";
      }
    }
    await previousInitialize(context);
    // An older, slower initialization must never supersede a newer login,
    // sign-out, permission refresh, or VDC switch.
    if (generation !== initializationGeneration) return;
    await initialise(context);
  };
})();


// Protected calculation-draft workspace. This intentionally records only
// manually supplied aggregate counts as draft_unverified; it is not a report
// engine and cannot activate respondent collection or publication.
(function () {
  "use strict";
  const previousInitialize = window.initializeResearchModule;
  if (typeof previousInitialize !== "function" || window.__researchCalculationDraftWorkspaceLoaded) return;
  window.__researchCalculationDraftWorkspaceLoaded = true;
  let generation = 0;
  let activeKey = null;
  let activeController = null;

  function node(tag, text, className) {
    const item = document.createElement(tag);
    if (text !== undefined && text !== null) item.textContent = String(text);
    if (className) item.className = className;
    return item;
  }
  function setStatus(element, message, state) {
    if (!element) return;
    element.textContent = message;
    element.dataset.state = state || "info";
  }

  async function initialiseCalculationDrafts(context, run) {
    const research = document.getElementById("research");
    const nav = research?.querySelector(".research-subnav");
    if (!research || !nav) return;
    const key = context?.user?.id && context?.vdcId
      ? JSON.stringify([context.user.id, context.vdcId]) : null;
    activeController?.abort();
    activeController = null;

    let tab = nav.querySelector('[data-research-page="calculation_drafts"]');
    if (!tab) {
      tab = node("button", "Calculation drafts");
      tab.type = "button";
      tab.dataset.researchPage = "calculation_drafts";
      tab.setAttribute("aria-selected", "false");
      nav.append(tab);
    }
    let page = research.querySelector('[data-research-panel="calculation_drafts"]');
    if (!page) {
      page = node("section");
      page.className = "research-page";
      page.dataset.researchPanel = "calculation_drafts";
      page.hidden = true;
      research.append(page);
    }
    tab.hidden = true;
    page.hidden = true;
    page.replaceChildren();

    if (!key || !context?.supabaseClient) {
      activeKey = null;
      return;
    }
    activeKey = key;
    const controller = new AbortController();
    activeController = controller;
    const client = context.supabaseClient;
    const vdcId = context.vdcId;
    const call = async (name, args) => {
      const request = client.rpc(name, args);
      return await (typeof request?.abortSignal === "function"
        ? request.abortSignal(controller.signal) : request);
    };

    const heading = node("h3", "Research calculation drafts");
    const explanation = node("p",
      "Save calculations against approved indicator definitions. Entries made here are manually supplied aggregates and remain unverified drafts. They are not official statistics or publication-ready reports.",
      "hint");
    const message = node("p", "Checking Research calculation permissions...", "notice");
    message.id = "researchCalculationDraftMessage";
    message.setAttribute("role", "status");
    const workspace = node("div");
    page.append(heading, explanation, message, workspace);

    let permissions = [];
    try {
      const result = await call("get_my_vdc_permissions", { target_vdc_id: vdcId });
      if (controller.signal.aborted || run !== generation) return;
      if (result.error || !Array.isArray(result.data)) {
        setStatus(message, "Permissions could not be verified. Calculation drafts remain locked.", "error");
        return;
      }
      permissions = result.data.map(row => row.permission_code).filter(Boolean);
    } catch {
      if (!controller.signal.aborted && run === generation) {
        setStatus(message, "The permission service could not be reached. Calculation drafts remain locked.", "error");
      }
      return;
    }

    const canManage = permissions.includes("manage_research_indicators");
    const canReview = permissions.includes("review_research_indicators");
    const canRead = canManage || canReview || permissions.includes("audit_research_history");
    if (!canRead) {
      setStatus(message, "This account does not have permission to view Research calculation drafts.", "warning");
      return;
    }
    tab.hidden = false;
    if (tab.dataset.calculationDraftBound !== "true") {
      tab.dataset.calculationDraftBound = "true";
      tab.addEventListener("click", event => {
        event.preventDefault();
        event.stopImmediatePropagation();
        research.querySelectorAll("[data-research-page]").forEach(button => {
          const active = button === tab;
          button.classList.toggle("active", active);
          button.setAttribute("aria-selected", String(active));
        });
        research.querySelectorAll("[data-research-panel]").forEach(section => {
          section.hidden = section !== page;
        });
        page.hidden = false;
      }, true);
    }

    const versionMap = new Map();
    let versions = [];
    let definitions = [];
    if (canManage) {
      try {
        const [versionResult, definitionResult] = await Promise.all([
          client.from("research_indicator_versions")
            .select("id,indicator_id,version_no,title,formula_spec,definition_digest")
            .eq("vdc_id", vdcId).eq("status", "approved")
            .order("created_at", { ascending: false }).abortSignal(controller.signal),
          client.from("research_indicator_definitions")
            .select("id,indicator_code").eq("vdc_id", vdcId)
            .abortSignal(controller.signal)
        ]);
        if (controller.signal.aborted || run !== generation) return;
        if (versionResult.error || definitionResult.error) {
          setStatus(message, "Approved indicator versions could not be verified. No calculation can be saved.", "error");
          return;
        }
        versions = versionResult.data || [];
        definitions = definitionResult.data || [];
        const codeById = new Map(definitions.map(item => [item.id, item.indicator_code]));
        versions.forEach(version => versionMap.set(version.id, {
          ...version, indicatorCode: codeById.get(version.indicator_id) || version.indicator_id
        }));
      } catch {
        if (!controller.signal.aborted && run === generation) {
          setStatus(message, "Approved indicator versions could not be loaded. No calculation can be saved.", "error");
        }
        return;
      }
    }

    if (canManage) {
      const form = node("form", undefined, "research-study-form");
      const title = node("h4", "Save a manual aggregate calculation draft");
      const versionLabel = node("label", "Approved indicator version");
      const versionSelect = node("select");
      versionSelect.name = "indicator_version_id";
      versionSelect.required = true;
      versionSelect.append(node("option", "Select an approved indicator version"));
      versions.forEach(version => {
        const option = node("option", versionMap.get(version.id).indicatorCode
          + " · v" + version.version_no + " · " + version.title);
        option.value = version.id;
        versionSelect.append(option);
      });
      const numeratorLabel = node("label", "Numerator / count");
      const numerator = node("input");
      numerator.type = "number"; numerator.name = "numerator_count";
      numerator.min = "0"; numerator.step = "1"; numerator.required = true;
      const denominatorLabel = node("label", "Denominator (required for ratio indicators)");
      const denominator = node("input");
      denominator.type = "number"; denominator.name = "denominator_count";
      denominator.min = "1"; denominator.step = "1";
      const formulaNote = node("p", "Select an approved indicator to see its calculation method.", "hint");
      const submit = node("button", "Save unverified draft", "primary");
      submit.type = "submit";
      const disclosure = node("p",
        "Do not enter names, contact details, respondent IDs, individual answers or confidential records. Only aggregate counts are accepted. The saved draft cannot be approved, exported or published.",
        "hint");
      form.append(title, versionLabel, versionSelect, numeratorLabel, numerator,
        denominatorLabel, denominator, formulaNote, disclosure, submit);
      workspace.append(form);

      function updateFormula() {
        const selected = versionMap.get(versionSelect.value);
        const operation = selected?.formula_spec?.operation;
        denominator.disabled = operation !== "ratio";
        denominator.required = operation === "ratio";
        formulaNote.textContent = selected
          ? "Approved formula: " + String(operation || "unsupported")
            + (operation === "ratio" ? " · scale " + String(selected.formula_spec.scale ?? selected.formula_spec.scaleFactor ?? "not specified")
              + " · rounding " + String(selected.formula_spec.rounding ?? selected.formula_spec.precision ?? "not specified") : "")
          : "Select an approved indicator to see its calculation method.";
      }
      versionSelect.addEventListener("change", updateFormula);
      updateFormula();

      form.addEventListener("submit", async event => {
        event.preventDefault();
        const selected = versionMap.get(versionSelect.value);
        if (!selected) {
          setStatus(message, "Select an approved indicator version.", "warning");
          return;
        }
        const operation = selected.formula_spec?.operation;
        const numeratorValue = Number(numerator.value);
        const denominatorValue = denominator.value === "" ? null : Number(denominator.value);
        if (!Number.isSafeInteger(numeratorValue) || numeratorValue < 0
          || (operation === "ratio" && (!Number.isSafeInteger(denominatorValue) || denominatorValue < 1))
          || (operation === "count" && denominatorValue !== null)
          || !["count", "ratio"].includes(operation)) {
          setStatus(message, "Enter valid whole-number counts for the selected formula.", "warning");
          return;
        }
        if (!window.confirm("Save these manually supplied aggregate counts as an UNVERIFIED draft? This is not an official statistic and cannot be published.")) return;
        submit.disabled = true;
        setStatus(message, "Saving the calculation draft through the protected VDC database service...");
        try {
          const result = await call("research_save_calculation_draft", {
            p_vdc_id: vdcId,
            p_indicator_version_id: selected.id,
            p_numerator_count: numeratorValue,
            p_denominator_count: denominatorValue
          });
          if (controller.signal.aborted || run !== generation) return;
          if (result.error || !result.data?.id) {
            setStatus(message, "The calculation draft was not saved. Verify your permission, indicator approval and source bindings before retrying.", "error");
            return;
          }
          form.reset();
          updateFormula();
          setStatus(message, "Saved successfully as an unverified calculation draft. It is not an approved result or a published statistic.", "success");
          await loadDrafts();
        } catch {
          if (!controller.signal.aborted && run === generation) {
            setStatus(message, "The database connection failed. Refresh the draft register before retrying to avoid duplicates.", "error");
          }
        } finally {
          if (!controller.signal.aborted && run === generation) submit.disabled = false;
        }
      });
    }

    const registerHeading = node("h4", "Saved calculation draft register");
    const register = node("div");
    const verify = node("button", "Verify history chain");
    verify.type = "button";
    verify.className = "secondary";
    workspace.append(registerHeading, verify, register);

    async function loadDrafts() {
      register.replaceChildren(node("p", "Loading saved calculation drafts..."));
      try {
        const result = await call("research_list_calculation_drafts", {
          p_vdc_id: vdcId, p_limit: 50
        });
        if (controller.signal.aborted || run !== generation) return;
        if (result.error || !Array.isArray(result.data)) {
          register.replaceChildren(node("p", "The saved draft register could not be verified. No cached records are shown.", "hint"));
          return;
        }
        let bindingsByVersion = new Map();
        let bindingsAvailable = false;
        if (canReview && result.data.length) {
          try {
            const bindingsResult = await client.from("research_indicator_source_bindings")
              .select("id,indicator_version_id,question_id")
              .eq("vdc_id", vdcId).abortSignal(controller.signal);
            if (controller.signal.aborted || run !== generation) return;
            if (!bindingsResult.error && Array.isArray(bindingsResult.data)) {
              bindingsAvailable = true;
              bindingsResult.data.forEach(binding => {
                if (!bindingsByVersion.has(binding.indicator_version_id)) {
                  bindingsByVersion.set(binding.indicator_version_id, new Map());
                }
                const byQuestion = bindingsByVersion.get(binding.indicator_version_id);
                if (!byQuestion.has(binding.question_id)) byQuestion.set(binding.question_id, []);
                byQuestion.get(binding.question_id).push(binding.id);
              });
              bindingsByVersion.forEach(byQuestion => {
                byQuestion.forEach(ids => ids.sort());
              });
            }
          } catch {
            bindingsAvailable = false;
          }
        }
        register.replaceChildren();
        if (!result.data.length) {
          register.append(node("p", "No calculation drafts have been saved for this VDC."));
          return;
        }
        for (const entry of result.data) {
          const payload = entry.payload || {};
          const receipt = payload.calculationReceipt || {};
          const version = versionMap.get(receipt.indicatorVersionId);
          const card = node("article", undefined, "research-study-card");
          card.append(
            node("h4", (version?.indicatorCode || receipt.indicatorId || "Indicator")
              + " · " + (version ? "v" + version.version_no : "version")),
            node("p", "Run #" + entry.sequence + " · " + String(entry.status || "unknown")),
            node("p", "Result: " + String(receipt.value ?? "not available")
              + " · " + String(receipt.operation || "unknown") + " calculation"),
            node("p", "Aggregate inputs: " + String(receipt.numeratorCount ?? "—")
              + (receipt.denominatorCount === null || receipt.denominatorCount === undefined
                ? "" : " / " + String(receipt.denominatorCount))),
            node("small", "Recorded " + String(entry.createdAt || "")
              + " · " + String(receipt.sourceBindings?.length || 0) + " approved source binding(s)"),
            node("small", "History hash: " + String(entry.entryHash || "").slice(0, 16) + "…"),
            node("small", "Source origin: manual aggregate entry; not independently verified."),
            node("small", "Quality status: not verified · Publication eligibility: disabled.")
          );

          let qualityLookup;
          try {
            qualityLookup = await call("research_get_calculation_draft_quality", {
              p_vdc_id: vdcId, p_draft_id: entry.id
            });
          } catch {
            qualityLookup = { error: true };
          }
          if (controller.signal.aborted || run !== generation) return;
          if (qualityLookup.error) {
            card.append(node("p", "Quality receipt status could not be checked. Independent assessment remains locked.", "hint"));
          } else if (qualityLookup.data?.receipt) {
            const savedReceipt = qualityLookup.data.receipt;
            card.append(
              node("p", "Quality assessment: " + String(savedReceipt.assessmentStatus || "unknown"), "notice"),
              node("small", "Verification: not verified · Publication eligibility: disabled."),
              node("small", "Quality receipt hash: " + String(qualityLookup.data.receiptHash || "").slice(0, 16) + "…")
            );

            let evidenceLookup;
            try {
              evidenceLookup = await call("research_get_calculation_draft_source_evidence_review", {
                p_vdc_id: vdcId, p_draft_id: entry.id
              });
            } catch {
              evidenceLookup = { error: true };
            }
            if (controller.signal.aborted || run !== generation) return;
            if (evidenceLookup.error) {
              card.append(node("p", "Source-evidence review status could not be checked. No evidence status is assumed.", "hint"));
            } else if (evidenceLookup.data?.review) {
              const savedReview = evidenceLookup.data.review;
              card.append(
                node("p", "Source evidence: " + String(savedReview.evidenceReviewStatus || "unknown"), "notice"),
                node("small", "Respondent provenance: not verified · Publication eligibility: disabled."),
                node("small", "Evidence references recorded: " + String(savedReview.evidenceCount || 0)),
                node("small", "Evidence review hash: " + String(evidenceLookup.data.reviewHash || "").slice(0, 16) + "…")
              );
            } else if (canReview && payload.actorId !== context?.user?.id) {
              if (!bindingsAvailable) {
                card.append(node("p", "Approved source bindings could not be checked. Source-evidence review is unavailable.", "hint"));
              } else {
                const byQuestion = bindingsByVersion.get(receipt.indicatorVersionId) || new Map();
                const evidenceBindings = Array.from(byQuestion, ([questionId, ids]) =>
                  ids.map(sourceBindingId => ({ questionId, sourceBindingId }))).flat();
                if (!evidenceBindings.length) {
                  card.append(node("p", "No approved source bindings are available for evidence review.", "hint"));
                } else {
                  const evidenceForm = node("form", undefined, "research-study-form");
                  evidenceForm.append(
                    node("h5", "Independent source-evidence review"),
                    node("p", "Record where the supporting aggregate evidence can be inspected. The application does not fetch or authenticate these files; the review will not verify respondent-level provenance or make this draft publishable.", "hint")
                  );
                  const evidenceControls = [];
                  evidenceBindings.forEach(binding => {
                    const fieldset = node("fieldset");
                    fieldset.append(node("legend", binding.questionId + " · binding " + binding.sourceBindingId));
                    const fields = [
                      ["evidenceReference", "Evidence reference"],
                      ["evidenceLocator", "Page, row or record locator"],
                      ["sourceCustodian", "Source custodian"],
                      ["sourcePeriod", "Source reporting period"]
                    ];
                    const controls = { ...binding };
                    fields.forEach(([name, label]) => {
                      const wrapper = node("label", label);
                      const input = node("input");
                      input.name = name;
                      input.type = "text";
                      input.required = true;
                      input.maxLength = name === "sourceCustodian" || name === "sourcePeriod" ? 180 : 500;
                      wrapper.append(input);
                      fieldset.append(wrapper);
                      controls[name] = input;
                    });
                    const fileLabel = node("label", "Supporting evidence file (hashed locally; never uploaded)");
                    const fileInput = node("input");
                    fileInput.name = "evidenceFile";
                    fileInput.type = "file";
                    fileInput.accept = ".pdf,.csv,.xlsx,.xls,.docx,.doc,.png,.jpg,.jpeg,.txt";
                    fileInput.required = true;
                    fileLabel.append(fileInput);
                    fieldset.append(fileLabel);
                    controls.evidenceFile = fileInput;
                    const methodLabel = node("label", "Extraction method");
                    const methodSelect = node("select");
                    methodSelect.name = "extractionMethod";
                    methodSelect.required = true;
                    [
                      ["manual_transcription", "Manual transcription"],
                      ["tabulation", "Tabulation"],
                      ["administrative_register", "Administrative register"],
                      ["published_dataset", "Published dataset"],
                      ["other_documented", "Other documented method"]
                    ].forEach(([value, label]) => {
                      const option = node("option", label);
                      option.value = value;
                      methodSelect.append(option);
                    });
                    methodLabel.append(methodSelect);
                    fieldset.append(methodLabel);
                    controls.extractionMethod = methodSelect;
                    evidenceControls.push(controls);
                    evidenceForm.append(fieldset);
                  });
                  const recordEvidence = node("button", "Record source-evidence review", "primary");
                  recordEvidence.type = "submit";
                  evidenceForm.append(recordEvidence);
                  evidenceForm.addEventListener("submit", async event => {
                    event.preventDefault();
                    const evidenceItems = [];
                    for (const controls of evidenceControls) {
                      const file = controls.evidenceFile.files?.[0];
                      if (!file || file.size <= 0 || file.size > 20 * 1024 * 1024) {
                        setStatus(message, "Select a non-empty evidence file no larger than 20 MB for local digest verification.", "warning");
                        return;
                      }
                      if (!window.crypto?.subtle) {
                        setStatus(message, "This browser cannot calculate a secure SHA-256 digest. Use a supported secure browser; no manual hash is accepted.", "error");
                        return;
                      }
                      let evidenceSha256;
                      try {
                        const digest = await window.crypto.subtle.digest("SHA-256", await file.arrayBuffer());
                        evidenceSha256 = Array.from(new Uint8Array(digest),
                          byte => byte.toString(16).padStart(2, "0")).join("");
                      } catch {
                        setStatus(message, "The selected evidence file could not be hashed locally.", "error");
                        return;
                      }
                      const item = {
                        sourceBindingId: controls.sourceBindingId,
                        evidenceReference: controls.evidenceReference.value.trim(),
                        evidenceSha256,
                        evidenceLocator: controls.evidenceLocator.value.trim(),
                        extractionMethod: controls.extractionMethod.value,
                        sourceCustodian: controls.sourceCustodian.value.trim(),
                        sourcePeriod: controls.sourcePeriod.value.trim()
                      };
                      if (!item.evidenceReference || !item.evidenceLocator || !item.sourceCustodian || !item.sourcePeriod) {
                        setStatus(message, "Complete the evidence reference, locator, custodian and reporting period for every source binding.", "warning");
                        return;
                      }
                      evidenceItems.push(item);
                    }
                    if (!window.confirm("Record this independent evidence-metadata review? This does not authenticate the files or verify respondent-level provenance. Publication remains disabled.")) return;
                    recordEvidence.disabled = true;
                    setStatus(message, "Checking complete source-binding coverage and recording the immutable evidence-review receipt...");
                    try {
                      const reviewed = await call("research_review_calculation_draft_source_evidence", {
                        p_vdc_id: vdcId, p_draft_id: entry.id, p_evidence_items: evidenceItems
                      });
                      if (controller.signal.aborted || run !== generation) return;
                      if (reviewed.error || !reviewed.data?.review) {
                        setStatus(message, "The evidence review was not saved. Check reviewer authority, quality receipt and complete approved source coverage.", "error");
                        recordEvidence.disabled = false;
                        return;
                      }
                      setStatus(message, "Evidence review saved. Files remain unauthenticated, respondent provenance remains unverified, and publication remains disabled.", "success");
                      await loadDrafts();
                    } catch {
                      if (!controller.signal.aborted && run === generation) {
                        setStatus(message, "The evidence review could not be confirmed. Refresh the register before retrying.", "error");
                        recordEvidence.disabled = false;
                      }
                    }
                  }, { signal: controller.signal });
                  card.append(evidenceForm);
                }
              }
            }
          } else if (canReview && payload.actorId !== context?.user?.id) {
            if (!bindingsAvailable) {
              card.append(node("p", "Approved source bindings could not be checked. Independent quality assessment is unavailable.", "hint"));
            } else {
              const byQuestion = bindingsByVersion.get(receipt.indicatorVersionId) || new Map();
              const groups = Array.from(byQuestion, ([questionId, ids]) => ({ questionId, ids }));
              if (!groups.length) {
                card.append(node("p", "No approved source questions are available for independent quality assessment.", "hint"));
              } else {
                const qualityForm = node("form", undefined, "research-study-form");
                qualityForm.append(
                  node("h5", "Independent aggregate quality assessment"),
                  node("p", "Enter the aggregate classification for each approved source question. These figures are still manually supplied and will remain unverified.", "hint")
                );
                const fields = [
                  ["eligibleCount", "Eligible cases"],
                  ["validCount", "Valid cases"],
                  ["missingCount", "Missing cases"],
                  ["invalidCount", "Invalid cases"],
                  ["notApplicableCount", "Not applicable"]
                ];
                groups.forEach(group => {
                  const section = node("fieldset");
                  section.append(node("legend", "Question: " + group.questionId));
                  fields.forEach(([field, label]) => {
                    const inputLabel = node("label", label);
                    const input = node("input");
                    input.type = "number";
                    input.name = group.questionId + "__" + field;
                    input.min = "0";
                    input.step = "1";
                    input.required = true;
                    inputLabel.append(input);
                    section.append(inputLabel);
                  });
                  qualityForm.append(section);
                });
                const assessButton = node("button", "Record independent quality assessment", "primary");
                assessButton.type = "submit";
                qualityForm.append(assessButton);
                qualityForm.addEventListener("submit", async event => {
                  event.preventDefault();
                  const questionResults = [];
                  for (const group of groups) {
                    const counts = {};
                    for (const [field] of fields) {
                      const input = qualityForm.elements.namedItem(group.questionId + "__" + field);
                      const value = input?.value === "" ? NaN : Number(input?.value);
                      if (!Number.isSafeInteger(value) || value < 0) {
                        setStatus(message, "Enter non-negative whole-number quality counts for every source question.", "warning");
                        return;
                      }
                      counts[field] = value;
                    }
                    if (counts.validCount + counts.missingCount + counts.invalidCount
                      + counts.notApplicableCount !== counts.eligibleCount) {
                      setStatus(message, "Quality counts must reconcile exactly to eligible cases for " + group.questionId + ".", "warning");
                      return;
                    }
                    questionResults.push({
                      questionId: group.questionId,
                      sourceBindingIds: group.ids,
                      ...counts
                    });
                  }
                  if (!window.confirm("Record this independent policy assessment? The supplied aggregate figures will remain unverified and cannot be published.")) return;
                  assessButton.disabled = true;
                  setStatus(message, "Applying the approved quality policy and recording an immutable reviewer receipt...");
                  try {
                    const assessed = await call("research_assess_calculation_draft_quality", {
                      p_vdc_id: vdcId,
                      p_draft_id: entry.id,
                      p_question_results: questionResults
                    });
                    if (controller.signal.aborted || run !== generation) return;
                    if (assessed.error || !assessed.data?.receipt) {
                      setStatus(message, "The quality assessment was not saved. Check reviewer authority, source bindings and reconciled counts.", "error");
                      assessButton.disabled = false;
                      return;
                    }
                    const assessmentStatus = assessed.data.receipt.assessmentStatus;
                    setStatus(message, "Quality assessment saved: " + assessmentStatus
                      + ". Source provenance remains unverified; publication remains disabled.", "success");
                    await loadDrafts();
                  } catch {
                    if (!controller.signal.aborted && run === generation) {
                      setStatus(message, "The quality receipt could not be confirmed. Refresh the register before retrying.", "error");
                      assessButton.disabled = false;
                    }
                  }
                }, { signal: controller.signal });
                card.append(qualityForm);
              }
            }
          } else if (canReview && payload.actorId === context?.user?.id) {
            card.append(node("small", "The original calculation author cannot independently assess this draft."));
          }
          register.append(card);
        }
      } catch {
        if (!controller.signal.aborted && run === generation) {
          register.replaceChildren(node("p", "The saved draft register could not be reached. No cached records are shown.", "hint"));
        }
      }
    }

    verify.addEventListener("click", async () => {
      verify.disabled = true;
      setStatus(message, "Verifying the server-side append-only calculation history...");
      try {
        const result = await call("research_verify_calculation_draft_chain", { p_vdc_id: vdcId });
        if (controller.signal.aborted || run !== generation) return;
        if (result.error || !result.data) {
          setStatus(message, "History verification could not be completed.", "error");
        } else if (result.data.valid === true) {
          setStatus(message, "History chain verified: " + String(result.data.verifiedEntries)
            + " immutable draft record(s). This verifies integrity, not the truth of manually entered counts.", "success");
        } else {
          setStatus(message, "History integrity check failed: " + String(result.data.error || "unknown error"), "error");
        }
      } catch {
        if (!controller.signal.aborted && run === generation) setStatus(message, "History verification failed because the connection was interrupted.", "error");
      } finally {
        if (!controller.signal.aborted && run === generation) verify.disabled = false;
      }
    });

    setStatus(message, "Database permissions verified. Manual aggregate drafts remain unverified and cannot be published.", "success");
    await loadDrafts();
  }

  window.initializeResearchModule = async function(context = {}) {
    const run = ++generation;
    await previousInitialize(context);
    if (run !== generation) return;
    await initialiseCalculationDrafts(context, run);
  };
})();

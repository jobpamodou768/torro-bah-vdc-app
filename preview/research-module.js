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
    "request_research_fieldwork","authorize_research_fieldwork","review_research_response_disposition",
    "propose_research_response_disposition","approve_research_response_disposition",
    "request_research_response_correction","review_research_response_correction","approve_research_response_correction",
    "prepare_research_reports","review_research_reports","endorse_research_reports"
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
    const canManageDevices = roles.has("research_coordinator") || granted.has("manage_research_devices");
    const canReviewReports = roles.has("research_auditor") || granted.has("review_research")
      || granted.has("view_research_reports") || granted.has("audit_research")
      || granted.has("prepare_research_reports") || granted.has("review_research_reports")
      || granted.has("endorse_research_reports") || canApprove || canAudit;
    const canViewAudit = roles.has("research_auditor") || granted.has("audit_research") || canAudit;
    availablePages = new Set(["overview"]);
    if (canCreate || canApprove || canAudit) availablePages.add("studies");
    // Keep the dynamically added Governance tab in the base page allow-list.
    if (canCreate || canApprove || canAudit || granted.has("manage_research_governance")) availablePages.add("governance");
    if (canCollect || canRequestFieldwork || canAuthorizeFieldwork || canAudit || granted.has("propose_research_response_disposition") || granted.has("approve_research_response_disposition")
      || granted.has("request_research_response_correction") || granted.has("review_research_response_correction")
      || granted.has("approve_research_response_correction")) availablePages.add("fieldwork");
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
        .select("id,study_id,request_no,fieldwork_start,fieldwork_end,safeguards,status,requested_by,requested_at,decided_by,decided_at,decision_note,rejection_reason,revocation_reason")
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
            if(!window.confirm("Authorize this fieldwork request after independently checking all supporting evidence? This does not enable respondent data entry."))return;
            approve.disabled=true;
            const decision=await client.rpc("research_decide_fieldwork",{p_vdc_id:vdcId,p_authorization_id:item.id,p_authorize:true,p_note:null});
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
        client.from("research_participant_consents").select("id,study_id,fieldwork_authorization_id,participant_ref,consent_version,consent_decision,consent_method,consented_at,withdrawn_at,withdrawal_scope,withdrawal_channel").eq("vdc_id",vdcId).order("consented_at",{ascending:false})
      ]);
      if(assignmentsResult.error){message.textContent="Assigned fieldwork access could not be checked.";message.dataset.state="warning";return;}
      const allAssignments=assignmentsResult.data||[];
      activeAssignments=allAssignments.filter(a=>a.enumerator_user_id===userId&&a.status==="active"
        &&a.assignment_start<=new Date().toISOString().slice(0,10)&&a.assignment_end>=new Date().toISOString().slice(0,10));
      const auths=authorizationResult.data||[];
      assignmentSelect.replaceChildren();
      assignmentSelect.append(element("option","Choose an active assignment"));
      assignmentSelect.options[0].value="";
      for(const a of activeAssignments){
        const auth=auths.find(x=>x.id===a.fieldwork_authorization_id);
        if(!auth||auth.status!=="authorized"||auth.fieldwork_start>new Date().toISOString().slice(0,10)||auth.fieldwork_end<new Date().toISOString().slice(0,10))continue;
        const option=element("option","Study "+a.study_id.slice(0,8)+" · "+a.assignment_start+" to "+a.assignment_end);
        option.value=a.id;option.dataset.protocol=String(auth.safeguards?.consent_protocol_ref||"");option.dataset.study=a.study_id;option.dataset.authorization=a.fieldwork_authorization_id;
        assignmentSelect.append(option);
      }
      assignmentSelect.onchange=()=>{protocol.value=assignmentSelect.selectedOptions[0]?.dataset.protocol||"";};
      const canRecord=assignmentSelect.options.length>1;
      form.hidden=!canRecord;
      availableConsents=consentsResult.error?[]:(consentsResult.data||[]);
      const canWithdraw=canManage||activeAssignments.length>0;
      withdrawal.hidden=!canWithdraw;
      consentSelect.replaceChildren();
      consentSelect.append(element("option","Choose an active consent record"));consentSelect.options[0].value="";
      for(const c of availableConsents.filter(x=>x.consent_decision==="agreed"&&!x.withdrawn_at)){
        const option=element("option",c.participant_ref+" · "+c.consent_version);option.value=c.id;consentSelect.append(option);
      }
      list.replaceChildren();
      if(!availableConsents.length)list.append(element("p","No participant consent records have been recorded.","hint"));
      for(const c of availableConsents){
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
        form.reset();await loadConsentWorkspace();await window.refreshResearchResponseWorkspace?.();message.textContent="Success: participant consent decision recorded. No questionnaire answers have been collected.";message.dataset.state="success";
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
        await loadConsentWorkspace();await window.refreshResearchResponseWorkspace?.();message.textContent=String(v.get("scope"))==="future_and_existing_data_review"?"Success: participant withdrawal recorded. Existing-data review case opened for the Auditor; no existing answers were automatically deleted.":"Success: participant withdrawal recorded. Future collection stopped; existing responses were not changed.";message.dataset.state="success";
      }catch{message.textContent="Withdrawal could not be confirmed. Refresh the register before retrying.";message.dataset.state="error";}
      finally{submit.disabled=false;}
    },{signal:controller.signal});
    await loadConsentWorkspace();
  }

  window.initializeResearchModule=async function(context={}){
    await previousInitialize(context);
    await initializeFieldworkGate(context);
    await initializeEnumeratorAssignmentControls(context);
    await initializeParticipantConsentWorkspace(context);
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
  const req=make("input",{type:"checkbox",name:"required",checked:"checked"});const rl=make("label",{},"Required question");rl.prepend(req);box.append(rl);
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
   const questionReview=make("ol",{class:"research-instrument-question-review"});for(const q of item.question_schema||[]){const detail=make("li",{},q.label+" · "+q.type+" · "+(q.required?"Required":"Optional"));if(Array.isArray(q.options)&&q.options.length)detail.append(make("small",{},"Options: "+q.options.join(", ")));questionReview.append(detail);}card.append(questionReview);
   if(item.approval_note)card.append(make("p",{},"Decision note: "+item.approval_note));
   if(manage&&item.created_by===userId&&item.status==="draft"){const b=make("button",{type:"button",class:"primary"},"Submit for approval");b.onclick=async()=>{b.disabled=true;const x=await client.rpc("research_submit_instrument",{p_vdc_id:vdcId,p_instrument_id:item.id});if(x.error){say("Submission failed. Check the draft and access.","error");b.disabled=false;return;}await refresh();say("Questionnaire submitted for independent Chairperson approval.","success");};card.append(b);}
   if(approve&&!manage&&item.status==="submitted"&&item.created_by!==userId){const note=make("textarea",{rows:"2",maxlength:"2000","aria-label":"Approval note or rejection reason"});note.placeholder="Rejection requires a written reason (at least 5 characters).";const yes=make("button",{type:"button",class:"primary"},"Approve questionnaire");yes.onclick=async()=>{yes.disabled=true;const x=await client.rpc("research_decide_instrument",{p_vdc_id:vdcId,p_instrument_id:item.id,p_decision:"approve",p_note:note.value.trim()||null});if(x.error){say("Approval not recorded; backend authority check failed.","error");yes.disabled=false;return;}await refresh();say("Questionnaire approved and decision logged.","success");};const no=make("button",{type:"button",class:"danger"},"Reject with reason");no.onclick=async()=>{if(note.value.trim().length<5){say("A written rejection reason of at least 5 characters is required.","warning");return;}no.disabled=true;const x=await client.rpc("research_decide_instrument",{p_vdc_id:vdcId,p_instrument_id:item.id,p_decision:"reject",p_note:note.value.trim()});if(x.error){say("Rejection not recorded. Check authority and status.","error");no.disabled=false;return;}await refresh();say("Questionnaire rejected; written reason retained.","success");};card.append(note,yes,no);}
   if(audit)card.append(make("small",{class:"research-study-meta"},"Auditor history view · read-only"));list.append(card);
  }
  if(audit&&!manage&&!approve)say("Auditor access is read-only.","success");
 }
 if(manage&&!form.dataset.bound){form.dataset.bound="true";form.addEventListener("submit",async e=>{e.preventDefault();const v=new FormData(form),schema=[...questions.children].map(q=>{const get=n=>q.querySelector('[name="'+n+'"]');const x={id:get("id").value.trim(),label:get("label").value.trim(),type:get("type").value,required:get("required").checked};if(["single_choice","multi_choice"].includes(x.type))x.options=get("options").value.split("\n").map(z=>z.trim()).filter(Boolean);return x;});if(!study.value||!schema.length||schema.some(x=>x.label.length<3||x.label.length>300||!/^[a-z][a-z0-9_]{1,39}$/.test(x.id))||new Set(schema.map(x=>x.id)).size!==schema.length){say("Choose an approved project and provide clear wording plus unique valid IDs for every question.","warning");return;}const b=form.querySelector('[type="submit"]');b.disabled=true;say("Saving questionnaire draft...");try{const x=await client.rpc("research_create_instrument",{p_vdc_id:vdcId,p_study_id:study.value,p_code:String(v.get("instrument_code")).trim().toUpperCase(),p_version:String(v.get("instrument_version")).trim(),p_title:String(v.get("title")).trim(),p_purpose:String(v.get("purpose")).trim(),p_question_schema:schema});if(x.error){say("Draft not saved. Check required fields, approved project and version uniqueness.","error");return;}form.reset();questions.replaceChildren();addQuestion();await refresh();say("Questionnaire draft saved. Submit it when ready for independent approval.","success");}catch{say("Connection error prevented saving. Refresh before retrying.","error");}finally{b.disabled=false;}});}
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


// Online-only respondent response capture. This is intentionally separate from
// the legacy offline/device-sync interface and uses only the trusted RPC.
(function(){
 "use strict";
 const previous=window.initializeResearchModule;
 if(typeof previous!=="function"||window.__researchResponseCaptureUiLoaded)return;
 window.__researchResponseCaptureUiLoaded=true;
 const make=(tag,attrs={},value)=>{
  const n=document.createElement(tag);
  for(const [key,val] of Object.entries(attrs)){
   if(key==="class")n.className=val;
   else if(key==="text")n.textContent=val;
   else n.setAttribute(key,String(val));
  }
  if(value!==undefined)n.textContent=value;
  return n;
 };
 const today=()=>new Date().toISOString().slice(0,10);
 window.initializeResearchModule=async function(context={}){
  await previous(context);
  const client=context?.supabaseClient,vdcId=context?.vdcId,userId=context?.user?.id;
  const roles=Array.isArray(context?.roleCodes)?context.roleCodes:[];
  if(!client||!vdcId||!userId)return;
  let permissions=[];
  try{
   const p=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});
   if(!p.error&&Array.isArray(p.data))permissions=p.data.map(x=>x.permission_code);
  }catch{return;}
  const canEnumerate=roles.includes("research_enumerator")||permissions.includes("collect_research");
  if(!canEnumerate)return;
  const panel=document.querySelector('[data-research-panel="fieldwork"]');
  if(!panel)return;
  let section=panel.querySelector("#researchResponseCaptureWorkspace");
  if(!section){
   section=make("section",{id:"researchResponseCaptureWorkspace",class:"research-study-section"});
   section.append(make("h4",{},"Approved questionnaire and respondent responses"));
   section.append(make("p",{class:"notice warning"},
    "Use only the approved questionnaire shown below. Confirm voluntary, active consent first. Do not enter names, phone numbers, email addresses, precise addresses or other identifying details in answers. This screen works online only; no offline response queue is enabled."));
   const message=make("p",{id:"researchResponseCaptureMessage",class:"notice",role:"status","aria-live":"polite"},"Checking your active fieldwork assignment...");
   section.append(message);
   const form=make("form",{id:"researchResponseCaptureForm",class:"research-study-form"});
   const assignmentLabel=make("label",{},"Your active fieldwork assignment");
   const assignment=make("select",{name:"assignment_id",required:"required"});
   assignmentLabel.append(assignment);form.append(assignmentLabel);
   const consentLabel=make("label",{},"Participant's active consent record");
   const consent=make("select",{name:"consent_id",required:"required"});
   consentLabel.append(consent);form.append(consentLabel);
   const questionnaire=make("div",{id:"researchResponseQuestionnaire"});
   form.append(questionnaire);
   const reviewButton=make("button",{type:"button",class:"primary",id:"researchResponseReviewButton"},"Review answers");
   form.append(reviewButton);
   const review=make("section",{id:"researchResponseReview",hidden:"hidden",class:"research-response-review"});
   review.append(make("h5",{},"Review before submission"));
   const summary=make("div",{id:"researchResponseReviewSummary"});
   review.append(summary);
   const editButton=make("button",{type:"button",class:"secondary",id:"researchResponseEditButton"},"Edit answers");
   const submit=make("button",{type:"button",class:"primary",id:"researchResponseSubmitButton"},"Confirm and submit responses");
   review.append(editButton,submit);
   form.append(review);
   section.append(form);
   const receipt=make("p",{id:"researchResponseReceipt",class:"notice",role:"status","aria-live":"polite"});
   section.append(receipt);
   section.append(make("h5",{},"Your recent response receipts"));
   section.append(make("div",{id:"researchResponseSubmissionList",class:"research-study-list"}));
   panel.append(section);
  }
  const form=section.querySelector("#researchResponseCaptureForm");
  const assignmentSelect=form.elements.namedItem("assignment_id");
  const consentSelect=form.elements.namedItem("consent_id");
  const questionnaire=section.querySelector("#researchResponseQuestionnaire");
  const review=section.querySelector("#researchResponseReview");
  const reviewSummary=section.querySelector("#researchResponseReviewSummary");
  const reviewButton=section.querySelector("#researchResponseReviewButton");
  const submitButton=section.querySelector("#researchResponseSubmitButton");
  const editButton=section.querySelector("#researchResponseEditButton");
  const message=section.querySelector("#researchResponseCaptureMessage");
  const receipt=section.querySelector("#researchResponseReceipt");
  const list=section.querySelector("#researchResponseSubmissionList");
  section.__responseAbortController?.abort();
  const controller=new AbortController();
  section.__responseAbortController=controller;
  form.hidden=true;
  let assignments=[],authorizations=[],consents=[],instruments=[];
  let selectedAuthorization=null,selectedInstrument=null,pendingSubmission=null;
  const say=(text,state="info")=>{message.textContent=text;message.dataset.state=state;};
  function hideReview(){review.hidden=true;reviewSummary.replaceChildren();form.querySelectorAll("input,select,textarea").forEach(x=>x.disabled=false);}
  function resetQuestions(){questionnaire.replaceChildren();selectedInstrument=null;hideReview();pendingSubmission=null;}
  function populateConsentOptions(){
   consentSelect.replaceChildren(make("option",{value:""},"Choose an active consent record"));
   if(!selectedAuthorization)return;
   const matches=consents.filter(c=>c.fieldwork_authorization_id===selectedAuthorization.id
    &&c.study_id===selectedAuthorization.study_id
    &&c.instrument_id===selectedAuthorization.instrument_id
    &&c.instrument_version===selectedAuthorization.instrument_version
    &&c.instrument_digest===selectedAuthorization.instrument_digest
    &&c.consent_decision==="agreed"&&!c.withdrawn_at);
   for(const item of matches){
    consentSelect.append(make("option",{value:item.id},
     item.participant_ref+" · consent "+item.consent_version));
   }
  }
  function renderQuestionnaire(instrument){
   questionnaire.replaceChildren();
   selectedInstrument=instrument;
   if(!instrument||!Array.isArray(instrument.question_schema)||!instrument.question_schema.length){
    questionnaire.append(make("p",{class:"notice warning"},"The exact approved questionnaire could not be loaded. Response entry remains locked."));
    return;
   }
   questionnaire.append(make("h5",{},instrument.title+" · Version "+instrument.instrument_version));
   questionnaire.append(make("p",{class:"hint"},instrument.question_schema.length+" approved questions. Required questions must be completed."));
   for(const q of instrument.question_schema){
    const field=make("fieldset",{class:"research-response-question"});
    field.append(make("legend",{},q.label+(q.required?" *":"")));
    if(q.type==="boolean"||q.type==="single_choice"){
     const select=make("select",{name:q.id});
     select.append(make("option",{value:""},"Choose an answer"));
     const choices=q.type==="boolean"?[["true","Yes"],["false","No"]]:q.options.map(x=>[x,x]);
     for(const [value,label] of choices)select.append(make("option",{value},label));
     field.append(select);
    }else if(q.type==="multi_choice"){
     const choices=make("div",{class:"research-response-choice-list"});
     for(const option of q.options||[]){
      const label=make("label",{class:"research-response-choice"});
      const input=make("input",{type:"checkbox",name:q.id,value:option});
      label.append(input,document.createTextNode(option));choices.append(label);
     }
     field.append(choices);
    }else{
     const input=make(q.type==="text"?"textarea":"input",{name:q.id});
     if(q.type==="integer"||q.type==="decimal"){input.type="number";input.step=q.type==="integer"?"1":"any";}
     else if(q.type==="date")input.type="date";
     else{input.rows=2;input.maxLength=4000;}
     if(q.required)input.required=true;
     field.append(input);
    }
    field.dataset.questionId=q.id;
    field.dataset.questionType=q.type;
    field.dataset.required=String(!!q.required);
    questionnaire.append(field);
   }
   hideReview();
  }
  function collectAnswers(){
   const answers={};
   for(const q of selectedInstrument?.question_schema||[]){
    const field=[...questionnaire.querySelectorAll("fieldset")].find(x=>x.dataset.questionId===q.id);
    if(!field)throw new Error("A questionnaire field is missing.");
    let value;
    if(q.type==="multi_choice"){
     value=[...field.querySelectorAll('input[type="checkbox"]:checked')].map(x=>x.value);
    }else{
     const input=field.querySelector("[name]");
     value=input?.value??"";
     if(q.type==="boolean"){if(value!=="true"&&value!=="false")value="";else value=value==="true";}
     else if(q.type==="integer"||q.type==="decimal"){
      if(value==="")value="";
      else{const number=Number(value);if(!Number.isFinite(number)||(q.type==="integer"&&!Number.isSafeInteger(number)))throw new Error("Enter a valid "+q.type+" answer for: "+q.label);value=number;}
     }
    }
    const empty=value===""||(Array.isArray(value)&&value.length===0);
    if(q.required&&(empty||(typeof value==="string"&&!value.trim()))){
     throw new Error("Complete the required question: "+q.label);
    }
    if(!empty)answers[q.id]=value;
   }
   return answers;
  }
  function displayValue(value){
   if(Array.isArray(value))return value.join(", ");
   if(typeof value==="boolean")return value?"Yes":"No";
   return String(value);
  }
  function createIdempotencyKey(){
   if(window.crypto?.randomUUID)return window.crypto.randomUUID().replaceAll("-","");
   if(window.crypto?.getRandomValues){
    const bytes=new Uint8Array(16);window.crypto.getRandomValues(bytes);
    return [...bytes].map(x=>x.toString(16).padStart(2,"0")).join("");
   }
   throw new Error("A secure random key is unavailable in this browser.");
  }
  function currentSelection(){
   const assignment=assignments.find(x=>x.id===assignmentSelect.value);
   if(!assignment)return null;
   const authorization=authorizations.find(x=>x.id===assignment.fieldwork_authorization_id);
   const consent=consents.find(x=>x.id===consentSelect.value);
   const instrument=instruments.find(x=>x.id===authorization?.instrument_id
    &&x.study_id===authorization?.study_id
    &&x.instrument_version===authorization?.instrument_version
    &&x.content_digest===authorization?.instrument_digest
    &&x.status==="approved");
   return {assignment,authorization,consent,instrument};
  }
  async function load(){
   resetQuestions();form.hidden=true;receipt.textContent="";
   const [assignmentResult,authorizationResult,consentResult,instrumentResult,responseResult]=await Promise.all([
    client.from("research_enumerator_assignments")
     .select("id,study_id,fieldwork_authorization_id,enumerator_user_id,assignment_start,assignment_end,status")
     .eq("vdc_id",vdcId).eq("enumerator_user_id",userId).eq("status","active"),
    client.from("research_fieldwork_authorizations")
     .select("id,study_id,instrument_id,instrument_version,instrument_digest,status,fieldwork_start,fieldwork_end")
     .eq("vdc_id",vdcId).eq("status","authorized"),
    client.from("research_participant_consents")
     .select("id,study_id,fieldwork_authorization_id,instrument_id,instrument_version,instrument_digest,participant_ref,consent_version,consent_decision,withdrawn_at")
     .eq("vdc_id",vdcId).eq("consent_decision","agreed"),
    client.from("research_instruments")
     .select("id,study_id,instrument_version,content_digest,title,question_schema,status")
     .eq("vdc_id",vdcId).eq("status","approved"),
    client.from("research_response_submissions")
     .select("id,study_id,instrument_version,submitted_at")
     .eq("vdc_id",vdcId).eq("enumerator_user_id",userId).order("submitted_at",{ascending:false})
   ]);
   const failures=[assignmentResult,authorizationResult,consentResult,instrumentResult,responseResult].filter(x=>x.error);
   if(failures.length){
    say("Assigned response services could not be verified. Response entry is locked; refresh after access or connectivity is restored.","warning");
    list.replaceChildren(make("p",{class:"hint"},"Response history is unavailable."));
    return;
   }
   const date=today();
   assignments=(assignmentResult.data||[]).filter(x=>x.enumerator_user_id===userId&&x.status==="active"
    &&x.assignment_start<=date&&x.assignment_end>=date);
   authorizations=(authorizationResult.data||[]).filter(x=>x.status==="authorized"
    &&x.fieldwork_start<=date&&x.fieldwork_end>=date);
   consents=(consentResult.data||[]).filter(x=>x.consent_decision==="agreed"&&!x.withdrawn_at);
   instruments=(instrumentResult.data||[]).filter(x=>x.status==="approved");
   assignmentSelect.replaceChildren(make("option",{value:""},"Choose your active assignment"));
   consentSelect.replaceChildren(make("option",{value:""},"Choose an active consent record"));
   selectedAuthorization=null;
   const eligible=[];
   for(const a of assignments){
    const auth=authorizations.find(x=>x.id===a.fieldwork_authorization_id&&x.study_id===a.study_id);
    const instrument=auth&&instruments.find(x=>x.id===auth.instrument_id&&x.study_id===auth.study_id
     &&x.instrument_version===auth.instrument_version&&x.content_digest===auth.instrument_digest);
    if(!auth||!instrument)continue;
    eligible.push(a);
    assignmentSelect.append(make("option",{value:a.id},"Study "+a.study_id.slice(0,8)+" · "+a.assignment_start+" to "+a.assignment_end));
   }
   list.replaceChildren();
   for(const row of responseResult.data||[]){
    const card=make("article",{class:"research-study-card"});
    card.append(make("p",{},"Receipt: "+row.id));
    card.append(make("small",{},"Submitted: "+(row.submitted_at?new Date(row.submitted_at).toLocaleString():"Time unavailable")+" · Instrument "+row.instrument_version));
    list.append(card);
   }
   if(!responseResult.data?.length)list.append(make("p",{class:"hint"},"No response receipts are available for this active assignment."));
   form.hidden=eligible.length===0;
   if(!eligible.length){
    say("No active assignment with an approved, currently authorised questionnaire is available. Response entry is locked.","warning");
    return;
   }
   say("Active assignment and exact approved questionnaire verified. Choose an active consent record before answering.","success");
  }
  assignmentSelect.addEventListener("change",()=>{
   resetQuestions();selectedAuthorization=null;
   const assignment=assignments.find(x=>x.id===assignmentSelect.value);
   selectedAuthorization=authorizations.find(x=>x.id===assignment?.fieldwork_authorization_id&&x.study_id===assignment?.study_id)||null;
   populateConsentOptions();
   if(!selectedAuthorization)say("Choose an active assignment with current fieldwork authorization.","warning");
   else say("Assignment verified. Select the participant's active consent record.","success");
  },{signal:controller.signal});
  consentSelect.addEventListener("change",()=>{
   resetQuestions();
   const selected=currentSelection();
   if(!selected?.authorization||!selected?.consent||selected.consent.withdrawn_at
    ||selected.consent.consent_decision!=="agreed"||!selected.instrument){
    say("A matching active consent and exact approved questionnaire are required. Response entry remains locked.","warning");
    return;
   }
   renderQuestionnaire(selected.instrument);
   say("Consent and approved instrument match. Complete the questionnaire, then review before submission.","success");
  },{signal:controller.signal});
  reviewButton.addEventListener("click",()=>{
   try{
    const selected=currentSelection();
    if(!selected?.assignment||!selected.authorization||!selected.consent||!selected.instrument
     ||selected.consent.withdrawn_at||selected.consent.consent_decision!=="agreed"){
     say("Select an active assignment and matching active consent before review.","warning");return;
    }
    const answers=collectAnswers();
    reviewSummary.replaceChildren();
    for(const q of selected.instrument.question_schema){
     const value=Object.prototype.hasOwnProperty.call(answers,q.id)?displayValue(answers[q.id]):"Not answered (optional)";
     const row=make("p");row.append(make("strong",{},q.label+": "),document.createTextNode(value));reviewSummary.append(row);
    }
    review.hidden=false;
    form.querySelectorAll("input,select,textarea").forEach(x=>x.disabled=true);
    pendingSubmission={answers,canonical:JSON.stringify(answers),key:pendingSubmission?.canonical===JSON.stringify(answers)?pendingSubmission.key:createIdempotencyKey()};
    say("Review the answers below. Nothing has been submitted yet.","success");
   }catch(error){hideReview();say(error.message||"Please review the required answers.","warning");}
  },{signal:controller.signal});
  editButton.addEventListener("click",()=>{hideReview();say("Edit the answers, then review them again before submission.","info");},{signal:controller.signal});
  submitButton.addEventListener("click",async()=>{
   const selected=currentSelection();
   if(!selected?.assignment||!selected?.authorization||!selected?.consent||!selected?.instrument
    ||selected.consent.withdrawn_at||selected.consent.consent_decision!=="agreed"||!pendingSubmission){
    say("Review a complete response against active consent before submission.","warning");return;
   }
   submitButton.disabled=true;reviewButton.disabled=true;
   say("Submitting the response securely...","info");
   try{
    const result=await client.rpc("research_submit_response",{
     p_vdc_id:vdcId,p_fieldwork_authorization_id:selected.authorization.id,
     p_consent_id:selected.consent.id,p_answers:pendingSubmission.answers,
     p_idempotency_key:pendingSubmission.key
    });
    if(result.error){
     say("Response was not accepted. Check consent, fieldwork, assignment and questionnaire status; no success receipt was issued.","error");
     return;
    }
    if(!result.data){
     say("The service returned no response receipt. Refresh the response register before retrying.","error");return;
    }
    const receiptId=String(result.data);
    pendingSubmission=null;
    receipt.textContent="Success: response submitted. Receipt reference: "+receiptId;
    receipt.dataset.state="success";
    form.reset();resetQuestions();
    await load();
    receipt.textContent="Success: response submitted. Receipt reference: "+receiptId;
    receipt.dataset.state="success";
    say("Response receipt confirmed. No offline copy was created.","success");
   }catch{
    say("The result could not be confirmed. Keep the answers unchanged and retry to use the same idempotency key, or refresh the receipt register first.","warning");
   }finally{
    submitButton.disabled=false;reviewButton.disabled=false;
   }
  },{signal:controller.signal});
  window.refreshResearchResponseWorkspace=load;
  await load();
 };
})();


// Independent Auditor workspace for participant withdrawal disposition cases.
// The Auditor can record a recommendation, never execute deletion/anonymisation.
(function(){
 "use strict";
 const previous=window.initializeResearchModule;
 if(typeof previous!=="function"||window.__researchDispositionReviewUiLoaded)return;
 window.__researchDispositionReviewUiLoaded=true;
 const node=(tag,attrs={},value)=>{
  const el=document.createElement(tag);
  for(const [key,val] of Object.entries(attrs)){
   if(key==="class")el.className=val;else el.setAttribute(key,String(val));
  }
  if(value!==undefined)el.textContent=value;
  return el;
 };
 window.initializeResearchModule=async function(context={}){
  await previous(context);
  const client=context?.supabaseClient,vdcId=context?.vdcId,userId=context?.user?.id;
  if(!client||!vdcId||!userId)return;
  let permissions=[];
  try{
   const result=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});
   if(result.error||!Array.isArray(result.data))return;
   permissions=result.data.map(x=>x.permission_code);
  }catch{return;}
  const canReview=permissions.includes("review_research_response_disposition");
  const canRead=permissions.includes("audit_research_history");
  if(!canReview||!canRead)return;
  const panel=document.querySelector('[data-research-panel="fieldwork"]');
  if(!panel)return;
  let section=panel.querySelector("#researchResponseDispositionAuditorWorkspace");
  if(!section){
   section=node("section",{id:"researchResponseDispositionAuditorWorkspace",class:"research-study-section"});
   section.append(node("h4",{},"Auditor review — participant withdrawal requests"));
   section.append(node("p",{class:"notice warning"},
    "Review pseudonymous cases independently. Record a recommendation with a reason. This action does not authorise deletion, anonymisation or any change to collected answers."));
   section.append(node("p",{id:"researchResponseDispositionAuditorMessage",class:"notice",role:"status","aria-live":"polite"},"Loading withdrawal review cases..."));
   section.append(node("div",{id:"researchResponseDispositionAuditorCases",class:"research-study-list"}));
   panel.append(section);
  }
  const message=section.querySelector("#researchResponseDispositionAuditorMessage");
  const list=section.querySelector("#researchResponseDispositionAuditorCases");
  section.__abort?.abort();
  const controller=new AbortController();section.__abort=controller;
  const say=(text,state="info")=>{message.textContent=text;message.dataset.state=state;};
  async function load(){
   say("Loading Auditor-only review cases...");
   list.replaceChildren();
   const [casesResult,reviewsResult]=await Promise.all([
    client.from("research_response_disposition_cases")
     .select("id,study_id,participant_ref,case_type,status,opened_at")
     .eq("vdc_id",vdcId).order("opened_at",{ascending:false}),
    client.from("research_response_disposition_reviews")
     .select("id,case_id,recommendation,rationale,reviewed_at")
     .eq("vdc_id",vdcId)
   ]);
   if(casesResult.error||reviewsResult.error){
    say("Review register unavailable. Access remains read-only; refresh after permissions or connectivity are restored.","error");return;
   }
   const reviews=new Map((reviewsResult.data||[]).map(x=>[x.case_id,x]));
   const cases=casesResult.data||[];
   if(!cases.length){list.append(node("p",{class:"hint"},"There are no participant withdrawal cases awaiting review."));say("Auditor review register checked.","success");return;}
   for(const item of cases){
    const card=node("article",{class:"research-study-card"});
    card.append(node("h5",{},"Withdrawal review · "+item.participant_ref));
    card.append(node("p",{},"Study reference: "+item.study_id+" · Opened: "+(item.opened_at?new Date(item.opened_at).toLocaleString():"time unavailable")));
    card.append(node("p",{class:"hint"},"Case status: "+item.status.replaceAll("_"," ")));
    const existing=reviews.get(item.id);
    if(existing){
     card.append(node("p",{class:"notice success"},"Auditor recommendation recorded: "+existing.recommendation.replaceAll("_"," ")));
     card.append(node("p",{},"Rationale: "+existing.rationale));
     card.append(node("p",{class:"hint"},"Recorded: "+new Date(existing.reviewed_at).toLocaleString()+". The case remains open for a separate authorised data-controller decision."));
    }else{
     const form=node("form",{class:"research-study-form"});
     const recommendationLabel=node("label",{},"Auditor recommendation");
     const recommendation=node("select",{name:"recommendation",required:"required"});
     recommendation.append(node("option",{value:""},"Choose a recommendation"));
     for(const [value,label] of [
      ["retain_restricted_pending_data_controller_decision","Retain under restricted access pending data-controller decision"],
      ["consider_anonymisation_subject_to_legal_and_ethics_review","Consider anonymisation, subject to legal and ethics review"],
      ["consider_deletion_subject_to_legal_and_ethics_review","Consider deletion, subject to legal and ethics review"],
      ["insufficient_information_request_further_review","Insufficient information — request further review"]
     ])recommendation.append(node("option",{value},label));
     recommendationLabel.append(recommendation);
     const rationaleLabel=node("label",{},"Reason for recommendation (20–2,000 characters)");
     const rationale=node("textarea",{name:"rationale",required:"required",minlength:"20",maxlength:"2000",rows:"3"});
     rationaleLabel.append(rationale);
     const submit=node("button",{type:"submit",class:"primary"},"Record Auditor recommendation");
     form.append(recommendationLabel,rationaleLabel,submit);
     form.addEventListener("submit",async event=>{
      event.preventDefault();submit.disabled=true;
      const rec=recommendation.value,reason=rationale.value.trim();
      if(!rec||reason.length<20||reason.length>2000){say("Choose a recommendation and provide a reason of 20–2,000 characters.","warning");submit.disabled=false;return;}
      try{
       const result=await client.rpc("research_record_response_disposition_review",{
        p_vdc_id:vdcId,p_case_id:item.id,p_recommendation:rec,p_rationale:reason
       });
       if(result.error){say("Recommendation was not recorded. Confirm independent Auditor permission and case status.","error");submit.disabled=false;return;}
       await load();
       say("Success: Auditor recommendation recorded in the immutable review history. No existing response was altered.","success");
      }catch{
       say("The result could not be confirmed. Refresh the case register before retrying.","warning");submit.disabled=false;
      }
     },{signal:controller.signal});
     card.append(form);
    }
    list.append(card);
   }
   say("Auditor review register loaded. Recommendations are advisory and cannot change respondent data.","success");
  }
  window.refreshResearchDispositionReviewWorkspace=load;
  await load();
 };
})();


// Separate data-controller stage: Secretary General proposes; Chairperson independently endorses/rejects.
// This workflow records a governance decision only and never changes, anonymises or deletes responses.
(function(){
 "use strict";
 const previous=window.initializeResearchModule;
 if(typeof previous!=="function"||window.__researchDispositionControllerUiLoaded)return;
 window.__researchDispositionControllerUiLoaded=true;
 const node=(tag,attrs={},value)=>{
  const el=document.createElement(tag);
  for(const [key,val] of Object.entries(attrs)){
   if(key==="class")el.className=val;else el.setAttribute(key,String(val));
  }
  if(value!==undefined)el.textContent=value;
  return el;
 };
 window.initializeResearchModule=async function(context={}){
  await previous(context);
  const client=context?.supabaseClient,vdcId=context?.vdcId,userId=context?.user?.id;
  if(!client||!vdcId||!userId)return;
  let permissions=[];
  try{
   const result=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});
   if(result.error||!Array.isArray(result.data))return;
   permissions=result.data.map(x=>x.permission_code);
  }catch{return;}
  const canPropose=permissions.includes("propose_research_response_disposition");
  const canApprove=permissions.includes("approve_research_response_disposition");
  if(!canPropose&&!canApprove)return;
  const panel=document.querySelector('[data-research-panel="fieldwork"]');
  if(!panel)return;
  let section=panel.querySelector("#researchResponseDispositionControllerWorkspace");
  if(!section){
   section=node("section",{id:"researchResponseDispositionControllerWorkspace",class:"research-study-section"});
   section.append(node("h4",{},"Data-controller decision — withdrawal cases"));
   section.append(node("p",{class:"notice warning"},
    "Secretary General proposes a reasoned, non-destructive decision. Chairperson independently endorses or rejects it. An endorsement does not authorise anonymisation or deletion; legal, ethics and retention checks remain separate release gates."));
   section.append(node("p",{id:"researchResponseDispositionControllerMessage",class:"notice",role:"status","aria-live":"polite"},"Loading controller decision register..."));
   section.append(node("div",{id:"researchResponseDispositionControllerCases",class:"research-study-list"}));
   panel.append(section);
  }
  const message=section.querySelector("#researchResponseDispositionControllerMessage");
  const list=section.querySelector("#researchResponseDispositionControllerCases");
  section.__abort?.abort();
  const controller=new AbortController();section.__abort=controller;
  const say=(text,state="info")=>{message.textContent=text;message.dataset.state=state;};
  async function load(){
   say("Loading pseudonymous cases, Auditor recommendations and controller decisions...");
   list.replaceChildren();
   const [casesResult,reviewsResult,proposalsResult,endorsementsResult]=await Promise.all([
    client.from("research_response_disposition_cases").select("id,study_id,participant_ref,case_type,status,opened_at").eq("vdc_id",vdcId).order("opened_at",{ascending:false}),
    client.from("research_response_disposition_reviews").select("id,case_id,recommendation,rationale,reviewed_at").eq("vdc_id",vdcId),
    client.from("research_response_disposition_controller_proposals").select("id,case_id,decision,rationale,proposed_by,proposed_at").eq("vdc_id",vdcId),
    client.from("research_response_disposition_controller_endorsements").select("id,proposal_id,outcome,rationale,decided_by,decided_at").eq("vdc_id",vdcId)
   ]);
   if(casesResult.error||reviewsResult.error||proposalsResult.error||endorsementsResult.error){
    say("Controller register unavailable. No decision was submitted; check permissions and connectivity.","error");return;
   }
   const reviews=new Map((reviewsResult.data||[]).map(x=>[x.case_id,x]));
   const proposals=new Map((proposalsResult.data||[]).map(x=>[x.case_id,x]));
   const endorsements=new Map((endorsementsResult.data||[]).map(x=>[x.proposal_id,x]));
   const cases=casesResult.data||[];
   if(!cases.length){list.append(node("p",{class:"hint"},"No withdrawal review cases are available."));say("Controller register checked.","success");return;}
   const labels={
    retain_restricted:"Retain under restricted access",
    request_legal_ethics_review_before_anonymisation:"Request legal and ethics review before any possible anonymisation",
    request_legal_ethics_review_before_deletion:"Request legal and ethics review before any possible deletion",
    request_further_information:"Request further information"
   };
   for(const item of cases){
    const card=node("article",{class:"research-study-card"});
    card.append(node("h5",{},"Withdrawal case · "+item.participant_ref));
    card.append(node("p",{},"Study reference: "+item.study_id+" · Opened: "+(item.opened_at?new Date(item.opened_at).toLocaleString():"time unavailable")));
    card.append(node("p",{class:"hint"},"Case status: "+item.status.replaceAll("_"," ")));
    const review=reviews.get(item.id);
    if(!review){
     card.append(node("p",{class:"notice warning"},"Waiting for the independent Auditor recommendation. No controller decision can be proposed yet."));
    }else{
     card.append(node("p",{class:"notice"},"Auditor recommendation: "+review.recommendation.replaceAll("_"," ")));
     card.append(node("p",{},"Auditor rationale: "+review.rationale));
     const proposal=proposals.get(item.id);
     if(!proposal&&canPropose){
      const form=node("form",{class:"research-study-form"});
      const decisionLabel=node("label",{},"Secretary General proposed disposition");
      const decision=node("select",{name:"decision",required:"required"});
      decision.append(node("option",{value:""},"Choose a non-destructive decision"));
      for(const [value,label] of Object.entries(labels))decision.append(node("option",{value},label));
      decisionLabel.append(decision);
      const rationaleLabel=node("label",{},"Proposal rationale (20–2,000 characters)");
      const rationale=node("textarea",{name:"rationale",required:"required",minlength:"20",maxlength:"2000",rows:"3"});
      rationaleLabel.append(rationale);
      const submit=node("button",{type:"submit",class:"primary"},"Submit for Chairperson decision");
      form.append(decisionLabel,rationaleLabel,submit);
      form.addEventListener("submit",async event=>{
       event.preventDefault();submit.disabled=true;
       const choice=decision.value,reason=rationale.value.trim();
       if(!choice||reason.length<20||reason.length>2000){say("Choose a decision and provide a rationale of 20–2,000 characters.","warning");submit.disabled=false;return;}
       try{
        const result=await client.rpc("research_propose_response_disposition",{p_vdc_id:vdcId,p_case_id:item.id,p_decision:choice,p_rationale:reason});
        if(result.error){say("Proposal was not recorded. Confirm the independent Auditor review and Secretary General permission.","error");submit.disabled=false;return;}
        await load();say("Success: proposal recorded in the immutable controller register and sent for independent Chairperson decision.","success");
       }catch{say("The result could not be confirmed. Refresh the register before retrying.","warning");submit.disabled=false;}
      },{signal:controller.signal});
      card.append(form);
     }else if(proposal){
      card.append(node("p",{class:"notice"},"Secretary General proposal: "+(labels[proposal.decision]||proposal.decision)));
      card.append(node("p",{},"Proposal rationale: "+proposal.rationale));
      const endorsement=endorsements.get(proposal.id);
      if(endorsement){
       card.append(node("p",{class:endorsement.outcome==="endorsed"?"notice success":"notice warning"},"Chairperson outcome: "+endorsement.outcome));
       card.append(node("p",{},"Chairperson rationale: "+endorsement.rationale));
      }else if(canApprove){
       const form=node("form",{class:"research-study-form"});
       const rationaleLabel=node("label",{},"Independent Chairperson reason (5–2,000 characters)");
       const rationale=node("textarea",{name:"rationale",required:"required",minlength:"5",maxlength:"2000",rows:"3"});
       rationaleLabel.append(rationale);
       const endorse=node("button",{type:"submit",class:"primary"},"Endorse proposal");
       const reject=node("button",{type:"button"},"Reject proposal");
       form.append(rationaleLabel,endorse,reject);
       async function decide(outcome){
        const reason=rationale.value.trim();
        if(reason.length<5||reason.length>2000){say("Provide a reason of 5–2,000 characters.","warning");return;}
        endorse.disabled=true;reject.disabled=true;
        try{
         const result=await client.rpc("research_decide_response_disposition",{p_vdc_id:vdcId,p_proposal_id:proposal.id,p_outcome:outcome,p_rationale:reason});
         if(result.error){say("Chairperson decision was not recorded. Confirm independent approval permission and that this proposal is still pending.","error");endorse.disabled=false;reject.disabled=false;return;}
         await load();say("Success: Chairperson decision recorded in the immutable controller history. No response data was altered.","success");
        }catch{say("The result could not be confirmed. Refresh the register before retrying.","warning");endorse.disabled=false;reject.disabled=false;}
       }
       form.addEventListener("submit",event=>{event.preventDefault();decide("endorsed");},{signal:controller.signal});
       reject.addEventListener("click",()=>decide("rejected"),{signal:controller.signal});
       card.append(form);
      }else{
       card.append(node("p",{class:"hint"},"Awaiting independent Chairperson decision."));
      }
     }else{
      card.append(node("p",{class:"hint"},"Auditor review is recorded. Awaiting the Secretary General's reasoned proposal."));
     }
    }
    list.append(card);
   }
   say("Controller decision register loaded. All actions are append-only and non-destructive.","success");
  }
  window.refreshResearchDispositionControllerWorkspace=load;
  await load();
 };
})();


// Versioned respondent-answer corrections: original enumerator -> Auditor -> Secretary General.
// The proposer and Auditor can see the proposed value; the Secretary General sees metadata only.
(function(){
 "use strict";
 const previous=window.initializeResearchModule;
 if(typeof previous!=="function"||window.__researchResponseCorrectionUiLoaded)return;
 window.__researchResponseCorrectionUiLoaded=true;
 const node=(tag,attrs={},value)=>{
  const el=document.createElement(tag);
  for(const [key,val] of Object.entries(attrs)){
   if(key==="class")el.className=val;else el.setAttribute(key,String(val));
  }
  if(value!==undefined)el.textContent=value;
  return el;
 };
 const rows=result=>result?.error?null:(Array.isArray(result?.data)?result.data:[]);
 const label=value=>String(value??"").replaceAll("_"," ");
 window.initializeResearchModule=async function(context={}){
  await previous(context);
  const client=context?.supabaseClient,vdcId=context?.vdcId,userId=context?.user?.id;
  if(!client||!vdcId||!userId)return;
  let permissions=[];
  try{
   const result=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});
   if(result.error||!Array.isArray(result.data))return;
   permissions=result.data.map(x=>x.permission_code);
  }catch{return;}
  const canRequest=permissions.includes("request_research_response_correction");
  const canReview=permissions.includes("review_research_response_correction");
  const canApprove=permissions.includes("approve_research_response_correction");
  if(!canRequest&&!canReview&&!canApprove)return;
  const panel=document.querySelector('[data-research-panel="fieldwork"]');
  if(!panel)return;
  let section=panel.querySelector("#researchResponseCorrectionWorkspace");
  if(!section){
   section=node("section",{id:"researchResponseCorrectionWorkspace",class:"research-study-section"});
   section.append(node("h4",{},"Respondent answer corrections"));
   section.append(node("p",{class:"notice warning"},
    "Corrections never overwrite the original response. The original enumerator requests; an independent Auditor reviews; the Secretary General decides. Approved corrections become new, traceable versions."));
   section.append(node("p",{id:"researchResponseCorrectionMessage",class:"notice",role:"status","aria-live":"polite"},"Loading correction workspace..."));
   section.append(node("div",{id:"researchResponseCorrectionContent",class:"research-study-list"}));
   panel.append(section);
  }
  const message=section.querySelector("#researchResponseCorrectionMessage");
  const content=section.querySelector("#researchResponseCorrectionContent");
  section.__abort?.abort();
  const controller=new AbortController();section.__abort=controller;
  const say=(text,state="info")=>{message.textContent=text;message.dataset.state=state;};
  const query=async(table,selection,field,value)=>{
   let q=client.from(table).select(selection);
   if(field)q=q.eq(field,value);
   const result=await q;
   return rows(result);
  };
  async function loadRequester(){
   content.replaceChildren();
   const submissions=await query("research_response_submissions","id,study_id,submitted_at","vdc_id",vdcId);
   if(!submissions){say("Your response register is unavailable. No correction was submitted.","error");return;}
   const requests=await query("research_response_correction_requests","id,submission_id,answer_id,requester_user_id,reason,requested_at","vdc_id",vdcId);
   if(!requests){say("Correction request history is unavailable.","error");return;}
   const own=requests.filter(x=>x.requester_user_id===userId);
   const reviews=await query("research_response_correction_reviews","id,request_id,recommendation,rationale,reviewed_at","vdc_id",vdcId);
   const decisions=await query("research_response_correction_decisions","id,request_id,outcome,rationale,decided_at","vdc_id",vdcId);
   if(!reviews||!decisions){say("Correction review history is unavailable.","error");return;}
   const reviewMap=new Map(reviews.map(x=>[x.request_id,x]));
   const decisionMap=new Map(decisions.map(x=>[x.request_id,x]));
   const form=node("form",{class:"research-study-form"});
   const submissionLabel=node("label",{},"Your original response");
   const submission=node("select",{name:"submission",required:"required"});
   submission.append(node("option",{value:""},"Choose a response receipt"));
   for(const item of submissions)submission.append(node("option",{value:item.id},"Receipt "+item.id.slice(0,8)+" · "+(item.submitted_at?new Date(item.submitted_at).toLocaleString():"date unavailable")));
   submissionLabel.append(submission);
   const answerLabel=node("label",{},"Question to correct");
   const answer=node("select",{name:"answer",required:"required",disabled:"disabled"});
   answer.append(node("option",{value:""},"Choose a question"));
   answerLabel.append(answer);
   const current=node("p",{class:"hint","aria-live":"polite"},"Select a response to load its current answers.");
   const proposedLabel=node("label",{},"Correct answer");
   let proposedControl=node("input",{name:"proposed",required:"required",disabled:"disabled"});
   proposedLabel.append(proposedControl);
   const reasonLabel=node("label",{},"Why is this correction needed? (20–2,000 characters)");
   const reason=node("textarea",{name:"reason",required:"required",minlength:"20",maxlength:"2000",rows:"3",disabled:"disabled"});
   reasonLabel.append(reason);
   const submit=node("button",{type:"submit",class:"primary",disabled:"disabled"},"Submit correction request");
   form.append(submissionLabel,answerLabel,current,proposedLabel,reasonLabel,submit);
   content.append(form);
   let answerRows=[];
   let selectedAnswer=null;
   submission.addEventListener("change",async()=>{
    answer.disabled=true;proposedControl.disabled=true;reason.disabled=true;submit.disabled=true;
    answer.replaceChildren(node("option",{value:""},"Loading questions..."));
    selectedAnswer=null;answerRows=[];
    if(!submission.value)return;
    const result=await query("research_response_effective_answers","id,question_id,question_label,question_type,answer_value,revision_number","submission_id",submission.value);
    if(!result){say("Current answer versions could not be loaded.","error");return;}
    answerRows=result;
    answer.replaceChildren(node("option",{value:""},"Choose a question"));
    for(const item of answerRows)answer.append(node("option",{value:item.id},item.question_label+" · "+item.question_type));
    answer.disabled=false;
    say("Current answer versions loaded. Choose the answer that needs correction.","success");
   },{signal:controller.signal});
   answer.addEventListener("change",()=>{
    selectedAnswer=answerRows.find(x=>x.id===answer.value)||null;
    if(!selectedAnswer){proposed.disabled=true;reason.disabled=true;submit.disabled=true;current.textContent="Select a question.";return;}
    current.textContent="Current approved value: "+JSON.stringify(selectedAnswer.answer_value)+" · version "+selectedAnswer.revision_number;
    // Rebuild the answer control to match the question type without HTML injection.
    const replacement=selectedAnswer.question_type==="boolean"
     ? node("select",{name:"proposed",required:"required"})
     : selectedAnswer.question_type==="multi_choice"
      ? node("textarea",{name:"proposed",required:"required",rows:"2",placeholder:"Comma-separated options"})
      : node("input",{name:"proposed",required:"required",type:selectedAnswer.question_type==="integer"||selectedAnswer.question_type==="decimal"?"number":"text"});
    if(selectedAnswer.question_type==="integer")replacement.step="1";
    if(selectedAnswer.question_type==="decimal")replacement.step="any";
    if(selectedAnswer.question_type==="boolean"){
     replacement.append(node("option",{value:""},"Choose true or false"),node("option",{value:"true"},"True"),node("option",{value:"false"},"False"));
    }
    proposedControl.replaceWith(replacement);
    proposedControl=replacement;
    proposedControl.value="";
    reason.disabled=false;submit.disabled=false;
   },{signal:controller.signal});
   form.addEventListener("submit",async event=>{
    event.preventDefault();
    const input=form.querySelector('[name="proposed"]');
    const textValue=input?.value??"";
    const why=reason.value.trim();
    if(!selectedAnswer||!textValue||why.length<20||why.length>2000){say("Select an answer, enter its corrected value, and provide a reason of 20–2,000 characters.","warning");return;}
    let value;
    try{
     if(selectedAnswer.question_type==="integer"){value=Number(textValue);if(!Number.isInteger(value))throw new Error();}
     else if(selectedAnswer.question_type==="decimal"){value=Number(textValue);if(!Number.isFinite(value))throw new Error();}
     else if(selectedAnswer.question_type==="boolean")value=textValue==="true"?true:textValue==="false"?false:(()=>{throw new Error();})();
     else if(selectedAnswer.question_type==="multi_choice")value=textValue.split(",").map(x=>x.trim()).filter(Boolean);
     else value=textValue;
    }catch{say("The replacement value does not match the question type.","warning");return;}
    submit.disabled=true;
    try{
     const result=await client.rpc("research_request_response_correction",{
      p_vdc_id:vdcId,p_submission_id:submission.value,p_answer_id:selectedAnswer.id,p_proposed_answer:value,p_reason:why
     });
     if(result.error){say("Correction request was not recorded. Confirm this is your own response, captured under a valid assignment and authorization, and that consent has not been withdrawn.","error");submit.disabled=false;return;}
     await load();say("Success: correction request recorded. Your original answer remains unchanged while it goes through independent review.","success");
    }catch{say("The result could not be confirmed. Refresh the correction register before retrying.","warning");submit.disabled=false;}
   },{signal:controller.signal});
   content.append(node("h5",{},"Your correction history"));
   for(const item of own){
    const card=node("article",{class:"research-study-card"});
    card.append(node("p",{},"Correction request · "+item.id.slice(0,8)));
    card.append(node("p",{},"Reason: "+item.reason));
    const review=reviewMap.get(item.id),decision=decisionMap.get(item.id);
    card.append(node("p",{class:"hint"},review?"Auditor: "+label(review.recommendation):"Awaiting Auditor review"));
    if(decision)card.append(node("p",{class:decision.outcome==="approved"?"notice success":"notice warning"},"Secretary General decision: "+decision.outcome));
    else if(review)card.append(node("p",{class:"hint"},"Awaiting Secretary General decision"));
    content.append(card);
   }
   if(!own.length)content.append(node("p",{class:"hint"},"You have not requested any answer corrections."));
   say("Your correction workspace is ready. Only your own original submissions can be amended.","success");
  }
  async function loadAuditor(){
   content.replaceChildren();
   const [requests,reviews,decisions]=await Promise.all([
    query("research_response_correction_requests","id,submission_id,answer_id,requester_user_id,reason,requested_at","vdc_id",vdcId),
    query("research_response_correction_reviews","id,request_id,reviewer_user_id,recommendation,rationale,reviewed_at","vdc_id",vdcId),
    query("research_response_correction_decisions","id,request_id,outcome,rationale,decided_at","vdc_id",vdcId)
   ]);
   if(!requests||!reviews||!decisions){say("Auditor correction register is unavailable.","error");return;}
   const reviewMap=new Map(reviews.map(x=>[x.request_id,x]));
   const decisionMap=new Map(decisions.map(x=>[x.request_id,x]));
   for(const item of requests){
    const card=node("article",{class:"research-study-card"});
    card.append(node("h5",{},"Correction review · "+item.id.slice(0,8)));
    card.append(node("p",{},"Question reference: "+item.answer_id));
    card.append(node("p",{},"Enumerator's reason: "+item.reason));
    const existing=reviewMap.get(item.id),decision=decisionMap.get(item.id);
    if(existing){
     card.append(node("p",{class:"notice success"},"Auditor recommendation: "+label(existing.recommendation)));
     card.append(node("p",{},"Auditor rationale: "+existing.rationale));
    }else{
     const valueResult=await client.rpc("research_get_response_correction_value",{p_vdc_id:vdcId,p_request_id:item.id});
     if(valueResult.error){card.append(node("p",{class:"notice error"},"Proposed value unavailable to this Auditor account."));content.append(card);continue;}
     card.append(node("p",{},"Proposed replacement value: "+JSON.stringify(valueResult.data)));
     const form=node("form",{class:"research-study-form"});
     const choice=node("select",{name:"recommendation",required:"required"});
     choice.append(node("option",{value:""},"Choose an Auditor recommendation"),
      node("option",{value:"recommend_approval"},"Recommend approval"),
      node("option",{value:"recommend_rejection"},"Recommend rejection"));
     const reason=node("textarea",{name:"rationale",required:"required",minlength:"20",maxlength:"2000",rows:"3",placeholder:"Explain your independent assessment"});
     const submit=node("button",{type:"submit",class:"primary"},"Record Auditor review");
     form.append(node("label",{},"Recommendation"),choice,node("label",{},"Auditor rationale (20–2,000 characters)"),reason,submit);
     form.addEventListener("submit",async event=>{
      event.preventDefault();submit.disabled=true;
      if(!choice.value||reason.value.trim().length<20){say("Choose a recommendation and provide a reason of at least 20 characters.","warning");submit.disabled=false;return;}
      const result=await client.rpc("research_review_response_correction",{p_vdc_id:vdcId,p_request_id:item.id,p_recommendation:choice.value,p_rationale:reason.value.trim()});
      if(result.error){say("Auditor review was not recorded. Check your permission and whether the request is already reviewed.","error");submit.disabled=false;return;}
      await load();say("Success: independent Auditor review recorded. The original answer is still preserved.","success");
     },{signal:controller.signal});
     card.append(form);
    }
    if(decision)card.append(node("p",{class:decision.outcome==="approved"?"notice success":"notice warning"},"Secretary General decision: "+decision.outcome));
    content.append(card);
   }
   if(!requests.length)content.append(node("p",{class:"hint"},"No respondent-answer correction requests are awaiting review."));
   say("Auditor correction register loaded. Proposed values are available only through the permission-checked review action.","success");
  }
  async function loadController(){
   content.replaceChildren();
   const [requests,reviews,decisions]=await Promise.all([
    query("research_response_correction_requests","id,submission_id,answer_id,requester_user_id,reason,requested_at","vdc_id",vdcId),
    query("research_response_correction_reviews","id,request_id,recommendation,rationale,reviewed_at","vdc_id",vdcId),
    query("research_response_correction_decisions","id,request_id,outcome,rationale,decided_at","vdc_id",vdcId)
   ]);
   if(!requests||!reviews||!decisions){say("Secretary General correction register is unavailable.","error");return;}
   const reviewMap=new Map(reviews.map(x=>[x.request_id,x]));
   const decisionMap=new Map(decisions.map(x=>[x.request_id,x]));
   for(const item of requests){
    const card=node("article",{class:"research-study-card"});
    card.append(node("h5",{},"Correction decision · "+item.id.slice(0,8)));
    card.append(node("p",{},"Question reference: "+item.answer_id));
    card.append(node("p",{},"Enumerator's reason: "+item.reason));
    card.append(node("p",{class:"hint"},"Privacy: proposed answer values are not displayed in this governance workspace."));
    const review=reviewMap.get(item.id),decision=decisionMap.get(item.id);
    if(review){
     card.append(node("p",{},"Auditor recommendation: "+label(review.recommendation)));
     card.append(node("p",{},"Auditor rationale: "+review.rationale));
    }else card.append(node("p",{class:"notice warning"},"Waiting for independent Auditor review."));
    if(decision){
     card.append(node("p",{class:decision.outcome==="approved"?"notice success":"notice warning"},"Decision: "+decision.outcome));
     card.append(node("p",{},"Secretary General rationale: "+decision.rationale));
    }else if(review){
     const form=node("form",{class:"research-study-form"});
     const reason=node("textarea",{name:"rationale",required:"required",minlength:"20",maxlength:"2000",rows:"3",placeholder:"Explain the governance decision"});
     const approve=node("button",{type:"submit",class:"primary"},"Approve and append corrected version");
     approve.disabled=review.recommendation!=="recommend_approval";
     const reject=node("button",{type:"button"},"Reject correction");
     form.append(node("label",{},"Secretary General rationale (20–2,000 characters)"),reason,approve,reject);
     async function decide(outcome){
      if(reason.value.trim().length<20){say("Provide a reason of 20–2,000 characters.","warning");return;}
      approve.disabled=true;reject.disabled=true;
      const result=await client.rpc("research_decide_response_correction",{p_vdc_id:vdcId,p_request_id:item.id,p_outcome:outcome,p_rationale:reason.value.trim()});
      if(result.error){say("Decision was not recorded. Approval requires an independent Auditor recommendation for approval.","error");approve.disabled=false;reject.disabled=false;return;}
      await load();say(outcome==="approved"?"Success: corrected answer appended as a new immutable version; original preserved.":"Success: correction rejected and recorded; original answer preserved.","success");
     }
     form.addEventListener("submit",event=>{event.preventDefault();decide("approved");},{signal:controller.signal});
     reject.addEventListener("click",()=>decide("rejected"),{signal:controller.signal});
     card.append(form);
    }
    content.append(card);
   }
   if(!requests.length)content.append(node("p",{class:"hint"},"No correction decisions are awaiting action."));
   say("Secretary General decision workspace loaded. Raw respondent answers and proposed replacements remain hidden.","success");
  }
  async function load(){
   content.replaceChildren();
   if(canRequest)await loadRequester();
   if(canReview)await loadAuditor();
   if(canApprove)await loadController();
  }
  try{
   await load();
  }catch{
   say("Correction workspace could not be loaded. No correction action was submitted.","error");
  }
 };
})();

(function(){
 const previous=window.initializeResearchModule;
 window.initializeResearchModule=async function(context={}){
  const panel=document.querySelector('[data-research-panel="reports"]');
  const contextKey=String(context.user?.id||"")+"|"+String(context.vdcId||"");
  if(panel){
   panel.dataset.aggregateReportContext=contextKey;
   const staleWorkspace=panel.querySelector("#researchAggregateReportsWorkspace");
   const staleLocked=panel.querySelector("#researchReportsLockedNote");
   const staleDetail=panel.querySelector("#researchAggregateReportDetail");
   const staleList=panel.querySelector("#researchAggregateReportsList");
   if(staleWorkspace)staleWorkspace.hidden=true;
   if(staleLocked)staleLocked.hidden=false;
   if(staleDetail)staleDetail.hidden=true;
   if(staleList)staleList.replaceChildren();
  }
  await previous(context);
  if(!panel||panel.dataset.aggregateReportContext!==contextKey)return;
  const client=context.supabaseClient,user=context.user,vdcId=context.vdcId;
  if(!client||!user?.id||!vdcId)return;
  const workspace=panel.querySelector("#researchAggregateReportsWorkspace");
  const locked=panel.querySelector("#researchReportsLockedNote");
  const message=panel.querySelector("#researchReportsMessage");
  const generateForm=panel.querySelector("#researchAggregateReportForm");
  const studySelect=panel.querySelector("#researchReportStudy");
  const instrumentSelect=panel.querySelector("#researchReportInstrument");
  const list=panel.querySelector("#researchAggregateReportsList");
  const detail=panel.querySelector("#researchAggregateReportDetail");
  const summary=panel.querySelector("#researchAggregateReportSummary");
  const reviewForm=panel.querySelector("#researchAggregateReportReviewForm");
  const endorsementForm=panel.querySelector("#researchAggregateReportEndorsementForm");
  if(!workspace||!locked||!message||!generateForm||!studySelect||!instrumentSelect||!list||!detail||!summary||!reviewForm||!endorsementForm)return;
  if(panel.__aggregateReportController)panel.__aggregateReportController.abort();
  const controller=new AbortController();
  panel.__aggregateReportController=controller;
  const signal=controller.signal;
  const isCurrent=()=>!signal.aborted&&panel.dataset.aggregateReportContext===contextKey;
  workspace.hidden=true;locked.hidden=false;detail.hidden=true;
  list.replaceChildren();summary.replaceChildren();message.textContent="Checking aggregate-report permissions...";
  message.dataset.state="info";

  let permissions=[];
  try{
   const result=await client.rpc("get_my_vdc_permissions",{target_vdc_id:vdcId});
   if(!isCurrent())return;
   if(result.error)throw result.error;
   permissions=(result.data||[]).map(x=>x.permission_code);
  }catch{
   if(!isCurrent())return;
   message.textContent="Report access could not be verified. No report data was loaded.";
   message.dataset.state="error";return;
  }
  const canPrepare=permissions.includes("prepare_research_reports");
  const canReview=permissions.includes("review_research_reports");
  const canEndorse=permissions.includes("endorse_research_reports");
  const canRead=canPrepare||canReview||canEndorse||permissions.includes("audit_research_history");
  if(!canRead){
   message.textContent="This account has no aggregate-report permission.";
   message.dataset.state="warning";return;
  }
  locked.hidden=true;workspace.hidden=false;generateForm.hidden=!canPrepare;

  const addText=(parent,tag,content,className)=>{
   const el=document.createElement(tag);el.textContent=String(content??"");if(className)el.className=className;parent.append(el);return el;
  };
  const option=(value,label)=>{const el=document.createElement("option");el.value=value;el.textContent=label;return el;};
  const say=(text,state="info")=>{message.textContent=text;message.dataset.state=state;};
  let currentReportId=null;
  let reportRows=[];
  async function loadInstruments(){
   instrumentSelect.replaceChildren(option("","Select an approved questionnaire"));
   if(!studySelect.value)return;
   try{
    const result=await client.from("research_instruments")
     .select("id,study_id,instrument_code,instrument_version,title,status")
     .eq("vdc_id",vdcId).eq("study_id",studySelect.value).eq("status","approved")
     .order("instrument_code",{ascending:true});
    if(!isCurrent())return;
    if(result.error)throw result.error;
    (result.data||[]).filter(x=>x.status==="approved").forEach(x=>{
     instrumentSelect.append(option(x.id,x.instrument_code+" · v"+x.instrument_version+" · "+x.title));
    });
    if(instrumentSelect.options.length===1)addText(generateForm,"p","No approved questionnaire is available for this study.","hint");
   }catch{if(!isCurrent())return;say("Approved questionnaires could not be loaded. Check the instrument register and retry.","error");}
  }
  async function loadStudies(){
   studySelect.replaceChildren(option("","Select an approved study"));
   try{
    const result=await client.rpc("research_list_studies",{p_vdc_id:vdcId});
    if(!isCurrent())return;
    if(result.error)throw result.error;
    (result.data||[]).filter(x=>x.status==="approved").forEach(x=>{
     studySelect.append(option(x.id,x.study_code+" · "+x.title));
    });
    if(studySelect.options.length===1)addText(generateForm,"p","No approved study is available for reporting.","hint");
    await loadInstruments();
   }catch{if(!isCurrent())return;say("Approved studies could not be loaded. No report was generated.","error");}
  }
  function renderReportList(){
   list.replaceChildren();
   if(!reportRows.length){addText(list,"p","No aggregate report drafts have been generated yet.","hint");return;}
   reportRows.forEach(row=>{
    const card=document.createElement("article");card.className="research-overview-card";
    addText(card,"strong",row.study_code+" · "+row.instrument_code+" v"+row.instrument_version);
    addText(card,"p",row.study_title||"Research study");
    addText(card,"p","Generated "+(row.generated_at?new Date(row.generated_at).toLocaleString():"date unavailable"));
    addText(card,"p","Auditor review: "+(row.review_outcome||"pending")+" · Chairperson endorsement: "+(row.endorsement_outcome||"pending"));
    const open=document.createElement("button");open.type="button";open.className="secondary";open.textContent="Open aggregate report";
    open.addEventListener("click",()=>openReport(row.report_id),{signal});
    card.append(open);list.append(card);
   });
  }
  async function loadReportList(){
   list.replaceChildren();addText(list,"p","Loading aggregate report drafts...","hint");
   try{
    const result=await client.rpc("research_list_aggregate_reports",{p_vdc_id:vdcId});
    if(!isCurrent())return;
    if(result.error)throw result.error;
    reportRows=Array.isArray(result.data)?result.data:[];
    renderReportList();
   }catch{
    reportRows=[];list.replaceChildren();addText(list,"p","Report register could not be loaded. Check access and connection before retrying.","hint");
    say("Report register could not be loaded.","error");
   }
  }
  function renderReportDetail(data){
   const report=data.report||{};
   const questions=Array.isArray(report.questions)?report.questions:[];
   summary.replaceChildren();
   addText(summary,"p","Respondents: "+(report.respondent_count_suppressed?"Suppressed (fewer than 5)":(report.respondent_count??"Not available")));
   addText(summary,"p","Source snapshot: "+(data.source_snapshot_digest||report.source_snapshot_digest||"not available"));
   addText(summary,"p","Calculation: "+(report.calculation_version||"aggregate-question-summary-v1")+" · Suppression threshold: "+(report.suppression_threshold||5));
   questions.forEach(q=>{
    const card=document.createElement("article");card.className="research-overview-card";
    addText(card,"strong",q.label||q.question_id);
    addText(card,"p","Type: "+q.type+" · Answered: "+(q.suppressed?"Suppressed":q.answered_count)+" · Missing: "+(q.suppressed?"Suppressed":q.missing_count));
    if(q.average!==null&&q.average!==undefined)addText(card,"p","Average: "+q.average);
    if(q.distribution_suppressed)addText(card,"p","Category distribution suppressed to protect small groups.","hint");
    else if(q.distribution&&typeof q.distribution==="object"){
     const entries=Object.entries(q.distribution);
     if(entries.length)addText(card,"p","Category counts: "+entries.map(([k,v])=>k+": "+v).join(" · "));
    }
    if(q.suppressed)addText(card,"p","Question-level counts suppressed because of a small group.","hint");
    summary.append(card);
   });
   if(data.review)addText(summary,"p","Auditor review: "+data.review.outcome+" — "+data.review.rationale);
   else addText(summary,"p","Auditor review: pending.");
   if(data.endorsement)addText(summary,"p","Chairperson endorsement: "+data.endorsement.outcome+" — "+data.endorsement.rationale);
   else addText(summary,"p","Chairperson endorsement: pending.");
   const isPreparer=data.generated_by===user.id;
   const isReviewer=data.review?.reviewer_user_id===user.id;
   reviewForm.hidden=!canReview||isPreparer||!!data.review;
   endorsementForm.hidden=!canEndorse||isPreparer||isReviewer||data.review?.outcome!=="approved"||!!data.endorsement;
   detail.hidden=false;
  }
  async function openReport(reportId){
   currentReportId=reportId;detail.hidden=true;summary.replaceChildren();say("Loading aggregate report snapshot...");
   try{
    const result=await client.rpc("research_get_aggregate_report",{p_vdc_id:vdcId,p_report_id:reportId});
    if(!isCurrent())return;
    if(result.error)throw result.error;
    renderReportDetail(result.data||{});
    say("Aggregate report loaded. This view contains aggregate values only; no respondent-level records are available.","success");
   }catch{if(!isCurrent())return;say("Aggregate report could not be opened. No raw respondent data was requested.","error");}
  }
  studySelect.addEventListener("change",loadInstruments,{signal});
  generateForm.addEventListener("submit",async event=>{
   event.preventDefault();
   if(!canPrepare||!studySelect.value||!instrumentSelect.value){say("Select an approved study and questionnaire version first.","warning");return;}
   const button=generateForm.querySelector('button[type="submit"]');button.disabled=true;
   try{
    const result=await client.rpc("research_generate_aggregate_report",{p_vdc_id:vdcId,p_study_id:studySelect.value,p_instrument_id:instrumentSelect.value});
    if(!isCurrent())return;
    if(result.error)throw result.error;
    say("Success: aggregate report draft generated from a fixed, consent-eligible source snapshot.","success");
    await loadReportList();if(!isCurrent())return;if(result.data)await openReport(result.data);if(!isCurrent())return;say("Success: aggregate report draft generated from a fixed, consent-eligible source snapshot.","success");
   }catch{if(!isCurrent())return;say("Report draft was not generated. Check the approved study, instrument, fieldwork and report permission before retrying.","error");}
   finally{button.disabled=false;}
  },{signal});
  reviewForm.addEventListener("submit",async event=>{
   event.preventDefault();if(!canReview||!currentReportId)return;
   const outcome=panel.querySelector("#researchReportReviewOutcome").value;
   const rationale=panel.querySelector("#researchReportReviewRationale").value.trim();
   if(rationale.length<20){say("Auditor rationale must contain at least 20 characters.","warning");return;}
   const button=reviewForm.querySelector('button[type="submit"]');button.disabled=true;
   try{
    const result=await client.rpc("research_review_aggregate_report",{p_vdc_id:vdcId,p_report_id:currentReportId,p_outcome:outcome,p_rationale:rationale});
    if(!isCurrent())return;
    if(result.error)throw result.error;
    reviewForm.reset();say("Success: independent Auditor review recorded in the immutable report history.","success");
    await loadReportList();if(!isCurrent())return;await openReport(currentReportId);if(!isCurrent())return;say("Success: independent Auditor review recorded in the immutable report history.","success");
   }catch{if(!isCurrent())return;say("Auditor review was not recorded. Confirm independence and report status before retrying.","error");}
   finally{button.disabled=false;}
  },{signal});
  endorsementForm.addEventListener("submit",async event=>{
   event.preventDefault();if(!canEndorse||!currentReportId)return;
   const outcome=panel.querySelector("#researchReportEndorsementOutcome").value;
   const rationale=panel.querySelector("#researchReportEndorsementRationale").value.trim();
   if(rationale.length<20){say("Chairperson rationale must contain at least 20 characters.","warning");return;}
   const button=endorsementForm.querySelector('button[type="submit"]');button.disabled=true;
   try{
    const result=await client.rpc("research_endorse_aggregate_report",{p_vdc_id:vdcId,p_report_id:currentReportId,p_outcome:outcome,p_rationale:rationale});
    if(!isCurrent())return;
    if(result.error)throw result.error;
    endorsementForm.reset();
    await loadReportList();if(!isCurrent())return;await openReport(currentReportId);if(!isCurrent())return;
    say("Success: Chairperson endorsement recorded. This is not an external publication.","success");
   }catch{if(!isCurrent())return;say("Chairperson endorsement was not recorded. An independent Auditor approval is required first.","error");}
   finally{button.disabled=false;}
  },{signal});
  try{
   await loadStudies();await loadReportList();
   if(message.dataset.state!=="error")say("Aggregate reporting workspace ready. No external publication or respondent-level export is enabled.","success");
  }catch{if(!isCurrent())return;say("Aggregate reporting workspace could not be loaded. No report action was submitted.","error");}
 };
})();

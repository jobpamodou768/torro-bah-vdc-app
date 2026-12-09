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
    "request_research_fieldwork","authorize_research_fieldwork"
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
      || canApprove || canAudit;
    const canViewAudit = roles.has("research_auditor") || granted.has("audit_research") || canAudit;
    availablePages = new Set(["overview"]);
    if (canCreate || canApprove || canAudit) availablePages.add("studies");
    // Keep the dynamically added Governance tab in the base page allow-list.
    if (canCreate || canApprove || canAudit || granted.has("manage_research_governance")) availablePages.add("governance");
    if (canCollect || canRequestFieldwork || canAuthorizeFieldwork || canAudit) availablePages.add("fieldwork");
    if (canCollect) availablePages.add("offline");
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

  window.initializeResearchModule=async function(context={}){
    await previousInitialize(context);
    await initializeFieldworkGate(context);
  };
})();

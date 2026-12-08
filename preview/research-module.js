let researchPermissionCodes = new Set();
let researchStudies = [];
let researchQuestionnaires = [];
let researchQuestionnaireVersions = [];
let researchAssignments = [];
let researchApprovedMembers = [];
let researchCatalogueModule = null;
let researchCurrentPage = "overview";
let researchInitialised = false;

const research$ = selector => document.querySelector(selector);
const researchEscape = value => String(value ?? "").replace(/[&<>"']/g, character => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
})[character]);
const researchDate = value => value ? new Date(value).toLocaleDateString() : "Not set";
const researchCanManage = () => researchPermissionCodes.has("manage_research");
const researchCanCollect = () => researchPermissionCodes.has("collect_research");
const researchCanReview = () => ["review_research","verify_research","approve_research_findings","view_research_aggregates","view_restricted_research","audit_research_history"]
  .some(permission => researchPermissionCodes.has(permission));
const researchCanViewReports = () => ["manage_research","verify_research","approve_research_findings","publish_research_statistics","audit_research_history","view_research_aggregates"]
  .some(permission => researchPermissionCodes.has(permission));

async function researchContext() {
  const context = window.getTorroBahResearchContext?.();
  if (!context?.supabaseClient || !context.currentVdcId || !context.currentUser?.id) {
    throw new Error("VDC_RESEARCH_CONTEXT_NOT_READY");
  }
  return context;
}

async function loadResearchCatalogue() {
  if (!researchCatalogueModule) {
    researchCatalogueModule = await import("./research-questionnaire-catalogue.mjs");
  }
  return researchCatalogueModule;
}

function setResearchPage(page) {
  researchCurrentPage = page;
  const pages = {
    overview: "#researchOverviewPage",
    studies: "#researchStudiesPage",
    questionnaires: "#researchQuestionnairesPage",
    assignments: "#researchAssignmentsPage",
    reports: "#researchReportsPage",
    "master-record": "#researchMasterRecordPage"
  };
  Object.entries(pages).forEach(([key, selector]) => {
    const node = research$(selector);
    if (node) node.hidden = key !== page;
  });
  document.querySelectorAll("[data-research-page]").forEach(button => {
    const active = button.dataset.researchPage === page;
    button.classList.toggle("active", active);
    button.setAttribute("aria-selected", String(active));
  });
  loadResearchPage(page);
}

function renderResearchCatalogue(catalogue) {
  const host = research$("#researchQuestionnaireCatalogue");
  const selector = research$("#researchQuestionnaireTemplate");
  if (!host || !selector) return;
  selector.innerHTML = '<option value="">Choose a template</option>';
  host.innerHTML = catalogue.map(form => {
    const sensitiveCount = form.questions.filter(question => question.sensitive).length;
    const adaptiveCount = (form.adaptiveBranches || []).length;
    const approvalRequired = form.activation === "requires_vdc_approval_and_specific_consent";
    const option = document.createElement("option");
    option.value = form.code;
    option.textContent = form.title + " — " + form.questions.length + " base questions";
    option.disabled = approvalRequired;
    selector.appendChild(option);
    return `<article class="research-record">
      <h4>${researchEscape(form.title)}</h4>
      <p><strong>${researchEscape(form.category)}</strong> · ${form.questions.length} base questions · ${sensitiveCount} sensitive · ${adaptiveCount} adaptive branches</p>
      <p>${researchEscape(form.purpose)}</p>
      <p class="hint">${approvalRequired ? "Requires specific VDC approval and consent before activation." : "Draft template; study approval and field-use checks are still required."}</p>
    </article>`;
  }).join("");
  updateResearchTemplateSafeguard();
}

function updateResearchTemplateSafeguard() {
  const selector = research$("#researchQuestionnaireTemplate");
  const notice = research$("#researchTemplateSafeguard");
  const consent = research$("#researchQuestionnaireConsent");
  if (!selector || !notice) return;
  const form = researchCatalogueModule?.RESEARCH_QUESTIONNAIRE_CATALOGUE.find(item => item.code === selector.value);
  if (!form) {
    notice.textContent = "Choose a template to review its purpose, sensitive questions and safeguards.";
    if (consent) consent.value = "";
    const preview = research$("#researchQuestionnairePreview");
    if (preview) preview.innerHTML = '<p class="hint">Select a template to preview its questions and adaptive branches.</p>';
    return;
  }
  const sensitiveCount = form.questions.filter(question => question.sensitive).length;
  const approvalRequired = form.activation === "requires_vdc_approval_and_specific_consent";
  notice.textContent = approvalRequired
    ? "This template is disabled until a documented VDC approval and a specific informed-consent protocol are in place."
    : `${form.questions.length} base questions; ${sensitiveCount} sensitive questions; ${(form.adaptiveBranches || []).length} adaptive branches. Sensitive questions remain optional and separately encrypted.`;
  if (consent) consent.value = form.consentSummary || "";
  const preview = research$("#researchQuestionnairePreview");
  if (preview) {
    const questionMarkup = item => `<li><strong>${researchEscape(item.text)}</strong>
      <span class="hint"> · ${researchEscape(item.responseType)}${item.sensitive ? " · sensitive / separately encrypted" : ""}</span>
      ${item.options?.length ? `<p class="hint">Options: ${item.options.map(researchEscape).join(", ")}</p>` : ""}
    </li>`;
    const adaptiveMarkup = (form.adaptiveBranches || []).map(branch => {
      const questions = (researchCatalogueModule?.ADAPTIVE_OCCUPATION_QUESTIONS?.[branch.when.value] || [])
        .filter(item => branch.show.includes(item.code));
      return `<li><strong>When ${researchEscape(branch.when.question)} = ${researchEscape(branch.when.value)}</strong>
        <ul>${questions.map(questionMarkup).join("")}</ul></li>`;
    }).join("");
    preview.innerHTML = `<h4>Base questions (${form.questions.length})</h4>
      <ol>${form.questions.map(questionMarkup).join("")}</ol>
      <h4>Adaptive branches (${(form.adaptiveBranches || []).length})</h4>
      ${adaptiveMarkup ? `<ul>${adaptiveMarkup}</ul>` : '<p class="hint">No adaptive branches for this template.</p>'}
      <p class="hint">This is a draft preview only. Review wording, answer options, consent and sensitive-data necessity before publication.</p>`;
  }
}

async function loadResearchOverview() {
  const context = await researchContext();
  if (!researchCanManage() && !researchCanCollect()) {
    research$("#researchStudyCount").textContent = "—";
    research$("#researchAssignmentCount").textContent = "—";
    const mayReviewInterviews = ["review_research","verify_research","approve_research_findings","audit_research_history"]
      .some(permission => researchPermissionCodes.has(permission));
    if (mayReviewInterviews) {
      const { data, error } = await context.supabaseClient.from("research_interviews")
        .select("id,status").eq("vdc_id", context.currentVdcId);
      if (error) throw error;
      research$("#researchInterviewCount").textContent = String(data?.length ?? 0);
      research$("#researchAccessNotice").textContent = "Interview counts reflect only records permitted to your review or audit role. Study management and field assignments are not available to this account.";
    } else {
      research$("#researchInterviewCount").textContent = "—";
      research$("#researchAccessNotice").textContent = "Your account has no Research management or field-collection permission. Research access must be approved and assigned through VDC governance before any records can be opened.";
    }
    return;
  }
  const [studies, assignments, interviews] = await Promise.all([
    context.supabaseClient.from("research_studies").select("id,status").eq("vdc_id", context.currentVdcId),
    context.supabaseClient.from("research_assignments").select("id,status").eq("vdc_id", context.currentVdcId),
    context.supabaseClient.from("research_interviews").select("id,status").eq("vdc_id", context.currentVdcId)
  ]);
  const failed = [studies, assignments, interviews].find(result => result.error);
  if (failed) throw failed.error;
  research$("#researchStudyCount").textContent = String(studies.data?.length ?? 0);
  research$("#researchAssignmentCount").textContent = String((assignments.data || []).filter(item => item.status === "active").length);
  research$("#researchInterviewCount").textContent = String(interviews.data?.length ?? 0);
  research$("#researchAccessNotice").textContent = "Counts reflect only records returned by your VDC permissions and row-level security.";
}

async function loadResearchStudies() {
  const context = await researchContext();
  const host = research$("#researchStudiesList");
  host.innerHTML = '<p class="hint">Loading studies...</p>';
  const { data, error } = await context.supabaseClient.from("research_studies")
    .select("id,study_code,title,purpose,status,start_date,end_date,created_at")
    .eq("vdc_id", context.currentVdcId)
    .order("created_at", { ascending: false });
  if (error) throw error;
  researchStudies = data || [];
  host.innerHTML = researchStudies.length ? researchStudies.map(study => `<article class="research-record">
    <h4>${researchEscape(study.title)}</h4>
    <p><strong>${researchEscape(study.study_code)}</strong> · ${researchEscape(study.status)}</p>
    <p>${researchEscape(study.purpose)}</p>
    <p class="hint">Planned period: ${researchEscape(researchDate(study.start_date))} – ${researchEscape(researchDate(study.end_date))}</p>
  </article>`).join("") : '<p class="hint">No studies are visible to this account yet.</p>';
  populateResearchAttachOptions();
}

async function loadResearchQuestionnaires() {
  const context = await researchContext();
  const host = research$("#researchQuestionnairesList");
  host.innerHTML = '<p class="hint">Loading questionnaire records...</p>';
  const [questionnaires, versions] = await Promise.all([
    context.supabaseClient.from("research_questionnaires")
      .select("id,questionnaire_code,title,category,description,is_active,created_at")
      .eq("vdc_id", context.currentVdcId).order("created_at", { ascending: false }),
    context.supabaseClient.from("research_questionnaire_versions")
      .select("id,questionnaire_id,version_number,status,created_at,published_at")
      .eq("vdc_id", context.currentVdcId).order("created_at", { ascending: false })
  ]);
  if (questionnaires.error) throw questionnaires.error;
  if (versions.error) throw versions.error;
  researchQuestionnaires = questionnaires.data || [];
  researchQuestionnaireVersions = versions.data || [];
  host.innerHTML = researchQuestionnaires.length ? researchQuestionnaires.map(questionnaire => {
    const versionsForQuestionnaire = researchQuestionnaireVersions.filter(version => version.questionnaire_id === questionnaire.id);
    const versionMarkup = versionsForQuestionnaire.map(version => `<p class="hint">Version ${version.version_number}: ${researchEscape(version.status)} ${version.published_at ? "· published " + researchEscape(researchDate(version.published_at)) : ""}</p>
      ${researchCanManage() && version.status === "draft" ? `<div class="record-actions"><button type="button" data-publish-research-version="${researchEscape(version.id)}">Review and publish</button></div>` : ""}`).join("");
    return `<article class="research-record">
      <h4>${researchEscape(questionnaire.title)}</h4>
      <p><strong>${researchEscape(questionnaire.questionnaire_code)}</strong> · ${researchEscape(questionnaire.category)} · ${questionnaire.is_active ? "Active" : "Inactive"}</p>
      <p>${researchEscape(questionnaire.description)}</p>
      ${versionMarkup || '<p class="hint">No version records are visible.</p>'}
    </article>`;
  }).join("") : '<p class="hint">No questionnaire records are visible to this account yet. Managers can create a draft from the approved catalogue.</p>';
  populateResearchAttachOptions();
}

function populateResearchAttachOptions() {
  const studySelect = research$("#researchAttachStudy");
  const versionSelect = research$("#researchAttachVersion");
  if (!studySelect || !versionSelect) return;
  studySelect.innerHTML = researchStudies.map(study => `<option value="${researchEscape(study.id)}">${researchEscape(study.study_code)} — ${researchEscape(study.title)}</option>`).join("") || '<option value="">No visible studies</option>';
  const published = researchQuestionnaireVersions.filter(version => version.status === "published");
  const questionnaireById = new Map(researchQuestionnaires.map(item => [item.id, item]));
  versionSelect.innerHTML = published.map(version => {
    const questionnaire = questionnaireById.get(version.questionnaire_id);
    return `<option value="${researchEscape(version.id)}">${researchEscape(questionnaire?.title || "Questionnaire")} · v${version.version_number}</option>`;
  }).join("") || '<option value="">No published questionnaire versions</option>';
  const section = research$("#researchAttachInstrumentSection");
  if (section) section.hidden = !researchCanManage() || !researchStudies.length || !published.length;
}

async function loadResearchReports() {
  const context = await researchContext();
  const host = research$("#researchReportsList");
  host.innerHTML = '<p class="hint">Loading aggregate reports...</p>';
  const { data, error } = await context.supabaseClient.rpc("research_list_aggregate_snapshots", {
    p_vdc_id: context.currentVdcId,
    p_study_id: null,
    p_status: null,
    p_limit: 50,
    p_offset: 0
  });
  if (error) throw error;
  const reports = data || [];
  host.innerHTML = reports.length ? reports.map(report => {
    const metrics = report.aggregate_data && typeof report.aggregate_data === "object"
      ? JSON.stringify(report.aggregate_data, null, 2) : "No aggregate metrics returned.";
    return `<article class="research-record">
      <h4>${researchEscape(report.study_title || "Research study")}</h4>
      <p><strong>${researchEscape(report.snapshot_code)}</strong> · ${researchEscape(report.status)}</p>
      <p class="hint">Period: ${researchEscape(researchDate(report.period_start))} – ${researchEscape(researchDate(report.period_end))} · Denominator: ${researchEscape(report.denominator)} · Minimum cell size: ${researchEscape(report.minimum_cell_size)}</p>
      <p class="hint">Disclosure review: ${report.disclosure_reviewed ? "completed" : "pending"}${report.published_at ? " · Published " + researchEscape(researchDate(report.published_at)) : ""}</p>
      <details><summary>View aggregate results</summary><pre class="research-report-json">${researchEscape(metrics)}</pre></details>
    </article>`;
  }).join("") : '<p class="hint">No aggregate report snapshots are currently visible to this account.</p>';
}

async function loadResearchMasterRecord() {
  const context = await researchContext();
  const host = research$("#researchMasterRecordList");
  host.innerHTML = '<p class="hint">Loading published research contributions...</p>';
  const { data, error } = await context.supabaseClient.rpc("research_list_aggregate_snapshots", {
    p_vdc_id: context.currentVdcId,
    p_study_id: null,
    p_status: "published",
    p_limit: 100,
    p_offset: 0
  });
  if (error) throw error;
  const contributions = data || [];
  host.innerHTML = contributions.length ? contributions.map(item => {
    const metrics = item.aggregate_data && typeof item.aggregate_data === "object"
      ? JSON.stringify(item.aggregate_data, null, 2) : "No aggregate metrics returned.";
    return `<article class="research-record">
      <h4>${researchEscape(item.study_title || "Research study")}</h4>
      <p><strong>${researchEscape(item.snapshot_code)}</strong> · Published ${researchEscape(researchDate(item.published_at))}</p>
      <p class="hint">Evidence period: ${researchEscape(researchDate(item.period_start))} – ${researchEscape(researchDate(item.period_end))} · Denominator: ${researchEscape(item.denominator)} · Minimum cell size: ${researchEscape(item.minimum_cell_size)}</p>
      <p>${researchEscape(item.methodology || "Methodology not supplied.")}</p>
      <details><summary>Published aggregate evidence</summary><pre class="research-report-json">${researchEscape(metrics)}</pre></details>
    </article>`;
  }).join("") : '<p class="hint">No research contributions have been formally published for the Master Development Record yet.</p>';
}

async function loadResearchAssignments() {
  const context = await researchContext();
  const host = research$("#researchAssignmentsList");
  host.innerHTML = '<p class="hint">Loading assignments...</p>';
  const { data, error } = await context.supabaseClient.from("research_assignments")
    .select("id,study_id,assigned_to,status,starts_at,ends_at,created_at")
    .eq("vdc_id", context.currentVdcId)
    .order("created_at", { ascending: false });
  if (error) throw error;
  researchAssignments = data || [];
  const assignedUsers = [...new Set(researchAssignments.map(item => item.assigned_to).filter(Boolean))];
  let memberNames = new Map();
  if (researchCanManage()) {
    const members = await context.supabaseClient.from("members").select("user_id,full_name,status")
      .eq("vdc_id", context.currentVdcId).eq("status", "approved");
    if (!members.error) researchApprovedMembers = members.data || [];
    if (assignedUsers.length) {
      const assignedMemberRows = await context.supabaseClient.from("members").select("user_id,full_name")
        .eq("vdc_id", context.currentVdcId).in("user_id", assignedUsers);
      if (!assignedMemberRows.error) memberNames = new Map((assignedMemberRows.data || []).map(member => [member.user_id, member.full_name]));
    }
  }
  populateResearchAssignmentForm();
  const studyById = new Map(researchStudies.map(study => [study.id, study]));
  host.innerHTML = researchAssignments.length ? researchAssignments.map(assignment => {
    const study = studyById.get(assignment.study_id);
    return `<article class="research-record">
      <h4>${researchEscape(study?.title || "Assigned study")}</h4>
      <p><strong>Status:</strong> ${researchEscape(assignment.status)} · <strong>Officer:</strong> ${researchEscape(memberNames.get(assignment.assigned_to) || (assignment.assigned_to === context.currentUser.id ? "You" : "Assigned VDC member"))}</p>
      <p class="hint">Assignment period: ${researchEscape(researchDate(assignment.starts_at))} – ${researchEscape(researchDate(assignment.ends_at))}</p>
    </article>`;
  }).join("") : '<p class="hint">No assignments are visible to this account.</p>';
}

function populateResearchAssignmentForm() {
  const section = research$("#researchAssignEnumeratorSection");
  const studySelect = research$("#researchAssignStudy");
  const memberSelect = research$("#researchAssignMember");
  if (!section || !studySelect || !memberSelect) return;
  const activeStudies = researchStudies.filter(study => study.status === "active");
  studySelect.innerHTML = activeStudies.map(study =>
    `<option value="${researchEscape(study.id)}">${researchEscape(study.study_code)} — ${researchEscape(study.title)}</option>`
  ).join("") || '<option value="">No active studies</option>';
  memberSelect.innerHTML = researchApprovedMembers.map(member =>
    `<option value="${researchEscape(member.user_id)}">${researchEscape(member.full_name || "Approved VDC member")}</option>`
  ).join("") || '<option value="">No approved members visible</option>';
  section.hidden = !researchCanManage() || !activeStudies.length || !researchApprovedMembers.length;
}

async function loadResearchPage(page) {
  try {
    if (page === "overview") await loadResearchOverview();
    if (page === "studies") await loadResearchStudies();
    if (page === "questionnaires") {
      const catalogue = await loadResearchCatalogue();
      renderResearchCatalogue(catalogue.RESEARCH_QUESTIONNAIRE_CATALOGUE);
      await loadResearchQuestionnaires();
    }
    if (page === "assignments") {
      if (!researchStudies.length) await loadResearchStudies();
      await loadResearchAssignments();
    }
    if (page === "reports") await loadResearchReports();
    if (page === "master-record") await loadResearchMasterRecord();
  } catch (error) {
    const message = research$("#researchMessage");
    if (message) message.textContent = "Research records could not be loaded: " + (error?.message || "Please try again.");
    console.error("Research module loading failed", error);
  }
}

async function initializeResearchPanel() {
  const context = window.getTorroBahResearchContext?.();
  const tab = research$("#researchTab");
  const message = research$("#researchMessage");
  if (!context?.supabaseClient || !context.currentVdcId || !context.currentUser?.id) {
    if (tab) tab.hidden = true;
    return;
  }
  const { data, error } = await context.supabaseClient.rpc("get_my_vdc_permissions", {
    target_vdc_id: context.currentVdcId
  });
  if (error) {
    if (message) message.textContent = "Research permissions could not be checked. No Research data will be loaded.";
    if (tab) tab.hidden = !context.currentRoleCodes?.has("system_admin");
    return;
  }
  researchPermissionCodes = new Set((data || []).map(item => item.permission_code).filter(Boolean));
  const canAccess = researchCanManage() || researchCanCollect() || researchCanReview();
  const isSystemAdministrator = context.currentRoleCodes?.has("system_admin") === true;
  if (tab) tab.hidden = !(canAccess || isSystemAdministrator);
  research$("#researchCreateStudySection").hidden = !researchCanManage();
  research$("#researchCreateQuestionnaireSection").hidden = !researchCanManage();
  research$("#researchAttachInstrumentSection").hidden = !researchCanManage();
  const reportsTab = research$("[data-research-page='reports']");
  if (reportsTab) reportsTab.hidden = !researchCanViewReports();
  const masterRecordTab = research$("[data-research-page='master-record']");
  if (masterRecordTab) masterRecordTab.hidden = !researchCanViewReports();
  document.querySelectorAll("[data-research-page='studies'],[data-research-page='questionnaires'],[data-research-page='assignments']")
    .forEach(button => { button.hidden = !(researchCanManage() || researchCanCollect()); });
  if (!canAccess) {
    if (message) message.textContent = "Research & Statistics is available in the app, but no Research permissions have been assigned to this account. VDC approval and role assignment are required before accessing or changing research records.";
    research$("#researchAccessNotice").textContent = "No research records have been loaded.";
    researchInitialised = true;
    return;
  }
  if (message) message.textContent = "Research access checked. Database row-level security remains in force for every record.";
  researchInitialised = true;
  await loadResearchPage(researchCurrentPage);
}

window.initializeResearchPanel = initializeResearchPanel;
window.onResearchTabSelected = () => {
  if (researchInitialised) loadResearchPage(researchCurrentPage);
};

document.querySelectorAll("[data-research-page]").forEach(button => {
  button.addEventListener("click", () => setResearchPage(button.dataset.researchPage));
});

research$("#researchQuestionnaireTemplate")?.addEventListener("change", updateResearchTemplateSafeguard);

research$("#researchCreateStudyForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const context = window.getTorroBahResearchContext?.();
  const message = research$("#researchStudyFormMessage");
  if (!researchCanManage() || !context?.currentVdcId) return;
  const payload = {
    p_vdc_id: context.currentVdcId,
    p_study_code: research$("#researchStudyCode").value.trim().toUpperCase(),
    p_title: research$("#researchStudyTitle").value.trim(),
    p_purpose: research$("#researchStudyPurpose").value.trim(),
    p_methodology: research$("#researchStudyMethodology").value.trim() || null,
    p_start_date: research$("#researchStudyStart").value || null,
    p_end_date: research$("#researchStudyEnd").value || null
  };
  const button = research$("#researchCreateStudyForm button[type='submit']");
  button.disabled = true;
  message.textContent = "Saving study draft...";
  try {
    const { data, error } = await context.supabaseClient.rpc("research_create_study", payload);
    if (error) throw error;
    research$("#researchCreateStudyForm").reset();
    message.textContent = "Study draft saved. It has not been approved or activated.";
    await Promise.all([loadResearchStudies(), loadResearchOverview()]);
  } catch (error) {
    message.textContent = "Study draft was not saved: " + (error?.message || "Please review the details.");
  } finally {
    button.disabled = false;
  }
});

research$("#researchCreateQuestionnaireForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const context = window.getTorroBahResearchContext?.();
  const message = research$("#researchQuestionnaireFormMessage");
  if (!researchCanManage() || !context?.currentVdcId) return;
  const button = research$("#researchCreateQuestionnaireForm button[type='submit']");
  button.disabled = true;
  message.textContent = "Creating questionnaire draft...";
  try {
    const catalogue = await loadResearchCatalogue();
    const form = catalogue.RESEARCH_QUESTIONNAIRE_CATALOGUE.find(item => item.code === research$("#researchQuestionnaireTemplate").value);
    if (!form) throw new Error("Choose an available questionnaire template.");
    const createArgs = catalogue.buildQuestionnaireCreateArgs(
      context.currentVdcId, form, research$("#researchQuestionnaireConsent").value, false
    );
    const created = await context.supabaseClient.rpc("research_create_questionnaire", createArgs);
    if (created.error) throw created.error;
    const row = Array.isArray(created.data) ? created.data[0] : created.data;
    if (!row?.version_id) throw new Error("The questionnaire draft version was not returned.");
    const saveArgs = catalogue.buildQuestionnaireSaveDraftArgs(context.currentVdcId, row.version_id, form);
    const saved = await context.supabaseClient.rpc("research_save_questionnaire_draft", saveArgs);
    if (saved.error) throw saved.error;
    const summary = saved.data || {};
    message.textContent = `Draft saved: ${summary.question_count ?? form.questions.length} questions, ${summary.rule_count ?? 0} adaptive rules. Review and publish it separately before attaching it to a study.`;
    await loadResearchQuestionnaires();
  } catch (error) {
    message.textContent = "Questionnaire draft was not completed: " + (error?.message || "Please review the template and consent wording.");
  } finally {
    button.disabled = false;
  }
});

research$("#researchQuestionnairesList")?.addEventListener("click", async event => {
  const button = event.target.closest("[data-publish-research-version]");
  if (!button || !researchCanManage()) return;
  const versionId = button.dataset.publishResearchVersion;
  if (!window.confirm("Publish this questionnaire version? Published versions become immutable and can be attached to an approved study. Review sensitive questions, consent wording and adaptive rules first.")) return;
  button.disabled = true;
  try {
    const context = window.getTorroBahResearchContext();
    const { error } = await context.supabaseClient.rpc("research_publish_questionnaire_version", { p_version_id: versionId });
    if (error) throw error;
    await loadResearchQuestionnaires();
  } catch (error) {
    window.alert("Questionnaire was not published: " + (error?.message || "Validation failed."));
  } finally {
    button.disabled = false;
  }
});

research$("#researchAssignEnumeratorForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const context = window.getTorroBahResearchContext?.();
  const message = research$("#researchAssignMessage");
  if (!researchCanManage() || !context?.currentVdcId) return;
  const studyId = research$("#researchAssignStudy").value;
  const assignedTo = research$("#researchAssignMember").value;
  if (!studyId || !assignedTo) {
    message.textContent = "Choose an active study and an approved VDC member.";
    return;
  }
  const startsValue = research$("#researchAssignStart").value;
  const endsValue = research$("#researchAssignEnd").value;
  const button = research$("#researchAssignEnumeratorForm button[type='submit']");
  button.disabled = true;
  message.textContent = "Checking member eligibility and creating the assignment...";
  try {
    const { error } = await context.supabaseClient.rpc("research_assign_enumerator", {
      p_vdc_id: context.currentVdcId,
      p_study_id: studyId,
      p_assigned_to: assignedTo,
      p_starts_at: startsValue ? new Date(startsValue).toISOString() : null,
      p_ends_at: endsValue ? new Date(endsValue).toISOString() : null,
      p_assignment_scope: {
        notes: research$("#researchAssignScopeNotes").value.trim() || null,
        source: "Torro Bah VDC Research workspace"
      }
    });
    if (error) throw error;
    message.textContent = "Assignment created. The officer still needs the separate collect_research permission and an active key envelope before protected collection can proceed.";
    research$("#researchAssignEnumeratorForm").reset();
    await Promise.all([loadResearchAssignments(), loadResearchOverview()]);
  } catch (error) {
    message.textContent = "Assignment was not created: " + (error?.message || "Check the study, member approval and active device status.");
  } finally {
    button.disabled = false;
  }
});

research$("#researchAttachInstrumentForm")?.addEventListener("submit", async event => {
  event.preventDefault();
  const context = window.getTorroBahResearchContext?.();
  const message = research$("#researchAttachMessage");
  if (!researchCanManage() || !context?.currentVdcId) return;
  const studyId = research$("#researchAttachStudy").value;
  const versionId = research$("#researchAttachVersion").value;
  if (!studyId || !versionId) {
    message.textContent = "Choose a study and a published questionnaire version.";
    return;
  }
  const button = research$("#researchAttachInstrumentForm button[type='submit']");
  button.disabled = true;
  message.textContent = "Attaching published instrument...";
  try {
    const { error } = await context.supabaseClient.rpc("research_attach_study_instrument", {
      p_vdc_id: context.currentVdcId,
      p_study_id: studyId,
      p_questionnaire_version_id: versionId,
      p_is_required: research$("#researchAttachRequired").checked
    });
    if (error) throw error;
    message.textContent = "Published questionnaire attached to the study.";
    await loadResearchStudies();
  } catch (error) {
    message.textContent = "Instrument was not attached: " + (error?.message || "The study may need to remain in draft or paused status.");
  } finally {
    button.disabled = false;
  }
});

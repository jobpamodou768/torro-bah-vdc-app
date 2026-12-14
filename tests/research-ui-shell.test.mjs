import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const html = await readFile(new URL("../preview/index.html", import.meta.url), "utf8");
const app = await readFile(new URL("../preview/app-v80.js", import.meta.url), "utf8");
const moduleJs = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const worker = await readFile(new URL("../preview/sw-v98.js", import.meta.url), "utf8");

test("Research navigation is a separate VDC workspace panel", () => {
  assert.match(html, /data-tab="research" id="researchTab"/);
  assert.match(html, /<section id="research" class="panel"/);
  assert.match(html, /research-module\.js\?v=18/);
  assert.match(html, /research-module\.js\?v=18/);
  for (const page of ["overview", "studies", "indicators", "fieldwork", "offline", "devices", "reports", "quality", "ai_workspace", "privacy"]) {
    assert.match(html, new RegExp(`data-research-page="${page}"`));
    assert.match(html, new RegExp(`data-research-panel="${page}"`));
  }
});

test("Research preview permits project setup but no respondent data-entry controls", () => {
  const start = html.indexOf('<section id="research"');
  const end = html.indexOf('<section id="membership"', start);
  assert.ok(start >= 0 && end > start);
  const panel = html.slice(start, end);
  const fieldwork = panel.match(/<section class="research-page" data-research-panel="fieldwork"[\s\S]*?<\/section>/)?.[0] || "";
  const offline = panel.match(/<section class="research-page" data-research-panel="offline"[\s\S]*?<\/section>/)?.[0] || "";
  assert.ok(fieldwork && offline, "fieldwork and offline pages must exist");
  assert.doesNotMatch(fieldwork + offline, /<form\b|<input\b|<textarea\b|<select\b/i);
  assert.match(panel, /<form id="researchStudyForm"/);
  assert.match(panel, /researchStudyCode/);
  assert.match(panel, /no respondent-data entry/i);
  assert.match(panel, /disabled/i);
});

test("Statistics and public publication remain fail-closed until a governed release workflow exists", () => {
  const start = html.indexOf('<section class="research-page" data-research-panel="reports"');
  const end = html.indexOf("</section>", start);
  assert.ok(start >= 0 && end > start, "statistics and reports page must exist");
  const reports = html.slice(start, end + "</section>".length);
  assert.match(reports, /No research statistics or reports are available in this Preview/i);
  assert.match(reports, /Public release and Master Development Record integration remain disabled/i);
  assert.doesNotMatch(reports, /<form\\b|<input\\b|<textarea\\b|<select\\b|publish|release now|approve publication/i);
  assert.doesNotMatch(moduleJs, /research_publish_report|research_release_publication|approve_research_publications/i);
});

test("Research access is role and permission gated and project services are backend checked", () => {
  assert.match(moduleJs, /visibleRoles/);
  assert.match(moduleJs, /visiblePermissions/);
  assert.match(moduleJs, /get_my_vdc_permissions/);
  assert.match(moduleJs, /research_list_studies/);
  assert.match(moduleJs, /research_create_study/);
  assert.match(moduleJs, /researchStudyWorkspace/);
  assert.match(moduleJs, /const client = context\.supabaseClient/);
  assert.match(moduleJs, /tab\.hidden = false/);
  assert.match(moduleJs, /group\.hidden = false/);
  assert.match(moduleJs, /No research records or actions are enabled/);
  assert.match(moduleJs, /activeResearchClient = null/);
  assert.match(moduleJs, /availablePages = new Set/);
  assert.match(moduleJs, /granted\.has\("create_research_projects"\)/);
  assert.match(moduleJs, /granted\.has\("collect_research"\)/);
  assert.match(moduleJs, /button\.hidden = !allowed/);
  assert.match(moduleJs, /studyWorkspace\.hidden = true/);
});

test("Research module initializes after authenticated VDC context and before unrelated dashboard modules", () => {
  const loginContextReady = app.indexOf("await Promise.race([\n      initializeUserContext(user)");
  const researchInit = app.indexOf("await window.initializeResearchModule?.({");
  const officerInit = app.indexOf("initializeOfficerOpportunities(),", researchInit);
  const membershipInit = app.indexOf("await initializeMembershipPanel()", researchInit);
  assert.ok(loginContextReady >= 0, "login must await the authenticated VDC context");
  assert.ok(researchInit > loginContextReady, "Research must initialise after VDC context resolution");
  assert.ok(officerInit > researchInit, "Research must initialise before unrelated officer panels");
  assert.ok(membershipInit > researchInit, "Research must initialise before unrelated membership panels");
  assert.match(app, /user, vdcId: currentVdcId,\s*roleCodes: Array\.from\(currentRoleCodes\), supabaseClient/);
});

test("Governance Decision Register is dynamically permission-gated and refreshes account-bound handlers", () => {
  assert.match(moduleJs, /Governance Decision Register extension/);
  assert.match(moduleJs, /const isDelegate=/);
  assert.match(moduleJs, /data-research-panel="overview"/);
  assert.match(moduleJs, /navButton.closest\(".nav-group"\)/);
  assert.match(moduleJs, /manage_research_governance/);
  assert.match(moduleJs, /availablePages\.add\("governance"\)/);
  assert.match(moduleJs, /research_governance_create/);
  assert.match(moduleJs, /research_governance_submit/);
  assert.match(moduleJs, /research_governance_endorse/);
  assert.match(moduleJs, /research_governance_reject/);
  assert.match(moduleJs, /page\.__governanceAbortController\?\.abort\(\)/);
  assert.match(moduleJs, /does not authorise fieldwork/i);
  assert.match(moduleJs, /request_research_fieldwork/);
  assert.match(moduleJs, /authorize_research_fieldwork/);
  assert.match(moduleJs, /research_request_fieldwork/);
  assert.match(moduleJs, /research_decide_fieldwork/);
  assert.match(moduleJs, /research_revoke_fieldwork/);
  assert.match(moduleJs, /manage_research_enumerator_assignments/);
  assert.match(moduleJs, /research_manage_enumerator_assignment/);
  assert.match(moduleJs, /training_evidence_ref/);
  assert.match(moduleJs, /safeguarding_check_ref/);
  assert.match(moduleJs, /research_record_participant_consent/);
  assert.match(moduleJs, /research_withdraw_participant_consent/);
  assert.match(moduleJs, /Respondent data collection remains disabled/);
  assert.match(moduleJs, /research_create_instrument/);
  assert.match(moduleJs, /research_submit_instrument/);
  assert.match(moduleJs, /research_decide_instrument/);
  assert.match(moduleJs, /manage_research_instruments/);
  assert.match(moduleJs, /approve_research_instruments/);
  assert.match(moduleJs, /question_schema:schema/);
  assert.match(moduleJs, /storage_class/);
  assert.match(moduleJs, /sensitivity_category/);
  assert.match(moduleJs, /sensitivity_justification/);
  assert.match(moduleJs, /aggregation_justification/);
  assert.match(moduleJs, /allow_decline/);
});

test("PWA worker caches only explicit static assets and never arbitrary same-origin data", () => {
  assert.ok(worker.includes("const STATIC_ASSET_URLS = new Set(FILES.map"));
  assert.ok(worker.includes("|| !STATIC_ASSET_URLS.has(requestUrl.href)) return;"));
  assert.ok(worker.includes('const CACHE = CACHE_PREFIX + "v132";'));
  const guard = worker.indexOf("!STATIC_ASSET_URLS.has(requestUrl.href)");
  const respond = worker.indexOf("event.respondWith", guard);
  assert.ok(guard >= 0 && respond > guard, "non-manifest requests must return before cache handling");
  const offlineStart = html.indexOf('<section class="research-page" data-research-panel="offline"');
  const offlineEnd = html.indexOf("</section>", offlineStart);
  const offline = html.slice(offlineStart, offlineEnd + "</section>".length);
  assert.match(offline, /isolated legacy offline-sync prototype/i);
  assert.match(offline, /not integrated with the current Research data model/i);
  assert.match(offline, /not an accepted collection workflow/i);
});

test("PWA worker caches the Research UI assets under a new cache version", () => {
  assert.match(worker, /CACHE_PREFIX \+ "v132"/);
  assert.match(worker, /research-module\.js\?v=18/);
  assert.match(worker, /research-calculation-receipts\.js\?v=1/);
  assert.match(worker, /research-module\.js\?v=18/);
  assert.match(app, /sw-v98\.js/);
});

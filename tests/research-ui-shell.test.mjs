import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const html = await readFile(new URL("../preview/index.html", import.meta.url), "utf8");
const app = await readFile(new URL("../preview/app-v80.js", import.meta.url), "utf8");
const moduleJs = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const deviceWorkspace = await readFile(new URL("../preview/research-device-workspace.js", import.meta.url), "utf8");
const offlineWorkspace = await readFile(new URL("../preview/research-offline-workspace.js", import.meta.url), "utf8");
const deviceSyncClient = await readFile(new URL("../preview/research-device-sync.mjs", import.meta.url), "utf8");
const worker = await readFile(new URL("../preview/sw-v97.js", import.meta.url), "utf8");

test("Research navigation is a separate VDC workspace panel", () => {
  assert.match(html, /data-tab="research" id="researchTab"/);
  assert.match(html, /<section id="research" class="panel"/);
  assert.match(html, /research-module\.js\?v=21/);
  assert.match(html, /research-device-workspace\.js\?v=1/);
  assert.match(html, /research-offline-workspace\.js\?v=1/);
  assert.match(html, /researchOfflineQueueList/);
  assert.match(html, /researchOfflineReceiptList/);
  for (const page of ["overview", "studies", "indicators", "fieldwork", "offline", "devices", "reports", "privacy"]) {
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
  assert.doesNotMatch(fieldwork, /<form\b|<input\b|<textarea\b|<select\b/i);
  assert.doesNotMatch(offline, /<form\b|<input\b|<textarea\b/i);
  assert.match(offline, /<select id="researchOfflineDevice"/);
  assert.match(offline, /researchOfflineQueueList/);
  assert.match(panel, /researchOfflineReceiptList/);
  assert.match(panel, /<form id="researchStudyForm"/);
  assert.match(panel, /researchStudyCode/);
  assert.match(fieldwork, /Interview and respondent-data entry are disabled/i);
  assert.match(offline, /Review encrypted local queue metadata/i);
  assert.match(offline, /Response content is never displayed/i);
  assert.match(panel, /Interview and respondent-data entry remain disabled/i);
  assert.match(panel, /Edge Function is not deployed to live Supabase/i);
  assert.match(panel, /Do not enter real respondent data/i);
  assert.match(panel, /cryptographic proof verification/i);
  assert.match(panel, /Device enrolment, encrypted queue and signed-sync foundations now pass isolated PostgreSQL/i);
  assert.match(panel, /Device registration and independent approval/i);
  assert.match(panel, /AI-assisted research/i);
  assert.doesNotMatch(panel, /encrypted offline queue and signed synchronisation client have passed synthetic tests/i);
});

test("Research access is role and permission gated and project services are backend checked", () => {
  assert.match(moduleJs, /visibleRoles/);
  assert.match(moduleJs, /visiblePermissions/);
  assert.match(moduleJs, /get_my_vdc_permissions/);
  assert.match(moduleJs, /research_list_studies/);
  assert.match(moduleJs, /research_create_study/);
  assert.match(moduleJs, /researchStudyWorkspace/);
  assert.match(moduleJs, /const client = context\.supabaseClient/);
  assert.match(moduleJs, /tab\.hidden = !canView/);
  assert.match(moduleJs, /group\.hidden = !canView/);
  assert.match(moduleJs, /availablePages = new Set/);
  assert.match(moduleJs, /granted\.has\("create_research_projects"\)/);
  assert.match(moduleJs, /granted\.has\("collect_research"\)/);
  assert.match(moduleJs, /initializeResearchDeviceWorkspace/);
  assert.match(moduleJs, /manage_research_devices/);
  assert.match(deviceWorkspace, /invokeGateway\(client, "enrolment\/start"/);
  assert.match(deviceWorkspace, /invokeGateway\(client, "enrolment\/verify"/);
  assert.match(deviceWorkspace, /research_decide_device_registration/);
  assert.match(deviceWorkspace, /manage_research_devices/);
  assert.doesNotMatch(deviceWorkspace, /manage_research_enumerator_assignments/);
  assert.match(deviceWorkspace, /pending_approval/);
  assert.match(deviceWorkspace, /bindResearchOfflineDeviceRegistration/);
  assert.match(deviceWorkspace, /signResearchOfflineDeviceEnvelope/);
  assert.match(offlineWorkspace, /listResearchOfflineQueue/);
  assert.match(offlineWorkspace, /syncResearchOfflineQueueItem/);
  assert.match(offlineWorkspace, /"sending", "accepted"/);
  assert.match(offlineWorkspace, /Recover server receipt/);
  assert.match(offlineWorkspace, /conflict/);
  assert.match(offlineWorkspace, /research_device_sync_batches/);
  assert.match(offlineWorkspace, /manage_research_devices|collect_research/);
  assert.match(offlineWorkspace, /Response contents remain encrypted/);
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
  assert.match(moduleJs, /manage_research_devices/);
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
});

test("PWA worker caches the Research UI assets under a new cache version", () => {
  assert.match(worker, /CACHE_PREFIX \+ "v136"/);
  assert.match(worker, /research-module\.js\?v=21/);
  assert.match(worker, /research-device-workspace\.js\?v=1/);
  assert.match(worker, /research-offline-queue\.mjs/);
  assert.match(worker, /research-device-crypto\.mjs/);
  assert.match(worker, /research-device-workspace\.js/);
  assert.match(worker, /research-offline-workspace\.js/);
  assert.match(worker, /v136/);
  assert.match(worker, /research-device-sync\.mjs/);
  assert.match(deviceSyncClient, /syncResearchOfflineQueueItem/);
  assert.match(deviceSyncClient, /findAcceptedReceipt/);
  assert.match(deviceSyncClient, /SYNC_RECEIPT_DIGEST_BINDING_INVALID/);
  assert.match(worker, /v136/);
  assert.match(app, /sw-v97\.js/);
});

test("Statistical indicator catalogue is permission-gated and does not enable respondent collection or publication", () => {
  assert.match(html, /data-research-page="indicators"/);
  assert.match(html, /data-research-panel="indicators"/);
  assert.match(html, /researchIndicatorCreateForm/);
  assert.match(html, /researchIndicatorBindingForm/);
  assert.match(moduleJs, /manage_research_indicators/);
  assert.match(moduleJs, /review_research_indicators/);
  assert.match(moduleJs, /research_indicator_create_draft/);
  assert.match(moduleJs, /research_indicator_bind_source/);
  assert.match(moduleJs, /research_indicator_submit/);
  assert.match(moduleJs, /research_indicator_validate_draft/);
  assert.match(moduleJs, /research_indicator_validation_runs/);
  assert.match(moduleJs, /Metadata validation history/);
  assert.match(moduleJs, /Metadata quality overview/);
  assert.match(moduleJs, /finding\.message\|\|finding\.code/);
  assert.match(moduleJs, /el\("details"\)/);
  assert.match(html, /researchIndicatorQualitySummary/);
  assert.match(moduleJs, /Run metadata quality checks/);
  assert.match(moduleJs, /metadata validation passed/i);
  assert.match(moduleJs, /Submission blocked by metadata validation/i);
  assert.match(moduleJs, /research_indicator_decide/);
  assert.match(moduleJs, /research_indicator_create_revision/);
  assert.match(moduleJs, /research_indicator_retire/);
  assert.match(moduleJs, /exact approved questionnaire question/);
  assert.match(html, /does not collect respondent answers, calculate statistics or publish results/i);
  assert.match(moduleJs, /no client-side writes/i);
});

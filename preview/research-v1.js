/* Research, Statistics & Community Intelligence — interface foundation.
 * This is a non-collecting UI prototype. It deliberately makes no database writes.
 * The backend RPCs, permissions, consent workflow and encrypted offline store must
 * be deployed and tested before enabling real fieldwork.
 */
(() => {
  "use strict";
  if (window.__torroResearchUiLoaded) return;
  window.__torroResearchUiLoaded = true;

  const catalog = [
    ["population-demographics","Population / Demographics","Population structure, age ranges and population trends"],
    ["households-families","Households / Families","Household composition, family size and living arrangements"],
    ["ethnic-cultural","Ethnic / Cultural Composition","Voluntary, respectful cultural and language information"],
    ["religion-institutions","Religion / Institutions","Optional information about religious institutions and services"],
    ["education-literacy","Education / Literacy","School participation, educational attainment and literacy"],
    ["employment-occupations","Employment / Occupations","Employment, skills, trades and livelihood activities"],
    ["agriculture-livestock","Agriculture / Livestock","Farming, crops, livestock and agricultural constraints"],
    ["health-welfare","Health / Welfare","Access to health services and community welfare needs"],
    ["disability-inclusion","Disability / Inclusion","Accessibility and inclusion barriers; sensitive questions remain voluntary"],
    ["housing-living","Housing / Living Conditions","Housing materials, facilities and household living conditions"],
    ["water-sanitation","Water / Sanitation","Water sources, reliability, sanitation and hygiene"],
    ["infrastructure-facilities","Infrastructure / Facilities","Roads, electricity, communications and public facilities"],
    ["youth","Youth","Youth participation, skills, education and opportunities"],
    ["women","Women","Women’s participation, livelihoods and development priorities"],
    ["business-entrepreneurship","Business / Entrepreneurship","Businesses, services, employment and enterprise constraints"],
    ["environment-resources","Environment / Natural Resources","Land, forests, natural resources and environmental concerns"],
    ["community-organisations","Community Organisations","Associations, committees and community institutions"],
    ["needs-priorities","Needs / Priorities","Community-identified needs and development priorities"],
    ["village-assets","Village Assets / Resources","Shared assets, facilities, land and productive resources"],
    ["project-impact","Development Project Impact","Project reach, outcomes, sustainability and community feedback"]
  ];

  const stylesheet = document.createElement("link");
  stylesheet.rel = "stylesheet";
  stylesheet.href = "research-v1.css";
  document.head.appendChild(stylesheet);

  const nav = document.querySelector(".app-navigation");
  const shell = document.getElementById("appShell");
  if (!nav || !shell || document.getElementById("research")) return;

  const group = document.createElement("details");
  group.className = "nav-group";
  group.innerHTML = '<summary><span class="nav-group-icon">⌕</span><span><strong>Research & intelligence</strong><small>Surveys and community statistics</small></span><span class="nav-chevron">⌄</span></summary><div class="nav-group-links"><button class="tab" type="button" data-tab="research" id="researchTab">Research, statistics & surveys</button></div>';
  const supportGroup = nav.querySelector(".nav-group:last-of-type");
  nav.insertBefore(group, supportGroup || null);

  const panel = document.createElement("section");
  panel.id = "research";
  panel.className = "panel research-panel";
  panel.innerHTML = `
    <div class="section-heading">
      <div><p class="eyebrow">COMMUNITY INTELLIGENCE</p><h2>Research, Statistics & Community Intelligence</h2><p class="muted">A structured, ethical and VDC-controlled system for understanding community needs and development.</p></div>
    </div>
    <div class="research-safety" role="status">
      <strong>Development preview — data collection is not enabled</strong>
      <p>This interface is a design prototype. It does not collect, save, sync or publish community information. Real fieldwork stays locked until the database workflow, permissions, consent controls and encrypted offline storage pass security tests.</p>
    </div>
    <nav class="research-subnav" aria-label="Research sections">
      <button type="button" class="active" data-research-page="overview">Overview</button>
      <button type="button" data-research-page="catalogue">20 questionnaires</button>
      <button type="button" data-research-page="fieldwork">Adaptive interview</button>
      <button type="button" data-research-page="review">Review & approval</button>
      <button type="button" data-research-page="statistics">Statistics</button>
      <button type="button" data-research-page="studies">Study management</button>
      <button type="button" data-research-page="calculation-review">Calculation review</button>
      <button type="button" data-research-page="external-register">External statistics</button>
      <button type="button" data-research-page="comparisons">Comparisons</button>
      <button type="button" data-research-page="data-sources">Free data sources</button>
    </nav>
    <section class="research-page" data-research-panel="overview">
      <div class="research-stat-grid">
        <article><strong>20</strong><span>Draft questionnaire areas</span></article>
        <article><strong>5</strong><span>Respondent categories</span></article>
        <article><strong>Offline</strong><span>Encrypted fieldwork planned</span></article>
      </div>
      <h3>How the module will work</h3>
      <div class="research-flow">
        <article><span>01</span><strong>Configure a study</strong><p>Choose approved questionnaires, study purpose, locations and field team.</p></article>
        <article><span>02</span><strong>Conduct adaptive interviews</strong><p>Identify respondent type and relevant roles; show only applicable questions.</p></article>
        <article><span>03</span><strong>Review and verify</strong><p>Independent review, correction and verification with a permanent event history.</p></article>
        <article><span>04</span><strong>Approve and publish</strong><p>Approve findings separately from publishing disclosure-safe aggregate statistics.</p></article>
      </div>
      <h3>Respondent categories</h3>
      <div class="research-chip-row"><span>Households</span><span>Individuals</span><span>Institutions</span><span>Businesses</span><span>Community groups</span></div>
    </section>
    <section class="research-page" data-research-panel="catalogue" hidden>
      <div class="research-page-heading"><div><h3>Draft questionnaire catalogue</h3><p class="muted">All 20 instruments are content drafts for VDC review. None is approved or authorised for real-data fieldwork. Version control, response schemas and conditional logic must be completed before implementation.</p></div><span class="research-count">20 areas</span></div>
      <div class="research-catalogue" id="researchCatalogue"></div>
    </section>
    <section class="research-page" data-research-panel="fieldwork" hidden>
      <h3>Adaptive interview — interaction preview</h3>
      <p class="muted">Try the branching concept with fictional selections only. Nothing entered here is stored or transmitted.</p>
      <div class="research-preview-form">
        <div class="field"><label for="researchRespondentType">Who is being interviewed?</label><select id="researchRespondentType"><option value="">Choose respondent category</option><option value="household">Household representative</option><option value="individual">Individual</option><option value="institution">Institution representative</option><option value="business">Business owner / representative</option><option value="community_group">Community group representative</option></select></div>
        <div class="field"><label for="researchRole">Main occupation or role (fictional preview)</label><select id="researchRole"><option value="">Choose a role</option><option value="mason">Mason / construction worker</option><option value="farmer">Farmer</option><option value="trader">Trader / business owner</option><option value="teacher">Teacher / education worker</option><option value="health">Health worker</option><option value="student">Student / learner</option><option value="other">Other / multiple roles</option></select></div>
        <div class="field"><label for="researchOtherRoles">Additional roles (optional)</label><input id="researchOtherRoles" maxlength="120" placeholder="e.g. farmer, mason, trader"></div>
        <div class="research-adaptive-result" id="researchAdaptiveResult" aria-live="polite"><strong>Choose a respondent category to preview the interview path.</strong></div>
      </div>
      <p class="research-note">Real interviews will require informed consent before any answers can be submitted. Sensitive questions will be optional, purpose-limited and separately protected.</p>
    </section>
    <section class="research-page" data-research-panel="review" hidden>
      <h3>Independent review and approval</h3>
      <p class="muted">The live queue will appear after the research backend is installed. This preview shows the required sequence only.</p>
      <ol class="research-stage-list"><li><strong>Draft</strong><span>Enumerator prepares the interview</span></li><li><strong>Submitted</strong><span>Consent and required-answer checks passed</span></li><li><strong>Under review</strong><span>Reviewer checks completeness and quality</span></li><li><strong>Verified</strong><span>Independent verifier confirms the evidence</span></li><li><strong>Approved</strong><span>Authorised officer approves the finding</span></li><li><strong>Published</strong><span>Separate disclosure review and publication</span></li></ol>
      <div class="research-lock"><strong>Live approvals are locked</strong><p>No account can approve, verify or publish through this prototype.</p></div>
    </section>
    <section class="research-page" data-research-panel="statistics" hidden>
      <div class="research-page-heading"><div><h3>Statistics and community reports</h3><p class="muted">Automatic calculations from verified, eligible, non-sensitive research responses.</p></div><span class="research-count">Preview only</span></div>
      <div class="research-stat-controls" aria-label="Statistics filters">
        <div class="field"><label for="researchStatsStudy">Study</label><select id="researchStatsStudy" disabled><option>No connected studies</option></select></div>
        <div class="field"><label for="researchStatsQuestionnaire">Questionnaire version</label><select id="researchStatsQuestionnaire" disabled><option>Not available yet</option></select></div>
        <div class="field"><label for="researchStatsFrom">Period from</label><input id="researchStatsFrom" type="date" disabled></div>
        <div class="field"><label for="researchStatsTo">Period to</label><input id="researchStatsTo" type="date" disabled></div>
        <button type="button" disabled>Calculate draft statistics</button>
      </div>
      <div class="research-stat-grid research-stat-grid-four">
        <article><strong>—</strong><span>Verified interviews</span></article>
        <article><strong>—</strong><span>Eligible responses</span></article>
        <article><strong>—</strong><span>Calculated indicators</span></article>
        <article><strong>—</strong><span>Published reports</span></article>
      </div>
      <div class="research-stat-empty">
        <strong>No calculated statistics are available in this preview.</strong>
        <p>After the database calculation workflow is reviewed and deployed, authorised research managers can generate draft snapshots from verified interviews. The figures will appear here only after the approved data connection is implemented.</p>
      </div>
      <div class="research-report-grid"><article><strong>Questionnaire reports</strong><p>Coverage, response rates and results for each approved instrument.</p></article><article><strong>Community profile</strong><p>Aggregated demographics, livelihoods, facilities and community resources.</p></article><article><strong>Needs and priorities</strong><p>Ranked community priorities with methodology and limitations.</p></article><article><strong>Project impact</strong><p>Baseline and follow-up indicators, outputs and reported outcomes.</p></article></div>
      <div class="research-safety research-safety-subtle"><strong>Privacy and calculation rules</strong><p>Only verified interviews and matching eligibility records enter calculations. Sensitive questions, free-text answers and exact location values are excluded. Small or reconstructable groups must be suppressed before publication.</p></div>
    </section>
    <section class="research-page" data-research-panel="studies" hidden>
      <div class="research-page-heading"><div><h3>Study management</h3><p class="muted">Register a research activity, define its purpose and select approved questionnaire versions.</p></div><span class="research-count">Backend locked</span></div>
      <div class="research-study-guidance"><strong>Required study controls</strong><ul><li>Unique study title, purpose and responsible VDC authority</li><li>Approved questionnaire version and respondent categories</li><li>Defined dates, geographic scope and field team</li><li>Consent wording, data classification and retention rules</li><li>Documented approval before fieldwork can begin</li></ul></div>
      <div class="research-preview-form research-study-preview-form">
        <strong>Study details — local validation preview</strong>
        <p class="research-note">This preview only checks field formats. It does not create, save or transmit a study.</p>
        <form id="researchStudyPreviewForm" novalidate>
          <div class="field"><label for="researchStudyCode">Study code</label><input id="researchStudyCode" maxlength="40" autocomplete="off" placeholder="e.g. STUDY-001"></div>
          <div class="field"><label for="researchStudyTitle">Study title</label><input id="researchStudyTitle" maxlength="160" autocomplete="off" placeholder="Enter a proposed study title"></div>
          <div class="field"><label for="researchStudyPurpose">Purpose</label><textarea id="researchStudyPurpose" rows="3" maxlength="4000" placeholder="Explain what the study is intended to understand"></textarea></div>
          <div class="field"><label for="researchStudyMethodology">Methodology (optional)</label><textarea id="researchStudyMethodology" rows="2" maxlength="4000" placeholder="Describe the proposed approach"></textarea></div>
          <div class="research-study-date-grid">
            <div class="field"><label for="researchStudyStart">Start date (optional)</label><input id="researchStudyStart" type="date"></div>
            <div class="field"><label for="researchStudyEnd">End date (optional)</label><input id="researchStudyEnd" type="date"></div>
          </div>
          <button type="submit" class="research-preview-check">Check draft fields (local preview)</button>
          <p id="researchStudyPreviewResult" class="research-adaptive-result" role="status" aria-live="polite">No study details have been checked.</p>
        </form>
      </div>
      <div class="research-record-empty"><strong>No registered studies are connected.</strong><p>Study creation is not enabled in this preview. When the backend is approved, authorised research managers will create and amend study records under a versioned audit trail.</p></div>
      <div class="research-action-row"><button type="button" disabled aria-disabled="true">Create study</button><button type="button" disabled aria-disabled="true">Select questionnaire versions</button></div>
      <p class="research-note">A study record does not itself authorise data collection. Fieldwork remains separately locked until permissions, consent, questionnaire approval and secure offline handling are verified.</p>
    </section>
    <section class="research-page" data-research-panel="calculation-review" hidden>
      <div class="research-page-heading"><div><h3>Calculation history and draft review</h3><p class="muted">Inspect calculation provenance and disclosure risks before any finding is approved.</p></div><span class="research-count">No live records</span></div>
      <div class="research-review-steps"><article><span>1</span><div><strong>Draft calculated</strong><p>Generated from verified interviews and the selected questionnaire revision.</p></div></article><article><span>2</span><div><strong>Disclosure review</strong><p>Check small groups, re-identification risk, missingness and geographic limitations.</p></div></article><article><span>3</span><div><strong>Finding approval</strong><p>An authorised officer reviews the methodology and approves the finding separately.</p></div></article><article><span>4</span><div><strong>Publication decision</strong><p>A separate disclosure-safe release decision controls whether a report may be shared.</p></div></article></div>
      <div class="research-record-empty"><strong>No calculation snapshots are available.</strong><p>History will show study, questionnaire version, reporting period, source revision watermark, calculation version and creator. This preview contains no sample or fabricated results.</p></div>
      <div class="research-review-controls"><label for="researchSnapshotSearch">Find a calculation snapshot</label><input id="researchSnapshotSearch" type="search" placeholder="Search by study or snapshot reference" disabled><label for="researchDisclosureDecision">Disclosure review decision</label><select id="researchDisclosureDecision" disabled><option>Awaiting connected records</option></select><label for="researchDisclosureReason">Review notes and suppression rationale</label><textarea id="researchDisclosureReason" rows="3" maxlength="2000" disabled placeholder="Enabled after authorised backend integration"></textarea></div>
      <div class="research-action-row"><button type="button" disabled aria-disabled="true">Save disclosure review</button><button type="button" disabled aria-disabled="true">Approve finding</button><button type="button" disabled aria-disabled="true">Publish report</button></div>
      <div class="research-lock"><strong>Separate decisions are enforced by design</strong><p>Generating a calculation cannot approve a finding. Approving a finding cannot publish it. Publication requires its own disclosure review and authorised decision.</p></div>
    </section>
    <section class="research-page" data-research-panel="external-register" hidden>
      <div class="research-page-heading"><div><h3>External statistics register</h3><p class="muted">Record published evidence from GBoS and other credible publishers without confusing wider-area figures with Torro Bah data.</p></div><span class="research-count">Backend locked</span></div>
      <div class="research-safety research-safety-subtle"><strong>Evidence register — no live records connected</strong><p>This screen is a structured interface preview. It does not register sources, import statistics or save observations. Only approved observations may be used in official VDC comparisons or reports.</p></div>
      <div class="research-review-steps">
        <article><span>1</span><div><strong>Register source</strong><p>Publisher, dataset title, official URL, access class, terms and update frequency.</p></div></article>
        <article><span>2</span><div><strong>Record observation</strong><p>Indicator definition, original value, unit, geography, reference period and release date.</p></div></article>
        <article><span>3</span><div><strong>Independent quality review</strong><p>Check source, method, denominator, geographic coverage, caveats and licence.</p></div></article>
        <article><span>4</span><div><strong>Separate approval</strong><p>A different authorised officer approves the observation for official VDC use.</p></div></article>
      </div>
      <div class="research-study-guidance"><strong>Required observation fields</strong><ul><li>Stable indicator code and definition</li><li>Original value and canonical unit/scale, with numerator and denominator where supplied</li><li>Geographic level, exact source label and verified geography identity</li><li>Reference-period type, exact start/end dates and publication date</li><li>Evidence type, methodology code, target population and limitations</li><li>Local relevance: context only or explicitly verified village geography</li><li>Source locator, revision link and access/terms classification</li></ul></div>
      <div class="research-record-empty"><strong>No external sources or observations are connected.</strong><p>When authorised backend integration is approved, this area will show registered sources, their last verification dates, observation revisions and workflow status. No sample figures are shown here.</p></div>
      <div class="research-action-row"><button type="button" disabled aria-disabled="true">Register source</button><button type="button" disabled aria-disabled="true">Add observation</button><button type="button" disabled aria-disabled="true">Review queue</button></div>
      <p class="research-note">Source registration does not verify an observation. A public source link does not establish that every underlying dataset is freely reusable.</p>
    </section>
    <section class="research-page" data-research-panel="comparisons" hidden>
      <div class="research-page-heading"><div><h3>Statistical comparison workspace</h3><p class="muted">Strict same-period pairwise eligibility checks. This workspace does not combine or publish values.</p></div><span class="research-count">Preview only</span></div>
      <div class="research-safety"><strong>Comparisons are locked until authorised database integration</strong><p>Both observations must be approved. Geography, indicator definition, canonical unit and scale, period, target population, evidence type, methodology and local-relevance classification must match.</p></div>
      <div class="research-study-guidance"><strong>Comparison eligibility checklist</strong><ul><li>Both observations have approved status</li><li>Indicator code and definition match exactly</li><li>Canonical unit and scale match exactly</li><li>Geographic level and verified identity match</li><li>Reference-period type and exact dates match</li><li>Target population, evidence basis and methodology match</li><li>Local-relevance classifications are consistent</li></ul></div>
      <div class="research-preview-form">
        <strong>Pairwise comparison request — interface only</strong>
        <p class="research-note">The selectors below are disabled because no approved observation records are connected. No comparison is run from this preview.</p>
        <div class="field"><label for="researchCompareLeft">First approved observation</label><select id="researchCompareLeft" disabled><option>No approved observations available</option></select></div>
        <div class="field"><label for="researchCompareRight">Second approved observation</label><select id="researchCompareRight" disabled><option>No approved observations available</option></select></div>
        <button type="button" class="research-preview-check" disabled aria-disabled="true">Check comparability</button>
      </div>
      <div class="research-record-empty"><strong>No comparison has been requested.</strong><p>When enabled, the system will return an explicit allowed/blocked result and issue codes for every mismatch. It will never silently omit an observation or infer a village value from a district, regional or national total.</p></div>
      <div class="research-lock"><strong>Not included in the first release</strong><p>Trend analysis, unit conversion, geographic roll-up/down, indicator harmonisation and village-level estimation remain disabled until separately designed and tested.</p></div>
    </section>
    <section class="research-page" data-research-panel="data-sources" hidden>
      <div class="research-page-heading"><div><h3>Free public statistics and research sources</h3><p class="muted">Use credible national and international evidence to guide study design and provide wider context.</p></div><span class="research-count">No-cost sources</span></div>
      <div class="research-safety research-safety-subtle"><strong>Important: external context is not village data</strong><p>National, rural/urban or regional estimates must never be presented as Torro Bah figures. Confirm the geography, reference year, sample design, denominator and access conditions before using any statistic.</p></div>
      <div class="research-source-grid">
        <article class="research-source-card"><strong>GBoS — 2024 Population and Housing Census</strong><p>Population, households, age structure, housing and social/economic characteristics. Check the published geographic detail before using settlement-level figures.</p><span>Public report</span><a href="https://www.gbosdata.org/downloads/157-2024-population-and-housing-census" target="_blank" rel="noopener noreferrer">Open official census report</a></article>
        <article class="research-source-card"><strong>GBoS — Statistical Downloads</strong><p>Official reports and tables covering census, MICS, labour, household surveys, food security, disability and other themes.</p><span>Many reports free; file terms vary</span><a href="https://www.gbosdata.org/downloads" target="_blank" rel="noopener noreferrer">Browse GBoS downloads</a></article>
        <article class="research-source-card"><strong>GBoS — Microdata Catalog</strong><p>Survey questionnaires, metadata, sampling design and coverage. Individual microdata may require registration, a request or approval.</p><span>Catalogue public; microdata conditions vary</span><a href="https://microdata.gbosdata.org/index.php/catalog" target="_blank" rel="noopener noreferrer">Open Microdata Catalog</a></article>
        <article class="research-source-card"><strong>2019/20 Gambia Demographic and Health Survey</strong><p>Household conditions, water, sanitation, education, maternal and child health. Use as dated survey context, not as a current Torro Bah census.</p><span>Public reports; microdata registration required</span><a href="https://www.gbosdata.org/downloads/76-reports-fact-sheets" target="_blank" rel="noopener noreferrer">Open GBoS reports and fact sheets</a></article>
        <article class="research-source-card"><strong>Multiple Indicator Cluster Survey (MICS)</strong><p>Child and maternal wellbeing, education, water, sanitation and protection. Check the survey round and the geographic representativeness of each result.</p><span>Reports public; microdata terms vary</span><a href="https://www.gbosdata.org/downloads" target="_blank" rel="noopener noreferrer">Find MICS releases at GBoS</a></article>
        <article class="research-source-card"><strong>GBoS — Labour Force Survey and Integrated Household Survey</strong><p>Employment, occupations, livelihoods, household expenditure and living conditions. Preserve survey year, weights and sampling limitations.</p><span>Reports/catalogue public; microdata terms vary</span><a href="https://www.gbosdata.org/downloads" target="_blank" rel="noopener noreferrer">Browse survey publications</a></article>
        <article class="research-source-card"><strong>UN Statistics Division — SDG Country Profile: The Gambia</strong><p>National Sustainable Development Goal indicators for planning and linking community priorities to wider development targets.</p><span>Public dashboard</span><a href="https://unstats.un.org/sdgs/dataportal/countryprofiles/gmb" target="_blank" rel="noopener noreferrer">Open SDG country profile</a></article>
        <article class="research-source-card"><strong>World Health Organization — The Gambia</strong><p>National health, water, sanitation and related indicators. Always retain the indicator reference year and methodology.</p><span>Public data portal</span><a href="https://data.who.int/countries/270" target="_blank" rel="noopener noreferrer">Open WHO country data</a></article>
        <article class="research-source-card"><strong>UNFPA — 2024 Census preliminary report</strong><p>Supplementary access to the preliminary census report. GBoS remains the primary national statistical producer.</p><span>Public publication page</span><a href="https://gambia.unfpa.org/en/publications/preliminary-report-2024-census-gambia" target="_blank" rel="noopener noreferrer">Open UNFPA publication</a></article>
      </div>
      <div class="research-record-empty"><strong>How external indicators should be recorded</strong><p>Store publisher, indicator, value, unit, geography, reference period, publication date, source URL, access date, methodology and licence/access conditions. Keep external figures separate from locally collected and VDC-verified results.</p></div>
      <p class="research-note">All listed sources are intended as no-cost public entry points. A public catalogue does not mean every underlying microdata file is freely downloadable or licensed for unrestricted reuse.</p>
    </section>
  `;
  const footer = shell.querySelector("footer");
  shell.insertBefore(panel, footer || null);

  const navButton = group.querySelector("#researchTab");
  navButton.addEventListener("click", () => {
    if (typeof switchTab === "function") switchTab("research");
    group.open = true;
  });

  const catalogue = panel.querySelector("#researchCatalogue");
  catalogue.innerHTML = catalog.map((item, index) =>
    '<article class="research-catalogue-card"><span class="research-catalogue-number">' +
    String(index + 1).padStart(2, "0") + '</span><div><strong>' + item[1] +
    '</strong><p>' + item[2] + '</p><p class="research-catalogue-status">Draft — not approved for fieldwork</p></div></article>'
  ).join("");

  panel.querySelectorAll("[data-research-page]").forEach(button => {
    button.addEventListener("click", () => {
      const page = button.dataset.researchPage;
      panel.querySelectorAll("[data-research-page]").forEach(b => b.classList.toggle("active", b === button));
      panel.querySelectorAll("[data-research-panel]").forEach(section => { section.hidden = section.dataset.researchPanel !== page; });
    });
  });

  const studyPreviewForm = panel.querySelector("#researchStudyPreviewForm");
  studyPreviewForm.addEventListener("submit", event => {
    event.preventDefault();
    const code = panel.querySelector("#researchStudyCode").value.trim();
    const title = panel.querySelector("#researchStudyTitle").value.trim();
    const purpose = panel.querySelector("#researchStudyPurpose").value.trim();
    const methodology = panel.querySelector("#researchStudyMethodology").value;
    const start = panel.querySelector("#researchStudyStart").value;
    const end = panel.querySelector("#researchStudyEnd").value;
    const errors = [];
    if (!/^[A-Z0-9][A-Z0-9_-]{2,39}$/.test(code)) errors.push("Study code must use 3–40 uppercase letters, numbers, hyphens or underscores.");
    if (title.length < 3 || title.length > 160) errors.push("Study title must contain 3–160 characters.");
    if (purpose.length < 10 || purpose.length > 4000) errors.push("Purpose must contain 10–4,000 characters.");
    if (methodology.length > 4000) errors.push("Methodology must not exceed 4,000 characters.");
    if (start && end && end < start) errors.push("End date cannot be earlier than start date.");
    const output = panel.querySelector("#researchStudyPreviewResult");
    output.textContent = errors.length
      ? "Preview checks found: " + errors.join(" ")
      : "Local field checks passed. No study was created, saved or transmitted.";
  });

  const roleSelect = panel.querySelector("#researchRole");
  const typeSelect = panel.querySelector("#researchRespondentType");
  const otherRoles = panel.querySelector("#researchOtherRoles");
  const result = panel.querySelector("#researchAdaptiveResult");
  function renderAdaptivePreview() {
    const respondent = typeSelect.value;
    const role = roleSelect.value;
    const extra = otherRoles.value.trim();
    if (!respondent) {
      result.innerHTML = "<strong>Choose a respondent category to preview the interview path.</strong>";
      return;
    }
    const common = ["Respondent context and voluntary consent", "Relevant household / individual / organisation profile", "Needs, priorities and community feedback"];
    const paths = {
      mason: ["Construction work and trade skills", "Building materials, tools and work opportunities", "Construction safety and training needs"],
      farmer: ["Land and farming activities", "Crops, livestock, inputs and seasonal challenges", "Markets, storage and agricultural support"],
      trader: ["Business type and operating conditions", "Employment, suppliers, customers and market access", "Finance, licensing and enterprise constraints"],
      teacher: ["Education role and institution context", "School access, learning resources and attendance", "Education quality and community needs"],
      health: ["Health service role and facility context", "Service availability, staffing and access barriers", "Community health priorities (no patient records)"],
      student: ["Education level and learning context", "Skills, training and future aspirations", "Youth participation and opportunities"],
      other: ["Primary activity and relevant experience", "Other livelihood or community roles", "Role-specific follow-up questions"]
    };
    const respondentLabels = {household:"Household",individual:"Individual",institution:"Institution",business:"Business",community_group:"Community group"};
    const roleLabels = {mason:"Mason / construction worker",farmer:"Farmer",trader:"Trader / business owner",teacher:"Teacher / education worker",health:"Health worker",student:"Student / learner",other:"Other / multiple roles"};
    const steps = common.concat(paths[role] || ["Role-specific questions will be selected after the role is confirmed."]);
    const safe = value => String(value).replace(/[&<>"']/g, ch => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[ch]));
    result.innerHTML = '<strong>Preview interview path</strong><p><b>Respondent:</b> ' + respondentLabels[respondent] +
      '<br><b>Role:</b> ' + (roleLabels[role] || "Not selected") +
      (extra ? '<br><b>Additional roles:</b> ' + safe(extra) : '') +
      '</p><ol>' + steps.map(step => '<li>' + step + '</li>').join("") + '</ol><small>Multiple roles are supported. The live engine will combine applicable sections and avoid asking duplicate questions.</small>';
  }
  typeSelect.addEventListener("change", renderAdaptivePreview);
  roleSelect.addEventListener("change", renderAdaptivePreview);
  otherRoles.addEventListener("input", renderAdaptivePreview);
})();

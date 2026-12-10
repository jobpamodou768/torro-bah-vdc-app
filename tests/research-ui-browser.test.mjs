import test from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const previewRoot = resolve(fileURLToPath(new URL("../preview/",import.meta.url)));
const mime = {
  ".html":"text/html; charset=utf-8",
  ".js":"text/javascript; charset=utf-8",
  ".css":"text/css; charset=utf-8",
  ".svg":"image/svg+xml",
  ".webmanifest":"application/manifest+json"
};
// Includes synthetic-only tests for the separate Research Governance Decision Register.
const supabaseStub = `
window.supabase = {
  createClient: () => ({
    auth: {
      getSession: async () => { window.__authRestoreFinished = true; return {data:{session:null},error:null}; },
      onAuthStateChange: () => ({data:{subscription:{unsubscribe(){}}}}),
      signOut: async () => ({error:null})
    },
    rpc: async (name, params) => {
      if (window.__mockRpcErrors?.[name]) return {data:null,error:{message:window.__mockRpcErrors[name]}};
      if (name === "get_my_vdc_permissions") return {data:window.__mockPermissions || [],error:null};
      if (name === "research_list_studies") return {data:window.__mockStudies || [],error:null};
      if (name === "research_list_aggregate_reports") return {data:window.__mockReportRows || [],error:null};
      if (name === "research_generate_aggregate_report") {
        window.__mockReportDetails={report_id:"mock-report-1",study_id:params?.p_study_id,generated_by:window.__mockUserId,source_snapshot_digest:"a".repeat(64),report:{study_code:"TB-REPORT-01",study_title:"Synthetic report study",instrument_code:"TB-REPORT-01",instrument_version:"1.0",respondent_count:5,respondent_count_suppressed:false,calculation_version:"aggregate-question-summary-v1",suppression_threshold:5,questions:[{question_id:"households",label:"Households interviewed",type:"integer",suppressed:false,answered_count:5,missing_count:0,average:5.6,distribution_suppressed:false,distribution:null},{question_id:"water_source",label:"Main water source",type:"single_choice",suppressed:false,answered_count:5,missing_count:0,distribution_suppressed:true,distribution:null}]} ,review:null,endorsement:null};
        window.__mockReportRows=[{report_id:"mock-report-1",study_id:params?.p_study_id,study_code:"TB-REPORT-01",study_title:"Synthetic report study",instrument_code:"TB-REPORT-01",instrument_version:"1.0",generated_at:"2026-12-10T06:00:00Z",review_outcome:null,endorsement_outcome:null}];
        return {data:"mock-report-1",error:null};
      }
      if (name === "research_get_aggregate_report") return {data:window.__mockReportDetails,error:null};
      if (name === "research_review_aggregate_report") {
        window.__mockLastAggregateReviewArgs=params;
        window.__mockReportDetails.review={outcome:params?.p_outcome,reviewer_user_id:window.__mockUserId,rationale:params?.p_rationale};
        if(window.__mockReportRows?.[0])window.__mockReportRows[0].review_outcome=params?.p_outcome;
        return {data:"mock-report-review-1",error:null};
      }
      if (name === "research_endorse_aggregate_report") {
        window.__mockLastAggregateEndorsementArgs=params;
        window.__mockReportDetails.endorsement={outcome:params?.p_outcome,chairperson_user_id:window.__mockUserId,rationale:params?.p_rationale};
        if(window.__mockReportRows?.[0])window.__mockReportRows[0].endorsement_outcome=params?.p_outcome;
        return {data:"mock-report-endorsement-1",error:null};
      }
      if (name === "research_create_instrument") {
        const item={id:"mock-instrument-1",study_id:params?.p_study_id,instrument_code:params?.p_code,instrument_version:params?.p_version,title:params?.p_title,purpose:params?.p_purpose,question_schema:params?.p_question_schema,status:"draft",created_by:window.__mockUserId};
        (window.__mockInstruments ||= []).push(item);return {data:item.id,error:null};
      }
      if (name === "research_submit_instrument") {
        const item=(window.__mockInstruments||[]).find(x=>x.id===params?.p_instrument_id);if(item)item.status="submitted";return {data:item?.id||null,error:null};
      }
      if (name === "research_decide_instrument") {
        const item=(window.__mockInstruments||[]).find(x=>x.id===params?.p_instrument_id);if(item){item.status=params?.p_decision==="approve"?"approved":"rejected";item.approval_note=params?.p_note;}return {data:item?.id||null,error:null};
      }
      if (name === "research_request_fieldwork") {
        const item={id:"mock-fieldwork-"+((window.__mockFieldworkAuthorizations||[]).length+1),study_id:params?.p_study_id,request_no:params?.p_request_no,fieldwork_start:params?.p_fieldwork_start,fieldwork_end:params?.p_fieldwork_end,safeguards:params?.p_safeguards,status:"pending_review",requested_by:window.__mockUserId,requested_at:"2026-12-09T00:10:00Z"};
        (window.__mockFieldworkAuthorizations ||= []).push(item);
        (window.__mockFieldworkEvents ||= []).push({authorization_id:item.id,actor_user_id:window.__mockUserId,event_type:"requested",event_data:{},occurred_at:item.requested_at});
        return {data:item.id,error:null};
      }
      if (name === "research_decide_fieldwork") {
        const item=(window.__mockFieldworkAuthorizations||[]).find(x=>x.id===params?.p_authorization_id);
        if(item){item.status=params?.p_authorize?"authorized":"rejected";item.decided_by=window.__mockUserId;item.rejection_reason=params?.p_authorize?null:params?.p_note;(window.__mockFieldworkEvents ||= []).push({authorization_id:item.id,actor_user_id:window.__mockUserId,event_type:item.status,event_data:{reason:item.rejection_reason},occurred_at:"2026-12-09T00:11:00Z"});}
        return {data:item?.id||null,error:null};
      }
      if (name === "research_record_participant_consent") {
        const auth=(window.__mockFieldworkAuthorizations||[]).find(x=>x.id===params?.p_authorization_id); const item={id:"mock-consent-"+((window.__mockConsents||[]).length+1),study_id:params?.p_study_id,fieldwork_authorization_id:params?.p_authorization_id,participant_ref:params?.p_participant_ref,consent_version:params?.p_consent_version,consent_decision:params?.p_decision,consent_method:params?.p_method,consented_at:"2026-12-09T00:15:00Z",withdrawn_at:null,instrument_id:auth?.instrument_id,instrument_version:auth?.instrument_version,instrument_digest:auth?.instrument_digest};
        (window.__mockConsents ||= []).push(item);return {data:item.id,error:null};
      }
      if (name === "research_withdraw_participant_consent") {
        const item=(window.__mockConsents||[]).find(x=>x.id===params?.p_consent_id);
        if(item){item.withdrawn_at="2026-12-09T00:16:00Z";item.withdrawal_scope=params?.p_scope;item.withdrawal_channel=params?.p_channel;}
        return {data:item?.id||null,error:null};
      }
      if (name === "research_manage_enumerator_assignment") {
        if(params?.p_action==="assign"){
          const item={id:"mock-assignment-"+((window.__mockEnumeratorAssignments||[]).length+1),study_id:params?.p_study_id,fieldwork_authorization_id:params?.p_authorization_id,enumerator_user_id:params?.p_enumerator_user_id,assignment_start:params?.p_start,assignment_end:params?.p_end,training_evidence_ref:params?.p_training_ref,safeguarding_check_ref:params?.p_safeguarding_ref,status:"active",created_at:"2026-12-09T00:13:00Z"};
          (window.__mockEnumeratorAssignments ||= []).push(item);
          (window.__mockEnumeratorEvents ||= []).push({assignment_id:item.id,actor_user_id:window.__mockUserId,event_type:"assigned",event_data:{},occurred_at:item.created_at});
          return {data:item.id,error:null};
        }
        const item=(window.__mockEnumeratorAssignments||[]).find(x=>x.id===params?.p_authorization_id);
        if(item){item.status=params?.p_action==="revoke"?"revoked":params?.p_action==="suspend"?"suspended":"active";item.status_reason=params?.p_reason;(window.__mockEnumeratorEvents ||= []).push({assignment_id:item.id,actor_user_id:window.__mockUserId,event_type:params?.p_action,event_data:{reason:params?.p_reason},occurred_at:"2026-12-09T00:14:00Z"});}
        return {data:item?.id||null,error:null};
      }
      if (name === "research_revoke_fieldwork") {
        const item=(window.__mockFieldworkAuthorizations||[]).find(x=>x.id===params?.p_authorization_id);
        if(item){item.status="revoked";item.revocation_reason=params?.p_reason;(window.__mockFieldworkEvents ||= []).push({authorization_id:item.id,actor_user_id:window.__mockUserId,event_type:"revoked",event_data:{reason:item.revocation_reason},occurred_at:"2026-12-09T00:12:00Z"});}
        return {data:item?.id||null,error:null};
      }
      if (name === "research_submit_response") {
        const item={id:"mock-response-"+((window.__mockResponseSubmissions||[]).length+1),consent_id:params?.p_consent_id,study_id:window.__mockStudyId,instrument_version:"1.0",submitted_at:"2026-12-09T00:20:00Z"};
        (window.__mockResponseSubmissions ||= []).push(item);window.__mockLastResponseArgs=params;return {data:item.id,error:null};
      }
      if (name === "research_request_response_correction") {
        window.__mockLastCorrectionRequestArgs=params;
        const item={id:"mock-correction-request-1",submission_id:params?.p_submission_id,answer_id:params?.p_answer_id,requester_user_id:window.__mockUserId,proposed_answer:params?.p_proposed_answer,reason:params?.p_reason,requested_at:"2026-12-10T01:00:00Z"};
        (window.__mockCorrectionRequests ||= []).push(item);return {data:item.id,error:null};
      }
      if (name === "research_get_response_correction_value") {
        const item=(window.__mockCorrectionRequests||[]).find(x=>x.id===params?.p_request_id);
        return {data:item?.proposed_answer??null,error:item?null:{message:"Not found"}};
      }
      if (name === "research_review_response_correction") {
        window.__mockLastCorrectionReviewArgs=params;
        const item={id:"mock-correction-review-1",request_id:params?.p_request_id,recommendation:params?.p_recommendation,rationale:params?.p_rationale,reviewer_user_id:window.__mockUserId,reviewed_at:"2026-12-10T01:01:00Z"};
        (window.__mockCorrectionReviews ||= []).push(item);return {data:item.id,error:null};
      }
      if (name === "research_decide_response_correction") {
        window.__mockLastCorrectionDecisionArgs=params;
        const item={id:"mock-correction-decision-1",request_id:params?.p_request_id,outcome:params?.p_outcome,rationale:params?.p_rationale,decided_by:window.__mockUserId,decided_at:"2026-12-10T01:02:00Z"};
        (window.__mockCorrectionDecisions ||= []).push(item);
        return {data:item.id,error:null};
      }
      if (name === "research_propose_response_disposition") {
        window.__mockLastDispositionProposalArgs=params;
        const item={id:"mock-disposition-proposal-1",case_id:params?.p_case_id,decision:params?.p_decision,rationale:params?.p_rationale,proposed_by:window.__mockUserId,proposed_at:"2026-12-09T00:40:00Z"};
        (window.__mockDispositionProposals ||= []).push(item);return {data:item.id,error:null};
      }
      if (name === "research_decide_response_disposition") {
        window.__mockLastDispositionDecisionArgs=params;
        const item={id:"mock-disposition-endorsement-1",proposal_id:params?.p_proposal_id,outcome:params?.p_outcome,rationale:params?.p_rationale,decided_by:window.__mockUserId,decided_at:"2026-12-09T00:41:00Z"};
        (window.__mockDispositionEndorsements ||= []).push(item);return {data:item.id,error:null};
      }
      if (name === "research_record_response_disposition_review") {
        window.__mockLastDispositionReviewArgs=params;
        const item={id:"mock-disposition-review-1",case_id:params?.p_case_id,recommendation:params?.p_recommendation,rationale:params?.p_rationale,reviewed_at:"2026-12-09T00:30:00Z"};
        (window.__mockDispositionReviews ||= []).push(item);
        return {data:item.id,error:null};
      }
      if (name === "research_governance_create") {
        const item={id:"mock-governance-"+((window.__mockGovernanceDecisions||[]).length+1),decision_code:params?.p_decision_code,title:params?.p_title,decision_text:params?.p_decision_text,rationale:params?.p_rationale,evidence:params?.p_evidence,status:"draft",proposed_by:window.__mockUserId,version_no:1};
        (window.__mockGovernanceDecisions ||= []).push(item); (window.__mockGovernanceEvents ||= []).push({id:"event-created-"+item.id,decision_id:item.id,actor_user_id:window.__mockUserId,event_type:"created",event_data:{},occurred_at:"2026-12-09T00:00:00Z"}); return {data:item.id,error:null};
      }
      if (name === "research_governance_submit") {
        const item=(window.__mockGovernanceDecisions||[]).find(x=>x.id===params?.p_decision_id); if(item){item.status="submitted";(window.__mockGovernanceEvents ||= []).push({id:"event-submitted-"+item.id,decision_id:item.id,actor_user_id:window.__mockUserId,event_type:"submitted",event_data:{},occurred_at:"2026-12-09T00:01:00Z"});} return {data:item?.id||null,error:null};
      }
      if (name === "research_governance_endorse") {
        const item=(window.__mockGovernanceDecisions||[]).find(x=>x.id===params?.p_decision_id); if(item){item.status="endorsed";item.endorsement_note=params?.p_note;(window.__mockGovernanceEvents ||= []).push({id:"event-endorsed-"+item.id,decision_id:item.id,actor_user_id:window.__mockUserId,event_type:"endorsed",event_data:{note:params?.p_note},occurred_at:"2026-12-09T00:02:00Z"});} return {data:item?.id||null,error:null};
      }
      if (name === "research_governance_reject") {
        const item=(window.__mockGovernanceDecisions||[]).find(x=>x.id===params?.p_decision_id); if(item){item.status="rejected";item.rejection_reason=params?.p_reason;(window.__mockGovernanceEvents ||= []).push({id:"event-rejected-"+item.id,decision_id:item.id,actor_user_id:window.__mockUserId,event_type:"rejected",event_data:{reason:params?.p_reason},occurred_at:"2026-12-09T00:03:00Z"});} return {data:item?.id||null,error:null};
      }
      return {data:null,error:null};
    },
    from: (table) => {
      const query = {
        select(){return this;},
        eq(){return this;},
        in(){return this;},
        order(){return this;},
        then(resolve,reject){const rows=table==="research_governance_events"?(window.__mockGovernanceEvents||[]):table==="research_fieldwork_authorizations"?(window.__mockFieldworkAuthorizations||[]):table==="research_fieldwork_authorization_events"?(window.__mockFieldworkEvents||[]):table==="research_enumerator_assignments"?(window.__mockEnumeratorAssignments||[]):table==="research_enumerator_assignment_events"?(window.__mockEnumeratorEvents||[]):table==="research_participant_consents"?(window.__mockConsents||[]):table==="research_participant_consent_events"?(window.__mockConsentEvents||[]):table==="research_instruments"?(window.__mockInstruments||[]):table==="research_response_effective_answers"?(window.__mockEffectiveAnswers||[]):table==="research_response_correction_requests"?(window.__mockCorrectionRequests||[]):table==="research_response_correction_reviews"?(window.__mockCorrectionReviews||[]):table==="research_response_correction_decisions"?(window.__mockCorrectionDecisions||[]):table==="research_response_submissions"?(window.__mockResponseSubmissions||[]).filter(x=>!(window.__mockConsents||[]).some(c=>c.id===x.consent_id&&c.withdrawn_at)):table==="research_response_disposition_cases"?(window.__mockDispositionCases||[]):table==="research_response_disposition_reviews"?(window.__mockDispositionReviews||[]):table==="research_response_disposition_controller_proposals"?(window.__mockDispositionProposals||[]):table==="research_response_disposition_controller_endorsements"?(window.__mockDispositionEndorsements||[]):table==="members"?(window.__mockMembers||[]):(window.__mockGovernanceDecisions||[]);return Promise.resolve({data:rows,error:null}).then(resolve,reject);},
        limit: async () => ({data:[],error:{message:"Research table not installed in isolated UI smoke test"}})
      };
      return query;
    }
  })
};
`;

test("Research module renders, checks access and hides management pages from enumerators in Chromium",{
  timeout:60000
},async()=>{
  const server=createServer(async(req,res)=>{
    try{
      const pathname=decodeURIComponent(new URL(req.url,"http://127.0.0.1").pathname);
      const relative=pathname==="/"?"index.html":pathname.replace(/^\/+/, "");
      const target=resolve(previewRoot,relative);
      if(target!==previewRoot&&!target.startsWith(previewRoot+sep)){
        res.writeHead(403);res.end("Forbidden");return;
      }
      const body=await readFile(target);
      res.writeHead(200,{"Content-Type":mime[extname(target)]||"application/octet-stream"});
      res.end(body);
    }catch{
      res.writeHead(404);res.end("Not found");
    }
  });
  await new Promise(resolveListen=>server.listen(4173,"127.0.0.1",resolveListen));
  let browser;
  const pageErrors=[];
  try{
    browser=await chromium.launch({headless:true,args:["--no-sandbox"]});
    const page=await browser.newPage();
    page.on("pageerror",error=>pageErrors.push(error.message));
    await page.route("https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2",route=>
      route.fulfill({status:200,contentType:"application/javascript",body:supabaseStub})
    );
    await page.addInitScript(()=>{
      Object.defineProperty(navigator,"serviceWorker",{
        configurable:true,value:{register:async()=>({})}
      });
    });
    await page.goto("http://127.0.0.1:4173/index.html",{waitUntil:"domcontentloaded"});
    await page.waitForSelector("#loginScreen");
    await page.waitForFunction(() => window.__authRestoreFinished === true);
    await page.waitForTimeout(50);
    assert.equal(await page.locator("#researchTab").isHidden(),true);

    const readiness = await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"create_research_projects"},{permission_code:"manage_research_governance"},{permission_code:"manage_research_instruments"}];
      window.__mockStudies=[{id:"synthetic-approved-study",study_code:"TB-APPROVED-01",title:"Synthetic approved study",status:"approved"}];
      window.__mockInstruments=[];
      window.__mockUserId="synthetic-secretary";
      window.__mockGovernanceDecisions=[];
      window.__mockGovernanceEvents=[];
      const context={
        user:{id:"synthetic-secretary"},
        vdcId:"synthetic-vdc",
        roleCodes:["secretary_general"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      };
      await window.initializeResearchModule(context);
      return {
        user:context.user.id,
        vdc:context.vdcId,
        roles:context.roleCodes,
        client:typeof context.supabaseClient,
        initializer:typeof window.initializeResearchModule,
        tabHidden:document.getElementById("researchTab").hidden,
        groupHidden:document.getElementById("researchTab").closest(".nav-group").hidden
      };
    });
    assert.equal(readiness.tabHidden,false,JSON.stringify(readiness));
    assert.match(await page.locator("#researchModuleStatus").innerText(),/project registry is connected/i);
    await page.evaluate(()=>{document.getElementById("loginScreen").hidden=true;document.getElementById("appShell").hidden=false;});
    await page.locator("#researchTab").evaluate(el=>{el.closest("details").open=true;});
    await page.locator("#researchTab").click();
    assert.equal(await page.locator("#research").evaluate(el=>el.classList.contains("active")),true);
    assert.equal(await page.locator('[data-research-page="devices"]').isVisible(),true);
    await page.locator('[data-research-page="studies"]').click();
    assert.equal(await page.locator("#researchStudyForm").isVisible(),true);
    // SG creates and submits a labelled instrument; Chairperson independently approves it.
    await page.locator('#researchInstrumentForm [name="study_id"]').selectOption("synthetic-approved-study");
    await page.locator('#researchInstrumentForm [name="instrument_code"]').fill("TB-UI-01");
    await page.locator('#researchInstrumentForm [name="instrument_version"]').fill("1.0");
    await page.locator('#researchInstrumentForm [name="title"]').fill("Synthetic household questionnaire");
    await page.locator('#researchInstrumentForm [name="purpose"]').fill("Synthetic test instrument for the independent approval workflow.");
    await page.locator('#researchInstrumentQuestions [name="label"]').fill("What is the main household water source?");
    await page.locator('#researchInstrumentQuestions [name="id"]').fill("water_source");
    await page.locator("#researchInstrumentForm button[type=submit]").click();
    await page.getByText(/Questionnaire draft saved/).waitFor();
    await page.getByRole("button",{name:"Submit for approval"}).click();
    await page.getByText(/submitted for independent Chairperson approval/).waitFor();
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"approve_research_instruments"},{permission_code:"approve_research_projects"}];
      window.__mockUserId="synthetic-chairperson";
      await window.initializeResearchModule({user:{id:"synthetic-chairperson"},vdcId:"synthetic-vdc",roleCodes:["chairperson"],supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")});
    });
    await page.locator('[data-research-page="studies"]').click();
    await page.getByText("What is the main household water source?").waitFor();
    await page.getByRole("button",{name:"Approve questionnaire"}).click();
    await page.getByText(/Questionnaire approved/).waitFor();
    assert.match(await page.locator("#researchInstrumentList").innerText(),/approved/);
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"create_research_projects"},{permission_code:"manage_research_governance"},{permission_code:"manage_research_instruments"}];
      window.__mockUserId="synthetic-secretary";
      await window.initializeResearchModule({user:{id:"synthetic-secretary"},vdcId:"synthetic-vdc",roleCodes:["secretary_general"],supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")});
    });
    assert.equal(await page.locator('[data-research-panel="fieldwork"] form, [data-research-panel="fieldwork"] input, [data-research-panel="fieldwork"] textarea, [data-research-panel="fieldwork"] select, [data-research-panel="offline"] form, [data-research-panel="offline"] input, [data-research-panel="offline"] textarea, [data-research-panel="offline"] select').count(),0);

    // Governance Decision Register: proposer drafts/submits; Chairperson independently endorses/rejects.
    await page.locator('[data-research-page="governance"]').click();
    assert.equal(await page.locator("#researchGovernanceForm").isVisible(),true);
    await page.locator('#researchGovernanceForm [name="decision_code"]').fill("GOV-TEST-001");
    await page.locator('#researchGovernanceForm [name="title"]').fill("Synthetic governance test decision");
    await page.locator('#researchGovernanceForm [name="decision_text"]').fill("This synthetic proposal tests the separate governance approval workflow.");
    await page.locator('#researchGovernanceForm [name="rationale"]').fill("Automated test only; no real VDC decision.");
    await page.locator("#researchGovernanceForm button[type=submit]").click();
    await page.getByText("GOV-TEST-001").waitFor();
    await page.locator("#researchGovernanceList h5").filter({hasText:"Audit history"}).first().waitFor();
    await page.getByText(/created · Actor reference/).first().waitFor();
    const acceptDialogs = dialog=>dialog.accept();
    page.on("dialog",acceptDialogs);
    await page.getByRole("button",{name:"Submit for Chairperson review"}).click();
    await page.getByText("submitted",{exact:false}).first().waitFor();

    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"approve_research_projects"}];
      window.__mockUserId="synthetic-chairperson";
      await window.initializeResearchModule({
        user:{id:"synthetic-chairperson"},vdcId:"synthetic-vdc",roleCodes:["chairperson"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="governance"]').click();
    assert.equal(await page.getByRole("button",{name:"Endorse decision"}).isVisible(),true);
    await page.getByRole("button",{name:"Endorse decision"}).click();
    await page.waitForFunction(()=>document.getElementById("researchGovernanceList").innerText.includes("endorsed"));
    assert.match(await page.locator("#researchGovernanceList").innerText(),/endorsed/i);

    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"manage_research_governance"},{permission_code:"create_research_projects"}];
      window.__mockUserId="synthetic-secretary";
      await window.initializeResearchModule({
        user:{id:"synthetic-secretary"},vdcId:"synthetic-vdc",roleCodes:["secretary_general"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="governance"]').click();
    await page.locator('#researchGovernanceForm [name="decision_code"]').fill("GOV-TEST-002");
    await page.locator('#researchGovernanceForm [name="title"]').fill("Synthetic rejection test decision");
    await page.locator('#researchGovernanceForm [name="decision_text"]').fill("This second synthetic proposal tests written rejection handling.");
    await page.locator("#researchGovernanceForm button[type=submit]").click();
    await page.getByRole("button",{name:"Submit for Chairperson review"}).last().click();
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"approve_research_projects"}];
      window.__mockUserId="synthetic-chairperson";
      await window.initializeResearchModule({
        user:{id:"synthetic-chairperson"},vdcId:"synthetic-vdc",roleCodes:["chairperson"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="governance"]').click();
    page.off("dialog",acceptDialogs);
    page.on("dialog",async dialog=>{if(dialog.type()==="prompt")await dialog.accept("Synthetic test rejection reason.");else await dialog.accept();});
    await page.getByRole("button",{name:"Reject with written reason"}).click();
    await page.waitForFunction(()=>document.getElementById("researchGovernanceList").innerText.includes("Synthetic test rejection reason."));
    assert.match(await page.locator("#researchGovernanceList").innerText(),/Synthetic test rejection reason/i);

    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"approve_research_projects"}];
      window.__mockStudies=[{
        id:"synthetic-study",study_code:"TEST-001",title:"Synthetic pending project",
        purpose:"Synthetic project used only to test independent review controls.",
        status:"pending_approval",created_by:"synthetic-secretary"
      }];
      await window.initializeResearchModule({
        user:{id:"synthetic-chairperson"},
        vdcId:"synthetic-vdc",
        roleCodes:["chairperson"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="studies"]').click();
    assert.equal(await page.locator("#researchStudyForm").isHidden(),true);
    assert.equal(await page.getByRole("button",{name:"Review and approve"}).isVisible(),true);
    assert.equal(await page.getByRole("button",{name:"Reject with written reason"}).isVisible(),true);

    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"audit_research_history"}];
      await window.initializeResearchModule({
        user:{id:"synthetic-auditor"},
        vdcId:"synthetic-vdc",
        roleCodes:["auditor"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="studies"]').click();
    assert.equal(await page.locator("#researchStudyForm").isHidden(),true);
    assert.equal(await page.locator("#researchStudiesList button").count(),0);

    // Fieldwork gate UI: SG requests; a separate Chairperson account authorizes.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"create_research_projects"},{permission_code:"request_research_fieldwork"}];
      window.__mockUserId="synthetic-secretary";
      window.__mockStudies=[{id:"synthetic-approved-study",study_code:"APPROVED-01",title:"Approved synthetic study",status:"approved",created_by:"another-user"}];
      window.__mockFieldworkAuthorizations=[];
      window.__mockFieldworkEvents=[];
      await window.initializeResearchModule({
        user:{id:"synthetic-secretary"},vdcId:"synthetic-vdc",roleCodes:["secretary_general"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    assert.equal(await page.locator("#researchFieldworkAuthorizationForm").isVisible(),true);
    await page.locator('#researchFieldworkAuthorizationForm [name="study_id"]').selectOption("synthetic-approved-study");
    await page.locator('#researchFieldworkAuthorizationForm [name="request_no"]').fill("FW-UI-001");
    await page.locator('#researchFieldworkAuthorizationForm [name="fieldwork_start"]').fill("2026-12-10");
    await page.locator('#researchFieldworkAuthorizationForm [name="fieldwork_end"]').fill("2026-12-12");
    for(const [name,value] of [["ethics_clearance_ref","ETHICS-UI-001"],["consent_protocol_ref","CONSENT-UI-001"],["approved_instrument_ref","INSTRUMENT-UI-001"],["enumerator_plan_ref","ENUM-UI-001"],["safety_plan_ref","SAFETY-UI-001"]]){
      await page.locator('#researchFieldworkAuthorizationForm [name="'+name+'"]').fill(value);
    }
    await page.locator("#researchFieldworkAuthorizationForm button[type=submit]").click();
    await page.getByText("FW-UI-001").waitFor();
    assert.match(await page.locator("#researchFieldworkAuthorizationList").innerText(),/pending_review/);
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"authorize_research_fieldwork"}];
      window.__mockUserId="synthetic-chairperson";
      await window.initializeResearchModule({
        user:{id:"synthetic-chairperson"},vdcId:"synthetic-vdc",roleCodes:["chairperson"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    await page.getByRole("button",{name:"Authorize fieldwork"}).waitFor();
    await page.getByRole("button",{name:"Authorize fieldwork"}).click();
    await page.getByText("Status: authorized",{exact:false}).first().waitFor();
    await page.getByRole("button",{name:"Revoke fieldwork authorization"}).click();
    await page.getByText("Status: revoked",{exact:false}).first().waitFor();
    assert.match(await page.locator("#researchFieldworkAuthorizationList").innerText(),/Synthetic test rejection reason/);

    // Secretary General assignment interface: only approved VDC members can be selected for an authorized request.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"request_research_fieldwork"},{permission_code:"manage_research_enumerator_assignments"}];
      window.__mockUserId="synthetic-secretary";
      window.__mockToday=new Date().toISOString().slice(0,10);
      const nextDay=new Date();nextDay.setDate(nextDay.getDate()+1);window.__mockTomorrow=nextDay.toISOString().slice(0,10);
      window.__mockFieldworkAuthorizations.push({
        id:"synthetic-fw-authorized-2",study_id:"synthetic-approved-study",request_no:"FW-AUTH-002",
        fieldwork_start:window.__mockToday,fieldwork_end:window.__mockTomorrow,status:"authorized",instrument_id:"mock-instrument-approved",instrument_version:"1.0",instrument_digest:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",safeguards:{consent_protocol_ref:"CONSENT-UI-PROTOCOL-01"}
      });
      window.__mockStudyId="synthetic-approved-study";
      window.__mockInstruments=[{id:"mock-instrument-approved",study_id:"synthetic-approved-study",instrument_version:"1.0",content_digest:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",title:"Synthetic approved questionnaire",status:"approved",question_schema:[{id:"q_households",label:"Households covered",type:"integer",required:true},{id:"q_access",label:"Reliable water access?",type:"boolean",required:true},{id:"q_source",label:"Main water source",type:"single_choice",required:false,options:["Tap","Borehole"]}]}];
      window.__mockResponseSubmissions=[];
      window.__mockMembers=[{user_id:"synthetic-enumerator",full_name:"Synthetic Enumerator"}];
      window.__mockEnumeratorAssignments=[];
      window.__mockEnumeratorEvents=[];
      await window.initializeResearchModule({
        user:{id:"synthetic-secretary"},vdcId:"synthetic-vdc",roleCodes:["secretary_general"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    const assignmentUiState=await page.evaluate(()=>({
      mockPermissions:window.__mockPermissions,
      formHidden:document.getElementById("researchEnumeratorAssignmentForm")?.hidden,
      status:document.getElementById("researchEnumeratorAssignmentMessage")?.innerText,
      panelFound:!!document.querySelector('[data-research-panel="fieldwork"]')
    }));
    assert.equal(assignmentUiState.formHidden,false,JSON.stringify(assignmentUiState));
    await page.locator('#researchEnumeratorAssignmentForm [name="authorization_id"]').selectOption("synthetic-fw-authorized-2");
    await page.locator('#researchEnumeratorAssignmentForm [name="enumerator_user_id"]').selectOption("synthetic-enumerator");
    await page.locator('#researchEnumeratorAssignmentForm [name="assignment_start"]').fill(await page.evaluate(()=>window.__mockToday));
    await page.locator('#researchEnumeratorAssignmentForm [name="assignment_end"]').fill(await page.evaluate(()=>window.__mockTomorrow));
    await page.locator('#researchEnumeratorAssignmentForm [name="training_evidence_ref"]').fill("TRAINING-CI-001");
    await page.locator('#researchEnumeratorAssignmentForm [name="safeguarding_check_ref"]').fill("SAFEGUARD-CI-001");
    await page.locator("#researchEnumeratorAssignmentForm button[type=submit]").click();
    await page.waitForFunction(()=>document.getElementById("researchEnumeratorAssignmentList").innerText.includes("active"));
    assert.match(await page.locator("#researchEnumeratorAssignmentList").innerText(),/active/);
    assert.match(await page.locator("#researchEnumeratorAssignmentMessage").innerText(),/Success: enumerator assignment recorded/i);

    // Assigned enumerator records voluntary consent before any respondent questionnaire work.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"collect_research"}];
      window.__mockUserId="synthetic-enumerator";
      window.__mockConsents=[];
      await window.initializeResearchModule({
        user:{id:"synthetic-enumerator"},vdcId:"synthetic-vdc",roleCodes:["research_enumerator"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    await page.locator("#researchParticipantConsentForm").waitFor();
    await page.locator('#researchParticipantConsentForm [name="assignment_id"]').selectOption("mock-assignment-1");
    await page.locator('#researchParticipantConsentForm [name="participant_ref"]').fill("PSEUDO-UI-001");
    await page.locator('#researchParticipantConsentForm [name="consent_version"]').fill("v1.0");
    await page.locator('#researchParticipantConsentForm [name="decision"]').selectOption("agreed");
    await page.locator('#researchParticipantConsentForm [name="method"]').selectOption("written");
    await page.locator("#researchParticipantConsentForm button[type=submit]").click();
    await page.waitForFunction(()=>document.getElementById("researchParticipantConsentMessage").innerText.includes("Success: participant consent decision recorded"));
    assert.match(await page.locator("#researchParticipantConsentList").innerText(),/PSEUDO-UI-001/);

    // Online-only response capture: matching consent + exact approved instrument, review lock, and receipt.
    await page.locator('#researchResponseCaptureForm [name="assignment_id"]').selectOption("mock-assignment-1");
    await page.locator('#researchResponseCaptureForm [name="consent_id"]').selectOption("mock-consent-1");
    await page.locator('#researchResponseQuestionnaire [name="q_households"]').fill("3");
    await page.locator('#researchResponseQuestionnaire [name="q_access"]').selectOption("true");
    await page.locator('#researchResponseQuestionnaire [name="q_source"]').selectOption("Borehole");
    await page.locator("#researchResponseReviewButton").click();
    assert.equal(await page.locator("#researchResponseReview").isVisible(),true);
    assert.equal(await page.locator('#researchResponseQuestionnaire [name="q_households"]').isDisabled(),true);
    assert.match(await page.locator("#researchResponseReviewSummary").innerText(),/Households covered: 3/);
    await page.locator("#researchResponseEditButton").click();
    assert.equal(await page.locator('#researchResponseQuestionnaire [name="q_households"]').isDisabled(),false);
    await page.locator('#researchResponseQuestionnaire [name="q_households"]').fill("4");
    await page.locator("#researchResponseReviewButton").click();
    assert.match(await page.locator("#researchResponseReviewSummary").innerText(),/Households covered: 4/);
    await page.locator("#researchResponseSubmitButton").click();
    await page.getByText(/Success: response submitted/).waitFor();
    const responseArgs=await page.evaluate(()=>window.__mockLastResponseArgs);
    assert.equal(responseArgs.p_vdc_id,"synthetic-vdc");
    assert.equal(responseArgs.p_fieldwork_authorization_id,"synthetic-fw-authorized-2");
    assert.equal(responseArgs.p_consent_id,"mock-consent-1");
    assert.equal(responseArgs.p_answers.q_households,4);
    assert.equal(responseArgs.p_answers.q_access,true);
    assert.equal(responseArgs.p_answers.q_source,"Borehole");
    assert.equal(typeof responseArgs.p_idempotency_key,"string");
    assert.equal(responseArgs.p_idempotency_key.length,32);
    assert.equal("p_actor_user_id" in responseArgs,false);

    await page.locator('#researchParticipantWithdrawalForm [name="consent_id"]').selectOption("mock-consent-1");
    await page.locator('#researchParticipantWithdrawalForm [name="scope"]').selectOption("future_and_existing_data_review");
    await page.locator("#researchParticipantWithdrawalForm button[type=submit]").click();
    await page.waitForFunction(()=>document.getElementById("researchParticipantConsentMessage").innerText.includes("Success: participant withdrawal recorded"));
    assert.match(await page.locator("#researchParticipantConsentMessage").innerText(),/Existing-data review case opened for the Auditor/i);
    assert.match(await page.locator("#researchParticipantConsentList").innerText(),/future_and_existing_data_review/);
    assert.equal(await page.locator("#researchResponseCaptureForm [name=consent_id] option").count(),1);
    assert.equal((await page.locator("#researchResponseSubmissionList").innerText()).includes("mock-response-1"),false);

    await page.evaluate(async()=>{
      window.__mockPermissions=[];
      window.__mockStudies=[];
      await window.initializeResearchModule({
        user:{id:"synthetic-enumerator"},
        vdcId:"synthetic-vdc",
        roleCodes:["research_enumerator"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator('[data-research-page="fieldwork"]').isVisible(),true);
    assert.equal(await page.locator('[data-research-page="offline"]').isHidden(),true);
    assert.equal(await page.locator('[data-research-page="devices"]').isHidden(),true);
    assert.equal(await page.locator('[data-research-page="reports"]').isHidden(),true);
    assert.equal(await page.locator("#researchStudyWorkspace").isHidden(),true);

    // Auditor independently reviews a withdrawal case; the UI records a recommendation only.
    await page.evaluate(async()=>{
      window.__mockPermissions=[
        {permission_code:"audit_research_history"},
        {permission_code:"review_research_response_disposition"}
      ];
      window.__mockUserId="synthetic-auditor";
      window.__mockDispositionCases=[{
        id:"mock-disposition-case-1",study_id:"synthetic-approved-study",
        participant_ref:"RESP-PARTICIPANT-001",case_type:"participant_withdrawal_existing_data_review",
        status:"pending_review",opened_at:"2026-12-09T00:25:00Z"
      }];
      window.__mockDispositionReviews=[];
      await window.initializeResearchModule({
        user:{id:"synthetic-auditor"},vdcId:"synthetic-vdc",
        roleCodes:["auditor"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    assert.equal(await page.locator("#researchResponseDispositionAuditorWorkspace").isVisible(),true);
    await page.locator('#researchResponseDispositionAuditorCases select[name="recommendation"]').selectOption("retain_restricted_pending_data_controller_decision");
    await page.locator('#researchResponseDispositionAuditorCases textarea[name="rationale"]').fill("Synthetic Auditor review recommends restricted retention pending an authorised data-controller decision.");
    await page.locator('#researchResponseDispositionAuditorCases button[type="submit"]').click();
    await page.waitForFunction(()=>document.getElementById("researchResponseDispositionAuditorCases").innerText.includes("Auditor recommendation recorded"));
    const dispositionArgs=await page.evaluate(()=>window.__mockLastDispositionReviewArgs);
    assert.equal(dispositionArgs.p_vdc_id,"synthetic-vdc");
    assert.equal(dispositionArgs.p_case_id,"mock-disposition-case-1");
    assert.equal(dispositionArgs.p_recommendation,"retain_restricted_pending_data_controller_decision");
    assert.equal(typeof dispositionArgs.p_rationale,"string");
    // Secretary General proposes a non-destructive disposition; Chairperson independently decides.
    await page.evaluate(async()=>{
      window.__mockPermissions=[
        {permission_code:"propose_research_response_disposition"}
      ];
      window.__mockDispositionProposals=[];
      window.__mockDispositionEndorsements=[];
      window.__mockUserId="synthetic-secretary";
      await window.initializeResearchModule({
        user:{id:"synthetic-secretary"},vdcId:"synthetic-vdc",
        roleCodes:["secretary_general"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    assert.equal(await page.locator("#researchResponseDispositionControllerWorkspace").isVisible(),true);
    await page.locator('#researchResponseDispositionControllerCases select[name="decision"]').selectOption("retain_restricted");
    await page.locator('#researchResponseDispositionControllerCases textarea[name="rationale"]').fill("Synthetic Secretary General proposal: retain the respondent record under restricted access while retention requirements are checked.");
    await page.locator('#researchResponseDispositionControllerCases button[type="submit"]').click();
    await page.waitForFunction(()=>document.getElementById("researchResponseDispositionControllerCases").innerText.includes("Secretary General proposal"));
    const proposalArgs=await page.evaluate(()=>window.__mockLastDispositionProposalArgs);
    assert.equal(proposalArgs.p_vdc_id,"synthetic-vdc");
    assert.equal(proposalArgs.p_case_id,"mock-disposition-case-1");
    assert.equal(proposalArgs.p_decision,"retain_restricted");
    assert.equal(typeof proposalArgs.p_rationale,"string");

    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"approve_research_response_disposition"}];
      window.__mockUserId="synthetic-chairperson";
      await window.initializeResearchModule({
        user:{id:"synthetic-chairperson"},vdcId:"synthetic-vdc",
        roleCodes:["chairperson"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    assert.equal(await page.locator("#researchResponseDispositionControllerWorkspace").isVisible(),true);
    await page.locator('#researchResponseDispositionControllerCases textarea[name="rationale"]').fill("Synthetic Chairperson independent endorsement; no deletion or anonymisation is authorised.");
    await page.getByRole("button",{name:"Endorse proposal"}).click();
    await page.waitForFunction(()=>document.getElementById("researchResponseDispositionControllerCases").innerText.includes("Chairperson outcome: endorsed"));
    const decisionArgs=await page.evaluate(()=>window.__mockLastDispositionDecisionArgs);
    assert.equal(decisionArgs.p_vdc_id,"synthetic-vdc");
    assert.equal(decisionArgs.p_proposal_id,"mock-disposition-proposal-1");
    assert.equal(decisionArgs.p_outcome,"endorsed");
    assert.equal(typeof decisionArgs.p_rationale,"string");
    // Original enumerator requests a correction to an answer in their own submission.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"request_research_response_correction"}];
      window.__mockUserId="synthetic-enumerator";
      window.__mockResponseSubmissions=[{id:"mock-response-for-correction",consent_id:"mock-consent-active",study_id:"synthetic-study",submitted_at:"2026-12-10T00:50:00Z"}];
      window.__mockEffectiveAnswers=[{id:"mock-answer-households",submission_id:"mock-response-for-correction",question_id:"q_households",question_label:"Households interviewed",question_type:"integer",answer_value:5,revision_number:0}];
      window.__mockCorrectionRequests=[];window.__mockCorrectionReviews=[];window.__mockCorrectionDecisions=[];
      await window.initializeResearchModule({
        user:{id:"synthetic-enumerator"},vdcId:"synthetic-vdc",roleCodes:["research_enumerator"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    assert.equal(await page.locator("#researchResponseCorrectionWorkspace").isVisible(),true);
    await page.locator('#researchResponseCorrectionWorkspace select[name="submission"]').selectOption("mock-response-for-correction");
    await page.waitForFunction(()=>Array.from(document.querySelector('#researchResponseCorrectionWorkspace select[name="answer"]').options).some(x=>x.value==="mock-answer-households"));
    await page.locator('#researchResponseCorrectionWorkspace select[name="answer"]').selectOption("mock-answer-households");
    await page.waitForFunction(()=>!document.querySelector('#researchResponseCorrectionWorkspace [name="proposed"]').disabled);
    await page.locator('#researchResponseCorrectionWorkspace [name="proposed"]').fill("8");
    await page.locator('#researchResponseCorrectionWorkspace textarea[name="reason"]').fill("Synthetic correction request: the enumerator transposed the household count while entering the original response.");
    await page.locator('#researchResponseCorrectionWorkspace button[type="submit"]').click();
    await page.waitForFunction(()=>window.__mockLastCorrectionRequestArgs
      || /Select an answer|does not match|not recorded/i.test(document.getElementById("researchResponseCorrectionMessage").innerText));
    assert.ok(await page.evaluate(()=>window.__mockLastCorrectionRequestArgs),
      "Correction RPC was not called; UI message: "+await page.locator("#researchResponseCorrectionMessage").innerText());
    await page.waitForFunction(()=>document.getElementById("researchResponseCorrectionMessage").innerText.includes("Success: correction request recorded"));
    const correctionArgs=await page.evaluate(()=>window.__mockLastCorrectionRequestArgs);
    assert.equal(correctionArgs.p_vdc_id,"synthetic-vdc");
    assert.equal(correctionArgs.p_submission_id,"mock-response-for-correction");
    assert.equal(correctionArgs.p_answer_id,"mock-answer-households");
    assert.equal(correctionArgs.p_proposed_answer,8);

    // Auditor can inspect the proposed value and record an independent assessment.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"review_research_response_correction"}];
      window.__mockUserId="synthetic-correction-auditor";
      window.__mockCorrectionProposedValue="SENSITIVE_PROPOSED_VALUE_NOT_FOR_CONTROLLER";
      window.__mockCorrectionRequests[0].proposed_answer=window.__mockCorrectionProposedValue;
      await window.initializeResearchModule({
        user:{id:"synthetic-correction-auditor"},vdcId:"synthetic-vdc",roleCodes:["auditor"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    assert.equal(await page.locator("#researchResponseCorrectionWorkspace").isVisible(),true);
    await page.locator('#researchResponseCorrectionWorkspace select[name="recommendation"]').selectOption("recommend_approval");
    await page.locator('#researchResponseCorrectionWorkspace textarea[name="rationale"]').fill("Synthetic independent Auditor review: the correction is supported by the field verification note and approved instrument.");
    await page.locator('#researchResponseCorrectionWorkspace button[type="submit"]').click();
    await page.waitForFunction(()=>document.getElementById("researchResponseCorrectionMessage").innerText.includes("Success: independent Auditor review recorded"));
    const correctionReviewArgs=await page.evaluate(()=>window.__mockLastCorrectionReviewArgs);
    assert.equal(correctionReviewArgs.p_recommendation,"recommend_approval");

    // Secretary General sees only metadata and Auditor rationale, not the proposed answer.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"approve_research_response_correction"}];
      window.__mockUserId="synthetic-secretary-general";
      await window.initializeResearchModule({
        user:{id:"synthetic-secretary-general"},vdcId:"synthetic-vdc",roleCodes:["secretary_general"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    assert.equal(await page.locator("#researchResponseCorrectionWorkspace").isVisible(),true);
    const controllerText=await page.locator("#researchResponseCorrectionWorkspace").innerText();
    assert.equal(controllerText.includes("SENSITIVE_PROPOSED_VALUE_NOT_FOR_CONTROLLER"),false);
    await page.locator('#researchResponseCorrectionWorkspace textarea[name="rationale"]').fill("Synthetic Secretary General decision after independent Auditor recommendation; preserve the original response.");
    await page.getByRole("button",{name:"Approve and append corrected version"}).click();
    await page.waitForFunction(()=>document.getElementById("researchResponseCorrectionMessage").innerText.includes("Success: corrected answer appended"));
    const correctionDecisionArgs=await page.evaluate(()=>window.__mockLastCorrectionDecisionArgs);
    assert.equal(correctionDecisionArgs.p_outcome,"approved");
    assert.equal(correctionDecisionArgs.p_request_id,"mock-correction-request-1");

    // An RPC failure must not display a success receipt or leave the form stuck disabled.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"create_research_projects"},{permission_code:"manage_research_instruments"}];
      window.__mockUserId="synthetic-secretary";
      window.__mockStudies=[{id:"synthetic-approved-study",study_code:"APPROVED-01",title:"Approved synthetic study",status:"approved"}];
      window.__mockInstruments=[];
      window.__mockRpcErrors={research_create_instrument:"Synthetic database failure"};
      await window.initializeResearchModule({user:{id:"synthetic-secretary"},vdcId:"synthetic-vdc",roleCodes:["secretary_general"],supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")});
    });
    await page.locator('[data-research-page="studies"]').click();
    await page.locator('#researchInstrumentForm [name="study_id"]').selectOption("synthetic-approved-study");
    await page.locator('#researchInstrumentForm [name="instrument_code"]').fill("TB-ERROR-01");
    await page.locator('#researchInstrumentForm [name="instrument_version"]').fill("1.0");
    await page.locator('#researchInstrumentForm [name="title"]').fill("Synthetic failure-state questionnaire");
    await page.locator('#researchInstrumentForm [name="purpose"]').fill("Synthetic failure-state test for questionnaire draft creation.");
    await page.locator('#researchInstrumentQuestions [name="label"]').fill("How many households were visited?");
    await page.locator('#researchInstrumentQuestions [name="id"]').fill("households_visited");
    await page.locator("#researchInstrumentForm button[type=submit]").click();
    await page.getByText(/Draft not saved\. Check required fields, approved project and version uniqueness\./).waitFor();
    assert.equal(await page.locator("#researchInstrumentForm button[type=submit]").isDisabled(),false);
    assert.equal(await page.locator("#researchInstrumentMessage").getAttribute("data-state"),"error");

    // Aggregate-only report preparation, independent Auditor review and Chairperson endorsement.
    await page.evaluate(async()=>{
      window.__mockPermissions=[
        {permission_code:"create_research_projects"},
        {permission_code:"manage_research_instruments"},
        {permission_code:"prepare_research_reports"}
      ];
      window.__mockUserId="synthetic-sg";
      window.__mockStudies=[{id:"synthetic-approved-study",study_code:"TB-REPORT-01",title:"Synthetic report study",status:"approved"}];
      window.__mockInstruments=[{id:"synthetic-approved-instrument",study_id:"synthetic-approved-study",instrument_code:"TB-REPORT-01",instrument_version:"1.0",title:"Approved synthetic questionnaire",status:"approved"}];
      window.__mockReportRows=[];
      await window.initializeResearchModule({user:{id:"synthetic-sg"},vdcId:"synthetic-vdc",roleCodes:["secretary_general"],supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")});
    });
    await page.locator('[data-research-page="reports"]').click();
    await page.locator("#researchReportStudy").selectOption("synthetic-approved-study");
    await page.locator("#researchReportInstrument").selectOption("synthetic-approved-instrument");
    await page.locator("#researchAggregateReportForm button[type=submit]").click();
    await page.waitForFunction(()=>["success","error","warning"].includes(document.querySelector("#researchReportsMessage")?.dataset.state));
    const reportGenerationStatus=await page.locator("#researchReportsMessage").textContent();
    assert.match(reportGenerationStatus,/aggregate report draft generated from a fixed, consent-eligible source snapshot/i,
      "Aggregate report generation status: "+reportGenerationStatus+"; mock rows: "+JSON.stringify(await page.evaluate(()=>window.__mockReportRows||[])));
    assert.equal(await page.locator("#researchAggregateReportReviewForm").isHidden(),true,"preparer must not review own report");

    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"review_research_reports"}];
      window.__mockUserId="synthetic-auditor";
      await window.initializeResearchModule({user:{id:"synthetic-auditor"},vdcId:"synthetic-vdc",roleCodes:["auditor"],supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")});
    });
    await page.locator('[data-research-page="reports"]').click();
    await page.getByRole("button",{name:"Open aggregate report"}).click();
    await page.locator("#researchAggregateReportReviewForm").waitFor({state:"visible"});
    await page.locator("#researchReportReviewRationale").fill("Synthetic independent Auditor review confirms the aggregate calculation and disclosure safeguards.");
    await page.locator("#researchAggregateReportReviewForm button[type=submit]").click();
    await page.getByText(/independent Auditor review recorded/).waitFor();

    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"endorse_research_reports"}];
      window.__mockUserId="synthetic-chair";
      await window.initializeResearchModule({user:{id:"synthetic-chair"},vdcId:"synthetic-vdc",roleCodes:["chairperson"],supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")});
    });
    await page.locator('[data-research-page="reports"]').click();
    await page.getByRole("button",{name:"Open aggregate report"}).click();
    await page.locator("#researchAggregateReportEndorsementForm").waitFor({state:"visible"});
    await page.locator("#researchReportEndorsementRationale").fill("Synthetic Chairperson endorsement follows the independent Auditor review and does not publish externally.");
    await page.locator("#researchAggregateReportEndorsementForm button[type=submit]").click();
    await page.getByText(/Chairperson endorsement recorded\. This is not an external publication/).waitFor();
    assert.equal(await page.locator("#researchAggregateReportEndorsementForm").isHidden(),true);

    // Report RPC failure must show an error receipt and permit retry; account changes clear old report data.
    await page.evaluate(async()=>{
      window.__mockPermissions=[
        {permission_code:"create_research_projects"},
        {permission_code:"manage_research_instruments"},
        {permission_code:"prepare_research_reports"}
      ];
      window.__mockUserId="synthetic-sg";
      window.__mockRpcErrors={research_generate_aggregate_report:"Synthetic reporting failure"};
      await window.initializeResearchModule({user:{id:"synthetic-sg"},vdcId:"synthetic-vdc",roleCodes:["secretary_general"],supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")});
    });
    await page.locator('[data-research-page="reports"]').click();
    await page.locator("#researchReportStudy").selectOption("synthetic-approved-study");
    await page.locator("#researchReportInstrument").selectOption("synthetic-approved-instrument");
    await page.locator("#researchAggregateReportForm button[type=submit]").click();
    await page.waitForFunction(()=>document.querySelector("#researchReportsMessage")?.dataset.state==="error");
    assert.match(await page.locator("#researchReportsMessage").textContent(),/Report draft was not generated/);
    assert.equal(await page.locator("#researchAggregateReportForm button[type=submit]").isDisabled(),false);

    await page.evaluate(async()=>{
      window.__mockPermissions=[];
      window.__mockUserId="synthetic-unassigned";
      window.__mockReportRows=[];
      window.__mockReportDetails=null;
      window.__mockRpcErrors={};
      await window.initializeResearchModule({user:{id:"synthetic-unassigned"},vdcId:"synthetic-vdc",roleCodes:["ordinary_member"],supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")});
    });
    assert.equal(await page.locator("#researchAggregateReportsWorkspace").isHidden(),true);
    assert.equal(await page.locator("#researchAggregateReportDetail").isHidden(),true);
    assert.equal(await page.locator("#researchReportsLockedNote").isHidden(),false);
    assert.deepEqual(pageErrors,[]);
  }finally{
    if(browser)await browser.close();
    await new Promise(resolveClose=>server.close(resolveClose));
  }
});

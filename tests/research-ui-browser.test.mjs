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
      if (name === "get_my_vdc_permissions") return {data:window.__mockPermissions || [],error:null};
      if (name === "research_list_studies") return {data:window.__mockStudies || [],error:null};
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
        if(item){item.status=params?.p_authorize?"authorized":"rejected";item.decided_by=window.__mockUserId;item.rejection_reason=params?.p_authorize?null:params?.p_note;item.offline_upload_deadline_at=params?.p_authorize?params?.p_offline_upload_deadline_at??null:null;(window.__mockFieldworkEvents ||= []).push({authorization_id:item.id,actor_user_id:window.__mockUserId,event_type:item.status,event_data:{reason:item.rejection_reason,offline_upload_deadline_at:item.offline_upload_deadline_at},occurred_at:"2026-12-09T00:11:00Z"});}
        return {data:item?.id||null,error:null};
      }
      if (name === "research_record_participant_consent") {
        const item={id:"mock-consent-"+((window.__mockConsents||[]).length+1),study_id:params?.p_study_id,fieldwork_authorization_id:params?.p_authorization_id,recorded_by:window.__mockUserId,participant_ref:params?.p_participant_ref,consent_version:params?.p_consent_version,consent_decision:params?.p_decision,consent_method:params?.p_method,consented_at:"2026-12-09T00:15:00Z",withdrawn_at:null};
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
        then(resolve,reject){const rows=table==="research_governance_events"?(window.__mockGovernanceEvents||[]):table==="research_fieldwork_authorizations"?(window.__mockFieldworkAuthorizations||[]):table==="research_fieldwork_authorization_events"?(window.__mockFieldworkEvents||[]):table==="research_enumerator_assignments"?(window.__mockEnumeratorAssignments||[]):table==="research_enumerator_assignment_events"?(window.__mockEnumeratorEvents||[]):table==="research_participant_consents"?(window.__mockConsents||[]):table==="research_participant_consent_events"?(window.__mockConsentEvents||[]):table==="research_instruments"?(window.__mockInstruments||[]):table==="research_studies"?(window.__mockStudies||[]):table==="members"?(window.__mockMembers||[]):(window.__mockGovernanceDecisions||[]);const error=window.__mockReadErrors?.[table]?{message:"synthetic read failure"}:null;return Promise.resolve({data:error?null:rows,error}).then(resolve,reject);},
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
    await page.route("https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0*",route=>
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
    await page.locator('#researchInstrumentQuestions [name="label"]').fill("What is the person occupation?");
    await page.locator('#researchInstrumentQuestions [name="id"]').fill("occupation");
    await page.locator('#researchInstrumentQuestions [name="type"]').selectOption("single_choice");
    await page.locator('#researchInstrumentQuestions [name="options"]').fill("Mason\nFarmer\nTrader");
    assert.equal(await page.locator('#researchInstrumentQuestions [name="storage_class"]').inputValue(),"protected_encrypted");
    assert.equal(await page.locator('#researchInstrumentQuestions [name="allow_decline"]').isChecked(),true);
    await page.locator("#researchInstrumentAddQuestion").click();
    const sensitiveQuestion=page.locator("#researchInstrumentQuestions fieldset").nth(1);
    await sensitiveQuestion.locator('[name="label"]').fill("Which construction trade do you practise?");
    await sensitiveQuestion.locator('[name="id"]').fill("construction_trade");
    await sensitiveQuestion.locator('[name="type"]').selectOption("single_choice");
    await sensitiveQuestion.locator('[name="options"]').fill("Block laying\nPlastering\nRoofing");
    await sensitiveQuestion.locator('[name="branch_question"]').selectOption("occupation");
    await sensitiveQuestion.locator('[name="branch_value"]').selectOption("Mason");
    await sensitiveQuestion.locator('[name="sensitivity_category"]').selectOption("health");
    await sensitiveQuestion.locator('[name="sensitivity_justification"]').fill("Synthetic health information needs additional protection.");
    await sensitiveQuestion.locator('[name="sensitivity_category"]').selectOption("health");
    await sensitiveQuestion.locator('[name="sensitivity_justification"]').fill("Health information is sensitive and requires stronger protection.");
    assert.equal(await sensitiveQuestion.locator('[name="required"]').isChecked(),false);
    assert.equal(await sensitiveQuestion.locator('[name="allow_decline"]').isChecked(),true);
    assert.equal(await sensitiveQuestion.locator('[name="storage_class"]').inputValue(),"protected_encrypted");
    await page.locator("#researchInstrumentForm button[type=submit]").click();
    await page.getByText(/Questionnaire draft saved/).waitFor();
    const privacySchema=await page.evaluate(()=>window.__mockInstruments[0].question_schema);
    assert.equal(privacySchema[0].storage_class,"protected_encrypted");
    assert.equal(privacySchema[0].sensitivity_category,"none");
    assert.deepEqual(privacySchema[1].display_if,{question_id:"occupation",operator:"equals",value:"Mason"});
    assert.equal(privacySchema[0].allow_decline,true);
    assert.equal(privacySchema[1].sensitivity_category,"health");
    assert.equal(privacySchema[1].required,false);
    assert.equal(privacySchema[1].allow_decline,true);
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
    page.on("dialog",async dialog=>{if(dialog.type()==="prompt")await dialog.accept(dialog.message().includes("offline-upload deadline")?"2026-12-20T18:00:00Z":"Synthetic test rejection reason.");else await dialog.accept();});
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
    assert.equal(await page.evaluate(()=>window.__mockFieldworkAuthorizations[0].offline_upload_deadline_at),"2026-12-20T18:00:00.000Z");
    assert.match(await page.locator("#researchFieldworkAuthorizationList").innerText(),/Explicit offline upload deadline \(UTC\): 2026-12-20T18:00:00.000Z/);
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
        fieldwork_start:window.__mockToday,fieldwork_end:window.__mockTomorrow,status:"authorized",safeguards:{consent_protocol_ref:"CONSENT-UI-PROTOCOL-01"}
      });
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
      window.__mockConsents=[{id:"mock-consent-expired",study_id:"old-study",fieldwork_authorization_id:"old-auth",recorded_by:"synthetic-enumerator",participant_ref:"PSEUDO-EXPIRED",consent_version:"v1",consent_decision:"agreed",consent_method:"written",consented_at:"2026-12-01T00:00:00Z",withdrawn_at:null}];
      window.__mockEnumeratorAssignments.push({id:"mock-assignment-expired",study_id:"old-study",fieldwork_authorization_id:"old-auth",enumerator_user_id:"synthetic-enumerator",assignment_start:"2020-01-01",assignment_end:"2020-01-02",status:"active"});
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
    assert.doesNotMatch(await page.locator("#researchParticipantConsentList").innerText(),/PSEUDO-EXPIRED/);
    assert.equal(await page.locator('#researchParticipantWithdrawalForm [name="consent_id"] option').count(),2);
    await page.locator('#researchParticipantWithdrawalForm [name="consent_id"]').selectOption("mock-consent-2");
    await page.locator("#researchParticipantWithdrawalForm button[type=submit]").click();
    await page.waitForFunction(()=>document.getElementById("researchParticipantConsentMessage").innerText.includes("Success: participant withdrawal recorded"));
    assert.match(await page.locator("#researchParticipantConsentList").innerText(),/future_collection_only/);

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
    assert.equal(await page.locator('[data-research-page="offline"]').isVisible(),true);
    assert.equal(await page.locator('[data-research-page="devices"]').isHidden(),true);
    assert.equal(await page.locator('[data-research-page="reports"]').isHidden(),true);
    assert.equal(await page.locator('[data-research-page="quality"]').isHidden(),true);
    assert.equal(await page.locator('[data-research-page="ai_workspace"]').isHidden(),true);
    assert.equal(await page.locator("#researchStudyWorkspace").isHidden(),true);

    // Auditor can inspect the consent register but cannot record or withdraw consent.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"audit_research_history"}];
      window.__mockUserId="synthetic-auditor";
      window.__mockEnumeratorAssignments=[];
      window.__mockConsents=[{
        id:"mock-consent-auditor",study_id:"audit-study",fieldwork_authorization_id:"audit-auth",
        recorded_by:"another-enumerator",participant_ref:"PSEUDO-AUDIT-001",
        consent_version:"v1",consent_decision:"agreed",consent_method:"written",
        consented_at:"2026-12-10T00:00:00Z",withdrawn_at:null
      }];
      await window.initializeResearchModule({
        user:{id:"synthetic-auditor"},vdcId:"synthetic-vdc",roleCodes:["auditor"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator('[data-research-page="quality"]').isVisible(),true);
    assert.equal(await page.locator('[data-research-page="ai_workspace"]').isHidden(),true);
    await page.locator('[data-research-page="fieldwork"]').click();
    assert.equal(await page.locator("#researchParticipantConsentForm").isHidden(),true);
    assert.equal(await page.locator("#researchParticipantWithdrawalForm").isHidden(),true);
    assert.match(await page.locator("#researchParticipantConsentList").innerText(),/PSEUDO-AUDIT-001/);

    // Reports-only role: no project, fieldwork, device or collection controls.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"view_research_reports"}];
      await window.initializeResearchModule({
        user:{id:"synthetic-report-reader"},vdcId:"synthetic-vdc",roleCodes:["read_only"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.evaluate(()=>{
      window.__mockStudies=[
        {id:"study-good",title:"Forest resources",purpose:"Measure forest resources.",methodology:"Household and plot survey.",start_date:"2026-01-01",end_date:"2027-12-31",status:"approved"},
        {id:"study-warning",title:"",purpose:"",methodology:"",start_date:"2027-12-31",end_date:"2026-01-01",status:"draft"}
      ];
      window.__mockInstruments=[
        {id:"instrument-good",study_id:"study-good",instrument_code:"FOREST-01",instrument_version:"1.0",title:"Forest questionnaire",purpose:"Collect forest metadata.",question_schema:[{id:"q_name",label:"Tree name",type:"text",required:true},{id:"q_type",label:"Tree type",type:"single_choice",required:true,options:["A","B"]}],status:"approved",created_by:"creator",approved_by:"reviewer"},
        {id:"instrument-warning",study_id:"study-warning",instrument_code:"FOREST-02",instrument_version:"1.0",title:"",purpose:"",question_schema:[{label:"Missing id and type"}],status:"draft",created_by:"creator",approved_by:null}
      ];
      window.__mockFieldworkAuthorizations=[
        {id:"auth-good",study_id:"study-good",status:"authorized",fieldwork_start:"2026-01-01",fieldwork_end:"2027-12-31",safeguards:{consent_protocol_ref:"PROTO-001"}},
        {id:"auth-warning",study_id:"study-warning",status:"authorized",fieldwork_start:"2026-01-01",fieldwork_end:"2027-12-31",safeguards:{}}
      ];
      window.__mockEnumeratorAssignments=[
        {id:"assignment-good",study_id:"study-good",fieldwork_authorization_id:"auth-good",status:"active",assignment_start:"2026-01-01",assignment_end:"2027-12-31",training_evidence_ref:"TRAIN-001",safeguarding_check_ref:"SAFE-001"},
        {id:"assignment-warning",study_id:"study-warning",fieldwork_authorization_id:"auth-warning",status:"active",assignment_start:"2026-01-01",assignment_end:"2027-12-31",training_evidence_ref:"",safeguarding_check_ref:""}
      ];
    });
    assert.equal(await page.locator('[data-research-page="reports"]').isVisible(),true);
    assert.equal(await page.locator('[data-research-page="quality"]').isVisible(),true);
    await page.locator('[data-research-page="quality"]').click();
    await page.locator("#researchQualityRefresh").click();
    await page.waitForFunction(()=>document.getElementById("researchQualityMessage").innerText.includes("Metadata-only check completed"));
    assert.match(await page.locator("#researchQualitySummary").innerText(),/Studies[\s\S]*2/);
    assert.match(await page.locator("#researchQualitySummary").innerText(),/Questionnaires[\s\S]*2/);
    assert.match(await page.locator("#researchQualityWarnings").innerText(),/Study study-wa/);
    assert.match(await page.locator("#researchQualityWarnings").innerText(),/Questionnaire instrume/);
    await page.evaluate(()=>{window.__mockReadErrors={research_studies:true};});
    await page.locator("#researchQualityRefresh").click();
    await page.waitForFunction(()=>document.getElementById("researchQualityMessage").innerText.includes("Quality checks could not read all required VDC metadata"));
    assert.equal(await page.locator("#researchQualitySummary").innerText(),"");
    assert.equal(await page.locator("#researchQualityWarnings").innerText(),"");
    await page.evaluate(()=>{window.__mockReadErrors={};});
    for(const pageName of ["studies","governance","fieldwork","offline","devices","privacy","ai_workspace"]){
      assert.equal(await page.locator('[data-research-page="'+pageName+'"]').isHidden(),true,
        "Reports-only role must not see "+pageName+" page");
    }
    assert.equal(await page.locator("#researchStudyForm").isHidden(),true);
    assert.equal(await page.locator("#researchFieldworkAuthorizationForm").isHidden(),true);

    // Device-management-only role cannot create studies or access fieldwork/collection.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"manage_research_devices"}];
      await window.initializeResearchModule({
        user:{id:"synthetic-device-manager"},vdcId:"synthetic-vdc",roleCodes:["read_only"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator('[data-research-page="devices"]').isVisible(),true);
    for(const pageName of ["studies","governance","fieldwork","offline","reports","privacy","quality","ai_workspace"]){
      assert.equal(await page.locator('[data-research-page="'+pageName+'"]').isHidden(),true,
        "Device-only role must not see "+pageName+" page");
    }
    assert.equal(await page.locator("#researchStudyForm").isHidden(),true);
    assert.equal(await page.locator("#researchFieldworkAuthorizationForm").isHidden(),true);

    // Research coordinator role receives its explicitly scoped device workspace,
    // not project approval, governance, fieldwork or respondent collection.
    await page.evaluate(async()=>{
      window.__mockPermissions=[];
      window.__mockUserId="synthetic-research-coordinator";
      await window.initializeResearchModule({
        user:{id:"synthetic-research-coordinator"},vdcId:"synthetic-vdc",roleCodes:["research_coordinator"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator("#researchTab").isVisible(),true);
    assert.equal(await page.locator('[data-research-page="devices"]').isVisible(),true);
    for(const pageName of ["studies","governance","fieldwork","offline","reports","privacy","quality","ai_workspace"]){
      assert.equal(await page.locator('[data-research-page="'+pageName+'"]').isHidden(),true,
        "Research coordinator role without additional permissions must not see "+pageName+" page");
    }
    assert.equal(await page.locator("#researchStudyForm").isHidden(),true);
    assert.equal(await page.locator("#researchFieldworkAuthorizationForm").isHidden(),true);

    // A read-only account with no Research permission receives no Research navigation.
    await page.evaluate(async()=>{
      window.__mockPermissions=[];
      await window.initializeResearchModule({
        user:{id:"synthetic-unprivileged-reader"},vdcId:"synthetic-vdc",roleCodes:["read_only"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator("#researchTab").isHidden(),true);

    // Assignment-only manager receives the assignment workspace, not data collection.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"manage_research_enumerator_assignments"}];
      await window.initializeResearchModule({
        user:{id:"synthetic-assignment-manager"},vdcId:"synthetic-vdc",roleCodes:["read_only"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator("#researchTab").isVisible(),true);
    assert.equal(await page.locator('[data-research-page="fieldwork"]').isVisible(),true);
    // Open the Fieldwork panel before asserting visibility of controls inside it.
    await page.locator('[data-research-page="fieldwork"]').click();
    await page.locator("#researchEnumeratorAssignmentForm").waitFor({state:"visible",timeout:5000});
    assert.equal(await page.locator("#researchEnumeratorAssignmentForm").isVisible(),true);
    for(const pageName of ["studies","governance","offline","devices","reports","privacy","quality","ai_workspace"]){
      assert.equal(await page.locator('[data-research-page="'+pageName+'"]').isHidden(),true,
        "Assignment-only manager must not see "+pageName+" page");
    }
    assert.equal(await page.locator("#researchFieldworkAuthorizationForm").isHidden(),true);

    // Research project creators can build a prompt locally; no AI API is called.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"create_research_projects"}];
      window.__mockUserId="synthetic-research-planner";
      await window.initializeResearchModule({
        user:{id:"synthetic-research-planner"},vdcId:"synthetic-vdc",roleCodes:["research_coordinator"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator('[data-research-page="ai_workspace"]').isVisible(),true);
    await page.locator('[data-research-page="ai_workspace"]').click();
    await page.locator("#researchAiTask").selectOption("proposal");
    await page.locator("#researchAiTitle").fill("Torro Bah Water Access Study");
    await page.locator("#researchAiProblem").fill("Some communities report seasonal difficulty accessing safe water.");
    await page.locator("#researchAiPurpose").fill("Assess water access and identify practical improvements.");
    await page.locator("#researchAiBudget").fill("50000");
    await page.locator("#researchAiGenerate").click();
    assert.equal(await page.locator("#researchAiPrompt").inputValue(),"");
    assert.match(await page.locator("#researchAiMessage").innerText(),/confirm that these planning notes contain no participant personal or sensitive information/i);
    await page.locator("#researchAiPrivacyConfirm").check();
    await page.locator("#researchAiGenerate").click();
    const generatedPrompt=await page.locator("#researchAiPrompt").inputValue();
    assert.match(generatedPrompt,/Torro Bah Water Access Study/);
    assert.match(generatedPrompt,/seasonal difficulty accessing safe water/);
    assert.match(generatedPrompt,/Budget ceiling or cost notes \(GMD\): 50000/);
    assert.match(generatedPrompt,/Do not invent statistics/);
    assert.match(await page.locator("#researchAiMessage").innerText(),/Nothing has been sent to an AI service/);
    await page.evaluate(()=>{
      Object.defineProperty(navigator,"clipboard",{configurable:true,value:{writeText:async text=>{window.__copiedResearchPrompt=text;}}});
    });
    await page.locator("#researchAiCopy").click();
    await page.waitForFunction(()=>Boolean(window.__copiedResearchPrompt));
    assert.equal(await page.evaluate(()=>window.__copiedResearchPrompt),generatedPrompt);
    assert.match(await page.locator("#researchAiMessage").innerText(),/Prompt copied/);
    await page.evaluate(()=>{window.__copiedResearchPrompt=null;});
    await page.locator("#researchAiPrivacyConfirm").uncheck();
    await page.locator("#researchAiCopy").click();
    assert.equal(await page.evaluate(()=>window.__copiedResearchPrompt),null);
    assert.equal(await page.locator("#researchAiPrompt").inputValue(),"");
    assert.match(await page.locator("#researchAiMessage").innerText(),/confirm that these planning notes contain no participant personal or sensitive information/i);
    await page.locator("#researchAiPrivacyConfirm").check();
    await page.locator("#researchAiTask").selectOption("questionnaire");
    assert.equal(await page.locator("#researchAiPrivacyConfirm").isChecked(),false);
    assert.equal(await page.locator("#researchAiPrompt").inputValue(),"");
    assert.match(await page.locator("#researchAiMessage").innerText(),/planning notes changed/i);
    await page.locator("#researchAiPrivacyConfirm").check();
    await page.locator("#researchAiGenerate").click();
    assert.match(await page.locator("#researchAiPrompt").inputValue(),/stable machine-friendly identifier/);

    // Consent-register read failure must fail closed and disable both entry and withdrawal.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"collect_research"}];
      window.__mockUserId="synthetic-enumerator";
      window.__mockConsents=[];
      window.__mockReadErrors={research_participant_consents:true};
      await window.initializeResearchModule({
        user:{id:"synthetic-enumerator"},vdcId:"synthetic-vdc",roleCodes:["research_enumerator"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="fieldwork"]').click();
    await page.waitForFunction(()=>document.getElementById("researchParticipantConsentMessage").innerText.includes("consent register could not be loaded"));
    assert.equal(await page.locator("#researchParticipantConsentForm").isHidden(),true);
    assert.equal(await page.locator("#researchParticipantWithdrawalForm").isHidden(),true);
    assert.equal(await page.locator("#researchParticipantConsentList").innerText(),"");

    assert.deepEqual(pageErrors,[]);
  }finally{
    if(browser)await browser.close();
    await new Promise(resolveClose=>server.close(resolveClose));
  }
});

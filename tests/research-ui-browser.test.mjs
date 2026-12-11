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
  ".mjs":"text/javascript; charset=utf-8",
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
    functions: {
      invoke: async (name, options = {}) => {
        const body = options.body || {};
        (window.__mockGatewayCalls ||= []).push({name, body});
        if (name === "research-device-gateway/enrolment/start") {
          const deviceId = "mock-enrolled-device-01";
          const challengeId = "mock-enrolment-challenge-01";
          return {data:{
            device_id:deviceId,challenge_id:challengeId,
            signed_envelope:{
              protocol:"torro-bah-research-device-proof-v1",purpose:"device_enrolment",
              challenge_id:challengeId,nonce:"synthetic-device-proof-nonce",
              user_id:window.__mockUserId,vdc_id:body.vdc_id,study_id:body.study_id,
              assignment_id:body.assignment_id,device_registration_id:deviceId,
              signing_fingerprint:"a".repeat(64),agreement_fingerprint:"b".repeat(64),
              issued_at:new Date().toISOString(),expires_at:new Date(Date.now()+60000).toISOString()
            }
          },error:null};
        }
        if (name === "research-device-gateway/enrolment/verify") {
          (window.__mockDeviceRegistrations ||= []).push({
            id:"mock-enrolled-device-01",user_id:window.__mockUserId,
            study_id:"synthetic-device-study",assignment_id:"mock-assignment-device",
            device_label:"Android field device",platform:"pwa",status:"pending_approval",
            created_at:new Date().toISOString(),proof_verified_at:new Date().toISOString()
          });
          return {data:{device_id:"mock-enrolled-device-01",status:"pending_approval"},error:null};
        }
        if (name === "research-device-gateway/sync/challenge") {
          const cryptoModule=await import("http://127.0.0.1:4173/research-device-crypto.mjs");
          const bytes=new TextEncoder().encode(cryptoModule.canonicalizeResearchEnvelope(body.answers));
          const digestBytes=new Uint8Array(await crypto.subtle.digest("SHA-256",bytes));
          const digest=[...digestBytes].map(x=>x.toString(16).padStart(2,"0")).join("");
          const challengeId="e3000000-0000-4000-8000-000000000003";
          const envelope={
            protocol:"torro-bah-research-device-sync-v1",purpose:"response_batch_sync",
            key_version:1,challenge_id:challengeId,nonce:"c3ludGhldGljLW5vbmNl",
            user_id:window.__mockUserId,vdc_id:body.vdc_id,
            study_id:"synthetic-device-study",assignment_id:"mock-assignment-device",
            device_registration_id:body.device_id,interview_id:body.interview_id,
            expected_revision:body.expected_revision,batch_id:body.batch_id,
            payload_sha256:digest,issued_at:new Date().toISOString(),
            expires_at:new Date(Date.now()+60000).toISOString()
          };
          window.__mockCurrentSync={envelope,digest,body};
          return {data:{status:"challenge_issued",challenge_id:challengeId,signed_envelope:envelope},error:null};
        }
        if (name === "research-device-gateway/sync/accept") {
          const current=window.__mockCurrentSync;
          const receipt={
            receipt_version:1,status:"accepted",challenge_id:current.envelope.challenge_id,
            batch_id:current.body.batch_id,interview_id:current.body.interview_id,
            device_id:current.body.device_id,saved_count:current.body.answers.length,
            previous_revision:current.body.expected_revision,
            new_revision:current.body.expected_revision+1,payload_sha256:current.digest,
            accepted_at:new Date().toISOString()
          };
          (window.__mockSyncBatches ||= []).push({
            batch_id:receipt.batch_id,interview_id:receipt.interview_id,
            saved_count:receipt.saved_count,new_revision:receipt.new_revision,
            payload_sha256:String.fromCharCode(92)+"x"+current.digest,
            receipt_data:receipt,accepted_at:receipt.accepted_at
          });
          return {data:receipt,error:null};
        }
        if (name === "research-device-gateway/sync/receipt/verify") {
          const batch=(window.__mockSyncBatches||[]).find(item=>
            item.batch_id===body.batch_id && item.receipt_data?.device_id===body.device_id
          );
          if (!batch) return {data:null,error:{message:"SYNC_RECEIPT_NOT_FOUND"}};
          return {data:{status:"verified",receipt:batch.receipt_data},error:null};
        }
        return {data:null,error:{message:"UNEXPECTED_EDGE_ROUTE"}};
      }
    },
    rpc: async (name, params) => {
      if (name === "get_my_vdc_permissions") return {data:window.__mockPermissions || [],error:null};
      if (name === "research_list_studies") return {data:window.__mockStudies || [],error:null};
      if (name === "research_decide_device_registration") {
        const item=(window.__mockDeviceRegistrations||[]).find(x=>x.id===params?.p_device_id);
        if(item){
          item.status=params?.p_decision==="approve"?"active":params?.p_decision==="reject"?"rejected":"revoked";
          item.approved_by=params?.p_decision==="approve"?window.__mockUserId:null;
          item.approved_at=params?.p_decision==="approve"?new Date().toISOString():null;
        }
        return {data:item?.id||null,error:null};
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
        const item={id:"mock-consent-"+((window.__mockConsents||[]).length+1),study_id:params?.p_study_id,fieldwork_authorization_id:params?.p_authorization_id,participant_ref:params?.p_participant_ref,consent_version:params?.p_consent_version,consent_decision:params?.p_decision,consent_method:params?.p_method,consented_at:"2026-12-09T00:15:00Z",withdrawn_at:null};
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
      const filters={};
      const query = {
        select(){return this;},
        eq(key,value){filters[key]=value;return this;},
        in(){return this;},
        order(){return this;},
        maybeSingle: async()=>{
          if(table!=="research_device_sync_batches") return {data:null,error:null};
          const row=(window.__mockSyncBatches||[]).find(item=>
            Object.entries(filters).every(([key,value])=>item[key]===value));
          return {data:row||null,error:null};
        },
        then(resolve,reject){const rows=table==="research_governance_events"?(window.__mockGovernanceEvents||[]):table==="research_fieldwork_authorizations"?(window.__mockFieldworkAuthorizations||[]):table==="research_fieldwork_authorization_events"?(window.__mockFieldworkEvents||[]):table==="research_enumerator_assignments"?(window.__mockEnumeratorAssignments||[]):table==="research_enumerator_assignment_events"?(window.__mockEnumeratorEvents||[]):table==="research_participant_consents"?(window.__mockConsents||[]):table==="research_participant_consent_events"?(window.__mockConsentEvents||[]):table==="research_instruments"?(window.__mockInstruments||[]):table==="research_studies"?(window.__mockStudies||[]):table==="research_device_registrations"?(window.__mockDeviceRegistrations||[]):table==="research_device_sync_batches"?(window.__mockSyncBatches||[]):table==="members"?(window.__mockMembers||[]):(window.__mockGovernanceDecisions||[]);return Promise.resolve({data:rows,error:null}).then(resolve,reject);},
        limit: async () => table==="research_device_sync_batches"
          ? ({data:window.__mockSyncBatches||[],error:null})
          : ({data:[],error:{message:"Research table not installed in isolated UI smoke test"}})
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
    await page.route("https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0",route=>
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
    assert.equal(await page.locator('[data-research-page="devices"]').isHidden(),true);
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
    assert.equal(await page.locator('[data-research-panel="fieldwork"] form, [data-research-panel="fieldwork"] input, [data-research-panel="fieldwork"] textarea, [data-research-panel="fieldwork"] select, [data-research-panel="offline"] form, [data-research-panel="offline"] input, [data-research-panel="offline"] textarea').count(),0);
    assert.equal(await page.locator('[data-research-panel="offline"] select').count(),1);
    assert.equal(await page.locator('#researchOfflineDevice').isVisible(),false);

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
    await page.locator('#researchParticipantWithdrawalForm [name="consent_id"]').selectOption("mock-consent-1");
    await page.locator("#researchParticipantWithdrawalForm button[type=submit]").click();
    await page.waitForFunction(()=>document.getElementById("researchParticipantConsentMessage").innerText.includes("Success: participant withdrawal recorded"));
    assert.match(await page.locator("#researchParticipantConsentList").innerText(),/future_collection_only/);

    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"collect_research"}];
      window.__mockUserId="synthetic-enumerator";
      const today=new Date().toISOString().slice(0,10);
      const tomorrow=new Date(Date.now()+86400000).toISOString().slice(0,10);
      window.__mockStudies=[{id:"synthetic-device-study",study_code:"TB-DEVICE-01",title:"Synthetic device study",status:"approved"}];
      window.__mockFieldworkAuthorizations=[{id:"mock-device-auth",study_id:"synthetic-device-study",status:"authorized",fieldwork_start:today,fieldwork_end:tomorrow}];
      window.__mockEnumeratorAssignments=[{id:"mock-assignment-device",study_id:"synthetic-device-study",fieldwork_authorization_id:"mock-device-auth",assignment_start:today,assignment_end:tomorrow,status:"active"}];
      window.__mockDeviceRegistrations=[];
      window.__mockGatewayCalls=[];
      await window.initializeResearchModule({
        user:{id:"synthetic-enumerator"},
        vdcId:"synthetic-vdc",
        roleCodes:["research_enumerator"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator('[data-research-page="fieldwork"]').isVisible(),true);
    assert.equal(await page.locator('[data-research-page="offline"]').isVisible(),true);
    assert.equal(await page.locator('[data-research-page="devices"]').isVisible(),true);
    assert.equal(await page.locator('[data-research-page="reports"]').isHidden(),true);
    assert.equal(await page.locator("#researchStudyWorkspace").isHidden(),true);
    await page.locator('[data-research-page="offline"]').click();
    await page.waitForFunction(()=>document.getElementById("researchOfflineMessage").innerText.includes("No independently approved active device"));
    assert.match(await page.locator("#researchOfflineQueueSummary").innerText(),/Select an approved active device/);
    assert.match(await page.locator("#researchOfflineReceiptList").innerText(),/No server receipts/);
    await page.locator('[data-research-page="devices"]').click();
    await page.locator("#researchDeviceEnrollmentWorkspace").waitFor();
    await page.locator("#researchDeviceAssignment").selectOption("mock-assignment-device");
    await page.locator("#researchDeviceLabel").fill("Android field device");
    await page.locator("#researchDeviceEnrollButton").click();
    await page.waitForFunction(()=>{
      const message=document.getElementById("researchDeviceMessage").innerText;
      return message.includes("Device proof verified") || message.includes("Device registration was not completed");
    });
    const enrollmentMessage=await page.locator("#researchDeviceMessage").innerText();
    assert.match(enrollmentMessage,/Device proof verified/,enrollmentMessage);
    assert.equal(await page.evaluate(()=>window.__mockGatewayCalls.length),2);
    assert.match(await page.locator("#researchDeviceList").innerText(),/pending approval/i);
    const gatewayCalls=await page.evaluate(()=>window.__mockGatewayCalls.map(call=>call.name));
    assert.deepEqual(gatewayCalls,[
      "research-device-gateway/enrolment/start",
      "research-device-gateway/enrolment/verify"
    ]);

    // An independently approved device exposes only encrypted queue metadata
    // and server receipt history; it does not expose response contents.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"collect_research"}];
      window.__mockUserId="synthetic-enumerator";
      window.__mockDeviceRegistrations=[{
        id:"mock-active-device-03",user_id:"synthetic-enumerator",vdc_id:"synthetic-vdc",
        study_id:"synthetic-device-study",assignment_id:"mock-assignment-device",
        device_label:"Approved Android",platform:"pwa",key_version:1,status:"active",
        approved_at:new Date().toISOString(),created_at:new Date().toISOString(),
        proof_verified_at:new Date().toISOString()
      }];
      window.__mockSyncBatches=[];
      const queueModule=await import("/research-offline-queue.mjs");
      const offlineIdentity={
        user_id:"synthetic-enumerator",vdc_id:"synthetic-vdc",
        study_id:"synthetic-device-study",assignment_id:"mock-assignment-device",
        device_id:"mock-active-device-03",key_version:1
      };
      await queueModule.initializeResearchOfflineDevice({identity:offlineIdentity});
      await queueModule.enqueueResearchOfflineItem({
        identity:offlineIdentity,
        queue_item_id:"e3000000-0000-4000-8000-000000000001",
        schema_version:1,
        plaintext:JSON.stringify({
          schema_version:1,
          interview_id:"e3000000-0000-4000-8000-000000000002",
          expected_revision:1,
          answers:[{question_id:"synthetic_question_1",answer_status:"answered",answer_value:true}]
        })
      });
      await window.initializeResearchModule({
        user:{id:"synthetic-enumerator"},vdcId:"synthetic-vdc",
        roleCodes:["research_enumerator"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    await page.locator('[data-research-page="offline"]').click();
    await page.waitForFunction(()=>{
      const node=document.getElementById("researchOfflineMessage");
      return node.innerText.includes("Queue metadata and server receipt history loaded") || node.dataset.state==="error";
    });
    const offlineStatus=await page.locator("#researchOfflineMessage").innerText();
    assert.match(offlineStatus,/Queue metadata and server receipt history loaded/,offlineStatus);
    assert.match(await page.locator("#researchOfflineDevice").inputValue(),/mock-active-device-03/);
    assert.match(await page.locator("#researchOfflineQueueSummary").innerText(),/1 encrypted item/);
    await page.getByRole("button",{name:"Synchronise this batch"}).click();
    await page.waitForFunction(()=>{
      const node=document.getElementById("researchOfflineMessage");
      return node.innerText.includes("Server receipt confirmed") || node.dataset.state==="error";
    });
    const syncStatus=await page.locator("#researchOfflineMessage").innerText();
    assert.match(syncStatus,/Server receipt confirmed/,syncStatus);
    assert.match(await page.locator("#researchOfflineQueueSummary").innerText(),/No encrypted response batches/);
    const savedMockBatches=await page.evaluate(()=>window.__mockSyncBatches||[]);
    assert.equal(savedMockBatches.length,1,JSON.stringify(savedMockBatches));
    const receiptDiagnostics=await page.evaluate(()=>({
      selectedDevice:document.getElementById("researchOfflineDevice").value,
      receiptHtml:document.getElementById("researchOfflineReceiptList").innerHTML,
      mockReceiptCount:(window.__mockSyncBatches||[]).length,
      renderCount:window.__researchOfflineRenderCount||0,
      renderDebug:window.__researchOfflineDebug||null,
      initDebug:window.__researchOfflineInitDebug||null,
      offlineMessage:document.getElementById("researchOfflineMessage").innerText
    }));
    const renderedReceiptText=await page.locator("#researchOfflineReceiptList").innerText();
    assert.match(renderedReceiptText,/Accepted batch e3000000-0000-4000-8000-000000000001/,
      JSON.stringify({...receiptDiagnostics,renderedReceiptText}));
    await page.evaluate(async()=>{
      const queueModule=await import("/research-offline-queue.mjs");
      const offlineIdentity={
        user_id:"synthetic-enumerator",vdc_id:"synthetic-vdc",
        study_id:"synthetic-device-study",assignment_id:"mock-assignment-device",
        device_id:"mock-active-device-03",key_version:1
      };
      const conflictId="e3000000-0000-4000-8000-000000000003";
      await queueModule.enqueueResearchOfflineItem({
        identity:offlineIdentity,queue_item_id:conflictId,schema_version:1,
        plaintext:JSON.stringify({schema_version:1,interview_id:"synthetic-conflict-interview",expected_revision:1,answers:[]})
      });
      await queueModule.updateResearchOfflineQueueStatus({
        identity:offlineIdentity,queue_item_id:conflictId,status:"sending"
      });
      await queueModule.updateResearchOfflineQueueStatus({
        identity:offlineIdentity,queue_item_id:conflictId,status:"conflict",
        error_code:"SYNC_REVISION_CONFLICT"
      });
    });
    await page.evaluate(async()=>{
      await window.initializeResearchOfflineWorkspace({
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon"),
        user:{id:"synthetic-enumerator"},vdcId:"synthetic-vdc",
        permissions:new Set(["collect_research"])
      });
    });
    await page.waitForFunction(()=>document.getElementById("researchOfflineMessage").innerText.includes("Queue metadata and server receipt history loaded"));
    assert.match(await page.locator("#researchOfflineReceiptList").innerText(),/Accepted batch e3000000-0000-4000-8000-000000000001/);
    // A receipt with a changed payload digest must be downgraded to review,
    // never displayed as accepted merely because the batch row exists.
    await page.evaluate(async()=>{
      window.__mockSyncBatches[0].receipt_data.payload_sha256="0".repeat(64);
      await window.initializeResearchOfflineWorkspace({
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon"),
        user:{id:"synthetic-enumerator"},vdcId:"synthetic-vdc",
        permissions:new Set(["collect_research"])
      });
    });
    await page.waitForFunction(()=>document.getElementById("researchOfflineMessage").innerText.includes("Queue metadata and server receipt history loaded"));
    const tamperedReceiptText=await page.locator("#researchOfflineReceiptList").innerText();
    assert.match(tamperedReceiptText,/Receipt requires review/);
    assert.doesNotMatch(tamperedReceiptText,/Accepted batch e3000000-0000-4000-8000-000000000001/);
    const conflictCard=page.locator("#researchOfflineQueueList article").filter({hasText:"e3000000-0000-4000-8000-000000000003"});
    assert.match(await conflictCard.innerText(),/interview changed on the server/i);
    assert.match(await conflictCard.innerText(),/locked against automatic retry/i);
    assert.equal(await conflictCard.getByRole("button").count(),0);
    const syncRoutes=await page.evaluate(()=>window.__mockGatewayCalls.map(call=>call.name).filter(name=>name.includes("/sync/")));
    assert.deepEqual(syncRoutes,[
      "research-device-gateway/sync/challenge",
      "research-device-gateway/sync/accept",
      "research-device-gateway/sync/receipt/verify"
    ]);

    // Device oversight is a separate permission and approval is performed by
    // a different authenticated VDC officer from the enrolled enumerator.
    await page.evaluate(async()=>{
      window.__mockPermissions=[{permission_code:"manage_research_devices"}];
      window.__mockUserId="synthetic-device-manager";
      window.__mockDeviceRegistrations=[{
        id:"mock-pending-device-02",user_id:"synthetic-enumerator",
        study_id:"synthetic-device-study",assignment_id:"mock-assignment-device",
        device_label:"Enumerator Android",platform:"pwa",status:"pending_approval",
        created_at:new Date().toISOString(),proof_verified_at:new Date().toISOString()
      }];
      await window.initializeResearchModule({
        user:{id:"synthetic-device-manager"},vdcId:"synthetic-vdc",
        roleCodes:["secretary_general"],
        supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-anon")
      });
    });
    assert.equal(await page.locator("#researchOfflineDevice option").count(),0);
    await page.locator('[data-research-page="devices"]').click();
    await page.getByRole("heading",{name:"Enumerator Android"}).waitFor();
    await page.getByRole("button",{name:"Approve device"}).click();
    await page.waitForFunction(()=>document.getElementById("researchDeviceMessage").innerText.includes("Device decision recorded successfully"));
    assert.match(await page.locator("#researchDeviceList").innerText(),/Status: active/i);
    assert.equal(await page.getByRole("button",{name:"Approve device"}).count(),0);
    assert.deepEqual(pageErrors,[]);
  }finally{
    if(browser)await browser.close();
    await new Promise(resolveClose=>server.close(resolveClose));
  }
});

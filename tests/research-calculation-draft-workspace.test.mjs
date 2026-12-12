import test from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { extname, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const root = resolve(fileURLToPath(new URL("../preview/", import.meta.url)));
const mime = { ".html":"text/html; charset=utf-8", ".js":"text/javascript; charset=utf-8", ".css":"text/css; charset=utf-8" };
const stub = `
window.supabase = {
 createClient: () => ({
  auth: {
   getSession: async()=>({data:{session:null},error:null}),
   onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}}),
   signOut:async()=>({error:null})
  },
  rpc:(name,params)=>{
   let signal=null;
   const request=(async()=>{
    (window.__calculationRpcCalls ||= []).push({name,params});
    if(signal?.aborted)throw new Error("aborted");
    if(name==="get_my_vdc_permissions")return {data:window.__calculationPermissions?.[params.target_vdc_id]||[],error:null};
    if(name==="research_list_studies")return {data:[],error:null};
    if(name==="research_list_calculation_drafts")return {data:window.__calculationDrafts||[],error:null};
    if(name==="research_get_calculation_draft_quality")return {data:window.__qualityReceipts?.[params.p_draft_id]||null,error:null};
    if(name==="research_assess_calculation_draft_quality") {
     const receipt={receipt:{assessmentStatus:"pass",verificationStatus:"not_verified",publicationEligible:false,sourceOrigin:"manual_aggregate_entry",results:params.p_question_results},receiptHash:"c".repeat(64)};
     (window.__qualityReceipts ||= {})[params.p_draft_id]=receipt;
     return {data:receipt,error:null};
    }
    if(name==="research_get_calculation_draft_source_evidence_review")return {data:window.__sourceEvidenceReviews?.[params.p_draft_id]||null,error:null};
    if(name==="research_review_calculation_draft_source_evidence") {
     const review={review:{evidenceReviewStatus:"reviewed_not_authenticated",respondentProvenanceStatus:"not_verified",publicationEligible:false,sourceOrigin:"manual_aggregate_entry",evidenceCount:params.p_evidence_items.length},reviewHash:"d".repeat(64)};
     (window.__sourceEvidenceReviews ||= {})[params.p_draft_id]=review;
     return {data:review,error:null};
    }
    if(name==="research_save_calculation_draft") {
     const receipt={calculationVersion:"research-calculation-v1",indicatorId:"indicator-1",indicatorVersionId:"version-1",operation:"ratio",numeratorCount:9,denominatorCount:10,value:90,sourceBindings:[{id:"binding-1"}]};
     const payload={status:"draft_unverified",aggregateInputOrigin:"manual_aggregate_entry",actorId:"synthetic-manager",calculationReceipt:receipt};
     const saved={id:"draft-1",sequence:1,status:"draft_unverified",entryHash:"a".repeat(64),payload,createdAt:"2026-12-12T17:00:00.000Z"};
     window.__calculationDrafts=[saved];
     return {data:{id:saved.id,status:saved.status},error:null};
    }
    if(name==="research_verify_calculation_draft_chain")return {data:{valid:true,verifiedEntries:(window.__calculationDrafts||[]).length,latestHash:"a".repeat(64)},error:null};
    return {data:null,error:null};
   })();
   request.abortSignal=next=>{signal=next;return request;};
   return request;
  },
  from:(table)=>{
   const query={
    select(){return this;},
    eq(key,value){if(key==="vdc_id")this.vdcId=value;if(key==="status")this.status=value;return this;},
    order(){return this;},limit(){return this;},in(){return this;},
    abortSignal(signal){this.signal=signal;return this;},
    then(resolve,reject){
     const rows=table==="research_indicator_versions"
      ?[{id:"version-1",vdc_id:this.vdcId,indicator_id:"indicator-1",version_no:1,title:"Reliable water access",formula_spec:{operation:"ratio",scale:100,rounding:"one_decimal"},definition_digest:"b".repeat(64),status:"approved",created_at:"2026-12-12T00:00:00Z"}]
      :table==="research_indicator_definitions"
       ?[{id:"indicator-1",indicator_code:"WATER_ACCESS"}]
       :table==="research_indicator_source_bindings"
        ?[{id:"binding-1",indicator_version_id:"version-1",question_id:"water_reliability"}]
        :[];
     return Promise.resolve({data:rows,error:null}).then(resolve,reject);
    }
   };
   return query;
  }
 })
};
`;

test("Research calculation draft workspace saves only unverified aggregate drafts and verifies the chain", {timeout:60000}, async()=>{
 const server=createServer(async(req,res)=>{
  try{
   const pathname=decodeURIComponent(new URL(req.url,"http://127.0.0.1").pathname);
   const relative=pathname==="/"?"index.html":pathname.split("/").filter(Boolean).join("/");
   const target=resolve(root,relative);
   if(target!==root&&!target.startsWith(root+sep)){res.writeHead(403);res.end("Forbidden");return;}
   const body=await readFile(target);
   res.writeHead(200,{"Content-Type":mime[extname(target)]||"application/octet-stream"});
   res.end(body);
  }catch{res.writeHead(404);res.end("Not found");}
 });
 await new Promise(resolveListen=>server.listen(4175,"127.0.0.1",resolveListen));
 let browser;
 const errors=[];
 try{
  browser=await chromium.launch({headless:true,args:["--no-sandbox"]});
  const page=await browser.newPage();
  page.on("pageerror",error=>errors.push(error.message));
  await page.route("https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0",route=>
   route.fulfill({status:200,contentType:"application/javascript",body:stub}));
  await page.addInitScript(()=>{
   Object.defineProperty(navigator,"serviceWorker",{configurable:true,value:{register:async()=>({})}});
   window.confirm=()=>true;
  });
  await page.goto("http://127.0.0.1:4175/index.html",{waitUntil:"domcontentloaded"});
  await page.evaluate(async()=>{
   window.__calculationRpcCalls=[];
   window.__calculationDrafts=[];
   window.__calculationPermissions={
    "vdc-one":[{permission_code:"manage_research_indicators"}],
    "vdc-two":[]
   };
   await window.initializeResearchModule({
    user:{id:"synthetic-manager"},vdcId:"vdc-one",roleCodes:["secretary_general"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-key")
   });
  });
  await page.locator("#researchTab").evaluate(el=>{el.hidden=false;const group=el.closest(".nav-group");if(group)group.hidden=false;const details=el.closest("details");if(details)details.open=true;el.click();});
  const tab=page.locator('[data-research-page="calculation_drafts"]');
  await tab.waitFor({state:"attached"});
  await tab.evaluate(el=>{for(let parent=el;parent;parent=parent.parentElement){parent.hidden=false;if(parent.tagName==="DETAILS")parent.open=true;}});
  await tab.click();
  assert.equal(await page.locator('[data-research-panel="calculation_drafts"]').isVisible(),true);
  await page.locator('[data-research-panel="calculation_drafts"] select[name="indicator_version_id"]').selectOption("version-1");
  await page.locator('[data-research-panel="calculation_drafts"] input[name="numerator_count"]').fill("9");
  await page.locator('[data-research-panel="calculation_drafts"] input[name="denominator_count"]').fill("10");
  await page.locator('[data-research-panel="calculation_drafts"] button[type="submit"]').click();
  await page.getByText(/Saved successfully as an unverified calculation draft/).waitFor();
  const save=await page.evaluate(()=>window.__calculationRpcCalls.find(x=>x.name==="research_save_calculation_draft"));
  assert.equal(save.params.p_vdc_id,"vdc-one");
  assert.equal(save.params.p_indicator_version_id,"version-1");
  assert.equal(save.params.p_numerator_count,9);
  assert.equal(save.params.p_denominator_count,10);
  assert.equal(await page.getByText(/manual aggregate entry; not independently verified/).count(),1);
  assert.equal(await page.getByText(/Quality status: not verified · Publication eligibility: disabled/).count(),1);
  assert.equal(await page.getByRole("button",{name:"Record independent quality assessment"}).count(),0,
    "the calculation author/manager must not receive the independent review action");
  await page.getByRole("button",{name:"Verify history chain"}).click();
  await page.getByText(/History chain verified: 1 immutable draft record/).waitFor();

  // A different, independently authorised reviewer sees the assessment form.
  await page.evaluate(async()=>{
   window.__calculationPermissions["vdc-one"]=[{permission_code:"review_research_indicators"}];
   await window.initializeResearchModule({
    user:{id:"synthetic-reviewer"},vdcId:"vdc-one",roleCodes:["chairperson"],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-key")
   });
  });
  const reviewerTab=page.locator('[data-research-page="calculation_drafts"]');
  await reviewerTab.waitFor({state:"attached"});
  await reviewerTab.evaluate(el=>{el.hidden=false;const group=el.closest(".nav-group");if(group)group.hidden=false;const details=el.closest("details");if(details)details.open=true;});
  await reviewerTab.click();
  const qualityForm=page.locator('[data-research-panel="calculation_drafts"] form').filter({has:page.getByText("Independent aggregate quality assessment")});
  await qualityForm.waitFor({state:"visible"});
  await qualityForm.locator('[name="water_reliability__eligibleCount"]').fill("10");
  await qualityForm.locator('[name="water_reliability__validCount"]').fill("10");
  await qualityForm.locator('[name="water_reliability__missingCount"]').fill("0");
  await qualityForm.locator('[name="water_reliability__invalidCount"]').fill("0");
  await qualityForm.locator('[name="water_reliability__notApplicableCount"]').fill("0");
  await qualityForm.getByRole("button",{name:"Record independent quality assessment"}).click();
  await page.getByText(/Quality assessment saved: pass/).waitFor();
  await page.getByText(/Quality assessment: pass/).waitFor();
  await page.getByText(/Verification: not verified · Publication eligibility: disabled/).waitFor();
  const assessmentCall=await page.evaluate(()=>window.__calculationRpcCalls.find(x=>x.name==="research_assess_calculation_draft_quality"));
  assert.equal(assessmentCall.params.p_vdc_id,"vdc-one");
  assert.equal(assessmentCall.params.p_draft_id,"draft-1");
  assert.deepEqual(assessmentCall.params.p_question_results,[{
   questionId:"water_reliability",sourceBindingIds:["binding-1"],
   eligibleCount:10,validCount:10,missingCount:0,invalidCount:0,notApplicableCount:0
  }]);

  const evidenceForm=page.locator('[data-research-panel="calculation_drafts"] form')
   .filter({has:page.getByText("Independent source-evidence review")});
  await evidenceForm.waitFor({state:"visible"});
  await evidenceForm.locator('[name="evidenceReference"]').fill("REGISTER-2026-001");
  await evidenceForm.locator('[name="evidenceFile"]').setInputFiles({
   name:"register.pdf",mimeType:"application/pdf",buffer:Buffer.from("synthetic evidence file")
  });
  await evidenceForm.locator('[name="evidenceLocator"]').fill("Page 2, row 4");
  await evidenceForm.locator('[name="sourceCustodian"]').fill("VDC records custodian");
  await evidenceForm.locator('[name="sourcePeriod"]').fill("2026 annual register");
  await evidenceForm.locator('[name="extractionMethod"]').selectOption("tabulation");
  await evidenceForm.getByRole("button",{name:"Record source-evidence review"}).click();
  await page.getByText(/Evidence review saved/).waitFor();
  await page.getByText(/Source evidence: reviewed_not_authenticated/).waitFor();
  await page.getByText(/Respondent provenance: not verified · Publication eligibility: disabled/).waitFor();
  const evidenceCall=await page.evaluate(()=>window.__calculationRpcCalls.find(x=>x.name==="research_review_calculation_draft_source_evidence"));
  assert.equal(evidenceCall.params.p_vdc_id,"vdc-one");
  assert.equal(evidenceCall.params.p_draft_id,"draft-1");
  assert.deepEqual(evidenceCall.params.p_evidence_items,[{
   sourceBindingId:"binding-1",evidenceReference:"REGISTER-2026-001",
   evidenceSha256:createHash("sha256").update("synthetic evidence file").digest("hex"),evidenceLocator:"Page 2, row 4",
   extractionMethod:"tabulation",sourceCustodian:"VDC records custodian",
   sourcePeriod:"2026 annual register"
  }]);
  assert.equal(errors.length,0,"browser errors: "+errors.join(" | "));

  await page.evaluate(async()=>{
   await window.initializeResearchModule({
    user:{id:"synthetic-other-user"},vdcId:"vdc-two",roleCodes:[],
    supabaseClient:window.supabase.createClient("https://synthetic.supabase.co","synthetic-key")
   });
  });
  assert.equal(await tab.isHidden(),true,"calculation draft tab must close after switching to an unprivileged VDC");
 }finally{
  if(browser)await browser.close();
  await new Promise(resolveClose=>server.close(resolveClose));
 }
});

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
const supabaseStub = `
window.supabase = {
  createClient: () => ({
    auth: {
      getSession: async () => { window.__authRestoreFinished = true; return {data:{session:null},error:null}; },
      onAuthStateChange: () => ({data:{subscription:{unsubscribe(){}}}}),
      signOut: async () => ({error:null})
    },
    rpc: async (name) => {
      if (name === "get_my_vdc_permissions") return {data:window.__mockPermissions || [],error:null};
      if (name === "research_list_studies") return {data:window.__mockStudies || [],error:null};
      return {data:null,error:null};
    },
    from: () => ({
      select(){return this;},
      eq(){return this;},
      limit: async () => ({data:[],error:{message:"Research table not installed in isolated UI smoke test"}})
    })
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
      window.__mockPermissions=[{permission_code:"create_research_projects"}];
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
    assert.equal(await page.locator('[data-research-panel="fieldwork"] form, [data-research-panel="fieldwork"] input, [data-research-panel="fieldwork"] textarea, [data-research-panel="fieldwork"] select, [data-research-panel="offline"] form, [data-research-panel="offline"] input, [data-research-panel="offline"] textarea, [data-research-panel="offline"] select').count(),0);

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
    assert.equal(await page.locator("#researchStudyWorkspace").isHidden(),true);
    assert.deepEqual(pageErrors,[]);
  }finally{
    if(browser)await browser.close();
    await new Promise(resolveClose=>server.close(resolveClose));
  }
});

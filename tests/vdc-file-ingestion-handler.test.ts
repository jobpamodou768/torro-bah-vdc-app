import { createVdcFileIngestionHandler } from "../supabase/functions/_shared/vdc-file-ingestion-handler.ts";

const USER_ID = "11111111-1111-4111-8111-111111111111";
const VDC_ID = "22222222-2222-4222-8222-222222222222";
const MEMBER_ID = "33333333-3333-4333-8333-333333333333";
const OBJECT_ID = "44444444-4444-4444-8444-444444444444";
function pngBytes(): Uint8Array {
  const crc = (bytes: Uint8Array) => { let c=0xffffffff; for(const b of bytes){c^=b;for(let i=0;i<8;i++)c=(c>>>1)^((c&1)?0xedb88320:0);} return (c^0xffffffff)>>>0; };
  const u32=(n:number)=>new Uint8Array([(n>>>24)&255,(n>>>16)&255,(n>>>8)&255,n&255]);
  const chunk=(type:string,data:Uint8Array)=>{const name=new TextEncoder().encode(type),body=new Uint8Array(4+data.length);body.set(name);body.set(data,4);return new Uint8Array([...u32(data.length),...body,...u32(crc(body))]);};
  return new Uint8Array([137,80,78,71,13,10,26,10,...chunk("IHDR",new Uint8Array([0,0,0,1,0,0,0,1,8,6,0,0,0])),...chunk("IDAT",new Uint8Array([1,2,3,4])),...chunk("IEND",new Uint8Array())]);
}
function makeHarness(options: { permission?: boolean; member?: any; metadataError?: boolean; cleanupError?: boolean } = {}) {
  const calls: any[] = [];
  const userClient = {
    auth: { getUser: async () => ({ data: { user: { id: USER_ID } }, error: null }) },
    rpc: async (name: string, args: any) => { calls.push(["rpc",name,args]); return { data: options.permission === false ? false : true, error: null }; },
    storage: { from: (bucket: string) => ({
      upload: async (path: string, bytes: Uint8Array, opts: any) => { calls.push(["upload",bucket,path,bytes.length,opts.contentType]); return { data: { path }, error: null }; },
      remove: async (paths: string[]) => { calls.push(["remove",bucket,paths]); return { data: paths, error: null }; },
    }) },
    from: (table: string) => ({
      insert: async (row: any) => { calls.push(["insert",table,row]); return { error: options.metadataError ? new Error("forced metadata failure") : null }; },
      update: (row: any, opts: any) => ({ eq: (_a: string, _b: string) => ({ eq: async (_c: string, _d: string) => { calls.push(["update",table,row,opts]); return { error: null, count: 1 }; } }) }),
    }),
  };
  const serviceClient = {
    from: (table: string) => { const chain: any = { eq: (_a: string, _b: string) => chain, maybeSingle: async () => ({ data: options.member === null ? null : (options.member ?? { id: MEMBER_ID, vdc_id: VDC_ID, photo_path: null }), error: null }) }; return { select: (_fields: string) => chain, insert: async (row: any) => { calls.push(["insert",table,row]); return { error: options.metadataError && table === "vdc_documents" ? new Error("forced metadata failure") : null }; } }; },
    storage: { from: (bucket: string) => ({ upload: async (path: string, bytes: Uint8Array, opts: any) => { calls.push(["upload",bucket,path,bytes.length,opts.contentType]); return { data: { path }, error: null }; }, remove: async (paths: string[]) => { calls.push(["admin-remove",bucket,paths]); return { data: paths, error: options.cleanupError ? new Error("forced cleanup failure") : null }; } }) },
  };
  const handler = createVdcFileIngestionHandler({
    createClientImpl: (_url: string, key: string) => key === "service-key" ? serviceClient : userClient,
    envReader: (name: string) => ({ SUPABASE_URL: "https://example.supabase.co", SUPABASE_ANON_KEY: "anon-key", SUPABASE_SERVICE_ROLE_KEY: "service-key" } as Record<string,string>)[name],
    uuid: () => OBJECT_ID,
  });
  return { handler, calls };
}
async function makeRequest(kind: "document" | "member-photo", fields: Record<string,string>, filename: string, bytes = pngBytes()) {
  const form = new FormData(); form.set("kind",kind);
  for (const [key,value] of Object.entries(fields)) form.set(key,value);
  const fileBuffer=new ArrayBuffer(bytes.byteLength);new Uint8Array(fileBuffer).set(bytes);
  form.set("file",new File([fileBuffer],filename,{type:"application/octet-stream"}));
  return new Request("https://example.test/upload",{method:"POST",headers:{"authorization":"Bearer user-token","x-upload-kind":kind},body:form});
}
Deno.test("document ingestion authenticates, checks permission, uploads and registers metadata", async () => {
  const {handler,calls}=makeHarness();
  const response=await handler(await makeRequest("document",{vdc_id:VDC_ID,document_title:"Meeting minutes",document_category:"meeting_minutes",description:"Approved meeting record"},"minutes.png"));
  const body=await response.json();
  if(response.status!==200||body.ok!==true) throw new Error(`document upload failed: ${JSON.stringify(body)}`);
  const upload=calls.find(x=>x[0]==="upload");
  if(upload[1]!=="vdc-documents"||upload[2]!==`${VDC_ID}/meeting_minutes/${USER_ID}/${OBJECT_ID}.png`) throw new Error("document object path is not canonical");
  if(!calls.some(x=>x[0]==="insert"&&x[1]==="vdc_documents"&&x[2].mime_type==="image/png")) throw new Error("document metadata was not registered with detected MIME");
});
Deno.test("document metadata failure triggers cleanup of the uploaded private object", async () => {
  const {handler,calls}=makeHarness({metadataError:true});
  const response=await handler(await makeRequest("document",{vdc_id:VDC_ID,document_title:"Meeting minutes",document_category:"meeting_minutes"},"minutes.png"));
  const body=await response.json();
  if(response.status!==409||body.error!=="DOCUMENT_METADATA_REGISTRATION_FAILED") throw new Error("metadata failure was not reported safely");
  if(!calls.some(x=>x[0]==="admin-remove"&&x[1]==="vdc-documents")) throw new Error("orphan cleanup was not attempted");
});
Deno.test("document ingestion denies a caller without the category permission", async () => {
  const {handler,calls}=makeHarness({permission:false});
  const response=await handler(await makeRequest("document",{vdc_id:VDC_ID,document_title:"Meeting minutes",document_category:"meeting_minutes"},"minutes.png"));
  if(response.status!==403) throw new Error("unauthorized document upload was not denied");
  if(calls.some(x=>x[0]==="upload")) throw new Error("unauthorized request reached Storage upload");
});
Deno.test("member photo ingestion binds the object path to VDC, member and uploader", async () => {
  const {handler,calls}=makeHarness();
  const response=await handler(await makeRequest("member-photo",{vdc_id:VDC_ID,member_id:MEMBER_ID},"member.png"));
  const body=await response.json();
  if(response.status!==200||body.ok!==true) throw new Error(`photo upload failed: ${JSON.stringify(body)}`);
  const upload=calls.find(x=>x[0]==="upload");
  if(upload[1]!=="vdc-member-photos"||upload[2]!==`${VDC_ID}/${MEMBER_ID}/${OBJECT_ID}.png`) throw new Error("member photo path is not canonical");
  if(!calls.some(x=>x[0]==="update"&&x[1]==="members")) throw new Error("member photo path was not linked");
});
Deno.test("member photo ingestion rejects a target member outside the requested VDC", async () => {
  const {handler,calls}=makeHarness({member:null});
  const response=await handler(await makeRequest("member-photo",{vdc_id:VDC_ID,member_id:MEMBER_ID},"member.png"));
  if(response.status!==404) throw new Error("unknown or cross-VDC member was not denied");
  if(calls.some(x=>x[0]==="upload")) throw new Error("cross-VDC target reached Storage upload");
});
Deno.test("member photo ingestion requires manage_members before reading the target member", async () => {
  const {handler,calls}=makeHarness({permission:false});
  const response=await handler(await makeRequest("member-photo",{vdc_id:VDC_ID,member_id:MEMBER_ID},"member.png"));
  if(response.status!==403) throw new Error("missing manage_members permission was not denied");
  if(calls.some(x=>x[0]==="upload")) throw new Error("unauthorized photo upload reached Storage");
});
Deno.test("Office document formats remain rejected by the preflight until a parser is selected", async () => {
  const fakeZip=new Uint8Array([0x50,0x4b,0x03,0x04,0x00]);
  const {handler}=makeHarness();
  const response=await handler(await makeRequest("document",{vdc_id:VDC_ID,document_title:"Office file",document_category:"meeting_minutes"},"minutes.docx",fakeZip));
  if(response.status!==400) throw new Error("unparsed Office file was accepted");
});

Deno.test("failed object compensation is recorded in the private cleanup queue", async () => {
  const {handler,calls}=makeHarness({metadataError:true,cleanupError:true});
  const response=await handler(await makeRequest("document",{vdc_id:VDC_ID,document_title:"Meeting minutes",document_category:"meeting_minutes"},"minutes.png"));
  const body=await response.json();
  if(response.status!==409||body.cleanup_pending!==true) throw new Error("cleanup failure was not reported");
  if(!calls.some(x=>x[0]==="insert"&&x[1]==="vdc_file_cleanup_queue"&&x[2].reason==="document_metadata_registration_failed")) {
    throw new Error("failed cleanup was not durably queued");
  }
});

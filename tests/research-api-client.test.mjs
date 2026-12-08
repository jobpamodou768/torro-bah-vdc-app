import test from "node:test";
import assert from "node:assert/strict";
import { createResearchApi, RESEARCH_RPC_METHODS } from "../research-client/research-api.mjs";

test("Research API exposes only the reviewed client-callable RPC surface", async () => {
  const calls = [];
  const client = { rpc: async (name, args) => { calls.push({ name, args }); return { data: "ok", error: null }; } };
  const api = createResearchApi(client);
  assert.equal(await api.listStudies({ p_vdc_id: "synthetic-vdc" }), "ok");
  assert.equal(calls[0].name, "research_list_studies");
  assert.deepEqual(calls[0].args, { p_vdc_id: "synthetic-vdc" });
  assert.ok(RESEARCH_RPC_METHODS.includes("calculateAggregateSnapshot"));
  assert.ok(!RESEARCH_RPC_METHODS.includes("createAggregateSnapshot"));
  assert.ok(!RESEARCH_RPC_METHODS.includes("updateAggregateSnapshot"));
  assert.ok(!RESEARCH_RPC_METHODS.includes("completeDeviceProof"));
  assert.ok(!RESEARCH_RPC_METHODS.includes("failDeviceProof"));
  await assert.rejects(api.invokeInternalHelper?.({}), /RESEARCH_RPC_NOT_ALLOWED/);
});

test("Research API rejects invalid client and argument shapes", async () => {
  assert.throws(() => createResearchApi(null), /SUPABASE_RPC_CLIENT_REQUIRED/);
  const api = createResearchApi({ rpc: async () => ({ data: null, error: null }) });
  await assert.rejects(api.listStudies(null), /RESEARCH_RPC_ARGUMENTS_MUST_BE_AN_OBJECT/);
  await assert.rejects(api.listStudies([]), /RESEARCH_RPC_ARGUMENTS_MUST_BE_AN_OBJECT/);
});

test("Research API propagates structured Supabase RPC errors", async () => {
  const api = createResearchApi({
    rpc: async () => ({ data: null, error: { code: "42501", message: "RESEARCH_PERMISSION_DENIED" } })
  });
  await assert.rejects(api.createStudy({}), error => {
    assert.equal(error.code, "42501");
    assert.match(error.message, /RESEARCH_PERMISSION_DENIED/);
    return true;
  });
});

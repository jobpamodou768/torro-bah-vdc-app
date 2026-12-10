import test from "node:test";
import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";

const root = process.cwd();
const migrationDir = join(root, "supabase", "migrations");
const previewDir = join(root, "preview");
const contractPath = join(root, "docs", "research-online-only-response-capture-contract-2026-12-10.md");

async function filesWithExtension(directory, extension) {
  let entries;
  try { entries = await readdir(directory, { withFileTypes: true }); }
  catch (error) {
    if (error.code === "ENOENT") return [];
    throw error;
  }
  const found = [];
  for (const entry of entries) {
    const path = join(directory, entry.name);
    if (entry.isDirectory()) found.push(...await filesWithExtension(path, extension));
    else if (entry.isFile() && entry.name.endsWith(extension)) found.push(path);
  }
  return found;
}

test("capture contract remains explicitly design-only and fail-closed", async () => {
  const contract = await readFile(contractPath, "utf8");
  assert.match(contract, /design only/i);
  assert.match(contract, /protected_encrypted/);
  assert.match(contract, /aggregate_only/);
  assert.match(contract, /online-only/i);
  assert.match(contract, /No database migration/i);
  assert.match(contract, /Do not create these tables now/i);
  assert.match(contract, /No hosted changes or real-data fieldwork/i);
});

test("no respondent-response storage or capture SQL routine is introduced", async () => {
  const migrations = await filesWithExtension(migrationDir, ".sql");
  assert.ok(migrations.length > 0, "Expected SQL migrations to be present");
  const forbiddenTable = /create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\s*\.\s*)?["']?research_(?:responses?|respondent_responses?|response_[a-z0-9_]+)/i;
  const forbiddenRoutine = /create\s+(?:or\s+replace\s+)?function\s+(?:public\s*\.\s*)?["']?research_submit_response\s*\(/i;
  for (const path of migrations) {
    const sql = await readFile(path, "utf8");
    assert.doesNotMatch(sql, forbiddenTable, `Premature respondent-response table in ${path}`);
    assert.doesNotMatch(sql, forbiddenRoutine, `Premature response-capture routine in ${path}`);
  }
});

test("browser preview does not call the future response-capture RPC", async () => {
  const scripts = await filesWithExtension(previewDir, ".js");
  for (const path of scripts) {
    const source = await readFile(path, "utf8");
    assert.doesNotMatch(
      source,
      /\.rpc\s*\(\s*["']research_submit_response["']/i,
      `Premature response-capture RPC call in ${path}`
    );
  }
});

import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const path = new URL("../supabase/migrations/202612080001_research_permissions_catalog.sql", import.meta.url);
const sql = await readFile(path, "utf8");

const expected = [
  "manage_research",
  "collect_research",
  "review_research",
  "verify_research",
  "approve_research_findings",
  "publish_research_statistics",
  "view_research_aggregates",
  "view_restricted_research",
  "audit_research_history",
  "manage_research_devices",
  "manage_external_statistics",
  "review_external_statistics",
  "approve_external_statistics",
  "view_external_statistics"
];

test("Research permission catalogue migration is additive and defines the complete candidate catalogue", () => {
  const insertSection = sql.split("do $migration_check$")[0];
  const inserted = [...insertSection.matchAll(/^\s*\('([a-z_]+)','[^']+','[^']+'\),?$/gm)].map(match => match[1]);
  assert.deepEqual(inserted, expected);
  assert.match(sql, /insert into public\.permissions\s*\(permission_code,permission_name,description\)/i);
  assert.match(sql, /on conflict \(permission_code\) do nothing/i);
  assert.match(sql, /begin;/i);
  assert.match(sql, /commit;/i);
});

test("Research permission catalogue migration creates no role mappings or assignments", () => {
  assert.doesNotMatch(sql, /insert\s+into\s+public\.(?:role_permissions|role_permission_assignments|member_role_assignments|vdc_role_permissions)/i);
  assert.doesNotMatch(sql, /grant\s+.+\s+to\s+(?:authenticated|anon)/i);
  assert.match(sql, /creates NO role mappings/i);
});

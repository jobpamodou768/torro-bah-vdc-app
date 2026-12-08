import test from "node:test";
import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";
import path from "node:path";

const root = process.cwd();
// Build the fixture-only setting names without embedding their exact values
// in this guard's own source text.
const forbiddenSettings = [
  ["app.test_allowed", "permissions"].join("_"),
  ["app.test_allowed", "vdc"].join("_")
];

const protectedRoots = [
  "src",
  "app",
  "research-client",
  "supabase/migrations",
  "supabase/functions",
  "docs/sql-drafts"
];

async function walk(directory) {
  let entries;
  try {
    entries = await readdir(directory, { withFileTypes: true });
  } catch (error) {
    if (error && error.code === "ENOENT") return [];
    throw error;
  }

  const files = [];
  for (const entry of entries) {
    if (entry.name === ".git" || entry.name === "node_modules" || entry.name === "dist" || entry.name === "build") continue;
    const full = path.join(directory, entry.name);
    if (entry.isDirectory()) files.push(...await walk(full));
    else if (/\.(?:[cm]?[jt]sx?|sql|ya?ml)$/.test(entry.name)) files.push(full);
  }
  return files;
}

test("disposable PostgreSQL test-only authorization settings never enter runtime or migration sources", async () => {
  const files = (await Promise.all(protectedRoots.map((relative) => walk(path.join(root, relative))))).flat();
  const violations = [];

  for (const file of files) {
    const source = await readFile(file, "utf8");
    for (const setting of forbiddenSettings) {
      if (source.includes(setting)) violations.push(path.relative(root, file) + " contains a test-only authorization setting");
    }
  }

  assert.deepEqual(violations, [],
    "Test-only custom settings are permitted only in explicitly disposable test fixtures/assertions; they must never authorize application or deployed SQL.");
});

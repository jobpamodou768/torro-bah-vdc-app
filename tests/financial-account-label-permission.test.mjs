import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const migration = await readFile(new URL("../docs/preview-migrations/202612160005_allow_secretary_financial_account_labels.sql", import.meta.url), "utf8");

// Regression: comments in SQL must not trigger false positives in the executable-SQL scan.
test("payment verifiers receive only the existing narrow account-label RPC", () => {
  assert.match(migration, /has_vdc_financial_permission\(target_vdc_id,'verify_payments'\)/);
  assert.match(migration, /security definer[\s\S]*set search_path to ''/i);
  assert.match(migration, /where b\.vdc_id=target_vdc_id/);
  assert.match(migration, /where c\.vdc_id=target_vdc_id/);
  const executableSql = migration.replace(/^\\s*--.*$/gm, "");
  assert.doesNotMatch(executableSql, /select[^;]*(account_number|routing_number|password|credential|balance_amount)/is);
  assert.doesNotMatch(migration, /insert into|update public\.|delete from/i);
});

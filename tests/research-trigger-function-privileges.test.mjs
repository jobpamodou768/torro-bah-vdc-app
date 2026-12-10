import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const migration = readFileSync(
  'supabase/migrations/202612100012_revoke_research_authority_trigger_execute.sql',
  'utf8',
);

test('authority event immutability trigger function is not executable by public API roles', () => {
  assert.match(
    migration,
    /revoke\s+all\s+on\s+function\s+public\.research_governance_authority_event_immutable\s*\(\)\s+from\s+public\s*,\s*anon\s*,\s*authenticated\s*;/i,
  );
});

test('trigger function privilege migration does not grant application execution', () => {
  assert.doesNotMatch(
    migration,
    /grant\s+execute\s+on\s+function\s+public\.research_governance_authority_event_immutable/i,
  );
});

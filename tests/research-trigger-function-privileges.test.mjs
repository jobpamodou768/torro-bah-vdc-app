import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const researchAuthorityMigration = readFileSync(
  'supabase/migrations/202612100012_revoke_research_authority_trigger_execute.sql',
  'utf8',
);
const memberRoleMigration = readFileSync(
  'supabase/migrations/202612100013_revoke_member_role_trigger_execute.sql',
  'utf8',
);

const assertRevokesApiExecution = (sql, functionName) => {
  const escapedName = functionName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  assert.match(
    sql,
    new RegExp(
      `revoke\\s+all\\s+on\\s+function\\s+public\\.${escapedName}\\s*\\(\\)\\s+from\\s+public\\s*,\\s*anon\\s*,\\s*authenticated\\s*;`,
      'i',
    ),
  );
  assert.doesNotMatch(
    sql,
    new RegExp(`grant\\s+execute\\s+on\\s+function\\s+public\\.${escapedName}`, 'i'),
  );
};

test('Research authority event trigger function is not executable by API roles', () => {
  assertRevokesApiExecution(
    researchAuthorityMigration,
    'research_governance_authority_event_immutable',
  );
});

test('member role assignment trigger function is not executable by API roles', () => {
  assertRevokesApiExecution(
    memberRoleMigration,
    'validate_member_role_assignment',
  );
});

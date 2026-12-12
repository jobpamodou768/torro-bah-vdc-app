import test from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync } from 'node:fs';
import { join } from 'node:path';

const migrationsDir = 'supabase/migrations';
const migrationFiles = readdirSync(migrationsDir)
  .filter((name) => name.endsWith('.sql'))
  .sort();

test('Supabase migration version prefixes are unique', () => {
  const byVersion = new Map();
  for (const name of migrationFiles) {
    const match = name.match(/^(\d+)_/);
    assert.ok(match, `Migration filename has no numeric version prefix: ${name}`);
    const version = match[1];
    const existing = byVersion.get(version) ?? [];
    existing.push(name);
    byVersion.set(version, existing);
  }

  const duplicates = [...byVersion.entries()]
    .filter(([, names]) => names.length > 1)
    .map(([version, names]) => `${version}: ${names.join(', ')}`);

  assert.deepEqual(duplicates, [], `Duplicate Supabase migration versions found:\n${duplicates.join('\n')}`);
});

test('Research device persistence migration precedes its enrolment RPC migration', () => {
  const persistence = migrationFiles.find((name) => name.endsWith('_research_device_sync_persistence.sql'));
  const enrolment = migrationFiles.find((name) => name.endsWith('_research_device_enrolment_rpc.sql'));
  assert.ok(persistence, 'Research device persistence migration is present');
  assert.ok(enrolment, 'Research device enrolment RPC migration is present');
  assert.ok(persistence.localeCompare(enrolment) < 0,
    'Research device tables must exist before enrolment RPCs are created');
});

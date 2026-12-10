import test from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync } from 'node:fs';
import { join } from 'node:path';

const migrationDir = join(process.cwd(), 'supabase', 'migrations');
const files = readdirSync(migrationDir).filter((name) => name.endsWith('.sql')).sort();

test('every Supabase migration has a numeric version prefix', () => {
  assert.ok(files.length > 0, 'expected migration SQL files');
  for (const file of files) {
    assert.match(file, /^\d+_.+\.sql$/, `invalid migration filename: ${file}`);
  }
});

test('Supabase migration version prefixes are unique', () => {
  const byVersion = new Map();
  for (const file of files) {
    const version = file.slice(0, file.indexOf('_'));
    const previous = byVersion.get(version) ?? [];
    previous.push(file);
    byVersion.set(version, previous);
  }
  const duplicates = [...byVersion.entries()]
    .filter(([, names]) => names.length > 1)
    .map(([version, names]) => `${version}: ${names.join(', ')}`);
  assert.deepEqual(duplicates, [], `duplicate migration versions found:\n${duplicates.join('\n')}`);
});

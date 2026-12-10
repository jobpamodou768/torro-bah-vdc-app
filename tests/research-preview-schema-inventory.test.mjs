import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync('scripts/research-preview-schema-inventory.sql', 'utf8');

const withoutComments = (source) => source
  .replace(/\/\*[\s\S]*?\*\//g, '')
  .replace(/--[^\n]*/g, '');

test('preview schema inventory contains only standalone SELECT statements', () => {
  const statements = withoutComments(sql)
    .split(';')
    .map((statement) => statement.trim())
    .filter(Boolean);

  assert.ok(statements.length >= 8, 'expected the complete inventory query set');

  for (const statement of statements) {
    assert.match(statement, /^select\b/i, 'every statement must begin with SELECT');
    assert.doesNotMatch(
      statement,
      /\b(insert|update|delete|merge|alter|create|drop|truncate|grant|revoke|copy|call|do)\b/i,
      'inventory must not contain data or schema mutation statements',
    );
  }
});

import test from "node:test";
import assert from "node:assert/strict";
import { prepareDisclosureSafeTable } from "../preview/research-safe-aggregation.mjs";

test("releases a fully safe two-way table and all margins", () => {
  const result = prepareDisclosureSafeTable({
    rows: ["North", "South"],
    columns: ["Women", "Men"],
    values: [[8, 9], [11, 12]]
  });
  assert.equal(result.disclosureStatus, "released");
  assert.deepEqual(result.values, [[8, 9], [11, 12]]);
  assert.deepEqual(result.rowTotals, [17, 23]);
  assert.deepEqual(result.columnTotals, [19, 21]);
  assert.equal(result.grandTotal, 40);
});

test("adds complementary suppression so no row or column has exactly one hidden cell", () => {
  const result = prepareDisclosureSafeTable({
    rows: ["North", "South", "East"],
    columns: ["Women", "Men", "Other"],
    values: [[2, 10, 20], [11, 12, 13], [14, 15, 16]]
  });
  assert.equal(result.suppressionReasons[0][0], "primary");
  assert.ok(result.suppressionReasons.flat().includes("complementary"));
  for (let r = 0; r < result.rows.length; r += 1) {
    const hidden = result.values[r].filter((value) => value === null).length;
    assert.notEqual(hidden, 1, "a row must not expose exactly one suppressed cell");
    if (hidden > 0) assert.equal(result.rowTotals[r], null);
  }
  for (let c = 0; c < result.columns.length; c += 1) {
    const hidden = result.values.filter((line) => line[c] === null).length;
    assert.notEqual(hidden, 1, "a column must not expose exactly one suppressed cell");
    if (hidden > 0) assert.equal(result.columnTotals[c], null);
  }
  assert.equal(result.grandTotal, null);
});

test("uses a stricter threshold and suppresses small cells before complementary review", () => {
  const result = prepareDisclosureSafeTable({
    rows: ["A", "B"],
    columns: ["X", "Y"],
    values: [[8, 9], [10, 11]]
  }, { minimumCellSize: 10 });
  assert.equal(result.suppressionReasons[0][0], "primary");
  assert.equal(result.suppressionReasons[0][1], "primary");
  assert.equal(result.rowTotals[0], null);
  assert.equal(result.grandTotal, null);
});

test("rejects invalid thresholds, malformed matrices and unsafe values", () => {
  const valid = { rows: ["A"], columns: ["B"], values: [[5]] };
  assert.throws(() => prepareDisclosureSafeTable(valid, { minimumCellSize: 4 }), /at least 5/);
  assert.throws(() => prepareDisclosureSafeTable({ rows: [], columns: ["B"], values: [] }), /non-empty/);
  assert.throws(() => prepareDisclosureSafeTable({
    rows: ["A"], columns: ["B", "C"], values: [[5]]
  }), /rectangular/);
  assert.throws(() => prepareDisclosureSafeTable({
    rows: ["A", "A"], columns: ["B"], values: [[5], [6]]
  }), /unique/);
  assert.throws(() => prepareDisclosureSafeTable({
    rows: ["A"], columns: ["B"], values: [[-1]]
  }), /non-negative/);
  assert.throws(() => prepareDisclosureSafeTable({
    rows: ["A", "B"], columns: ["B"], values: [[Number.MAX_SAFE_INTEGER], [1]]
  }), /exceeds safe integer/);
});

test("does not mutate caller-owned labels or matrix values", () => {
  const source = { rows: ["North", "South"], columns: ["A", "B"], values: [[2, 8], [9, 10]] };
  const before = structuredClone(source);
  prepareDisclosureSafeTable(source);
  assert.deepEqual(source, before);
});

import test from "node:test";
import assert from "node:assert/strict";
import { prepareDisclosureSafeCounts } from "../preview/research-safe-aggregation.mjs";

test("releases cells at or above five and a safe total when no cell is suppressed", () => {
  const result = prepareDisclosureSafeCounts([
    { category: "North", count: 5 },
    { category: "South", count: 8 }
  ]);
  assert.equal(result.disclosureStatus, "released");
  assert.deepEqual(result.cells.map((cell) => cell.count), [5, 8]);
  assert.equal(result.total, 13);
  assert.equal(result.totalStatus, "released");
});

test("suppresses below-threshold values and suppresses the total against subtraction", () => {
  const result = prepareDisclosureSafeCounts([
    { category: "North", count: 3 },
    { category: "South", count: 12 },
    { category: "East", count: 7 }
  ]);
  assert.equal(result.cells[0].status, "suppressed");
  assert.equal(result.cells[0].count, null);
  assert.equal(result.cells[1].count, 12);
  assert.equal(result.cells[2].count, 7);
  assert.equal(result.total, null);
  assert.equal(result.totalStatus, "suppressed_to_prevent_subtraction");
});

test("supports a stricter approved threshold but never a threshold below five", () => {
  assert.equal(prepareDisclosureSafeCounts([{ category: "A", count: 6 }], {
    minimumCellSize: 10
  }).cells[0].status, "suppressed");
  assert.throws(() => prepareDisclosureSafeCounts([{ category: "A", count: 6 }], {
    minimumCellSize: 4
  }), /at least 5/);
  assert.throws(() => prepareDisclosureSafeCounts([{ category: "A", count: 6 }], {
    minimumCellSize: 5.5
  }), /whole number/);
});

test("rejects malformed, duplicate, negative and unsafe aggregate inputs", () => {
  assert.throws(() => prepareDisclosureSafeCounts([]), /non-empty array/);
  assert.throws(() => prepareDisclosureSafeCounts([{ category: " ", count: 5 }]), /category/);
  assert.throws(() => prepareDisclosureSafeCounts([
    { category: "A", count: 5 }, { category: "A", count: 6 }
  ]), /unique/);
  assert.throws(() => prepareDisclosureSafeCounts([{ category: "A", count: -1 }]), /non-negative/);
  assert.throws(() => prepareDisclosureSafeCounts([{ category: "A", count: 1.2 }]), /non-negative/);
  assert.throws(() => prepareDisclosureSafeCounts([
    { category: "A", count: Number.MAX_SAFE_INTEGER },
    { category: "B", count: 1 }
  ]), /exceeds safe integer/);
});

test("does not mutate source cells and never exposes a suppressed count", () => {
  const source = [{ category: "Small", count: 2 }, { category: "Large", count: 9 }];
  const before = structuredClone(source);
  const result = prepareDisclosureSafeCounts(source);
  assert.deepEqual(source, before);
  assert.equal(JSON.stringify(result).includes('"count":2'), false);
  assert.equal(result.total, null);
});

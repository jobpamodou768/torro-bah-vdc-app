/**
 * Research disclosure-safe aggregation foundation.
 *
 * Accepts already-aggregated synthetic/category cells only. This module is
 * deliberately not connected to respondent records, Supabase, exports or UI.
 * It applies primary suppression and fail-closed total suppression whenever
 * any category is hidden, preventing a simple total-minus-visible-cells
 * reconstruction. Multi-dimensional differencing and complementary
 * suppression across releases still require a separate review engine.
 */

export const DEFAULT_MINIMUM_CELL_SIZE = 5;

export function prepareDisclosureSafeCounts(cells, options = {}) {
  const minimumCellSize = options.minimumCellSize ?? DEFAULT_MINIMUM_CELL_SIZE;

  if (!Number.isSafeInteger(minimumCellSize) || minimumCellSize < 5) {
    throw new TypeError("minimumCellSize must be a whole number of at least 5");
  }
  if (!Array.isArray(cells) || cells.length === 0) {
    throw new TypeError("cells must be a non-empty array of aggregated cells");
  }

  const seen = new Set();
  let total = 0;
  const prepared = cells.map((cell) => {
    if (!cell || typeof cell.category !== "string" || !cell.category.trim()) {
      throw new TypeError("Every cell requires a non-empty category");
    }
    const category = cell.category.trim();
    if (seen.has(category)) throw new TypeError("Category names must be unique");
    seen.add(category);

    if (!Number.isSafeInteger(cell.count) || cell.count < 0) {
      throw new TypeError("Every count must be a non-negative safe integer");
    }
    total += cell.count;
    if (!Number.isSafeInteger(total)) throw new TypeError("Aggregate total exceeds safe integer range");

    return {
      category,
      status: cell.count < minimumCellSize ? "suppressed" : "released",
      count: cell.count < minimumCellSize ? null : cell.count
    };
  });

  const hasSuppressedCell = prepared.some((cell) => cell.status === "suppressed");
  return Object.freeze({
    minimumCellSize,
    disclosureStatus: hasSuppressedCell ? "partially_suppressed" : "released",
    cells: Object.freeze(prepared.map((cell) => Object.freeze(cell))),
    total: hasSuppressedCell ? null : total,
    totalStatus: hasSuppressedCell ? "suppressed_to_prevent_subtraction" : "released"
  });
}

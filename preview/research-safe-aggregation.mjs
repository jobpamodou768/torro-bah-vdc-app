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


/**
 * Prepare a two-dimensional row/column table for disclosure review.
 *
 * Primary suppression hides values below the threshold. Complementary
 * suppression then hides an additional released cell whenever a row or
 * column would otherwise contain exactly one hidden value. Margins are
 * emitted only for lines with no hidden cells; the grand total is withheld
 * whenever any cell is hidden.
 *
 * This protects direct row/column subtraction only. It is not a general
 * solution to arbitrary linear combinations, overlapping tables, repeated
 * releases, or high-dimensional differencing; those require a broader
 * disclosure review before any real publication.
 */
export function prepareDisclosureSafeTable(table, options = {}) {
  const minimumCellSize = options.minimumCellSize ?? DEFAULT_MINIMUM_CELL_SIZE;
  if (!Number.isSafeInteger(minimumCellSize) || minimumCellSize < 5) {
    throw new TypeError("minimumCellSize must be a whole number of at least 5");
  }
  if (!table || !Array.isArray(table.rows) || !Array.isArray(table.columns)
    || !Array.isArray(table.values) || table.rows.length === 0 || table.columns.length === 0) {
    throw new TypeError("table requires non-empty rows, columns and values");
  }
  const uniqueLabels = (labels, name) => {
    if (labels.some((label) => typeof label !== "string" || !label.trim())
      || new Set(labels.map((label) => label.trim())).size !== labels.length) {
      throw new TypeError(name + " must contain unique non-empty labels");
    }
    return labels.map((label) => label.trim());
  };
  const rows = uniqueLabels(table.rows, "rows");
  const columns = uniqueLabels(table.columns, "columns");
  if (table.values.length !== rows.length
    || table.values.some((line) => !Array.isArray(line) || line.length !== columns.length)) {
    throw new TypeError("values must be a rectangular rows-by-columns matrix");
  }

  let grandTotal = 0;
  const values = table.values.map((line) => line.map((value) => {
    if (!Number.isSafeInteger(value) || value < 0) {
      throw new TypeError("Every table count must be a non-negative safe integer");
    }
    grandTotal += value;
    if (!Number.isSafeInteger(grandTotal)) throw new TypeError("Table total exceeds safe integer range");
    return value;
  }));
  const hidden = values.map((line) => line.map((value) => value < minimumCellSize));
  const reasons = values.map((line) => line.map((value) =>
    value < minimumCellSize ? "primary" : null
  ));

  // Repeat until no row or column exposes exactly one hidden cell.
  // Choosing the smallest visible count minimizes additional information loss.
  let changed = true;
  while (changed) {
    changed = false;
    const suppressOne = (coordinates) => {
      const hiddenCoordinates = coordinates.filter(([r, c]) => hidden[r][c]);
      if (hiddenCoordinates.length !== 1) return;
      const candidates = coordinates.filter(([r, c]) => !hidden[r][c]);
      if (candidates.length === 0) return;
      candidates.sort((a, b) => values[a[0]][a[1]] - values[b[0]][b[1]]);
      const [r, c] = candidates[0];
      hidden[r][c] = true;
      reasons[r][c] = "complementary";
      changed = true;
    };
    for (let r = 0; r < rows.length; r += 1) {
      suppressOne(columns.map((_, c) => [r, c]));
    }
    for (let c = 0; c < columns.length; c += 1) {
      suppressOne(rows.map((_, r) => [r, c]));
    }
  }

  const safeValues = values.map((line, r) => Object.freeze(line.map((value, c) =>
    hidden[r][c] ? null : value
  )));
  const rowTotals = rows.map((_, r) => hidden[r].some(Boolean)
    ? null : values[r].reduce((sum, value) => sum + value, 0));
  const columnTotals = columns.map((_, c) => hidden.some((line) => line[c])
    ? null : values.reduce((sum, line) => sum + line[c], 0));
  const anyHidden = hidden.some((line) => line.some(Boolean));

  return Object.freeze({
    minimumCellSize,
    disclosureStatus: anyHidden ? "partially_suppressed" : "released",
    rows: Object.freeze(rows),
    columns: Object.freeze(columns),
    values: Object.freeze(safeValues),
    suppressionReasons: Object.freeze(reasons.map((line) => Object.freeze(line))),
    rowTotals: Object.freeze(rowTotals),
    columnTotals: Object.freeze(columnTotals),
    grandTotal: anyHidden ? null : grandTotal,
    grandTotalStatus: anyHidden ? "suppressed" : "released"
  });
}

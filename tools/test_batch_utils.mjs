#!/usr/bin/env node
// Offline unit tests for pure batch summary / CSV helpers and page wiring.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import {
  CSV_COLUMNS,
  buildBatchSummary,
  csvEscapeField,
  rowsToCsv,
  summaryRowFromReport,
  summaryRowFromResult,
} from "../web/batch_utils.mjs";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
let passed = 0;
function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
}

// CSV escaping per RFC 4180.
assert.equal(csvEscapeField("plain"), "plain");
passed += 1;
assert.equal(csvEscapeField("a,b"), '"a,b"');
passed += 1;
assert.equal(csvEscapeField('say "hi"'), '"say ""hi"""');
passed += 1;
assert.equal(csvEscapeField("line1\r\nline2"), '"line1\r\nline2"');
passed += 1;
assert.equal(csvEscapeField("only\nlf"), '"only\nlf"');
passed += 1;
assert.equal(csvEscapeField(""), "");
passed += 1;
assert.equal(csvEscapeField(null), "");
passed += 1;
assert.equal(csvEscapeField(undefined), "");
passed += 1;
assert.equal(csvEscapeField(0), "0");
passed += 1;
assert.equal(csvEscapeField(false), "false");
passed += 1;

const labelledReport = {
  format: "png",
  occurrence_count: 1,
  error_count: 0,
  warning_count: 0,
  has_errors: false,
  issues: [],
  occurrences: [{ label: { Label: "1" }, issues: [] }],
};
const row1 = summaryRowFromReport("a,1.png", labelledReport);
assert.deepEqual(row1, {
  file_name: "a,1.png",
  format: "png",
  label: "1",
  status: "ok",
  occurrences: 1,
  error_count: 0,
  warning_count: 0,
  error: "",
});
passed += 1;

const duplicateReport = {
  format: "jpeg",
  occurrence_count: 2,
  error_count: 1,
  warning_count: 0,
  has_errors: true,
  issues: [{ severity: "error", message: '2 labels, "unique" violated' }],
  occurrences: [
    { label: { Label: "1" }, issues: [] },
    { label: { Label: "2" }, issues: [] },
  ],
};
const row2 = summaryRowFromReport('dup "x".jpg', duplicateReport);
assert.equal(row2.status, "error");
assert.equal(row2.label, "1;2");
assert.equal(row2.error, '2 labels, "unique" violated');
passed += 2;

const cleanRow = summaryRowFromReport("clean.webp", {
  format: "webp",
  occurrence_count: 0,
  error_count: 0,
  warning_count: 0,
  has_errors: false,
  occurrences: [],
  issues: [],
});
assert.equal(cleanRow.status, "ok");
assert.equal(cleanRow.label, "");
passed += 2;

const ioErrorRow = summaryRowFromReport("broken.png", null, "Read failed, disk\nerror");
assert.equal(ioErrorRow.status, "error");
assert.equal(ioErrorRow.format, "unknown");
assert.equal(ioErrorRow.error, "Read failed, disk\nerror");
passed += 3;

const readingRow = summaryRowFromResult({
  status: "reading",
  file: { name: "pending.gif" },
});
assert.equal(readingRow.status, "reading");
assert.equal(readingRow.file_name, "pending.gif");
passed += 2;

const rows = [row1, row2, cleanRow, ioErrorRow];
const csv = rowsToCsv(rows);
const lines = csv.split("\r\n");
assert.equal(lines[0], CSV_COLUMNS.join(","));
assert.equal(lines.length, rows.length + 2); // trailing CRLF produces final empty item
assert.ok(csv.endsWith("\r\n"));
passed += 3;
assert.ok(lines[1].startsWith('"a,1.png",png,1,ok,'));
assert.ok(lines[2].includes('"2 labels, ""unique"" violated"'));
assert.ok(lines[4].includes('"Read failed, disk\nerror"'));
passed += 3;

const headerOnly = rowsToCsv([]);
assert.equal(headerOnly, `${CSV_COLUMNS.join(",")}\r\n`);
passed += 1;

const summary = buildBatchSummary(rows, "2026-01-01T00:00:00.000Z");
assert.equal(summary.total, 4);
assert.equal(summary.completed, 4);
assert.equal(summary.ok, 2);
assert.equal(summary.error, 2);
assert.equal(summary.labelled, 2);
assert.equal(summary.rows, rows);
passed += 6;

// Static wiring contract with the page and app.js (no network, pure local Blob download).
const html = readFileSync(join(root, "web", "index.html"), "utf8");
const appSource = readFileSync(join(root, "web", "app.js"), "utf8");
for (const id of [
  "batch-progress",
  "batch-progress-text",
  "export-json",
  "export-csv",
  "batch-table-body",
  "batch-summary",
]) {
  check(html.includes(`id="${id}"`), `index.html contains #${id}`);
}
check(html.includes('src="app.js"'), "index.html loads app.js");
check(appSource.includes('import("./batch_utils.mjs")'), "app.js imports pure batch_utils.mjs");
check(appSource.includes("summaryRowFromResult") && appSource.includes("rowsToCsv"), "app.js reuses pure summary/CSV helpers");
check(appSource.includes("new Blob(") && appSource.includes("createObjectURL"), "app.js exports via local Blob URLs");
for (const forbidden of ["fetch(", "XMLHttpRequest", "sendBeacon("]) {
  check(!appSource.includes(forbidden), `app.js has no network call ${forbidden}`);
}

console.log(`Batch utils tests passed: ${passed} assertions.`);

// Pure helpers for the batch inspection summary table and JSON/CSV export.
// No DOM, network, or filesystem access; safe to import in browsers and Node.

export const CSV_COLUMNS = Object.freeze([
  "file_name",
  "format",
  "label",
  "status",
  "occurrences",
  "error_count",
  "warning_count",
  "error",
]);

export function csvEscapeField(value) {
  const text = value === null || value === undefined ? "" : String(value);
  if (/[",\r\n]/.test(text)) {
    return `"${text.replace(/"/g, '""')}"`;
  }
  return text;
}

function firstIssueMessage(report) {
  const issues = [
    ...(Array.isArray(report?.issues) ? report.issues : []),
    ...(Array.isArray(report?.occurrences)
      ? report.occurrences.flatMap((item) => (Array.isArray(item?.issues) ? item.issues : []))
      : []),
  ];
  const errorIssue = issues.find((issue) => issue?.severity === "error");
  return errorIssue && typeof errorIssue.message === "string" ? errorIssue.message : "";
}

export function summaryRowFromReport(name, report, error = "") {
  const safeReport = report && typeof report === "object" ? report : null;
  const occurrences = safeReport && Array.isArray(safeReport.occurrences)
    ? safeReport.occurrences
    : [];
  const labels = occurrences
    .map((item) => item?.label?.Label)
    .filter((value) => typeof value === "string" && value.length > 0);
  const hasReportErrors = Boolean(
    safeReport && (safeReport.has_errors || Number(safeReport.error_count || 0) > 0),
  );
  const failed = Boolean(error) || !safeReport || hasReportErrors;
  return {
    file_name: String(name ?? ""),
    format: safeReport?.format ? String(safeReport.format) : "unknown",
    label: labels.join(";"),
    status: failed ? "error" : "ok",
    occurrences: safeReport ? Number(safeReport.occurrence_count || 0) : 0,
    error_count: safeReport ? Number(safeReport.error_count || 0) : (error ? 1 : 0),
    warning_count: safeReport ? Number(safeReport.warning_count || 0) : 0,
    error: String(error || (failed && safeReport ? firstIssueMessage(safeReport) : "")),
  };
}

export function summaryRowFromResult(entry) {
  if (!entry || typeof entry !== "object") {
    return summaryRowFromReport("", null, "Invalid batch entry.");
  }
  if (entry.status === "reading" || entry.status === "pending") {
    return {
      ...summaryRowFromReport(entry.file?.name ?? entry.name ?? "", null, ""),
      status: "reading",
      error_count: 0,
      error: "",
    };
  }
  return summaryRowFromReport(
    entry.file?.name ?? entry.name ?? "",
    entry.report ?? null,
    entry.error || "",
  );
}

export function rowsToCsv(rows) {
  const list = Array.isArray(rows) ? rows : [];
  const lines = [CSV_COLUMNS.map(csvEscapeField).join(",")];
  for (const row of list) {
    lines.push(CSV_COLUMNS.map((column) => csvEscapeField(row?.[column])).join(","));
  }
  return `${lines.join("\r\n")}\r\n`;
}

export function buildBatchSummary(rows, generatedAt = "") {
  const list = Array.isArray(rows) ? rows : [];
  const completed = list.filter((row) => row.status !== "reading");
  return {
    tool: "LabelTrace MBT Web Demo",
    generated_at: generatedAt,
    total: list.length,
    completed: completed.length,
    ok: completed.filter((row) => row.status === "ok").length,
    error: completed.filter((row) => row.status === "error").length,
    labelled: completed.filter((row) => row.label !== "").length,
    rows: list,
  };
}

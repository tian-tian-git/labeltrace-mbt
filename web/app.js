"use strict";

(() => {
  const MAX_FILE_SIZE = 64 * 1024 * 1024;
  const SUPPORTED_EXTENSION = /\.(png|jpe?g|webp|gif|tiff?)$/i;
  const HEX_DIGITS = "0123456789abcdef";
  const core = globalThis.LabelTraceCore;
  const state = { files: [], sequence: 0, output: null };
  let batchUtils = null;
  const batchUtilsReady = import("./batch_utils.mjs").then((module) => {
    batchUtils = module;
    renderFiles();
    return module;
  }).catch(() => null);

  const byId = (id) => document.getElementById(id);
  const elements = {
    coreStatus: byId("core-status"),
    dropZone: byId("drop-zone"),
    fileInput: byId("file-input"),
    fileList: byId("file-list"),
    emptyState: byId("empty-state"),
    fileTotal: byId("file-total"),
    clearFiles: byId("clear-files"),
    batchProgress: byId("batch-progress"),
    batchProgressText: byId("batch-progress-text"),
    exportJson: byId("export-json"),
    exportCsv: byId("export-csv"),
    batchTableBody: byId("batch-table-body"),
    batchSummary: byId("batch-summary"),
    role: byId("role"),
    roleHelp: byId("role-help"),
    writeForm: byId("write-form"),
    writeFile: byId("write-file"),
    writeButton: byId("write-button"),
    writeResult: byId("write-result"),
    visualKind: byId("visual-kind"),
    duration: byId("duration"),
    durationField: byId("duration-field"),
    shortestSide: byId("shortest-side"),
    minimumHeight: byId("minimum-height"),
    explicitForm: byId("explicit-form"),
    explicitResult: byId("explicit-result"),
  };

  function node(tag, className, text) {
    const element = document.createElement(tag);
    if (className) element.className = className;
    if (text !== undefined) element.textContent = String(text);
    return element;
  }

  function humanSize(size) {
    if (size < 1024) return `${size} B`;
    if (size < 1024 * 1024) return `${(size / 1024).toFixed(1)} KiB`;
    return `${(size / (1024 * 1024)).toFixed(2)} MiB`;
  }

  function bytesToHex(bytes) {
    let hex = "";
    for (const byte of bytes) {
      hex += HEX_DIGITS[byte >> 4] + HEX_DIGITS[byte & 15];
    }
    return hex;
  }

  function hexToBytes(hex) {
    if (typeof hex !== "string" || hex.length % 2 !== 0 || /[^0-9a-f]/i.test(hex)) {
      throw new Error("核心返回了无效的二进制编码。");
    }
    const bytes = new Uint8Array(hex.length / 2);
    for (let index = 0; index < bytes.length; index += 1) {
      bytes[index] = Number.parseInt(hex.slice(index * 2, index * 2 + 2), 16);
    }
    return bytes;
  }

  function callCore(method, ...args) {
    if (!core || typeof core[method] !== "function") {
      return { ok: false, error: "MoonBit 核心尚未就绪。" };
    }
    try {
      const result = JSON.parse(core[method](...args));
      if (!result || typeof result !== "object") {
        return { ok: false, error: "核心返回了无法识别的结果。" };
      }
      return result;
    } catch (error) {
      return { ok: false, error: error instanceof Error ? error.message : String(error) };
    }
  }

  function inspectEntry(entry) {
    if (!entry.hex) return;
    const result = callCore("inspect_hex", entry.hex, elements.role.value);
    entry.report = result.ok ? result.report : null;
    entry.error = result.ok ? "" : result.error;
    entry.status = result.ok ? "done" : "error";
  }

  async function addFiles(fileList) {
    const selected = Array.from(fileList);
    if (selected.length === 0) return;
    const additions = selected.map((file) => {
      const entry = {
        id: ++state.sequence,
        file,
        status: "reading",
        hex: "",
        report: null,
        error: "",
        open: true,
      };
      if (!SUPPORTED_EXTENSION.test(file.name)) {
        entry.status = "error";
        entry.error = "不支持的扩展名；请选择 PNG、JPEG、WebP、GIF 或 TIFF。";
      } else if (file.size > MAX_FILE_SIZE) {
        entry.status = "error";
        entry.error = "文件超过 64 MiB 的本地演示上限。";
      }
      state.files.push(entry);
      return entry;
    });
    renderFiles();
    for (const entry of additions) {
      if (entry.status !== "error") {
        try {
          entry.bytes = new Uint8Array(await entry.file.arrayBuffer());
          entry.hex = bytesToHex(entry.bytes);
          inspectEntry(entry);
        } catch (error) {
          entry.status = "error";
          entry.error = error instanceof Error ? error.message : String(error);
        }
      }
      renderFiles();
      await new Promise((resolve) => setTimeout(resolve, 0));
    }
  }

  function metric(label, value, tone = "") {
    const wrapper = node("div", "metric");
    wrapper.append(node("small", "", label), node("strong", tone, value));
    return wrapper;
  }

  function labelTable(label) {
    const table = node("table", "field-table");
    const body = node("tbody");
    const fields = [
      ["Label", "生成合成类别"],
      ["ContentProducer", "内容生成服务提供者"],
      ["ProduceID", "内容编号"],
      ["ReservedCode1", "预留字段 1"],
      ["ContentPropagator", "内容传播服务提供者"],
      ["PropagateID", "传播内容编号"],
      ["ReservedCode2", "预留字段 2"],
    ];
    for (const [key, chinese] of fields) {
      const row = node("tr");
      row.append(node("th", "", `${key} · ${chinese}`));
      row.append(node("td", "", label && label[key] !== undefined ? label[key] : "—"));
      body.append(row);
    }
    table.append(body);
    return table;
  }

  function issueItem(issue) {
    const item = node("li", `issue ${issue.severity || "info"}`);
    const head = node("div", "issue-head");
    const severityNames = { error: "Error / 错误", warning: "Warning / 警告", info: "Info / 信息" };
    head.append(node("span", "severity-badge", severityNames[issue.severity] || "Info / 信息"));
    head.append(node("span", "clause-badge", issue.clause || "LabelTrace"));
    item.append(head, node("div", "", issue.message || "未提供问题描述。"));
    if (issue.location) item.append(node("small", "issue-location", `位置：${issue.location}`));
    return item;
  }

  function renderIssues(issues, emptyText = "未发现规则问题。") {
    const groups = node("div", "issue-groups");
    if (!issues || issues.length === 0) {
      groups.append(node("div", "no-issues", emptyText));
      return groups;
    }
    const definitions = [
      ["error", "Error / 错误"],
      ["warning", "Warning / 警告"],
      ["info", "Info / 信息"],
    ];
    for (const [severity, title] of definitions) {
      const matching = issues.filter((issue) => issue.severity === severity);
      if (matching.length === 0) continue;
      const section = node("section", "issue-group");
      section.append(node("h4", "", `${title} · ${matching.length}`));
      const list = node("ul", "issue-list");
      for (const issue of matching) list.append(issueItem(issue));
      section.append(list);
      groups.append(section);
    }
    return groups;
  }

  function allReportIssues(report) {
    const issues = [...(report.issues || [])];
    for (const occurrence of report.occurrences || []) {
      issues.push(...(occurrence.issues || []));
    }
    return issues;
  }

  function occurrenceView(occurrence, index) {
    const article = node("article", "occurrence");
    article.append(node("h4", "", `标识载体 ${index + 1} · ${occurrence.profile || "Unknown"}`));
    article.append(node(
      "p",
      "occurrence-meta",
      `${occurrence.encoding || "未知编码"} · ${occurrence.location || "未知位置"}${occurrence.needs_decompression ? " · 需要解压" : ""}`,
    ));
    if (occurrence.label) article.append(labelTable(occurrence.label));
    else article.append(node("p", "file-error", "已发现候选载体，但未能恢复七字段。"));
    return article;
  }

  function reportView(report) {
    const fragment = document.createDocumentFragment();
    const summary = node("div", "report-summary");
    summary.append(
      metric("识别格式", String(report.format || "unknown").toUpperCase()),
      metric("隐式标识份数", report.occurrence_count ?? 0),
      metric("是否恰一份", report.unique ? "是" : "否", report.unique ? "good" : "bad"),
      metric("Error", report.error_count ?? 0, report.error_count ? "bad" : "good"),
      metric("Warning", report.warning_count ?? 0, report.warning_count ? "bad" : "good"),
    );
    fragment.append(summary);
    for (const [index, occurrence] of (report.occurrences || []).entries()) {
      fragment.append(occurrenceView(occurrence, index));
    }
    fragment.append(renderIssues(allReportIssues(report), "未发现 Error、Warning 或 Info 问题。"));
    return fragment;
  }

  function fileCard(entry, index) {
    const card = node("details", "file-card");
    card.open = entry.open;
    card.addEventListener("toggle", () => { entry.open = card.open; });
    const summary = node("summary");
    const number = node("span", "file-number", String(index + 1).padStart(2, "0"));
    const title = node("div", "file-title");
    title.append(node("strong", "", entry.file.name));
    const statusText = entry.status === "reading" ? "正在本地读取与解析…" : entry.error || "已完成本地检查";
    title.append(node("small", "", `${humanSize(entry.file.size)} · ${statusText}`));
    const detectedFormat = entry.report?.format || entry.file.name.split(".").pop();
    summary.append(number, title, node("span", "format-badge", detectedFormat));
    card.append(summary);
    if (entry.report || entry.error) {
      const body = node("div", "file-body");
      if (entry.report) body.append(reportView(entry.report));
      if (entry.error) body.append(node("p", "file-error", entry.error));
      card.append(body);
    }
    return card;
  }

  function syncWriteOptions() {
    const selected = elements.writeFile.value;
    elements.writeFile.replaceChildren();
    const readable = state.files.filter((entry) => entry.hex);
    if (readable.length === 0) {
      elements.writeFile.append(new Option("请先添加文件", ""));
      elements.writeButton.disabled = true;
      return;
    }
    for (const entry of readable) {
      const format = entry.report?.format || "待识别";
      elements.writeFile.append(new Option(`${entry.file.name} · ${String(format).toUpperCase()}`, String(entry.id)));
    }
    if (readable.some((entry) => String(entry.id) === selected)) elements.writeFile.value = selected;
    elements.writeButton.disabled = !core;
  }

  function renderBatchPanel() {
    const rows = batchUtils
      ? state.files.map((entry) => batchUtils.summaryRowFromResult(entry))
      : state.files.map((entry) => ({
        file_name: entry.file.name,
        format: entry.report?.format || "unknown",
        label: "",
        status: entry.status === "reading" ? "reading" : (entry.error ? "error" : "ok"),
        error: entry.error,
      }));
    const total = rows.length;
    const completed = rows.filter((row) => row.status !== "reading").length;
    const percent = total > 0 ? Math.round((completed / total) * 100) : 0;
    elements.batchProgress.value = percent;
    elements.batchProgress.textContent = `${percent}%`;
    elements.batchProgressText.textContent = total === 0
      ? "尚未添加待检查文件"
      : `本地检查进度：${completed} / ${total} 份（${percent}%）`;
    elements.exportJson.disabled = total === 0;
    elements.exportCsv.disabled = total === 0;

    const bodyRows = rows.map((row) => {
      const tr = node("tr");
      tr.append(node("td", "", row.file_name));
      tr.append(node("td", "", String(row.format || "unknown").toUpperCase()));
      tr.append(node("td", "batch-label", row.label || "—"));
      const statusCell = node("td");
      const labels = { ok: "正常", error: "异常", reading: "检查中…" };
      statusCell.append(node("span", `batch-status ${row.status}`, labels[row.status] || row.status));
      if (row.error && row.status === "error") {
        statusCell.append(node("small", "batch-error-note", row.error));
      }
      tr.append(statusCell);
      return tr;
    });
    elements.batchTableBody.replaceChildren(...bodyRows);
    const labelled = rows.filter((row) => row.label).length;
    const errors = rows.filter((row) => row.status === "error").length;
    elements.batchSummary.textContent = total === 0
      ? "所有文件仅在浏览器本地读取与解析，汇总通过 Blob 本地下载，不上传任何图片。"
      : `共 ${total} 份：已完成 ${completed} 份，含 Label ${labelled} 份，异常 ${errors} 份。详细七字段与条款诊断见下方卡片。`;
  }

  function downloadBlobContent(content, name, mime) {
    const url = URL.createObjectURL(new Blob([content], { type: mime }));
    const anchor = node("a");
    anchor.href = url;
    anchor.download = name;
    document.body.append(anchor);
    anchor.click();
    anchor.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  async function handleExportJson() {
    const utils = batchUtils || (await batchUtilsReady);
    if (!utils || state.files.length === 0) return;
    const rows = state.files.map((entry) => utils.summaryRowFromResult(entry));
    const summary = utils.buildBatchSummary(rows);
    downloadBlobContent(
      JSON.stringify(summary, null, 2),
      "labeltrace-batch-summary.json",
      "application/json;charset=utf-8",
    );
  }

  async function handleExportCsv() {
    const utils = batchUtils || (await batchUtilsReady);
    if (!utils || state.files.length === 0) return;
    const rows = state.files.map((entry) => utils.summaryRowFromResult(entry));
    downloadBlobContent(
      `\uFEFF${utils.rowsToCsv(rows)}`,
      "labeltrace-batch-summary.csv",
      "text/csv;charset=utf-8",
    );
  }

  function renderFiles() {
    elements.fileList.replaceChildren(...state.files.map(fileCard));
    elements.fileTotal.textContent = String(state.files.length);
    elements.emptyState.hidden = state.files.length > 0;
    elements.clearFiles.disabled = state.files.length === 0;
    renderBatchPanel();
    syncWriteOptions();
  }

  function outputName(original) {
    const dot = original.lastIndexOf(".");
    return dot > 0
      ? `${original.slice(0, dot)}-labelled${original.slice(dot)}`
      : `${original}-labelled`;
  }

  function downloadOutput() {
    if (!state.output) return;
    const url = URL.createObjectURL(new Blob([state.output.bytes], { type: state.output.mime }));
    const anchor = node("a");
    anchor.href = url;
    anchor.download = state.output.name;
    document.body.append(anchor);
    anchor.click();
    anchor.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  function showWriteResult(result, entry) {
    elements.writeResult.hidden = false;
    elements.writeResult.className = `write-result ${result.ok ? "success" : "failure"}`;
    elements.writeResult.replaceChildren();
    const line = node("div", "result-line");
    line.append(node("h3", "", result.ok ? "写入与回读验证完成" : "未写入文件"));
    if (result.ok) {
      const download = node("button", "download-button", "下载处理后文件 ↓");
      download.type = "button";
      download.addEventListener("click", downloadOutput);
      line.append(download);
    }
    elements.writeResult.append(line);
    if (!result.ok) {
      elements.writeResult.append(node("p", "result-detail", result.error || "核心未返回错误详情。"));
      return;
    }
    const report = result.report;
    const details = report
      ? `${outputName(entry.file.name)} · ${report.occurrence_count} 份标识 · ${report.error_count} Error · ${report.warning_count} Warning。处理后文件已重新解析，七字段与唯一性如下。`
      : "处理完成。";
    elements.writeResult.append(node("p", "result-detail", details));
    if (report) elements.writeResult.append(reportView(report));
  }

  function handleWrite(event) {
    event.preventDefault();
    const entry = state.files.find((item) => String(item.id) === elements.writeFile.value);
    if (!entry?.hex) {
      showWriteResult({ ok: false, error: "请选择已成功读取的文件。" }, entry || { file: { name: "" } });
      return;
    }
    elements.writeButton.disabled = true;
    const result = callCore(
      "write_hex",
      entry.hex,
      byId("producer").value,
      byId("produce-id").value,
      byId("label-kind").value,
      byId("propagator").value,
      byId("propagate-id").value,
      byId("dedupe").checked,
    );
    if (result.ok) {
      try {
        state.output = {
          bytes: hexToBytes(result.hex),
          name: outputName(entry.file.name),
          mime: entry.file.type || "application/octet-stream",
        };
      } catch (error) {
        result.ok = false;
        result.error = error instanceof Error ? error.message : String(error);
      }
    }
    showWriteResult(result, entry);
    elements.writeButton.disabled = false;
  }

  function updateMinimumHeight() {
    const shortest = Number(elements.shortestSide.value);
    const minimum = Number.isFinite(shortest) && shortest > 0 ? shortest * 0.05 : 0;
    elements.minimumHeight.textContent = `${Number(minimum.toFixed(4))} px`;
  }

  function updateVisualKind() {
    const video = elements.visualKind.value === "video";
    elements.duration.disabled = !video;
    elements.durationField.style.opacity = video ? "1" : ".58";
  }

  function handleExplicit(event) {
    event.preventDefault();
    const parameters = {
      text: byId("explicit-text").value,
      kind: elements.visualKind.value,
      text_kind: byId("text-kind").value,
      placement: byId("placement").value,
      edge_or_corner: byId("edge-or-corner").value,
      glyph_height_px: Number(byId("glyph-height").value),
      shortest_side_px: Number(elements.shortestSide.value),
      duration_s: elements.duration.disabled ? null : Number(elements.duration.value),
    };
    const result = callCore("explicit_check_json", JSON.stringify(parameters));
    elements.explicitResult.replaceChildren();
    if (!result.ok) {
      elements.explicitResult.append(node("p", "file-error", result.error || "检查失败。"));
    } else if (result.issues.length === 0) {
      const passed = node("div", "pass-card");
      passed.append(node("strong", "", "未发现显式标识规则问题"), node("span", "", "文案、位置、字高与视频时长参数均通过当前静态辅助检查。"));
      elements.explicitResult.append(passed);
    } else {
      elements.explicitResult.append(renderIssues(result.issues));
    }
  }

  function bindEvents() {
    elements.dropZone.addEventListener("click", () => elements.fileInput.click());
    elements.dropZone.addEventListener("keydown", (event) => {
      if (event.key === "Enter" || event.key === " ") {
        event.preventDefault();
        elements.fileInput.click();
      }
    });
    elements.fileInput.addEventListener("change", () => {
      addFiles(elements.fileInput.files);
      elements.fileInput.value = "";
    });
    for (const eventName of ["dragenter", "dragover"]) {
      elements.dropZone.addEventListener(eventName, (event) => {
        event.preventDefault();
        elements.dropZone.classList.add("dragging");
      });
    }
    for (const eventName of ["dragleave", "drop"]) {
      elements.dropZone.addEventListener(eventName, (event) => {
        event.preventDefault();
        elements.dropZone.classList.remove("dragging");
      });
    }
    elements.dropZone.addEventListener("drop", (event) => addFiles(event.dataTransfer.files));
    elements.clearFiles.addEventListener("click", () => {
      state.files = [];
      state.output = null;
      elements.writeResult.hidden = true;
      renderFiles();
    });
    elements.role.addEventListener("change", () => {
      elements.roleHelp.textContent = elements.role.value === "producer"
        ? "首次写入会检查传播者字段与生成者字段的一致性。"
        : "传播场景要求传播者与传播内容编号非空，不执行首次写入相等性检查。";
      for (const entry of state.files) inspectEntry(entry);
      renderFiles();
    });
    elements.exportJson.addEventListener("click", handleExportJson);
    elements.exportCsv.addEventListener("click", handleExportCsv);
    elements.writeForm.addEventListener("submit", handleWrite);
    elements.shortestSide.addEventListener("input", updateMinimumHeight);
    elements.visualKind.addEventListener("change", updateVisualKind);
    elements.explicitForm.addEventListener("submit", handleExplicit);
  }

  bindEvents();
  updateMinimumHeight();
  updateVisualKind();
  renderFiles();
  if (core) {
    elements.coreStatus.textContent = "MoonBit 核心已就绪 · 解析、校验与写入全部在当前页面内完成";
    elements.coreStatus.classList.add("ready");
  } else {
    elements.coreStatus.textContent = "核心载入失败：请确认 labeltrace-core.js 与页面位于同一目录，然后重新打开。";
    elements.coreStatus.classList.add("failed");
    elements.dropZone.setAttribute("aria-disabled", "true");
  }
})();

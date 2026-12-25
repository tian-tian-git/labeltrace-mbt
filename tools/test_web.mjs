#!/usr/bin/env node
// Offline smoke and contract tests for the browser demo (no npm dependencies).
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const toolsDirectory = dirname(fileURLToPath(import.meta.url));
const root = resolve(toolsDirectory, "..");
const webDirectory = join(root, "web");
const bundlePath = join(webDirectory, "labeltrace-core.js");

if (!existsSync(bundlePath)) {
  console.error("Missing web/labeltrace-core.js; run `node tools/build_web.mjs` first.");
  process.exit(1);
}

let passed = 0;
function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
}

const html = readFileSync(join(webDirectory, "index.html"), "utf8");
const css = readFileSync(join(webDirectory, "style.css"), "utf8");
const appSource = readFileSync(join(webDirectory, "app.js"), "utf8");
const coreSource = readFileSync(bundlePath, "utf8");

// Static page contract: offline-only, required elements and exact compliance notice.
check(html.includes('content="default-src \'self\';'), "index.html declares a restrictive CSP");
check(html.includes("connect-src 'none'"), "CSP blocks all network connections");
check(html.includes("labeltrace-core.js") && html.includes("app.js"), "index.html loads core bundle and app script");
check(html.includes('href="style.css"') && css.length > 1000, "stylesheet is linked and non-empty");
check(!/<script[^>]+src="https?:/i.test(html), "no external script URLs");
check(
  html.includes("本工具在本地浏览器运行，不上传文件；依据 GB 45438—2025 与 TC260 实践指南提供辅助检查，不构成执法认证结论。切勿删除或隐匿法定 AI 标识。"),
  "exact required Chinese compliance footer is present",
);
for (const forbidden of ["fetch(", "XMLHttpRequest", "sendBeacon(", "require("]) {
  check(!appSource.includes(forbidden), `app.js contains no network/module call ${forbidden}`);
}
const ids = new Set([...html.matchAll(/\bid="([^"]+)"/g)].map((match) => match[1]));
const referencedIds = [...appSource.matchAll(/\bbyId\("([^"]+)"\)/g)].map((match) => match[1]);
check(referencedIds.length >= 15, "app.js references expected DOM elements");
for (const id of referencedIds) {
  check(ids.has(id), `index.html contains element id="${id}" referenced by app.js`);
}
new vm.Script(appSource, { filename: "app.js" });
passed += 1;

// Execute the real MoonBit JS bundle in an isolated browser-like global scope.
const sandbox = { TextEncoder, TextDecoder };
vm.createContext(sandbox);
vm.runInContext(coreSource, sandbox, { filename: "labeltrace-core.js" });
const core = sandbox.LabelTraceCore;
check(core && typeof core === "object", "LabelTraceCore global is registered");
check(Object.isFrozen(core), "LabelTraceCore API object is frozen");
for (const method of ["inspect_hex", "write_hex", "explicit_check_json"]) {
  check(typeof core[method] === "function", `LabelTraceCore.${method} is a function`);
}

function moonCommand(environment) {
  const name = process.platform === "win32" ? "moon.exe" : "moon";
  if (environment.MOON_HOME) {
    return { executable: join(environment.MOON_HOME, "bin", name), environment };
  }
  return { executable: name, environment };
}

// Generate authentic fixtures through the real CLI demo generator.
const tempDirectory = mkdtempSync(join(tmpdir(), "labeltrace-web-test-"));
try {
  const environment = { ...process.env };
  if (environment.MOON_HOME) {
    const pathKey = Object.keys(environment).find((key) => key.toLowerCase() === "path") ?? "PATH";
    environment[pathKey] = `${join(environment.MOON_HOME, "bin")}${delimiter}${environment[pathKey] ?? ""}`;
  }
  const moon = moonCommand(environment);
  const demo = spawnSync(moon.executable, ["run", "--target", "js", "cmd/main", "--", "demo", tempDirectory], {
    cwd: root,
    env: moon.environment,
    encoding: "utf8",
  });
  if (demo.error) throw demo.error;
  assert.equal(demo.status, 0, `demo fixture generation failed:\n${demo.stdout}\n${demo.stderr}`);
  passed += 1;

  const toHex = (name) => readFileSync(join(tempDirectory, name)).toString("hex");
  const fromHex = (hex) => Buffer.from(hex, "hex");

  const clean = JSON.parse(core.inspect_hex(toHex("clean.png"), "producer"));
  check(clean.ok && clean.report.format === "png", "clean PNG inspected as PNG");
  check(clean.report.occurrence_count === 0 && clean.report.error_count === 0, "clean PNG has 0 labels and 0 errors");

  const labelled = JSON.parse(core.inspect_hex(toHex("labelled.png"), "producer"));
  check(labelled.ok && labelled.report.unique && labelled.report.occurrence_count === 1, "labelled PNG has exactly one unique label");
  check(labelled.report.occurrences[0].label.ContentProducer === "DEMO-PRODUCER", "parsed producer field matches fixture");

  const duplicate = JSON.parse(core.inspect_hex(toHex("duplicate.png"), "producer"));
  check(duplicate.ok && duplicate.report.occurrence_count === 2 && !duplicate.report.unique, "duplicate PNG reports 2 occurrences and unique=false");
  check(duplicate.report.error_count >= 1 && duplicate.report.has_errors, "duplicate PNG triggers §6.1(c) error diagnostics");
  const duplicateClauses = JSON.stringify(duplicate.report.issues) + JSON.stringify(duplicate.report.occurrences.map((item) => item.issues));
  check(duplicateClauses.includes("6.1"), "duplicate diagnostic cites GB 45438-2025 clause 6.1");

  const jpeg = JSON.parse(core.inspect_hex(toHex("other-metadata.jpeg"), "producer"));
  check(jpeg.ok && jpeg.report.format === "jpeg" && jpeg.report.occurrence_count === 1, "JPEG with extra metadata inspected cleanly");

  check(!JSON.parse(core.inspect_hex("zzzz", "producer")).ok, "invalid hex input is rejected as structured error");
  check(!JSON.parse(core.inspect_hex(toHex("clean.png"), "bogus-role")).ok, "invalid role is rejected as structured error");

  const written = JSON.parse(core.write_hex(toHex("clean.png"), "WEB-PRODUCER", "WEB-ID-42", "2", "", "", false));
  check(written.ok && written.report.occurrence_count === 1 && !written.report.has_errors, "write_hex adds one compliant label and re-verifies output");
  check(written.report.occurrences[0].label.Label === "2", "written Label value round-trips as '2'");
  check(written.report.occurrences[0].label.ContentPropagator === "WEB-PRODUCER", "empty propagator defaults to producer");
  const writtenBytes = fromHex(written.hex);
  check(writtenBytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])), "written PNG signature intact");
  check(writtenBytes.subarray(writtenBytes.length - 12).toString("latin1").includes("IEND"), "written PNG ends with IEND chunk");

  const refused = JSON.parse(core.write_hex(toHex("duplicate.png"), "WEB-PRODUCER", "WEB-ID-42", "1", "", "", false));
  check(!refused.ok && /dedupe/i.test(refused.error), "duplicate input is refused without explicit dedupe");
  const deduped = JSON.parse(core.write_hex(toHex("duplicate.png"), "WEB-PRODUCER", "WEB-ID-42", "1", "", "", true));
  check(deduped.ok && deduped.report.occurrence_count === 1 && deduped.report.unique, "explicit dedupe consolidates duplicate to exactly one label");

  const jpegWritten = JSON.parse(core.write_hex(toHex("other-metadata.jpeg"), "WEB-PRODUCER", "WEB-ID-9", "1", "WEB-PROP", "WEB-PID-9", false));
  check(jpegWritten.ok && jpegWritten.report.occurrence_count === 1, "JPEG XMP write succeeds and verifies one occurrence");
  const jpegBytes = fromHex(jpegWritten.hex);
  check(jpegBytes[0] === 0xff && jpegBytes[1] === 0xd8, "written JPEG keeps SOI marker");
  check(jpegBytes.includes(Buffer.from("dc:title")) || jpegBytes.includes(Buffer.from("xmp:CreatorTool")), "written JPEG retains non-AIGC XMP fields");

  const gifFixture = Buffer.concat([
    Buffer.from("GIF89a"),
    Buffer.from("01000100000000", "hex"),
    Buffer.from("2c0000000001000100000200", "hex"),
    Buffer.from([0x3b]),
  ]);
  const gifWritten = JSON.parse(core.write_hex(gifFixture.toString("hex"), "WEB-GIF", "GIF-ID-1", "1", "", "", false));
  check(gifWritten.ok && gifWritten.report.occurrence_count === 1, "GIF write_hex adds one readable XMP label");
  const gifRewritten = JSON.parse(core.write_hex(gifWritten.hex, "WEB-GIF", "GIF-ID-2", "1", "", "", false));
  check(gifRewritten.ok && gifRewritten.report.occurrence_count === 1 && gifRewritten.report.occurrences[0].label.ProduceID === "GIF-ID-2", "GIF repeated write_hex updates in place to one label");
  const gifOutput = fromHex(gifRewritten.hex);
  check(gifOutput[gifOutput.length - 1] === 0x3b && gifOutput.indexOf(Buffer.from("XMP DataXMP")) === gifOutput.lastIndexOf(Buffer.from("XMP DataXMP")), "written GIF keeps 0x3B trailer and one physical XMP extension");

  const baseExplicit = {
    text: "AI生成",
    kind: "image",
    text_kind: "text",
    placement: "start",
    edge_or_corner: "corner",
    shortest_side_px: 1080,
  };
  const smallGlyph = JSON.parse(core.explicit_check_json(JSON.stringify({ ...baseExplicit, glyph_height_px: 53.99 })));
  check(smallGlyph.ok && smallGlyph.issues.some((item) => item.clause.includes("5.2")), "53.99px glyph height is rejected");
  const exactGlyph = JSON.parse(core.explicit_check_json(JSON.stringify({ ...baseExplicit, glyph_height_px: 54.0 })));
  check(exactGlyph.ok && exactGlyph.issues.length === 0, "54.00px glyph height passes for 1080 shortest side");

  const videoBase = { ...baseExplicit, kind: "video", glyph_height_px: 54, placement: "start" };
  const shortVideo = JSON.parse(core.explicit_check_json(JSON.stringify({ ...videoBase, duration_s: 1.99 })));
  check(shortVideo.ok && shortVideo.issues.some((item) => item.message.includes("2.0 seconds")), "video duration 1.99s is rejected");
  const validVideo = JSON.parse(core.explicit_check_json(JSON.stringify({ ...videoBase, duration_s: 2.0 })));
  check(validVideo.ok && validVideo.issues.length === 0, "video duration 2.00s passes");
} finally {
  rmSync(tempDirectory, { recursive: true, force: true });
}

console.log(`Web demo tests passed: ${passed} assertions.`);

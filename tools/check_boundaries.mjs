#!/usr/bin/env node
// Structural checks for the statutory label-preservation and packaging boundaries.
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const failures = [];

function assert(condition, message) {
  if (!condition) failures.push(message);
}

function collectMoonbitFiles(directory) {
  const output = [];
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    if ([".git", "_build", "node_modules", ".mooncakes", ".moonagent"].includes(entry.name)) continue;
    const full = join(directory, entry.name);
    if (entry.isDirectory()) output.push(...collectMoonbitFiles(full));
    else if (entry.isFile() && entry.name.endsWith(".mbt")) output.push(full);
  }
  return output;
}

// Forbidden identifiers for label removal/stripping/concealment APIs.
const forbiddenIdentifier = /\b(strip_label|strip_aigc|remove_label|remove_aigc|clean_metadata|erase_label|wipe_label|hide_label|delete_label|purge_metadata)\b/i;
const forbiddenPubName = /\b(pub\s+(?:all\s+)?fn|fn)\s+(?:[A-Za-z0-9_]+::)?(?:strip|remove_aigc|remove_label|clean_metadata|erase_label|wipe_label|hide_label|delete_label)/i;
const forbiddenEnumVariant = /\b(StripLabel|RemoveLabel|RemoveAigc|StripAigc|CleanMetadata|HideLabel)\b/;

const mbtFiles = collectMoonbitFiles(root);
assert(mbtFiles.length > 10, "expected to find project MoonBit source files");

let publicFunctions = 0;
for (const file of mbtFiles) {
  const rel = relative(root, file).replaceAll("\\", "/");
  const text = readFileSync(file, "utf8");
  assert(!forbiddenIdentifier.test(text), `${rel} contains a forbidden label-removal API identifier`);
  assert(!forbiddenEnumVariant.test(text), `${rel} declares a forbidden CLI/enum variant for label removal`);
  const matches = text.match(new RegExp(forbiddenPubName, "gi")) ?? [];
  assert(matches.length === 0, `${rel} declares a forbidden removal function: ${matches.join(", ")}`);
  publicFunctions += (text.match(/^pub fn /gm) ?? []).length;
}
assert(publicFunctions >= 20, "expected a public library API surface to check");

const readme = readFileSync(join(root, "README.md"), "utf8");
assert(!forbiddenIdentifier.test(readme), "README.md must not name or document label-removal APIs");
assert(!/(--remove|--strip|--clean-metadata)/i.test(readme), "README.md must not document removal flags");
assert(readme.includes("AI 辅助开发披露"), "README.md discloses AI-assisted development");
assert(readme.includes("第十条"), "README.md explains the Article 10 design boundary");
assert(readme.includes("docs/architecture.svg"), "README.md embeds docs/architecture.svg");
assert(readme.includes("docs/architecture.svg") && existsSync(join(root, "docs", "architecture.svg")), "architecture diagram SVG exists");
assert(readme.includes("Apache-2.0") || readme.includes("Apache License 2.0"), "README.md states Apache-2.0 license");

const moonMod = readFileSync(join(root, "moon.mod"), "utf8");
assert(moonMod.includes('repository = "https://github.com/tian-tian-git/labeltrace-mbt"'), "moon.mod repository matches GitHub URL");

const ci = readFileSync(join(root, ".github", "workflows", "ci.yml"), "utf8");
for (const required of ["--target js", "--target wasm-gc", "--target native"]) {
  assert(ci.includes(required), `ci.yml references ${required}`);
}
assert(/startsWith\(github\.ref, 'refs\/tags\/v'\)/.test(ci), "ci.yml release job is gated on v* tags");

if (failures.length > 0) {
  console.error("Boundary checks failed:");
  for (const failure of failures) console.error(`  - ${failure}`);
  process.exit(1);
}

console.log(`Boundary checks passed: ${mbtFiles.length} MoonBit files, ${publicFunctions} public functions, README/moon.mod/CI contracts OK.`);

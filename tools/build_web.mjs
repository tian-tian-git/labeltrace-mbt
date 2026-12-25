#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  statSync,
} from "node:fs";
import { delimiter, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const toolsDirectory = dirname(fileURLToPath(import.meta.url));
const root = resolve(toolsDirectory, "..");
const output = join(root, "web", "labeltrace-core.js");
const environment = { ...process.env };

if (environment.MOON_HOME) {
  const moonBin = join(environment.MOON_HOME, "bin");
  const pathKey = Object.keys(environment).find(
    (key) => key.toLowerCase() === "path",
  ) ?? "PATH";
  environment[pathKey] = `${moonBin}${delimiter}${environment[pathKey] ?? ""}`;
}

const moonCommand = process.platform === "win32" ? "moon.exe" : "moon";
const build = spawnSync(
  moonCommand,
  ["build", "--target", "js", "--release", "web/core"],
  { cwd: root, env: environment, stdio: "inherit" },
);

if (build.error) {
  throw new Error(
    `无法启动 MoonBit 工具链：${build.error.message}。请设置 MOON_HOME 或将 moon 加入 PATH。`,
  );
}
if (build.status !== 0) {
  process.exit(build.status ?? 1);
}

const artifactDirectory = join(
  root,
  "_build",
  "js",
  "release",
  "build",
  "web",
  "core",
);

function javascriptFiles(directory) {
  if (!existsSync(directory)) return [];
  const files = [];
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const path = join(directory, entry.name);
    if (entry.isDirectory()) files.push(...javascriptFiles(path));
    else if (entry.isFile() && entry.name.endsWith(".js")) files.push(path);
  }
  return files;
}

const candidates = javascriptFiles(artifactDirectory).sort((left, right) => {
  if (left.endsWith("core.js")) return -1;
  if (right.endsWith("core.js")) return 1;
  return statSync(right).mtimeMs - statSync(left).mtimeMs;
});

if (candidates.length === 0) {
  throw new Error(`构建成功但未在 ${artifactDirectory} 找到 JavaScript 产物。`);
}

mkdirSync(dirname(output), { recursive: true });
copyFileSync(candidates[0], output);
const bytes = statSync(output).size;
console.log(`Web 核心：${output}`);
console.log(`产物大小：${bytes.toLocaleString("en-US")} bytes (${(bytes / 1024).toFixed(1)} KiB)`);

# LabelTrace MBT

> **100% native MoonBit** implicit AIGC metadata label inspection, validation, minimal XMP labeling, and batch auditing toolkit for **GB 45438—2025** and **TC260-PG-20259A** (`图片文件元数据隐式标识`).

**Version / 当前版本：0.1.8** · **License / 许可证：Apache-2.0** · [GitHub Repository / 仓库](https://github.com/tian-tian-git/labeltrace-mbt) · [mooncakes.io Package](https://mooncakes.io/docs/tian-tian-git/labeltrace-mbt)

- [English documentation](#english) · [中文详细文档（见下方）](#中文详细文档)
- **Toolchain requirement / 工具链要求**：`moonc >= 1.0.0-rc3`（本项目实测 `moonc v1.0.0-rc3+59b6157b9`）。核心引擎 **100% 由 `.mbt` MoonBit 源码实现**。

## English

LabelTrace MBT implements its entire core engine — the seven-field model, a recursive-descent JSON parser/serializer, an XMP minimal-range updater, PNG/JPEG/WebP/GIF/TIFF container readers and writers, CRC-32, Adler-32, a pure MoonBit zlib/DEFLATE inflator, FIPS 180-4 SHA-256, compliance validators, and SARIF 2.1.0 / JSON / HTML report generators — in **native MoonBit with zero third-party MoonBit module dependencies** (only `moonbitlang/core`). The core engine is **100% written in `.mbt` MoonBit source files**: JavaScript under `web/` is limited to the demo page glue (`app.js`) and the committed artifact (`labeltrace-core.js`) emitted by the official MoonBit JS compiler from `web/core/*.mbt`.

- **Compilation targets**: the core library and all portable tests build and run on both **`js`** and **`wasm-gc`** (`moon test --target js` and `moon test --target wasm-gc`). The CLI file I/O layer supports **Node.js (`js`)** and **native**, while the `wasm-gc` CLI stub points users to the library API.
- **Shared core across interfaces**: the pure MoonBit library package at the repository root is shared by both the **CLI** (`cmd/main`) and the **offline browser Web Demo** (`web/` uses the pre-generated MoonBit JS bundle `web/labeltrace-core.js` built from `web/core`). Files processed in the browser stay local and are never uploaded (`connect-src 'none'` CSP).
- **Standards fidelity**: handles the GB 45438—2025 Annex E **outer** JSON (`{"AIGC":{...}}`) and the TC260 XMP **inner** seven-field JSON (`{"Label":...}`), supports both element and attribute forms of `TC260:AIGC`, and resolves arbitrary XML prefixes bound to `http://www.tc260.org.cn/ns/AIGC/1.0/` within their namespace scope (including `ns0:AIGC` emitted by generic XML serializers).
- **Visual overview**: the architecture diagram below shows how the shared MoonBit core serves the pure library API, CLI, and offline Web Demo.

![LabelTrace MBT architecture](https://raw.githubusercontent.com/tian-tian-git/labeltrace-mbt/main/docs/architecture.svg)

### Installation

Prerequisites: MoonBit toolchain with **`moonc >= 1.0.0-rc3`** (verified locally with `moonc v1.0.0-rc3+59b6157b9`), plus Node.js 20+ for the JS-target CLI and Web tests. A C compiler (`cc`/`gcc`/`clang`) is only required when building or testing `--target native`.

**Option A — Add as a mooncakes.io library dependency** (package name matches `moon.mod` `name = "tian-tian-git/labeltrace-mbt"`):

```bash
moon add tian-tian-git/labeltrace-mbt
```

Or manually declare `"tian-tian-git/labeltrace-mbt@0.1.8"` in your consumer `moon.mod` `import` table, then import the root package in your consumer package's `moon.pkg` (alias `@lib` used below):

```text
import {
  "tian-tian-git/labeltrace-mbt" @lib,
}
```

**Option B — Build the CLI from source** (`git clone` → `cd` → build):

```bash
git clone https://github.com/tian-tian-git/labeltrace-mbt.git
cd labeltrace-mbt

# JS/Node.js CLI build (verified end-to-end locally on Windows with no C compiler):
moon build --target js --release cmd/main
node _build/js/release/build/cmd/main/main.js version
# Expected output: LabelTrace MBT 0.1.8

# Native CLI build (requires an installed C compiler/linker; runs in Ubuntu CI with gcc):
moon build --target native --release cmd/main
# Binary path: _build/native/release/build/cmd/main/main (or main.exe on Windows)
```

> Native build note: `moon build --target native --release cmd/main` requires a system C compiler/linker. On the Windows audit machine no `cc`/`gcc`/`clang` is installed, so native linking reports `no system C compiler found`; therefore the **verified local build command** on a clean machine without C tools is the `moon build --target js --release cmd/main` (or `moon build --target js`) path above. Native tests and native release CLI builds run on GitHub `ubuntu-latest` (which ships gcc).

**Minimal library usage snippet** (the exact same logic is compiled and executed in `readme_quickstart_test.mbt` via `moon test`, and `@lib` examples run in `examples/`):

```moonbit nocheck
///|
fn main {
  let label = @lib.AigcLabel::new(
    "1", "example_producer_001", "example_produce_001", "example_producer_001", "example_produce_001",
  )
  match
    @lib.write_xmp_label(
      @lib.minimal_png(),
      label,
      false,
      role=@lib.Role::Producer,
    ) {
    Ok(bytes) => {
      let report = @lib.inspect_bytes(bytes, role=@lib.Role::Producer)
      println("occurrences = " + report.occurrences.length().to_string())
      println(
        "pass = " +
        report.compliance(role=@lib.Role::Producer).pass().to_string(),
      )
    }
    Err(error) => println(@lib.write_error_message(error))
  }
}
```

Expected output of the snippet:

```text
occurrences = 1
pass = true
```

**Run tests and runnable examples** (all verified locally):

```bash
moon fmt --check
moon check --target js
moon check --target wasm-gc
moon build --target js
moon build --target wasm-gc
moon test --target js
moon test --target wasm-gc

moon run --target js examples/check_single
moon run --target js examples/batch_folder
moon run --target js examples/label_and_verify
```

See the [examples overview](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/examples/README.md) and [online package docs on mooncakes.io](https://mooncakes.io/docs/tian-tian-git/labeltrace-mbt).

### English quick start (verified locally)

Prerequisites: the MoonBit toolchain (`moon` with `moonc >= 1.0.0-rc3`) and Node.js 20+ (Node 24 tested; Python 3 optional for serving the Web Demo). With a C toolchain, native builds and tests are also supported and run in Ubuntu CI.

```bash
# Static checks and interface verification
moon fmt --check
moon info
moon check --target js
moon check --target wasm-gc

# Build and test (both targets; --release also passes 569/569)
moon build --target js
moon test --target js
moon test --target wasm-gc

# Generate deterministic demo fixtures and inspect/verify/label them
moon run --target js cmd/main -- demo demo_out
moon run --target js cmd/main -- inspect demo_out/labelled.png
moon run --target js cmd/main -- inspect demo_out/clean.png demo_out/duplicate.png --json
moon run --target js cmd/main -- inspect demo_out/duplicate.png --sarif
moon run --target js cmd/main -- inspect demo_out/other-metadata.jpeg --html demo_out/report.html
moon run --target js cmd/main -- verify demo_out/labelled.png

# Producer first write (default --role producer enforces first-write equality)
moon run --target js cmd/main -- label demo_out/clean.png demo_out/first.png \
  --producer example_producer_001 --produce-id example_produce_101
moon run --target js cmd/main -- verify demo_out/first.png

# Propagation write (explicit --propagator infers propagator role unless --role overrides)
moon run --target js cmd/main -- label demo_out/first.png demo_out/forwarded.png \
  --producer example_producer_001 --produce-id example_produce_101 \
  --propagator example_propagator_002 --propagate-id example_propagate_202
moon run --target js cmd/main -- verify demo_out/forwarded.png --role propagator

# Explicit dedupe with per-occurrence merge audit log; recursive scan; HTML report; benchmark
moon run --target js cmd/main -- label demo_out/duplicate.png demo_out/dedup.png \
  --producer example_producer_001 --produce-id example_produce_102 --dedupe
moon run --target js cmd/main -- scan demo_out --csv demo_out/scan.csv
moon run --target js cmd/main -- report demo_out/first.png --html demo_out/compliance.html
moon run --target js cmd/main -- bench --iterations 10
```

Exit codes: `0` for success (for `verify`, no ERROR diagnostics), `1` for `verify` validation ERRORs or `label` write/validation failures (a rejected producer-role conflict never writes the output file), and `2` for CLI usage or I/O errors. `scan` always prints a pure JSON array on stdout (errors go to stderr) and exits `0` even when per-entry ERROR rows are reported. Note: `verify` exits `0` for an unlabelled but parseable image because no-label is an INFO diagnostic (as documented below); `inspect` exits `0` for report generation and should not be used as a pass/fail gate.

### Using LabelTrace MBT as a MoonBit library

Declare the versioned module dependency in the consumer's `moon.mod`:

```toml
import {
  "tian-tian-git/labeltrace-mbt@0.1.8",
}
```

Import the root package in the consumer package's `moon.pkg` (using alias `@lib`, as demonstrated in `examples/`):

```text
import {
  "tian-tian-git/labeltrace-mbt" @lib,
}
```

Then call the pure functions directly — no filesystem needed inside the library:

```moonbit nocheck
let label = @lib.AigcLabel::new(
  "1", "example_producer_001", "example_produce_001",
  "example_producer_001", "example_produce_001",
)
let written = @lib.write_xmp_label(
  @lib.minimal_png(), label, false, role=@lib.Role::Producer,
)
match written {
  Ok(bytes) => {
    let report = @lib.inspect_bytes(bytes, role=@lib.Role::Producer)
    println("pass = " + report.compliance(role=@lib.Role::Producer).pass().to_string())
  }
  Err(error) => println(@lib.write_error_message(error))
}
```

Key public entry points: `inspect_bytes`, `inspect_bytes_with_limits`, `write_xmp_label`, `write_png_xmp`, `write_jpeg_xmp`, `write_webp_xmp`, `write_gif_xmp`, `update_xmp_label`, `parse_aigc_json`, `validate_aigc_label`, `validate_label_compliance`, `validate_report_compliance`, `summarize_dedupe_merge`, `dedupe_merge_summary_to_json`, `report_to_json`, `report_to_sarif`, `report_to_compliance_html`, `extract_tiff_xmp`, `parse_exif_user_comments`, `zlib_decompress`, `sha256_hex`, and the explicit-label helpers `check_text_label` / `check_visual_label` / `check_audio_label`. Runnable import examples live in `examples/check_single`, `examples/batch_folder`, and `examples/label_and_verify` (`moon run --target js examples/<name>`).

### Offline Web Demo

```bash
node tools/build_web.mjs
python -m http.server -d web
# Open http://localhost:8000/
```

The page loads `app.js` which dynamically imports `./batch_utils.mjs` (an ES module), so browsers typically block it over `file://` — serve `web/` over local HTTP as above (or any local static HTTP server). The page supports drag-and-drop multi-file batch inspection, JSON/CSV summary download, role selection, minimal XMP label writing, and local file download without any network requests.

### Safety design boundary (Article 10) and repository layout

- **Intentionally no label-removal functionality**: LabelTrace MBT provides **no command, option, or API for deleting, stripping, erasing, or concealing AIGC labels**, echoing Article 10 of the 《人工智能生成合成内容标识办法》 (第十条). A structural check (`node tools/check_boundaries.mjs`) enforces this boundary in code and README. Explicit `dedupe` only consolidates duplicate AIGC label copies to meet GB 45438—2025 §6.1(c) uniqueness, and logs the merge.
- **Minimal XMP updates**: updates only `TC260:AIGC` (or a namespace-verified alias) value ranges and required namespace declarations, preserving `dc:title`, `xmp:CreatorTool`, `TC260:Custom`, and other non-AIGC XML. Unsafe or ambiguous structures fail closed with an error instead of overwriting the XMP packet. Writes are verified by re-inspecting that exactly one AIGC label occurrence remains.
- **Directory layout**: root `*.mbt` files form the library package (`model` / `jsonx` / `xmpx` / container modules / `inflate` / `inspect` / `compliance` / `dedupe` / `explicit` / `report` / `html_report` / `cli` / `bench` / `sha256` / `limits`); `cmd/main/` holds the CLI; `web/core/` is the browser MoonBit adapter package and `web/` holds the static page plus committed `labeltrace-core.js`; `examples/`, `tools/`, and `docs/` contain runnable examples, offline scripts, and the architecture SVG.
- **Testing and quality**: **569 MoonBit tests** run on both `js` and `wasm-gc` (and in `--release` mode), with **0 compiler warnings** under `moon check` for both targets. The Web bundle test (`node tools/test_web.mjs`) passes **90 assertions** and `node tools/test_batch_utils.mjs` passes **46 assertions**. Ubuntu CI additionally tests the `native` target and CLI smoke flows.

### AI-assisted development disclosure and references

This project was implemented with AI programming assistants under the developer's requirements, architecture, standards verification, and test acceptance, disclosed honestly in accordance with MoonBit open-source contest rules. Authoritative references:

- 《人工智能生成合成内容标识办法》: <https://www.gov.cn/zhengce/zhengceku/202503/content_7014286.htm>
- GB 45438—2025 (national standard disclosure portal): <https://openstd.samr.gov.cn/bzgk/std/newGbInfo?hcno=F32EA2A561F1886CD8D606513512D547>
- TC260-PG-20259A (official PDF; copyright belongs to TC260, not copied into this repo): <https://www.tc260.org.cn/tc260/sjzn/202508/7227bfecdf344c14abc647fbbcf69edf/files/37774d2b3149456ba7179a81bc07d3d5.pdf>
- Project repository: <https://github.com/tian-tian-git/labeltrace-mbt> · License: Apache-2.0 (`Copyright (c) 2026 tian-tian-git`), see [LICENSE](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/LICENSE) and [THIRD_PARTY_NOTICES.md](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/THIRD_PARTY_NOTICES.md).

---

## 中文详细文档

## 为什么做这个项目

《人工智能生成合成内容标识办法》与强制性国家标准 GB 45438—2025 于 **2025 年 9 月 1 日**施行。图片从生成服务导出后，往往会经过平台压缩、格式转换、二次编辑或多次转发。这些环节可能丢失原有隐式标识，也可能在不同载体中重复写入多份标识，给后续检查和规范更新带来困难。

另一个容易踩坑的细节是 JSON 外形不同：

- GB 45438—2025 附录 E 的扩展字段值采用外层形式，即七字段对象外还有一层 `"AIGC"`。
- TC260 图片指南通用 XMP 示例中的 `<TC260:AIGC>` 值采用内层七字段 JSON。
- 读取端需要兼容两种形态并保留编码信息，写入通用 XMP 时则采用内层形式，不能把两种格式混为一谈。

LabelTrace MBT 将这些格式、结构和角色校验规则集中到一个可测试的本地工具中，帮助开发者定位“标识在哪里、有几份、字段是否有效、能否安全更新”，而不是替代完整的图片编辑或法律审查流程。

## 功能矩阵

| 能力 | 当前实现 | 入口 |
| --- | --- | --- |
| 隐式标识解析 | 扫描 PNG、JPEG、WebP、GIF、经典 TIFF/DNG XMP 及选定 UTF-8 文本载体，报告位置、编码形态和七字段 | `inspect_bytes`、CLI `inspect` |
| 字段与角色校验 | 校验 `Label`、必填标识符、字符风险、producer 首次写入一致性及 propagator 场景 | `validate_aigc_label`、CLI `--role` |
| XMP 别名前缀解析 | 除 `TC260` 外，按 XML 作用域解析绑定到 TC260 URI 的任意前缀（如 `ns0:AIGC`）的元素与属性；就地更新保留原前缀和属性/元素形式 | `xmp_label_values`、`xmp_label_values_with_limits`、`update_xmp_label` |
| 结构化 TC260 合规校验 | 对七字段与整份报告输出带稳定 `code`/`severity`/`field`/`message` 的 issue 数组和 `pass` 结论（继承既有解析/载体 Error），并以可选 `compliance` 字段写入 inspect JSON（`include_compliance=false` 可关闭） | `validate_label_compliance`、`validate_report_compliance`、`report_to_json` |
| 唯一性检查 | 汇总所有已识别载体，多份隐式标识触发 GB 45438—2025 §6.1(c) 错误 | `inspect` / `verify` |
| TIFF/DNG XMP 读取 | 支持 II/MM 字节序、IFD0/链接 IFD/SubIFD/ExifIFD 有界防环遍历及 tag 700 `BYTE` 提取 | `extract_tiff_xmp`、`inspect_tiff_occurrences` |
| XMP 写入与规范更新 | 向 PNG、JPEG、WebP 及含图像块的 GIF 添加或最小更新一份 TC260 XMP，并在写后重读检查 | `write_xmp_label`、`write_gif_xmp`、CLI `label` |
| 显式重复合并 | 只有指定 `--dedupe` 或 `dedupe=true` 才合并重复 AIGC 副本；输出逐条合并审计日志，并提供 JSON 序列化 | CLI `label --dedupe`、`summarize_dedupe_merge`、`dedupe_merge_summary_to_json`、`render_dedupe_merge_log` |
| PNG 压缩 XMP 读取 | 纯 MoonBit zlib/DEFLATE 解压，支持未压缩和压缩的 XMP iTXt 读取；解压输出默认上限 16 MiB 且可调 | `zlib_decompress`（`max_output~`）、PNG 检查器 |
| Magic 嗅探与资源上限 | 统一按 magic bytes 识别二进制容器；XMP 输入大小/值数/嵌套深度、解压输出、容器块数与 IFD 深度预算均可配置，超限返回结构化错误 | `sniff_container_format`、`inspect_bytes_with_limits`、`ResourceLimits`、`xmp_label_values_with_limits` |
| EXIF 辅助解析 | JPEG APP1 中大小端 TIFF、IFD0/ExifIFD、ASCII/UTF-16/原始 UTF-8 `UserComment` | `parse_exif_user_comments` |
| 显式标识静态规则 | 文本/角标要素、视觉位置与 5% 字高、视频起始画面与 2 秒、语音提示和语速、Morse 节奏 | `check_*_label` 等纯函数 |
| 报告 | 人类可读文本、JSON、自包含离线 HTML、SARIF 2.1.0 | `report_to_*`、CLI `inspect` |
| 独立合规 HTML 报告导出 | 生成零外部请求、带严格 CSP 与全字段转义的单页中文 HTML（含 SHA-256、大小、格式、出现次数、Label 值、合规 issue、UTC 生成时间） | `report_to_compliance_html`、`reports_to_compliance_html`、`sha256_hex`、CLI `report --html` |
| 目录批量扫描 | 递归扫描指定扩展名图片，输出 JSON 数组及可选 RFC 4180 转义 CSV；局部错误保留已扫描结果 | CLI `scan`、`reports_to_csv`、`scan_reports_to_json` |
| 确定性演示数据 | 生成无标、单标、重复标识、含其他 JPEG 元数据及显式标识违规示例 | CLI `demo` |
| 本地 Web Demo | 浏览器内检查、展示与写入，提供本地下载，不上传文件 | `web/` |

## 读写支持矩阵

“写入”均指添加或规范更新 TC260 XMP，不表示支持任意元数据编辑。

| 格式 | 已实现的读取范围 | XMP 写入/更新 | 显式 dedupe | 重要限制 |
| --- | --- | --- | --- | --- |
| PNG | `tEXt` 的 `AIGC`/`aigc`；未压缩及 zlib 压缩的 XMP `iTXt` | 支持；新增未压缩 UTF-8 `iTXt`，重算修改块 CRC | 支持合并重复 AIGC 文本块和 XMP 值 | 含冲突标识的压缩 XMP 不会被静默重压缩或丢弃，会明确报错 |
| JPEG | APP1 XMP；EXIF `UserComment`；COM AIGC JSON；其他 APPn 明文候选 | 支持 APP1 XMP；保留 SOS 后熵编码数据 | 支持可安全识别的重复 XMP、纯 AIGC COM/APPn 副本 | EXIF 只读；混合内容的 COM/APPn 不做危险拆分；APP1 超过段长限制会报错 |
| WebP | RIFF `XMP ` chunk（FourCC 含尾部空格） | 支持；保留非 XMP chunk，处理奇数字节填充和 RIFF 长度 | 支持合并不同 XMP chunk 中的重复 AIGC 值 | 不做 WebP 图像重编码 |
| GIF | GIF87a/GIF89a 的 XMP Application Extension 与子块拼接（含普通子块终止和 legacy magic trailer） | 支持向含 `0x2C` 图像块的 GIF 写入/就地更新 `XMP DataXMP`，最多 255 字节分块 | 支持跨 XMP 扩展合并 AIGC 值并保留非 AIGC XML | 无图像描述符的 header-only GIF 返回 `UnsupportedWriteMode`；trailer 后尾随字节、坏子块或无法安全剥离的 XML 拒绝写入 |
| TIFF/DNG | 经典 TIFF（magic 42）II/MM 字节序 IFD0、链接 IFD、SubIFD、ExifIFD 中的 tag 700 `BYTE` XMP | **不支持，只读** | 不适用 | magic 优先路由（`.tif`/`.tiff` 扩展名仅在无已知二进制图片 magic 时回退）；不支持 BigTIFF（magic 43）结构；写入返回 `UnsupportedWriteMode` |
| UTF-8 文本 | 选定 XMP 文本，或单个内层/外层 AIGC JSON 文档 | **不支持，只读** | 不适用 | 不是任意文本或通用 XML 处理器 |
| HEIF/HEIC | **不支持** | **不支持** | 不适用 | 不声称解析 HEIF 容器或其中的 EXIF/XMP |

所有成功写入都必须通过统一的写后重读：恰好检测到一份 AIGC 隐式标识，且不能引入新的错误诊断。无法安全处理时返回错误，不静默替换成残缺文件。

## 架构

核心解析、JSON、CRC32、zlib inflate、XMP 最小区间修改和报告生成均使用 MoonBit 实现。CLI 仅在目标适配层处理 Node.js 或 native 文件 I/O；Web 构建脚本复用同一份核心代码生成浏览器资产。

![LabelTrace MBT 架构图](https://raw.githubusercontent.com/tian-tian-git/labeltrace-mbt/main/docs/architecture.svg)

## 安装与构建

### 安装

- **工具链版本要求**：`moonc >= 1.0.0-rc3`（本机实测 `moonc v1.0.0-rc3+59b6157b9`）；JS 目标 CLI 与 Web 测试需 Node.js 20+；仅 `--target native` 构建/测试额外需要本机 C 编译器（`cc`/`gcc`/`clang`）与链接器。核心引擎 100% 为 `.mbt` MoonBit 代码（`web/` 下 JS 仅为页面胶水与 MoonBit 编译器预生成产物）。

**方式一：通过 mooncakes 包管理安装为依赖**（包名与 `moon.mod` 的 `name = "tian-tian-git/labeltrace-mbt"` 完全一致）：

```bash
moon add tian-tian-git/labeltrace-mbt
```

也可在消费方 `moon.mod` 的 `import` 表中手动声明 `"tian-tian-git/labeltrace-mbt@0.1.8"`。随后在消费方包的 `moon.pkg` 中导入根包（别名 `@lib`）：

```text
import {
  "tian-tian-git/labeltrace-mbt" @lib,
}
```

**方式二：从源码构建 CLI**（克隆 → 进入目录 → 构建）：

```bash
git clone https://github.com/tian-tian-git/labeltrace-mbt.git
cd labeltrace-mbt

# JS/Node.js CLI 构建（本机 Windows 无 C 编译器环境下已实测跑通）：
moon build --target js --release cmd/main
node _build/js/release/build/cmd/main/main.js version
# 预期输出：LabelTrace MBT 0.1.8

# native CLI 构建（需已安装 C 编译器/链接器；在 Ubuntu CI 的 gcc 环境下实测通过）：
moon build --target native --release cmd/main
# 二进制路径：_build/native/release/build/cmd/main/main（Windows 下为 main.exe）
```

> native 实测边界如实说明：`moon build --target native --release cmd/main` 依赖系统 C 编译器。当前 Windows 验收机未安装 `cc`/`gcc`/`clang`，本机执行该命令与 `moon test --target native` 会在链接阶段报 `no system C compiler found`；因此在无 C 工具链机器上**本机已实测跑通**的构建命令是上面的 `moon build --target js --release cmd/main`（或 `moon build --target js`）。native 测试与 release 构建由 GitHub `ubuntu-latest`（自带 gcc）CI 执行。

**最小调用代码片段**（同样逻辑已放入 `readme_quickstart_test.mbt` 通过 `moon test` 实测编译运行；`@lib` 别名导入在 `examples/` 三个包中实测可运行）：

```moonbit nocheck
///|
fn main {
  let label = @lib.AigcLabel::new(
    "1", "example_producer_001", "example_produce_001", "example_producer_001", "example_produce_001",
  )
  match
    @lib.write_xmp_label(
      @lib.minimal_png(),
      label,
      false,
      role=@lib.Role::Producer,
    ) {
    Ok(bytes) => {
      let report = @lib.inspect_bytes(bytes, role=@lib.Role::Producer)
      println("occurrences = " + report.occurrences.length().to_string())
      println(
        "pass = " +
        report.compliance(role=@lib.Role::Producer).pass().to_string(),
      )
    }
    Err(error) => println(@lib.write_error_message(error))
  }
}
```

预期输出：

```text
occurrences = 1
pass = true
```

**运行测试与示例的完整命令**（均已本机实测）：

```bash
moon test --target js
moon test --target wasm-gc
moon run --target js examples/check_single
moon run --target js examples/batch_folder
moon run --target js examples/label_and_verify
```

更多说明见 [examples/README.md](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/examples/README.md) 与 [mooncakes 包页](https://mooncakes.io/docs/tian-tian-git/labeltrace-mbt)。


### 环境

- MoonBit 工具链：按 [MoonBit 官方文档](https://docs.moonbitlang.com/) 安装，并确保 `moon` 已加入 `PATH`。
- CLI 的 JS 目标及 Web 构建：Node.js 20 或兼容版本。
- 本地静态服务器：Python 3；也可使用其他静态 HTTP 服务器。
- native 目标：还需要目标平台可用的 C 编译器和链接器。

以下命令均使用通用 `moon` 命令，不依赖某台开发机的绝对路径。先检查工具链：

```bash
moon version --all
node --version
```

从源码获取并进入项目后，可执行：

```bash
moon check --target js
moon build --target js
```

有 C 工具链时可构建 native CLI：

```bash
moon build --target native --release cmd/main
```

核心库也可在 `wasm-gc` 目标下编译和测试；CLI 文件 I/O 入口面向 JS/Node.js 与 native，`wasm-gc` 入口只提示改用库 API。

## 测试与静态检查

双目标测试（当前 **569** 条 MoonBit 测试，`js` 与 `wasm-gc` 各 569/569 通过；`--release` 模式同样 569/569）：

```bash
moon test --target js
moon test --target wasm-gc
moon test --target js --release
moon test --target wasm-gc --release
```

当前代码在 `moon check --target js` 与 `moon check --target wasm-gc` 下均为 **0 warnings / 0 errors**，且 `moon fmt --check` 通过。测试包含 `_wbtest.mbt` 白盒测试与 `public_sprint_test.mbt` 黑盒公共 API 测试（使用 `@labeltrace-mbt` 外部包视角调用）。

在具有 C 工具链的 Linux 环境追加：

```bash
moon test --target native
```

完整提交前还可运行：

```bash
moon fmt --check
moon info
git diff --exit-code
moon check --target js
node tools/check_boundaries.mjs
node tools/build_web.mjs
node tools/test_web.mjs
```

测试覆盖 JSON 转义与 Unicode、字段和角色规则、CRC32、DEFLATE、容器边界、EXIF 大小端、XMP 保留与显式去重、报告结构、CLI 参数及安全能力边界。`stable_check.yml` 另以 release 模式运行 JS 和 `wasm-gc` 测试。

## 命令行使用

下列示例使用 JS/Node.js 目标。若本机支持 native，也可把 `--target js` 改为 `--target native`。

### 1. 生成演示文件

```bash
moon run --target js cmd/main -- demo demo_out
```

生成：

- `clean.png`：无隐式标识；
- `labelled.png`：一份规范 XMP 标识；
- `duplicate.png`：两份重复 AIGC 标识；
- `other-metadata.jpeg`：同时含 `dc:title`、`xmp:CreatorTool` 等其他 XMP 内容；
- `explicit-violation.txt`：字高不足的显式标识演示数据。

### 2. 检查与导出报告

```bash
moon run --target js cmd/main -- inspect demo_out/labelled.png
moon run --target js cmd/main -- inspect demo_out/clean.png demo_out/duplicate.png --json
moon run --target js cmd/main -- inspect demo_out/duplicate.png --sarif
moon run --target js cmd/main -- inspect demo_out/other-metadata.jpeg --html demo_out/report.html
moon run --target js cmd/main -- inspect demo_out/labelled.png --role propagator
```

`--json` 与 `--sarif` 输出到标准输出；`--html <out.html>` 写入指定文件。三种输出选项互斥。多文件 JSON/SARIF 输出为文档数组，单文件输出为单个文档。

### 3. 校验退出状态

```bash
moon run --target js cmd/main -- verify demo_out/labelled.png
moon run --target js cmd/main -- verify demo_out/duplicate.png --role propagator
```

`verify` 对任何 ERROR 诊断返回非零状态，适合脚本门禁；无标识本身只产生 INFO，是否允许无标识应由调用方结合业务场景决定。`inspect` 用于生成报告，其退出状态不等同于合规判定，需要门禁时请使用 `verify`。

### 4. 添加或规范更新标识（含 `--role` 一致性闭环）

生成者首次写入（默认 `--role producer`）：

```bash
moon run --target js cmd/main -- label \
  demo_out/clean.png demo_out/labelled-by-cli.png \
  --producer example_producer_001 --produce-id example_produce_001
moon run --target js cmd/main -- verify demo_out/labelled-by-cli.png
```

传播场景（显式给出 `--propagator` 或 `--propagate-id` 且未给 `--role` 时默认按 `propagator` 校验；也可显式 `--role propagator`）：

```bash
moon run --target js cmd/main -- label \
  demo_out/labelled-by-cli.png demo_out/forwarded.png \
  --producer example_producer_001 --produce-id example_produce_001 \
  --propagator example_propagator_002 --propagate-id example_propagate_202
moon run --target js cmd/main -- verify demo_out/forwarded.png --role propagator
```

显式重复合并与逐条合并审计日志：

```bash
moon run --target js cmd/main -- label \
  demo_out/duplicate.png demo_out/deduped.png \
  --producer example_producer_001 --produce-id example_produce_003 \
  --dedupe
```

角色与写入安全语义（已实测验证）：

- `--label` 默认为 `1`；未提供 `--propagator` 参数时，传播者与传播 ID 默认沿用 producer 的对应值。
- `--role` 未指定时：若命令行显式给了 `--propagator` 或 `--propagate-id`，默认角色为 `propagator`，保持传播写入示例可直接运行；否则默认 `producer`，强制 Annex E 注 1 首写一致性（`ContentPropagator == ContentProducer`、`PropagateID == ProduceID`）。
- 显式 `--role producer` 与冲突的 `--propagator`/`--propagate-id` 同时给出时，`label` 在写盘前失败并返回退出码 `1`（不生成输出文件）。库函数 `write_xmp_label(..., role=...)` 默认 `role=Propagator` 以兼容既有库调用，首写严格场景传 `role=Producer`。
- 写入后按**同一 `role`** 重新读取落盘文件，确认恰好 1 份可识别标识且无 ERROR 诊断，因此普通 `label` 首写产物可直接通过默认 `verify`。
- 普通 `label` 遇到多份或跨载体冲突标识会拒绝写入，只有显式 `--dedupe` 才允许合并。`--dedupe` 成功时在 stdout 额外打印 `Dedupe merge log`：逐条列出合并前每份标识的 `profile`、`location`、`previous_Label`、`previous_ProduceID` 以及 `differed_from_target`；纯函数侧可用 `summarize_dedupe_merge`、`dedupe_merge_summary_to_json` 获取同一份审计结构。

### 5. 批量目录扫描

```bash
moon run --target js cmd/main -- scan demo_out
moon run --target js cmd/main -- scan demo_out --csv demo_out/scan.csv --role propagator
```

`scan` 递归扫描扩展名为 `.png/.jpg/.jpeg/.webp/.gif/.tif/.tiff`（大小写不敏感）的文件并调用统一检查入口。stdout 始终是 JSON 数组（即使只有 0 或 1 个条目）；每个元素的 `source` 是相对于扫描根目录、使用 `/` 分隔的路径。`--csv <path>` 额外写出 CSV 文件，列为 `relative_path,format,occurrences,label,compliant,error`：

- `label` 取恢复出的 `Label` 值，多份标签以 `;` 连接；
- `compliant` 表示报告无 ERROR 诊断（与 `verify` 门禁口径一致，无标识但解析正常的图片为 `true`），`error` 汇总文件级和 occurrence 级 ERROR 消息，忽略 Warning/Info；
- 逗号、双引号、CR、LF 均按 RFC 4180 加双引号包裹并把内部双引号翻倍；纯序列化入口为 `csv_escape_field`、`reports_to_csv`、`scan_reports_to_json`。

扫描跳过符号链接条目以防越出根目录或成环，目录递归预算统一为 64 层。根目录不存在/不可读时向 stderr 打印 I/O 错误并返回退出码 `2`（stdout 不混入非 JSON 文本）；局部子目录不可读、条目元数据获取失败或单个文件读取失败时保留其余结果，并附加 `format=unknown`、`compliant=false` 的 ERROR 报告行。若指定了 `--csv` 但 CSV 写入失败，仍先在 stdout 输出 JSON 汇总，再返回退出码 `2`。`scan` 不改动任何被扫描文件。

### 6. 解析性能基准测试

```bash
moon run --target js cmd/main -- bench
moon run --target js cmd/main -- bench --iterations 500
```

`bench` 在程序内合成 4 份样本（无标 PNG、带标 PNG、无标 JPEG、带标 JPEG），对每个样本预热后执行 `inspect_bytes` 共 N 次（默认 200 次，取值范围 `1..1000000`），stdout 只输出一个 JSON 对象：`sample_count`、`iterations_per_sample`、`total_inspections`、`elapsed_ms`、`avg_ms` / `avg_ms_per_inspect`、`throughput_per_second`（次/秒）以及逐样本 `samples` 明细。计时采用毫秒时钟，若某次测量窗口内耗时为 0 ms，吞吐率记为 `0.0` 以避免除零。`bench` 不读写磁盘，退出码 `0` 表示完成，`2` 表示参数错误；耗时与吞吐仅为本机工程参考值。

### 7. 其它命令示例与退出码

```bash
moon run --target js cmd/main -- version
moon run --target js cmd/main -- report demo_out/labelled.png --html demo_out/compliance.html
```

`labeltrace version` 输出 `LabelTrace MBT 0.1.8`。

### 8. 退出码表

| 退出码 | 含义 |
| --- | --- |
| `0` | 命令执行成功；对 `verify` 表示没有 ERROR 诊断；对 `scan` 表示目录扫描及请求的 CSV 写入完成（单文件/局部子树诊断体现在报告行中） |
| `1` | `verify` 发现 ERROR；或 `label` 的字段、格式、写入、重复合并或写后校验失败 |
| `2` | 命令行用法错误、扫描根目录读取失败、CSV 写入失败或其他文件 I/O 错误 |

## 可运行示例（examples/）

以下示例均为合法的 MoonBit 可执行包，输入样本在内存中合成（README 同时说明如何生成磁盘样本），可直接用 `moon run --target js examples/<名称>` 运行：

- [examples/check_single](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/examples/check_single/README.md)：单文件 PNG 检查，输出人类可读报告与 JSON 报告。
- [examples/batch_folder](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/examples/batch_folder/README.md)：批量检查一组图片样本并导出 JSON 数组与转义 CSV。
- [examples/label_and_verify](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/examples/label_and_verify/README.md)：写入一份 TC260 XMP 标识，回读校验唯一性并验证重复写入幂等。

## 本地 Web Demo

构建浏览器资产并启动静态服务器：

```bash
node tools/build_web.mjs
python -m http.server -d web
```

然后访问 <http://localhost:8000/>。处理在浏览器本地完成，不上传图片；写入结果由浏览器下载。支持拖拽或一次选择多张图片批量检查，实时显示进度条与汇总表格（文件名、格式、Label、状态），并可一键通过 Blob 本地下载汇总 JSON 和 CSV（纯函数在 `web/batch_utils.mjs`）。直接双击 HTML 在部分浏览器的 `file://` 本地安全策略下可能受限，建议使用上述 HTTP 服务。

Web 测试：

```bash
node tools/test_web.mjs
node tools/test_batch_utils.mjs
```

`web/labeltrace-core.js` 是随仓库保留的预生成可运行资产，不是需要忽略的临时构建产物；修改核心后应重新运行构建脚本并核对变更。

## 法律与安全边界

1. **只读、校验、添加和规范更新。** 本项目绝不提供删除、剥离、清除或隐匿 AIGC 标识的命令、选项或函数，也不接受以“清理元数据”为名绕过这一边界。这是有意设计，呼应《人工智能生成合成内容标识办法》第十条。
2. **dedupe 不是通用清除功能。** 只有调用方显式指定 `--dedupe`/`dedupe=true` 时，工具才为满足唯一性要求合并重复 AIGC 标识副本；普通写入不静默丢弃冲突数据。其他普通元数据不属于去重对象。
3. **XMP 只做最小区间更新。** 更新仅针对可安全识别的 `TC260:AIGC` 属性或元素，保留 `dc:title`、`xmp:CreatorTool` 等其他命名空间内容及 TC260 命名空间下的其他自定义属性。无法确认边界时返回错误，而不是整体覆盖 XMP 包。
4. **辅助检查不等于认证。** 报告只反映本工具对已识别载体和已编码规则的检查结果，不构成执法、监管、平台验收或法律合规认证。实际义务应由责任主体结合完整法规、标准和具体场景判断。

## 已知边界

- **`report` HTML 导出边界。** `report <file...> --html <out.html>` 成功导出返回 0（不代表法律合规通过），I/O 或参数错误返回 2；禁止输出路径覆盖任一输入文件：解析期做词法路径规范化比对（拦截 `./a` 与 `a`、`dir/../a` 等别名），JS CLI 还通过规范化绝对路径、Windows 大小写归一、`stat` dev/inode 与 `realpath` 比对拦截硬链接/符号链接/大小写别名；native 端覆盖词法规范化路径别名（不解析符号链接/硬链接别名，属已知边界）。SHA-256 针对读取到的文件原始字节计算，生成时间取本机时钟 UTC 毫秒。报告内嵌 `default-src 'none'; style-src 'unsafe-inline'` CSP 且无脚本，禁用脚本/外部加载属有意设计。
- **解析资源上限默认开启。** 默认阈值为：zlib 解压输出 16 MiB、单个 XMP 输入 8388608 个 UTF-16 code units、单包最多 1024 个 AIGC 值、XMP 标签嵌套/未闭合 AIGC 深度 64、容器 chunk/segment/GIF 块预算 65536，TIFF 仍保留更严的 SubIFD 深度 16 / 全局 IFD 4096（自定义 `ResourceLimits` 取更紧预算）。`inspect_bytes_with_limits` 超限时产出显式 Error 诊断，`zlib_decompress` 返回 `Err`，`xmp_label_values_with_limits` 返回 `Err`；为兼容既有返回类型，旧包装函数 `xmp_label_values` 在超限时返回空数组，安全敏感调用方应使用 `*_with_limits` / inspect 入口。嗅探对已知二进制 magic 一律优先于扩展名，但纯文本/未知字节配 `.tiff` 扩展名仍保留 TIFF 解析器回退以兼容既有调用契约。超限 XMP 载体在写入路径中会被拒绝（fail-closed），不会被当作无标签包原样复制；`xmp_has_label` 与 `xmp_label_values` 在超限时一致返回 `false`/`[]`。

- **EXIF `UserComment` 只读不写。** JPEG 中可解析大小端 TIFF 和多种注释编码，但不实现 TIFF 结构重写；与 XMP 冲突时明确报 `UnsupportedWriteMode`，不会删除 EXIF 来“解决”冲突。
- **GIF 写入限含图像块的标准容器。** 支持 GIF87a/GIF89a 中 XMP Application Extension 写入和显式 dedupe；为保证输出是实际图片容器，无 `0x2C` 图像描述符的 header-only GIF 返回 `UnsupportedWriteMode`，trailer 后存在尾随字节时返回格式错误。显式 dedupe 合并多份冲突 XMP 时，后续含重复 AIGC 的扩展会剥离 AIGC 值但保留非 AIGC XML（物理 XMP 扩展数可大于 1，而 AIGC 标识恰好 1 份）；单纯重复写入同一已带标 GIF 就地更新，始终只有 1 个 `XMP DataXMP` 扩展。
- **TIFF/DNG 只读且仅支持经典 TIFF 结构。** 支持 II/MM 与 magic 42 的 tag 700 `BYTE` XMP 提取，不支持 BigTIFF（magic 43）、TIFF XMP 写入或 EXIF `UserComment` 在独立 TIFF 中的语义解释；SubIFD 遍历受最大深度 16、单个指针数组最多 1024 项、全局最多 4096 个 IFD 的安全预算约束。
- **HEIF/HEIC 不支持。** 不因格式签名或后缀相似而推断检查成功。
- **跨物理 XMP 块去重对非标准前缀采取保守失败。** 单个 XMP 包内的别名前缀读取、更新与去重完整支持；多物理 XMP 块合并时，若后续块使用未被跨块剥离器识别的非 `TC260` 别名前缀，写入器会明确返回 `Err`（fail-closed），不会留下重复标识或破坏非 AIGC XML。
- **`scan` 只按扩展名筛选、不跟随符号链接。** `.dng` 等未列入的扩展名不在 `scan` 范围内（可直接用 `inspect`）；目录递归超过 64 层的子树记录为局部 ERROR 行。图片扩展名下若实际是文本，scan 会补 ERROR 判为 `compliant=false`；扩展名与另一受支持图片格式不一致但确为图片容器时按真实 magic 格式检查。CSV 的 `compliant` 只表示“无 ERROR 诊断/解析成功”，不是法律合规认证；无标识的正常图片只含 Info。
- **XMP 是有边界的最小扫描器，不是通用 XML 编辑器。** 支持已实现的 RDF/Description、属性/元素形式和实体处理；对未知结构、无法安全定位的内容会拒绝修改。读取覆盖范围也不等于任意 XML 语义验证。
- **压缩及混合内容采取保守失败。** PNG 中含冲突标识的压缩 XMP、JPEG 中混合其他内容的 COM/APPn 等不能安全更新时会报错，不自动降级为破坏式处理。
- **native 的本机验证边界。** 本次 Windows 开发环境没有 MSVC/gcc，本机不能完成 native 编译验收；Ubuntu CI 负责 native 测试和 CLI 烟测，Windows CI 只声明 JS 与 `wasm-gc` 结果，不把不可控的 Windows native 问题隐藏为成功。
- **确定性 fixture 不等于真实世界全覆盖。** 测试全绿仅证明当前确定性样例和已编码规则通过，不代表所有真实相机、编辑器、平台导出文件都能正确处理，更不代表执法认证。实际部署应保留失败样本并补充回归测试。

## 作为 MoonBit 库被生态项目引用

`moon.mod` 中的模块名为 `tian-tian-git/labeltrace-mbt`，核心库不依赖任何第三方 MoonBit 模块（仅使用 `moonbitlang/core`），可同时编译到 `js` 与 `wasm-gc`。

在消费方模块的 `moon.mod` 中声明带版本的依赖（当前版本 `0.1.8`）：

```toml
import {
  "tian-tian-git/labeltrace-mbt@0.1.8",
}
```

在消费方包的 `moon.pkg` 中导入根包（仓库内 `examples/` 即采用此写法并已全部实测可运行）：

```text
import {
  "tian-tian-git/labeltrace-mbt" @lib,
}
```

调用示例（MoonBit 源码）：

```moonbit nocheck
///|
fn main {
  let label = @lib.AigcLabel::new(
    "1", "example_producer_001", "example_produce_001", "example_producer_001", "example_produce_001",
  )
  let base = @lib.minimal_png()
  match @lib.write_xmp_label(base, label, false, role=@lib.Role::Producer) {
    Ok(written) => {
      let report = @lib.inspect_bytes(
        written,
        role=@lib.Role::Producer,
        source="labelled.png",
      )
      println(@lib.report_to_json(report, role=@lib.Role::Producer))
      println(
        "compliance pass = " +
        report.compliance(role=@lib.Role::Producer).pass().to_string(),
      )
    }
    Err(error) => println(@lib.write_error_message(error))
  }
}
```

包内可运行示例（均已本地执行验证退出码 0）：

```bash
moon run --target js examples/check_single
moon run --target js examples/batch_folder
moon run --target js examples/label_and_verify
```

说明：当前工具链的 `moon.mod` `import` 仅接受带版本号的 registry 依赖（实测会拒绝裸路径字符串）；在仓库内（如 `examples/*`）引用本模块时可写不带版本的 `"tian-tian-git/labeltrace-mbt"`，由工具链按当前模块解析。

## 目录结构

| 路径 | 内容 |
| --- | --- |
| `model.mbt`、`jsonx.mbt`、`compliance.mbt` | 七字段模型、角色校验、零依赖 JSON 解析/序列化、稳定 `code` 合规诊断 |
| `xmpx.mbt` | XMP 作用域前缀解析、属性/元素双形式最小区间更新、命名空间声明 |
| `pngx.mbt`、`jpegx.mbt`、`webpx.mbt`、`gifx.mbt`、`tiffx.mbt` | 各图片容器的标识载体读取、CRC32/结构校验与 PNG/JPEG/WebP/GIF 写入 |
| `inflate.mbt`、`limits.mbt` | 纯 MoonBit zlib/DEFLATE 解压（Adler32 校验）与统一资源预算 |
| `inspect.mbt`、`dedupe.mbt` | 统一 `inspect_bytes`、格式嗅探、`write_xmp_label` 角色闭环与 dedupe 审计汇总 |
| `explicit.mbt` | §5.1/§5.2/§5.3 显式标识文字、字高/时长、语速与 Morse 节奏静态规则 |
| `report.mbt`、`html_report.mbt`、`sha256.mbt` | 文本、JSON、SARIF 2.1.0、HTML、独立合规 HTML 报告与流式 SHA-256 |
| `cli.mbt`、`bench.mbt` | 无副作用 CLI 参数解析器与解析性能基准逻辑 |
| `cmd/main/` | CLI 入口及 JS(Node.js)/native/wasm 目标文件 I/O 适配 |
| `web/`、`web/core/` | 离线浏览器页面、预生成 `labeltrace-core.js` 资产与 MoonBit Web 适配包 |
| `examples/`、`tools/`、`docs/` | 可运行库示例、构建/测试/边界自检脚本与架构图 `docs/architecture.svg` |

## 与 exiftool / exiv2 的关系

LabelTrace MBT **不替代** ExifTool、Exiv2 等专业元数据工具。后者适合广泛的 EXIF、IPTC、XMP 和相机厂商字段读写；本项目聚焦于 AIGC 隐式标识的载体发现、七字段与角色校验、唯一性诊断，以及带显式安全边界的 TC260 XMP 更新。

需要通用元数据迁移、复杂 EXIF 修复或广泛格式支持时，应使用专业工具并另行验证 AIGC 标识是否保留。LabelTrace MBT 的价值在于纯 MoonBit、零第三方 MoonBit 依赖、可单测的合规规则层和最小更新策略。

## AI 辅助开发披露

本项目在开发者掌握需求、架构、标准核对、测试验收的前提下，使用 AI 编程助手辅助编码与测试；遵循 MoonBit 开源黑客松规则并主动披露。

AI 输出不作为标准原文或测试通过的替代证据；法规适用和标准解释仍须回到权威来源。

## 参考资料

以下仅提供权威入口和必要定位信息，不大段复制标准或指南原文：

- [国家互联网信息办公室等：《人工智能生成合成内容标识办法》（中国政府网）](https://www.gov.cn/zhengce/zhengceku/202503/content_7014286.htm)（[网信办原文页](https://www.cac.gov.cn/2025-03/14/c_1743654684782215.htm)）。
- TC260-PG-20259A《网络安全标准实践指南——人工智能生成合成内容标识方法文件元数据隐式标识 图片文件（V1.0-202508）》：[TC260 官网 PDF](https://www.tc260.org.cn/tc260/sjzn/202508/7227bfecdf344c14abc647fbbcf69edf/files/37774d2b3149456ba7179a81bc07d3d5.pdf)（来源入口：[TC260 实践指南列表](https://www.tc260.org.cn/tc260/sjzn/list_3.shtml)）。指南版权归发布方所有，本仓库不复制原文。
- [GB 45438—2025《网络安全技术 人工智能生成合成内容标识方法》（国家标准全文公开系统）](https://openstd.samr.gov.cn/bzgk/std/newGbInfo?hcno=F32EA2A561F1886CD8D606513512D547)。
- 项目仓库：<https://github.com/tian-tian-git/labeltrace-mbt>。

## 许可证

本项目使用 [Apache License 2.0](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/LICENSE)，版权行：`Copyright (c) 2026 tian-tian-git`。版权与专利授权等条款以许可证全文为准。所引用的国家标准与 TC260 实践指南（版权归发布方所有）及构建工具链/CI 依赖的许可说明见 [THIRD_PARTY_NOTICES.md](https://github.com/tian-tian-git/labeltrace-mbt/blob/main/THIRD_PARTY_NOTICES.md)；本仓库不复制规范 PDF 原文。

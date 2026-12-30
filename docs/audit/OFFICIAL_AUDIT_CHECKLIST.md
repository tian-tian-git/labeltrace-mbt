# 官方 9 条验收自查报告（LabelTrace MBT / `tian-tian-git/labeltrace-mbt`）

- **自查日期**：2026-12-30（面向 `2026-12-31 23:59` GitHub 仓库快照验收）
- **仓库路径**：`D:/Desktop/msiplan/projects/labeltrace-mbt`（所有工作均在此目录内完成）
- **工具链**：`moon 0.1.20261218 (6ec65ea 2026-12-18)`，`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`，`moonrun 0.1.20261218 (6ec65ea 2026-12-18)`（满足官方 `moonc >= 1.0.0-rc3`）
- **当前版本**：`0.1.8`（`moon.mod`、`VERSION`、`cli.mbt` 的 `cli_version()`、`README.md` / `README.mbt.md` 均已同步）
- **纪律声明**：本次未执行 `moon login`、`moon publish`、`git push`、`git fetch`、`git pull`，也未执行 `git commit`（全部改动保留在工作区未提交，供监工统一审阅 diff、走 GitHub REST API 提交并推送）。未读取或修改仓库外任何私人目录。

---

## 1. MoonBit 主要语言 + moonc >= 1.0.0-rc3

- **根目录模块与包结构**：根目录 `moon.mod` 声明 `name = "tian-tian-git/labeltrace-mbt"`、`version = "0.1.8"`、`preferred_target = "js"`、`readme = "README.mbt.md"`、`license = "Apache-2.0"`。根目录 28 个核心/测试 `.mbt` 文件（`model.mbt`、`jsonx.mbt`、`xmpx.mbt`、`pngx.mbt`、`jpegx.mbt`、`webpx.mbt`、`gifx.mbt`、`tiffx.mbt`、`inflate.mbt`、`inspect.mbt`、`compliance.mbt`、`dedupe.mbt`、`explicit.mbt`、`report.mbt`、`html_report.mbt`、`sha256.mbt`、`limits.mbt` 等），加上 `cmd/main/`、`web/core/`、`examples/*/` 共 **56 个 `.mbt` 文件**（`node tools/check_boundaries.mjs` 实测统计：`56 MoonBit files, 89 public functions`）。
- **核心引擎 100% MoonBit**：README.md / README.mbt.md 中英文开头与 Installation 均明确强调核心引擎 100% 由 `.mbt` 实现；`web/` 下 JavaScript 仅为演示页面胶水 `app.js` 和 MoonBit 编译器预生成的 `web/labeltrace-core.js`（由 `web/core/adapter.mbt` 编译产出）。
- **工具链版本实测**（每次运行均前置 `PATH=D:\Desktop\msiplan\toolchains\moon\bin`）：

```text
$ moon version --all
moon 0.1.20261218 (6ec65ea 2026-12-18) D:\Desktop\msiplan\toolchains\moon\bin\moon.exe
moonc v1.0.0-rc3+59b6157b9 (2026-12-22) D:\Desktop\msiplan\toolchains\moon\bin\moonc.exe
moonrun 0.1.20261218 (6ec65ea 2026-12-18) D:\Desktop\msiplan\toolchains\moon\bin\moonrun.exe
```

## 2. GitHub 仓库公开可访问、提交记录清晰

- **远端与历史风格**：仓库地址 `https://github.com/tian-tian-git/labeltrace-mbt`（公开仓库，`moon.mod` `repository` 字段与 README 链接一致）。近期本地提交历史均为 Conventional Commits 英文风格：

```text
67b538b fix(web): use decimal 0.001px tolerance for deterministic cross-platform JS output
422e241 docs: polish bilingual README, ecosystem usage examples and changelog
23bd926 test: add 52 boundary and roundtrip tests and clean all compiler warnings
b03db09 feat(core): add XMP namespace alias resolution, label role loop and dedupe audit
44f42f0 chore(repo): add license copyright and third-party notices
```

- **本次提交策略**：按要求本地**不 commit、不 push**，所有改动保留在工作区（`git status --short` 可完整查看），避免本地 SHA 与远端分叉；远端最新 commit 的推送由监工统一通过 GitHub API 完成。建议监工推送使用的 Conventional Commit message：

```text
feat(release): prepare v0.1.8 mooncakes release, explicit CI builds, and boundary audit tests
```

## 3. 源代码结构清晰、完成声明核心功能

- **根目录杂项清理**（先用 `git ls-files --error-unmatch` 与 `git check-ignore -v` 确认全部未被 git 跟踪且已被忽略）：
  - `moonbit_agent_run.log`、`moonbit_flash_finish.log`、`..mi.ast`、`..mi.typechecked`、`demo_out_cli_agent/` 已全部移入 `_build/audit_archives/`（`_build/` 在 `.gitignore` 第 2 行忽略，不会进入 git 或源码包）。根目录已恢复整洁，无垃圾文件残留。
- **`.gitignore` 完善**：已含 `_build/`、`*.log`、`demo_out*/`、`*.mi.ast`、`*.mi.typechecked`、`.*.mi.*`、`TASK.md` 等；本次补充本地工作区便签 `00_一句话看懂本目录.md` 忽略规则，避免 `moon package` 将其打入发布 zip。
- **编译检查实测（0 error / 0 warning）**：

```text
$ moon check --target js
Finished. moon: no work to do        # 退出码 0，无任何 warning 输出
$ moon check --target wasm-gc
Finished. moon: ran 3 tasks, now up to date   # 退出码 0，无任何 warning 输出
```

- **公开 API 向后兼容**：`cli.mbt` 仅将 `cli_version()` 返回字符串改为 `"LabelTrace MBT 0.1.8"`，未改任何签名；`moon info` 后 `git status --short -- '*.mbti'` 为空（`pkg.generated.mbti` 等接口文件 0 变更）。

## 4. README 说明目标、安装方式、使用方法、示例并可复现

- **双 README 完全同步**：`README.mbt.md`（`moon.mod` 指定给 mooncakes.io 展示的 README）原本只有 47 行简版，现已与 `README.md` **字节级一致**（均约 47 KB，完整中英文双语：目标、架构、功能矩阵、读写矩阵、英文 Installation 与中文 `### 安装`、CLI 用法、examples、Web Demo、已知边界、第三方/AI 披露、许可证）。
- **相对链接绝对化**：所有相对文件链接（`LICENSE`、`THIRD_PARTY_NOTICES.md`、`examples/*/README.md`、`examples/README.md` 等）均改为 `https://github.com/tian-tian-git/labeltrace-mbt/blob/main/...`；架构图 `docs/architecture.svg` 的图片 src 使用 `https://raw.githubusercontent.com/tian-tian-git/labeltrace-mbt/main/docs/architecture.svg`（避免 GitHub `blob` 页返回 HTML 导致站外图片无法渲染，且仍包含 `docs/architecture.svg` 满足边界自检脚本）。仅保留页内锚点 `#english`、`#中文详细文档`。经正则扫描无任何残留相对文件链接。
- **靠前 Installation / 安装 包含全部必需信息**：
  - `moon add tian-tian-git/labeltrace-mbt`（与 `moon.mod` 的 `name` 完全一致），并给出 mooncakes 包页 `https://mooncakes.io/docs/tian-tian-git/labeltrace-mbt`。
  - 源码构建：`git clone https://github.com/tian-tian-git/labeltrace-mbt.git` → `cd labeltrace-mbt` → `moon build --target js --release cmd/main` → `node _build/js/release/build/cmd/main/main.js version`（本机实测输出 `LabelTrace MBT 0.1.8`，退出码 0）。同时如实列出 `moon build --target native --release cmd/main` 的适用条件（需本机安装 C 编译器/链接器）及本机无 C 编译器导致 native 链接报 `no system C compiler found` 的事实，未把本机跑不通的命令伪装成已实测成功。
  - `moon.pkg` 导入写法（`"tian-tian-git/labeltrace-mbt" @lib`，与 `examples/*/moon.pkg` 实测一致）与最小调用片段：片段逻辑已原样写入黑盒测试 `readme_quickstart_test.mbt` 并在 `moon test` 中真实编译运行，实测输出 `occurrences = 1`、`pass = true`（两 README 中代码块也已通过 `moon fmt --check` 格式化）。
  - 运行测试与示例的完整命令：`moon test --target js`、`moon test --target wasm-gc`、`moon run --target js examples/{check_single,batch_folder,label_and_verify}`。

## 5. CI 覆盖检查、构建、测试流程

- **文件**：`.github/workflows/ci.yml`（`stable_check.yml` 原有 release 模式双目标测试保持不变）。
- **改动点**（在 `check` job 的 `Check JS target` 之后、`Test JS target` 之前插入）：

```yaml
      - name: Check wasm-gc target
        run: moon check --target wasm-gc

      - name: Build JS target
        run: moon build --target js

      - name: Build wasm-gc target
        run: moon build --target wasm-gc

      - name: Build native release CLI on Ubuntu
        if: runner.os == 'Linux'
        run: moon build --target native --release cmd/main
```

- **为什么覆盖全且保持绿**：
  1. `check` job matrix 为 `ubuntu-latest` 与 `windows-latest`；`moon check --target js`、`moon check --target wasm-gc`、`moon build --target js`、`moon build --target wasm-gc` 均不依赖 C 编译器，四个步骤已在本机 Windows 实测全部退出码 0。
  2. `moon build --target native --release cmd/main` 带 `if: runner.os == 'Linux'` 条件，与既有 `Test native target on Ubuntu` 和 `Smoke-test native CLI on Ubuntu` 条件完全一致，只在带 gcc 的 Ubuntu 上运行；Windows job 不会触发 native 链接失败。同 release job 原有的 `moon build --target native --release cmd/main` 也佐证该路径在 Ubuntu 可行。
  3. 工具链版本可见性：既有 `Toolchain versions` 步骤执行 `moon version --all` 与 `node --version`（第 33–36 行），未删改。
  4. 既有 `moon fmt --check`、`moon info && git diff --exit-code`、`moon test --target js`、`moon test --target wasm-gc`、边界自检、Web 构建及 `git diff --exit-code -- web/labeltrace-core.js` 均完整保留。本机已验证 `node tools/build_web.mjs` 重新构建后 `web/labeltrace-core.js` **零 diff**（`cli_version` 字符串被 tree-shake 掉，版本升级不影响 Web bundle），因此 CI 的 bundle 可复现 diff 检查不会变红。

## 6. 至少一个可运行示例或最小使用样例（3 个全部本机实测）

- **开箱即用性**：检查三个示例的 `main.mbt` 与 `moon.pkg`，均只导入根包 `@lib`，样本在内存中由 `@lib.minimal_png()` / `@lib.demo_files()` 合成，**不写死任何外部文件路径、不依赖本机私有文件**，克隆后一条命令即可复现。`moon run` 默认使用 `preferred_target = "js"`。
- **文档**：新建 `examples/README.md` 汇总 3 个示例的运行命令、API 与预期关键输出；为 `examples/check_single/README.md`、`examples/batch_folder/README.md`、`examples/label_and_verify/README.md` 补充了实测预期输出段落（并说明 `batch_folder` 中无标识 `clean.png` 在 CSV `compliant=true` 而 JSON `compliance.pass=false` 的口径差异）。

### 6.1 `check_single`（退出码 `0`）

命令：`moon run --target js examples/check_single`

最后几行真实输出（末行为完整单行 JSON，此处保留首尾原样）：

```text
    ReservedCode1: 
    ContentPropagator: DEMO-PRODUCER
    PropagateID: DEMO-CONTENT-1
    ReservedCode2: 
  Issues:

{"source":"demo/labelled.png","format":"png","size":689,"occurrence_count":1,"unique":true,"has_errors":false,"error_count":0,"warning_count":0,"counts":{"errors":0,"warnings":0,"occurrences":1},"occurrences":[{"profile":"Tc260Xmp","location":"PNG iTXt[XML:com.adobe.xmp] at byte 33","encoding":"XmpInnerJson","label":{"Label":"1","ContentProducer":"DEMO-PRODUCER","ProduceID":"DEMO-CONTENT-1","ReservedCode1":"","ContentPropagator":"DEMO-PRODUCER","PropagateID":"DEMO-CONTENT-1","ReservedCode2":""},"issues":[],"needs_decompression":false}],"issues":[],"compliance":{"pass":true,"error_count":0,"warning_count":0,"issues":[]}}
```

### 6.2 `batch_folder`（退出码 `0`）

命令：`moon run --target js examples/batch_folder`

最后几行真实输出（第 1 行为 4 元素 JSON 数组，其后 CSV 原样 5 行）：

```text
relative_path,format,occurrences,label,compliant,error (CSV):
relative_path,format,occurrences,label,compliant,error
virtual-folder/clean.png,png,0,,true,
virtual-folder/labelled.png,png,1,1,true,
virtual-folder/duplicate.png,png,2,1;1,false,The file contains 2 implicit AIGC labels; exactly one is required. Locations: 1. PNG tEXt[AIGC] at byte 33; 2. PNG iTXt[XML:com.adobe.xmp] at byte 240
virtual-folder/other-metadata.jpeg,jpeg,1,1,true,
```

### 6.3 `label_and_verify`（退出码 `0`）

命令：`moon run --target js examples/label_and_verify`

首行 `verified=true idempotent=true`，最后几行真实输出：

```text
    ProduceID: EXAMPLE-CONTENT-001
    ReservedCode1: 
    ContentPropagator: EXAMPLE-PRODUCER
    PropagateID: EXAMPLE-CONTENT-001
    ReservedCode2: 
  Issues:
```

此外实测 `moon run --target wasm-gc examples/label_and_verify` 同样输出 `verified=true idempotent=true` 并以退出码 0 结束。

## 7. 完整测试覆盖核心功能路径

- **各目标实测统计**（`moon test` 真实输出）：

| 命令 | 结果 | 退出码 |
| --- | --- | --- |
| `moon test --target js` | `Total tests: 569, passed: 569, failed: 0.` | 0 |
| `moon test --target wasm-gc` | `Total tests: 569, passed: 569, failed: 0.` | 0 |
| `moon test --target js --release` | `Total tests: 569, passed: 569, failed: 0.` | 0 |
| `moon test --target wasm-gc --release` | `Total tests: 569, passed: 569, failed: 0.` | 0 |
| `moon test --target native` | `Error: failed to run test for target Native` → `no system C compiler found; tried cc, gcc, clang`（本机 Windows 无 C 编译器，无法链接 native runtime；已在 README 如实写明，由 Ubuntu CI 覆盖 native 测试与烟测） | 127 |

- **Web / 边界自检实测**：
  - `node tools/check_boundaries.mjs`：`Boundary checks passed: 56 MoonBit files, 89 public functions, README/moon.mod/CI contracts OK.`
  - `node tools/test_web.mjs`：`Web demo tests passed: 90 assertions.`
  - `node tools/test_batch_utils.mjs`：`Batch utils tests passed: 46 assertions.`

- **核心功能与测试对应审查**（README 宣传的核心路径均有测试覆盖）：
  - 七字段模型与 Label/角色/字符校验：`model_wbtest.mbt`、`label_role_wbtest.mbt`、`compliance_wbtest.mbt`。
  - GB 45438 外层 JSON 与 TC260 内层 JSON（含转义、代理对、重复键、非字符串字段）：`jsonx_wbtest.mbt`、`edge_cases_extra_wbtest.mbt`。
  - XMP 命名空间别名解析、作用域重绑定遮蔽、属性/元素最小更新：`xmpx_wbtest.mbt`、`xmpx_ns_wbtest.mbt`。
  - PNG/JPEG/WebP/GIF/TIFF 元数据读取与写入（含压缩 iTXt、EXIF UserComment、SOS 保留、GIF 子块、TIFF II/MM SubIFD）：`pngx_wbtest.mbt`、`jpegx_wbtest.mbt`、`webpx_wbtest.mbt`、`gifx_wbtest.mbt`、`tiffx_wbtest.mbt`。
  - 最小 XMP 补标与写后验证、显式 dedupe 审计：`inspect_wbtest.mbt`、`dedupe` 相关测试、`cli_wbtest.mbt`。
  - 批量审计报告（JSON/CSV/SARIF/HTML）：`scan_wbtest.mbt`、`report_wbtest.mbt`、`html_report_wbtest.mbt`。
  - SHA-256：`html_report_wbtest.mbt`、`edge_cases_extra_wbtest.mbt`（本次又补充分块填充边界与百万字节长向量）。

- **本次新增 21 条高价值测试**（使总数从 548 增至 **569**）：
  - `audit_edge_wbtest.mbt`（20 条，白盒）：
    1. SHA-256 输入长 55/56/63/64 字节 `'a'` 填充边界已知答案（期望值先用 Node `crypto` 交叉计算核对）；
    2. SHA-256 65/119/120/128 字节填充边界已知答案；
    3. SHA-256 1,000,000 字节 `'a'` FIPS 标准长向量 + `0x00..0xff` 全字节序列向量；
    4. 空输入 `b""` 检查报告不 panic，JSON/SARIF 可被 `parse_json` 解析回读，合规 HTML 带 `default-src 'none'` CSP；
    5. 11 种残缺容器 magic 前缀（1–5 字节 PNG/JPEG/RIFF/WEBP/GIF/TIFF 头）检查不 panic 且 JSON/SARIF 可序列化；
    6. 6 种残缺 magic 输入走 `write_xmp_label` 不 panic：若返回 Ok 必能回读出恰好 1 份标识，若 Err 必有非空错误消息；
    7. `parse_aigc_json` 对 600 层嵌套（超 512 深度上限）优雅报错 `label is None` 且不栈溢出；
    8. 64 层嵌套对象/数组包装下的 `AIGC` 正常解析且识别为 `GbOuterJson`；
    9. 七字段含 `null`/数字/数组/对象/布尔等非字符串值时返回 Error 诊断而不 panic；
    10. `zlib_decompress` 拒绝空流、1 字节 `0x78`、2 字节 header-only 流；
    11. `extract_tiff_xmp` 拒绝 BigTIFF（magic 43）和越界 IFD 偏移；
    12. `parse_exif_user_comments` 拒绝错误字节序、BigTIFF magic 与截断头；
    13. 内层 `rdf:Description` 将别名前缀重绑定到非 TC260 URI 时，`update_xmp_label` 更新外层 TC260 标识且原样保留内层非 TC260 同名属性与 `xmlns` 声明；
    14. 10,000 字符超长 `ProduceID` 字段 JSON 往返与 PNG 写入/回读往返不丢字；
    15. propagator 角色写入的不同传播字段标识：Producer 角色合规判 `false`、Propagator 角色判 `true`；
    16. `csv_escape_field` 对首尾双引号、中文逗号、前后空格、CRLF 的精确转义；
    17. `scan_reports_to_json([])` 精确输出 `"[]"` 且可解析；
    18. `update_xmp_label("", ...)` 合成合法新包，而对损坏未闭合 XML 返回 `Err`；
    19. `xmp_label_values_with_limits` 在 `max_values = 1` 精确通过、`= 0` 精确返回 `Err`；
    20. `sniff_container_format` / `detect_file_format` 对部分头、空字节、随机字节均返回非空格式名不 panic。
  - `readme_quickstart_test.mbt`（1 条，黑盒公共 API 视角）：验证 README 最小调用片段从 `@lib` 视角（测试中对应外部包别名 `@labeltrace-mbt`）编译通过并断言 `occurrences == 1`、`compliance.pass() == true`。

## 8. 发布到 mooncakes.io 的就绪检查（不执行发布）

- **`moon.mod` 字段核对**（对照参照 `Milky2018/abc2midi` 的 `moon.mod`）：

```toml
name = "tian-tian-git/labeltrace-mbt"
version = "0.1.8"
readme = "README.mbt.md"
repository = "https://github.com/tian-tian-git/labeltrace-mbt"
license = "Apache-2.0"
keywords = [ "aigc", "gb45438", "tc260", "metadata", "xmp", "compliance" ]
preferred_target = "js"
description = "Offline AIGC metadata inspection, validation, and minimal XMP labeling for GB 45438 and TC260 picture files."
```

8 个关键字段全部齐全规范（`import` 依赖为空，仅使用 `moonbitlang/core`，保持现状未画蛇添足）。
- **版本号同步**：`moon.mod` `version = "0.1.8"`；`VERSION` 内容为 `0.1.8`；`cli.mbt` `cli_version()` 返回 `"LabelTrace MBT 0.1.8"`（已实测 `node _build/js/release/build/cmd/main/main.js version` 输出 `LabelTrace MBT 0.1.8`）；`README.md` 与 `README.mbt.md` 全部版本引用与依赖声明均为 `0.1.8`；`CHANGELOG.md` 顶部新增 `## [0.1.8] - 2026-12-30` 条目。
- **`moon package` 本地试打包**（纯本地打包，未联网、未发布）：

```text
$ moon package
Running moon check ...
Finished. moon: ran 3 tasks, now up to date
Check passed
Package to \\?\D:\Desktop\msiplan\projects\labeltrace-mbt\_build\publish\tian-tian-git-labeltrace-mbt-0.1.8.zip
```

- **产物路径与大小**：`D:\Desktop\msiplan\projects\labeltrace-mbt\_build\publish\tian-tian-git-labeltrace-mbt-0.1.8.zip`（位于 `.gitignore` 忽略的 `_build/` 下，不会误入 git）。
  - 大小：**330060 字节**（约 322.3 KB），包含 **92 个文件**。
- **包内清洁度核查**：用 Python `zipfile` 逐个列出文件名与大小核验：全部为 `.mbt` 源码/测试/接口、`moon.mod`、`moon.pkg`、两份同步 README、`CHANGELOG.md`、`LICENSE`、`THIRD_PARTY_NOTICES.md`、`VERSION`、`AGENTS.md`、`REVIEW.md`、`docs/architecture.svg`、本自查报告、`examples/`、`tools/`、`web/`（含预生成 `labeltrace-core.js`）。无 `.git/`、无 `_build/`、无 `*.log`、无 `..mi.*`、无 `TASK.md`、无 `00_一句话看懂本目录.md`、无私人目录文件；最大单文件为仓库自带正常资产 `web/labeltrace-core.js`（526,988 字节），无巨型垃圾文件。

## 9. OSI 开源许可证与第三方引用合规

- **`LICENSE` 核查**：文件首行带版权行 `Copyright (c) 2026 tian-tian-git`，其后为完整 Apache License Version 2.0 全文（含 1–9 条条款及文末 `APPENDIX: How to apply the Apache License to your work` 模板），大小 11,391 字节；与 `moon.mod` 的 `license = "Apache-2.0"` 完全一致。README 许可章节同样声明 Apache-2.0 与该版权行。
- **`THIRD_PARTY_NOTICES.md` 审读结论**：声明规范、真实且无虚构第三方库，许可证兼容 Apache-2.0：
  - 运行期仅依赖 `moonbitlang/core`（随 MoonBit 工具链分发，Apache-2.0，与项目 Apache-2.0 兼容）；`moon.mod` 不声明任何第三方 MoonBit 模块依赖，无第三方 npm 库打包进库。
  - 开发/CI 工具链单独说明不打包入库：MoonBit toolchain（Apache-2.0）、Node.js（MIT，宽松兼容）、GitHub Actions（`actions/checkout`、`actions/setup-node`、`moonbit-community/setup-moonbit`，其中 `setup-moonbit` 已按 commit SHA 固定）、可选 Python 3 静态服务器（PSF，宽松兼容）。
  - 标准与规范引用：仅按条款号、字段名和官方 URL 引用 GB 45438—2025、TC260-PG-20259A（版权归 TC260/发布方，仓库不复制 PDF 原文）和《人工智能生成合成内容标识办法》；Adobe XMP/EXIF 容器标识与 RFC 4180/8259/6839、OASIS SARIF 2.1.0 均为公开规范参考，无外部版权代码拷贝。
  - `docs/architecture.svg` 为项目原创矢量图，无第三方字体/图标包。

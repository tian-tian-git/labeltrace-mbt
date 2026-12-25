# LabelTrace MBT

> 纯 MoonBit 的 AIGC 文件元数据隐式标识解析、校验、写入/规范更新与批量体检工具箱。

LabelTrace MBT 面向 GB 45438—2025 与 TC260-PG-20259A《图片文件》实践指南，提供纯函数库、命令行工具和本地离线浏览器 Demo。文件在本地处理，不需要上传；核心代码不依赖第三方 MoonBit 包。

当前版本：**0.1.6** · 许可证：**Apache-2.0**

## English summary

LabelTrace MBT is a dependency-free MoonBit toolkit for inspecting, validating, adding, and minimally updating AIGC implicit metadata labels associated with GB 45438—2025 and the TC260 picture-file practice guide. It reads PNG, JPEG, WebP, GIF, classic TIFF/DNG XMP, and selected UTF-8 text carriers; writes one TC260 XMP label to PNG, JPEG, WebP, and image-bearing GIF; and emits human-readable, JSON, HTML, and SARIF 2.1.0 reports. EXIF `UserComment` and TIFF/DNG are read-only, while HEIF is unsupported.

Run `moon test --target js` and `moon test --target wasm-gc` for the portable test suites. Build the local browser demo with `node tools/build_web.mjs`, then serve it using `python -m http.server -d web`. The CLI supports `inspect`, `verify`, `label`, `scan`, `report`, `demo`, and `bench`; `scan` recursively inspects image-extension files into a JSON array and optional escaped CSV, and `report` exports a self-contained Chinese compliance HTML report with SHA-256, Label values, compliance issues, and UTC generation time. See the detailed Chinese sections below for examples and exit codes.

The project intentionally provides **no API for deleting, stripping, erasing, or hiding AIGC labels**. Explicit deduplication only consolidates duplicate AIGC copies. Reports are engineering aids, not legal or regulatory certification.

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
| 结构化 TC260 合规校验 | 对七字段与整份报告输出带稳定 `code`/`severity`/`field`/`message` 的 issue 数组和 `pass` 结论（继承既有解析/载体 Error），并以可选 `compliance` 字段写入 inspect JSON（`include_compliance=false` 可关闭） | `validate_label_compliance`、`validate_report_compliance`、`report_to_json` |
| 唯一性检查 | 汇总所有已识别载体，多份隐式标识触发 GB 45438—2025 §6.1(c) 错误 | `inspect` / `verify` |
| TIFF/DNG XMP 读取 | 支持 II/MM 字节序、IFD0/链接 IFD/SubIFD/ExifIFD 有界防环遍历及 tag 700 `BYTE` 提取 | `extract_tiff_xmp`、`inspect_tiff_occurrences` |
| XMP 写入与规范更新 | 向 PNG、JPEG、WebP 及含图像块的 GIF 添加或最小更新一份 TC260 XMP，并在写后重读检查 | `write_xmp_label`、`write_gif_xmp`、CLI `label` |
| 显式重复合并 | 只有指定 `--dedupe` 或 `dedupe=true` 才合并重复 AIGC 副本，并报告合并行为 | CLI `label --dedupe` |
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

![LabelTrace MBT 架构图](docs/architecture.svg)

## 安装与构建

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

双目标测试：

```bash
moon test --target js
moon test --target wasm-gc
```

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

### 4. 添加或规范更新标识

```bash
moon run --target js cmd/main -- label \
  demo_out/clean.png demo_out/labelled-by-cli.png \
  --producer DEMO-PRODUCER --produce-id DEMO-CONTENT-2
```

传播场景与显式重复合并：

```bash
moon run --target js cmd/main -- label \
  demo_out/duplicate.png demo_out/deduped.png \
  --producer DEMO-PRODUCER --produce-id DEMO-CONTENT-3 \
  --propagator DEMO-PROPAGATOR --propagate-id DEMO-PROPAGATION-3 \
  --label 2 --dedupe
```

`--label` 默认为 `1`；未提供 propagator 参数时，传播者与传播 ID 默认沿用 producer 的对应值。普通 `label` 遇到多份或跨载体冲突标识会拒绝写入，只有显式 `--dedupe` 才允许合并。成功后会重新读取输出文件，确认只有一份可识别标识。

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

### 7. 退出码

| 退出码 | 含义 |
| --- | --- |
| `0` | 命令执行成功；对 `verify` 表示没有 ERROR 诊断；对 `scan` 表示目录扫描及请求的 CSV 写入完成（单文件/局部子树诊断体现在报告行中） |
| `1` | `verify` 发现 ERROR；或 `label` 的字段、格式、写入、重复合并或写后校验失败 |
| `2` | 命令行用法错误、扫描根目录读取失败、CSV 写入失败或其他文件 I/O 错误 |

## 可运行示例（examples/）

以下示例均为合法的 MoonBit 可执行包，输入样本在内存中合成（README 同时说明如何生成磁盘样本），可直接用 `moon run --target js examples/<名称>` 运行：

- [examples/check_single](examples/check_single/README.md)：单文件 PNG 检查，输出人类可读报告与 JSON 报告。
- [examples/batch_folder](examples/batch_folder/README.md)：批量检查一组图片样本并导出 JSON 数组与转义 CSV。
- [examples/label_and_verify](examples/label_and_verify/README.md)：写入一份 TC260 XMP 标识，回读校验唯一性并验证重复写入幂等。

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
- **`scan` 只按扩展名筛选、不跟随符号链接。** `.dng` 等未列入的扩展名不在 `scan` 范围内（可直接用 `inspect`）；目录递归超过 64 层的子树记录为局部 ERROR 行。图片扩展名下若实际是文本，scan 会补 ERROR 判为 `compliant=false`；扩展名与另一受支持图片格式不一致但确为图片容器时按真实 magic 格式检查。CSV 的 `compliant` 只表示“无 ERROR 诊断/解析成功”，不是法律合规认证；无标识的正常图片只含 Info。
- **XMP 是有边界的最小扫描器，不是通用 XML 编辑器。** 支持已实现的 RDF/Description、属性/元素形式和实体处理；对未知结构、无法安全定位的内容会拒绝修改。读取覆盖范围也不等于任意 XML 语义验证。
- **压缩及混合内容采取保守失败。** PNG 中含冲突标识的压缩 XMP、JPEG 中混合其他内容的 COM/APPn 等不能安全更新时会报错，不自动降级为破坏式处理。
- **native 的本机验证边界。** 本次 Windows 开发环境没有 MSVC/gcc，本机不能完成 native 编译验收；Ubuntu CI 负责 native 测试和 CLI 烟测，Windows CI 只声明 JS 与 `wasm-gc` 结果，不把不可控的 Windows native 问题隐藏为成功。
- **确定性 fixture 不等于真实世界全覆盖。** 测试全绿仅证明当前确定性样例和已编码规则通过，不代表所有真实相机、编辑器、平台导出文件都能正确处理，更不代表执法认证。实际部署应保留失败样本并补充回归测试。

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

本项目使用 [Apache License 2.0](LICENSE)。版权与专利授权等条款以许可证全文为准。

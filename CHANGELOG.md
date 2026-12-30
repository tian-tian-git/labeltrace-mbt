# 更新日志

本项目的显著变更记录于此文件。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循[语义化版本](https://semver.org/lang/zh-CN/)。

## [0.1.8] - 2026-12-30

### 发布准备与质量加固

- **版本与上架同步**：`moon.mod`、`VERSION`、CLI `version` 输出统一升至 `0.1.8`；`README.mbt.md`（mooncakes 包详情页读取的文件）与 `README.md` 同步为完整中英文双语文档，相对文件链接改为 GitHub 绝对链接，安装章节明确 `moon add tian-tian-git/labeltrace-mbt`、JS/原生 CLI 构建与库引用最小示例。
- **CI 显式构建步骤**：`.github/workflows/ci.yml` 增加 `moon check --target wasm-gc`、双平台 `moon build --target js` 与 `moon build --target wasm-gc`，以及仅在 Ubuntu（具备 C 工具链）执行的 `moon build --target native --release cmd/main`。
- **边界测试扩充**：新增 `audit_edge_wbtest.mbt` 20 条边界测试与 `readme_quickstart_test.mbt` 1 条 README 最小示例黑盒测试（共新增 21 条，总计 **569** 条，`js`、`wasm-gc` 及 `--release` 模式全部 569/569 通过），覆盖 SHA-256 55/56/63/64/65/119/120/128 字节填充边界与百万字节标准向量、空输入与残缺容器 magic 前缀不 panic 且 JSON/SARIF 可序列化、600 层 JSON 嵌套超限优雅报错、zlib 短头拒绝、BigTIFF/越界 IFD 拒绝、命名空间重绑定遮蔽下的 XMP 最小更新保留、10000 字符超长标识字段写入回读往返、producer/propagator 跨角色校验与 `xmp_label_values_with_limits` 精确阈值。
- **仓库根目录与示例整洁性**：将未跟踪的本地日志、`..mi.*` 编译器临时文件及历史演示输出归档至 `_build/audit_archives/`（`_build/` 已被 `.gitignore` 忽略）；确认 `examples/` 三个示例全部内存合成输入、无需外部私有文件即可一条 `moon run` 命令运行，并补充 `examples/README.md` 汇总说明。核心公开 API 无破坏性变更，`pkg.generated.mbti` 保持不变。

## [0.1.7] - 2026-12-29

### 新增

- **XMP 命名空间别名前缀解析与最小更新**：除兼容字面 `TC260` 前缀外，`xmpx` 扫描器按 XML 命名空间作用域解析 `xmlns:P="http://www.tc260.org.cn/ns/AIGC/1.0/"` 声明（含祖先作用域与内层重绑定遮蔽），识别别名前缀下的 `<P:AIGC>` 元素与 `P:AIGC` 属性；`update_xmp_label` 就地更新时保留原前缀、原属性/元素形态与其它命名空间内容，不注入冗余 `xmlns:TC260`。内层前缀重绑定到非 TC260 URI 时不会被误识别。
- **CLI `label` 与 `write_xmp_label` 的 `--role` 首次写入一致性闭环**：`write_xmp_label` 新增可选参数 `role~`（默认 `Propagator` 保持库调用兼容），`role=Producer` 时写前强制校验 `ContentPropagator == ContentProducer`、`PropagateID == ProduceID` 并按同一角色写后复查；CLI `label` 新增 `--role producer|propagator` 与 `CliLabel.role` 字段。未显式给 `--role` 但显式提供 `--propagator` 或 `--propagate-id` 时默认按 `propagator` 角色处理，否则默认 `producer`；写前角色冲突直接返回退出码 1 且不写出目标文件。Web Demo 的 `write_hex` 适配层同步按首写/转发场景区分角色校验并返回对应角色的 `compliance` 结论。
- **显式 dedupe 合并审计日志**：新增 `DedupeMergeSummary`、`DedupeMergeEntry` 与纯函数 `summarize_dedupe_merge`、`dedupe_merge_summary_to_json`、`render_dedupe_merge_log`；CLI `label --dedupe` 在原汇总之外逐条输出合并前各标识的载体、位置、原 `Label`/`ProduceID` 及与目标值的差异标记。

### 修复与加固

- `is_scan_image_file` 要求扩展名前存在非空文件名主体（单独的 `.png` 点文件不再仅凭后缀匹配通过扫描筛选）。
- 修复 `.github/workflows/ci.yml` Release 资产打包遗漏 `web/app.js` 动态导入的 `batch_utils.mjs` 的问题，改用 `python3 -m zipfile` 打包并列出内容校验；`ci.yml` 与 `stable_check.yml` 明确覆盖 `main` push、PR 及 `v*` tag 触发，Web 构建步骤增加预生成 bundle 可复现 diff 检查与 `test_batch_utils.mjs`。

### 代码质量与测试

- 清零编译器告警（基线 `moon check --target js` 有 45 条可见 deprecation / unused / reserved-keyword / syntax 告警，实际更多被告警数量上限隐藏）：全部替换 `substring` 与 `unsafe_char_at` 为安全的切片与 `get_char`（JSON 字符串解析在异常代理项处返回 `Err` 而非 panic）、清理未用 `strconv` 依赖并复用 TIFF 常量、`method`/`member` 保留字改名。
- MoonBit 测试由 **435** 条增至 **548** 条（新增 **113** 条，含黑盒公共 API 测试 `_test.mbt` 与白盒测试 `_wbtest.mbt`），`js` 与 `wasm-gc` 及 `--release` 模式全部 548/548 通过；Web bundle 测试由 82 增至 **90** 条断言，`test_batch_utils.mjs` 46 条断言通过。
- 合规与文档：LICENSE 顶部补充 `Copyright (c) 2026 tian-tian-git`，新增 `THIRD_PARTY_NOTICES.md`，版本同步到 0.1.7，`README.md` 增补完整英文文档与生态引用说明，`README.mbt.md` 同步更新。

## [0.1.6] - 2026-12-25

### 新增

- 新增 CLI `report <file...> [--html <out.html>] [--role producer|propagator]`（`--html` 必填）独立合规 HTML 导出子命令：输出自包含单页中文报告，内联 CSS、无脚本、带 `default-src 'none'` CSP，严格转义所有动态字段；输出路径与任一输入路径词法规范化别名相同则拒绝（退出码 2）；JS CLI 另通过 `path.resolve`、Windows 大小写归一、`stat` dev/inode 与 `realpath` 拒绝符号链接/硬链接/大小写别名，防止覆盖被检文件。SHA-256 按 64 字节流式分块处理，额外内存仅最多 128 字节填充尾。报告同时列出原始文件与载体诊断明细（含 Warning），避免计数口径误读。
- 新增纯函数 `report_to_compliance_html` 与 `reports_to_compliance_html`：包含文件 SHA-256、字节大小、格式、标识出现次数、Label 值、UTC 生成时间与结构化合规 issue 列表（`code`/`severity`/`field`/`message`）。JS 与 native CLI 均通过 `@env.now()` 生成 UTC 时间戳。
- 新增纯 MoonBit 无第三方依赖 `sha256_hex`（FIPS 180-4，标准测试向量与 Node `crypto` 交叉验证）和 `epoch_ms_to_iso8601`。版本同步到 0.1.6。

## [0.1.5] - 2026-12-25

### 新增

- 新增 `ResourceLimits`（`new`/`default`/`validate`）与默认阈值常量、`sniff_container_format`、`inspect_bytes_with_limits`、`xmp_label_values_with_limits`。
- `zlib_decompress` 新增 `max_output~`（默认 16 MiB），在存储块与 Huffman literal/回引写入前检查预算，超限立即返回 `Err`；`parse_png` 新增 `max_chunks~`。
- 各容器检查器（`inspect_png/jpeg/webp/gif/tiff_occurrences`）新增可选 `limits~` 参数，XMP 解析 `xmp_scan` 限制输入长度、值数量、标签嵌套深度及未闭合 `TC260:AIGC` 失败搜索次数；`update_xmp_label` 对超限 XMP 返回 `Err`。

### 安全与边界

- 容器路由改为已知二进制 magic 优先：例如 PNG 字节即使名为 `.tiff` 也按 PNG 检查；`.tif`/`.tiff` 扩展名仅在非已知二进制 magic 时作为 TIFF 回退（保留既有测试契约）。
- 超限不 panic、不死循环：inspect 报告写入显式 Error issue；为保持既有签名兼容，旧 `xmp_label_values` 在超限时返回空数组（已在 README 已知边界明示）。版本同步到 0.1.5。

## [0.1.4] - 2026-12-25

### 新增

- 新增结构化 TC260/GB 45438 合规校验模块 `compliance.mbt`：`ComplianceIssue`（`code`/`severity`/`field`/`message`）与 `ComplianceResult`（`issues`/`passed`/`pass()`/`error_count`/`warning_count`）。
- 新增 `validate_label_compliance`、`validate_report_compliance`、`FileReport::compliance` 与 `compliance_to_json`：覆盖 Label 合法性、四个必填标识非空、producer 首次写入传播一致性、字符与 ReservedCode 格式，以及报告级无标识/多份标识/不可解析判定。
- `report_to_json_value` 与 `report_to_json` 增加可选参数 `role~`（默认 `Producer`，与 `inspect_bytes` 一致）和 `include_compliance~`（默认 `true`），在输出 JSON 对象中附加 `compliance` 字段；CLI `inspect --json`、scan 与 Web adapter 均透传角色。报告级结论同时继承已有解析/载体 Error 诊断（`TC260_E_REPORT_DIAGNOSTIC`），不与 `has_errors` 矛盾；不改变 `FileReport` 结构体字段布局。

## [0.1.3] - 2026-12-25

### 新增

- CLI 新增 `scan <directory> [--csv <out.csv>] [--role producer|propagator]`：递归扫描 PNG/JPG/JPEG/WebP/GIF/TIF/TIFF（大小写不敏感），调用统一检查并始终输出 JSON 数组到 stdout，可选写入 CSV。
- CSV 包含 `relative_path,format,occurrences,label,compliant,error` 六列，正确转义逗号、双引号、CR 和 LF；多 Label 值以 `;` 连接，错误列汇总文件级与 occurrence 级 ERROR 信息。
- 新增可复用纯函数 `csv_escape_field`、`reports_to_csv`、`scan_reports_to_json`、`inspect_scan_image` 与 `is_scan_image_file`。

### 边界与安全

- 扫描跳过符号链接条目以防越出根目录或成环，SubIFD/目录递归预算统一为 64 层；根目录不可读返回退出码 2，局部子目录/文件读取失败生成带 Error 的报告行并保留其余结果，CSV 写入失败在输出 JSON 后返回退出码 2（I/O 诊断写 stderr，stdout 保持纯 JSON）。
- 图片扩展名下实际是文本的内容在 scan 中记为 ERROR，不会被误判为解析成功。
- 版本命令字符串与 VERSION/moon.mod 同步到 0.1.3。

## [0.1.2] - 2026-12-25

### 新增

- GIF XMP Application Extension（`XMP DataXMP`）支持通过 `write_gif_xmp`、统一 `write_xmp_label`、CLI `label` 和 Web Demo 写入与显式 `dedupe`。
- XMP 按最多 255 字节子块切分并以 `0x00` 子块终止，写前为 legacy magic trailer 的输入规范化重写，非 XMP 块与非 AIGC XML 原样保留，末尾保持完整 `0x3B` trailer。
- 仅允许含 `0x2C` 图像描述符且 trailer 后无尾随字节的 GIF 写入；无图像块的 header-only GIF 仍返回 `UnsupportedWriteMode`，重复普通写入就地更新不增加 XMP 扩展份数。

## [0.1.1] - 2026-12-25

### 新增

- 新增纯 MoonBit 经典 TIFF/DNG（II/MM 字节序，magic 42）IFD0、链接 IFD、SubIFD 与 ExifIFD 有界防环遍历及 tag 700 `BYTE` XMP 提取。
- `inspect_bytes` 按 TIFF/DNG magic 或 `.tif`/`.tiff` 扩展名路由到 TIFF 检查器，报告新增 `TiffXmp` 载体类型。
- 浏览器 Web Demo 文件选择支持 `.tif`/`.tiff`；TIFF 写入明确返回 `UnsupportedWriteMode`。

## [0.1.0] - 2026-12-25

### 新增

- 实现纯 MoonBit AIGC 七字段模型、内层/外层 JSON 解析与序列化、XML 实体处理，以及 producer/propagator 角色校验。
- 实现 PNG、JPEG、WebP、GIF 和选定 UTF-8 文本载体的隐式标识检查、位置报告与唯一性诊断。
- 支持 PNG `tEXt`、压缩与未压缩 XMP `iTXt`，包含纯 MoonBit CRC32、Adler32 和 zlib/DEFLATE 解压。
- 支持 JPEG APP1 XMP、大小端 EXIF TIFF `UserComment`、COM 与 APPn 候选读取，以及 WebP 和 GIF 的 XMP 载体读取。
- 支持 PNG、JPEG、WebP 的 TC260 XMP 添加与最小区间更新；写入后重新读取并要求恰好一份可识别标识。
- 提供显式 `dedupe` 合并，仅处理重复 AIGC 副本，并保留可安全保留的其他元数据与命名空间。
- 提供文本、视觉、音频显式标识静态辅助规则及 AIGC Morse 节奏辅助函数。
- 提供人类可读、JSON、离线 HTML 和 SARIF 2.1.0 报告。
- 提供 `inspect`、`verify`、`label`、`demo` CLI 子命令，支持 JS/Node.js 与 native 文件 I/O。
- 提供本地浏览器 Web Demo、可复现 Web 构建/测试脚本，以及预生成的 `web/labeltrace-core.js` 资产。
- 添加覆盖解析、边界、写入保留、显式去重、报告、CLI 和安全约束的确定性测试。

### 安全

- 明确不提供删除、剥离、清除或隐匿 AIGC 标识的 API。
- 默认拒绝多份或跨载体冲突写入；只有显式启用 `dedupe` 才合并重复 AIGC 标识。
- 对无法安全处理的 XML、压缩 XMP、EXIF 冲突和混合内容段返回错误，不静默破坏原数据。

### 文档与工程

- 建立中文详细说明和英文摘要、功能矩阵、读写支持矩阵、法律安全边界与已知边界。
- 配置 Ubuntu/Windows 双目标 CI、Ubuntu native 测试与 CLI 烟测、Web 检查及 tag Release 资产上传。
- 使用 Apache-2.0 许可证，模块首选目标设为 `js`。

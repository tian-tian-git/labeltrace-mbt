# 独立负面评审归档

## 0.1.3 — CLI scan JSON/CSV（2026-12-25）

### 独立评审输入与发现

- 独立只读评审代理审查未提交的 `scan` 变更，结论：Critical 0，Important 3，Minor 4；确认 CSV 转义规则、扩展名覆盖、符号链接防越界/成环、JSON 恒为数组均无缺陷，既有基线测试零删改。
- 评审前本机已执行 Node CLI 端到端烟测，覆盖 5 个递归图片文件（含大写 `.TIF`、逗号文件名与逗号目录名）、1 个非图片 `.txt` 过滤、损坏 `.png` 错误行、空目录 `[]` + 仅表头 CSV、不存在根目录退出码 `2`。Windows 不允许文件名含换行控制字符，换行转义由纯函数精确单测覆盖。

### 初次发现与处置

- Important 1（扩展名为 `.png` 的纯文本被 inspect 当普通 text，产生无 Error 报告从而 `compliant=true`）：
  - 处置：新增公共纯函数 `inspect_scan_image` 供 JS/native scan 统一调用；非图片容器格式（且尚未有 Error）补充显式 `LabelTrace format detection` Error 并计入 `error_count`。新增真实 `inspect` 驱动的伪装文本 `.png` 与正常 PNG 对照测试，以及 occurrence 级字段错误进入 CSV `compliant=false` 和 `error` 列的测试。
- Important 2（单个局部子目录/entry 元数据错误丢弃全部已扫描结果；CSV 写失败跳过 JSON 输出）：
  - 处置：JS 与 native 收集器均改为返回 `(已收集文件, 局部错误列表)`，仅根目录读取失败为致命退出 `2`；局部失败追加 `format=unknown`、`compliant=false` 的 Error 报告行，保留其余文件。两端统一先输出 stdout JSON 数组再写 CSV；CSV 写失败时仍返回退出码 `2` 但 stdout JSON 完整保留。help 与 README 已说明该策略。
- Important 3（`.mbti` 未同步新 API/枚举）：按 AGENTS.md 在收口前执行 `moon info && moon fmt` 并随本提交入库。
- Minor 1（JS/native 64 层深度限制不一致、JS 先收集全部文件路径）：两端统一 `depth > 64` 记录局部错误行策略；JS 收集所有普通相对路径再在 MoonBit 侧用已单测的 `is_scan_image_file` 过滤，开销与可读性权衡记录于此。
- Minor 2（`cli_version` 与 VERSION/moon.mod 不一致、README/CHANGELOG 未同步）：`cli_version` 在功能 3 实现时已改为 0.1.3，现同步 VERSION、moon.mod、README、CHANGELOG 并补全英文摘要、功能矩阵、scan 用法、退出码表与已知边界。
- Minor 3（纯函数测试全为手造报告、缺真实 inspect 驱动测试）：新增 3 个真实 `inspect_bytes`/`build_png` 驱动测试（伪装文本、正常 PNG、非法 Label occurrence 错误）。目录递归/CSV 落盘通过 Node CLI 烟测验证，临时产物位于 gitignore 的 `_build`。
- Minor 4（`cli_join_path` 在 Linux 目录名以 `\` 结尾时少加分隔符）：新增 scan 专用 `cli_scan_join`（使用 `/` 分隔并仅在尾部已是 `/` 时不重复补），JS/native 扫描路径拼接全部改用该函数。

### 复验证据

- 复验中补充烟测曾发现 `js_io_error` 把 CSV 写失败诊断打印到 stdout，导致 stdout 在 JSON 后多出非 JSON 文本；已将 scan 的根目录/CSV I/O 错误统一改为 `eprintln`（stderr），并复测通过。
- 已实际执行并通过：`moon info && moon fmt`、`moon test --target js`（395/395）、`moon test --target wasm-gc`（395/395）、`moon check --target native cmd/main`（0 errors）、`node tools/check_boundaries.mjs`、`node tools/build_web.mjs`、`node tools/test_web.mjs`（76 assertions）。
- Node CLI 补充烟测全部通过：文本伪装 `fake.png` 在 JSON/CSV 中为 `text` 且 `compliant=false`；66 层嵌套目录产生局部超深 ERROR 行但保留根目录文件（共 3 行预期报告）且正常写 CSV；`--csv` 指向已存在目录时退出码为 2、stdout 可被 `JSON.parse` 完整解析、stderr 含 `EISDIR`；根目录不存在时退出码为 2、stdout 为空；`labeltrace version` 输出 `LabelTrace MBT 0.1.3`。
- 收口状态：Critical = 0，Important = 0。

## 0.1.2 — GIF XMP 写入与去重（2026-12-25）

### 测试阶段先行发现与修复

- 新增测试在首轮即捕获严重实现缺陷：`gif_write_scan` 的 `0x2C` 分支推进了 reader 但漏把图像块 raw bytes 放入输出 `items`，导致首次写入丢失图像块、局部色表并在第二次写入时被无图像策略拒绝。已修复 `b'\x2c'` 分支原样入列，并在新增测试中断言 `gif_test_image()`、局部色表原字节仍在输出中。

### 独立评审输入与发现

- 独立只读评审代理审查未提交的 GIF 写入变更，结论：Critical 0，Important 2，Minor 4；基线测试文件 `inspect_wbtest.mbt` 零改动。评审确认 header-only GIF 返回 `UnsupportedWriteMode` 的策略诚实合理，兼容了锁定旧行为的基线测试与真实图片 GIF 的写入需求。

### 处置

- Important 1（Web bundle 未重建、Web 测试未覆盖 GIF 写入）：收口前执行 `node tools/build_web.mjs` 重建 `web/labeltrace-core.js`；在 `tools/test_web.mjs` 新增 3 条真实 bundle GIF 首次写入、重复就地更新、单一 `XMP DataXMP` 标识与 `0x3B` trailer 断言。
- Important 2（`pkg.generated.mbti` 未同步 `write_gif_xmp`）：收口前执行 `moon info && moon fmt` 并纳入同一提交。
- Minor 1（README/doc 未说明无图像 GIF 不可写、物理扩展与 AIGC 份数差异）：已同步 `write_gif_xmp` doc、`README.md` 英文摘要/读写矩阵/已知边界和 CHANGELOG。
- Minor 2（多扩展 dedupe 后物理 XMP 头可多于 1）：明确语义为 AIGC 标识去重且保留非 AIGC XML 扩展（与 WebP 一致），重复写入单一已带标 GIF 仍保持 1 个物理 `XMP DataXMP` 扩展；文档与测试分别锁定。
- Minor 3（跨模块剥离失败被归为 `InvalidFormat`）：在 GIF 侧把该错误包装为含 `Duplicate` 的消息，经既有 `inspect_write_error` 映射为 `DuplicateLabel`。
- Minor 4（GCE/NETSCAPE 逐字节保留未直测、`scratch` 重复解析）：新增 GCE 与 NETSCAPE 原始字节保留测试；`scratch` 为复用既有边界解析器付出的线性开销，无功能影响，保留。

### 复验证据

- 已实际执行并通过：`moon info && moon fmt`、`moon test --target js`（386/386）、`moon test --target wasm-gc`（386/386）、`node tools/check_boundaries.mjs`、`node tools/build_web.mjs`、`node tools/test_web.mjs`（76 assertions）。
- Node CLI 实测烟测：对含图像块的 GIF 连续执行两次 `moon run --target js cmd/main -- label ...`，产物末尾为 `0x3B`、物理 `XMP DataXMP` 标识数为 1、`inspect --json` 报告 `occurrence_count=1` 且第二次 `ProduceID` 生效。
- 收口状态：Critical = 0，Important = 0。

---

# 历史评审

本文档记录各里程碑收口前的独立负面评审发现、处置和复验证据。严重级别分为 Critical / Important / Minor；Critical 与 Important 清零后才允许收口。

## 0.1.1 — TIFF/DNG IFD0 XMP 提取（2026-12-25）

### 独立评审输入

- 基线：`moon test --target js` 与 `moon test --target wasm-gc` 均为 367/367 通过。
- 独立只读评审代理审查 `tiffx.mbt`、`inspect.mbt`、`model.mbt`、`report.mbt`、`tiffx_wbtest.mbt`。初次评审结论：Critical 0，Important 4，Minor 4。

### 初次发现与处置

- Important 1（子 IFD 越界/超深导致已解析 XMP 被丢弃，且无标识时追加误导性 Info）：
  - 处置：拆出内部 `tiffx_scan_xmp` 按 IFD/entry 隔离错误并保留已提取 XMP；`inspect_tiff_occurrences` 使用扫描结果继续解析有效包；`extract_tiff_xmp` 对纯提取调用仍返回首个结构错误。曾尝试在无标识且有 Error 时不追加 Info，但基线 `report_wbtest.mbt:359` 明确锁定 `issues.length()==2` 的既有报告契约，故恢复原契约并保留“有效标识不因后续坏 IFD 丢失”的核心修复。
- Important 2（128 全局 IFD 上限与数组 `count <= 128` 差一矛盾，且误伤多页 TIFF）：
  - 处置：单个 SubIFD 指针数组预算独立为 1024 项，全局唯一 IFD 预算提高到 4096；页链 `next_ifd` 不消耗 SubIFD 深度预算。补充 150 页链接链测试与预算分支直测。
- Important 3（`pkg.generated.mbti` 未更新）：
  - 处置：按 AGENTS.md 在提交前执行 `moon info && moon fmt` 并纳入同一提交。
- Important 4（SubIFD 多指针偏移数组、ExifIFD、MM 内联、预算拒绝分支未测）：
  - 处置：新增大端多指针 SubIFD 数组、ExifIFD、MM 内联 XMP、150 页链、全局 IFD 预算与数组预算拒绝测试；深度测试断言错误文本含 `maximum SubIFD depth`；测试容器改为按声明偏移精确放置，避免重叠偏移夹具错位。
- Minor 1（TIFF 写入被归类为 `InvalidFormat`）：已改为返回 `UnsupportedWriteMode` 并加测试。
- Minor 2（DNG/BigTIFF 文案可能过度承诺、README 未同步）：已在 magic 错误中明确 BigTIFF 不支持；README 功能矩阵、读写矩阵、英文摘要、已知边界和 Web 文件选择均已同步。
- Minor 3（空 tag 700 仅产生无标识结果）：保留与现有 GIF 空 XMP 一致的行为，记录为已知边界。
- Minor 4（Web 未同步）：已更新 `web/index.html`、`web/app.js`，并通过构建脚本重建 `web/labeltrace-core.js`、运行 Web 测试复验。

### 复验证据

- 已实际执行并通过：`moon info && moon fmt`、`moon test --target js`（380/380）、`moon test --target wasm-gc`（380/380）、`node tools/check_boundaries.mjs`、`node tools/build_web.mjs`、`node tools/test_web.mjs`（73 assertions）。
- 收口状态：Critical = 0，Important = 0。

## 0.1.4 — 结构化 TC260 合规校验（2026-12-25）

### 独立评审输入

- 基线：395/395（JS 与 wasm-gc）。独立只读评审代理审查 `compliance.mbt`、`compliance_wbtest.mbt`、`report.mbt` 及调用方 diff，初次结论：Critical 0，Important 2，Minor 4。

### 初次发现与处置

- Important 1（报告已有解析/载体 Error 被忽略，出现 `has_errors=true` 但 `compliance.pass=true` 的矛盾）：已修复。`validate_report_compliance` 汇总 `report.issues` 与 `occurrence.issues` 中的 Error 诊断（按 field 去重避免与七字段规则重复），以 `TC260_E_REPORT_DIAGNOSTIC` 计入失败；补容器 CRC 错误与缺失 ReservedCode1 解析错误的回归测试。
- Important 2（报告级默认 `Propagator` 与 `inspect_bytes`/CLI 默认 `Producer` 分裂，且 CLI/Web/scan 序列化丢 `role`）：已修复。报告级入口统一默认 `Producer`，`cli_json_reports`/`scan_reports_to_json`/Web adapter 均透传角色；补 `role` 参数改变首写结论的测试。
- Minor 1（首写抑制只看传播侧非空）：已同时要求来源侧非空，补 `content_producer=""` 抑制测试。
- Minor 2（Label 非法值叠加字符集报错、ReservedCode 同字段 Error+Warning 冗余及文案语气）：非法 Label 不再跑通用字符集检查；ReservedCode 有控制字符 Error 时不再叠 Warning，文案改为建议性表述。
- Minor 3（“可选字段”无开关）：`report_to_json_value`/`report_to_json` 增加 `include_compliance~ : Bool = true`，`false` 时省略 `compliance` 键并加测试。
- Minor 4（测试盲区）：已补 JSON `issues[0]` 的 `code`/`severity`/`field`/`message` 四键断言、首写空值抑制、角色透传与既有 Error 继承断言；清理重复断言。

### 复验证据

- 已实际执行并通过：`moon info && moon fmt`、`moon test --target js`（406/406，返回码 0）、`moon test --target wasm-gc`（406/406，返回码 0）、`moon check --target native cmd/main`（0 errors）、`node tools/check_boundaries.mjs`、`node tools/build_web.mjs`、`node tools/test_web.mjs`（76 assertions）。
- 收口状态：Critical = 0，Important = 0。未改动任何既有测试断言；无任何删除/剥离/隐匿 AIGC 标识 API。

## 0.1.5 — Magic 嗅探与解析资源上限加固（2026-12-25）

### 独立评审输入

- 基线：406/406（JS 与 wasm-gc）。独立只读评审代理审查 `inflate.mbt`、`xmpx.mbt`、各容器模块、`limits.mbt`、`limits_wbtest.mbt` diff，并用编译产物只读复现问题。初次结论：Critical 0，Important 2，Minor 6。

### 初次发现与处置

- Important 1（XMP `max_depth` 可被错配 `</b>` 递减绕过、或被 `<TC260:AIGC>` 配对后整段跳过的内部深嵌套绕过）：已修复。改为真实开标签名栈 `open_tags`（仅同名闭合出栈，错配闭合不出栈，栈超 `max_depth` 立即报错），新增 `xmp_interior_max_depth` 对跳过的 AIGC 内部区间线性扫描最大相对深度；补两种绕过负面测试。
- Important 2（`xmp_label_values` 超限返回 `[]` 导致 PNG/WebP/JPEG writer 把超限包当作无标签包复制，写后校验漏放 fail-open）：已修复。PNG `png_read_xmp_carrier` 改用 `xmp_values_for_limits` 并在 `Err` 时返回 `Err`；WebP 写前统计和去重后检查改用 checked 版本返回 `Err`；JPEG 写前对所有 APP1 XMP 做 `xmp_values_for_limits` 预检；PNG/JPEG/`write_xmp_label` 写后检查显式拒绝 `"LabelTrace resource limits"` Error。补三格式 `dedupe=false/true` 下 writer 与 `write_xmp_label` 全部返回 `Err` 的测试。
- Minor 1（TIFF 内部 16/4096 上限钳制未在字段注释体现）：已在 `limits.mbt` 字段注释与 README 明示 `min` 关系。
- Minor 2（`xmp_has_label` 在超限时与 `xmp_label_values` 不一致）：已统一基于 `xmp_label_values_with_limits` 结果，补一致性测试。
- Minor 3（限额错误 `clause` 不一致）：PNG/JPEG 容器预算超限改用 `"LabelTrace resource limits"`（与非限额格式错误区分）。
- Minor 4（`inspect_bytes_with_limits` 重复 UTF-8 decode）：已改为单次 `detect_file_format` 结果匹配。
- Minor 5（`failed_aigc_closes` 与大 `max_depth` 耦合）：预算独立钳制为 `min(max_depth, 64)`。
- Minor 6（测试缺口）：补跨多 stored 块累计超限、`max_output=0` 空流成功、错配闭合/AIGC 内部深嵌套、超限第二 XMP 包写入拒绝等测试。

### 复验证据

- 已实际执行并通过：`moon info && moon fmt`、`moon test --target js`（419/419，返回码 0）、`moon test --target wasm-gc`（419/419，返回码 0）、`moon check --target native cmd/main`（0 errors）、`node tools/check_boundaries.mjs`、`node tools/build_web.mjs`、`node tools/test_web.mjs`（76 assertions）。
- 收口状态：Critical = 0，Important = 0。未改动任何既有测试断言；无任何删除/剥离/隐匿 AIGC 标识 API。

## 0.1.6 — 独立 HTML 合规报告导出（2026-12-25）

### 独立评审输入

- 基线：419/419（JS 与 wasm-gc）。独立只读评审代理审查 `sha256.mbt`、`html_report.mbt`、`cli.mbt`、`cmd/main/*` 与测试，并用 Node `vm` 对照 `crypto`/`Date` 及实际 CLI 复现问题。初次结论：Critical 0，Important 1，Minor 3。

### 初次发现与处置

- Important 1（`./victim` vs `victim` 等路径别名可绕过字符串全等检查覆盖输入文件，实测覆盖成功，与 help 中 `never overwrites inputs` 冲突）：已修复。解析期用 `cli_canonical_path_string`/`cli_paths_lexically_equal` 规范化 `.`/`..`/重复斜杠/正反斜杠别名（白盒单测覆盖）；JS CLI 新增 `node_paths_alias`（`path.resolve` 规范化、Windows 大小写归一、`statSync` dev/inode 实体比对、`realpathSync` 比对）在写前拒绝并返回退出码 2；native 由解析期词法规范化覆盖（符号链接/硬链接别名不解析已在 README 已知边界明示）。help 文案改为准确表述 `rejects input path aliases`。实测 `./.../a/../` 别名与硬链接别名均退出 2 且原文件 SHA-256 不变。
- Minor 1（`epoch_ms_to_iso8601` 文档未注明 UInt64 非负范围，年份 >=10000 缺 `+` 前缀）：已注明非负 epoch 毫秒，年份 >9999 输出 `+` 六位补零扩展年，补 `253402300800000UL` -> `+010000-01-01T00:00:00.000Z` 测试。
- Minor 2（合规 Issue 表只含 Error 与折叠项，与上方警告计数口径易误读）：摘要标签改为“文件报告错误/警告诊断数”，并新增“载体原始诊断”与“文件原始诊断明细”完整列出含 Warning 的原始诊断（全部 HTML 转义），补 Warning 明细断言。
- Minor 3（SHA-256 全量复制 `Bytes` 到 `Array[Byte]` 内存放大）：重构为 `sha256_compress` 直接按 64 字节块流式读取输入，仅分配最多 128 字节填充尾（O(1) 额外内存）。用 Node `crypto` 对 16 种随机长度（0/55/56/57/63/64/65/119/120/127/128/129/1000/65536/100000 等）交叉验证全部一致。

### 复验证据

- 已实际执行并通过：`moon info && moon fmt`、`moon test --target js`（428/428，返回码 0）、`moon test --target wasm-gc`（428/428，返回码 0）、`moon check --target native cmd/main`（0 errors；本机无 C 编译器未做 native 链接运行）、`node tools/check_boundaries.mjs`、`node tools/build_web.mjs`、`node tools/test_web.mjs`（76 assertions）。
- CLI 端到端烟测（Node 直接运行编译产物）：导出成功 rc=0，HTML 内 SHA-256 与 `node:crypto` 完全一致；输入路径别名与硬链接别名拒绝 rc=2 且原文件哈希不变；参数错误/缺文件返回 2。
- 收口状态：Critical = 0，Important = 0。未改动任何既有测试断言；无任何删除/剥离/隐匿 AIGC 标识 API。

# 独立负面评审归档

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

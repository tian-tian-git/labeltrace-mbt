# 独立负面评审归档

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

# check_single 示例

演示最小检查流程：对一份图片字节调用 `inspect_bytes`，再用 `render_human_report` 与 `report_to_json` 输出人类可读报告和 JSON 报告（含 `Label` 七字段、唯一性、条款诊断与合规字段）。

## 输入样本生成方式

示例在内存中调用库内置的 `demo_files()` 取得 `labelled.png`（已含一份规范 TC260 XMP 标识的 1×1 PNG），无需预先准备图片，也不会读写磁盘。

如需在磁盘生成更多演示图片供 CLI 使用，可运行：

```bash
moon run --target js cmd/main -- demo _build/example_demo
moon run --target js cmd/main -- inspect _build/example_demo/labelled.png --json
```

## 直接运行

在项目根目录执行：

```bash
moon run --target js examples/check_single
# 或使用默认目标（moon.mod 中 preferred_target = "js"）：
moon run examples/check_single
```

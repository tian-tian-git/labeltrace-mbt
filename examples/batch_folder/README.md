# batch_folder 示例

演示批量图片检查与汇总导出：对每个文件调用 `inspect_scan_image`（与 CLI `scan` 相同的检查入口），再用 `scan_reports_to_json` 生成 JSON 数组、`reports_to_csv` 生成 RFC 4180 转义 CSV。示例只读字节、不修改任何输入文件。

## 输入样本生成方式

示例在内存中遍历 `demo_files()` 并用 `is_scan_image_file` 筛选图片（`clean.png`、`labelled.png`、`duplicate.png`、`other-metadata.jpeg`），以虚拟相对路径 `virtual-folder/<文件名>` 运行检查，因此不依赖磁盘目录、跨 `js` / `wasm-gc` 均可编译。

如需扫描真实磁盘目录：

1. 用 CLI 生成演示目录：`moon run --target js cmd/main -- demo _build/example_demo`
2. 扫描该目录：`moon run --target js cmd/main -- scan _build/example_demo --csv _build/example_demo/scan.csv`

## 直接运行

在项目根目录执行：

```bash
moon run --target js examples/batch_folder
```

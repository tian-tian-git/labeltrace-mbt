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

## 预期输出

退出码为 `0`。第一行输出包含 4 个元素的 JSON 数组，随后输出 CSV 表头与 4 行记录：

```text
relative_path,format,occurrences,label,compliant,error
virtual-folder/clean.png,png,0,,true,
virtual-folder/labelled.png,png,1,1,true,
virtual-folder/duplicate.png,png,2,1;1,false,The file contains 2 implicit AIGC labels; exactly one is required. ...
virtual-folder/other-metadata.jpeg,jpeg,1,1,true,
```

注意两种口径差异：`clean.png` 无隐式标识，在报告诊断中属于 INFO（无 ERROR），因此 CSV 的 `compliant` 列为 `true`；而 JSON 中结构化合规字段 `compliance.pass` 按“必须有恰好 1 份标识”判定为 `false`（`TC260_E_NO_LABEL`）。

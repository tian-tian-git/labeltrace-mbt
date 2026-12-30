# LabelTrace MBT 可运行示例（Runnable Examples）

本目录包含三个开箱即用的 MoonBit 可执行包。它们的输入样本全部在内存中生成（调用库内置的 `minimal_png()` 与 `demo_files()`），**不依赖任何本机外部路径或私有图片文件**，克隆仓库后即可一条命令运行，退出码均为 `0`。

项目根目录（含 `moon.mod` 的目录）下执行：

| 示例 | 运行命令 | 演示的核心 API | 预期关键输出 |
| --- | --- | --- | --- |
| [`check_single`](check_single/README.md) | `moon run --target js examples/check_single` | `inspect_bytes`、`render_human_report`、`report_to_json` | `Source: demo/labelled.png`、`Occurrences: 1; unique: yes`，JSON 末尾含 `"compliance":{"pass":true,...}` |
| [`batch_folder`](batch_folder/README.md) | `moon run --target js examples/batch_folder` | `demo_files`、`is_scan_image_file`、`inspect_scan_image`、`scan_reports_to_json`、`reports_to_csv` | 首行 JSON 数组（4 个虚拟文件），末尾 CSV 含 `virtual-folder/labelled.png,png,1,1,true,` |
| [`label_and_verify`](label_and_verify/README.md) | `moon run --target js examples/label_and_verify` | `minimal_png`、`write_xmp_label`、`inspect_bytes` | 首行 `verified=true idempotent=true` |

## 双目标验证

三个示例的代码均为纯库调用，不依赖文件系统，已实测可在 `js` 与 `wasm-gc` 两个目标下编译运行：

```bash
# 默认目标即 js（moon.mod 中 preferred_target = "js"）
moon run examples/check_single

# 显式指定目标
moon run --target js examples/check_single
moon run --target js examples/batch_folder
moon run --target js examples/label_and_verify

# wasm-gc 目标也可直接运行
moon run --target wasm-gc examples/label_and_verify
```

## 如何用外部工程引用本库

在消费方 `moon.mod` 中通过 `moon add tian-tian-git/labeltrace-mbt` 添加依赖（或手动写 `"tian-tian-git/labeltrace-mbt@0.1.8"`），在消费方包的 `moon.pkg` 中导入根包：

```moonbit nocheck
import {
  "tian-tian-git/labeltrace-mbt" @lib,
}
```

然后在包内调用 `@lib.inspect_bytes(...)`、`@lib.write_xmp_label(...)` 等公开函数。本仓库内 `examples/*` 正是用同样的 `moon.pkg` 导入方式引用根包并全部实测跑通的。

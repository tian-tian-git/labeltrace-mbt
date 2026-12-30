# label_and_verify 示例

演示规范写入与写后回读验证：用 `minimal_png()` 合成无标识 PNG，通过 `write_xmp_label` 写入一份 TC260 XMP 七字段标识，再用 `inspect_bytes` 确认恰好 1 份标识且无 ERROR 诊断，并验证相同标签重复写入字节幂等。

本项目不提供删除或剥离标识的接口；该示例仅做「添加/规范更新 + 验证」。

## 输入样本生成方式

输入完全在内存中生成：`minimal_png()` 提供合法的 1×1 PNG，七字段 `AigcLabel` 在代码中显式构造（producer 与 propagator 字段一致，符合首次写入规则）。不需要外部图片或磁盘文件。

## 直接运行

在项目根目录执行：

```bash
moon run --target js examples/label_and_verify
```

## 预期输出

退出码为 `0`。首行输出：

```text
verified=true idempotent=true
```

随后人类可读报告显示 `Source: labelled.png`、`Size: 705 bytes`、`Occurrences: 1; unique: yes`、`Errors: 0; warnings: 0`，字段 `ContentProducer` 与 `PropagateID` 分别为 `EXAMPLE-PRODUCER` 与 `EXAMPLE-CONTENT-001`。

如需改用磁盘文件走完整 CLI 流程，可先用 `moon run --target js cmd/main -- demo _build/example_demo` 生成样本，再执行 `label` 和 `verify` 子命令。

# tian-tian-git/labeltrace-mbt

**LabelTrace MBT** is a dependency-free, 100% native MoonBit toolkit for GB 45438—2025 and TC260-PG-20259A AIGC implicit metadata labels (图片文件元数据隐式标识). The core engine compiles to both `js` and `wasm-gc`; the CLI and the offline browser Web Demo share the same MoonBit core package.

- **Full bilingual documentation (English + 中文详细说明): [README.md](README.md)**
- **Repository**: <https://github.com/tian-tian-git/labeltrace-mbt>
- **License**: Apache-2.0 ([LICENSE](LICENSE)) · Third-party notices: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)

## Package usage / 包引用

In a consumer module's `moon.mod`:

```toml
import {
  "tian-tian-git/labeltrace-mbt@0.1.7",
}
```

In the consumer package's `moon.pkg` (alias `@lib` shown, matching `examples/` in this repository):

```moonbit nocheck
///|
import {
  "tian-tian-git/labeltrace-mbt" @lib,
}
```

Minimal core API usage:

```moonbit nocheck
let label = @lib.AigcLabel::new(
  "1", "example_producer_001", "example_produce_001",
  "example_producer_001", "example_produce_001",
)
match @lib.write_xmp_label(@lib.minimal_png(), label, false, role=@lib.Role::Producer) {
  Ok(bytes) => {
    let report = @lib.inspect_bytes(bytes, role=@lib.Role::Producer)
    // report.occurrences.length() == 1 and report.compliance().pass()
    println(report.compliance().pass().to_string())
  }
  Err(error) => println(@lib.write_error_message(error))
}
```

## Design boundary / 设计边界

This package intentionally provides **no API to delete, strip, erase, or conceal AIGC labels** (呼应《人工智能生成合成内容标识办法》第十条). Only read, validate, add, minimally update TC260 XMP, and explicit `dedupe` consolidation of duplicate AIGC label copies are supported. Non-AIGC XMP namespaces and ordinary metadata are preserved.

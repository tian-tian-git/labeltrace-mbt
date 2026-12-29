///|
fn html_test_count(haystack : String, needle : String) -> Int32 {
  let mut count = 0
  let mut pos = 0
  while pos + needle.length() <= haystack.length() {
    if haystack[pos:].to_owned().has_prefix(needle) {
      count += 1
      pos += needle.length()
    } else {
      pos += 1
    }
  }
  count
}

///|
fn html_test_report() -> FileReport {
  {
    source: "labelled.png",
    file_format: "png",
    file_size: 512,
    occurrences: [
      {
        profile: Tc260Xmp,
        location: "PNG iTXt chunk",
        encoding: XmpInnerJson,
        label: Some(
          AigcLabel::new("2", "PRODUCER-X", "PID-42", "PRODUCER-X", "PID-42"),
        ),
        issues: [],
        needs_decompression: false,
      },
    ],
    issues: [],
    error_count: 0,
    warning_count: 0,
  }
}

///|
test "sha256_hex matches FIPS 180-4 standard vectors" {
  assert_eq(
    sha256_hex(b""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_hex(b"abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_hex(b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  assert_eq(
    sha256_hex(
      b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
    ),
    "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1",
  )
}

///|
test "epoch_ms_to_iso8601 formats epoch leap day and fractional milliseconds" {
  assert_eq(epoch_ms_to_iso8601(0UL), "1970-01-01T00:00:00.000Z")
  assert_eq(epoch_ms_to_iso8601(1704067200000UL), "2024-01-01T00:00:00.000Z")
  assert_eq(epoch_ms_to_iso8601(1582934400000UL), "2020-02-29T00:00:00.000Z")
  assert_eq(epoch_ms_to_iso8601(4107542400123UL), "2100-03-01T00:00:00.123Z")
}

///|
test "compliance HTML is self-contained Chinese page with all key fields" {
  let report = html_test_report()
  let hash = sha256_hex(b"file-bytes")
  let html = report_to_compliance_html(
    report,
    file_hash=hash,
    generated_at="2025-09-01T08:30:00.000Z",
  )
  assert_true(html.contains("<!doctype html>"))
  assert_true(html.contains("<html lang=\"zh-CN\">"))
  assert_true(html.contains("<style>"))
  assert_true(html.contains("LabelTrace AIGC 隐式标识合规报告"))
  assert_true(html.contains("labelled.png"))
  assert_true(html.contains("文件哈希（SHA-256）"))
  assert_true(html.contains(hash))
  assert_true(html.contains("文件大小（字节）"))
  assert_true(html.contains("512"))
  assert_true(html.contains("文件格式"))
  assert_true(html.contains("标识出现次数"))
  assert_true(html.contains("Label 值"))
  assert_true(html.contains("<td>2</td>"))
  assert_true(html.contains("生成时间（UTC）"))
  assert_true(html.contains("2025-09-01T08:30:00.000Z"))
  assert_true(html.contains("合规 Issue 列表"))
  assert_true(html.contains("合规提示"))
  assert_true(html.contains("不构成执法认证结论"))
  assert_true(html.contains("切勿删除、清除或隐匿法定 AI 标识"))
  assert_true(html.has_suffix("</html>"))

  assert_true(!html.contains("<script"))
  assert_true(!html.contains("<link"))
  assert_true(!html.contains("<img"))
  assert_true(!html.contains("<iframe"))
  assert_true(!html.contains("@import"))
  assert_true(!html.contains("url("))
  assert_true(html.contains("default-src 'none'"))
}

///|
test "compliance HTML lists structured issues for invalid label and errors" {
  let bad_label = AigcLabel::new("9", "", "PID", "P", "PID")
  let report = {
    ..html_test_report(),
    occurrences: [
      {
        profile: Tc260Xmp,
        location: "XMP",
        encoding: XmpInnerJson,
        label: Some(bad_label),
        issues: [],
        needs_decompression: false,
      },
    ],
    issues: [Issue::new(Error, "CRC", "Broken chunk CRC.", location="iTXt")],
    error_count: 1,
    warning_count: 0,
  }
  let html = report_to_compliance_html(report)
  assert_true(html.contains("<td>未通过</td>"))
  assert_true(html.contains("<code>TC260_E_LABEL_VALUE</code>"))
  assert_true(html.contains("<code>TC260_E_PRODUCER_EMPTY</code>"))
  assert_true(html.contains("<code>TC260_E_REPORT_DIAGNOSTIC</code>"))
  assert_true(html.contains("<td>Label</td>"))
  assert_true(html.contains("<td>ContentProducer</td>"))
  assert_true(html.contains("Broken chunk CRC."))
}

///|
test "compliance HTML strictly escapes XSS in every user or file field" {
  let payload = "<script>alert('xss')</script><img src=x onerror=alert(2)>"
  let label = AigcLabel::new(
    "1",
    payload,
    payload,
    payload,
    payload,
    reserved_code1=payload,
    reserved_code2="\"><svg onload=alert(3)>",
  )
  let report : FileReport = {
    source: payload + ".png",
    file_format: payload,
    file_size: 7,
    occurrences: [
      {
        profile: Tc260Xmp,
        location: payload,
        encoding: XmpInnerJson,
        label: Some(label),
        issues: [],
        needs_decompression: false,
      },
    ],
    issues: [Issue::new(Error, "Custom", payload, location="<b>evil</b>")],
    error_count: 1,
    warning_count: 0,
  }
  let html = report_to_compliance_html(
    report,
    file_hash=payload,
    generated_at=payload,
  )
  assert_true(!html.contains("<script>"))
  assert_true(!html.contains("<img"))
  assert_true(!html.contains("<svg"))
  assert_true(!html.contains("<b>evil</b>"))
  assert_true(
    html.contains("&lt;script&gt;alert(&#39;xss&#39;)&lt;/script&gt;"),
  )
  assert_true(html.contains("&lt;svg onload=alert(3)&gt;"))
}

///|
test "reports_to_compliance_html bundles multiple reports without nested html" {
  let r1 = html_test_report()
  let r2 = { ..html_test_report(), source: "second.jpg", file_format: "jpeg", }
  let h1 = sha256_hex(b"first")
  let h2 = sha256_hex(b"second")
  let html = reports_to_compliance_html(
    [r1, r2],
    hashes=[h1, h2],
    generated_at="2025-09-01T00:00:00.000Z",
  )
  assert_eq(html_test_count(html, "<!doctype html>"), 1)
  assert_eq(html_test_count(html, "<html lang=\"zh-CN\">"), 1)
  assert_eq(html_test_count(html, "</html>"), 1)
  assert_true(html.contains("labelled.png"))
  assert_true(html.contains("second.jpg"))
  assert_true(html.contains(h1))
  assert_true(html.contains(h2))
  assert_true(html.contains("2025-09-01T00:00:00.000Z"))
}

///|
test "CLI report subcommand parses flags and rejects unsafe arguments" {
  assert_true(
    parse_cli([
      "report", "a.png", "b.jpg", "--html", "out.html", "--role", "propagator",
    ]) ==
    Ok(
      Report({
        files: ["a.png", "b.jpg"],
        output: "out.html",
        role: Propagator,
      }),
    ),
  )
  assert_true(parse_cli(["report", "--html", "out.html"]) is Err(_))
  assert_true(parse_cli(["report", "a.png"]) is Err(_))
  assert_true(parse_cli(["report", "a.png", "--html"]) is Err(_))
  assert_true(parse_cli(["report", "a.png", "--html", ""]) is Err(_))
  assert_true(
    parse_cli(["report", "a.png", "--html", "1.html", "--html", "2.html"])
    is Err(_),
  )
  assert_true(
    parse_cli(["report", "a.png", "--html", "o.html", "--json"]) is Err(_),
  )
  assert_true(parse_cli(["report", "a.png", "--html", "a.png"]) is Err(_))
  assert_true(cli_help().contains("labeltrace report"))
}

///|
test "cli lexical path alias check blocks dot and dotdot input overwrite" {
  assert_true(cli_paths_lexically_equal("./a.png", "a.png"))
  assert_true(cli_paths_lexically_equal("dir/../a.png", "a.png"))
  assert_true(cli_paths_lexically_equal("dir//./a.png", "dir/a.png"))
  assert_false(cli_paths_lexically_equal("other/a.png", "a.png"))
  assert_true(parse_cli(["report", "a.png", "--html", "./a.png"]) is Err(_))
  assert_true(
    parse_cli(["report", "dir/x.png", "--html", "dir/../dir/x.png"]) is Err(_),
  )
  assert_eq(
    epoch_ms_to_iso8601(253402300800000UL),
    "+010000-01-01T00:00:00.000Z",
  )
}

///|
test "compliance HTML renders original warnings alongside compliance issues" {
  let report = {
    ..html_test_report(),
    issues: [
      Issue::new(
        Warning,
        "Test clause",
        "Metadata warning detail here.",
        location="chunk",
      ),
    ],
    warning_count: 1,
  }
  let html = report_to_compliance_html(report)
  assert_true(html.contains("文件报告警告诊断数"))
  assert_true(html.contains("文件原始诊断明细"))
  assert_true(html.contains("Metadata warning detail here."))
}

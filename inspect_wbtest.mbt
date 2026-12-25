///|
fn inspect_test_label() -> AigcLabel {
  AigcLabel::new("1", "producer", "produce-1", "producer", "produce-1")
}

///|
fn inspect_test_forwarded_label() -> AigcLabel {
  AigcLabel::new("2", "producer", "produce-2", "propagator", "propagate-2")
}

///|
fn inspect_test_text_chunk(label : AigcLabel) -> (String, Bytes) {
  ("tEXt", b"AIGC\x00" + @utf8.encode(label_to_json(label, outer=true)))
}

///|
fn inspect_test_double_png() -> Bytes {
  build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    (
      "IDAT", b"\x78\x01\x01\x05\x00\xfa\xff\x00\x00\x00\x00\x00\x00\x05\x00\x01",
    ),
    inspect_test_text_chunk(inspect_test_label()),
    inspect_test_text_chunk(inspect_test_forwarded_label()),
    ("IEND", b""),
  ])
}

///|
fn inspect_test_webp() -> Bytes {
  build_webp_container([("VP8L", b"\x01\x02")])
}

///|
fn inspect_test_gif() -> Bytes {
  b"GIF89a\x01\x00\x01\x00\x00\x00\x00\x3b"
}

///|
fn inspect_test_expected_errors(report : FileReport) -> Int32 {
  let mut count = 0
  for issue in report.issues {
    if issue.severity is Error {
      count += 1
    }
  }
  for occurrence in report.occurrences {
    for issue in occurrence.issues {
      if issue.severity is Error {
        count += 1
      }
    }
  }
  count
}

///|
test "inspect detects PNG signature" {
  assert_eq(detect_file_format(minimal_png()), "png")
}

///|
test "inspect detects JPEG SOI" {
  assert_eq(detect_file_format(b"\xff\xd8\xff\xd9"), "jpeg")
}

///|
test "inspect detects WebP RIFF form" {
  assert_eq(detect_file_format(inspect_test_webp()), "webp")
}

///|
test "inspect detects GIF87a and GIF89a" {
  assert_eq(detect_file_format(b"GIF87a"), "gif")
  assert_eq(detect_file_format(inspect_test_gif()), "gif")
}

///|
test "inspect detects UTF-8 text" {
  assert_eq(detect_file_format(@utf8.encode("普通文本")), "text")
}

///|
test "inspect rejects unknown binary signature" {
  assert_eq(detect_file_format(b"\xff\x00\x81"), "unknown")
  assert_eq(detect_file_format(b""), "unknown")
}

///|
test "inspect no-label PNG adds informational issue" {
  let report = inspect_bytes(minimal_png())
  assert_eq(report.occurrences.length(), 0)
  assert_eq(report.error_count, 0)
  assert_eq(report.issues.length(), 1)
  assert_true(report.issues[0].severity is Info)
  assert_true(!report.has_errors())
}

///|
test "inspect reads one PNG text label" {
  let data = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("IDAT", b"\x01\x02\x03"),
    inspect_test_text_chunk(inspect_test_label()),
    ("IEND", b""),
  ])
  let report = inspect_bytes(data)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].label == Some(inspect_test_label()))
  assert_true(report.occurrences[0].profile is PngTextKeyword)
  assert_eq(report.error_count, 0)
}

///|
test "inspect duplicate labels include readable locations" {
  let report = inspect_bytes(inspect_test_double_png())
  assert_eq(report.occurrences.length(), 2)
  assert_true(report.has_errors())
  let mut found = false
  for issue in report.issues {
    if issue.clause == "GB 45438-2025 6.1c" {
      found = true
      assert_true(issue.message.contains("Locations:"))
      assert_true(issue.message.contains(report.occurrences[0].location))
      assert_true(issue.location.contains(report.occurrences[1].location))
    }
  }
  assert_true(found)
}

///|
test "inspect error count includes occurrence field errors" {
  let invalid = AigcLabel::new("0", "producer", "", "producer", "")
  let report = inspect_bytes(@utf8.encode(label_to_json(invalid, outer=true)))
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.error_count >= 3)
  assert_eq(report.error_count, inspect_test_expected_errors(report))
  assert_true(report.has_errors())
}

///|
test "inspect error count includes file parsing issues" {
  let report = inspect_bytes(png_signature() + b"\x00\x01")
  assert_eq(report.occurrences.length(), 0)
  assert_eq(report.error_count, inspect_test_expected_errors(report))
  assert_true(report.error_count >= 1)
  assert_true(report.has_errors())
}

///|
test "inspect warning count includes occurrence warnings" {
  let label = AigcLabel::new("1", "生成者", "id", "生成者", "id")
  let report = inspect_bytes(@utf8.encode(label_to_json(label)))
  assert_eq(report.error_count, 0)
  assert_true(report.warning_count >= 2)
}

///|
test "inspect producer enforces first-write equality" {
  let report = inspect_bytes(
    @utf8.encode(label_to_json(inspect_test_forwarded_label())),
    role=Producer,
  )
  assert_eq(report.error_count, 2)
  assert_true(report.has_errors())
}

///|
test "inspect propagator accepts different forwarding fields" {
  let report = inspect_bytes(
    @utf8.encode(label_to_json(inspect_test_forwarded_label())),
    role=Propagator,
  )
  assert_eq(report.error_count, 0)
  assert_true(!report.has_errors())
}

///|
test "inspect text reads GB outer JSON" {
  let report = inspect_bytes(
    @utf8.encode(label_to_json(inspect_test_label(), outer=true)),
  )
  assert_eq(report.file_format, "text")
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].encoding is GbOuterJson)
  assert_true(report.occurrences[0].profile is TextJson)
}

///|
test "inspect text reads XMP inner JSON" {
  let report = inspect_bytes(@utf8.encode(label_to_json(inspect_test_label())))
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].encoding is XmpInnerJson)
  assert_true(report.occurrences[0].label == Some(inspect_test_label()))
}

///|
test "inspect UTF-8 text reads XMP packet" {
  let report = inspect_bytes(
    @utf8.encode(make_xmp_packet(inspect_test_label())),
  )
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].profile is Tc260Xmp)
  assert_true(report.occurrences[0].location.contains("XMP value 1"))
}

///|
test "inspect plain UTF-8 text is no-label info not JSON error" {
  let report = inspect_bytes(
    @utf8.encode("这是一段没有隐式标识的文字。"),
  )
  assert_eq(report.occurrences.length(), 0)
  assert_eq(report.error_count, 0)
  assert_eq(report.issues.length(), 1)
  assert_true(report.issues[0].severity is Info)
}

///|
test "inspect malformed candidate text JSON is counted" {
  let report = inspect_bytes(@utf8.encode("{\"AIGC\":"))
  assert_eq(report.occurrences.length(), 1)
  assert_eq(report.error_count, 1)
  assert_true(report.occurrences[0].label is None)
}

///|
test "inspect unknown format is explicit error" {
  let report = inspect_bytes(b"\x00\x80\xff\x00", source="mystery.bin")
  assert_eq(report.file_format, "unknown")
  assert_eq(report.source, "mystery.bin")
  assert_true(report.has_errors())
  assert_true(report.issues[0].message.contains("Unknown file format"))
}

///|
test "write rejects unknown input as InvalidFormat" {
  assert_true(
    write_xmp_label(b"\x00\x80\xff", inspect_test_label(), false)
    is Err(InvalidFormat(_)),
  )
}

///|
test "write rejects GIF with UnsupportedWriteMode" {
  assert_true(
    write_xmp_label(inspect_test_gif(), inspect_test_label(), false)
    is Err(UnsupportedWriteMode(_)),
  )
}

///|
test "write rejects standalone text with UnsupportedWriteMode" {
  assert_true(
    write_xmp_label(@utf8.encode("text"), inspect_test_label(), false)
    is Err(UnsupportedWriteMode(_)),
  )
}

///|
test "write validates Label before touching input" {
  let label = AigcLabel::new("4", "p", "id", "p", "id")
  assert_true(
    write_xmp_label(minimal_png(), label, false) is Err(InvalidLabel(_)),
  )
}

///|
test "write validates all four required nonempty fields" {
  let label = AigcLabel::new("1", "p", "", "p", "id")
  assert_true(
    write_xmp_label(minimal_png(), label, false) is Err(InvalidLabel(_)),
  )
}

///|
test "write PNG produces exactly one readable occurrence" {
  guard write_xmp_label(minimal_png(), inspect_test_label(), false) is Ok(data) else {
    fail("PNG write failed")
  }
  let report = inspect_bytes(data)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].label == Some(inspect_test_label()))
  assert_eq(report.error_count, 0)
}

///|
test "write JPEG produces exactly one readable occurrence" {
  guard write_xmp_label(b"\xff\xd8\xff\xd9", inspect_test_label(), false)
    is Ok(data) else {
    fail("JPEG write failed")
  }
  let report = inspect_bytes(data)
  assert_eq(report.file_format, "jpeg")
  assert_eq(report.occurrences.length(), 1)
  assert_eq(report.error_count, 0)
}

///|
test "write WebP produces exactly one readable occurrence" {
  guard write_xmp_label(inspect_test_webp(), inspect_test_label(), false)
    is Ok(data) else {
    fail("WebP write failed")
  }
  let report = inspect_bytes(data)
  assert_eq(report.file_format, "webp")
  assert_eq(report.occurrences.length(), 1)
  assert_eq(report.error_count, 0)
}

///|
test "write duplicate conflict requires explicit dedupe" {
  assert_true(
    write_xmp_label(inspect_test_double_png(), inspect_test_label(), false)
    is Err(DuplicateLabel(_)),
  )
}

///|
test "write explicit dedupe produces exactly one PNG occurrence" {
  guard write_xmp_label(inspect_test_double_png(), inspect_test_label(), true)
    is Ok(data) else {
    fail("PNG dedupe failed")
  }
  let report = inspect_bytes(data)
  assert_eq(report.occurrences.length(), 1)
  assert_eq(report.error_count, 0)
  assert_true(report.occurrences[0].label == Some(inspect_test_label()))
}

///|
test "write single alternate PNG carrier maps dedupe conflict" {
  let data = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("IDAT", b"\x01\x02\x03"),
    inspect_test_text_chunk(inspect_test_label()),
    ("IEND", b""),
  ])
  assert_true(
    write_xmp_label(data, inspect_test_label(), false) is Err(DuplicateLabel(_)),
  )
}

///|
test "write allows valid propagator fields without producer equality" {
  guard write_xmp_label(minimal_png(), inspect_test_forwarded_label(), false)
    is Ok(data) else {
    fail("Propagator write failed")
  }
  let report = inspect_bytes(data, role=Propagator)
  assert_eq(report.occurrences.length(), 1)
  assert_eq(report.error_count, 0)
}

///|
test "write error messages retain variant context" {
  assert_eq(write_error_message(InvalidLabel("bad")), "Invalid label: bad")
  assert_true(write_error_message(DuplicateLabel("two")).contains("Duplicate"))
  assert_true(
    write_error_message(UnsupportedWriteMode("gif")).contains("Unsupported"),
  )
  assert_true(write_error_message(InvalidFormat("bytes")).contains("Invalid"))
}

///|
test "safety capability list contains no removal or hiding API" {
  let capabilities = safety_capabilities()
  assert_eq(capabilities.length(), 4)
  assert_true(report_contains_string(capabilities, "read"))
  assert_true(report_contains_string(capabilities, "validate"))
  assert_true(report_contains_string(capabilities, "write_xmp"))
  assert_true(
    report_contains_string(capabilities, "dedupe_with_explicit_opt_in"),
  )
  for capability in capabilities {
    assert_true(!capability.contains("strip"))
    assert_true(!capability.contains("remove"))
    assert_true(!capability.contains("clean"))
    assert_true(!capability.contains("hide"))
  }
}

///|
fn scan_test_label(value : String) -> AigcLabel {
  AigcLabel::new(value, "producer", "id-" + value, "producer", "id-" + value)
}

///|
fn scan_test_occurrence(value : String) -> LabelOccurrence {
  {
    profile: Tc260Xmp,
    location: "test location",
    encoding: XmpInnerJson,
    label: Some(scan_test_label(value)),
    issues: [],
    needs_decompression: false,
  }
}

///|
test "scan image filename filter covers promised extensions case-insensitively" {
  for
    name in [
      "a.png", "b.jpg", "c.jpeg", "d.webp", "e.gif", "f.tif", "g.tiff", "H.PnG",
      "dir/I.TIFF",
    ] {
    assert_true(is_scan_image_file(name))
  }
  for name in ["a.txt", "a.svg", "a.dng", "a.png.bak", "png", "dir.png/file"] {
    assert_true(!is_scan_image_file(name))
  }
}

///|
test "csv escape field quotes commas quotes CR and LF" {
  assert_eq(csv_escape_field("plain/path.png"), "plain/path.png")
  assert_eq(csv_escape_field("a,b"), "\"a,b\"")
  assert_eq(csv_escape_field("a\"b"), "\"a\"\"b\"")
  assert_eq(csv_escape_field("a\nb"), "\"a\nb\"")
  assert_eq(csv_escape_field("a\r\nb"), "\"a\r\nb\"")
  assert_eq(csv_escape_field("\"\""), "\"\"\"\"\"\"")
}

///|
test "reports_to_csv maps all required columns and escapes errors" {
  let path = "sub/a,\"b\"\nc.png"
  let warning = Issue::new(Warning, "test", "warning only", location="x")
  let good : FileReport = {
    source: path,
    file_format: "png",
    file_size: 100,
    occurrences: [scan_test_occurrence("1")],
    issues: [warning],
    error_count: 0,
    warning_count: 1,
  }
  let error_message = "bad, \"offset\"\nfailed"
  let bad : FileReport = {
    source: "sub/bad.tif",
    file_format: "tiff",
    file_size: 20,
    occurrences: [],
    issues: [Issue::new(Error, "test", error_message, location="TIFF")],
    error_count: 1,
    warning_count: 0,
  }
  let csv = reports_to_csv([good, bad])
  let expected = "relative_path,format,occurrences,label,compliant,error\n" +
    csv_escape_field(path) +
    ",png,1,1,true,\n" +
    "sub/bad.tif,tiff,0,,false," +
    csv_escape_field(error_message) +
    "\n"
  assert_eq(csv, expected)
  assert_true(csv.contains("\"sub/a,\"\"b\"\"\nc.png\""))
}

///|
test "scan label value joins multiple recovered labels and empty defaults" {
  let report : FileReport = {
    source: "two.png",
    file_format: "png",
    file_size: 1,
    occurrences: [scan_test_occurrence("1"), scan_test_occurrence("3")],
    issues: [],
    error_count: 0,
    warning_count: 0,
  }
  assert_eq(scan_report_label_value(report), "1;3")
  assert_eq(scan_report_label_value(reports_csv_empty_placeholder()), "")
}

///|
fn reports_csv_empty_placeholder() -> FileReport {
  {
    source: "empty.png",
    file_format: "png",
    file_size: 0,
    occurrences: [],
    issues: [],
    error_count: 0,
    warning_count: 0,
  }
}

///|
test "scan_reports_to_json always emits a valid JSON array" {
  assert_eq(scan_reports_to_json([]), "[]")
  let one = reports_csv_empty_placeholder()
  let encoded = scan_reports_to_json([one])
  match parse_json(encoded) {
    Ok(JsonValue::Array(items)) => {
      assert_eq(items.length(), 1)
      assert_true(
        json_object_get(items[0], "source") ==
        Some(JsonValue::String("empty.png")),
      )
    }
    _ => fail("scan JSON must be an array")
  }
}

///|
test "inspect_scan_image rejects text disguised by an image extension" {
  let disguised = inspect_scan_image(
    @utf8.encode("plain text pretending to be a PNG"),
    "fake.png",
    Producer,
  )
  assert_eq(disguised.file_format, "text")
  assert_true(disguised.has_errors())
  let csv = reports_to_csv([disguised])
  assert_true(csv.contains("fake.png,text,0,,false,"))
  assert_true(csv.contains("Expected an image container"))

  let clean_png = inspect_scan_image(minimal_png(), "real.png", Producer)
  assert_eq(clean_png.file_format, "png")
  assert_true(!clean_png.has_errors())
  assert_true(reports_to_csv([clean_png]).contains("real.png,png,0,,true,"))
}

///|
test "reports_to_csv includes occurrence-level errors in error column" {
  let invalid = AigcLabel::new("9", "producer", "id", "producer", "id")
  let chunk : (String, Bytes) = (
    "tEXt",
    b"AIGC\x00" + @utf8.encode(label_to_json(invalid, outer=true)),
  )
  let png = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    chunk,
    ("IEND", b""),
  ])
  let report = inspect_scan_image(png, "invalid-label.png", Producer)
  assert_true(report.has_errors())
  assert_eq(report.occurrences.length(), 1)
  let csv = reports_to_csv([report])
  assert_true(csv.contains("invalid-label.png,png,1,9,false,"))
}

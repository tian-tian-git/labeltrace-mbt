///|
fn extra_test_label() -> AigcLabel {
  AigcLabel::new(
    "1", "example_producer_001", "example_produce_001", "example_producer_001", "example_produce_001",
  )
}

///|
test "JSON parser rejects trailing commas and duplicate object keys" {
  assert_true(parse_json("[1, 2,]") is Err(_))
  assert_true(parse_json("{\"a\":1,}") is Err(_))
  assert_true(parse_json("{\"a\":1,\"a\":2}") is Err(_))
}

///|
test "JSON parser decodes surrogate pair escapes and roundtrips emoji" {
  match parse_json("\"\\uD83D\\uDE00\"") {
    Ok(value) => {
      assert_true(value == String("😀"))
      assert_eq(json_stringify(value), "\"😀\"")
    }
    Err(message) => fail("surrogate pair should parse: " + message)
  }
}

///|
test "JSON parser accepts whitespace around outer tokens and rejects trailing junk" {
  assert_true(parse_json(" \n\t {\"a\" : [true, null]} \r\n") is Ok(_))
  assert_true(parse_json("{\"a\":1} trailing") is Err(_))
}

///|
test "parse_aigc_json handles keys in arbitrary order and nested outer wrapper" {
  let text = "{\"outer\":{\"AIGC\":{\"ReservedCode2\":\"\",\"PropagateID\":\"pid\",\"ContentPropagator\":\"prop\",\"ReservedCode1\":\"\",\"ProduceID\":\"pid\",\"ContentProducer\":\"prod\",\"Label\":\"2\"}}}"
  let parsed = parse_aigc_json(text)
  assert_true(parsed.encoding == GbOuterJson)
  assert_true(
    parsed.label == Some(AigcLabel::new("2", "prod", "pid", "prop", "pid")),
  )
}

///|
test "parse_aigc_json lowercase aigc wrapper adds Warning not Error" {
  let text = "{\"aigc\":" + label_to_json(extra_test_label()) + "}"
  let parsed = parse_aigc_json(text)
  assert_true(parsed.encoding == GbOuterJson)
  assert_true(parsed.label == Some(extra_test_label()))
  assert_false(has_error_severity(parsed.issues))
  assert_true(parsed.issues.length() >= 1)
}

///|
test "parse_aigc_json non-object AIGC value returns None label and Error" {
  let parsed = parse_aigc_json("{\"AIGC\":\"not-an-object\"}")
  assert_true(parsed.label is None)
  assert_true(has_error_severity(parsed.issues))
  assert_eq(parsed.issues[0].location, "AIGC")
}

///|
test "parse_aigc_json bare scalar root without AIGC object returns Error" {
  let parsed = parse_aigc_json("12345")
  assert_true(parsed.label is None)
  assert_true(has_error_severity(parsed.issues))
}

///|
test "label_to_json roundtrips escapes and Chinese values losslessly" {
  let original = AigcLabel::new(
    "2",
    "示例服务",
    "id-with-\"quote\"-and-\\slash",
    "示例服务",
    "id-with-\"quote\"-and-\\slash",
    reserved_code1="line\nbreak",
    reserved_code2="\t\r",
  )
  for outer in [false, true] {
    let parsed = parse_aigc_json(label_to_json(original, outer~))
    assert_true(parsed.label == Some(original))
    assert_true(parsed.issues.is_empty())
  }
}

///|
test "control character from decoded JSON is flagged as field Error" {
  let label = AigcLabel::new(
    "1",
    "prod",
    "id",
    "prod",
    "id",
    reserved_code1="bad\u{0}value",
  )
  let issues = validate_aigc_label(label, Producer)
  assert_true(has_error_severity(issues))
  assert_true(
    issues.any(i => i.location == "ReservedCode1" && i.severity is Error),
  )
}

///|
test "non-ASCII producer name is a Warning and not a hard Error" {
  let label = AigcLabel::new(
    "1", "示例公司", "id-1", "示例公司", "id-1",
  )
  let issues = validate_aigc_label(label, Producer)
  assert_false(has_error_severity(issues))
  assert_true(
    issues.any(i => i.location == "ContentProducer" && i.severity is Warning),
  )
}

///|
test "space inside ProduceID warns without failing Producer role" {
  let label = AigcLabel::new(
    "1", "prod", "id with space", "prod", "id with space",
  )
  let issues = validate_aigc_label(label, Producer)
  assert_false(has_error_severity(issues))
  assert_true(
    issues.any(i => i.location == "ProduceID" && i.severity is Warning),
  )
}

///|
test "DEL code point 0x7F inside identifier is treated as control Error" {
  let label = AigcLabel::new("1", "prod", "id\u{7F}x", "prod", "id\u{7F}x")
  let issues = validate_aigc_label(label, Producer)
  assert_true(issues.any(i => i.location == "ProduceID" && i.severity is Error))
}

///|
test "LabelKind numeric and string conversions reject out-of-range inputs" {
  assert_true(LabelKind::from_int(0) is None)
  assert_true(LabelKind::from_int(4) is None)
  assert_true(LabelKind::from_int(-1) is None)
  assert_true(LabelKind::from_string("1 ") is None)
  assert_true(LabelKind::from_string("1") == Some(Belongs))
  assert_eq(LabelKind::Suspected.to_int(), 3)
  assert_eq(LabelKind::Likely.to_string(), "2")
}

///|
test "xml_escape and xml_unescape roundtrip all five XML entities" {
  let text = "a < b & c > d \"quoted\" 'single' <tag attr=\"v\">"
  assert_eq(xml_unescape(xml_escape(text)), text)
  assert_eq(xml_unescape("&amp;quot;"), "&quot;")
}

///|
test "update_xmp_label preserves custom root content inside x:xmpmeta without RDF" {
  let xml = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><custom:Meta xmlns:custom=\"http://example.com/ns\"><custom:Keep>42</custom:Keep></custom:Meta></x:xmpmeta>"
  let updated = match update_xmp_label(xml, extra_test_label(), false) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_true(updated.contains("<custom:Keep>42</custom:Keep>"))
  assert_eq(xmp_label_values(updated), [label_to_json(extra_test_label())])
}

///|
test "update_xmp_label refuses non-XMP XML without overwriting its content" {
  let xml = "<plain-document><item>keep me</item></plain-document>"
  match update_xmp_label(xml, extra_test_label(), false) {
    Err(_) =>
      assert_eq(xml, "<plain-document><item>keep me</item></plain-document>")
    Ok(_) => fail("non-XMP XML must not be replaced by a synthetic packet")
  }
}

///|
test "update_xmp_label expands self-closing rdf:Description and keeps rdf:about" {
  let xml = "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description rdf:about=\"urn:example:1\"/></rdf:RDF>"
  let updated = match update_xmp_label(xml, extra_test_label(), false) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_true(updated.contains("rdf:about=\"urn:example:1\""))
  assert_true(updated.contains("xmlns:TC260=\"" + tc260_namespace + "\""))
  assert_eq(xmp_label_values(updated), [label_to_json(extra_test_label())])
}

///|
test "update_xmp_label adds Description into RDF that has non-AIGC children" {
  let xml = "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><other:Info xmlns:other=\"http://example.com\">keep</other:Info></rdf:RDF>"
  let updated = match update_xmp_label(xml, extra_test_label(), false) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_true(updated.contains("<other:Info"))
  assert_true(updated.contains("keep</other:Info>"))
  assert_eq(xmp_label_values(updated), [label_to_json(extra_test_label())])
}

///|
test "PNG XMP insertion never lands strictly between two IDAT chunks" {
  let png = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("IDAT", b"first-chunk"),
    ("IDAT", b"second-chunk"),
    ("IEND", b""),
  ])
  guard write_png_xmp(png, extra_test_label(), false) is Ok(written) else {
    fail("PNG XMP write should succeed")
  }
  guard parse_png(written) is Ok(chunks) else { fail("written PNG must parse") }
  let idat_indices : Array[Int32] = []
  let mut itxt_index = -1
  for index in 0..<chunks.length() {
    if chunks[index].chunk_type == "IDAT" {
      idat_indices.push(index)
    } else if chunks[index].chunk_type == "iTXt" {
      itxt_index = index
    }
    assert_true(chunks[index].crc_valid)
  }
  assert_eq(idat_indices.length(), 2)
  assert_true(itxt_index > 0)
  assert_true(itxt_index < idat_indices[0] || itxt_index > idat_indices[1])
  assert_eq(chunks[chunks.length() - 1].chunk_type, "IEND")
}

///|
test "PNG repeated labeling preserves unrelated tEXt chunk byte-for-byte" {
  let keep_data = b"Title\x00Keep this exact text, even, with commas"
  let base = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("tEXt", keep_data),
    ("IDAT", b"dummy-idat-payload"),
    ("IEND", b""),
  ])
  guard write_xmp_label(base, extra_test_label(), false) is Ok(once) else {
    fail("first write failed")
  }
  let next_label = AigcLabel::new(
    "3", "example_producer_001", "example_produce_002", "example_producer_001", "example_produce_002",
  )
  guard write_xmp_label(once, next_label, false, role=Producer) is Ok(twice) else {
    fail("second write failed")
  }
  let report = inspect_bytes(twice, role=Producer)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].label == Some(next_label))
  guard parse_png(twice) is Ok(chunks) else { fail("parse twice failed") }
  let found_keep = chunks.filter(c => c.chunk_type == "tEXt")
  assert_eq(found_keep.length(), 1)
  assert_true(found_keep[0].data == keep_data)
}

///|
test "PNG lowercase aigc tEXt keyword is read and flagged or normalized" {
  let outer = label_to_json(extra_test_label(), outer=true)
  let base = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("tEXt", b"aigc\x00" + @utf8.encode(outer)),
    ("IDAT", b"\x78\x01"),
    ("IEND", b""),
  ])
  let report = inspect_bytes(base, role=Producer)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].profile == PngTextKeyword)
  assert_true(report.occurrences[0].encoding == GbOuterJson)
}

///|
test "zlib stored block vector decompresses and validates Adler32" {
  // zlib header 0x78 0x01 + uncompressed final block (BFINAL=1) for "hello"
  let body = b"\x78\x01\x01\x05\x00\xfa\xffhello"
  let expected = b"hello"
  assert_eq(adler32(expected), adler32(b"hello"))
  // append adler32 big-endian computed by our own verified helper
  let ad = adler32(expected)
  let stream = body +
    Bytes::from_array([
      (ad >> 24).reinterpret_as_int().to_byte(),
      ((ad >> 16) & 0xffU).reinterpret_as_int().to_byte(),
      ((ad >> 8) & 0xffU).reinterpret_as_int().to_byte(),
      (ad & 0xffU).reinterpret_as_int().to_byte(),
    ])
  guard zlib_decompress(stream) is Ok(out) else {
    fail("stored block should inflate")
  }
  assert_true(out == expected)
  assert_true(zlib_decompress(stream, max_output=5) is Ok(_))
  assert_true(zlib_decompress(stream, max_output=4) is Err(_))
}

///|
test "zlib_decompress rejects corrupted Adler32 checksum" {
  let body = b"\x78\x01\x01\x05\x00\xfa\xffhello"
  let bad = body + b"\x00\x00\x00\x00"
  assert_true(zlib_decompress(bad) is Err(_))
}

///|
test "JPEG write preserves SOS entropy-coded tail and updates single XMP segment" {
  let app0 = b"\xff\xe0\x00\x10JFIF\x00\x01\x02\x00\x00\x01\x00\x01\x00\x00"
  let tail = b"\xff\xda\x00\x08\x01\x01\x00\x00\x3f\x00\x12\xff\x00\x34\xff\x00\xd8\xfe\xff\xd9"
  let jpeg = b"\xff\xd8" + app0 + tail
  guard write_jpeg_xmp(jpeg, extra_test_label(), false) is Ok(first) else {
    fail("JPEG write 1 failed")
  }
  let next = AigcLabel::new("2", "prod2", "pid2", "prod2", "pid2")
  guard write_jpeg_xmp(first, next, false) is Ok(second) else {
    fail("JPEG write 2 failed")
  }
  assert_true(second[0] == b'\xff' && second[1] == b'\xd8')
  assert_true(second[second.length() - tail.length():] == tail[:])
  let report = inspect_jpeg_occurrences(second, Propagator)
  assert_eq(report.0.length(), 1)
}

///|
test "WebP write preserves odd-sized non-XMP chunk and RIFF length header" {
  let base = build_webp_container([("VP8 ", b"abc")])
  guard write_webp_xmp(base, extra_test_label(), false) is Ok(written) else {
    fail("WebP write should succeed")
  }
  assert_true(written.length() > 8)
  let riff_size = written[4].to_int() |
    (written[5].to_int() << 8) |
    (written[6].to_int() << 16) |
    (written[7].to_int() << 24)
  assert_eq(riff_size, written.length() - 8)
  assert_true(written.find(b"abc") is Some(_))
}

///|
test "GIF XMP write on image-bearing GIF keeps trailer and single label" {
  let gif = gif_test_container(
    "GIF89a",
    gif_test_comment(b"comment-keep") + gif_test_image(),
  )
  guard write_gif_xmp(gif, extra_test_label(), false) is Ok(written) else {
    fail("GIF write should succeed")
  }
  assert_eq(written[written.length() - 1], b'\x3b')
  assert_true(written.find(b"comment-keep") is Some(_))
  let report = inspect_bytes(written, role=Producer)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].profile == GifXmp)
}

///|
test "image visual label 53.99px fails and 54.00px passes on 1080px side" {
  let fail_issues = check_visual_label(
    "AI 生成",
    "corner",
    53.99,
    1080.0,
    None,
    Image,
  )
  let pass_issues = check_visual_label(
    "AI 生成",
    "corner",
    54.0,
    1080.0,
    None,
    Image,
  )
  assert_true(has_error_severity(fail_issues))
  assert_false(has_error_severity(pass_issues))
}

///|
test "visual label rejects invalid placement center and non-positive sizes" {
  assert_true(
    has_error_severity(
      check_visual_label("AI 生成", "center", 100.0, 1080.0, None, Image),
    ),
  )
  assert_true(
    has_error_severity(
      check_visual_label("AI 生成", "corner", 60.0, 0.0, None, Image),
    ),
  )
  assert_true(
    has_error_severity(
      check_visual_label("AI 生成", "corner", -1.0, 1080.0, None, Image),
    ),
  )
}

///|
test "video visual label checks 2.0s boundary and starting-frame placement" {
  assert_true(
    has_error_severity(
      check_visual_label("AI 生成", "corner", 60.0, 1080.0, Some(1.99), Video),
    ),
  )
  assert_true(
    has_error_severity(
      check_visual_label("AI 生成", "corner", 60.0, 1080.0, None, Video),
    ),
  )
  assert_true(
    has_error_severity(
      check_visual_label(
        "AI 生成",
        "corner",
        60.0,
        1080.0,
        Some(2.0),
        Video,
        placement="middle",
      ),
    ),
  )
  assert_false(
    has_error_severity(
      check_visual_label("AI 合成", "edge", 60.0, 1080.0, Some(2.0), Video),
    ),
  )
}

///|
test "text and corner explicit labels enforce respective GB 5.1 elements" {
  assert_false(
    has_error_severity(check_text_label("人工智能生成内容", "start")),
  )
  assert_false(has_error_severity(check_text_label("AI 合成", "end")))
  assert_true(has_error_severity(check_text_label("AI 生成", "middle")))
  assert_true(has_error_severity(check_text_label("AI 生成", "nowhere")))
  assert_true(
    has_error_severity(
      check_text_label("人工智能生成", "corner", kind=Corner),
    ),
  )
  assert_false(
    has_error_severity(check_text_label("AI", "middle", kind=Corner)),
  )
}

///|
test "audio label speech rate 120 and 160 inclusive pass while 119.9 and 160.1 fail" {
  assert_false(has_error_severity(check_audio_label("AI 生成语音", 120.0)))
  assert_false(
    has_error_severity(check_audio_label("人工智能合成", 160.0)),
  )
  assert_true(has_error_severity(check_audio_label("AI 生成语音", 119.9)))
  assert_true(has_error_severity(check_audio_label("AI 生成语音", 160.1)))
  assert_true(has_error_severity(check_audio_label("普通播报", 140.0)))
}

///|
test "Morse AIGC rhythm encodes to dot-dash-dot-dot sequence" {
  assert_eq(morse_rhythm_code(aigc_morse_rhythm()), ".-..")
  assert_eq(morse_rhythm_code([Short, Short, Long]), "..-")
  assert_true(morse_rhythm_meaning().contains(".-.."))
}

///|
test "report_to_json includes compliance by default and omits on request" {
  let report = inspect_bytes(minimal_png(), role=Producer, source="clean.png")
  let with_c = report_to_json(report)
  let without_c = report_to_json(report, include_compliance=false)
  guard parse_json(with_c) is Ok(v1) else { fail("json parse failed") }
  guard parse_json(without_c) is Ok(v2) else { fail("json parse failed") }
  assert_true(json_object_get(v1, "compliance") is Some(_))
  assert_true(json_object_get(v2, "compliance") is None)
  assert_true(json_object_get(v1, "occurrence_count") == Some(Number(0.0)))
}

///|
test "SARIF report is valid 2.1.0 JSON with ruleIds for duplicate labels" {
  let duplicate = demo_files()[2].1
  let report = inspect_bytes(duplicate, role=Producer)
  guard parse_json(report_to_sarif(report)) is Ok(value) else {
    fail("SARIF must be valid JSON")
  }
  assert_true(json_object_get(value, "version") == Some(String("2.1.0")))
  assert_true(report_to_sarif(report).contains("ruleId"))
}

///|
test "HTML reports escape malicious source filename without executing script markup" {
  let evil = "<script>alert(\"xss\")</script>.png"
  let report = inspect_bytes(minimal_png(), source=evil)
  let html = report_to_html(report)
  let compliance_html = report_to_compliance_html(
    report,
    file_hash="abc123",
    generated_at="2026-12-29T00:00:00.000Z",
  )
  assert_false(html.contains("<script>alert"))
  assert_true(html.contains("&lt;script&gt;"))
  assert_false(compliance_html.contains("<script>alert"))
  assert_true(compliance_html.contains("default-src 'none'"))
}

///|
test "RFC 4180 CSV escaping handles commas quotes CRLF and empty strings" {
  assert_eq(csv_escape_field("simple"), "simple")
  assert_eq(csv_escape_field(""), "")
  assert_eq(csv_escape_field("a,b"), "\"a,b\"")
  assert_eq(csv_escape_field("say \"hi\""), "\"say \"\"hi\"\"\"")
  assert_eq(csv_escape_field("x\r\ny"), "\"x\r\ny\"")
  let reports : Array[FileReport] = [
    {
      source: "dir,a/\"q\"\nname.png",
      file_format: "png",
      file_size: 1,
      occurrences: [],
      issues: [],
      error_count: 0,
      warning_count: 0,
    },
  ]
  let csv = reports_to_csv(reports)
  assert_true(csv.contains("\"dir,a/\"\"q\"\"\nname.png\""))
  assert_true(
    csv.has_prefix("relative_path,format,occurrences,label,compliant,error\n"),
  )
}

///|
test "scan extension filter is case-insensitive and excludes DNG and dotless names" {
  assert_true(is_scan_image_file("photo.PNG"))
  assert_true(is_scan_image_file("photo.JpEg"))
  assert_true(is_scan_image_file("photo.TIFF"))
  assert_false(is_scan_image_file("photo.dng"))
  assert_false(is_scan_image_file("png"))
  assert_false(is_scan_image_file(".png"))
}

///|
test "inspect_scan_image flags plain text renamed as .png as compliant=false" {
  let report = inspect_scan_image(
    @utf8.encode("not an image at all"),
    "fake.png",
    Producer,
  )
  assert_true(report.has_errors())
  assert_true(!report.compliance(role=Producer).pass())
  let csv = reports_to_csv([report])
  assert_true(csv.contains(",false,"))
}

///|
test "scan_reports_to_json returns valid array for zero one and many reports" {
  assert_true(scan_reports_to_json([]) == "[]")
  let r = inspect_bytes(minimal_png(), source="one.png")
  for list in [[r], [r, r]] {
    match parse_json(scan_reports_to_json(list, role=Propagator)) {
      Ok(Array(values)) => assert_eq(values.length(), list.length())
      _ => fail("scan JSON must be an array")
    }
  }
}

///|
test "inspect_bytes_with_limits enforces max_xmp_values zero on labelled PNG" {
  guard write_xmp_label(minimal_png(), extra_test_label(), false)
    is Ok(labelled) else {
    fail("write failed")
  }
  let limits = ResourceLimits::new(max_xmp_values=0)
  let strict = inspect_bytes_with_limits(labelled, limits)
  assert_true(strict.has_errors())
  let normal = inspect_bytes_with_limits(labelled, ResourceLimits::default())
  assert_false(normal.has_errors())
}

///|
test "inspect_bytes_with_limits routes by binary magic before misleading extension" {
  let report = inspect_bytes_with_limits(
    minimal_png(),
    ResourceLimits::default(),
    source="disguised.tiff",
  )
  assert_eq(report.file_format, "png")
  assert_eq(sniff_container_format(@utf8.encode("hello text")), "unknown")
  assert_true(
    tiff_source_has_extension("A.TIF") && !tiff_source_has_extension("A.DNG"),
  )
}

///|
test "SHA-256 empty and abc vectors match FIPS 180-4" {
  assert_eq(
    sha256_hex(b""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_hex(b"abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
test "epoch_ms_to_iso8601 formats epoch zero and one day later" {
  assert_eq(epoch_ms_to_iso8601(0UL), "1970-01-01T00:00:00.000Z")
  assert_eq(epoch_ms_to_iso8601(86400000UL), "1970-01-02T00:00:00.000Z")
}

///|
test "run_inspect_bench validates iteration range and tolerates zero-ms clock" {
  assert_true(run_inspect_bench(0, fn() { 0UL }) is Err(_))
  assert_true(run_inspect_bench(-3, fn() { 0UL }) is Err(_))
  match run_inspect_bench(2, fn() { 100UL }) {
    Ok(report) => {
      assert_eq(report.sample_count, 4)
      assert_eq(report.total_inspections, 8)
      assert_eq(report.elapsed_ms, 0UL)
      assert_eq(report.throughput_per_second, 0.0)
    }
    Err(message) => fail("bench failed: " + message)
  }
  assert_true(bench_samples() is Ok(samples) && samples.length() == 4)
}

///|
test "FileReport::compliance inherits occurrence parse errors and missing label errors" {
  let unlabelled = inspect_bytes(minimal_png(), role=Producer)
  let missing = unlabelled.compliance(role=Producer)
  assert_false(missing.pass())
  assert_true(missing.issues.any(i => i.code == "TC260_E_NO_LABEL"))
  let bad_occ : FileReport = {
    source: unlabelled.source,
    file_format: unlabelled.file_format,
    file_size: unlabelled.file_size,
    issues: unlabelled.issues,
    error_count: unlabelled.error_count,
    warning_count: unlabelled.warning_count,
    occurrences: [
      {
        profile: Tc260Xmp,
        location: "xmp#0",
        encoding: XmpInnerJson,
        label: None,
        issues: [],
        needs_decompression: false,
      },
    ],
  }
  assert_true(
    bad_occ.compliance(role=Producer).issues.any(i => {
      i.code == "TC260_E_LABEL_UNPARSEABLE"
    }),
  )
}
